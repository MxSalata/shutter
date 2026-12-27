/// An application acknowledgement on its own feed (Shutter.Intake.AckMatch; CONTRACTS 11, v1.43): reading it with no schema, which
/// codes do nothing, finding the message it answers among those sent to the receiver, the forward it gives, once, and what it says
/// when it cannot find one. tests/e2e/onboard_check.py plays it on a real production.
Class Shutter.Test.AckMatch Extends %UnitTest.TestCase
{

Parameter RECEIVER = "UT Ack Out";

Property Headers As %List;

Property Sessions As %List;

Method OnAfterAllTests() As %Status
{
    For i = 1:1:$LISTLENGTH(..Headers) {
        Set h = ##class(Ens.MessageHeader).%OpenId($LIST(..Headers, i))
        If $ISOBJECT(h) {
            Do ##class(EnsLib.HL7.Message).%DeleteId(h.MessageBodyId)
            Do ##class(Ens.MessageHeader).%DeleteId($LIST(..Headers, i))
        }
    }
    For i = 1:1:$LISTLENGTH(..Sessions) {
        Kill ^Shutter.AlertIntake("seen", $LIST(..Sessions, i)), ^Shutter.AlertIntake("pending", $LIST(..Sessions, i)), ^Shutter.AlertIntake("handed", $LIST(..Sessions, i)), ^Shutter.AlertIntake("acksaid", $LIST(..Sessions, i))
    }
    Quit $$$OK
}

/// A control id no message has, new in each run: what is said of one is said once a day.
Property NoneId As %String [ InitialExpression = {"UTNONE" _ $TRANSLATE($HOROLOG, ",") _ $RANDOM(100000)} ];

Method None() As %String
{
    Quit ..NoneId
}

/// An acknowledgement as a feed brings it, with no document type.
Method Ack(code As %String, control As %String, words As %String = "", err As %String = "") As EnsLib.HL7.Message
{
    Quit ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|APP|HOSP|OCS|HOSP|20261105000000||ACK|K1|P|2.5.1" _ $CHAR(13) _ "MSA|" _ code _ "|" _ control _ "|" _ words _ $CHAR(13) _ $SELECT(err '= "": "ERR||||E||||" _ err _ $CHAR(13), 1: ""))
}

/// A saved message and its header: from the source to the target, in the session.
Method Sent(control As %String, source As %String, target As %String, session As %String) As Ens.MessageHeader
{
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|OCS|HOSP|APP|HOSP|20261105000000||ORM^O01|" _ control _ "|P|2.5.1" _ $CHAR(13))
    Do msg.%Save()
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SessionId = session, h.SourceConfigName = source, h.TargetConfigName = target
    Set h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = msg.%Id()
    Do h.%Save()
    Set ..Headers = ..Headers _ $LISTBUILD(h.%Id()), ..Sessions = ..Sessions _ $LISTBUILD(session)
    Quit h
}

Method TestReadsAnAckWithNoSchema()
{
    Set m = "Shutter.Intake.AckMatch"
    Do $$$AssertTrue($CLASSMETHOD(m, "ReadAck", ..Ack("ae", "C1", "Not known"), .code, .control, .words), "an MSA is found")
    Do $$$AssertEquals(code _ "|" _ control _ "|" _ words, "AE|C1|Not known", "its code in upper case, its control id and its words")
    Do $CLASSMETHOD(m, "ReadAck", ..Ack("AR", "C2", "", "Closed encounter"), .code, .control, .words)
    Do $$$AssertEquals(words, "Closed encounter", "with no MSA-3, the words of ERR-8")
    Set none = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|APP|HOSP|OCS|HOSP|20261105000000||ACK|K1|P|2.5.1" _ $CHAR(13))
    Do $$$AssertNotTrue($CLASSMETHOD(m, "ReadAck", none, .code, .control, .words), "no MSA")
    Do $$$AssertNotTrue($CLASSMETHOD(m, "ReadAck", "", .code, .control, .words), "no message")
}

Method TestAPositiveCodeDoesNothing()
{
    Set m = "Shutter.Intake.AckMatch"
    For code = "AA", "CA", "aa" {
        Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack(code, ..None()), ..#RECEIVER, .problem, .session)
        Do $$$AssertNotTrue($ISOBJECT(f), code _ " gives no forward")
        Do $$$AssertEquals(problem, "", code _ " and no problem, though no such message was sent")
    }
}

Method TestWhatItCannotFindIsSaid()
{
    Set m = "Shutter.Intake.AckMatch"
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", ..None(), "Not known"), ..#RECEIVER, .problem, .session)
    Do $$$AssertNotTrue($ISOBJECT(f), "no message, no forward")
    Do $$$AssertTrue((problem [ ..None()) && (problem [ ..#RECEIVER) && (problem [ "Not known"), "and the problem names the control id, the receiver and the words: " _ problem)
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("ZZ", ..None()), ..#RECEIVER, .problem, .session)
    Do $$$AssertNotTrue($ISOBJECT(f), "an unknown code, no forward")
    Do $$$AssertTrue(problem [ "ZZ", "and it says the code: " _ problem)
    Set none = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|APP|HOSP|OCS|HOSP|20261105000000||ADT^A01|K1|P|2.5.1" _ $CHAR(13))
    Set f = $CLASSMETHOD(m, "ForwardFor", none, ..#RECEIVER, .problem, .session)
    Do $$$AssertNotTrue($ISOBJECT(f), "a message with no MSA, no forward")
    Do $$$AssertTrue(problem [ "no MSA", "and it says so: " _ problem)
}

/// An acknowledgement of another message in a session that has handed one on: the message is known, and it gets no case, so the problem names it.
Method TestAnotherMessageOfTheSessionIsSaid()
{
    Set m = "Shutter.Intake.AckMatch", ap = "Shutter.Intake.AlertProcess"
    Set session = 999997000 + $RANDOM(900), control = "UTACK" _ session
    Do ..Sent(control _ "A", "UT Router", ..#RECEIVER, session), ..Sent(control _ "B", "UT Router", ..#RECEIVER, session)
    Set first = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control _ "A", "Not known"), ..#RECEIVER, .problem, .key)
    Do $$$AssertTrue($ISOBJECT(first), "the first AE gives a forward: " _ problem)
    If '$ISOBJECT(first) Quit
    Set header = ##class(Ens.MessageHeader).%OpenId(first.HeaderId)
    Do $$$AssertEquals(##class(EnsLib.HL7.Message).%OpenId(header.MessageBodyId).GetValueAt("1:10"), control _ "A", "the message it answers, not the session's first by chance")
    Do $CLASSMETHOD(ap, "ForwardAnswered", key, ##class(Shutter.Intake.Forwarded).%New(), ..#RECEIVER)
    Set same = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control _ "A", "Not known"), ..#RECEIVER, .problem)
    Do $$$AssertNotTrue($ISOBJECT(same), "a second AE for that message gives no forward")
    Do $$$AssertEquals(problem, "", "and no problem")
    Set other = $CLASSMETHOD(m, "ForwardFor", ..Ack("AR", control _ "B", "Closed encounter"), ..#RECEIVER, .problem)
    Do $$$AssertNotTrue($ISOBJECT(other), "another message of the session gives no forward")
    Do $$$AssertTrue((problem [ (control _ "B")) && (problem [ "AR") && (problem [ "Closed encounter") && (problem [ ..#RECEIVER) && (problem [ "no case"), "and a problem naming it: " _ problem)
}

/// The forward names the message the receiver was sent, which a transform on the route may have changed, once; the receiver's other messages are not it.
Method TestFindsTheMessageAndForwardsOnce()
{
    Set m = "Shutter.Intake.AckMatch", ap = "Shutter.Intake.AlertProcess"
    Set session = 999999000 + $RANDOM(900), control = "UTACK" _ session
    Set inbound = ..Sent(control, "UT In", "UT Router", session)
    Set sent = ..Sent(control, "UT Router", ..#RECEIVER, session)
    Set other = ..Sent(control _ "X", "UT Router", ..#RECEIVER, session + 1)
    Set found = $CLASSMETHOD(m, "FindSent", control, ..#RECEIVER)
    Do $$$AssertEquals($SELECT($ISOBJECT(found): found.%Id(), 1: ""), sent.%Id(), "the header to the receiver with that control id")
    Do $$$AssertNotTrue($ISOBJECT($CLASSMETHOD(m, "FindSent", control, "UT Other Out")), "not a message to another item")
    Do $$$AssertNotTrue($ISOBJECT($CLASSMETHOD(m, "FindSent", control, ..#RECEIVER, 1)), "nor one beyond the lookback")
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "Patient not known"), ..#RECEIVER, .problem, .key)
    Do $$$AssertTrue($ISOBJECT(f), "an AE gives a forward: " _ problem)
    If '$ISOBJECT(f) Quit
    Do $$$AssertEquals(key, session, "its completion key is the session")
    Do $$$AssertEquals(f.HeaderId, sent.%Id(), "it names the message the acknowledgement answers")
    Do $$$AssertEquals(f.Route, "UT In", "and the service the session began at")
    Do $$$AssertEquals(f.Receiver, ..#RECEIVER, "the item that delivered")
    Do $$$AssertEquals(f.FailureKind _ "|" _ f.FailureOutcome _ "|" _ f.FailureReasonCode, "rejected|rejected|ack_AE", "a rejection, by that code")
    Do $$$AssertTrue((f.FailureText [ "AE") && (f.FailureText [ control) && (f.FailureText [ "Patient not known"), "the text has the code, the control id and the words: " _ f.FailureText)
    Do $$$AssertNotTrue($ISOBJECT($CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control), ..#RECEIVER, .problem)), "while it is out, a second AE gives no forward")
    Do $$$AssertEquals(problem, "", "and no problem")
    Set refused = ##class(Shutter.Intake.Forwarded).%New(), refused.Error = "HTTP 503"
    Do $CLASSMETHOD(ap, "ForwardAnswered", key, refused, ..#RECEIVER)
    Do $$$AssertTrue($ISOBJECT($CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control), ..#RECEIVER, .problem)), "a refusal leaves it open for the next one")
    Set taken = ##class(Shutter.Intake.Forwarded).%New()
    Do $CLASSMETHOD(ap, "ForwardAnswered", key, taken, ..#RECEIVER)
    Do $$$AssertNotTrue($ISOBJECT($CLASSMETHOD(m, "ForwardFor", ..Ack("AR", control), ..#RECEIVER, .problem)), "once Shutter took it, no other code forwards it again")
    Do $$$AssertTrue($CLASSMETHOD(ap, "Seen", session, ..#RECEIVER), "and the alert intake reads it as seen too")
}

/// A message for a patient, saved, with its own header in the session.
Method SentFor(control As %String, patient As %String, session As %String, time As %String = "20261105000000") As Ens.MessageHeader
{
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|OCS|HOSP|APP|HOSP|" _ time _ "||ORM^O01|" _ control _ "|P|2.5.1" _ $CHAR(13) _ "PID|1||" _ patient _ "^^^HOSP^MR" _ $CHAR(13))
    Do msg.%Save()
    Quit ..Header(msg.%Id(), session)
}

/// A header to the receiver on a stored message, as the engine's resend makes one: the same body, the same session.
Method Header(body As %String, session As %String) As Ens.MessageHeader
{
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SessionId = session, h.SourceConfigName = "UT Router", h.TargetConfigName = ..#RECEIVER
    Set h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = body
    Do h.%Save()
    Set ..Headers = ..Headers _ $LISTBUILD(h.%Id()), ..Sessions = ..Sessions _ $LISTBUILD(session)
    Quit h
}

/// A message that failed on the connection and has its case, was sent again and taken, and is refused by the application
/// afterwards: the refusal is about the second delivery, so it is said. It was dropped with no case and no alert.
Method TestARefusalAfterAResendIsSaid()
{
    Set m = "Shutter.Intake.AckMatch", ap = "Shutter.Intake.AlertProcess"
    Set session = 999995000 + $RANDOM(900), control = "UTRESENT" _ session
    Set first = ..SentFor(control, "UTPAT1", session)
    // What the alert intake leaves for the failed delivery.
    Do $CLASSMETHOD(ap, "MarkHanded", session, ..#RECEIVER, control)
    Do $CLASSMETHOD(ap, "MarkHandedHeader", session, ..#RECEIVER, first.%Id())
    Do $CLASSMETHOD(ap, "MarkSeen", session, ..#RECEIVER)
    Do $$$AssertNotTrue($ISOBJECT($CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "x"), ..#RECEIVER, .problem)), "a refusal of the delivery that has its case opens no second one")
    Do $$$AssertEquals(problem, "", "and is no problem")
    Set second = ..Header(first.MessageBodyId, session)
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "Closed encounter"), ..#RECEIVER, .problem)
    Do $$$AssertNotTrue($ISOBJECT(f), "a refusal of the resend opens no case")
    Do $$$AssertTrue((problem [ control) && (problem [ ("header " _ second.%Id())) && (problem [ "AE") && (problem [ "Closed encounter") && (problem [ "find that message's case"), "and is said, naming the resend's header: " _ problem)
    Do $$$AssertNotTrue(problem [ "UTPAT1", "with no patient in it")
    Do $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "Closed encounter"), ..#RECEIVER, .problem)
    Do $$$AssertEquals(problem, "", "once: the same refusal again adds nothing")
}

/// Two patients' messages under one control id: the acknowledgement could answer either, so there is no case and it is said.
Method TestAControlIdUsedTwiceOpensNoCase()
{
    Set m = "Shutter.Intake.AckMatch"
    Set session = 999993000 + $RANDOM(900), control = "UTTWICE" _ session
    Set older = ..SentFor(control, "UTPAT2", session), newer = ..SentFor(control, "UTPAT3", session + 1)
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "Not known"), ..#RECEIVER, .problem)
    Do $$$AssertNotTrue($ISOBJECT(f), "no case: it could name the wrong patient")
    Do $$$AssertTrue((problem [ control) && (problem [ older.%Id()) && (problem [ newer.%Id()) && (problem [ "wrong patient"), "and it names both headers: " _ problem)
    Do $$$AssertNotTrue((problem [ "UTPAT2") || (problem [ "UTPAT3"), "and neither patient")
    Do $CLASSMETHOD(m, "FindSent", control, ..#RECEIVER, 1, .other)
    Do $$$AssertEquals(other, "", "only what the lookback reads is compared")
}

/// One message sent more than once is still one: the same body or text, or an edited resend in the same session.
Method TestAResendIsNotADifferentMessage()
{
    Set m = "Shutter.Intake.AckMatch"
    Set session = 999991000 + $RANDOM(900), control = "UTSAME" _ session
    Do ..SentFor(control, "UTPAT4", session)
    Set again = ..SentFor(control, "UTPAT4", session + 1)
    Set found = $CLASSMETHOD(m, "FindSent", control, ..#RECEIVER, "", .other)
    Do $$$AssertEquals(found.%Id() _ "|" _ other, again.%Id() _ "|", "the same text again in another session is the same message, the newest one found")
    Set edited = ..SentFor(control, "UTPAT4", session + 1, "20261105000500")
    Set found = $CLASSMETHOD(m, "FindSent", control, ..#RECEIVER, 2, .other)
    Do $$$AssertEquals(found.%Id() _ "|" _ other, edited.%Id() _ "|", "and so is an edited resend in the same session")
}

/// Suspended Messages' Resubmit sends the same header again: a refusal after the receiver took it is said, once, though the
/// header is the one handed to Shutter when it failed.
Method TestARefusalAfterAResubmitIsSaid()
{
    Set m = "Shutter.Intake.AckMatch", ap = "Shutter.Intake.AlertProcess"
    Set session = 999989000 + $RANDOM(900), control = "UTRESUB" _ session
    Set h = ..SentFor(control, "UTPAT5", session)
    Set h.Status = 5
    Do h.%Save()
    Do $CLASSMETHOD(ap, "MarkHanded", session, ..#RECEIVER, control)
    Do $CLASSMETHOD(ap, "MarkHandedHeader", session, ..#RECEIVER, h.%Id(), 1)
    Do $CLASSMETHOD(ap, "MarkSeen", session, ..#RECEIVER)
    Do $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "Closed"), ..#RECEIVER, .problem)
    Do $$$AssertEquals(problem, "", "suspended still: the refusal is the one the case has")
    Set h.Status = 9
    Do h.%Save()
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "Closed"), ..#RECEIVER, .problem)
    Do $$$AssertNotTrue($ISOBJECT(f), "taken since: no second case")
    Do $$$AssertTrue((problem [ control) && (problem [ ("header " _ h.%Id())) && (problem [ "find that message's case"), "and it is said: " _ problem)
    Do $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "Closed"), ..#RECEIVER, .problem)
    Do $$$AssertEquals(problem, "", "once")
}

/// Each thing the feed has to say is said once for its message and cause, however often the receiver repeats the refusal.
Method TestEachProblemIsSaidOnce()
{
    Set m = "Shutter.Intake.AckMatch"
    Set session = 999987000 + $RANDOM(900), control = "UTONCE" _ session, none = "UTNEVER" _ session
    Do ..SentFor(control, "UTPAT6", session)
    Do ..SentFor(control, "UTPAT7", session + 1)
    For id = control, none {
        Do $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", id, "No"), ..#RECEIVER, .problem)
        Do $$$AssertTrue(problem [ id, "said: " _ problem)
        Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", id, "No"), ..#RECEIVER, .problem)
        Do $$$AssertTrue((problem = "") && '$ISOBJECT(f), "and once: " _ problem)
    }
    // A third message with the id is a new cause.
    Do ..SentFor(control, "UTPAT8", session + 2)
    Do $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "No"), ..#RECEIVER, .problem)
    Do $$$AssertTrue(problem [ control, "a newer message with the id is said again: " _ problem)
}

/// What a release before 1.5.3 handed over has no header on record: a repeated refusal just after the upgrade is no alarm.
Method TestAMarkFromAnEarlierReleaseRaisesNothing()
{
    Set m = "Shutter.Intake.AckMatch", ap = "Shutter.Intake.AlertProcess"
    Set session = 999985000 + $RANDOM(900), control = "UTOLD" _ session
    Set first = ..SentFor(control, "UTPAT9", session)
    Do $CLASSMETHOD(ap, "MarkHanded", session, ..#RECEIVER, control)
    Do $CLASSMETHOD(ap, "MarkSeen", session, ..#RECEIVER)
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "No"), ..#RECEIVER, .problem)
    Do $$$AssertTrue((problem = "") && '$ISOBJECT(f), "no alert and no case: " _ problem)
    Do ..Header(first.MessageBodyId, session)
    Do $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "No"), ..#RECEIVER, .problem)
    Do $$$AssertTrue(problem [ control, "a delivery after that is told apart again")
}

/// One patient's message sent again by its sender, with a new time and session, keeps its case; another type of message does not.
Method TestASendersOwnResendKeepsItsCase()
{
    Set m = "Shutter.Intake.AckMatch"
    Set session = 999983000 + $RANDOM(900), control = "UTSENDER" _ session
    Do ..SentFor(control, "UTPATA", session)
    Set newer = ..SentFor(control, "UTPATA", session + 1, "20261105000900")
    Set f = $CLASSMETHOD(m, "ForwardFor", ..Ack("AE", control, "No"), ..#RECEIVER, .problem)
    Do $$$AssertTrue($ISOBJECT(f) && (problem = ""), "a case: " _ problem)
    If $ISOBJECT(f) Do $$$AssertEquals(f.HeaderId, newer.%Id(), "on the newest")
}

}
