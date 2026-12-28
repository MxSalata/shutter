/// The process on a feed of application answers in a watched production (docs/INSTALL.md 9.9; CONTRACTS 11 and 21): some receivers
/// take a message with a commit ACK on the connection and answer AE or AR later, as a message of their own, to a service of the
/// sending production. That service names this item as its target; it needs IgnoreInboundAck off, and AckMode Never is what was
/// tried. Onboarding adds the item (Shutter.Util.Onboard, answer_feeds).
/// A refusal is matched to the message it answers (Shutter.Intake.AckMatch) and handed to the forwarder, so Shutter opens its case: once for
/// each delivery, so a message that failed, was sent again and is refused now has a case for that too, with no alert beside it.
/// An accept ends here. What cannot be matched has no case, so it is raised as an alert of this item, which the alert intake
/// passes on and never reads as a failed delivery. An answer that never comes is Shutter.Util.AnswerIndex's to find.
/// It runs in the watched namespace, so it uses only Shutter.Intake and Shutter.Util.
Class Shutter.Intake.AckProcess Extends Ens.BusinessProcess
{

/// The items that delivered the messages this feed answers, by commas. With more than one, the control id says which of them.
Property Receiver As %String(MAXLEN = 1000);

/// The forwarder.
Property Target As %String(MAXLEN = 128) [ InitialExpression = "Shutter Forwarder" ];

/// How many of the newest messages to a receiver a refusal is looked for in.
Property Lookback As %Integer(MINVAL = 1) [ InitialExpression = 5000 ];

Parameter SETTINGS = "Receiver:Shutter,Target:Shutter:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId},Lookback:Shutter";

Method OnRequest(request As %Library.Persistent, Output response As %Library.Persistent) As %Status
{
    Set response = ""
    If '$ISOBJECT(request) || 'request.%IsA("EnsLib.HL7.Message") {
        $$$TRACE("Not an HL7 message (" _ $SELECT($ISOBJECT(request): $CLASSNAME(request), 1: "nothing") _ "): ignored")
        Quit $$$OK
    }
    Set forward = ..Take(request, ..Receiver, ..Lookback, .problem, .key)
    If $ISOBJECT(forward) {
        Set sc = ..SendRequestAsync(..Target, forward, 1, key)
        If $$$ISERR(sc) {
            Do ..Answered(key, "")
            Set problem = "A refusal of header " _ forward.HeaderId _ " by " _ forward.Receiver _ " could not be handed to " _ ..Target _ ", so it has no case: " _ $SYSTEM.Status.GetErrorText(sc)
        }
    }
    If problem = "" Quit $$$OK
    $$$LOGWARNING(problem)
    Set sc = ..SendAlert(##class(Ens.AlertRequest).%New($LISTBUILD(..%ConfigName, problem)))
    If $$$ISERR(sc) $$$LOGWARNING("The alert about it could not be raised: " _ $SYSTEM.Status.GetErrorText(sc))
    Quit $$$OK
}

/// Shutter's answer. One it did not take is in the event log, and the forwarder has raised its own alert about it.
Method OnResponse(request As %Library.Persistent, ByRef response As %Library.Persistent, callrequest As %Library.Persistent, callresponse As %Library.Persistent, completionkey As %String) As %Status
{
    If $PIECE(completionkey, "|") = "forward" {
        If '..Answered(completionkey, callresponse) $$$LOGWARNING("Shutter did not take the refusal of header " _ $PIECE(completionkey, "|", 3) _ ": " _ $SELECT($ISOBJECT(callresponse) && callresponse.%IsA("Shutter.Intake.Forwarded"): callresponse.Error, 1: "no answer"))
    }
    Quit $$$OK
}

/// The forwarder failed the forward: the refusal can be handed on again, and the error stands as the engine reports it.
Method OnError(request As %Library.Persistent, ByRef response As %Library.Persistent, callrequest As %Library.Persistent, pErrorStatus As %Status, pCompletionKey As %String) As %Status
{
    If $PIECE(pCompletionKey, "|") = "forward" Do ..Answered(pCompletionKey, "")
    Quit pErrorStatus
}

/// What one message of the feed asks for: the forward to send, or "", with its completion key; and what to raise, or "".
ClassMethod Take(ack As EnsLib.HL7.Message, receivers As %String, lookback As %Integer, Output problem As %String, Output key As %String) As Shutter.Intake.Forward
{
    Set key = "", forward = ##class(Shutter.Intake.AckMatch).ForwardForAny(ack, receivers, .problem, .session, .receiver, lookback, 1)
    If $ISOBJECT(forward) Set key = "forward|" _ session _ "|" _ forward.HeaderId _ "|" _ receiver
    Quit forward
}

/// Shutter's answer to the forward sent under a key, or "" for none: whether it was taken. A refusal it did not take is open
/// again, so the receiver's next word of it is handed on.
ClassMethod Answered(key As %String, forwarded As %Library.Persistent) As %Boolean
{
    Set session = $PIECE(key, "|", 2), receiver = $PIECE(key, "|", 4, *)
    If $ISOBJECT(forwarded), 'forwarded.%IsA("Shutter.Intake.Forwarded") Set forwarded = ""
    Set taken = ##class(Shutter.Intake.AlertProcess).ForwardAnswered(session, forwarded, receiver)
    If 'taken Do ##class(Shutter.Intake.AckMatch).NotTaken(session, receiver, $PIECE(key, "|", 3))
    Quit taken
}

Storage Default
{
<Data name="AckProcessDefaultData">
<Subscript>"AckProcess"</Subscript>
<Value name="1">
<Value>Receiver</Value>
</Value>
<Value name="2">
<Value>Target</Value>
</Value>
<Value name="3">
<Value>Lookback</Value>
</Value>
</Data>
<DefaultData>AckProcessDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}
}
