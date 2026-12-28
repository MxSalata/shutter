/// The alert intake (docs/CONTRACTS.md, section 11, v1.35): the Ens.Alert item of a watched production, for a site whose
/// delivering process does nothing on a failure beyond the error IRIS logs. Added as the item named "Ens.Alert" (the name
/// the engine sends alerts to), it receives every Ens.AlertRequest an item raises (AlertOnError, a queue alert, an
/// inactivity alert). Every alert is first passed on to PassTo, the site's own alert consumer renamed, so Shutter never
/// silences a site's alerting; only an alert that consumer raised itself is not, since its failure would turn into another
/// alert to it without end, which the engine prevents while the item is named Ens.Alert. Then, for an alert from one of the Receivers (the connector items; empty takes any item)
/// whose session holds an HL7 message, it finds that message (the header the alerting item was sent, so a transform on the
/// route is not lost; when the item takes no HL7, the session's first, the receiving service's), builds a
/// Shutter.Intake.Forward for it with the failure read from the alert's words,
/// and sends it to the forwarder, once per session and alerting item, so a message routed to two receivers that both fail
/// gives two forwards: the pair is pending while the forward is out, and seen (for a day) only once Shutter has taken the
/// message, so a forward Shutter refused or that failed is built again from the next alert; a pending mark that no answer
/// clears (a forwarder job that died, a production stopped mid-call) lapses after ten minutes. The feed never waits: both sends are asynchronous.
/// An alert does not say which message of its session failed, so a session that sent the item several different messages, or
/// whose messages name more than one patient, opens no case on a guess: the alert's warning and a further alert to PassTo name
/// the messages, once per session and item. An alert whose session has no HL7 message, or
/// from an item outside Receivers, or from the forwarder itself (its alert that Shutter refused a forward), is passed on only.
/// The demo hospital's production carries this item with Receivers "Downstream Out"; its own process already forwards
/// its failures (Hospital.Process.PASToDownstream), so that process stays out of Receivers and a failure reaches Shutter
/// once.
Class Shutter.Intake.AlertProcess Extends Ens.BusinessProcess
{

/// The Shutter.Intake.Forwarder item that hands the message to Shutter.
Property ForwarderTarget As %String(MAXLEN = 128) [ InitialExpression = "Shutter Forwarder" ];

/// The site's own alert consumer (an alert operation, an email), renamed so that this item can take the Ens.Alert name;
/// every alert but its own is passed on to it, before anything else. Empty: alerts end here.
Property PassTo As %String(MAXLEN = 128);

/// The items whose alerts hand a failed delivery to Shutter (comma-separated config names; the connectors). Empty: any item.
Property Receivers As %String(MAXLEN = 1000);

Parameter SETTINGS = "ForwarderTarget:Shutter:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId},PassTo:Shutter:selector?context={Ens.ContextSearch/ProductionItems?targets=1&productionName=@productionId},Receivers:Shutter";

Method OnRequest(request As %Library.Persistent, Output response As %Library.Persistent) As %Status
{
    Set response = ""
    If '$ISOBJECT(request) || 'request.%IsA("Ens.AlertRequest") {
        $$$TRACE("Not an alert (" _ $SELECT($ISOBJECT(request): $CLASSNAME(request), 1: "nothing") _ "): ignored")
        Quit $$$OK
    }
    // An alert a host built by hand may name no source or session: its message header does.
    Set source = request.SourceConfigName, session = request.SessionId
    If $ISOBJECT(..%PrimaryRequestHeader) {
        If source = "" Set source = ..%PrimaryRequestHeader.SourceConfigName
        If session = "" Set session = ..%PrimaryRequestHeader.SessionId
    }
    If request.SourceConfigName = "" Set request.SourceConfigName = source
    // The site's own consumer first: Shutter adds to a production's alerting, never replaces it. Its own alert stays in the event log.
    If (..PassTo '= "") && (source '= ..PassTo) {
        Set sc = ..SendRequestAsync(..PassTo, request, 0, "pass")
        If $$$ISERR(sc) $$$LOGWARNING("The alert could not be passed on to " _ ..PassTo _ ": " _ $SYSTEM.Status.GetErrorText(sc))
    }
    If source = ..ForwarderTarget {
        $$$TRACE("Alert from the forwarder itself: passed on only")
        Quit $$$OK
    }
    If ..PassedOnOnly(source, ..ClassOf(source)) {
        $$$TRACE("Alert from " _ source _ ", one of Shutter's own items: passed on only")
        Quit $$$OK
    }
    If '..Takes(source, ..Receivers) {
        $$$TRACE("Alert from " _ source _ ": not a receiver in " _ $SELECT(..Receivers = "": "(any)", 1: ..Receivers) _ ", passed on only")
        Quit $$$OK
    }
    If session = "" {
        $$$TRACE("Alert from " _ source _ " carries no session: nothing to hand to Shutter")
        Quit $$$OK
    }
    Set several = ..SeveralInSession(session, source)
    If several '= "" {
        Do ..SaySeveral(session, source, several)
        Quit $$$OK
    }
    If ..Seen(session, source) {
        $$$TRACE("Alert from " _ source _ " for session " _ session _ ": this failure was handed to Shutter already")
        Quit $$$OK
    }
    If ..Pending(session, source) {
        $$$TRACE("Alert from " _ source _ " for session " _ session _ ": its message is being handed to Shutter")
        Quit $$$OK
    }
    Set header = ..HL7HeaderOfSession(session, .problem, source)
    If '$ISOBJECT(header) {
        $$$TRACE("Alert from " _ source _ " for session " _ session _ ": " _ problem _ "; passed on only")
        Quit $$$OK
    }
    If ..EngineHolds(request.AlertText, header.Status) {
        $$$TRACE("Alert from " _ source _ " for session " _ session _ ": " _ $PIECE(request.AlertText, ":", 1) _ " on message header " _ header.%Id() _ ", which the engine still holds (" _ ##class(Shutter.Util.EngineRead).StatusWord(header.Status) _ "); no failure to hand to Shutter, passed on only")
        Quit $$$OK
    }
    Set forward = ..ForwardFromAlert(request, header, source)
    Set forward.Route = ..RouteOfSession(session, header)
    // The completion key carries the session and the item, so the answer (or the error) finds its pending mark.
    Set sc = ..SendRequestAsync(..ForwarderTarget, forward, 1, "forward:" _ session _ ":" _ source)
    If $$$ISERR(sc) {
        $$$LOGWARNING("The alert's message (header " _ header.%Id() _ ") could not be handed to " _ ..ForwarderTarget _ ": " _ $SYSTEM.Status.GetErrorText(sc))
        Quit $$$OK
    }
    Do ..MarkPending(session, source)
    Do ..MarkHanded(session, source, ..ControlOf(header))
    Do ..MarkHandedHeader(session, source, header.%Id(), header.Status '= 9)
    $$$TRACE("Alert from " _ source _ ": message header " _ header.%Id() _ " (" _ header.SourceConfigName _ ") handed to " _ ..ForwarderTarget _ " as " _ forward.FailureKind)
    Quit $$$OK
}

/// The forwarder's answer: Shutter took the message, so the session is seen; a refusal is a warning here, as the sending
/// process has it, and leaves the session forwardable again; the alert itself was passed on already.
Method OnResponse(request As %Library.Persistent, ByRef response As %Library.Persistent, callrequest As %Library.Persistent, callresponse As %Library.Persistent, completionkey As %String) As %Status
{
    If ($PIECE(completionkey, ":", 1) = "forward") && $ISOBJECT(callresponse) && callresponse.%IsA("Shutter.Intake.Forwarded") {
        Set session = $PIECE(completionkey, ":", 2), source = $PIECE(completionkey, ":", 3, *)
        If ..ForwardAnswered(session, callresponse, source) {
            $$$TRACE("Shutter opened or found case " _ callresponse.CaseId _ " (" _ callresponse.State _ ") for session " _ session)
        } Else {
            $$$LOGWARNING("Shutter did not take the alert's message (session " _ session _ "): " _ callresponse.Error)
        }
    }
    Quit $$$OK
}

/// The forwarder failed the forward (no answer at all): the session is forwardable again, and the error stands as the
/// engine reports it.
Method OnError(request As %Library.Persistent, ByRef response As %Library.Persistent, callrequest As %Library.Persistent, pErrorStatus As %Status, pCompletionKey As %String) As %Status
{
    If $PIECE(pCompletionKey, ":", 1) = "forward" {
        Set session = $PIECE(pCompletionKey, ":", 2), source = $PIECE(pCompletionKey, ":", 3, *)
        Do ..ForwardAnswered(session, "", source)
        $$$LOGWARNING("The alert's message (session " _ session _ ") was not handed to Shutter: " _ $SYSTEM.Status.GetErrorText(pErrorStatus))
    }
    Quit pErrorStatus
}

/// Whether an alert comes from an item of Shutter's own whose alerts are words for people: the service that raises its notices,
/// and the process on an answer feed, by its class. Read as a failed delivery, such an alert would open a case about itself.
ClassMethod PassedOnOnly(source As %String, class As %String = "") As %Boolean
{
    If source = "Shutter Notices" Quit 1
    If class = "" Quit 0
    Set is = 0
    Try { Set is = $CLASSMETHOD(class, "%Extends", "Shutter.Intake.AckProcess") } Catch inner { Set is = 0 }
    Quit is
}

/// The class of an item of this namespace's production, or "" when there is none or it cannot be read.
ClassMethod ClassOf(item As %String) As %String
{
    If item = "" Quit ""
    Set class = ""
    Try {
        // A name may have a second item that is switched off: the one that runs raises the alert.
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 ClassName FROM Ens_Config.Item WHERE Production = ? AND Name = ? ORDER BY Enabled DESC", ##class(Ens.Director).GetActiveProductionName(), item)
        If rs.%Next() Set class = rs.%Get("ClassName")
    } Catch ex {
        Set class = ""
    }
    Quit class
}

/// Whether an alert from the item is one to hand to Shutter: receivers empty takes any; else the item must be listed.
ClassMethod Takes(source As %String, receivers As %String) As %Boolean
{
    If $ZSTRIP(receivers, "<>W") = "" Quit 1
    Set listed = 0
    For i = 1:1:$LENGTH(receivers, ",") {
        If $ZSTRIP($PIECE(receivers, ",", i), "<>W") = source Set listed = 1 Quit
    }
    Quit listed
}

/// The failed delivery's HL7 message: the header the item was sent, when it is one message; with no item, or when the item took no
/// HL7 (a connector taking a ward operation), the session's first header whose body is an EnsLib.HL7.Message (the receiving
/// service's). Several messages at the item, or several patients in the session, give no header. problem says why there is none.
ClassMethod HL7HeaderOfSession(sessionId As %String, Output problem As %String, item As %String = "") As Ens.MessageHeader
{
    Set problem = ""
    If sessionId = "" Set problem = "no session" Quit ""
    If item '= "" {
        Set several = ..SeveralInSession(sessionId, item)
        If several '= "" Set problem = several Quit ""
        Set sent = ..SentTo(sessionId, item)
        If $LISTLENGTH(sent) = 1 {
            Set header = ##class(Ens.MessageHeader).%OpenId($LIST(sent, 1))
            If $ISOBJECT(header) Quit header
        }
    }
    Try {
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, MessageBodyClassName FROM Ens.MessageHeader WHERE SessionId = ? ORDER BY ID", sessionId)
        While rs.%Next() {
            Set cls = rs.%Get("MessageBodyClassName")
            Continue:cls=""
            Set isHL7 = 0
            Try { Set isHL7 = $CLASSMETHOD(cls, "%Extends", "EnsLib.HL7.Message") } Catch inner { Set isHL7 = 0 }
            If isHL7 Quit
        }
        If '$GET(isHL7) Set problem = "no HL7 message in session " _ sessionId Quit
        Set header = ##class(Ens.MessageHeader).%OpenId(rs.%Get("ID"))
        If '$ISOBJECT(header) Set problem = "header " _ rs.%Get("ID") _ " could not be opened" Quit
        Quit
    } Catch ex {
        Set problem = ex.DisplayString(), header = ""
    }
    Quit $GET(header)
}

