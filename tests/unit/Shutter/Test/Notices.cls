/// The notices (CONTRACTS 21.7): what is due and when, what is gathered into one, what it says and never says, and which way it
/// goes. The clock is an argument, so nothing here waits. The watched namespace, the mail and the profile are
/// Shutter.Test.FakeNotices'; tests/e2e/notices_check.py plays the same on a real one.
Class Shutter.Test.Notices Extends %UnitTest.TestCase
{

Parameter NS = "UNITNS";

/// A receiver of this test alone, in the profile it is given.
Property Receiver As %String;

Property Groups As %String(MAXLEN = "");

Method OnBeforeOneTest() As %Status
{
    Kill ^||Notices
    Kill ^Shutter.Group("part", ##class(Shutter.Test.FakeNotices).#PART), ^Shutter.Group("mark", ##class(Shutter.Test.FakeNotices).#PART)
    Set ^||Notices("cases") = "C-UN-" _ $JOB _ "-", ^||Notices("receivers") = "Unit N " _ $JOB _ " ", ^||n = $GET(^||n)
    Set ..Receiver = ^||Notices("receivers") _ $INCREMENT(^||n), ..Groups = ""
    Do ..Profile()
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.""Case"" WHERE CaseId %STARTSWITH ?", ^||Notices("cases"))
    While rs.%Next() { Do ##class(Shutter.Store.Case).PurgeCase(rs.%Get("ID")) }
    For i = 1:1:$LISTLENGTH(..Groups) {
        Set id = $LIST(..Groups, i)
        For table = "GroupMember", "GroupEvent" { Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId = ?", id) }
        Do ##class(Shutter.Store.Group).%DeleteId(id)
    }
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.Notice WHERE Namespace = ? OR Namespace IS NULL OR Subject %STARTSWITH ? OR Receiver %STARTSWITH ?", ..#NS, "case:" _ ^||Notices("cases"), ^||Notices("receivers"))
    While rs.%Next() { Do ##class(Shutter.Store.Notice).%DeleteId(rs.%Get("ID")) }
    Kill ^Shutter.Group("part", ##class(Shutter.Test.FakeNotices).#PART), ^Shutter.Group("mark", ##class(Shutter.Test.FakeNotices).#PART)
    Kill ^Shutter.AlertIntake("notice"), ^||Notices
    Quit $$$OK
}

/// The profile in force for the fake: notices on, one receiver with an address, London time, a sign-in address. over's keys win.
Method Profile(over As %DynamicObject = "", names As %DynamicArray = "")
{
    Set p = {"notices": {"enabled": true}, "feed": {"time_zone": "Europe/London"}, "reminders": {"sign_in_url": "https://shutter.example/shutter/"}, "mail": {"allowed_domains": ["example.org"]}, "receivers": []}
    If '$ISOBJECT(names) Set names = [(..Receiver)]
    Set it = names.%GetIterator()
    While it.%GetNext(, .name) { Do p.receivers.%Push({"name": (name), "watch": {"namespace": (..#NS), "item": "Out"}, "mail": {"to": ["team@example.org"], "on": ["open"]}}) }
    If $ISOBJECT(over) { Set it = over.%GetIterator() While it.%GetNext(.k, .v) { Do p.%Set(k, v) } }
    Set ^||Notices("profile") = p.%ToJSON()
}

/// The time so many minutes after ten in the morning, 27 December, UTC.
ClassMethod At(minutes As %Numeric) As %String
{
    Quit $PIECE(##class(Shutter.Util.Time).PlusMillis("2026-12-27T10:00:00Z", minutes * 60000), ".", 1) _ "Z"
}

/// A case that began to wait for an approval so many minutes after ten.
Method WaitingCase(minutes As %Numeric, receiver As %String = "", over As %DynamicObject = "") As Shutter.Store.Case
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = ^||Notices("cases") _ $INCREMENT(^||n), c.OperationKey = "UN^NOTICE^" _ c.CaseId
    Set c.State = "awaiting_approval", c.FailureKind = "rejected", c.SourceNamespace = ..#NS
    Set c.Receiver = $SELECT(receiver = "": ..Receiver, 1: receiver)
    If $ISOBJECT(over) { Set it = over.%GetIterator() While it.%GetNext(.k, .v) { Set $PROPERTY(c, k) = v } }
    Do $$$AssertStatusOK(c.%Save(), "a case")
    Do ..Event(c, "rehearsing", "awaiting_approval", minutes)
    Quit c
}

Method Event(c As Shutter.Store.Case, from As %String, to As %String, minutes As %Numeric)
{
    Set e = ##class(Shutter.Store.CaseEvent).%New()
    Do e.CaseSetObjectId(c.%Id())
    Set e.Seq = $INCREMENT(^Shutter.Counter("event", c.%Id())), e.Kind = "state", e.FromState = from, e.ToState = to
    Set e.At = $PIECE(..At(minutes), "Z") _ ".500Z", e.Text = "SECRETNAME", e.Actor = "system"
    Do $$$AssertStatusOK(e.%Save(), "its event " _ to)
}

/// The case's approval decided at a time, and if again is set, a new wait begun then.
Method Decide(c As Shutter.Store.Case, minutes As %Numeric, again As %Boolean = 0)
{
    Do ..Event(c, "awaiting_approval", "approved", minutes)
    Set c.State = "executing"
    If again Set c.State = "awaiting_approval" Do ..Event(c, "rehearsing", "awaiting_approval", minutes + .5)
    Do $$$AssertStatusOK(c.%Save(), "decided")
}

/// So many more messages in a group of the receiver's.
Method Grow(kind As %String, count As %Integer, ruleId As %String = "", cause As %String = "", receiver As %String = "", ns As %String = {..#NS}) As Shutter.Store.Group
{
    For i = 1:1:count {
        Set message = {"namespace": (ns), "headerId": ($INCREMENT(^||n)), "controlId": "CTL-SECRET-9", "at": (..At(0)), "code": "103"}
        Do $$$AssertStatusOK(##class(Shutter.Store.Group).Put({"kind": (kind), "receiver": ($SELECT(receiver = "": ..Receiver, 1: receiver)), "namespace": (ns), "ruleId": (ruleId), "cause": (cause), "label": "SITELABEL"}, message, .g), "a message in a group")
    }
    If '$LISTFIND(..Groups, g.%Id()) Set ..Groups = ..Groups _ $LISTBUILD(g.%Id())
    Quit g
}

/// One poll as Group Watch makes it: the part, then how it went.
Method Poll(minutes As %Numeric, ok As %Boolean = 1) As %String
{
    Set sc = ##class(Shutter.Test.FakeNotices).Poll(..At(minutes))
    Set ^Shutter.Group("part", ##class(Shutter.Test.FakeNotices).#PART) = $LISTBUILD(..At(minutes))
    If ok Do $$$AssertStatusOK(sc, "the poll at " _ minutes _ " minutes")
    Do $$$AssertEquals($TLEVEL, 0, "no transaction left open")
    Quit $SELECT($$$ISERR(sc): $SYSTEM.Status.GetErrorText(sc), 1: "")
}

/// What the watched namespace would be given now, as an array of texts; raise set, each is raised at that minute.
Method Due(raise As %Numeric = "") As %DynamicArray
{
    Set out = [], due = ##class(Shutter.Test.FakeNotices).DueFor(..#NS), it = due.%GetIterator()
    While it.%GetNext(, .one) {
        Do out.%Push(one.text)
        If raise '= "" Set ^||Notices("raised", ..#NS, +one.key) = $PIECE(..At(raise), "Z") _ ".100Z"
    }
    Quit out
}

/// A poll, then everything due raised half a minute later.
Method PollAndRaise(minutes As %Numeric) As %DynamicArray
{
    Do ..Poll(minutes)
    Quit ..Due(minutes + .5)
}

/// The notice rows of this test as "event state route", oldest first.
Method Rows() As %String
{
    Set out = "", rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Event, State, Route FROM Shutter_Store.Notice WHERE Subject %STARTSWITH ? OR Receiver %STARTSWITH ? ORDER BY ID", "case:" _ ^||Notices("cases"), ^||Notices("receivers"))
    While rs.%Next() { Set out = out _ $SELECT(out = "": "", 1: ", ") _ $ZSTRIP(rs.%Get("Event") _ " " _ rs.%Get("State") _ " " _ rs.%Get("Route"), "<>W") }
    Quit out
}

/// When an approval is about to expire: so many hours before its end, or at half of a wait too short for that.
Method TestWhenAnApprovalIsAboutToExpire()
{
    For row = "86400,4,2026-12-28T06:00:00Z", "86400,1,2026-12-28T09:00:00Z", "28800,4,2026-12-27T14:00:00Z", "28799,4,2026-12-27T13:59:59Z", "3600,4,2026-12-27T10:30:00Z", "600,168,2026-12-27T10:05:00Z", "0,4," {
        Do $$$AssertEquals(##class(Shutter.Util.Notices).ExpiringAt("2026-12-27T10:00:00.250Z", $PIECE(row, ",", 1), $PIECE(row, ",", 2)), $PIECE(row, ",", 3), "a wait of " _ $PIECE(row, ",", 1) _ " s, " _ $PIECE(row, ",", 2) _ " h")
    }
}

/// An approval is told at the next poll, one that waits when notices are switched on included, and once; a new wait of the same
/// case is told again.
Method TestApprovalWaiting()
{
    Set old = ..WaitingCase(-60)
    Set said = ..PollAndRaise(0)
    Do $$$AssertEquals(said.%Size(), 1, "the approval that waits at the switch-on is told")
    Do $$$AssertEquals($PIECE(said.%Get(0), " (notice"), "Shutter: 1 case for " _ ..Receiver _ " waits for an approval. It expires on 28 Dec at 09:00. " _ old.CaseId _ ". Sign in: https://shutter.example/shutter/", "in these words")
    For m = 1, 2, 30 { Do $$$AssertEquals(..PollAndRaise(m).%Size(), 0, "not again at " _ m _ " minutes") }
    Do $$$AssertEquals(..Rows(), "approval_waiting raised alert", "its row")
    Do ..Decide(old, 40)
    Do $$$AssertEquals(..PollAndRaise(41).%Size(), 0, "decided: nothing")
    Do ..Decide(old, 50, 1)
    Set said = ..PollAndRaise(51)
    Do $$$AssertEquals(said.%Size(), 1, "a new wait is told")
    Do $$$AssertTrue(said.%Get(0) [ "on 28 Dec at 10:50", "with its own end: " _ said.%Get(0))
}

Method TestApprovalExpiring()
{
    Do ..Profile({"notices": {"enabled": true, "events": ["approval_expiring"]}})
    Set ^||Notices("wait") = 3600
    Set c = ..WaitingCase(0)
    For m = 0, 15, 29.95 { Do $$$AssertEquals(..PollAndRaise(m).%Size(), 0, "not yet at " _ m _ " minutes") }
    Set said = ..PollAndRaise(30.1)
    Do $$$AssertEquals(said.%Size(), 1, "at half of a wait of an hour")
    Do $$$AssertEquals($PIECE(said.%Get(0), " (notice"), "Shutter: 1 approval for " _ ..Receiver _ " expires at 11:00. After that nothing is sent until a person acts. " _ c.CaseId _ ". Sign in: https://shutter.example/shutter/", "in these words")
    Do $$$AssertEquals(..PollAndRaise(45).%Size(), 0, "once")
    // Past its end, the workflow's own alarm decides: nobody is told that it is about to expire.
    Set late = ..WaitingCase(46)
    Do $$$AssertEquals(..PollAndRaise(107).%Size(), 0, "past its end")
    // No limit on the wait: nothing expires.
    Set ^||Notices("wait") = 0
    Set c = ..WaitingCase(108)
    Do $$$AssertEquals(..PollAndRaise(100000).%Size(), 0, "a wait with no end")
}

/// A group is told when it opens and after a day if it has grown; one open at the switch-on is only noted.
Method TestGroups()
{
    Set day = 1440
    Set before = ..Grow("no_answer", 3)
    Do $$$AssertEquals(..PollAndRaise(0).%Size(), 0, "open at the switch-on: nobody is told")
    Do $$$AssertEquals(..Rows(), "no_answer noted", "and it is noted")
    Set after = ..Grow("no_case", 2)
    Set said = ..PollAndRaise(1)
    Do $$$AssertEquals(said.%Size(), 1, "a new group is told")
    Do $$$AssertEquals($PIECE(said.%Get(0), " (notice"), "Shutter: 2 failed messages for " _ ..Receiver _ " have no case. See group " _ after.%Id() _ " on the Incidents page. Sign in: https://shutter.example/shutter/", "in these words")
    Do ..Grow("no_case", 5)
    For m = 11, 600, day { Do $$$AssertEquals(..PollAndRaise(m).%Size(), 0, "grown within a day: nothing at " _ m) }
    Set said = ..PollAndRaise(day + 2)
    Do $$$AssertEquals(said.%Size(), 1, "grown, after a day")
    Do $$$AssertTrue(said.%Get(0) [ "7 failed messages for " _ ..Receiver _ " have no case (2 when last told)", said.%Get(0))
    Do $$$AssertEquals(..PollAndRaise(3 * day).%Size(), 0, "not grown since: nothing")
    Do ..Grow("no_answer", 1)
    Set said = ..PollAndRaise((3 * day) + 1)
    Do $$$AssertEquals(said.%Size(), 1, "the one noted at the switch-on is told once it grows, a day on")
    Do $$$AssertTrue(said.%Get(0) [ ("4 messages that " _ ..Receiver _ " accepted have no answer from its application. See"), "with no word of an earlier count, since nobody was told: " _ said.%Get(0))
    Do after.%Reload(), $$$AssertStatusOK(##class(Shutter.Store.Group).Close(after.%Id(), after.Version, "done", "unit"), "closed")
    Do $$$AssertEquals(..PollAndRaise(5 * day).%Size(), 0, "a closed group is not told")
}

/// Refusals by cause: one cause is named in Shutter's own words, never the site's label or the receiver's; several are gathered.
Method TestCauses()
{
    Do ..Poll(0)
    Set a = ..Grow("cause", 2, "r1", "unknown_code")
    Set said = ..PollAndRaise(1)
    Do $$$AssertTrue(said.%Get(0) [ (..Receiver _ " refused 2 messages for one cause: a code it does not know. See group " _ a.%Id()), said.%Get(0))
    Set b = ..Grow("cause", 1, "r2", "duplicate"), c = ..Grow("cause", 3)
    Do $$$AssertEquals(..PollAndRaise(5).%Size(), 0, "within ten minutes: held")
    Set said = ..PollAndRaise(11.5)
    Do $$$AssertEquals(said.%Size(), 1, "then one for both")
    Do $$$AssertTrue(said.%Get(0) [ (..Receiver _ " refused 4 messages, in 2 groups by cause. See groups " _ b.%Id() _ ", " _ c.%Id()), said.%Get(0))
}

/// A receiver whose answers cannot be judged: once a day.
Method TestCantJudge()
{
    Do ..Profile(, [(..Receiver), (..Receiver _ "b")])
    Set ^||Notices("cantJudge") = [{"receiver": (..Receiver), "why": "SECRETNAME"}].%ToJSON()
    Do $$$AssertEquals(..PollAndRaise(0).%Size(), 0, "so at the switch-on: noted")
    Set ^||Notices("cantJudge") = [{"receiver": (..Receiver), "why": "SECRETNAME"}, {"receiver": (..Receiver _ "b"), "why": "x"}].%ToJSON()
    Set said = ..PollAndRaise(1)
    Do $$$AssertEquals(said.%Size(), 1, "a new one is told")
    Do $$$AssertTrue(said.%Get(0) [ ("cannot tell whether " _ ..Receiver _ "b answers"), said.%Get(0))
    // Gone for a while and back: still once a day.
    Set ^||Notices("cantJudge") = "[]"
    Do $$$AssertEquals(..PollAndRaise(30).%Size(), 0, "judged again")
    Set ^||Notices("cantJudge") = [{"receiver": (..Receiver _ "b"), "why": "x"}].%ToJSON()
    Do $$$AssertEquals(..PollAndRaise(60).%Size(), 0, "back within the day")
    Do $$$AssertEquals(..PollAndRaise(1442).%Size(), 1, "still so a day later")
}

/// Five approvals in ten minutes are two notices; another receiver's is not held back by them.
Method TestGathering()
{
    Set other = ..Receiver _ "b", count = 0
    Do ..Profile(, [(..Receiver), (other)])
    Do ..Poll(-1)
    For m = 0:1:20 {
        If (m < 10) && (m # 2 = 0) Set case(m) = ..WaitingCase(m).CaseId
        If m = 3 Do ..WaitingCase(m, other)
        Set said = ..PollAndRaise(m + .1), it = said.%GetIterator()
        While it.%GetNext(, .text) {
            If text [ other Set others = $GET(others) _ m _ " " Continue
            Set count = count + 1, text(count) = text, at(count) = m
        }
    }
    Do $$$AssertEquals(count, 2, "two notices for five approvals")
    Do $$$AssertEquals($GET(at(1)) _ "," _ $GET(at(2)), "0,11", "the first at once, the second at the first poll ten minutes after it was raised")
    Do $$$AssertTrue($GET(text(1)) [ ("1 case for " _ ..Receiver _ " waits"), $GET(text(1)))
    Do $$$AssertTrue($GET(text(2)) [ ("4 cases for " _ ..Receiver _ " wait for an approval. The first expires on 28 Dec at 10:02. " _ case(2) _ ", " _ case(4) _ ", " _ case(6) _ ", " _ case(8) _ "."), $GET(text(2)))
    Do $$$AssertEquals($GET(others), "3 ", "the other receiver's at once")
}

/// The text with every field empty, for every event and none.
Method TestEmptyFields()
{
    For event = "approval_waiting", "approval_expiring", "no_case", "no_answer", "cause", "cant_judge", "" {
        For given = {}, {"event": (event)}, {"event": (event), "receiver": null, "subjects": [{}], "endsAt": null, "now": "", "zone": "", "url": ""} {
            Set text = ##class(Shutter.Util.Notices).Compose(given)
            Do $$$AssertTrue(($EXTRACT(text, 1, 7) = "Shutter") && ($LENGTH(text) < 1000) && ($ZSTRIP(text, "*C") = text), event _ ": " _ text)
        }
    }
    Do $$$AssertTrue(##class(Shutter.Util.Notices).Compose({"event": "approval_waiting", "subjects": [{"id": "C-1"}]}) [ "1 case for a receiver the site profile does not list waits for an approval. C-1.", "no name, no end: neither is made up")
    // Many cases: ten are named, the rest counted, within what a notice holds.
    Set many = []
    For i = 1:1:500 { Do many.%Push({"id": ("C-" _ $EXTRACT(1000000 + i, 2, 7))}) }
    Set text = ##class(Shutter.Util.Notices).Compose({"event": "approval_waiting", "receiver": ($JUSTIFY("x", 128)), "subjects": (many), "url": ("https://" _ $TRANSLATE($JUSTIFY("", 900), " ", "a"))})
    Do $$$AssertTrue((text [ "C-000010, and 490 more.") && ($LENGTH(text) <= 1000), $LENGTH(text) _ " characters: " _ $EXTRACT(text, 1, 400))
}

/// A line break in a receiver's name starts no second header and no second line, in the alert, the email and the file.
Method TestLineBreakInAName()
{
    Set name = ..Receiver _ $CHAR(13, 10) _ "Bcc: other@example.org" _ $CHAR(10) _ "x"
    Do ..Profile(, [(name)])
    Set ^||Notices("route", ..#NS) = "mail"
    Do ..WaitingCase(0, name)
    Do ..Poll(0)
    Set mail = $GET(^||Notices("mail", 1))
    Do $$$AssertTrue($LISTLENGTH(mail) = 4, "an email is handed on")
    Set subject = $LISTGET(mail, 3)
    Do $$$AssertEquals($ZSTRIP(subject, "*C"), subject, "the subject is one line")
    Do $$$AssertEquals($LENGTH($PIECE($LISTGET(mail, 4), "Shutter: ", 2), $CHAR(10) _ "Bcc:"), 1, "the text has no line of its own from it")
    Set op = ##class(Shutter.Operation.EscalationMail).%New("Escalation Mail Test")
    Set op.OutputFolder = ##class(%File).NormalizeDirectory($SYSTEM.Util.ManagerDirectory() _ "shutter-notice-mail-test")
    Set path = op.WriteNamed("notice-ut.eml", $LISTGET(mail, 2), subject, $LISTGET(mail, 4))
    Set f = ##class(%Stream.FileCharacter).%New(), f.TranslateTable = "UTF8", headers = 0, bcc = 0
    Do f.LinkToFile(path)
    While 'f.AtEnd {
        Set line = f.ReadLine()
        Quit:$ZSTRIP(line,"*C")=""
        If $EXTRACT(line, 1, 8) = "Subject:" Set headers = headers + 1
        If $EXTRACT(line, 1, 4) = "Bcc:" Set bcc = bcc + 1
    }
    Do $$$AssertEquals(headers _ "|" _ bcc, "1|0", "the file has one Subject and no Bcc")
    Kill f
    Do ##class(%File).Delete(path), ##class(%File).RemoveDirectory(op.OutputFolder)
}

/// A full run, every event by the alert, by email and to nobody: no identifier, name, refusal or label of the fixtures anywhere.
Method TestPrivacy()
{
    Set secrets = "MRN-SECRET-7,ENC-SECRET-7,CTL-SECRET-9,SECRETNAME,9997001001,SITELABEL,103,SITE-SECRET"
    Set over = {"PatientId": "MRN-SECRET-7", "PatientIdAuthority": "SITE-SECRET", "EncounterId": "ENC-SECRET-7", "SourceMessageId": "CTL-SECRET-9", "FailureText": "AE 103 SECRETNAME not known", "Headline": "MRN-SECRET-7 SECRETNAME", "Outcome": "SECRETNAME", "FailureReasonCode": "103"}
    Set top = $GET(^Ens.Util.LogD, 0), seen = ""
    Do ..Poll(0)
    For route = "alert", "mail", "nobody" {
        Set ^||Notices("route", ..#NS) = $SELECT(route = "alert": "alert", 1: "mail"), start = $CASE(route, "alert": 1, "mail": 2000, : 4000)
        Set ..Receiver = ^||Notices("receivers") _ $INCREMENT(^||n)
        Do ..Profile($SELECT(route = "nobody": {"receivers": [{"name": (..Receiver)}]}, 1: ""))
        Set ^||Notices("wait") = 3600
        // One case of the profile's receiver, and one whose receiver is a caller's words.
        Do ..WaitingCase(start, , over), ..WaitingCase(start, "SYNTH^SECRETNAME 9997001001", over)
        Do ..Grow("no_case", 2), ..Grow("no_answer", 2), ..Grow("cause", 2, "r1", "patient_not_found")
        Set ^||Notices("cantJudge") = [{"receiver": (..Receiver), "why": "SECRETNAME 103"}].%ToJSON()
        For m = 0, 31 {
            Set seen = seen _ ..Poll(start + m, 0) _ $CHAR(10)
            Set said = ..Due(start + m + .1), it = said.%GetIterator()
            While it.%GetNext(, .text) { Set seen = seen _ text _ $CHAR(10) }
        }
        Set seen = seen _ ..Poll(start + 32, 0) _ $CHAR(10)
    }
    For i = 1:1:$GET(^||Notices("mail")) { Set seen = seen _ $LISTTOSTRING(^||Notices("mail", i), $CHAR(10)) _ $CHAR(10) }
    Do $$$AssertEquals($GET(^||Notices("mail")), 6, "each of the six events went by email too")
    Set seen = seen _ ##class(Shutter.Test.FakeNotices).Doctor().%ToJSON() _ $CHAR(10)
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Event, Subject, Receiver, Namespace, State, Route, Text, Problem FROM Shutter_Store.Notice WHERE Receiver %STARTSWITH ? OR Subject %STARTSWITH ?", ^||Notices("receivers"), "case:" _ ^||Notices("cases"))
    While rs.%Next() {
        For col = "Event", "Subject", "Receiver", "Namespace", "State", "Route", "Text", "Problem" { Set seen = seen _ rs.%Get(col) _ $CHAR(10) }
        Set event(rs.%Get("Event")) = "", state(rs.%Get("State")) = ""
    }
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceClass LIKE '%Notice%'", top)
    While rs.%Next() { Set seen = seen _ rs.%Get("Text") _ $CHAR(10) }
    For e = "approval_waiting", "approval_expiring", "no_case", "no_answer", "cause", "cant_judge" { Do $$$AssertTrue($DATA(event(e)), "the run had " _ e) }
    For s = "raised", "not_sent" { Do $$$AssertTrue($DATA(state(s)), "and a notice " _ s) }
    For i = 1:1:$LENGTH(secrets, ",") {
        Set secret = $PIECE(secrets, ",", i)
        // The run's own numbers can hold the code's digits, so it is looked for as a word.
        Do $$$AssertNotTrue($SELECT(secret = 103: $MATCH(seen, "(?s).*(^|[^0-9C-])103([^0-9]|$).*"), 1: seen [ secret), "nothing says " _ secret)
    }
}

/// A storm: what a poll reads grows with what waits, never with its square. Counted in global references, so it is the same on a
/// slow machine. A look-up of each case's notice can read the whole table, since IRIS chooses that plan while the table is small.
Method TestAStorm()
{
    Set ^||Notices("route", ..#NS) = "alert"
    Do ..Poll(0)
    For size = 50, 200 {
        For i = $GET(made) + 1:1:size {
            Set c = ##class(Shutter.Store.Case).%New(), c.CaseId = ^||Notices("cases") _ $INCREMENT(^||n), c.OperationKey = "UN^NOTICE^" _ c.CaseId
            Set c.State = "awaiting_approval", c.FailureKind = "rejected", c.SourceNamespace = ..#NS, c.Receiver = ..Receiver
            $$$ThrowOnError(c.%Save())
            Set e = ##class(Shutter.Store.CaseEvent).%New()
            Do e.CaseSetObjectId(c.%Id())
            Set e.Seq = $INCREMENT(^Shutter.Counter("event", c.%Id())), e.Kind = "state", e.ToState = "awaiting_approval", e.At = ..At(1), e.Actor = "system"
            $$$ThrowOnError(e.%Save())
        }
        Set made = size, at = $SELECT(size = 50: 1, 1: 20)
        Do $$$AssertEquals(..PollAndRaise(at).%Size(), 1, "one notice for " _ size)
        Do ..Poll(at + 1)
        // The next have nothing to say, as nearly every poll. The least of three, since IRIS can make a query's plan again in one.
        For i = 2:1:4 {
            Set from = $SYSTEM.Process.GlobalReferences($JOB)
            Do ..Poll(at + i)
            Set spent = $SYSTEM.Process.GlobalReferences($JOB) - from
            If '$DATA(reads(size)) || (spent < $GET(reads(size))) Set reads(size) = spent
        }
    }
    Do $$$AssertTrue(reads(200) < (6 * reads(50)), "four times as many: " _ reads(50) _ " references, then " _ reads(200))
}

/// A case's namespace is the forwarder's word for it, any 64 characters, and a group can take it from its cases. One that neither the
/// profile nor the onboarding watches counts as none: no text of it goes anywhere, it is never switched to, and the notices about a
/// receiver stay gathered however many names were made up.
Method TestANamespaceNobodyWatches()
{
    Set sentence = "Ring 0800 496 0123 about the lab results", address = "https://sign-in.example/shutter?next=1", path = "^^/usr/irissys/mgr/"
    Do ..Poll(0)
    Do ..WaitingCase(1, , {"SourceNamespace": (sentence)}), ..WaitingCase(1, , {"SourceNamespace": (address)}), ..WaitingCase(1, , {"SourceNamespace": (path)}), ..WaitingCase(1, , {"SourceNamespace": ""})
    Do ..Grow("cause", 1, "r1", "duplicate", , sentence), ..Grow("cause", 1, "r2", "duplicate", , address)
    Do ..Poll(1)
    Do $$$AssertEquals($GET(^||Notices("mail")), 2, "one email about the approvals and one about the refusals, whatever the names")
    Do ..WaitingCase(2, , {"SourceNamespace": "ANOTHER NAME"}), ..Poll(2), ..Poll(10.9)
    Do $$$AssertEquals($GET(^||Notices("mail")), 2, "another name gets no email of its own inside the ten minutes")
    Do ..Poll(11.1)
    Do $$$AssertEquals($GET(^||Notices("mail")), 3, "it is in the next")
    Set seen = ""
    For i = 1:1:$GET(^||Notices("mail")) { Set seen = seen _ $LISTTOSTRING(^||Notices("mail", i), $CHAR(10)) _ $CHAR(10) }
    Do $$$AssertTrue(seen [ ("4 cases for " _ ..Receiver _ " wait"), "the four, one of them with no namespace at all: " _ seen)
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT Receiver, Namespace, Route, Text, Problem FROM Shutter_Store.Notice WHERE Receiver %STARTSWITH ? OR Subject %STARTSWITH ?", ^||Notices("receivers"), "case:" _ ^||Notices("cases"))
    While rs.%Next() { For col = "Receiver", "Namespace", "Route", "Text", "Problem" { Set seen = seen _ rs.%Get(col) _ $CHAR(10) } }
    Set seen = seen _ ##class(Shutter.Test.FakeNotices).Doctor().%ToJSON() _ $LISTTOSTRING($GET(^||Notices("asked")))
    For text = "0800 496", "RING 0800", "sign-in.example", "SIGN-IN", "irissys", "IRISSYS", "ANOTHER" { Do $$$AssertNotTrue(seen [ text, "no " _ text _ " in an email, a row, the Doctor or a namespace that was read") }
}

/// One the profile names, in the receiver's watch or as the onboarding drafted it, or that the onboarding wired still has the
/// site's own alerts, in whatever case it is written.
Method TestAWatchedNamespaceKeepsItsAlerts()
{
    Set mail = {"to": ["team@example.org"], "on": ["open"]}
    For way = "watch", "namespace", "onboarded", "none" {
        Set ..Receiver = ^||Notices("receivers") _ $INCREMENT(^||n), entry = {"name": (..Receiver), "mail": (mail)}
        If way = "watch" Set entry.watch = {"namespace": "UnitNs", "item": "Out"}
        If way = "namespace" Set entry.namespace = "unitns", entry.item = "Out"
        Set ^||Notices("onboarded") = $SELECT(way = "onboarded": $LISTBUILD(..#NS), 1: "")
        Do ..Profile({"receivers": [(entry)]})
        Do ..WaitingCase(0), ..WaitingCase(0, , {"SourceNamespace": "UnitNs"})
        Do ..Poll(0)
        Set said = ..Due(.5)
        Do $$$AssertEquals(said.%Size(), way '= "none", way _ ": " _ said.%ToJSON())
        If way '= "none" Do $$$AssertTrue(said.%Get(0) [ ("2 cases for " _ ..Receiver), "both are its own, as one notice: " _ said.%Get(0))
        Do ..Poll(1)
    }
    Do $$$AssertEquals($GET(^||Notices("mail")), 1, "and only the one nobody watches went by email")
    // The profile's spelling of it is the engine's for a receiver that cannot be judged too.
    Set ..Receiver = ^||Notices("receivers") _ $INCREMENT(^||n)
    Do ..Profile({"receivers": [{"name": (..Receiver), "mail": (mail), "watch": {"namespace": "UnitNs", "item": "Out"}}]})
    Set ^||Notices("cantJudge") = [{"receiver": (..Receiver), "why": "x"}].%ToJSON()
    Do $$$AssertEquals(..PollAndRaise(2).%Size(), 1, "told as an alert there")
}

/// The job that raises an alert ends before it remembers it: the next one raises it again. Twice at most, never none.
Method TestRestartBetweenTheRaiseAndItsRecord()
{
    Set c = ..WaitingCase(0)
    Do ..Poll(0)
    Set ^||Notices("crash") = 1
    Set service = ##class(Shutter.Test.FakeNoticeService).%New("Shutter Notices")
    Do $$$AssertTrue($ISOBJECT(service), "the service")
    Quit:'$ISOBJECT(service)
    Set service.ShutterNamespace = $NAMESPACE, ended = 0
    Try { Do service.OnProcessInput("", .out) } Catch ex { Set ended = 1 }
    Do $$$AssertEquals(ended _ "|" _ $GET(^||Notices("alerts")), "1|1", "raised, and the job ended")
    For i = 1:1:3 {
        Set service = ##class(Shutter.Test.FakeNoticeService).%New("Shutter Notices"), service.ShutterNamespace = $NAMESPACE
        Do $$$AssertStatusOK(service.OnProcessInput("", .out), "a job after it")
    }
    Do $$$AssertEquals($GET(^||Notices("alerts")), 2, "raised twice, and no more")
    Do $$$AssertEquals($LISTGET($GET(^||Notices("alerts", 2)), 1), "Shutter Notices", "as the item's own alert")
    Do $$$AssertTrue($LISTGET($GET(^||Notices("alerts", 2)), 2) [ c.CaseId, "with the text")
}

/// A number starts again after a reset: the new notice of an old number is raised, though the old one was.
Method TestANumberUsedAgain()
{
    Do ..WaitingCase(0), ..Poll(0)
    Set service = ##class(Shutter.Test.FakeNoticeService).%New("Shutter Notices"), service.ShutterNamespace = $NAMESPACE
    Do service.OnProcessInput("", .out)
    Kill ^Shutter.Group("part", ##class(Shutter.Test.FakeNotices).#PART), ^Shutter.Group("mark", ##class(Shutter.Test.FakeNotices).#PART)
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.Notice WHERE Namespace = ?", ..#NS)
    Set ^||Notices("raised", ..#NS, 1) = $PIECE(..At(.1), "Z") _ ".100Z"
    Do ..Poll(20)
    Do $$$AssertEquals(..Rows(), "approval_waiting due alert", "an alert from before is not taken for this one")
    Do service.OnProcessInput("", .out)
    Do $$$AssertEquals($GET(^||Notices("alerts")), 2, "and it is raised")
}

/// Decided between due and raised: not sent. Of two gathered, the other is.
Method TestDecidedBeforeItIsRaised()
{
    Set c = ..WaitingCase(0)
    Do ..Poll(0)
    Do ..Decide(c, .2)
    Do $$$AssertEquals(..Due().%Size(), 0, "nothing for the watched production")
    Do ..Poll(.3)
    Do $$$AssertEquals(..Rows(), "", "and nothing is kept")
    Set a = ..WaitingCase(1), b = ..WaitingCase(1)
    Do ..Poll(1.1)
    Do ..Decide(a, 1.2)
    Set said = ..Due(1.5)
    Do $$$AssertEquals(said.%Size(), 1, "one notice")
    Do $$$AssertTrue((said.%Get(0) [ ("1 case for " _ ..Receiver _ " waits")) && (said.%Get(0) [ b.CaseId) && (said.%Get(0) '[ a.CaseId), said.%Get(0))
    Do ..Poll(2)
    Do $$$AssertEquals(..Rows(), "approval_waiting raised alert, approval_waiting raised alert", "the notice is settled as a whole")
}

/// No alert in five minutes: the email, to the receiver's own addresses, that says why. A namespace with no way to anybody: at once.
Method TestByEmail()
{
    Set c = ..WaitingCase(0)
    Do ..Poll(0), ..Poll(4.9)
    Do $$$AssertEquals($GET(^||Notices("mail")), "", "four minutes: not yet")
    Do ..Poll(5)
    Do $$$AssertEquals($GET(^||Notices("mail")), 1, "five minutes: an email")
    Set mail = $GET(^||Notices("mail", 1))
    Do $$$AssertEquals($LISTGET(mail, 2), "team@example.org", "to the team")
    Do $$$AssertEquals($LISTGET(mail, 3), "Shutter: " _ ..Receiver _ ", an approval waits", "its subject")
    Do $$$AssertTrue(($LISTGET(mail, 4) [ c.CaseId) && ($LISTGET(mail, 4) [ "no alert in " _ ..#NS _ " for 5 minutes"), $LISTGET(mail, 4))
    Do $$$AssertEquals(..Due().%Size(), 0, "the watched production is not given it any more")
    Do $$$AssertEquals(..Rows(), "approval_waiting mailing mail", "handed over")
    Do ..Poll(6)
    Do $$$AssertEquals($GET(^||Notices("mail")), 1, "once")
    Do ##class(Shutter.Test.FakeNotices).Mailed(+$LISTGET(mail, 1), "", ..At(6.1))
    Do $$$AssertEquals(..Rows(), "approval_waiting mailed mail", "Escalation Mail sent it")
    Set ^||Notices("route", ..#NS) = "mail", ^||Notices("why") = "UNITNS has no item Shutter Notices that is on"
    Do ..WaitingCase(20)
    Do ..Poll(20)
    Set mail = $GET(^||Notices("mail", 2))
    Do $$$AssertTrue($LISTGET(mail, 4) [ "UNITNS has no item Shutter Notices that is on", "no item there: at once, saying so: " _ $LISTGET(mail, 4))
    Do $$$AssertEquals(..Due().%Size(), 0, "and never as an alert too")
    // Escalation Mail that never answers.
    Do ..Poll(30)
    Do $$$AssertTrue(..Poll(36, 0) [ "Escalation Mail", "a quarter of an hour with no answer is said")
    Do $$$AssertEquals(..Rows(), "approval_waiting mailed mail, approval_waiting not_sent mail", "as not sent")
}

/// Nobody to email: not sent, with the reason, in the poll's own words and the Doctor's until it is over.
Method TestNoAddress()
{
    Do ..Profile({"receivers": [{"name": (..Receiver)}]})
    Set ^||Notices("route", ..#NS) = "mail"
    Set c = ..WaitingCase(0)
    Set said = ..Poll(0, 0)
    Do $$$AssertTrue((said [ ..Receiver) && (said [ "no address"), "the page's line: " _ said)
    Do $$$AssertEquals($GET(^||Notices("mail")) _ "|" _ ..Rows(), "|approval_waiting not_sent none", "nothing was handed to the mail")
    Set doctor = ##class(Shutter.Test.FakeNotices).Doctor()
    Do $$$AssertTrue($ISOBJECT(doctor.%Get("not_sent")) && (doctor.%ToJSON() [ "no address") && (doctor.%ToJSON() [ ..Receiver), "the Doctor: " _ doctor.%ToJSON())
    Do $$$AssertTrue(..Poll(1, 0) [ "no address", "still said")
    Do $$$AssertEquals($GET(^||Notices("mail")), "", "and still nothing sent")
    // The profile is given one: the notice that is still true goes at the next poll, and the page's line with it.
    Do ..Profile()
    Do $$$AssertEquals(..Poll(20), "", "an address now")
    Do $$$AssertEquals($GET(^||Notices("mail")) _ "|" _ $LISTGET($GET(^||Notices("mail", 1)), 2) _ "|" _ ..Rows(), "1|team@example.org|approval_waiting mailing mail", "and it goes")
    Kill ^||Notices("mail")
    Do ..Profile({"receivers": [{"name": (..Receiver)}]})
    Do ..Decide(c, 21)
    Do ..Poll(22)
    Set c = ..WaitingCase(30)
    Do $$$AssertTrue(..Poll(41, 0) [ "no address", "another")
    Do ..Decide(c, 42)
    Do $$$AssertEquals(..Poll(43), "", "decided: no longer said")
    // A caller's words for a receiver are never repeated.
    Do ..WaitingCase(60, "Somebody's words")
    Set said = ..Poll(60, 0)
    Do $$$AssertTrue((said '[ "Somebody") && (said [ "a receiver the site profile does not list"), said)
    // An address the site's rules refuse is not written to.
    Do ..Profile({"receivers": [{"name": (..Receiver), "mail": {"to": ["team@elsewhere.example"]}}]})
    Do ..WaitingCase(80)
    Set said = ..Poll(80, 0)
    Do $$$AssertTrue((said [ "mail.to cannot be used") && (said '[ "elsewhere"), "refused by the mail rule, and the address is not repeated: " _ said)
    Do $$$AssertEquals($GET(^||Notices("mail")), "", "nothing sent")
    // An event the site switched off says nothing any more.
    Do ..Profile({"notices": {"enabled": true, "events": ["no_case"]}})
    Do $$$AssertEquals(..Poll(81), "", "nor is an event that is off")
}

/// Shadow mode is as good as off: neither route, and what came meanwhile is told only if it still waits for an approval.
Method TestShadowMode()
{
    Do ..Poll(0)
    Set c = ..WaitingCase(1)
    Do ..Poll(1)
    Set ^||Notices("shadow") = 1
    Do $$$AssertEquals(..Due().%Size(), 0, "due before it, not raised in it")
    Do ..Poll(2)
    Do ..Grow("no_case", 1), ..Poll(3), ..Poll(30)
    Do $$$AssertEquals(..Due().%Size() _ "|" _ $GET(^||Notices("mail")) _ "|" _ ..Rows(), "0||", "neither route, and nothing is kept")
    Set ^||Notices("shadow") = 0
    Set said = ..PollAndRaise(31)
    Do $$$AssertEquals(said.%Size(), 1, "after it: one notice")
    Do $$$AssertTrue(said.%Get(0) [ c.CaseId, "of the approval that still waits")
}

/// Off and on again, for all of it or for one event: what is open then is noted, and what was told is not told twice.
Method TestSwitchedOffAndOn()
{
    Set c = ..WaitingCase(0)
    Do ..PollAndRaise(0), ..Poll(1)
    // Group Watch drops the part's node while the profile has it off.
    Kill ^Shutter.Group("part", ##class(Shutter.Test.FakeNotices).#PART)
    Do ..Grow("no_case", 1)
    Do $$$AssertEquals(..PollAndRaise(60).%Size(), 0, "on again: the group is noted, the approval was told")
    Do ..Profile({"notices": {"enabled": true, "events": ["no_case"]}})
    Do ..Grow("no_answer", 1), ..Poll(70)
    Do ..Profile({"notices": {"enabled": true, "events": ["no_case", "no_answer"]}})
    Do $$$AssertEquals(..PollAndRaise(71).%Size(), 0, "an event added later: what is open then is noted")
    Do ..Grow("no_answer", 1, "r9"), ..Poll(72)
    Do $$$AssertEquals(..Due().%Size(), 1, "what opens after is due")
    Do ..Profile({"notices": {"enabled": false}})
    Do $$$AssertEquals(..Due().%Size(), 0, "switched off before it was raised: not raised")
}

/// Escalation Mail's part: sent where a mail server is set, and never said to be where it only wrote a file.
Method TestTheOperation()
{
    Set op = ##class(Shutter.Test.FakeNoticeMail).%New("Escalation Mail Test"), folder = ##class(%File).NormalizeDirectory($SYSTEM.Util.ManagerDirectory() _ "shutter-notice-mail-test")
    Set op.OutputFolder = folder, op.Adapter = ##class(Shutter.Test.MailAdapter).%New()
    Kill ^||Shutter.TestMail
    Set ^||Notices("route", ..#NS) = "mail"
    Do ..WaitingCase(0), ..Poll(0)
    Set mail = ^||Notices("mail", 1), m = ##class(Shutter.Msg.NoticeSend).%New()
    Set m.Notice = $LISTGET(mail, 1), m.ToAddr = $LISTGET(mail, 2), m.Subject = $LISTGET(mail, 3), m.Body = $LISTGET(mail, 4)
    // Shadow mode came between: not sent, and nothing is said of it.
    Set ^||Notices("shadow") = 1
    Do $$$AssertStatusOK(op.OnNoticeSend(m, .response), "in shadow mode")
    Do $$$AssertEquals(##class(%File).DirectoryExists(folder) _ "|" _ $GET(^||Shutter.TestMail) _ "|" _ ..Rows(), "0||approval_waiting mailing mail", "neither written nor sent")
    Set ^||Notices("shadow") = 0
    Do $$$AssertStatusOK(op.OnNoticeSend(m, .response), "with no mail server")
    Do $$$AssertEquals(..Rows(), "approval_waiting not_sent mail", "a file is nobody told")
    Set path = $PIECE(..Problem(), "a file: ", 2)
    Do $$$AssertTrue(##class(%File).Exists(path), "written, and the reason says where: " _ ..Problem())
    Do ##class(%File).Delete(path), ##class(%File).RemoveDirectory(folder)
    // The message handed round again after a restart, with a mail server by now.
    Set op.Adapter.SMTPServer = "mail.invalid"
    Do $$$AssertStatusOK(op.OnNoticeSend(m, .response), "with a mail server")
    Do $$$AssertEquals($GET(^||Shutter.TestMail) _ "|" _ ..Rows() _ "|" _ ..Problem(), "1|approval_waiting mailed mail|", "sent")
    Do $$$AssertStatusOK(op.OnNoticeSend(m, .response), "and once more")
    Do $$$AssertEquals($GET(^||Shutter.TestMail), 1, "sent once")
    Do $$$AssertEquals(##class(Shutter.Test.FakeNotices).Mailed(m.Notice, "a late refusal"), 0, "a later answer moves nothing")
}

/// The reason on this test's newest notice.
Method Problem() As %String
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 Problem FROM Shutter_Store.Notice WHERE Subject %STARTSWITH ? ORDER BY ID DESC", "case:" _ ^||Notices("cases"))
    Quit $SELECT(rs.%Next(): rs.%Get("Problem"), 1: "")
}

}
