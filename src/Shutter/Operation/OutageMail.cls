/// The outage email: for a receiver whose site profile entry has mail {"to": [...], "on": [...]}, one email when an outage
/// opens, goes to a person or closes, as on names, at most one every MINUTES minutes per receiver. It reads the outages'
/// events after its mark (kept in ^Shutter.OutageMail) and hands each email to Escalation Mail, which sends it or writes
/// an .eml file. The email names the receiver, its reading, the counts, the Do and Call lines and the page; never a
/// patient, a control id or a result: the outage's lists stay on the page.
///
/// "Opened" and "closed" inside those minutes are dropped. "A person is needed" is held instead, one per receiver, the newest
/// outage's: once the minutes are over it goes out if the outage still needs a person and on still names that, as the outage
/// reads then. ^Shutter.OutageMail keeps "mark", the last event read; "sent", receiver: when an email about it last went; and
/// "held", receiver: $LISTBUILD(the outage's id, the event's time). It is in the database, so a restart loses none.
///
/// Not in Shutter's production by default: a site that wants it adds the item, Outage Mailer, with this class.
Class Shutter.Operation.OutageMail Extends Ens.BusinessService
{

Parameter ADAPTER = "Ens.InboundAdapter";

/// The fewest minutes between two emails about one receiver.
Parameter MINUTES = 10;

/// The item that sends the email.
Property Target As Ens.DataType.ConfigName [ InitialExpression = "Escalation Mail" ];

/// The address of Shutter's Incidents page, put in each email; empty, the email names the page without an address.
Property PageLink As %String(MAXLEN = 500);

Parameter SETTINGS = "Target:Basic,PageLink:Basic";

Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
    Quit ..Poll(##class(Shutter.Util.Time).NowUTC())
}

/// One poll: the new events, then what is held, whether or not the events went well. The engine logs a status that is an error
/// once, until its words change. The poll is the only clock here: now is given, so a test needs no waiting.
Method Poll(now As %String) As %Status
{
    Try {
        Set sc = ..Events(now)
    } Catch err {
        Set sc = err.AsStatus()
    }
    Quit $$$ADDSC(sc, ..Held(now))
}

/// The outages' events after the mark, in their order.
Method Events(now As %String) As %Status
{
    Set mark = $GET(^Shutter.OutageMail("mark")), sc = $$$OK
    // The first poll starts from now: an install with outages already recorded mails none of them.
    If mark = "" {
        &sql(SELECT MAX(ID) INTO :top FROM Shutter_Store.OutageEvent)
        If SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The outages' last event could not be read: SQLCODE " _ SQLCODE)
        Set ^Shutter.OutageMail("mark") = +$GET(top)
        Quit $$$OK
    }
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, OutageId, Kind, EventAt FROM Shutter_Store.OutageEvent WHERE ID > ? ORDER BY ID", mark)
    If rs.%SQLCODE < 0 Quit $$$ERROR($$$GeneralError, "The outages' events could not be read: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message)
    While rs.%Next() {
        Set sc = $$$ADDSC(sc, ..One(rs.%Get("OutageId"), rs.%Get("Kind"), rs.%Get("EventAt"), now))
        Set ^Shutter.OutageMail("mark") = rs.%Get("ID")
    }
    Quit sc
}

/// One event: an email when its state is one the receiver's mail.on names and none went in the last MINUTES minutes. "A person
/// is needed" that only those minutes, or a hand-over that failed, kept from going is held.
Method One(outageId As %String, kind As %String, at As %String, now As %String) As %Status
{
    Set state = ..StateOf(kind)
    Quit:state="" $$$OK
    Set row = ##class(Shutter.Store.Outage).%OpenId(outageId, 0)
    Quit:'$ISOBJECT(row) $$$OK
    Set mail = ..MailOf(row.Receiver)
    Quit:'$ISOBJECT(mail) $$$OK
    Set due = ..Due(state, mail.%Get("on"), $GET(^Shutter.OutageMail("sent", row.Receiver)), now), sc = $$$OK
    If due Set sc = ..Send(row, state, mail, now)
    If (state = "needs_person") && ..Named(state, mail.%Get("on")) && ('due || $$$ISERR(sc)) Set ^Shutter.OutageMail("held", row.Receiver) = $LISTBUILD(outageId, at)
    Quit sc
}

/// What is held, each receiver's once its MINUTES minutes are over: an email when the outage still needs a person and mail.on
/// still names that, else the entry goes with no email. One that can't be handed over stays for the next poll, and holds up no
/// other receiver's.
Method Held(now As %String) As %Status
{
    Set sc = $$$OK, receiver = ""
    For {
        Set receiver = $ORDER(^Shutter.OutageMail("held", receiver), 1, entry)
        Quit:receiver=""
        Continue:'..Over($GET(^Shutter.OutageMail("sent", receiver)), now)
        Try {
            Set row = ##class(Shutter.Store.Outage).%OpenId($LISTGET(entry, 1), 0), mail = ..MailOf(receiver)
            If $ISOBJECT(row) && (row.Receiver = receiver) && (row.State = "needs_person") && $ISOBJECT(mail) && ..Named("needs_person", mail.%Get("on")) {
                Set sc = $$$ADDSC(sc, ..Send(row, "needs_person", mail, now))
            } Else {
                Kill ^Shutter.OutageMail("held", receiver)
            }
        } Catch err {
            Set sc = $$$ADDSC(sc, err.AsStatus())
        }
    }
    Quit sc
}

/// Hands one email about an outage, as it reads now, to Target. It starts the receiver's MINUTES minutes again, and one that
/// says a person is needed takes the place of what was held.
Method Send(row As Shutter.Store.Outage, state As %String, mail As %DynamicObject, now As %String) As %Status
{
    Set email = ..Compose(##class(Shutter.API.Outages).One(row), state, ..PageLink)
    Set to = ""
    Set iter = mail.to.%GetIterator()
    While iter.%GetNext(, .a) { Set to = to _ $SELECT(to = "": "", 1: ",") _ a }
    Set request = ##class(Shutter.Msg.OutageMailSend).%New()
    Set request.OutageId = row.%Id(), request.State = state, request.ToAddr = to, request.Subject = email.subject, request.Body = email.body
    Set sc = ..SendRequestAsync(..Target, request)
    If $$$ISERR(sc) Quit $$$ERROR($$$GeneralError, "The email about " _ row.Receiver _ " (" _ state _ ") could not be handed to " _ ..Target _ ": " _ $SYSTEM.Status.GetErrorText(sc))
    Set ^Shutter.OutageMail("sent", row.Receiver) = now
    If state = "needs_person" Kill ^Shutter.OutageMail("held", row.Receiver)
    Quit $$$OK
}

/// The receiver's mail block as the site profile reads now, or "" when it has none.
ClassMethod MailOf(receiver As %String) As %DynamicObject
{
    Set entry = ##class(Shutter.Store.SiteProfile).Receiver(receiver)
    Quit $SELECT($ISOBJECT(entry) && (entry.%GetTypeOf("mail") = "object"): entry.mail, 1: "")
}

/// The state an event is about, as mail.on names it: open, needs_person or closed; "" for any other event.
ClassMethod StateOf(kind As %String) As %String
{
    Quit $CASE(kind, "opened": "open", "open": "open", "needs_person": "needs_person", "closed": "closed", : "")
}

/// Whether an email is due: the state is one on names, and the last email about this receiver was MINUTES minutes ago or
/// more (an empty last means never).
ClassMethod Due(state As %String, on As %DynamicArray, last As %String, now As %String) As %Boolean
{
    Quit ..Named(state, on) && ..Over(last, now)
}

/// Whether mail.on names a state.
ClassMethod Named(state As %String, on As %DynamicArray) As %Boolean
{
    Quit:'$ISOBJECT(on) 0
    Set named = 0
    Set iter = on.%GetIterator()
    While iter.%GetNext(, .s) { Set:s=state named = 1 }
    Quit named
}

/// Whether the last email about a receiver is MINUTES minutes old or more; an empty last means there was none.
ClassMethod Over(last As %String, now As %String) As %Boolean
{
    Quit:last="" 1
    Set ms = ##class(Shutter.Util.Time).MillisBetween(last, now)
    Quit (ms = "") || (ms >= (..#MINUTES * 60000))
}

/// The email for an outage as the routes give it (Shutter.API.Outages.One): {"subject", "body"}. The receiver, its
/// reading, the counts, the row's own Do and Call lines and the page; no list, so no control id, patient or result.
ClassMethod Compose(o As %DynamicObject, state As %String, link As %String = "") As %DynamicObject
{
    Set nl = $CHAR(13, 10), json = "Shutter.Util.Json"
    Set receiver = $CLASSMETHOD(json, "Str", o, "receiver")
    Set what = $CASE(state, "open": "an outage opened", "needs_person": "a person is needed", "closed": "the outage closed", : state)
    Set subject = "Shutter: " _ receiver _ ", " _ what
    Set where = $CLASSMETHOD(json, "Str", o, "item")
    Set:where'="" where = where _ $SELECT($CLASSMETHOD(json, "Str", o, "namespace") '= "": " in " _ $CLASSMETHOD(json, "Str", o, "namespace"), 1: "")
    Set b = "Receiver: " _ receiver _ $SELECT(where '= "": " (" _ where _ ")", 1: "") _ nl
    Set b = b _ "Outage " _ $CLASSMETHOD(json, "Str", o, "id") _ ": " _ what _ "; it reads " _ $TRANSLATE($CLASSMETHOD(json, "Str", o, "state"), "_", " ") _ "." _ nl
    Set reading = o.%Get("readings")
    If $ISOBJECT(reading) && ($CLASSMETHOD(json, "Str", reading, "reading") '= "") Set b = b _ "The engine's reading: " _ $TRANSLATE(reading.reading, "_", " ") _ "." _ nl
    Set settled = o.%Get("settled")
    If $ISOBJECT(settled) {
        Set b = b _ "Settled so far: " _ (+settled.completed) _ " Completed, " _ (+settled.error) _ " Error, " _ (+settled.suspended) _ " Suspended, " _ (+settled.other) _ " set aside." _ nl
    }
    Set lists = o.%Get("lists")
    If $ISOBJECT(lists) && $ISOBJECT(lists.%Get("offered")) && lists.offered.%Size() {
        Set b = b _ lists.offered.%Size() _ " message" _ $SELECT(lists.offered.%Size() = 1: " never reached", 1: "s never reached") _ " the receiver and " _ $SELECT(lists.offered.%Size() = 1: "is", 1: "are") _ " listed on the page for a person. " _ $SELECT($CLASSMETHOD(json, "Bool", o, "approvable"): "Shutter sends them again only if an approver approves it on the page: check there before anyone sends them by hand.", 1: "Shutter will not send them.") _ nl
    }
    Set words = o.%Get("words")
    If $ISOBJECT(words) {
        For key = "do", "call", "critical" {
            Set line = $CLASSMETHOD(json, "Str", words, key)
            Set:line'="" b = b _ line _ nl
        }
    }
    Set b = b _ nl _ $SELECT(link '= "": "The outage, its messages and what to do: " _ link, 1: "The outage, its messages and what to do are on Shutter's Incidents page.") _ nl
    Quit {"subject": (subject), "body": (b)}
}

}