/// The session's HL7 messages sent to the item, as a list of header ids, one per different body, oldest first. Empty when it cannot be read.
ClassMethod SentTo(sessionId As %String, item As %String) As %List
{
    Set out = ""
    Try {
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, MessageBodyId, MessageBodyClassName FROM Ens.MessageHeader WHERE SessionId = ? AND TargetConfigName = ? ORDER BY ID", sessionId, item)
        While rs.%Next() {
            Set cls = rs.%Get("MessageBodyClassName"), body = rs.%Get("MessageBodyId")
            Continue:(cls="")||(body="")||$DATA(bodies(cls, body))
            Continue:'..IsHL7(cls)
            Set bodies(cls, body) = "", out = out _ $LISTBUILD(rs.%Get("ID"))
        }
    } Catch ex {
        Set out = ""
    }
    Quit out
}

ClassMethod IsHL7(class As %String) As %Boolean
{
    Set is = 0
    Try { Set is = $CLASSMETHOD(class, "%Extends", "EnsLib.HL7.Message") } Catch inner { Set is = 0 }
    Quit is
}

/// The words to raise when an alert from the item cannot be tied to one message, or "" when it can: the session sent the item several
/// different messages, or, when the item took no HL7, the session's messages name more than one patient, so the first may be
/// another patient's. They name the messages by control id and header, which a person opens in the trace, and no patient identifier.
ClassMethod SeveralInSession(sessionId As %String, item As %String) As %String
{
    Set sent = ..SentTo(sessionId, item)
    If $LISTLENGTH(sent) > 1 {
        Quit "Session " _ sessionId _ " sent " _ $LISTLENGTH(sent) _ " different HL7 messages to " _ item _ " (" _ ..Named(sent) _ "). The alert does not say which one failed, so Shutter opens no case from it: a case could name the wrong patient. Check each in the message trace"
    }
    If $LISTLENGTH(sent) = 1 Quit ""
    Set patients = 0, seen = ""
    Try {
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID, MessageBodyId, MessageBodyClassName FROM Ens.MessageHeader WHERE SessionId = ? ORDER BY ID", sessionId)
        While rs.%Next() {
            Set cls = rs.%Get("MessageBodyClassName"), body = rs.%Get("MessageBodyId")
            Continue:(cls="")||(body="")||$DATA(bodies(cls, body))
            Continue:'..IsHL7(cls)
            Set bodies(cls, body) = "", patient = ..PatientOf($CLASSMETHOD(cls, "%OpenId", body))
            Continue:patient=""
            If '$DATA(names(patient)) Set names(patient) = "", patients = patients + 1, seen = seen _ $LISTBUILD(rs.%Get("ID"))
        }
    } Catch ex {
        Set patients = 0
    }
    If patients > 1 {
        Quit "Session " _ sessionId _ " holds HL7 messages for " _ patients _ " patients (" _ ..Named(seen) _ "), and " _ item _ " was sent none of them as HL7. The alert does not say which one failed, so Shutter opens no case from it: a case could name the wrong patient. Check each in the message trace"
    }
    Quit ""
}

