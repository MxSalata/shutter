/// The item Shutter Notices of a watched production (docs/INSTALL.md 9.11; CONTRACTS 21.7), which onboarding adds. Every 30 seconds
/// it reads, in Shutter's namespace, the notices due for this one (Shutter.Util.Notices.DueFor) and raises each as an ordinary
/// alert of its own production, so Ens.Alert takes it wherever the site's alerts go: an approval waits, a group opened. The alert
/// intake passes these on and never makes a case of one.
///
/// It writes nothing in Shutter's namespace. What it raised it keeps in this one, in ^Shutter.AlertIntake("notice"); Shutter sees
/// the alert's own header here. The job remembers an alert after raising it, so a stop between the two raises it once more.
///
/// It runs with this production's account, which has to read Shutter's database, as every item of Shutter's here does. Where it
/// may not, it says so in the event log, and Shutter sends the notice by email.
Class Shutter.Intake.NoticeService Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

Property Adapter As Ens.InboundAdapter;

/// The namespace Shutter is installed in, on this instance.
Property ShutterNamespace As %String(MAXLEN = 64) [ InitialExpression = "SHUTTER" ];

Parameter SETTINGS = "ShutterNamespace:Shutter";

/// The class it asks, in Shutter's namespace.
Parameter ASKS = "Shutter.Util.Notices";

/// How long an alert raised is remembered, in seconds: far longer than a notice stays due.
Parameter KEEP = 604800;

/// What was wrong at the last poll, so it is logged when it starts and when its words change, not twice a minute.
Property Said As %String(MAXLEN = "");

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
    Set pOutput = ""
    Set due = ..Ask($NAMESPACE, ..ShutterNamespace, .problem)
    If (problem '= "") && (problem '= ..Said) $$$LOGERROR(problem)
    Set ..Said = problem
    Quit:problem'="" $$$OK
    Set it = due.%GetIterator()
    While it.%GetNext(, .one) {
        Continue:$DATA(^Shutter.AlertIntake("notice",one.key))
        // Each is a session of its own in the message viewer.
        Set ..%SessionId = ""
        Set sc = ..SendAlert(##class(Ens.AlertRequest).%New($LISTBUILD(..%ConfigName, one.text)))
        If $$$ISERR(sc) $$$LOGWARNING("A notice could not be raised and is tried again: " _ $SYSTEM.Status.GetErrorText(sc)) Continue
        Set ^Shutter.AlertIntake("notice", one.key) = ##class(Shutter.Util.Time).EpochSeconds()
    }
    Do ..Drop()
    Quit $$$OK
}

/// The notices due for a namespace, read in Shutter's; or problem, in words that say what is missing.
ClassMethod Ask(home As %String, shutter As %String, Output problem As %String) As %DynamicArray
{
    Set problem = "", out = [], class = ..#ASKS, name = "", shown = ""
    New $NAMESPACE
    Try {
        Set $NAMESPACE = shutter
        Set out = $CLASSMETHOD(class, "DueFor", home)
    } Catch ex {
        Set name = ex.Name, shown = ex.DisplayString()
    }
    Set $NAMESPACE = home
    If name = "<NAMESPACE>" {
        Set problem = "Shutter's notices cannot be read: there is no namespace " _ shutter _ " here. See this item's setting ShutterNamespace"
    } ElseIf name = "<PROTECT>" {
        Set problem = "Shutter's notices cannot be read: this production's account (" _ $USERNAME _ ") may not read Shutter's database. Give the role %EnsRole_ProdPrivs_" _ home _ " READ on that database's resource (docs/INSTALL.md 9.11). Until then Shutter sends them by email. " _ shown
    } ElseIf shown '= "" {
        Set problem = "Shutter's notices cannot be read: " _ shown
    }
    Quit out
}

/// Forgets what was raised long ago.
ClassMethod Drop()
{
    Set before = ##class(Shutter.Util.Time).EpochSeconds() - ..#KEEP, key = ""
    For {
        Set key = $ORDER(^Shutter.AlertIntake("notice", key), 1, at) Quit:key=""
        If at < before Kill ^Shutter.AlertIntake("notice", key)
    }
}

}
