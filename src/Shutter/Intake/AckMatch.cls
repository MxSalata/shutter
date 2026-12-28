/// An application acknowledgement that arrives on its own feed (docs/INSTALL.md 9.9; CONTRACTS 11, v1.43): some receivers take a
/// message with a commit ACK on the connection and answer AE or AR later, as a message of their own, to a service in the
/// sending namespace. The engine has already completed that message by then, so nothing else in Shutter hears of it. The process on
/// that feed (Shutter.Intake.AckProcess, or a site's own, as tests/e2e/onboard_site/OnbAck.AckProcess.cls was before there was one)
/// asks here what each message the feed brings needs, and sends the forward it gets to the forwarder; the service in front of it
/// needs IgnoreInboundAck 0 and AckMode Never. A positive code does nothing. A code that names no message it can find is a
/// problem to raise, since that failure has no case. An acknowledgement that never comes is seen by Shutter.Util.AnswerIndex.
Class Shutter.Intake.AckMatch
{

/// How many of the newest messages to the receiver are read when looking for the one an acknowledgement names: IRIS keeps no
/// index on a message's control id, so a feed slower than this many messages gets the problem, and a larger lookback.
Parameter LOOKBACK = 5000;

/// The acknowledgement's MSA-1 in upper case, MSA-2 and its words (MSA-3, else ERR-8), read by position, so it needs no schema. False: there is no MSA.
ClassMethod ReadAck(ack As EnsLib.HL7.Message, Output code As %String, Output control As %String, Output words As %String) As %Boolean
{
    Set (code, control, words) = "", found = 0, err = ""
    If '$ISOBJECT(ack) Quit 0
    For i = 2:1 {
        Set seg = ack.GetSegmentAt(i)
        Quit:'$ISOBJECT(seg)
        Set name = seg.GetValueAt(0)
        If (name = "MSA") && 'found {
            Set found = 1, code = $ZCONVERT($ZSTRIP(seg.GetValueAt(1), "<>W"), "U"), control = $ZSTRIP(seg.GetValueAt(2), "<>W"), words = seg.GetValueAt(3)
        } ElseIf (name = "ERR") && (err = "") {
            Set err = seg.GetValueAt(8)
        }
    }
    If words = "" Set words = err
    Quit found
}

/// The header of the newest message sent to the receiver whose MSH-10 is the control id, or "". other is the header of an
/// earlier, different message under the same control id among those read, or "": a sender that uses its ids again leaves an
/// acknowledgement that could answer either, and either could be another patient's. A resend of the found message (the same
/// body, the same text, or the same patient in the same session, as an edited resend is) is not a different one.
/// The control ids already read are kept in this process's own memory, so a refusal opens only the bodies that are new since the
/// last one; opened is how many it had to. A header that carries another body since (a resubmit, edited) is read again.
ClassMethod FindSent(control As %String, receiver As %String, lookback As %Integer = "", Output other As %String, Output opened As %Integer) As Ens.MessageHeader
{
    Set other = "", opened = 0
    If (control = "") || (receiver = "") Quit ""
    If +lookback < 1 Set lookback = ..#LOOKBACK
    Set found = "", first = "", oldest = "", read = 0
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP " _ (+lookback) _ " ID, MessageBodyId, MessageBodyClassName FROM Ens.MessageHeader WHERE TargetConfigName = ? ORDER BY ID DESC", receiver)
    While rs.%Next() {
        Set id = rs.%Get("ID"), cls = rs.%Get("MessageBodyClassName"), body = rs.%Get("MessageBodyId"), read = read + 1, oldest = id
        Continue:cls=""
        Set known = $GET(^||Shutter.AckMatch(receiver, id))
        If known '= $LISTBUILD(cls, body, $LISTGET(known, 3)) {
            // Not read yet, or not with this body. One that cannot be opened now is not kept, so it is tried again.
            Continue:'$CLASSMETHOD("Shutter.Intake.AlertProcess","IsHL7",cls)
            Set msg = $CLASSMETHOD(cls, "%OpenId", body), opened = opened + 1
            Continue:'$ISOBJECT(msg)
            Set known = $LISTBUILD(cls, body, msg.GetValueAt("1:10")), ^||Shutter.AckMatch(receiver, id) = known
        }
        Continue:$LISTGET(known,3)'=control
        Set msg = $CLASSMETHOD(cls, "%OpenId", body)
        Continue:'$ISOBJECT(msg)
        If '$ISOBJECT(found) {
            Set found = ##class(Ens.MessageHeader).%OpenId(id), first = msg
            Quit:'$ISOBJECT(found)
            Continue
        }
        If '..SameMessage(found, first, ##class(Ens.MessageHeader).%OpenId(id), msg) Set other = id Quit
    }
    // What the lookback no longer reaches is forgotten; a read that stopped early has not seen the oldest.
    If read = +lookback {
        Set id = ""
        For { Set id = $ORDER(^||Shutter.AckMatch(receiver, id)) Quit:(id="")||(id>=oldest)  Kill ^||Shutter.AckMatch(receiver, id) }
    }
    Quit found
}