/// Headers as "control id in header n", up to ten of them, for the words above.
ClassMethod Named(headers As %List) As %String
{
    Set out = ""
    For i = 1:1:$LISTLENGTH(headers) {
        If i > 10 Set out = out _ ", and " _ ($LISTLENGTH(headers) - 10) _ " more" Quit
        Set h = ##class(Ens.MessageHeader).%OpenId($LIST(headers, i))
        Set out = out _ $SELECT(out = "": "", 1: ", ") _ $SELECT($ISOBJECT(h): ..ControlOf(h), 1: "") _ " in header " _ $LIST(headers, i)
    }
    Quit out
}

/// The message's MSH-10, by position, so it needs no schema; "" when it cannot be read.
ClassMethod ControlOf(header As Ens.MessageHeader) As %String
{
    Set control = ""
    Try {
        Set msg = $CLASSMETHOD(header.MessageBodyClassName, "%OpenId", header.MessageBodyId)
        If $ISOBJECT(msg) Set control = msg.GetValueAt("1:10")
    } Catch ex {
        Set control = ""
    }
    Quit control
}

/// The patient the message names: PID-3's first repetition, read by position with no schema; "" when it names none.
ClassMethod PatientOf(msg As EnsLib.HL7.Message) As %String
{
    If '$ISOBJECT(msg) Quit ""
    Set patient = ""
    For i = 2:1 {
        Set seg = msg.GetSegmentAt(i)
        Quit:'$ISOBJECT(seg)
        If seg.GetValueAt(0) = "PID" Set patient = $ZSTRIP($PIECE($PIECE(seg.GetValueAt(3), "~", 1), "^", 1), "<>W") Quit
    }
    Quit patient
}

