/// The groups' store, Group Watch and the routes' answers (CONTRACTS 21). Every receiver is made up and every row goes after its
/// test. The production's own Group Watch may poll meanwhile: it touches only what a case or an empty group settles.
Class Shutter.Test.Group Extends %UnitTest.TestCase
{

Property Receiver As %String;

Property Cases As %String(MAXLEN = "");

Property SavedParts As %String(MAXLEN = "");

Method OnBeforeOneTest() As %Status
{
    Set ..Receiver = "Unit Lab " _ $JOB _ " " _ $INCREMENT(^||n), ..Cases = ""
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Kill ^Shutter.Group("maxMembers")
    Set like = "Unit Lab " _ $JOB _ " %"
    For table = "GroupMember", "GroupEvent" {
        Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId IN (SELECT ID FROM Shutter_Store.ProblemGroup WHERE Receiver LIKE ?)", like)
    }
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.ProblemGroup WHERE Receiver LIKE ?", like)
    For i = 1:1:$LISTLENGTH(..Cases) { Do ##class(Shutter.Store.Case).%DeleteId($LIST(..Cases, i)) }
    Quit $$$OK
}

ClassMethod Put(problem As %DynamicObject, header As %String, over As %DynamicObject = "", Output g, Output opened, Output added) As %Status
{
    Set m = {"namespace": "UNITNS", "headerId": (header), "at": ("2026-12-27T10:00:" _ $EXTRACT(100 + (header # 60), 2, 3) _ "Z")}
    If $ISOBJECT(over) { Set it = over.%GetIterator() While it.%GetNext(.k, .v) { Do m.%Set(k, v) } }
    Quit ##class(Shutter.Store.Group).Put(problem, m, .g, .opened, .added)
}

Method NewCase(state As %String, disposition As %String = "", header As %String = "") As Shutter.Store.Case
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = "C-UT-" _ $JOB _ "-" _ $INCREMENT(^||n), c.OperationKey = "UT^GROUP^" _ c.CaseId
    Set c.State = state, c.Disposition = disposition, c.FailureKind = "rejected"
    If header '= "" Set c.SourceNamespace = "UNITNS", c.OriginHeaderId = header
    Do $$$AssertStatusOK(c.%Save(), "a case " _ state)
    Set ..Cases = ..Cases _ $LISTBUILD(c.%Id())
    Quit c
}

/// Many messages of one problem make one group; another rule or another kind makes another.
Method TestOneGroupPerProblem()
{
    Set cause = {"kind": "cause", "receiver": (..Receiver), "ruleId": "no-code", "cause": "unknown_code", "label": "No such test"}
    For h = 1:1:5 {
        Do $$$AssertStatusOK(..Put(cause, h, {"code": "103"}, .g, .opened, .added), "message " _ h)
        Do $$$AssertEquals(opened _ added, (h = 1) _ 1, "opened by the first message only, added each time")
    }
    Set id = g.%Id(), version = g.Version
    Do $$$AssertEquals(g.OpenCount, 5, "five open")
    Do $$$AssertStatusOK(..Put(cause, 3, , .g, .opened, .added), "a message read twice")
    Do $$$AssertEquals(opened _ added _ "|" _ g.OpenCount _ "|" _ g.Version, "00|5|" _ version, "adds nothing and moves nothing")
    Do $$$AssertStatusOK(..Put({"kind": "cause", "receiver": (..Receiver)}, 1, , .other, .opened), "no rule matched")
    Do $$$AssertTrue(opened && (other.%Id() '= id), "is a group of its own")
    Do $$$AssertStatusOK(..Put({"kind": "no_case", "receiver": (..Receiver)}, 1, , .third, .opened), "another kind")
    Do $$$AssertTrue(opened && (third.%Id() '= id), "is another")
    Do $$$AssertEquals(g.FirstAt _ "|" _ g.LastAt, "2026-12-27T10:00:01Z|2026-12-27T10:00:05Z", "first and last")
    // Receiver names differ by case in the profile, so the keys do too.
    Do $$$AssertStatusOK(..Put({"kind": "no_case", "receiver": ($ZCONVERT(..Receiver, "U"))}, 1, , .upper, .opened), "another receiver by its case")
    Do $$$AssertTrue(opened, "is not the same problem")
    Do ##class(Shutter.Store.Group).Close(upper.%Id(), upper.Version, "test", "unit")
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.GroupMember WHERE GroupId = ?", upper.%Id())
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.GroupEvent WHERE GroupId = ?", upper.%Id())
    Do ##class(Shutter.Store.Group).%DeleteId(upper.%Id())
}

Method TestRefusedInput()
{
    Do $$$AssertStatusNotOK(..Put({"kind": "other", "receiver": (..Receiver)}, 1, , .g), "an unknown kind")
    Do $$$AssertEquals(g, "", "no group")
    Do $$$AssertStatusNotOK(..Put({"kind": "cause", "receiver": ""}, 1), "no receiver")
    Do $$$AssertStatusNotOK(..Put({"kind": "cause", "receiver": (..Receiver)}, ""), "no header")
    Do $$$AssertEquals(##class(Shutter.Store.Group).Active("cause", ..Receiver), "", "nothing was left behind")
    Do $$$AssertEquals($TLEVEL, 0, "no transaction left open")
}

/// A key longer than an index can hold is a digest, and two long names stay two problems.
Method TestLongNames()
{
    Set long = $TRANSLATE($JUSTIFY("", 128), " ", "x"), g = "Shutter.Store.Group"
    Set a = $CLASSMETHOD(g, "Key", "cause", long, "r"), b = $CLASSMETHOD(g, "Key", "cause", $EXTRACT(long, 2, 128) _ "y", "r")
    Do $$$AssertTrue(($LENGTH(a) <= 200) && (a '= b), "short, and different: " _ a)
}

/// A person's close: the version, the reason, what the next group of the problem says.
Method TestClose()
{
    Set p = {"kind": "cause", "receiver": (..Receiver), "ruleId": "r1", "cause": "other", "call": "Desk", "runbook": "Look"}, s = "Shutter.Store.Group"
    Do ..Put(p, 1, , .g), ..Put(p, 2, , .g)
    Set id = g.%Id()
    Do $$$AssertStatusNotOK($CLASSMETHOD(s, "Close", id, g.Version - 1, "fixed", "unit", .moved), "an old version is refused")
    Do $$$AssertEquals(moved, 1, "as moved")
    Do $$$AssertStatusNotOK($CLASSMETHOD(s, "Close", id, g.Version, "  ", "unit", .moved), "no reason")
    Do $$$AssertStatusNotOK($CLASSMETHOD(s, "Close", id, g.Version, "fixed", "", .moved), "no person")
    Do $$$AssertStatusOK($CLASSMETHOD(s, "Close", id, g.Version, "table fixed", "unit", .moved), "closed")
    Do g.%Reload()
    Do $$$AssertEquals(g.State _ "|" _ g.OpenCount _ "|" _ g.ClosedBy _ "|" _ g.Reason, "closed|0|unit|table fixed", "the row")
    Do $$$AssertStatusNotOK($CLASSMETHOD(s, "Close", id, g.Version, "again", "unit", .moved), "not twice")
    Do ..Put(p, 3, , .next, .opened)
    Do $$$AssertTrue(opened, "the next refusal opens a new group")
    Set o = ##class(Shutter.API.Groups).One(next)
    Do $$$AssertEquals(o.previous.id _ "|" _ o.previous.closedBy _ "|" _ o.previous.reason, id _ "|unit|table fixed", "which names the last one")
    Set events = ##class(Shutter.Store.GroupEvent).Of(id)
    Do $$$AssertEquals(events.%Get(0).kind _ "," _ events.%Get(events.%Size() - 1).kind, "opened,closed", "its history")
}

/// A group closes by itself when every message is settled, by its case or on its own; a waiting case keeps it open.
Method TestSettles()
{
    Set s = "Shutter.Store.Group", p = {"kind": "cause", "receiver": (..Receiver), "ruleId": "r1", "cause": "other"}
    Set waiting = ..NewCase("escalated"), done = ..NewCase("resolved"), abandoned = ..NewCase("failed", "abandoned")
    Do ..Put(p, 1, {"caseId": (waiting.CaseId)}, .g), ..Put(p, 2, {"caseId": (done.CaseId)}, .g), ..Put(p, 3, {"caseId": (abandoned.CaseId)}, .g)
    Do $$$AssertStatusOK($CLASSMETHOD(s, "SettleAll", .n), "settled")
    Do g.%Reload()
    Do $$$AssertEquals(g.State _ "|" _ g.OpenCount, "open|1", "the case still with a person keeps it open")
    Set waiting.State = "resolved"
    Do waiting.%Save()
    Do $$$AssertStatusOK($CLASSMETHOD(s, "SettleAll", .n), "again")
    Do g.%Reload()
    Do $$$AssertEquals(g.State _ "|" _ g.ClosedBy, "closed|Group Watch", "closed by itself once the last case is")
    // A message with no case, settled on its own.
    Do ..Put({"kind": "no_answer", "receiver": (..Receiver)}, 9, , .a)
    Do $$$AssertStatusOK($CLASSMETHOD(s, "Settle", a.%Id(), "UNITNS", 9, "answered_late", "the answer", "", .moved), "answered late")
    Do $$$AssertEquals(moved, 1, "moved")
    Do $$$AssertStatusOK($CLASSMETHOD(s, "Settle", a.%Id(), "UNITNS", 9, "handled_by_hand", "unit", "", .moved), "a second end")
    Do $$$AssertEquals(moved, 0, "changes nothing")
    Do $$$AssertStatusNotOK($CLASSMETHOD(s, "Settle", a.%Id(), "UNITNS", 9, "open"), "open is not an end")
    Do $CLASSMETHOD(s, "SettleAll")
    Do a.%Reload()
    Do $$$AssertEquals(a.State, "closed", "nothing open: closed")
}

/// A failure with no case is settled by the case that names its header, in its own namespace only.
Method TestNoCaseGetsOne()
{
    Do ..Put({"kind": "no_case", "receiver": (..Receiver)}, 700001, , .g), ..Put({"kind": "no_case", "receiver": (..Receiver)}, 700002, , .g)
    Set case = ..NewCase("investigating", "", 700001), other = ..NewCase("investigating", "", 700002)
    Set other.SourceNamespace = "OTHERNS"
    Do other.%Save()
    Do $$$AssertStatusOK(##class(Shutter.Store.Group).SettleAll(), "settled")
    Do g.%Reload()
    Do $$$AssertEquals(g.State _ "|" _ g.OpenCount, "open|1", "one has a case now")
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), "UNITNS", 700001))
    Do $$$AssertEquals(m.State _ "|" _ m.CaseId, "closed|" _ case.CaseId, "and names it")
}

/// A header that the engine runs again keeps its id. A case that was finished before the message's own time was the earlier run's,
/// and does not settle it; one still open does, and so does one opened since.
Method TestNoCaseAndAnOldCase()
{
    For h = 700011, 700012, 700013 { Do ..Put({"kind": "no_case", "receiver": (..Receiver)}, h, , .g) }
    For one = "resolved::700011:2026-12-27T09:00:00Z", "failed::700012:2026-12-27T09:00:00Z", "failed:abandoned:700013:2026-12-27T10:30:00Z" {
        Set case = ..NewCase($PIECE(one, ":"), $PIECE(one, ":", 2), $PIECE(one, ":", 3)), case.OpenedAt = $PIECE(one, ":", 4, 99)
        Do case.%Save()
    }
    Do $$$AssertStatusOK(##class(Shutter.Store.Group).SettleAll(), "settled")
    Do g.%Reload()
    Do $$$AssertEquals(g.State _ "|" _ g.OpenCount, "open|1", "one is still nobody's")
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), "UNITNS", 700011))
    Do $$$AssertEquals(m.State _ "|" _ m.CaseId, "open|", "the one whose case was finished an hour before")
}

/// The cap: a no_answer group counts the rest and never closes by itself; a cause group lists every case.
Method TestOverflow()
{
    Set ^Shutter.Group("maxMembers") = 2, s = "Shutter.Store.Group", p = {"kind": "no_answer", "receiver": (..Receiver)}
    For h = 1:1:5 { Do ..Put(p, h, , .g) }
    Do $$$AssertEquals(g.OpenCount _ "|" _ g.Overflow, "2|3", "two rows, three counted")
    For h = 1:1:2 { Do $CLASSMETHOD(s, "Settle", g.%Id(), "UNITNS", h, "answered_late") }
    Do $CLASSMETHOD(s, "SettleAll")
    Do g.%Reload()
    Do $$$AssertEquals(g.State _ "|" _ g.OpenCount, "open|0", "stays open for a person")
    Set words = ##class(Shutter.API.Groups).One(g).words.%ToJSON()
    Do $$$AssertTrue(words [ "2 of 5 are listed", words)
    For h = 1:1:5 { Do ..Put({"kind": "cause", "receiver": (..Receiver)}, h, , .c) }
    Do $$$AssertEquals(c.OpenCount _ "|" _ c.Overflow, "5|0", "a cause group has no cap")
}

/// What the list says of a large group is counted once and not at every call, and again as soon as the group or a note on one of its messages
/// changes. A call is told by the global references it takes.
Method TestALargeGroupIsCountedOnce()
{
    Set p = {"kind": "cause", "receiver": (..Receiver), "ruleId": "who", "cause": "patient_not_found"}, groups = "Shutter.API.Groups"
    For h = 1:1:400 { Do ..Put(p, h, {"code": ($SELECT(h # 4: "103", 1: "204")), "caseId": ("C-UT-NONE-" _ h)}, .g) }
    // Once each, so that no query is prepared in what is measured.
    Set named = $CLASSMETHOD(groups, "OfCase", "C-UT-NONE-7"), first = $CLASSMETHOD(groups, "One", g), before = $SYSTEM.Process.GlobalReferences()
    Set again = $CLASSMETHOD(groups, "One", g), list = $SYSTEM.Process.GlobalReferences()
    Set named = $CLASSMETHOD(groups, "OfCase", "C-UT-NONE-7"), case = $SYSTEM.Process.GlobalReferences() - list, list = list - before
    Do $$$AssertEquals(again.%ToJSON(), first.%ToJSON(), "the same answer twice")
    Do $$$AssertEquals(again.listed _ "|" _ again.codes.%ToJSON(), "400|[{""code"":""103"",""count"":300},{""code"":""204"",""count"":100}]", "all of them, and their codes")
    Do $$$AssertTrue(list < 1600, "the second call reads no message for its counts, and each open one once for its case: " _ list _ " references")
    Do $$$AssertEquals(named.%Get(0).listed, 400, "a case's page says the same")
    Do $$$AssertTrue(case < 800, "and looks for its case once among them at most: " _ case _ " references")
    Do $$$AssertTrue(again.words.%ToJSON() [ "has not looked yet at their patients", again.words.%ToJSON())
    // One more message, then a note on one: each is there at once.
    Do ..Put(p, 401, {"code": "204"}, .g)
    Set now = $CLASSMETHOD(groups, "One", g)
    Do $$$AssertEquals(now.listed _ "|" _ now.codes.%Get(1).count, "401|101", "one more message")
    Do ##class(Shutter.Store.GroupMember).Note(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), "UNITNS", 401), {"word": "accepted", "headerId": "1"})
    Set words = $CLASSMETHOD(groups, "One", g).words.%ToJSON()
    Do $$$AssertTrue((words [ "For 1 of them one was accepted") && (words [ "the patients of 400 of them"), "one note: " _ words)
    // What is kept goes with the group.
    Set id = g.%Id()
    Do $$$AssertTrue($DATA(^Shutter.Group("counts", id)) && $DATA(^Shutter.Group("noted", id)), "it is kept")
    Do ##class(Shutter.Store.Group).Close(id, g.Version, "done", "unit"), g.%Reload()
    Set g.ClosedAt = "2000-06-01T00:00:00Z"
    Do g.%Save()
    Set g = ""
    Do ##class(Shutter.Store.Group).PurgeClosedBefore("2001-01-01T00:00:00Z")
    Do $$$AssertNotTrue($DATA(^Shutter.Group("counts", id)) || $DATA(^Shutter.Group("noted", id)), "until the group is purged")
}

/// close_cases is offered as soon as one linked case can be closed, and not for cases that wait for an approval or are finished.
Method TestWhenCasesCanBeClosed()
{
    Set p = {"kind": "cause", "receiver": (..Receiver)}
    For state = "awaiting_approval", "resolved", "collecting" { Do ..Put(p, $INCREMENT(h), {"caseId": (..NewCase(state).CaseId)}, .g) }
    Do ..Put(p, $INCREMENT(h), {"caseId": (..NewCase("failed", "abandoned").CaseId)}, .g), ..Put(p, $INCREMENT(h), , .g)
    Do $$$AssertEquals(##class(Shutter.API.Groups).Acts(g).%ToJSON(), "[""close""]", "none of them can be closed")
    Do ..Put(p, $INCREMENT(h), {"caseId": (..NewCase("failed").CaseId)}, .g)
    Do $$$AssertEquals(##class(Shutter.API.Groups).Acts(g).%ToJSON(), "[""close"",""close_cases""]", "one that failed can")
}

/// Purging a case leaves its group whole; purging closed groups takes their rows and no open one's.
Method TestPurges()
{
    Set p = {"kind": "cause", "receiver": (..Receiver)}, done = ..NewCase("resolved")
    Do ..Put(p, 1, {"caseId": (done.CaseId)}, .g), ..Put(p, 2, , .g)
    Do $$$AssertStatusOK(##class(Shutter.Store.Case).PurgeCase(done.%Id()), "the case is purged")
    Do g.%Reload()
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), "UNITNS", 1))
    Do $$$AssertEquals(m.State _ "|" _ m.CaseId _ "|" _ g.OpenCount, "closed||1", "its message stays, settled, without it")
    Set later = ##class(Shutter.Util.Time).FromNow(3600), id = g.%Id()
    Do ##class(Shutter.Store.Group).PurgeClosedBefore("2001-01-01T00:00:00Z")
    Do $$$AssertTrue(##class(Shutter.Store.Group).%ExistsId(id), "an open group is never purged")
    Do ##class(Shutter.Store.Group).Close(id, g.Version, "done", "unit")
    Do $$$AssertEquals(##class(Shutter.Store.Group).PurgeClosedBefore("2001-01-01T00:00:00Z"), 0, "nor one closed since")
    Do g.%Reload()
    Set g.ClosedAt = "2000-06-01T00:00:00Z"
    Do g.%Save()
    Set g = ""
    Do $$$AssertTrue(##class(Shutter.Store.Group).PurgeClosedBefore("2001-01-01T00:00:00Z") >= 1, "an old one is")
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.GroupMember WHERE GroupId = :id)
    Do $$$AssertEquals(n _ ##class(Shutter.Store.GroupEvent).Of(id).%Size(), "00", "with its messages and events")
}

/// Two parts of a poll: one that throws, one that works; the bad one is named and the good one still ran.
Method TestPartsAreApart()
{
    Do ##class(Shutter.Operation.GroupWatch).PollAll("unit_bad:Shutter.Test.Group:Throws;unit_good:Shutter.Test.Group:Works")
    Set bad = $GET(^Shutter.Group("part", "unit_bad")), good = $GET(^Shutter.Group("part", "unit_good"))
    Kill ^Shutter.Group("part", "unit_bad"), ^Shutter.Group("part", "unit_good")
    Do $$$AssertTrue($LIST(bad, 3) [ "a part that throws", "the failure is kept: " _ $LIST(bad, 3))
    Do $$$AssertEquals($LISTGET(bad, 2), "", "with no good poll")
    Do $$$AssertTrue(($LISTGET(good, 2) '= "") && ($LISTGET(good, 3) = ""), "the next part ran")
    Do $$$AssertEquals($TLEVEL, 0, "the thrown part's transaction is gone")
}

/// A status, not a runtime error: tests/e2e/eventlog_check.py fails on each of those that it finds in the Event Log.
ClassMethod Throws() As %Status
{
    TSTART
    $$$ThrowStatus($$$ERROR($$$GeneralError, "a part that throws"))
}

ClassMethod Works() As %Status
{
    Quit $$$OK
}

/// Each part is off with an empty profile and on with its own setting.
Method TestSwitches()
{
    Set w = "Shutter.Operation.GroupWatch", off = {"receivers": [{"name": "Lab"}]}
    For part = "notices", "causes", "answers", "census" { Do $$$AssertEquals(+$CLASSMETHOD(w, "IsOn", part, off), 0, part _ " is off by default") }
    Do $$$AssertEquals(+$CLASSMETHOD(w, "IsOn", "notices", {"receivers": [], "notices": {"enabled": true}}), 1, "notices")
    Do $$$AssertEquals(+$CLASSMETHOD(w, "IsOn", "causes", {"receivers": [{"name": "Lab", "refusal_causes": {"enabled": true}}]}), 1, "causes")
    Do $$$AssertEquals(+$CLASSMETHOD(w, "IsOn", "answers", {"receivers": [{"name": "Lab", "app_ack": {"mode": "measure"}}]}), 1, "answers")
    Do $$$AssertEquals(+$CLASSMETHOD(w, "IsOn", "census", {"receivers": [], "failure_census": {"schedule_hours": 4}}), 0, "a schedule with the census off")
    Do $$$AssertEquals(+$CLASSMETHOD(w, "IsOn", "census", {"receivers": [], "failure_census": {"enabled": true, "schedule_hours": 4}}), 1, "census")
}

/// The act: what is refused and with what, then the close.
Method TestAct()
{
    Set api = "Shutter.API.Groups"
    Do ..Put({"kind": "cause", "receiver": (..Receiver)}, 1, {"code": "101"}, .g), ..Put({"kind": "cause", "receiver": (..Receiver)}, 2, {"code": "103"}, .g), ..Put({"kind": "cause", "receiver": (..Receiver)}, 3, {"code": "103"}, .g)
    Set v = g.Version
    Set rows = [
        [{"act": "resend", "version": (v), "reason": "x"}, "400|bad_request"],
        [{"act": "handled_by_hand", "version": (v), "note": "x"}, "400|bad_request"],
        [{"act": "close", "reason": "x"}, "400|bad_request"],
        [{"act": "close", "version": (v + 1), "reason": "x"}, "409|version_changed"],
        [{"act": "close", "version": (v), "reason": " "}, "400|bad_request"]
    ]
    Set iter = rows.%GetIterator()
    While iter.%GetNext(.i, .row) {
        Set status = $CLASSMETHOD(api, "Act", g, row.%Get(0), "unit", .reply)
        Do $$$AssertEquals(+status _ "|" _ reply.error, row.%Get(1), "refused: " _ row.%Get(0).%ToJSON())
    }
    Do $$$AssertEquals(g.State, "open", "still open")
    Set o = $CLASSMETHOD(api, "Detail", g, 1)
    Do $$$AssertEquals(o.members.total _ "|" _ o.members.items.%Size() _ "|" _ o.codes.%Get(0).code _ "=" _ o.codes.%Get(0).count, "3|3|103=2", "the page and the codes, the most frequent first")
    Do $$$AssertEquals($CLASSMETHOD(api, "Detail", g, 2).members.items.%Size(), 0, "no second page")
    Do $$$AssertEquals(+$CLASSMETHOD(api, "Act", g, {"act": "close", "version": (v), "reason": "table fixed", "by": "somebody else"}, "unit", .reply), 200, "closed")
    Do $$$AssertEquals(reply.state _ "|" _ reply.closedBy _ "|" _ reply.acts.%Size(), "closed|unit|0", "by the signed-in person, never the body's name")
    Do $$$AssertEquals(+$CLASSMETHOD(api, "Act", g, {"act": "close", "version": (g.Version), "reason": "x"}, "unit", .reply), 409, "not twice")
}

/// The list, and the groups a case's page names.
Method TestLists()
{
    Set case = ..NewCase("escalated")
    Do ..Put({"kind": "cause", "receiver": (..Receiver), "label": "No such test"}, 1, {"caseId": (case.CaseId)}, .g)
    Do $$$AssertTrue(..Has("open", g.%Id()) && ..Has("all", g.%Id()), "an open group is in both lists")
    Set of = ##class(Shutter.API.Groups).OfCase(case.CaseId)
    Do $$$AssertEquals(of.%Size() _ "|" _ of.%Get(0).label _ "|" _ of.%Get(0).openCount, "1|No such test|1", "the case names it")
    Do ##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "done", "unit")
    Do $$$AssertTrue('..Has("open", g.%Id()) && ..Has("all", g.%Id()), "a closed one under all only")
    Set parts = ##class(Shutter.API.Groups).List().parts
    Do $$$AssertEquals(parts.%Size(), 5, "every part is told")
}

ClassMethod Has(state As %String, id As %String) As %Boolean
{
    Set iter = ##class(Shutter.API.Groups).List(state).items.%GetIterator()
    While iter.%GetNext(.i, .o) { If o.id = id Return 1 }
    Quit 0
}

/// The install, the reset and the Doctor know the item and the tables.
Method TestInstalled()
{
    Do $$$AssertTrue($LISTFIND($LISTFROMSTRING(##class(Shutter.Setup).#INSTALLITEMS), "Group Watch"), "a site's production gets the item")
    Set text = ##class(%Dictionary.CompiledXData).%OpenId("Shutter.Production||ProductionDefinition").Data.Read(1000000)
    Do $$$AssertTrue(text [ "Name=""Group Watch""", "Shutter.Production defines it")
    Set m = ##class(%Dictionary.MethodDefinition).%OpenId("Shutter.Setup||PurgeStore")
    Do m.Implementation.Rewind()
    Set code = m.Implementation.Read(1000000)
    For cls = "Group", "GroupMember", "GroupEvent", "SentMessage", "Notice" { Do $$$AssertTrue(code [ ("""Shutter.Store." _ cls _ """"), "the reset empties " _ cls) }
    Set d = {}.%FromJSON(##class(Shutter.Setup).Doctor())
    Do $$$AssertTrue($ISOBJECT(d.groups) && 'd.groups.%IsDefined("error"), "the Doctor's lines: " _ d.groups.%ToJSON())
    Do $$$AssertStatusOK(##class(Shutter.Setup).BuildNewIndexes(), "the new indexes build")
    Do $$$AssertTrue($DATA(^Shutter.Config("indexes", "Shutter.Store.Case", "OriginIdx")), "and are noted, so they build once")
}

}