/// Whether two headers with one control id carry one message: one body or one text, or one patient in one session, or one
/// patient and one message type (a sender's own resend, with a new time): whichever is meant, the patient is right.
ClassMethod SameMessage(headerA As Ens.MessageHeader, a As EnsLib.HL7.Message, headerB As Ens.MessageHeader, b As EnsLib.HL7.Message) As %Boolean [ Private ]
{
    If (headerA.MessageBodyId = headerB.MessageBodyId) && (headerA.MessageBodyClassName = headerB.MessageBodyClassName) Quit 1
    Set ap = "Shutter.Intake.AlertProcess", patient = $CLASSMETHOD(ap, "PatientOf", a)
    If (patient '= "") && (patient = $CLASSMETHOD(ap, "PatientOf", b)) && ((headerA.SessionId = headerB.SessionId) || (a.GetValueAt("1:9") = b.GetValueAt("1:9"))) Quit 1
    Quit a.OutputToString() = b.OutputToString()
}

/// The forward for a negative acknowledgement, as a process on the feed sends it (kind rejected, reason ack_ and the code), or "".
/// AA and CA give "" and no problem. AE, AR, CE and CR look for the message by MSA-2 among those sent to the receiver: the forward
/// names that message, so a transform on the route is not lost, with the session's service as its route. problem says why there is no forward
/// for one that needed it, and is for the site to raise. session is the completion key: pending and seen marks are the alert intake's
/// (Shutter.Intake.AlertProcess), so one delivery at one receiver reaches Shutter once, by whichever route comes first. Those marks are
/// per session and receiver, so a negative code for another message of a session already handed on gets no case, and the problem
/// names it. So does one that could answer two different messages: a case could name the wrong patient.
/// A refusal of a later delivery of the same message (it failed, was sent again and taken, and is refused now) is a problem too,
/// unless laterCase is set: then it gets a forward of its own, once for that delivery, and no problem beside it. Its sender tells
/// NotTaken when Shutter did not take that forward.
ClassMethod ForwardFor(ack As EnsLib.HL7.Message, receiver As %String, Output problem As %String, Output session As %String, lookback As %Integer = "", laterCase As %Boolean = 0) As Shutter.Intake.Forward
{
    Set f = ..Answer(ack, receiver, .problem, .session, lookback, laterCase)
    // Not beside a forward: the caller sends that and reads no problem, so the bundle waits for the next acknowledgement.
    If '$ISOBJECT(f) Set problem = ..WithHeld(problem, receiver)
    Quit f
}

/// What a refusal is counted under when the feed's process names no receiver.
Parameter NORECEIVER = "(no receiver)";

/// As ForwardFor, for a feed that several receivers answer on (receivers: item names, by commas): the control id says which of
/// them the acknowledgement is from. One that was sent to more than one of them, or to none, gives no forward, and the problem
/// says so. receiver is the one found, for the completion key.
ClassMethod ForwardForAny(ack As EnsLib.HL7.Message, receivers As %String, Output problem As %String, Output session As %String, Output receiver As %String, lookback As %Integer = "", laterCase As %Boolean = 0) As Shutter.Intake.Forward
{
    Set (problem, session, receiver) = "", names = ..Names(receivers), all = $SELECT(names = "": ..#NORECEIVER, 1: $LISTTOSTRING(names, ", "))
    If $LISTLENGTH(names) = 1 {
        Set receiver = all
        Quit ..ForwardFor(ack, receiver, .problem, .session, lookback, laterCase)
    }
    Set read = ..ReadAck(ack, .code, .control, .words)
    If 'read || '$LISTFIND($LISTBUILD("AE", "AR", "CE", "CR"), code) {
        // Nothing here depends on which receiver it is from.
        Do ..Answer(ack, all, .problem, .session, lookback)
    } ElseIf names = "" {
        Set problem = ..Say(all, "", "noreceiver", code, "", "A refusal (" _ code _ ") came on an acknowledgement feed whose process names no receiver, so it can't be matched to a message and has no case. Set Receiver to the item that delivers")
    } Else {
        Set hits = ""
        For i = 1:1:$LISTLENGTH(names) {
            Set sent = ..FindSent(control, $LIST(names, i), lookback)
            If $ISOBJECT(sent) Set hits = hits _ $LISTBUILD(sent.%Id() _ "|" _ $LIST(names, i))
        }
        If $LISTLENGTH(hits) = 1 {
            Set receiver = $PIECE($LIST(hits, 1), "|", 2, *)
            Set f = ..Answer(ack, receiver, .problem, .session, lookback, laterCase)
        } ElseIf hits = "" {
            Set problem = ..Say(all, "", "none|" _ control, code, words, "A " _ code _ $SELECT(control = "": " names no control id, so Shutter can't tell which message it refuses and has no case for it: ", 1: " names the control id '" _ control _ "', and no message with it is among the last " _ $SELECT(+lookback > 0: +lookback, 1: ..#LOOKBACK) _ " sent to each of " _ all _ ", so Shutter has no case for it: "))
        } Else {
            Set where = ""
            For i = 1:1:$LISTLENGTH(hits) { Set where = where _ $SELECT(i = 1: "", 1: ", ") _ $PIECE($LIST(hits, i), "|", 2, *) _ " in header " _ $PIECE($LIST(hits, i), "|") }
            Set problem = ..Say(all, "", "several|" _ where, code, words, "A " _ code _ " names the control id '" _ control _ "', which more than one receiver of this feed was sent (" _ where _ "). It does not say which of them refuses, so Shutter opens no case from it. Check each in the message trace: ", 1)
        }
    }
    If $ISOBJECT($GET(f)) Quit f
    For i = 1:1:$LISTLENGTH(names) { Set problem = ..WithHeld(problem, $LIST(names, i)) }
    Set problem = ..WithHeld(problem, all)
    Quit ""
}

/// The names of a comma-separated list, trimmed, each once.
ClassMethod Names(list As %String) As %List [ Private ]
{
    Set names = ""
    For i = 1:1:$LENGTH(list, ",") {
        Set name = $ZSTRIP($PIECE(list, ",", i), "<>W")
        If (name '= "") && '$LISTFIND(names, name) Set names = names _ $LISTBUILD(name)
    }
    Quit names
}

/// The problem with the item's bundled alert after it, when that is due.
ClassMethod WithHeld(problem As %String, item As %String) As %String [ Private ]
{
    Set held = $CLASSMETHOD("Shutter.Intake.AlertProcess", "Held", item)
    Quit problem _ $SELECT((held = "") || (problem = ""): "", 1: $CHAR(10)) _ held
}

/// Shutter did not take the forward of a later delivery: the receiver's next word of it is handed on again.
ClassMethod NotTaken(session As %String, receiver As %String, headerId As %String)
{
    Do $CLASSMETHOD("Shutter.Intake.AlertProcess", "ForgetCased", session, receiver, headerId)
}

/// What there is to raise of a refusal, or "" when it was said in the last day or waits for the bundled alert. A refusal is
/// the message it belongs to (cause), its code and its words: when any of them differs it is another one, and is said. The
/// same again of a message Shutter knows (known) is a repeat, and adds nothing. The same again where the message isn't known,
/// for lack of a control id of its own, could be another message's: it is counted, and the count is said within the hour.
/// Past ten alerts for one receiver in ten minutes the rest are counted too, and said when the ten minutes are up. The alert
/// goes with the first acknowledgement of any kind after that; nothing is counted without an entry in the event log.
ClassMethod Say(receiver As %String, session As %String, cause As %String, code As %String, words As %String, text As %String, known As %Boolean = 0) As %String [ Private ]
{
    Set ap = "Shutter.Intake.AlertProcess", text = text _ $EXTRACT(words, 1, 200)
    If '$CLASSMETHOD(ap, "FirstSaid", session, receiver, ..SaidKey(cause, code, words)) {
        If 'known Do $CLASSMETHOD(ap, "Hold", receiver, "The same again: " _ text, $PARAMETER(ap, "REPEATSECONDS"))
        Quit ""
    }
    If '$CLASSMETHOD(ap, "AlertsNow", receiver, .last) Do $CLASSMETHOD(ap, "Hold", receiver, text, $PARAMETER(ap, "BURSTSECONDS")) Quit ""
    If last Set text = text _ $CHAR(10) _ "This is alert " _ $PARAMETER(ap, "BURST") _ " for " _ receiver _ " in ten minutes: until they are up more refusals go to this namespace's event log, and one alert then gives their number."
    Quit text
}

/// What tells one refusal from another: the message, the code and the words, whatever their length.
ClassMethod SaidKey(cause As %String, code As %String, words As %String) As %String [ Private ]
{
    Quit $SYSTEM.Encryption.Base64Encode($SYSTEM.Encryption.SHA1Hash($ZCONVERT(cause _ "|" _ code _ "|" _ words, "O", "UTF8")))
}

ClassMethod Answer(ack As EnsLib.HL7.Message, receiver As %String, Output problem As %String, Output session As %String, lookback As %Integer = "", laterCase As %Boolean = 0) As Shutter.Intake.Forward [ Private ]
{
    Set problem = "", session = ""
    If '..ReadAck(ack, .code, .control, .words) Set problem = ..Say(receiver, "", "nomsa", "", "", "A message on the acknowledgement feed has no MSA segment, so it answers nothing") Quit ""
    If (code = "AA") || (code = "CA") Quit ""
    If '$LISTFIND($LISTBUILD("AE", "AR", "CE", "CR"), code) Set problem = ..Say(receiver, "", "code|" _ control, code, words, "An acknowledgement of " _ control _ " has the code '" _ code _ "', which is neither an accept nor an error: ") Quit ""
    Set sent = ..FindSent(control, receiver, lookback, .other)
    Set ap = "Shutter.Intake.AlertProcess"
    If '$ISOBJECT(sent) {
        Set problem = ..Say(receiver, "", "none|" _ control, code, words, "A " _ code _ $SELECT(control = "": " names no control id, so Shutter can't tell which message it refuses and has no case for it: ", 1: " names the control id '" _ control _ "', and no message with it is among the last " _ $SELECT(+lookback > 0: +lookback, 1: ..#LOOKBACK) _ " sent to " _ receiver _ ", so Shutter has no case for it: "))
        Quit ""
    }
    Set session = sent.SessionId
    If other '= "" {
        Set problem = ..Say(receiver, session, "reused|" _ sent.%Id(), code, words, "A " _ code _ " names the control id '" _ control _ "', and " _ receiver _ " was sent more than one message with it (headers " _ sent.%Id() _ " and " _ other _ "). It does not say which one it answers, so Shutter opens no case from it: a case could name the wrong patient. Check each in the message trace: ")
        Quit ""
    }
    If $CLASSMETHOD(ap, "Seen", session, receiver) || $CLASSMETHOD(ap, "Pending", session, receiver) {
        Set id = sent.%Id(), handed = $CLASSMETHOD(ap, "HandedHeader", session, receiver, id)
        If 'handed && '$CLASSMETHOD(ap, "Handed", session, receiver, control) && ($LISTLENGTH($CLASSMETHOD(ap, "SentTo", session, receiver)) > 1) {
            Set problem = ..Say(receiver, session, "another|" _ id, code, words, "A " _ code _ " names the message " _ control _ " (header " _ id _ ") sent to " _ receiver _ ", and another message of session " _ session _ " was handed to Shutter already, so this one has no case: ", 1)
            Quit ""
        }
        // A later delivery of the message: a new header (Resend), or the same one completed since (Resubmit). Nothing said of an
        // earlier delivery counts for it.
        If handed { Set later = $CLASSMETHOD(ap, "TakenSince", session, receiver, sent) } Else { Set later = $CLASSMETHOD(ap, "HeadersKept", session, receiver) || $CLASSMETHOD(ap, "LaterThanHanded", session, receiver, control, sent) }
        If 'handed Do $CLASSMETHOD(ap, "MarkHandedHeader", session, receiver, id)
        If later Do $CLASSMETHOD(ap, "MarkLater", session, receiver, id)
        Set later = $CLASSMETHOD(ap, "Later", session, receiver, id)
        If later && laterCase {
            // This delivery's own case, by its header and when the engine completed it, so a second resubmit is another one.
            If $CLASSMETHOD(ap, "FirstCased", session, receiver, id, sent.TimeProcessed) Quit ..Refusal(sent, receiver, session, code, control, words)
            Set later = 0
        }
        If later {
            Set problem = ..Say(receiver, session, "later|" _ id _ "|" _ sent.TimeProcessed, code, words, "A " _ code _ " refuses the message " _ control _ " as last sent to " _ receiver _ " (header " _ id _ "). An earlier delivery of it was handed to Shutter already, so this refusal opens no case: find that message's case and read both in the message trace of session " _ session _ ": ", 1)
        } ElseIf $CLASSMETHOD(ap, "Refused", session, receiver, id) {
            Set problem = ..Say(receiver, session, "sent|" _ id, code, words, "A " _ code _ " refuses the message " _ control _ " sent to " _ receiver _ " (header " _ id _ ") again, in other words or a day later. It has had its case, so this refusal opens none: find the case and read both in the message trace of session " _ session _ ": ", 1)
        } Else {
            // The failure on the connection has the case; the feed's first refusal of that delivery is the same one, told again.
            Do $CLASSMETHOD(ap, "FirstSaid", session, receiver, ..SaidKey("sent|" _ id, code, words)), $CLASSMETHOD(ap, "MarkRefused", session, receiver, id)
            Do ##class(Ens.Util.Log).LogWarning($CLASSNAME(), "ForwardFor", "A " _ code _ " on the feed refuses the message " _ control _ " (header " _ id _ "), whose failed delivery was handed to Shutter already, so it is taken as the same failure: " _ $EXTRACT(words, 1, 200))
        }
        Quit ""
    }
    Quit ..Refusal(sent, receiver, session, code, control, words)
}

/// The forward of a refused delivery, with its marks: out with the forwarder, this message and this header handed on, and these
/// words said, since its case says them.
ClassMethod Refusal(sent As Ens.MessageHeader, receiver As %String, session As %String, code As %String, control As %String, words As %String) As Shutter.Intake.Forward [ Private ]
{
    Set ap = "Shutter.Intake.AlertProcess"
    Do $CLASSMETHOD(ap, "FirstSaid", session, receiver, ..SaidKey("sent|" _ sent.%Id(), code, words)), $CLASSMETHOD(ap, "MarkRefused", session, receiver, sent.%Id())
    Set f = ##class(Shutter.Intake.Forward).%New()
    Set f.HeaderId = sent.%Id()
    Set f.Route = $CLASSMETHOD(ap, "RouteOfSession", session, sent)
    Set f.Receiver = receiver
    Set f.FailureKind = "rejected", f.FailureOutcome = "rejected", f.FailureReasonCode = "ack_" _ code
    Set f.FailureText = $EXTRACT("The receiver's acknowledgement feed answered " _ code _ " to the message " _ control _ " sent to " _ receiver _ " (header " _ sent.%Id() _ "), which the engine had completed" _ $SELECT(words '= "": ": " _ words, 1: ""), 1, 2000)
    Do $CLASSMETHOD(ap, "MarkPending", session, receiver)
    Do $CLASSMETHOD(ap, "MarkHanded", session, receiver, control)
    Do $CLASSMETHOD(ap, "MarkHandedHeader", session, receiver, sent.%Id())
    Quit f
}

}