/// The service a session began at: the route a case names, whichever message it carries. The header given when the session has no HL7 first header.
ClassMethod RouteOfSession(sessionId As %String, header As Ens.MessageHeader) As %String
{
    Set first = ..HL7HeaderOfSession(sessionId, .none)
    Quit $SELECT($ISOBJECT(first): first.SourceConfigName, 1: header.SourceConfigName)
}

/// The site hears of it, once for a session and item: a warning here, and an alert to PassTo. This item takes the Ens.Alert name, so
/// the engine's own SendAlert would come back here: it goes to the consumer directly.
Method SaySeveral(sessionId As %String, item As %String, words As %String)
{
    If ..SaidSeveral(sessionId, item) {
        $$$TRACE("Alert from " _ item _ " for session " _ sessionId _ ": several messages, said already")
        Quit
    }
    Do ..MarkSaidSeveral(sessionId, item)
    $$$LOGWARNING(words)
    If ..PassTo = "" Quit
    Set alert = ##class(Ens.AlertRequest).%New($LISTBUILD(item, $EXTRACT(words, 1, 2000)))
    Set alert.SessionId = sessionId
    Set sc = ..SendRequestAsync(..PassTo, alert, 0, "pass")
    If $$$ISERR(sc) $$$LOGWARNING("The alert could not be passed on to " _ ..PassTo _ ": " _ $SYSTEM.Status.GetErrorText(sc))
}

