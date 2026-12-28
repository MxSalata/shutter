/// The process on a feed of application answers (Shutter.Intake.AckProcess; CONTRACTS 11 and 21): one receiver or several on one
/// feed, a refusal after a resend, a forward Shutter did not take, and what it raises beside an accept. The sends themselves
/// are proved on a production by tests/e2e/answers_check.py; what it decides is asked for here.
Class Shutter.Test.AckProcess Extends %UnitTest.TestCase
{

Parameter ONE = "UT Lab Out";

Parameter TWO = "UT Lab Two Out";

Parameter PROCESS = "Shutter.Intake.AckProcess";

Parameter MARKS = "Shutter.Intake.AlertProcess";

Property Headers As %List;

Property Sessions As %List;

Method OnBeforeOneTest(testname As %String) As %Status
{
    Do ..Forget()
    Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
    Do ..Forget()
    For i = 1:1:$LISTLENGTH(..Headers) {
        Set h = ##class(Ens.MessageHeader).%OpenId($LIST(..Headers, i))
        If $ISOBJECT(h) {
            Do ##class(EnsLib.HL7.Message).%DeleteId(h.MessageBodyId)
            Do ##class(Ens.MessageHeader).%DeleteId($LIST(..Headers, i))
        }
    }
    For i = 1:1:$LISTLENGTH(..Sessions) {
        For kind = "seen", "pending", "handed", "acksaid" { Kill ^Shutter.AlertIntake(kind, $LIST(..Sessions, i)) }
    }
    Quit $$$OK
}

/// Nothing said or held on the test's receivers is left for the next test: by one name, or by the feed's two together.
Method Forget()
{
    For item = ..#ONE, ..#TWO, ..Both(), "(no receiver)" {
        Kill ^Shutter.AlertIntake("ackburst", item), ^Shutter.AlertIntake("ackheld", item)
        Set day = ""
        For {
            Set day = $ORDER(^Shutter.AlertIntake("ackday", day)) Quit:day=""
            Set key = item
            For { Set key = $ORDER(^Shutter.AlertIntake("ackday", day, key)) Quit:$PIECE(key, "|")'=item  Kill ^Shutter.AlertIntake("ackday", day, key) }
        }
    }
}

ClassMethod Both() As %String
{
    Quit ..#ONE _ ", " _ ..#TWO
}

/// A session of this test's own, and a control id that goes with it.
Method Fresh(name As %String, Output control As %String) As %String
{
    Set session = 999800000 + $RANDOM(99000), control = "UT" _ name _ session
    Set ..Sessions = ..Sessions _ $LISTBUILD(session)
    Quit session
}

Method Ack(code As %String, control As %String, words As %String = "") As EnsLib.HL7.Message
{
    Quit ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|LAB|HOSP|OCS|HOSP|20261105000000||ACK|K1|P|2.5.1" _ $CHAR(13) _ "MSA|" _ code _ "|" _ control _ "|" _ words _ $CHAR(13))
}

/// An order sent to an item, saved with its header. body: the stored message an engine's resend carries again.
Method Sent(control As %String, item As %String, session As %String, status As %Integer = 9, body As %String = "") As Ens.MessageHeader
{
    If body = "" {
        Set msg = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|OCS|HOSP|LAB|HOSP|20261105000000||ORM^O01|" _ control _ "|P|2.5.1" _ $CHAR(13) _ "PID|1||UTPAT^^^HOSP^MR" _ $CHAR(13))
        Do msg.%Save()
        Set body = msg.%Id()
    }
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SessionId = session, h.SourceConfigName = "UT Router", h.TargetConfigName = item, h.Status = status
    Set h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = body
    Set (h.TimeCreated, h.TimeProcessed) = $ZDATETIME($ZTIMESTAMP, 3, 1, 3)
    Do h.%Save()
    Set ..Headers = ..Headers _ $LISTBUILD(h.%Id())
    Quit h
}

/// What the process makes of one message of its feed.
Method Take(ack As EnsLib.HL7.Message, Output problem As %String, Output key As %String, receivers As %String = {..#ONE}) As Shutter.Intake.Forward
{
    Quit $CLASSMETHOD(..#PROCESS, "Take", ack, receivers, 5000, .problem, .key)
}

/// Shutter's answer to a forward: taken, or refused with an error.
Method Answered(key As %String, error As %String = "") As %Boolean
{
    Set f = ##class(Shutter.Intake.Forwarded).%New()
    Set f.Error = error
    Quit $CLASSMETHOD(..#PROCESS, "Answered", key, f)
}

/// What the alert intake leaves for a delivery that failed on the connection, once Shutter has its case.
Method FailedBefore(h As Ens.MessageHeader, control As %String)
{
    Do $CLASSMETHOD(..#MARKS, "MarkHanded", h.SessionId, h.TargetConfigName, control)
    Do $CLASSMETHOD(..#MARKS, "MarkHandedHeader", h.SessionId, h.TargetConfigName, h.%Id(), h.Status '= 9)
    Do $CLASSMETHOD(..#MARKS, "MarkSeen", h.SessionId, h.TargetConfigName)
}

Method Is(f As Shutter.Intake.Forward) As %String
{
    Quit $SELECT($ISOBJECT(f): f.Receiver _ "|" _ f.HeaderId _ "|" _ f.FailureReasonCode, 1: "none")
}

/// Onboarding adds the item by these names (CONTRACTS 21).
Method TestItsSettings()
{
    Set names = ""
    For i = 1:1:$LENGTH($PARAMETER(..#PROCESS, "SETTINGS"), ",") { Set names = names _ "," _ $PIECE($PIECE($PARAMETER(..#PROCESS, "SETTINGS"), ",", i), ":") }
    Do $$$AssertEquals($EXTRACT(names, 2, *), "Receiver,Target,Lookback", "the three settings")
    Set p = $CLASSMETHOD(..#PROCESS, "%New", "UT Answers")
    Do $$$AssertEquals(p.Receiver _ "|" _ p.Target _ "|" _ p.Lookback, "|Shutter Forwarder|5000", "and their defaults")
}

Method TestARefusalIsHandedOnOnce()
{
    Set session = ..Fresh("ONCE", .control), h = ..Sent(control, ..#ONE, session)
    Do $$$AssertEquals(..Is(..Take(..Ack("AA", control), .problem)) _ "|" _ problem, "none|", "an accept ends here")
    Set f = ..Take(..Ack("AE", control, "Test not known"), .problem, .key)
    Do $$$AssertEquals(..Is(f) _ "|" _ problem, ..#ONE _ "|" _ h.%Id() _ "|ack_AE|", "a refusal is handed on")
    Do $$$AssertTrue(..Answered(key), "and Shutter took it")
    Do $$$AssertEquals(..Is(..Take(..Ack("AE", control, "Test not known"), .problem)) _ "|" _ problem, "none|", "the same again adds nothing")
}

/// The delivery failed, has its case, was sent again and taken: the application's refusal is of the second delivery. 1.5.3 raises
/// an alert for it. Here it is one case, and no alert beside it.
Method TestARefusalAfterAResendIsOneCase()
{
    Set session = ..Fresh("RESEND", .control), first = ..Sent(control, ..#ONE, session, 8)
    Do ..FailedBefore(first, control)
    Set second = ..Sent(control, ..#ONE, session, 9, first.MessageBodyId)
    Set f = ..Take(..Ack("AE", control, "Closed encounter"), .problem, .key)
    Do $$$AssertEquals(..Is(f), ..#ONE _ "|" _ second.%Id() _ "|ack_AE", "handed on, on the header of the second delivery: " _ $GET(problem))
    Do $$$AssertEquals($GET(problem), "", "and no alert beside it")
    Do $$$AssertEquals(..Is(..Take(..Ack("AE", control, "Closed encounter"), .problem)) _ "|" _ problem, "none|", "the same again while it is out: nothing")
    Do ..Answered(key)
    Do $$$AssertEquals(..Is(..Take(..Ack("AE", control, "Closed encounter"), .problem)) _ "|" _ problem, "none|", "nor once Shutter took it")
    Set f = ..Take(..Ack("AE", control, "Patient merged"), .problem)
    Do $$$AssertTrue('$ISOBJECT(f) && (problem [ "Patient merged") && (problem [ "has had its case"), "other words of it open no second case, and are said: " _ problem)
    // A third delivery is a delivery of its own.
    Set third = ..Sent(control, ..#ONE, session, 9, first.MessageBodyId)
    Do $$$AssertEquals(..Is(..Take(..Ack("AR", control, "Closed encounter"), .problem)) _ "|" _ problem, ..#ONE _ "|" _ third.%Id() _ "|ack_AR|", "a third delivery refused: its own")
}

/// The receiver refused it on the connection and says so again on the feed: one failure, one case.
Method TestRefusedOnTheConnectionAndOnTheFeedIsOneCase()
{
    Set session = ..Fresh("TWICE", .control), h = ..Sent(control, ..#ONE, session, 8)
    Do ..FailedBefore(h, control)
    For code = "AE", "AE", "AR" {
        Set f = ..Take(..Ack(code, control, "Not known"), .problem)
        Do $$$AssertNotTrue($ISOBJECT(f), code _ " of the delivery that has its case: no second one")
        If code = "AE" Do $$$AssertEquals(problem, "", "and nothing to say")
    }
}

/// Suspended Messages' Resubmit runs the same header again. Refused after that, it is a delivery of its own too, each time.
Method TestARefusalAfterAResubmitIsOneCase()
{
    Set session = ..Fresh("RESUBMIT", .control), h = ..Sent(control, ..#ONE, session, 5)
    Do ..FailedBefore(h, control)
    Do $$$AssertEquals(..Is(..Take(..Ack("AE", control, "Closed"), .problem)) _ "|" _ problem, "none|", "suspended still: the refusal is the one the case has")
    For run = 1, 2 {
        // Two times that differ whatever the clock says, written with two decimals and with one.
        Set h.Status = 9, h.TimeProcessed = $ZDATETIME($ZTIMESTAMP, 3, 1) _ $SELECT(run = 1: ".25", 1: ".5")
        Do h.%Save()
        Set f = ..Take(..Ack("AE", control, "Closed"), .problem, .key)
        Do $$$AssertEquals(..Is(f) _ "|" _ problem, ..#ONE _ "|" _ h.%Id() _ "|ack_AE|", "taken since, run " _ run _ ": handed on")
        Do:$ISOBJECT(f) ..Answered(key)
        Do $$$AssertEquals(..Is(..Take(..Ack("AE", control, "Closed"), .problem)) _ "|" _ problem, "none|", "once")
    }
}

/// A forward Shutter did not take leaves the refusal open: the receiver's next word of it is handed on again, the first
/// delivery's and a later one's.
Method TestAForwardNotTakenIsHandedOnAgain()
{
    Set session = ..Fresh("NOTTAKEN", .control)
    Set first = ..Sent(control, ..#ONE, session)
    Set f = ..Take(..Ack("AE", control, "No"), .problem, .key)
    Do $$$AssertNotTrue(..Answered(key, "HTTP 503"), "not taken")
    Set f = ..Take(..Ack("AE", control, "No"), .problem, .key)
    Do $$$AssertEquals(..Is(f), ..#ONE _ "|" _ first.%Id() _ "|ack_AE", "handed on again")
    Do ..Answered(key)
    Set second = ..Sent(control, ..#ONE, session, 9, first.MessageBodyId)
    Set f = ..Take(..Ack("AE", control, "No"), .problem, .key)
    Do $$$AssertEquals(..Is(f), ..#ONE _ "|" _ second.%Id() _ "|ack_AE", "the second delivery's refusal")
    Do $$$AssertNotTrue($CLASSMETHOD(..#PROCESS, "Answered", key, ""), "no answer at all: not taken")
    Do $$$AssertEquals(..Is(..Take(..Ack("AE", control, "No"), .problem, .key)), ..#ONE _ "|" _ second.%Id() _ "|ack_AE", "and that is handed on again too")
}

/// Several receivers answer on one feed: the message says which, by its control id, or nothing is guessed.
Method TestSeveralReceiversOnOneFeed()
{
    Set session = ..Fresh("FEED", .control), both = " " _ ..#ONE _ " ,," _ ..#TWO _ " "
    Do ..Sent(control _ "A", ..#ONE, session)
    Set b = ..Sent(control _ "B", ..#TWO, session + 1), ..Sessions = ..Sessions _ $LISTBUILD(session + 1, session + 2)
    Set f = ..Take(..Ack("AR", control _ "B", "Closed"), .problem, .key, both)
    Do $$$AssertEquals(..Is(f) _ "|" _ problem, ..#TWO _ "|" _ b.%Id() _ "|ack_AR|", "the one that was sent it")
    Do ..Answered(key)
    Do $$$AssertTrue($CLASSMETHOD(..#MARKS, "Seen", session + 1, ..#TWO) && '$CLASSMETHOD(..#MARKS, "Seen", session + 1, ..#ONE), "and its marks are that receiver's")
    // The router gave one message to both: either may have refused it.
    Set x = ..Sent(control _ "C", ..#ONE, session + 2), y = ..Sent(control _ "C", ..#TWO, session + 2, 9, x.MessageBodyId)
    Set f = ..Take(..Ack("AE", control _ "C", "No"), .problem, , both)
    Do $$$AssertTrue('$ISOBJECT(f) && (problem [ x.%Id()) && (problem [ y.%Id()) && (problem [ ..#ONE) && (problem [ ..#TWO) && (problem [ "no case"), "both were sent it: said, not guessed: " _ problem)
    Do $$$AssertEquals(..Is(..Take(..Ack("AE", control _ "C", "No"), .problem, , both)) _ "|" _ problem, "none|", "once")
    Set f = ..Take(..Ack("AE", control _ "D", "No"), .problem, , both)
    Do $$$AssertTrue('$ISOBJECT(f) && (problem [ ..#ONE) && (problem [ ..#TWO) && (problem [ (control _ "D")), "neither was: said, with both names: " _ problem)
    Do $$$AssertEquals(..Is(..Take(..Ack("AA", control _ "C"), .problem, , both)) _ "|" _ problem, "none|", "an accept needs no choice")
}

/// With no receiver named, no refusal can be matched, and that is said rather than passed over.
Method TestNoReceiverNamedIsSaid()
{
    Set f = ..Take(..Ack("AE", "X1", "No"), .problem, , " , ")
    Do $$$AssertTrue('$ISOBJECT(f) && (problem [ "Receiver"), "said: " _ problem)
    Do $$$AssertEquals(..Is(..Take(..Ack("AA", "X1"), .problem, , "")) _ "|" _ problem, "none|", "an accept asks nothing")
}

/// Refusals past ten in ten minutes are counted, and the count goes out with the feed's next message of any kind, an accept too.
Method TestTheCountGoesOutWithAnAccept()
{
    For receivers = ..#ONE, ..Both() {
        For i = 1:1:14 { Do ..Take(..Ack("AE", "UTSTORM" _ i _ $TRANSLATE($HOROLOG, ","), "Order " _ i), .problem, , receivers) }
        Do $$$AssertEquals(problem, "", "the fourteenth is counted, not raised")
        Do $$$AssertEquals(..Is(..Take(..Ack("AA", "ANY"), .problem, , receivers)) _ "|" _ problem, "none|", "nothing before it is due")
        Set held = $GET(^Shutter.AlertIntake("ackheld", receivers))
        Set:held'="" $LIST(held, 2) = 0, ^Shutter.AlertIntake("ackheld", receivers) = held
        Do ..Take(..Ack("AA", "ANY"), .problem, , receivers)
        Do $$$AssertTrue((problem [ "4 more refusal(s)") && (problem [ receivers), "then it is: " _ problem)
    }
    // Each receiver of the feed has a count of its own as well.
    Do $CLASSMETHOD(..#MARKS, "Hold", ..#TWO, "UT held for the second", 0)
    Do ..Take(..Ack("CA", "ANY"), .problem, , ..Both())
    Do $$$AssertTrue(problem [ "UT held for the second", "raised as well: " _ problem)
}

}
