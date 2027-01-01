/// What was sent to a receiver whose application answers on a feed of its own, and what it answered (Shutter.Util.AnswerIndex;
/// CONTRACTS 21.6). The watched namespace is this one and every header is made up, with its times, so nothing here waits: a poll
/// is told what time it is. tests/e2e/answers_check.py plays the same on a real production.
Class Shutter.Test.AnswerIndex Extends %UnitTest.TestCase
{

Parameter INDEX = "Shutter.Util.AnswerIndex";

Parameter ITEM = "UT Lab Out";

Parameter FEED = "UT Lab Answers";

/// Where the test's clock starts. In the past, so what the namespace's own production writes meanwhile is of another time.
Property Base As %String [ InitialExpression = "2026-11-05T08:00:00.000Z" ];

/// The receiver of the test, new in each, and the seconds its clock is at.
Property Receiver As %String;

Property Clock As %Integer [ InitialExpression = 0 ];

Property Cases As %List;

Method OnBeforeAllTests() As %Status
{
    Merge ^||saved = ^Shutter.Group("mark", "answers")
    Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
    Kill ^Shutter.Group("mark", "answers")
    Merge ^Shutter.Group("mark", "answers") = ^||saved
    Quit $$$OK
}

Method OnBeforeOneTest() As %Status
{
    Set ..Receiver = "UT Lab " _ $JOB _ " " _ $INCREMENT(^||n), ..Clock = 0, ..Base = "2026-11-05T08:00:00.000Z", ..Cases = ""
    Kill ^Shutter.Group("mark", "answers")
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Kill ^Shutter.Group("maxSent"), ^Shutter.Group("keepFigures")
    Set like = "UT Lab " _ $JOB _ " %"
    For table = "GroupMember", "GroupEvent" {
        Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId IN (SELECT ID FROM Shutter_Store.ProblemGroup WHERE Receiver LIKE ?)", like)
    }
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.ProblemGroup WHERE Receiver LIKE ?", like)
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.SentMessage WHERE Receiver LIKE ?", like)
    For i = 1:1:$LISTLENGTH(..Cases) { Do ##class(Shutter.Store.Case).%DeleteId($LIST(..Cases, i)) }
    Set id = ""
    For { Set id = $ORDER(^||header(id), 1, body) Quit:id=""  Do ..Purge(id, body) }
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Ens_Util.Log WHERE ConfigName %STARTSWITH 'UT Lab'")
    Quit $$$OK
}

/// The site's own purge: the header and its message.
Method Purge(id As %String, body As %String = "")
{
    Set:body="" body = $GET(^||header(id))
    Do ##class(EnsLib.HL7.Message).%DeleteId(body), ##class(Ens.MessageHeader).%DeleteId(id)
    Kill ^||header(id)
}

/// The test's clock, moved on to a number of seconds after its start.
Method At(seconds As %Numeric) As %String
{
    Quit ##class(Shutter.Util.Time).PlusMillis(..Base, seconds * 1000)
}

ClassMethod Engine(iso As %String) As %String
{
    Quit $TRANSLATE(iso, "TZ", " ")
}

/// A receiver's profile entry, and a profile with it.
Method Entry(mode As %String = "on", name As %String = "", item As %String = {..#ITEM}, feed As %String = {..#FEED}, limit As %Integer = 60) As %DynamicObject
{
    Quit {"name": ($SELECT(name = "": ..Receiver, 1: name)), "call": "Lab systems", "runbook": "Ring the lab first",
          "watch": {"namespace": ($NAMESPACE), "item": (item)},
          "app_ack": {"mode": (mode), "feed": (feed), "types": ["ORM^O01", "OML^O21"], "limit_minutes": (+limit)}}
}

Method Profile(mode As %String = "on") As %DynamicObject
{
    Quit {"receivers": [(..Entry(mode))]}
}

/// One poll at a second of the test's clock, at which everything up to then can be read. profile: another than the usual one.
Method Poll(second As %Numeric, profile As %DynamicObject = "", batches As %Integer = 5) As %Status
{
    Set ..Clock = second
    Set sc = $CLASSMETHOD(..#INDEX, "Poll", $SELECT($ISOBJECT(profile): profile, 1: ..Profile()), ..At(second + ..Lag()), second, batches)
    Do:$$$ISERR(sc) $$$AssertStatusOK(sc, "the poll at " _ second)
    Quit sc
}

/// How long a header must have been there before the walks pass it.
ClassMethod Lag() As %Integer
{
    Quit $PARAMETER(..#INDEX, "LAG")
}

/// A message to the receiver's item: sent at one second, completed at another ("" and a status for one that was not). Returns its header.
Method Sent(control As %String, at As %Numeric, done As %Numeric = "", over As %DynamicObject = {{}}) As %String
{
    Set body = $SELECT(over.%IsDefined("body"): over.body, 1: ..Body("MSH|^~\&|OCS|HOSP|LAB|HOSP|20261105000000||" _ $SELECT(over.%IsDefined("type"): over.type, 1: "ORM^O01^ORM_O01") _ "|" _ control _ "|P|2.5.1" _ $CHAR(13) _ "PID|1||UTPATIENT^^^HOSP^MR" _ $CHAR(13)))
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SessionId = $SELECT(over.%IsDefined("session"): over.session, 1: ""), h.SourceConfigName = "UT Router"
    Set h.TargetConfigName = $SELECT(over.%IsDefined("item"): over.item, 1: ..#ITEM)
    Set h.MessageBodyClassName = $SELECT(over.%IsDefined("class"): over.class, 1: "EnsLib.HL7.Message"), h.MessageBodyId = body
    Set h.Status = $SELECT(over.%IsDefined("status"): over.status, done = "": 2, 1: 9)
    Set h.TimeCreated = ..Engine(..At(at)), h.TimeProcessed = ..Engine(..At($SELECT(done = "": at, 1: done)))
    Do h.%Save()
    If h.SessionId = "" Set h.SessionId = h.%Id() Do h.%Save()
    Set ^||header(h.%Id()) = body
    Quit h.%Id()
}

ClassMethod Body(text As %String) As %String
{
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString(text)
    Do msg.%Save()
    Quit msg.%Id()
}

/// The application's answer, arriving on the feed at a second. control "" leaves MSA-2 empty. Returns its header.
Method Answer(code As %String, control As %String, at As %Numeric, feed As %String = {..#FEED}, body As %String = "") As %String
{
    Set:body="" body = ..Body("MSH|^~\&|LAB|HOSP|OCS|HOSP|20261105000000||ACK|K" _ $INCREMENT(^||n) _ "|P|2.5.1" _ $CHAR(13) _ $SELECT(code = "none": "", 1: "MSA|" _ code _ "|" _ control _ $CHAR(13)))
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.SourceConfigName = "UT Lab ACK In", h.TargetConfigName = feed, h.Status = 9
    Set h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = body
    Set (h.TimeCreated, h.TimeProcessed) = ..Engine(..At(at))
    Do h.%Save()
    Set h.SessionId = h.%Id()
    Do h.%Save()
    Set ^||header(h.%Id()) = body
    Quit h.%Id()
}

/// Changes a header as the engine does: a status and when, and what Resubmit writes.
ClassMethod Now(id As %String, status As %Integer, when As %String, body As %String = "", resubmitted As %Boolean = 0)
{
    Set h = ##class(Ens.MessageHeader).%OpenId(id)
    Set h.Status = status, h.TimeProcessed = ..Engine(when)
    Set:body'="" h.MessageBodyId = body
    Set:resubmitted h.Description = "Resubmitted"
    Do h.%Save()
}

/// The row of a delivery: "state|wait", or "none".
ClassMethod Row(id As %String) As %String
{
    Set ns = $NAMESPACE
    &sql(SELECT State, WaitSeconds INTO :state, :wait FROM Shutter_Store.SentMessage WHERE Namespace = :ns AND HeaderId = :id)
    Quit $SELECT(SQLCODE = 100: "none", SQLCODE < 0: "SQLCODE " _ SQLCODE, 1: state _ "|" _ wait)
}

ClassMethod Field(id As %String, name As %String) As %String
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT " _ name _ " AS V FROM Shutter_Store.SentMessage WHERE Namespace = ? AND HeaderId = ?", $NAMESPACE, id)
    Quit $SELECT(rs.%Next(): rs.%Get("V"), 1: "none")
}

/// The receiver's own entry of GET /answers.
Method Report(profile As %DynamicObject = "", name As %String = "") As %DynamicObject
{
    Set out = $CLASSMETHOD(..#INDEX, "Report", $SELECT($ISOBJECT(profile): profile, 1: ..Profile()), ..At(..Clock + ..Lag()))
    Set iter = out.receivers.%GetIterator()
    While iter.%GetNext(.i, .one) { If one.receiver = $SELECT(name = "": ..Receiver, 1: name) Return one }
    Quit {}
}

/// The receiver's open group of a kind, or "".
Method Group(kind As %String = "no_answer") As Shutter.Store.Group
{
    Set g = ##class(Shutter.Store.Group).Active(kind, ..Receiver)
    Do:$ISOBJECT(g) g.%Reload()
    Quit g
}

Method Listed(kind As %String = "no_answer") As %String
{
    Set g = ..Group(kind)
    Quit $SELECT($ISOBJECT(g): g.OpenCount, 1: "none")
}

/// The state of a message in the receiver's groups, or "none".
ClassMethod Member(id As %String) As %String
{
    Set ns = $NAMESPACE
    &sql(SELECT State, CaseId INTO :state, :case FROM Shutter_Store.GroupMember WHERE Namespace = :ns AND HeaderId = :id ORDER BY ID DESC)
    Quit $SELECT(SQLCODE '= 0: "none", 1: state _ $SELECT(case = "": "", 1: "|" _ case))
}

/// The walks begin at the newest header: poll once, then n messages are sent and answered within a minute, and read.
/// Leaves the clock at 300.
Method Begun(n As %Integer = 20, profile As %DynamicObject = "")
{
    Do ..Poll(0, profile)
    For i = 1:1:n { Do ..Sent("UTB" _ i, 10, 11), ..Answer("AA", "UTB" _ i, 20 + (i # 40)) }
    Do ..Poll(100, profile)
    Do:n>200 ..Poll(110, profile), ..Poll(120, profile)
    Do ..Poll(300, profile)
}

Method NewCase(state As %String, header As %String, opened As %String, control As %String = "") As %String
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = "C-UT-" _ $JOB _ "-" _ $INCREMENT(^||n), c.OperationKey = "UT^ANSWER^" _ c.CaseId
    Set c.State = state, c.FailureKind = "rejected", c.SourceNamespace = $NAMESPACE, c.OriginHeaderId = header, c.OpenedAt = opened, c.SourceMessageId = control
    Do $$$AssertStatusOK(c.%Save(), "a case " _ state)
    Set ..Cases = ..Cases _ $LISTBUILD(c.%Id())
    Quit c.CaseId
}

/// The table of the answers, a row each.
Method TestWhatEachAnswerDoes()
{
    Do ..Poll(0)
    Set one = ..Sent("ONE", 10, 12), queued = ..Sent("EARLY", 10), type = ..Sent("TYPE", 10, 12, {"type": "ADT^A01^ADT_A01"})
    Set first = ..Answer("AA", "ONE", 72), again = ..Answer("AA", "ONE", 80)
    // The receiver can answer before the engine has the transport accept, and so before it calls the message completed.
    Do ..Answer("AA", "EARLY", 11)
    Do ..Poll(100)
    Do $$$AssertEquals(..Row(one), "confirmed|60", "one message, accepted: the time it took")
    Do $$$AssertEquals(..Field(one, "AnswerHeaderId") _ "|" _ ..Field(one, "AnsweredAt"), first _ "|" _ ..At(72), "by the first answer: the same again changes nothing")
    Do $$$AssertEquals(..Field(one, "SentAt") _ "|" _ ..Field(one, "CreatedAt") _ "|" _ ..Field(one, "Type"), ..At(12) _ "|" _ ..At(10) _ "|ORM^O01", "sent when the engine completed it")
    Do $$$AssertEquals(..Row(queued), "confirmed|0", "answered before the engine completed it: no wait")
    Do $$$AssertEquals(..Row(type), "waiting|", "a type that is not listed is followed too")

    // One message under several headers: the same body in another session, or a resend in the same session.
    // Past the first limit, before which an answer that fits nothing is taken as one to an earlier message.
    Set a = ..Sent("SAME", 4110, 4111), b = ..Sent("SAME", 4112, 4113, {"body": (^||header(a))})
    Set c = ..Sent("RESENT", 4110, 4111), d = ..Sent("RESENT", 4114, 4115, {"session": (c)})
    Do ..Answer("AA", "SAME", 4120), ..Answer("AA", "RESENT", 4120)
    // Two messages that share a control id: either could be the one.
    Set e = ..Sent("REUSED", 4110, 4111), f = ..Sent("REUSED", 4112, 4113)
    Do ..Answer("AA", "REUSED", 4121)
    Set ca = ..Sent("TRANSPORT", 4110, 4111)
    Do ..Answer("CA", "TRANSPORT", 4121)
    Set refused = ..Sent("NO", 4110, 4111)
    Set no = ..Answer("AE", "NO", 4122)
    Set nomatch = ..Answer("AA", "NEVER SENT", 4123), noid = ..Answer("AA", "", 4123), nomsa = ..Answer("none", "", 4123)
    Do ..Poll(4130)
    Do $$$AssertEquals(..Row(a) _ "," _ ..Row(b), "confirmed|9,confirmed|7", "the same body twice: both")
    Do $$$AssertEquals(..Row(c) _ "," _ ..Row(d), "confirmed|9,confirmed|5", "a resend: both")
    Do $$$AssertEquals(..Row(e) _ "," _ ..Row(f), "waiting|,waiting|", "a reused control id: neither")
    Do $$$AssertEquals(..Row(ca), "waiting|", "a transport accept is not the application's answer")
    Do $$$AssertEquals(..Row(refused) _ "|" _ ..Field(refused, "AnswerHeaderId"), "refused|11|" _ no, "refused, and by which answer")
    Set report = ..Report()
    Do $$$AssertEquals(report.ambiguous _ "|" _ report.unmatched, "1|3", "one ambiguous; three that name no message")
    Do $$$AssertEquals(report.unmatchedHeaders.%ToJSON(), "[""" _ nomatch _ """,""" _ noid _ """,""" _ nomsa _ """]", "which a person can open")
    // An accept after a refusal does not take it back; a refusal after an accept is news.
    Do ..Answer("AA", "NO", 4140), ..Answer("AR", "ONE", 4140)
    Do ..Poll(4150)
    Do $$$AssertEquals($PIECE(..Row(refused), "|") _ "|" _ $PIECE(..Row(one), "|"), "refused|refused", "the refusal stands")
}

/// Two receivers answer on one feed: each answer is its own receiver's, and one that fits both is guessed for neither.
Method TestTwoReceiversOnOneFeed()
{
    Set two = ..Receiver _ " two", profile = {"receivers": [(..Entry()), (..Entry(, two, "UT Lab Two Out"))]}
    Do ..Poll(0, profile)
    Set a = ..Sent("A", 10, 11), b = ..Sent("B", 10, 11, {"item": "UT Lab Two Out"})
    Set x = ..Sent("BOTH", 10, 11), y = ..Sent("BOTH", 10, 11, {"item": "UT Lab Two Out", "body": (^||header(x)), "session": (x)})
    Do ..Answer("AA", "B", 20), ..Answer("AE", "A", 20), ..Answer("AA", "BOTH", 20)
    Do ..Poll(30, profile)
    Do $$$AssertEquals($PIECE(..Row(a), "|") _ "|" _ $PIECE(..Row(b), "|"), "refused|confirmed", "each its own")
    Do $$$AssertEquals(..Field(b, "Receiver"), two, "under its receiver's name")
    Do $$$AssertEquals(..Row(x) _ "," _ ..Row(y), "waiting|,waiting|", "the one both were sent: neither")
    Do $$$AssertEquals(..Report(profile).ambiguous _ ..Report(profile, two).ambiguous, "11", "and both cards say so")
}

/// The entry may name the service the answers arrive at: what it sent on is read, once, however many targets it has.
Method TestTheFeedMayBeTheService()
{
    Set profile = {"receivers": [(..Entry(, , , "UT Lab ACK In"))]}
    Do ..Poll(0, profile)
    Set h = ..Sent("SERVICE", 10, 11), one = ..Answer("AA", "SERVICE", 20, "UT First Target"), two = ..Answer("AA", "SERVICE", 20, "UT Second Target", ^||header(one))
    For id = one, two { Set head = ##class(Ens.MessageHeader).%OpenId(id), head.SourceBusinessType = 1 Do head.%Save() }
    Do ..Poll(30, profile)
    Do $$$AssertEquals(..Row(h) _ "|" _ $GET(^Shutter.Group("mark", "answers", "feed", $NAMESPACE, "UT Lab ACK In", "hour", "2026-11-05T08", "again")), "confirmed|9|", "read at the service, once")
}

/// The answers to what was sent before the switch went on name messages Shutter never read: they say nothing about the feed.
Method TestAnswersToWhatWasSentBefore()
{
    Set old = ..Sent("OLD", -600, -590), waits = ..Sent("OLDQ", -600)
    Do ..Poll(0)
    Do $$$AssertEquals(..Row(old) _ "," _ ..Row(waits), "none,none", "nothing from before is followed")
    Do ..Answer("AA", "OLD", 10), ..Now(waits, 9, ..At(12)), ..Answer("AA", "OLDQ", 20)
    Do ..Poll(30)
    Do $$$AssertEquals(..Report().unmatched _ "|" _ ..Report().unmatchedHeaders.%Size() _ "|" _ ..Row(waits), "0|0|none", "counted apart")
    Do ..Answer("AA", "OLD", 3700)
    Do ..Poll(3710)
    Do $$$AssertEquals(..Report().unmatched, 1, "after the first limit it is an answer that names nothing")
}

/// Suspended Messages' Resubmit runs the same header again, perhaps with another body: the wait starts again, and what was
/// answered before does not settle it.
Method TestAResubmittedMessageStartsAgain()
{
    Do ..Poll(0)
    Set waits = ..Sent("W", 10, 11), done = ..Sent("D", 10, 11), failed = ..Sent("F", 10, 11, {"status": 5})
    Do ..Answer("AA", "D", 20)
    Do ..Poll(100)
    Do $$$AssertEquals(..Row(waits) _ "," _ ..Row(done) _ "," _ ..Row(failed), "waiting|,confirmed|9,none", "before: a suspended one has its own path")
    // All three go again; the first is caught while it is still queued, the second with another body.
    Set edited = ..Body("MSH|^~\&|OCS|HOSP|LAB|HOSP|20261105000000||ORM^O01|D2|P|2.5.1" _ $CHAR(13))
    Do ..Now(waits, 2, ..At(200), , 1), ..Now(done, 9, ..At(203), edited, 1), ..Now(failed, 9, ..At(203), , 1)
    // The answer to the first run, come late: read now, sent before it ran again.
    Do ..Answer("AA", "W", 190)
    Do ..Poll(210)
    Do $$$AssertEquals(..Row(waits) _ "," _ ..Row(done) _ "," _ ..Row(failed), "queued|,waiting|,waiting|", "after: each starts again")
    Do $$$AssertEquals(..Field(done, "ControlId") _ "|" _ ..Field(done, "SentAt") _ "|" _ ..Field(done, "AnswerHeaderId"), "D2|" _ ..At(203) _ "|", "with its new body, its new time and no answer")
    Do ..Now(waits, 9, ..At(220), , 1)
    Do ..Answer("AA", "D", 225)
    Do ..Poll(240)
    Do $$$AssertEquals(..Row(waits) _ "," _ ..Row(done), "waiting|,waiting|", "the old id's answer is not the new body's")
    Do ..Answer("AA", "W", 250), ..Answer("AA", "D2", 250), ..Answer("AE", "F", 250)
    Do ..Poll(260)
    Do $$$AssertEquals(..Row(waits) _ "," _ ..Row(done) _ "," _ ..Row(failed), "confirmed|30,confirmed|47,refused|47", "a new answer is")
}

/// Queued messages have no clock running, a failed one leaves the index, and one the site has purged is gone, not unanswered.
Method TestQueuedFailedAndPurged()
{
    Do ..Begun(20)
    Set runs = ..Sent("Q1", 310), fails = ..Sent("Q2", 310), purged = ..Sent("Q3", 310), sent = ..Sent("Q4", 310, 311)
    Do ..Poll(320)
    Do $$$AssertEquals(..Row(runs) _ "," _ ..Row(fails) _ "," _ ..Row(purged), "queued|,queued|,queued|", "queued while the receiver is down")
    Do ..Poll(20000)
    Do $$$AssertEquals(..Row(runs) _ "|" _ ..Listed(), "queued||1", "for hours: only the one that was sent is overdue")
    Do ..Now(runs, 9, ..At(20001)), ..Now(fails, 8, ..At(20001)), ..Purge(purged), ..Purge(sent)
    Set waits = ..Sent("Q5", 20002, 20003)
    Do ..Poll(20010)
    Do $$$AssertEquals(..Row(runs) _ "," _ ..Row(fails) _ "," _ ..Row(purged), "waiting|,none,gone|", "sent, failed and purged")
    Do $$$AssertEquals(..Field(runs, "SentAt"), ..At(20001), "its clock starts when the engine completed it")
    Do ..Purge(waits)
    Do ..Poll(20003 + 3601)
    Do $$$AssertEquals(..Row(runs) _ "," _ ..Row(waits) _ "|" _ ..Report().gone, "overdue|,gone||2", "a purged one is never called unanswered")
}

/// One second before the limit and one after, on an ordinary day and across both changes of the local clock.
Method TestTheLimitToTheSecond()
{
    For base = "2026-11-05T08:00:00.000Z", "2027-03-28T00:30:00.000Z", "2026-10-25T00:30:00.000Z" {
        Do ..OnAfterOneTest(), ..OnBeforeOneTest()
        Set ..Base = base
        Do ..Begun(20)
        Set h = ..Sent("LIMIT", 310, 312), other = ..Sent("OTHER", 310, 312, {"type": "ADT^A01^ADT_A01"}), oml = ..Sent("OML", 310, 316, {"type": "OML^O21^OML_O21"})
        Do ..Poll(312 + 3599)
        Do $$$AssertEquals(..Row(h) _ "|" _ ..Listed(), "waiting||none", base _ ": one second before")
        Do ..Poll(312 + 3601)
        Do $$$AssertEquals(..Row(h) _ "," _ ..Row(other) _ "," _ ..Row(oml) _ "|" _ ..Listed(), "overdue|,waiting|,waiting||1", base _ ": one second after, for a type that is listed")
        Set g = ..Group()
        If $ISOBJECT(g) Do $$$AssertEquals(g.Receiver _ "|" _ g.Namespace _ "|" _ g.Item _ "|" _ g.FirstAt _ "|" _ g.CallLine _ "|" _ g.Runbook, ..Receiver _ "|" _ $NAMESPACE _ "|" _ ..#ITEM _ "|" _ ..At(312) _ "|Lab systems|Ring the lab first", "the group: whose, where and since when")
        Do ..Poll(312 + 3610)
        Do $$$AssertEquals(..Row(oml) _ "|" _ ..Listed(), "overdue||2", "the next joins it")
    }
}

/// The machine's clock moves against IRIS's own running seconds: judging waits for as long as it moved, and five minutes.
Method TestAClockThatJumps()
{
    For jump = 7200, -7200 {
        Do ..OnAfterOneTest(), ..OnBeforeOneTest()
        Do ..Begun(20)
        Set h = ..Sent("JUMP", 310, 311)
        Do ..Poll(320)
        // From here the clock shows another time than the seconds that have really gone by.
        Set real = 330, sc = $CLASSMETHOD(..#INDEX, "Poll", ..Profile(), ..At(real + jump), real), ..Clock = real + jump
        Set state = ..Report().state, why = ..Report().why
        Do $$$AssertTrue((state = "catching_up") && (why [ "clock"), jump _ ": the card says so: " _ why)
        For real = 340:60:real + 7200 + 290 { Do $CLASSMETHOD(..#INDEX, "Poll", ..Profile(), ..At(real + jump), real) }
        Do $$$AssertEquals(..Listed(), "none", jump _ ": nothing is judged for two hours and five minutes")
        Set late = $SELECT(jump > 0: 330 + 7200 + 320, 1: 311 + 3600 + 7200 + 60)
        Do $CLASSMETHOD(..#INDEX, "Poll", ..Profile(), ..At(late + jump), late), $CLASSMETHOD(..#INDEX, "Poll", ..Profile(), ..At(late + 10 + jump), late + 10)
        Do $$$AssertEquals(..Listed(), 1, jump _ ": then it is")
    }
    // A restart of IRIS starts its running seconds again: no jump.
    Do ..OnAfterOneTest(), ..OnBeforeOneTest()
    Do ..Begun(20)
    Do $CLASSMETHOD(..#INDEX, "Poll", ..Profile(), ..At(5000), 12)
    Do $$$AssertEquals(..Report().state, "judging", "a restart is not a jump")
    // An answer stamped before the message it answers, by a clock that was set back: no wait, not a negative one.
    Set h = ..Sent("BACK", 5010, 5020)
    Do ..Answer("AA", "BACK", 5005)
    Do $CLASSMETHOD(..#INDEX, "Poll", ..Profile(), ..At(5040), 47)
    Do $$$AssertEquals(..Row(h), "confirmed|0", "a negative wait is none")
    // Started again an hour later, when it had run for less than it has by now: the last look was another job's.
    Set $LIST(^Shutter.Group("mark", "answers", "clock"), 3) = 0
    Do $CLASSMETHOD(..#INDEX, "Poll", ..Profile(), ..At(9000), 60)
    Do $$$AssertEquals(..Report().state, "judging", "nor is a restart after a short run")
}

/// It takes twenty matched answers before anything is judged.
Method TestNothingIsJudgedOnNineteenAnswers()
{
    Do ..Begun(19)
    Set h = ..Sent("NINETEEN", 310, 311)
    Do ..Poll(5000)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Listed() _ "|" _ ..Report().state, "waiting||none|cant_judge", "nineteen: not judged")
    Do $$$AssertEquals($EXTRACT(..Report().why, 1, 3), "19 ", "and it says how many: " _ ..Report().why)
    Do $$$AssertEquals(..CantJudge(), ..Report().why, "to the notices as well, once the first limit is over")
    Do ..Sent("TWENTY", 5001, 5002), ..Answer("AA", "TWENTY", 5010)
    Do ..Poll(5020)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Listed() _ "|" _ ..Report().state _ "|" _ ..CantJudge(), "overdue||1|judging|", "the twentieth: judged")
}

/// What CantJudge says of the receiver, or "".
Method CantJudge(profile As %DynamicObject = "") As %String
{
    Set iter = $CLASSMETHOD(..#INDEX, "CantJudge", $SELECT($ISOBJECT(profile): profile, 1: ..Profile()), ..At(..Clock + ..Lag())).%GetIterator()
    While iter.%GetNext(.i, .one) { If one.receiver = ..Receiver Return one.why }
    Quit ""
}

/// Answers that name nothing Shutter sent: with more than one in ten, its view of this receiver is wrong, and it says so.
Method TestNothingIsJudgedWhenTheAnswersDoNotFit()
{
    Do ..Begun(40)
    Set h = ..Sent("FITS", 310, 311)
    // Past the first limit, so none of these counts as an answer to an earlier message.
    For i = 1:1:4 { Do ..Answer("AA", "STRANGER" _ i, 3700) }
    Do ..Poll(3705)
    Do $$$AssertEquals(..Report().state, "judging", "4 of 44: judged")
    Do ..Answer("AA", "STRANGER5", 3708)
    Do ..Poll(3800)
    Do $$$AssertTrue((..Report().state = "cant_judge") && (..Report().why [ "11%"), "5 of 45: " _ ..Report().why)
    Do ..Poll(5000)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Listed(), "waiting||none", "and nothing is judged")
    // A day later those answers no longer count.
    Do ..Poll(3708 + 90000)
    Do $$$AssertEquals(..Report().state _ "|" _ ..Listed(), "judging|1", "until they are a day old")
}

/// A stopped Shutter, or a backlog, never looks like silence: while there is more to read, nothing is judged.
Method TestNothingIsJudgedWhileBehind()
{
    Do ..Begun(20)
    Set h = ..Sent("BEHIND", 310, 311)
    For i = 1:1:450 { Do ..Sent("MANY" _ i, 320, 321) }
    Do ..Answer("AA", "BEHIND", 322)
    Do ..Poll(9000, , 1)
    Do $$$AssertEquals(..Report().state _ "|" _ ..Listed() _ "|" _ ..Row(h), "catching_up|none|waiting|", "a batch in: still behind")
    Do ..Poll(9010, , 1)
    Do $$$AssertEquals(..Report().state _ "|" _ ..Listed(), "catching_up|none", "two in")
    Do ..Poll(9020, , 1)
    Do ..Poll(9030, , 1)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Listed(), "confirmed|11|450", "caught up: the answer that was waiting is read first, then the rest is judged")
}

/// Failed, sent again, accepted and refused: the case of any delivery of the message will do, when it is open or opened since.
/// A refusal nobody has a case for after ten minutes goes into a group of its own kind.
Method TestARefusalWithNoCase()
{
    Do ..Begun(20)
    Set a = ..Sent("HAS", 310, 311), first = ..Sent("AGAIN", 310, 310, {"status": 8}), b = ..Sent("AGAIN", 312, 313, {"session": (first)})
    Set old = ..Sent("FINISHED", 310, 310, {"status": 8}), c = ..Sent("FINISHED", 312, 313, {"session": (old)}), d = ..Sent("NOBODY", 312, 313)
    // One event the source sent twice, under two control ids: the second refusal is a note on the first one's case.
    Set e = ..Sent("REPEATED", 312, 313), copy = ..Sent("REPEATED", 325, 325, {"item": "UT Case Store"})
    For control = "HAS", "AGAIN", "FINISHED", "NOBODY", "REPEATED" { Do ..Answer($SELECT(control = "NOBODY": "AR", 1: "AE"), control, 320) }
    Set other = ##class(Shutter.Store.Case).ByCaseId(..NewCase("escalated", "999999997", ..At(100), "ANOTHER"))
    Do other.Note("note", "A further failure for the same operation: AE", "system", "ens:" _ copy)
    Do ..NewCase("escalated", a, ..At(321)), ..NewCase("awaiting_approval", first, ..At(309), "AGAIN")
    // A case that was opened and finished before this delivery was made is the earlier failure's.
    Do ..NewCase("resolved", old, ..At(311), "FINISHED")
    Do ..Poll(330)
    Do ..Poll(330 + 590)
    Do $$$AssertEquals(..Listed("no_case"), "none", "nine minutes and more: still waiting for the case")
    Do ..Poll(330 + 610)
    Do $$$AssertEquals(..Listed("no_case"), 2, "ten: the two nobody has")
    Do $$$AssertEquals(..Member(a) _ "," _ ..Member(b) _ "," _ ..Member(c) _ "," _ ..Member(d) _ "," _ ..Member(e), "none,none,open,open,none", "and not the ones with a case")
    Set g = ..Group("no_case")
    If $ISOBJECT(g) Do $$$AssertEquals(##class(Shutter.Store.Group).CodesOf(g.%Id()).%Size(), 2, "with the codes they were refused with")
    Do ..Poll(330 + 1300)
    Do $$$AssertEquals(..Listed("no_case"), 2, "once")
    Do $$$AssertEquals(..Listed(), "none", "a refused message is not an unanswered one")
}

/// An answer that comes after the limit settles its message in the group: accepted, or refused with its case.
Method TestLateAnswers()
{
    Do ..Begun(20)
    Set yes = ..Sent("LATEYES", 310, 311), no = ..Sent("LATENO", 310, 311), nocase = ..Sent("LATENONE", 310, 311)
    Do ..Poll(4000)
    Do $$$AssertEquals(..Listed(), 3, "three unanswered")
    Set g = ..Group()
    Do ..Answer("AA", "LATEYES", 4010), ..Answer("AE", "LATENO", 4010), ..Answer("AE", "LATENONE", 4010)
    Do ..Poll(4020)
    Do $$$AssertEquals(..Row(yes) _ "|" _ ..Member(yes), "confirmed|3699|answered_late", "accepted, late")
    Do $$$AssertEquals(..Row(no) _ "|" _ ..Member(no), "refused|3699|open", "refused: it stays until its case is there")
    Set case = ..NewCase("detected", no, ..At(4021))
    Do ..Poll(4030)
    Do $$$AssertEquals(..Member(no), "refused_later|" _ case, "then it has it")
    Do ..Poll(4640)
    Set ns = $NAMESPACE, id = g.%Id()
    &sql(SELECT State INTO :state FROM Shutter_Store.GroupMember WHERE GroupId = :id AND Namespace = :ns AND HeaderId = :nocase)
    Do $$$AssertEquals(state _ "|" _ ..Listed("no_case"), "refused_later|1", "one with no case moves to the group that says so")
    Do ##class(Shutter.Store.Group).SettleAll()
    Do $$$AssertEquals(..Listed(), "none", "and the group closes by itself")
}

/// A person closes the group with a reason: what it held is done with. One that was sent earlier and passes its limit after
/// that opens a new group, which names the last one.
Method TestAfterAPersonClosesIt()
{
    Do ..Begun(20)
    Set a = ..Sent("CLOSED", 310, 311), b = ..Sent("AFTER", 320, 1000)
    Do ..Poll(4000)
    Set g = ..Group()
    Do $$$AssertEquals(..Listed(), 1, "one is over its limit")
    Do $$$AssertStatusOK(##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "The lab has it", "unit"), "a person closes it")
    Do ..Poll(4100)
    Do $$$AssertEquals(..Listed(), "none", "it does not come back")
    Do ..Poll(4700)
    Set next = ..Group()
    Do $$$AssertEquals($SELECT($ISOBJECT(next): next.PreviousId _ "|" _ next.OpenCount, 1: ""), g.%Id() _ "|1", "the next one opens a new group")
    Do ..Answer("AA", "CLOSED", 4710)
    Do ..Poll(4720)
    Do $$$AssertEquals(..Row(a) _ "|" _ ..Report().unmatched, "confirmed|4399|0", "an answer to the first is still its answer")
}

/// A receiver that is sent little in a namespace that is busy: the mark moves on past the others' headers. It never passes one that
/// is young, since one with a lower id may still be being written; and a body it cannot read is counted, not stumbled over.
Method TestTheWalk()
{
    Do ..Poll(0)
    For i = 1:1:30 { Set busy = ..Sent("BUSY" _ i, 10, 11, {"item": "UT Lab Other"}) }
    Do ..Poll(20)
    Do $$$AssertTrue($GET(^Shutter.Group("mark", "answers", "receiver", ..Receiver, "walk")) >= busy, "the mark is past what was not for it")
    Set a = ..Sent("OLD ENOUGH", 30, 31), young = ..Sent("YOUNG", 59, 59), after = ..Sent("AFTER", 31, 32)
    // The poll reads up to second 58.
    Do ..Poll(58)
    Do $$$AssertEquals(..Row(a) _ "," _ ..Row(young) _ "," _ ..Row(after), "waiting|,none,none", "it stops at the young one, whatever comes after it")
    Do ..Poll(70)
    Do $$$AssertEquals(..Row(young) _ "," _ ..Row(after), "waiting|,waiting|", "and takes both once it is old enough")
    Do ..Sent("", 71, 72), ..Sent("X", 71, 72, {"body": 999999999}), ..Sent("Y", 71, 72, {"class": "UT.NoSuchClass", "body": 999999998})
    Set ok = ..Sent("STILL READ", 71, 72)
    Do ..Poll(80)
    Do $$$AssertEquals(..Row(ok) _ "|" _ ..Report().unreadable, "waiting||2", "one with no control id, one whose body is not there: counted. Another class is no HL7 message")
}

/// More messages than it follows: the oldest answered go, and when there is none to drop it says so and judges nothing.
Method TestTooManyToFollow()
{
    Do $$$AssertEquals($PARAMETER(..#INDEX, "MAXROWS"), 500000, "the cap, lowered here to 30")
    Do ..Begun(20)
    Set ^Shutter.Group("maxSent") = 30
    For i = 1:1:20 { Set h(i) = ..Sent("CAP" _ i, 310, 311) }
    Do ..Poll(320)
    Do $$$AssertEquals(..Row(h(20)) _ "|" _ ..Report().state, "waiting||judging", "ten answered ones made room")
    For i = 21:1:35 { Set h(i) = ..Sent("CAP" _ i, 330, 331) }
    Do ..Poll(340)
    Do ..Poll(5000)
    Do $$$AssertEquals(..Listed() _ "|" _ ..Report().state, "none|cant_judge", "more than fit: nothing is judged")
    Do $$$AssertTrue(..Report().why [ "too many messages to follow", "and why: " _ ..Report().why)
    Kill ^Shutter.Group("maxSent")
    Do ..Poll(5010)
    Do $$$AssertEquals(..Listed(), 35, "with room again it goes on where it stopped: none was skipped")
}

/// Off by default: with the switch off nothing is read and nothing written. Turned off later, the reading stops, the marks go, and
/// the rows a week later; an open group stays. Turned on again, it starts from now.
Method TestOff()
{
    Set off = ..Profile("off"), none = {"receivers": [{"name": (..Receiver), "watch": {"namespace": ($NAMESPACE), "item": (..#ITEM)}}]}
    Set h = ..Sent("OFF", 1, 2)
    For profile = off, none {
        Do ..Poll(10, profile), ..Sent("OFF2", 11, 12), ..Poll(20, profile)
        Do $$$AssertEquals(..Row(h) _ "|" _ $DATA(^Shutter.Group("mark", "answers", "receiver")), "none|0", "off: no row and no mark")
        Do $$$AssertEquals($CLASSMETHOD(..#INDEX, "Report", profile, ..At(20)).%ToJSON(), "{""receivers"":[]}", "and nothing to report")
    }
    Do ..OnAfterOneTest(), ..OnBeforeOneTest()
    Do ..Begun(20)
    Set h = ..Sent("ON", 310, 311)
    Do ..Poll(4000)
    Do ..Poll(4010, off)
    Set later = ..Sent("NOT READ", 4011, 4012)
    Do ..Poll(5000, off)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Row(later) _ "|" _ ..Listed(), "overdue||none|1", "turned off: no more is read, the group stays")
    Do ..Poll(5010)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Row(later) _ "|" _ ..Report().since, "none|none|" _ ..At(5010 + ..Lag()), "turned on again: from now")
    Set new = ..Sent("SECOND", 5020, 5021)
    Do ..Poll(5030), ..Poll(5040, off), ..Poll(5021 + (7 * 86400) - 10, off)
    Do $$$AssertEquals(..Row(new), "waiting|", "off again: its rows stay a week")
    Do ..Poll(5021 + (7 * 86400) + 10, off)
    Do $$$AssertEquals(..Row(new) _ "|" _ $DATA(^Shutter.Group("mark", "answers", "off", ..Receiver)), "none|0", "and then they go, with the last mark")
}

/// Once no receiver is on, Group Watch asks nothing of this part, so a day's housekeeping drops what is left: all that is past its
/// week in one go, in pieces.
Method TestWhatIsLeftWhenAllAreOff()
{
    Set off = ..Profile("off")
    Do ..Poll(0)
    For i = 1:1:5 { Set old(i) = ..Sent("OLD" _ i, 10, 11) }
    Do ..Poll(20)
    Set late = ..Sent("LATE", 86400, 86401)
    Do ..Poll(86410)
    Do $CLASSMETHOD(..#INDEX, "PurgeOff", ..At((7 * 86400) + 100), 2)
    Set left = ""
    For i = 1:1:5 { Set left = left _ ..Row(old(i)) _ " " }
    Do $$$AssertEquals(left _ ..Row(late), "none none none none none waiting|", "all five, two at a time, and not the one of the day after")
    Do $CLASSMETHOD(..#INDEX, "PurgeOff", ..At((8 * 86400) + 100), 2)
    Do $$$AssertEquals(..Row(late) _ "|" _ $DATA(^Shutter.Group("mark", "answers", "off", ..Receiver)) _ "|" _ $DATA(^Shutter.Group("mark", "answers", "receiver", ..Receiver)), "none|0|0", "a day later that too, and no mark of it")
}

/// How long the rows stay: answered ones seven days, unanswered ones eight, since no limit is longer than seven; an overdue one as
/// long as its group is open.
Method TestHowLongTheRowsStay()
{
    Do ..Begun(20)
    Set yes = ..Sent("YES", 310, 311), no = ..Sent("SILENT", 310, 311), unlisted = ..Sent("U", 310, 311, {"type": "ADT^A01"})
    Do ..Answer("AA", "YES", 320)
    Do ..Poll(4000)
    Set day = 86400
    Do ..Poll((7 * day) + 300)
    Do $$$AssertEquals(..Row(yes) _ "|" _ ..Row(unlisted), "confirmed|9|waiting|", "just under seven days")
    Do ..Poll((7 * day) + 400)
    Do $$$AssertEquals(..Row(yes) _ "|" _ ..Row(unlisted), "none|waiting|", "answered: gone after seven")
    Do ..Poll((8 * day) + 400)
    Do $$$AssertEquals(..Row(unlisted) _ "|" _ ..Row(no), "none|overdue|", "unanswered: after eight, but not while its group is open")
    Set g = ..Group()
    Do ##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "done", "unit")
    Do ..Poll((8 * day) + 410)
    Do $$$AssertEquals(..Row(no), "none", "then it goes")
    // One that is still in its queue is not unanswered: it was never sent.
    Set queued = ..Sent("QUEUED", (8 * day) + 420)
    Do ..Poll((8 * day) + 430), ..Poll((17 * day) + 500)
    Do $$$AssertEquals(..Row(queued), "queued|", "a queued one stays as long as it is queued")
}

/// Another item, namespace or feed under the same name is another receiver: what was read of the old one is forgotten.
Method TestAnotherItemStartsAgain()
{
    Do ..Begun(20)
    Set h = ..Sent("OLD ITEM", 310, 311)
    Do ..Poll(320)
    Set moved = {"receivers": [(..Entry("on", , "UT Lab New Out"))]}
    Do ..Poll(330, moved), ..Poll(340, moved)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Report(moved).since _ "|" _ ..Report(moved).state, "none|" _ ..At(330 + ..Lag()) _ "|cant_judge", "its rows go, and the twenty answers are counted again")
    Set new = ..Sent("NEW ITEM", 350, 351, {"item": "UT Lab New Out"})
    Do ..Poll(360, moved)
    Do $$$AssertEquals(..Row(new), "waiting|", "and the new item is followed")
}

/// A namespace whose messages were wiped numbers its headers from 1 again. A walk that waited for the old numbers would look like a
/// quiet receiver for ever: it starts anew.
Method TestHeadersNumberedFromOneAgain()
{
    Do ..Begun(20)
    // As if it had read far more than the namespace has now.
    Set ^Shutter.Group("mark", "answers", "receiver", ..Receiver, "walk") = 9E11, ^Shutter.Group("mark", "answers", "feed", $NAMESPACE, ..#FEED, "read") = 9E11
    Do ..Poll(310), ..Poll(320)
    Do $$$AssertEquals(..Report().since, ..At(320 + ..Lag()), "it starts anew")
    Set h = ..Sent("ANEW", 330, 331)
    Do ..Answer("AA", "ANEW", 340), ..Poll(350)
    Do $$$AssertEquals(..Row(h), "confirmed|9", "and reads what is sent and answered from then on")
}

/// A namespace that cannot be read is a watch gone blind: said, and the other receivers go on.
Method TestANamespaceThatCannotBeRead()
{
    Set blind = ..Entry(, ..Receiver _ " blind"), blind.watch.namespace = "UTNOSUCH"
    Set profile = {"receivers": [(blind), (..Entry())]}
    Do ..Poll(0, profile)
    Set h = ..Sent("OK", 10, 11)
    Do ..Poll(20, profile)
    Do $$$AssertEquals(..Row(h), "waiting|", "the other is read")
    Set one = ..Report(profile, ..Receiver _ " blind")
    Do $$$AssertTrue((one.state = "cant_judge") && (one.why [ "UTNOSUCH"), "the blind one says so: " _ one.why)
    Do $$$AssertTrue($CLASSMETHOD(..#INDEX, "CantJudge", profile, ..At(25)).%ToJSON() [ " blind", "for the notices as well")
}

/// Measure first: a week's figures by message type, and a limit to start from. Nothing is judged.
Method TestMeasure()
{
    Set profile = ..Profile("measure")
    Do profile.receivers.%Get(0)."app_ack".%Remove("types"), profile.receivers.%Get(0)."app_ack".%Remove("limit_minutes")
    Do ..Poll(0, profile)
    Set day = 86400
    // 100 orders, answered after 1 to 100 minutes; 40 admissions, of which one is ever answered.
    For i = 1:1:100 { Do ..Sent("M" _ i, 10, 20), ..Answer($SELECT(i > 90: "AE", 1: "AA"), "M" _ i, 20 + (i * 60)) }
    For i = 1:1:40 { Do ..Sent("P" _ i, 10, 20, {"type": "ADT^A08^ADT_A01"}) }
    Do ..Answer("AA", "P1", 25), ..Sent("STILL", 6990)
    Do ..Poll(7000, profile), ..Poll(7010, profile)
    Set r = ..Report(profile)
    Do $$$AssertEquals(r.state _ "|" _ r.mode _ "|" _ r.%GetTypeOf("limitMinutes") _ "|" _ r.%GetTypeOf("suggestedLimitMinutes"), "measuring|measure|null|null", "measuring, and no suggestion on the first day")
    Do $$$AssertEquals(..Listed() _ "|" _ ..Listed("no_case"), "none|none", "no group, not for a refusal either")
    Do ..Poll((6 * day) + 60, profile)
    Do $$$AssertEquals(..Report(profile).%GetTypeOf("suggestedLimitMinutes"), "null", "nor in the first week")
    // The same orders, seen a week after it began.
    Kill ^Shutter.Group("mark", "answers", "receiver", ..Receiver, "since")
    Set ^Shutter.Group("mark", "answers", "receiver", ..Receiver, "since") = ..At(-day)
    Do ..Poll((6 * day) + 70, profile)
    Set r = ..Report(profile), (orm, adt) = {}
    Set iter = r.types.%GetIterator()
    While iter.%GetNext(.i, .t) { Set:t.type="ORM^O01" orm = t  Set:t.type="ADT^A08" adt = t }
    Do $$$AssertEquals(orm.sent _ "|" _ orm.answered _ "|" _ orm.refused _ "|" _ orm.unanswered, "100|100|10|0", "orders: sent, answered, refused among those, unanswered")
    Do $$$AssertEquals(orm.p50Seconds _ "|" _ orm.p95Seconds _ "|" _ orm.p99Seconds _ "|" _ orm.maxSeconds, "3000|5700|5940|6000", "half, 95%, 99% and the longest")
    Do $$$AssertEquals(adt.sent _ "|" _ adt.answered _ "|" _ adt.unanswered _ "|" _ adt.note, "40|1|39|not answered by this receiver", "admissions")
    Do $$$AssertEquals(r.suggestedLimitMinutes, 198, "twice the 99% time of the types it answers")
    Do $$$AssertEquals(..CantJudge(profile), "", "and no notice")
}

/// The figures of a receiver with a great many rows are counted once a minute, whoever asks; those of any other each time.
Method TestALargeReceiverIsCountedOnceAMinute()
{
    Do ..Begun(20)
    Set ^Shutter.Group("keepFigures") = 20
    Do $$$AssertEquals(..SentNow(600), 20, "twenty rows are no great many")
    Do ..Sent("F1", 610, 611), ..Answer("AA", "F1", 612)
    Do ..Poll(700)
    Do $$$AssertEquals(..SentNow(700), 21, "one more, seen at once")
    Do ..Sent("F2", 710, 711), ..Answer("AA", "F2", 712)
    Do ..Poll(750)
    Do $$$AssertEquals(..SentNow(750), 21, "the next one is not counted yet, 50 seconds later")
    Do $$$AssertEquals(..SentNow(695), 21, "nor for one who asked first and had to wait")
    Do $$$AssertEquals(..SentNow(761), 22, "it is after a minute")
    Do ..Sent("F3", 762, 763), ..Answer("AA", "F3", 764)
    Do ..Poll(770)
    Set profile = ..Profile()
    Set profile.receivers.%Get(0)."app_ack".types = ["ORM^O01"]
    Do $$$AssertEquals(..SentNow(771, profile), 23, "and at once when the site lists other types")
    Set ^Shutter.Group("mark", "answers", "receiver", ..Receiver, "figures") = $LISTBUILD(..At(9999), "", "", "[]")
    Do $$$AssertEquals(..SentNow(780), 23, "what a clock wrote ahead of this one is not believed")
}

/// How many orders GET /answers says were sent, asked at a second of the test's clock.
Method SentNow(second As %Integer, profile As %DynamicObject = "") As %Integer
{
    Set report = $CLASSMETHOD(..#INDEX, "Report", $SELECT($ISOBJECT(profile): profile, 1: ..Profile()), ..At(second))
    Quit report.receivers.%Get(0).types.%Get(0).sent
}

/// What GET /answers holds for a receiver that was never read, and for one with nothing sent: every field, null where nothing
/// was measured (CONTRACTS 21.6).
Method TestEveryFieldIsThere()
{
    Set names = "receiver,namespace,item,feed,mode,limitMinutes,state,why,since,types,unmatched,ambiguous,gone,unreadable,unmatchedHeaders,suggestedLimitMinutes,secondAnswers"
    For when = "never", "read" {
        Do:when="read" ..Poll(0)
        Set r = ..Report(), have = ""
        Set iter = r.%GetIterator()
        While iter.%GetNext(.k, .v) { Set have = have _ "," _ k }
        Do $$$AssertEquals($EXTRACT(have, 2, *), names, when _ ": the fields")
        Do $$$AssertEquals(r.state _ "|" _ r.types.%Size() _ "|" _ r.%GetTypeOf("suggestedLimitMinutes") _ "|" _ r.secondAnswers.%GetTypeOf("count") _ "|" _ r.secondAnswers.%GetTypeOf("canTell"), $SELECT(when = "never": "catching_up|2|null|null|null", 1: "cant_judge|2|null|number|boolean"), when _ ": nothing invented")
        Do $$$AssertEquals(r.types.%Get(0).type _ "|" _ r.types.%Get(0).listed _ "|" _ r.types.%Get(0).%GetTypeOf("sent") _ "|" _ r.types.%Get(0).%GetTypeOf("p50Seconds") _ "|" _ r.types.%Get(0).%GetTypeOf("note"), "ORM^O01|1|" _ $SELECT(when = "never": "null", 1: "number") _ "|null|null", when _ ": a listed type with nothing sent")
    }
}

/// A second answer on the same connection, which the engine throws away: counted from its own log, each row once.
Method TestSecondAnswersAreCounted()
{
    Do ..Said("Discarding data found in buffer before HL7 send : 'before'", ..#ITEM, 1)
    Do ..Poll(0)
    Do ..Said("Discarding data found in buffer before HL7 send : 'MSH'", ..#ITEM, 10), ..Said("Discarding data found in buffer before HL7 send : 'MSH'", "UT Lab Other", 10)
    Do ..Said("Discarding data found in buffer before HL7 send : 'MSH'", ..#ITEM, 11), ..Said("Another warning", ..#ITEM, 12)
    Do ..Poll(300)
    Do $$$AssertEquals(..Report().secondAnswers.count, 0, "read every ten minutes")
    Do ..Poll(601)
    Do $$$AssertEquals(..Report().secondAnswers.count _ "|" _ ..Report().secondAnswers.lastAt, "2|" _ ..At(11), "the item's own, since the switch went on")
    Do ..Poll(1300)
    Do $$$AssertEquals(..Report().secondAnswers.count, 2, "once each")
    Do $$$AssertEquals(..Report().secondAnswers.canTell, 0, "an item whose StayConnected cannot be read: can't tell")
}

/// A warning of the engine's in the event log.
Method Said(text As %String, item As %String, at As %Integer)
{
    Set log = ##class(Ens.Util.Log).%New()
    Set log.Type = 3, log.Text = text, log.ConfigName = item, log.TimeLogged = ..Engine(..At(at)), log.Job = $JOB
    Do $$$AssertStatusOK(log.%Save(), "a log row")
}

/// The two forms of the card: it answered others, or the whole feed is silent.
Method TestTheWords()
{
    Do ..Begun(20)
    For i = 1:1:3 { Do ..Sent("W" _ i, 310, 311) }
    For i = 1:1:5 { Do ..Sent("V" _ i, 400, 401), ..Answer("AA", "V" _ i, 420) }
    Do ..Poll(4000)
    Set words = $CLASSMETHOD(..#INDEX, "GroupWords", ..Group(), ..Profile(), ..At(4000)), text = ..Joined(words)
    Do $$$AssertTrue((text [ (..Receiver _ " accepted 3 messages")) && (text [ "within 1 hour") && (text [ "It answered 5 others in that time. They may not have been filed."), "some were answered: " _ text)
    Do $$$AssertTrue($PIECE(text, " / ", words.%Size()) = "Do not send them again before the receiver has been checked: it may hold them.", "and what not to do")
    Do $$$AssertNotTrue(text [ "UTPATIENT", "no patient in it")
    Do ..Answer("AA", "W1", 4010), ..Answer("AA", "W2", 4010)
    Do ..Poll(4020)
    Set text = ..Joined($CLASSMETHOD(..#INDEX, "GroupWords", ..Group(), ..Profile(), ..At(4020)))
    Do $$$AssertTrue((text [ "accepted 1 message and") && (text [ "has not answered it within"), "one left: " _ text)

    // A busy receiver: no more are counted than the sentence needs.
    Set name = ..Receiver, ns = $NAMESPACE, at = ..At(500)
    For i = 1:1:1001 {
        Set header = "UT-" _ $JOB _ "-" _ i
        &sql(INSERT INTO Shutter_Store.SentMessage (Receiver, Namespace, HeaderId, State, SentAt) VALUES (:name, :ns, :header, 'confirmed', :at))
    }
    Set text = ..Joined($CLASSMETHOD(..#INDEX, "GroupWords", ..Group(), ..Profile(), ..At(4020)))
    Do $$$AssertTrue(text [ "It answered more than 1,000 others in that time. It may not have been filed.", "a thousand and some: " _ text)

    // Nothing at all since before the oldest.
    Do ..OnAfterOneTest(), ..OnBeforeOneTest()
    Do ..Begun(20)
    For i = 1:1:3 { Do ..Sent("S" _ i, 310, 311) }
    Do ..Poll(4000)
    Set text = ..Joined($CLASSMETHOD(..#INDEX, "GroupWords", ..Group(), ..Profile(), ..At(4000)))
    Do $$$AssertTrue((text [ ("The answer feed from " _ ..Receiver _ " has been silent since ")) && (text [ "Check the feed first."), "the feed is silent: " _ text)
    Do $$$AssertTrue(text [ "Do not send them again", "and the same caution")
    // The other receiver of the feed is answered: the feed works.
    Do ..OnAfterOneTest(), ..OnBeforeOneTest()
    Set profile = {"receivers": [(..Entry()), (..Entry(, ..Receiver _ " two", "UT Lab Two Out"))]}
    Do ..Begun(20, profile)
    Do ..Sent("T1", 310, 311), ..Sent("T2", 310, 311, {"item": "UT Lab Two Out"}), ..Answer("AA", "T2", 1000)
    Do ..Poll(4000, profile)
    Set text = ..Joined($CLASSMETHOD(..#INDEX, "GroupWords", ..Group(), profile, ..At(4000)))
    Do $$$AssertTrue((text [ "It answered no other in that time") && '(text [ "silent"), "one application is silent, the feed is not: " _ text)
}

ClassMethod Joined(words As %DynamicArray) As %String
{
    Set text = ""
    Set iter = words.%GetIterator()
    While iter.%GetNext(.i, .one) { Set text = text _ $SELECT(i = 0: "", 1: " / ") _ one }
    Quit text
}

/// The Doctor names a watch gone blind and the receivers that never said what their ACK proves. It reads nothing of a watched
/// namespace, since it may run where that is not allowed.
Method TestTheDoctor()
{
    Set profile = ..Profile(), profile.receivers.%Get(0)."ack_level" = "commit"
    Do profile.receivers.%Push({"name": "UT Undeclared", "watch": {"namespace": "UTNOSUCH", "item": "UT Out"}})
    Do ..Poll(0, profile), ..Poll(4000, profile)
    Set out = $CLASSMETHOD(..#INDEX, "Doctor", profile, ..At(4005))
    Do $$$AssertEquals(out."no_ack_level".%ToJSON(), "[""UT Undeclared""]", "who declares nothing")
    Set one = out.receivers.%Get(0)
    Do $$$AssertEquals(one.receiver _ "|" _ one.mode _ "|" _ one.state _ "|" _ one.feed, ..Receiver _ "|on|cant_judge|" _ ..#FEED, "and the receiver it can't judge")
    Do $$$AssertEquals($CLASSMETHOD(..#INDEX, "Doctor", {"receivers": []}, ..At(4005)).%ToJSON(), "{}", "nothing watched: nothing to say")
}

/// The service in front of the feed, by a real one: ADT In sets AckMode Never and leaves IgnoreInboundAck as stock IRIS has it, on.
Method TestTheFeedsOwnSettings()
{
    Set profile = {"receivers": [(..Entry(, , , "ADT In"))]}
    Do ..Poll(0, profile)
    Set one = $CLASSMETHOD(..#INDEX, "Doctor", profile, ..At(5)).receivers.%Get(0)
    Do $$$AssertEquals(one.service _ "|" _ one."ignore_inbound_ack" _ "|" _ one."ack_mode", "ADT In|1|Never", "as the engine has them")
    Do $$$AssertEquals(one.notes.%ToJSON(), "[""IgnoreInboundAck is on at ADT In, so the engine drops the answers: turn it off""]", "and what is wrong with them")
}

/// It rolls back and starts again: a poll that fails half way repeats nothing it has done.
Method TestEachAnswerIsReadOnce()
{
    Do ..Poll(0)
    Set h = ..Sent("ONCE", 10, 11)
    Do ..Answer("AA", "ONCE", 20), ..Answer("AA", "STRANGE", 5000)
    Do ..Poll(5100)
    // The walk is asked to read the same headers again, as after a mark that was not saved.
    Set ^Shutter.Group("mark", "answers", "receiver", ..Receiver, "walk") = h - 1
    Do ..Poll(5110), ..Poll(5120)
    Do $$$AssertEquals(..Row(h) _ "|" _ ..Report().unmatched, "confirmed|9|1", "read again, changed nothing")
    Do $$$AssertEquals(+$GET(^Shutter.Group("mark", "answers", "receiver", ..Receiver, "matched")), 1, "and one answer was counted once")
}

}