/// The failure as the alert's words tell it: a receiver's AE or AR a rejection, ahead of the words for a connection; a connection
/// that never opened a failed delivery, as is an HTTP 503; a timeout or no answer an uncertain outcome; any other reject, a NACK or
/// an HTTP 4xx a rejection. Anything else says nothing about delivery, so it is an uncertain outcome with unread true: words this
/// method does not know (a site's own class, a queue-wait alert on a message still being tried), and a connection lost after the
/// frame went, which the receiver may hold. Never "not delivered" on a guess.
ClassMethod Classify(text As %String, Output unread As %Boolean) As %String
{
    Set t = $ZCONVERT(text, "L"), unread = 0
    If $MATCH(t, ".*\b(ae|ar)\b.*") Quit "rejected"
    If (t [ "erroutconnectionlost") || (t [ "lost hl7 read connection") Set unread = 1 Quit "uncertain_outcome"
    // A connection that never opened: nothing was sent, so nothing was refused by the receiver.
    If (t [ "connection refused") || (t [ "connect failed") || (t [ "unable to connect") || (t [ "no route") || (t [ "unable to open tcp") || (t [ "connect timeout") || (t [ "errouttconnectexpired") || (t [ "erroutconnectexpired") Quit "delivery_failed"
    If (t [ "timeout") || (t [ "timed out") || (t [ "no response") || (t [ "did not answer") || (t [ "did not respond") || (t [ "uncertain") Quit "uncertain_outcome"
    If (t [ "reject") || (t [ "refused by") || (t [ "nack") Quit "rejected"
    Set status = ..HttpStatusIn(text)
    If $EXTRACT(status, 1) = "4" Quit "rejected"
    If status = 503 Quit "delivery_failed"
    Set unread = 1
    Quit "uncertain_outcome"
}

/// Whether the alert is the engine's own queue alert (QueueWaitAlert or QueueCountAlert, the setting's name leading its
/// words) on a message whose header to the alerting item is still Created, Queued or Delivered: the engine is still trying
/// it, nothing failed, so no case is opened. A queue alert on a message that has since ended Error or Suspended goes on as
/// before. Any other alert is never judged by the header's status, since the engine may raise it before it marks the header.
ClassMethod EngineHolds(text As %String, status As %String) As %Boolean
{
    Quit:'$MATCH($PIECE(text, ":", 1), "Queue(Wait|Count)Alert") 0
    Quit $LISTFIND($LISTBUILD("Created", "Queued", "Delivered"), ##class(Shutter.Util.EngineRead).StatusWord(status)) > 0
}

/// The HTTP status the alert's text names ("HTTP 503", "status 503", "HTTP/1.1 503"), else "".
ClassMethod HttpStatusIn(text As %String) As %String
{
    Set e = 0, m = ""
    Set p = $LOCATE(text, "(?i)(?:HTTP(?:/[0-9.]+)?|status)[ :]+([1-5][0-9][0-9])\b", 1, e, m)
    If 'p Quit ""
    Quit $EXTRACT(m, $LENGTH(m) - 2, $LENGTH(m))
}

/// The forward for an alert's message: the header, its service as the route, the alerting item as the receiver, and the
/// failure from the alert's words, with reason code "alert", or "alert_unread" when Classify did not know them.
ClassMethod ForwardFromAlert(alert As Ens.AlertRequest, header As Ens.MessageHeader, receiver As %String) As Shutter.Intake.Forward
{
    Set f = ##class(Shutter.Intake.Forward).%New()
    Set f.HeaderId = header.%Id()
    Set f.Route = header.SourceConfigName
    Set f.Receiver = receiver
    Set f.FailureKind = ..Classify(alert.AlertText, .unread)
    Set f.FailureOutcome = $CASE(f.FailureKind, "uncertain_outcome": "uncertain", "rejected": "rejected", : "error")
    Set status = ..HttpStatusIn(alert.AlertText)
    If status '= "" Set f.FailureHttpStatus = +status
    Set f.FailureReasonCode = $SELECT(unread: "alert_unread", 1: "alert")
    Set when = ""
    // The engine's AlertTime is a UTC timestamp ("2026-11-02 19:39:34.123"); a $HOROLOG value is read as one too.
    Try { Set when = $SELECT(alert.AlertTime = "": "", alert.AlertTime [ "-": $EXTRACT(alert.AlertTime, 1, 19), 1: $ZDATETIME(alert.AlertTime, 3, 1)) } Catch ex { Set when = "" }
    Set f.FailureText = $EXTRACT("Alert from " _ alert.SourceConfigName _ $SELECT(when '= "": " at " _ when _ " UTC", 1: "") _ ": " _ alert.AlertText, 1, 2000)
    Quit f
}

/// How long a pending mark stands without an answer, in seconds: ten minutes, well past the forwarder's call.
Parameter PENDINGSECONDS = 600;

/// Whether Shutter already took this session's failure at this item (kept a day). No item given: at any item.
ClassMethod Seen(sessionId As %String, source As %String = "") As %Boolean
{
    If source = "" Quit $DATA(^Shutter.AlertIntake("seen", sessionId)) > 0
    Quit $DATA(^Shutter.AlertIntake("seen", sessionId, source)) > 0
}

ClassMethod MarkSeen(sessionId As %String, source As %String)
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds()
    Set ^Shutter.AlertIntake("seen", sessionId, source) = now
    Do ..DropOlder("seen", now, 86400)
}

/// Whether this session's failure at this item is out with the forwarder and unanswered: a mark younger than
/// PENDINGSECONDS. No item given: at any item.
ClassMethod Pending(sessionId As %String, source As %String = "") As %Boolean
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds(), one = source, found = 0
    If source '= "" Quit (now - $GET(^Shutter.AlertIntake("pending", sessionId, source), 0)) < ..#PENDINGSECONDS
    For {
        Set one = $ORDER(^Shutter.AlertIntake("pending", sessionId, one)) Quit:one=""
        If (now - ^Shutter.AlertIntake("pending", sessionId, one)) < ..#PENDINGSECONDS Set found = 1 Quit
    }
    Quit found
}

ClassMethod MarkPending(sessionId As %String, source As %String)
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds()
    Set ^Shutter.AlertIntake("pending", sessionId, source) = now
    Do ..DropOlder("pending", now, ..#PENDINGSECONDS)
}

/// The forward's outcome for a session and item: an answer without Error marks the pair seen; a refusal (Error set) or no
/// answer at all drops the pending mark, so that item's next alert forwards again. No item given: every pending item of
/// the session. Returns whether Shutter took the message.
ClassMethod ForwardAnswered(sessionId As %String, forwarded As Shutter.Intake.Forwarded = "", source As %String = "") As %Boolean
{
    Set taken = $ISOBJECT(forwarded) && (forwarded.Error = "")
    Set one = "", only = source
    For {
        Set one = $SELECT(only '= "": only, 1: $ORDER(^Shutter.AlertIntake("pending", sessionId, one))) Quit:one=""
        Kill ^Shutter.AlertIntake("pending", sessionId, one)
        If taken Do ..MarkSeen(sessionId, one)
        Quit:only'=""
    }
    Quit taken
}

/// Whether the several-messages alert was raised for this session and item (kept a day).
ClassMethod SaidSeveral(sessionId As %String, item As %String) As %Boolean
{
    Quit $DATA(^Shutter.AlertIntake("several", sessionId, item)) > 0
}

ClassMethod MarkSaidSeveral(sessionId As %String, item As %String)
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds()
    Set ^Shutter.AlertIntake("several", sessionId, item) = now
    Do ..DropOlder("several", now, 86400)
}

/// Whether this control id at this item is the message handed to Shutter for the session (kept a day): the acknowledgement feed reads it.
ClassMethod Handed(sessionId As %String, item As %String, control As %String) As %Boolean
{
    Quit $DATA(^Shutter.AlertIntake("handed", sessionId, item _ "|" _ control)) > 0
}

ClassMethod MarkHanded(sessionId As %String, item As %String, control As %String)
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds()
    Set ^Shutter.AlertIntake("handed", sessionId, item _ "|" _ control) = now
    Do ..DropOlder("handed", now, 86400)
}

/// Whether this delivery, by its header, is the one handed to Shutter for the session at this item (kept a day, beside the
/// control id): a resend is a header of its own, so what the receiver says of it later is not taken for the first one's.
ClassMethod HandedHeader(sessionId As %String, item As %String, headerId As %String) As %Boolean
{
    Quit $DATA(^Shutter.AlertIntake("handed", sessionId, item _ "|header|" _ headerId)) > 0
}

/// failed: the engine had not completed it when it was handed on, so a completion later is another delivery of this header
/// (Suspended Messages' Resubmit, or the engine's own retry).
ClassMethod MarkHandedHeader(sessionId As %String, item As %String, headerId As %String, failed As %Boolean = 0)
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds()
    Set ^Shutter.AlertIntake("handed", sessionId, item _ "|header|" _ headerId) = now
    If failed Set ^Shutter.AlertIntake("handed", sessionId, item _ "|failed|" _ headerId) = now
    Do ..DropOlder("handed", now, 86400)
}

/// Whether a header handed to Shutter as failed has since completed: the receiver took it on a later try. Told once, so the
/// same refusal again adds nothing.
ClassMethod TakenSince(sessionId As %String, item As %String, header As Ens.MessageHeader) As %Boolean
{
    Set key = item _ "|failed|" _ header.%Id()
    If (header.Status '= 9) || '$DATA(^Shutter.AlertIntake("handed", sessionId, key)) Quit 0
    Kill ^Shutter.AlertIntake("handed", sessionId, key)
    Quit 1
}

/// Marks a header as a delivery later than the one with the case, so every different refusal of it is said.
ClassMethod MarkLater(sessionId As %String, item As %String, headerId As %String)
{
    Set ^Shutter.AlertIntake("handed", sessionId, item _ "|later|" _ headerId) = ##class(Shutter.Util.Time).EpochSeconds()
}

ClassMethod Later(sessionId As %String, item As %String, headerId As %String) As %Boolean
{
    Quit $DATA(^Shutter.AlertIntake("handed", sessionId, item _ "|later|" _ headerId)) > 0
}

/// Marks that the acknowledgement feed has refused this delivery once, in the words its case has or that came with it.
ClassMethod MarkRefused(sessionId As %String, item As %String, headerId As %String)
{
    Set ^Shutter.AlertIntake("handed", sessionId, item _ "|refused|" _ headerId) = ##class(Shutter.Util.Time).EpochSeconds()
}

ClassMethod Refused(sessionId As %String, item As %String, headerId As %String) As %Boolean
{
    Quit $DATA(^Shutter.AlertIntake("handed", sessionId, item _ "|refused|" _ headerId)) > 0
}

/// Whether a later delivery's refusal has no case yet, and marks that it has: by its header, and by when the engine completed it,
/// since a resubmit delivers the same header again. The process on an answer feed asks (Shutter.Intake.AckProcess).
ClassMethod FirstCased(sessionId As %String, item As %String, headerId As %String, completed As %String) As %Boolean
{
    Set key = item _ "|cased|" _ headerId _ "|" _ completed
    If $DATA(^Shutter.AlertIntake("handed", sessionId, key)) Quit 0
    Set ^Shutter.AlertIntake("handed", sessionId, key) = ##class(Shutter.Util.Time).EpochSeconds()
    Quit 1
}

/// Takes that mark back, for a forward Shutter did not take.
ClassMethod ForgetCased(sessionId As %String, item As %String, headerId As %String)
{
    Set prefix = item _ "|cased|" _ headerId _ "|", key = prefix
    // The mark of a delivery the engine never completed ends at the prefix itself.
    Kill ^Shutter.AlertIntake("handed", sessionId, prefix)
    For {
        Set key = $ORDER(^Shutter.AlertIntake("handed", sessionId, key)) Quit:$EXTRACT(key,1,$LENGTH(prefix))'=prefix
        Kill ^Shutter.AlertIntake("handed", sessionId, key)
    }
}

/// Whether any delivery of the session at this item was handed over with its header on record: none was by a release before 1.5.3.
ClassMethod HeadersKept(sessionId As %String, item As %String) As %Boolean
{
    Set prefix = item _ "|header|"
    Quit $EXTRACT($ORDER(^Shutter.AlertIntake("handed", sessionId, prefix)), 1, $LENGTH(prefix)) = prefix
}

/// Whether a message handed over by a release before 1.5.3, which kept no header, was delivered again since: its header was
/// made after the hand-over (Resend), or completed after it (Resubmit). A minute is left for the hand-over's own delivery.
ClassMethod LaterThanHanded(sessionId As %String, item As %String, control As %String, header As Ens.MessageHeader) As %Boolean
{
    Set handed = $GET(^Shutter.AlertIntake("handed", sessionId, item _ "|" _ control), $GET(^Shutter.AlertIntake("seen", sessionId, item)))
    If handed = "" Quit 0
    // The mark's clock is the time zone's own or UTC, whichever EpochSeconds keeps: both are read as ages.
    Set age = ##class(Shutter.Util.Time).EpochSeconds() - handed, now = $ZTIMESTAMP
    Set made = ..AgeOf(header.TimeCreated, now), done = ..AgeOf(header.TimeProcessed, now)
    Quit ((made '= "") && (made < age)) || ((header.Status = 9) && (done '= "") && (done < (age - 60)))
}

/// How many seconds ago a message header's time (UTC) was, or "".
ClassMethod AgeOf(time As %String, now As %String) As %Integer [ Private ]
{
    Quit:time="" ""
    Set h = $ZDATETIMEH($PIECE(time, "."), 3, 1, , , , , , , "")
    Quit:h="" ""
    Quit ((now - h) * 86400) + $PIECE(now, ",", 2) - $PIECE(h, ",", 2)
}

/// Whether the acknowledgement feed has not said this in the last day, and marks it said. session is the message's, or "" for
/// an acknowledgement that names no message, kept by the day it was said; key holds the message, the code and the words.
ClassMethod FirstSaid(session As %String, item As %String, key As %String) As %Boolean
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds(), key = item _ "|" _ key
    If session '= "" {
        If (now - $GET(^Shutter.AlertIntake("acksaid", session, key), 0)) < 86400 Quit 0
        Set ^Shutter.AlertIntake("acksaid", session, key) = now
        Do ..DropOlder("acksaid", now, 86400)
        Quit 1
    }
    For day = +$HOROLOG, $HOROLOG - 1 { If (now - $GET(^Shutter.AlertIntake("ackday", day, key), 0)) < 86400 Set now = "" Quit }
    If now = "" Quit 0
    Set ^Shutter.AlertIntake("ackday", +$HOROLOG, key) = now
    Do ..DropOlder("ackday", now, 86400)
    Quit 1
}

/// How many refusals of one receiver are alerted one by one in BURSTSECONDS; the rest of that time's go into one alert.
Parameter BURST = 10;

Parameter BURSTSECONDS = 600;

/// How long a repeat that could be another message's waits to be counted in an alert: a receiver may repeat one all day.
Parameter REPEATSECONDS = 3600;

/// Whether one more alert for the receiver goes out by itself. last is set for the last one that does in this time.
ClassMethod AlertsNow(item As %String, Output last As %Boolean) As %Boolean
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds(), last = 0
    Set burst = $GET(^Shutter.AlertIntake("ackburst", item)), n = $LISTGET(burst, 2, 0)
    If (now - $LISTGET(burst, 1, 0)) '< ..#BURSTSECONDS Set burst = $LISTBUILD(now), n = 0
    If n >= ..#BURST Quit 0
    Set ^Shutter.AlertIntake("ackburst", item) = $LISTBUILD($LIST(burst, 1), n + 1), last = (n + 1) = ..#BURST
    Quit 1
}

/// Keeps a refusal for the receiver's next bundled alert, and writes it to the event log now. The bundle is due when the
/// soonest of what it holds is.
ClassMethod Hold(item As %String, text As %String, seconds As %Integer)
{
    Set now = ##class(Shutter.Util.Time).EpochSeconds(), due = now + seconds
    Lock +^Shutter.AlertIntake("ackheld", item):5
    Set held = $GET(^Shutter.AlertIntake("ackheld", item)), n = $LISTGET(held, 1, 0)
    If n, $LIST(held, 2) < due Set due = $LIST(held, 2)
    Set ^Shutter.AlertIntake("ackheld", item) = $LISTBUILD(n + 1, due, $SELECT(n: $LIST(held, 3), 1: ##class(Shutter.Util.Time).NowUTC()))
    // Fifty different texts are enough to tell what is going on; the count holds the rest.
    Set text = $EXTRACT(text, 1, 400), key = $SYSTEM.Encryption.Base64Encode($SYSTEM.Encryption.SHA1Hash($ZCONVERT(text, "O", "UTF8")))
    Set known = $DATA(^Shutter.AlertIntake("ackheld", item, key)), kinds = $GET(^Shutter.AlertIntake("ackheld", item, 0), 0)
    If known || (kinds < 50) {
        Set ^Shutter.AlertIntake("ackheld", item, key) = $LISTBUILD($LISTGET($GET(^Shutter.AlertIntake("ackheld", item, key)), 1, 0) + 1, text)
        If 'known Set ^Shutter.AlertIntake("ackheld", item, 0) = kinds + 1
    }
    Lock -^Shutter.AlertIntake("ackheld", item)
    Do ##class(Ens.Util.Log).LogWarning($CLASSNAME(), "Hold", "Kept for the next alert on " _ item _ ": " _ text)
}

/// The bundled alert's text when it is due, or "": how many refusals, and the different texts with how often each came.
ClassMethod Held(item As %String) As %String
{
    If '$DATA(^Shutter.AlertIntake("ackheld", item)) Quit ""
    Lock +^Shutter.AlertIntake("ackheld", item):5
    Set text = ..HeldText(item)
    Lock -^Shutter.AlertIntake("ackheld", item)
    Quit text
}

ClassMethod HeldText(item As %String) As %String [ Private ]
{
    Set held = $GET(^Shutter.AlertIntake("ackheld", item))
    If (held = "") || (##class(Shutter.Util.Time).EpochSeconds() < $LISTGET(held, 2)) Quit ""
    Set text = $LIST(held, 1) _ " more refusal(s) from " _ item _ " since " _ $LIST(held, 3) _ ", not raised one by one; each is in this namespace's event log.", shown = 0, key = 0
    For kind = 1:1:8 {
        Set key = $ORDER(^Shutter.AlertIntake("ackheld", item, key), 1, one) Quit:key=""
        Set text = text _ $CHAR(10) _ $LIST(one, 1) _ " x " _ $LIST(one, 2), shown = shown + $LIST(one, 1)
    }
    If $LIST(held, 1) > shown Set text = text _ $CHAR(10) _ ($LIST(held, 1) - shown) _ " more with other words"
    Kill ^Shutter.AlertIntake("ackheld", item)
    Quit text
}

/// Sessions are numbered upwards, so the oldest entries come first: drop the kind's entries older than the age, session by
/// session, stopping at the first session with a younger entry. A session's entry from before items were kept is a list
/// with the time second, and goes the same way.
ClassMethod DropOlder(kind As %String, now As %Integer, age As %Integer) [ Private ]
{
    Set k = ""
    For {
        Set k = $ORDER(^Shutter.AlertIntake(kind, k)) Quit:k=""
        If $DATA(^Shutter.AlertIntake(kind, k)) # 2 {
            If (now - $LISTGET(^Shutter.AlertIntake(kind, k), 2, 0)) < age Quit
            Kill ^Shutter.AlertIntake(kind, k)
            Continue
        }
        Set young = 0, item = ""
        For {
            Set item = $ORDER(^Shutter.AlertIntake(kind, k, item)) Quit:item=""
            If (now - ^Shutter.AlertIntake(kind, k, item)) < age { Set young = 1 } Else { Kill ^Shutter.AlertIntake(kind, k, item) }
        }
        If young Quit
    }
}

Storage Default
{
<Data name="AlertProcessDefaultData">
<Subscript>"AlertProcess"</Subscript>
<Value name="1">
<Value>ForwarderTarget</Value>
</Value>
<Value name="2">
<Value>PassTo</Value>
</Value>
<Value name="3">
<Value>Receivers</Value>
</Value>
</Data>
<DefaultData>AlertProcessDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
