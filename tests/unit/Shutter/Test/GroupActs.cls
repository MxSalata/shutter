/// What a person does with a group (CONTRACTS 21.4): records that a message was typed in at the receiver, and closes the linked cases
/// together. The acts run as the route calls them; the right is asked on the route itself, by a process signed in without it. Every
/// receiver, message and case is made up and goes after its test. A wait ends as soon as what it waits for is there.
Class Shutter.Test.GroupActs Extends %UnitTest.TestCase
{

Property Receiver As %String;

/// What this test's cases are called: their public ids start with it.
Property Prefix As %String;

Method OnBeforeOneTest() As %Status
{
    Set n = $INCREMENT(^||n), ..Receiver = "Unit Lab " _ $JOB _ " " _ n, ..Prefix = "C-UG-" _ $JOB _ "-" _ n _ "-"
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Kill ^Shutter.Test("acts", $JOB)
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.ResendRecord WHERE Item = ?", ..Receiver _ " Out")
    For table = "GroupMember", "GroupEvent" {
        Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId IN (SELECT ID FROM Shutter_Store.ProblemGroup WHERE Receiver = ?)", ..Receiver)
    }
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.ProblemGroup WHERE Receiver = ?", ..Receiver)
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.""Case"" WHERE CaseId %STARTSWITH ?", ..Prefix), ids = ""
    While rs.%Next() { Set ids = ids _ $LISTBUILD(rs.%Get("ID")) }
    For i = 1:1:$LISTLENGTH(ids) { Do ##class(Shutter.Store.Case).PurgeCase($LIST(ids, i)) }
    Quit $$$OK
}

/// A message in the test's group, in a namespace no production has. over adds to the problem.
Method Put(header As %String, caseId As %String = "", over As %DynamicObject = "") As Shutter.Store.Group
{
    Set problem = {"kind": "cause", "receiver": (..Receiver), "namespace": "UNITNS", "item": (..Receiver _ " Out"), "ruleId": "no-code", "cause": "unknown_code"}
    If $ISOBJECT(over) { Set it = over.%GetIterator() While it.%GetNext(.k, .v) { Do problem.%Set(k, v) } }
    Set sc = ##class(Shutter.Store.Group).Put(problem, {"namespace": "UNITNS", "headerId": (header), "controlId": ("UG" _ header), "caseId": (caseId)}, .g)
    If $$$ISERR(sc) Do $$$AssertStatusOK(sc, "message " _ header)
    Quit g
}

Method NewCase(state As %String, header As %String = "") As Shutter.Store.Case
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = ..Prefix _ $INCREMENT(^||case), c.OperationKey = "UT^ACTS^" _ c.CaseId, c.State = state, c.FailureKind = "rejected"
    If header '= "" Set c.SourceNamespace = "UNITNS", c.OriginHeaderId = header
    Set sc = c.%Save()
    If $$$ISERR(sc) Do $$$AssertStatusOK(sc, "a case " _ state)
    Quit c
}

ClassMethod Act(g As Shutter.Store.Group, body As %DynamicObject, Output reply As %DynamicObject, by As %String = "appr1") As %String
{
    Quit $CLASSMETHOD("Shutter.API.Groups", "Act", g, body, by, .reply)
}

/// The same with the version of now, asked again while Group Watch, which runs beside the test, moves the group on.
ClassMethod ActNow(g As Shutter.Store.Group, body As %DynamicObject, Output reply As %DynamicObject) As %String
{
    For i = 1:1:20 {
        Do g.%Reload()
        Set body.version = g.Version, status = ..Act(g, body, .reply)
        Quit:reply.%Get("error")'="version_changed"
    }
    Quit status
}

/// The acts a message lists on the group's page.
ClassMethod MemberActs(g As Shutter.Store.Group, header As %String) As %String
{
    Set it = ##class(Shutter.API.Groups).Detail(g).members.items.%GetIterator()
    While it.%GetNext(.i, .m) { If m.headerId = header Return m.acts.%ToJSON() }
    Quit "not listed"
}

ClassMethod Has(acts As %DynamicArray, act As %String) As %Boolean
{
    Quit (acts.%ToJSON() [ ("""" _ act _ """"))
}

/// The rows at the test's item: how many, and the last one.
Method Records(Output row As Shutter.Store.ResendRecord) As %Integer
{
    Set n = 0, row = ""
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.ResendRecord WHERE Item = ? ORDER BY ID", ..Receiver _ " Out")
    While rs.%Next() { Set n = n + 1, row = ##class(Shutter.Store.ResendRecord).%OpenId(rs.%Get("ID")) }
    Quit n
}

/// How many of the test's cases are in a state.
Method InState(state As %String) As %Integer
{
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT COUNT(*) AS N FROM Shutter_Store.""Case"" WHERE CaseId %STARTSWITH ? AND State = ?", ..Prefix, state)
    Quit $SELECT(rs.%Next(): +rs.%Get("N"), 1: -1)
}

/// Waits until so many of the test's cases are in a state, five minutes at most: the Case Workflow closes them one by one.
Method Reach(state As %String, count As %Integer) As %Boolean
{
    For i = 1:1:3000 {
        If ..InState(state) >= count Return 1
        Hang .1
    }
    Quit 0
}

/// A message typed in at the receiver: the ledger, the message in the group, its history, and the message's own case, though that
/// case names another header of the message's session. The person is the signed-in one, never the body's.
Method TestTypedIn()
{
    Set c = ..NewCase("escalated", 40), g = ..Put(41, c.CaseId), g = ..Put(42)
    Do $$$AssertEquals(..MemberActs(g, 41) _ ..MemberActs(g, 42), "[""handled_by_hand""][""handled_by_hand""]", "each open message lists the act")
    Set body = {"act": "handled_by_hand", "version": (g.Version), "namespace": "UNITNS", "headerId": 41, "note": "typed in, checked with the duty desk", "by": "somebody else"}
    If '$$$AssertEquals(..Act(g, body, .reply), "200 OK", "recorded") Quit
    Do $$$AssertEquals(reply.%Get("openCount") _ "|" _ reply.%Get("listed") _ "|" _ $SELECT($ISOBJECT(reply.%Get("notDone")): reply.notDone.%Size(), 1: "none"), "1|2|0", "the group as it is now, with nothing left undone")
    Do $$$AssertEquals(..Records(.row), 1, "one row in the ledger")
    If $ISOBJECT(row) Do $$$AssertEquals(row.RunId _ "|" _ row.OriginHeaderId _ "|" _ row.ControlId _ "|" _ row.CaseId _ "|" _ row.RecordedBy, "G" _ g.%Id() _ "|41|UG41|" _ c.CaseId _ "|appr1", "of this group's message")
    Do $$$AssertEquals(..MemberActs(g, 41), "[]", "the message lists the act no more")
    Do $$$AssertTrue(..Reach("resolved", 1), "its case is closed, though it names header 40")
    Do c.%Reload()
    Do $$$AssertEquals(c.Disposition, "handled_by_hand", "as handled by hand")
    Set events = ##class(Shutter.Store.GroupEvent).Of(g.%Id()), last = events.%Get(events.%Size() - 1)
    Do $$$AssertEquals(last.kind _ "|" _ last.by, "handled_by_hand|appr1", "the group's history: " _ last.detail)
    // Once more on the same message, with the version of now.
    Do g.%Reload()
    Set body.version = g.Version
    Do $$$AssertEquals(..Act(g, body, .reply, "appr2") _ "|" _ reply.%Get("error"), "409 Conflict|wrong_state", "not twice")
    Do $$$AssertTrue(reply.%Get("detail") [ "appr1", "and by whom it was: " _ reply.%Get("detail"))
    Do $$$AssertEquals(..Records(), 1, "still one row")
}

/// The act is listed only where the row could be written: with an item on the group, on an open message of an open group.
Method TestWhereTypedInIsOffered()
{
    Set g = ..Put(51, , {"item": "", "ruleId": "no-item"})
    Do $$$AssertEquals(..MemberActs(g, 51), "[]", "a group with no item lists nothing")
    Do $$$AssertEquals(..Act(g, {"act": "handled_by_hand", "version": (g.Version), "namespace": "UNITNS", "headerId": "51", "note": "typed in"}, .reply) _ "|" _ reply.%Get("error"), "409 Conflict|not_offered", "and refuses it: " _ reply.%Get("detail"))
    Set g = ..Put(52), g = ..Put(53)
    Do ##class(Shutter.Store.Group).Settle(g.%Id(), "UNITNS", 52, "answered_late", "the answer")
    Do $$$AssertEquals(..MemberActs(g, 52) _ ..MemberActs(g, 53), "[][""handled_by_hand""]", "a message that has ended lists nothing")
    Do g.%Reload()
    Do $$$AssertEquals(..Act(g, {"act": "handled_by_hand", "version": (g.Version), "namespace": "UNITNS", "headerId": "52", "note": "typed in"}, .reply) _ "|" _ reply.%Get("error"), "409 Conflict|wrong_state", "and refuses it: " _ reply.%Get("detail"))
    Do ##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "done", "unit")
    Do g.%Reload()
    Do $$$AssertEquals(..MemberActs(g, 53), "[]", "nor does one of a closed group")
    Do $$$AssertEquals(..Records(), 0, "nothing was written")
}

/// What both acts refuse, and that a refusal writes nothing.
Method TestRefusals()
{
    Set c = ..NewCase("escalated", 61), g = ..Put(61, c.CaseId), v = g.Version, long = $TRANSLATE($JUSTIFY("", 1001), " ", "x")
    Set rows = [
        [{"act": "handled_by_hand", "namespace": "UNITNS", "headerId": "61", "note": "typed in"}, "400|bad_request"],
        [{"act": "handled_by_hand", "version": (v - 1), "namespace": "UNITNS", "headerId": "61", "note": "typed in"}, "409|version_changed"],
        [{"act": "handled_by_hand", "version": (v), "namespace": "UNITNS", "headerId": "61", "note": "  "}, "400|bad_request"],
        [{"act": "handled_by_hand", "version": (v), "namespace": "UNITNS", "headerId": "61", "note": (long)}, "400|bad_request"],
        [{"act": "handled_by_hand", "version": (v), "namespace": "UNITNS", "headerId": "62", "note": "typed in"}, "400|bad_request"],
        [{"act": "handled_by_hand", "version": (v), "namespace": "OTHERNS", "headerId": "61", "note": "typed in"}, "400|bad_request"],
        [{"act": "handled_by_hand", "version": (v), "headerId": "61", "note": "typed in"}, "400|bad_request"],
        [{"act": "close_cases", "reason": "fixed"}, "400|bad_request"],
        [{"act": "close_cases", "version": (v - 1), "reason": "fixed"}, "409|version_changed"],
        [{"act": "close_cases", "version": (v), "reason": " "}, "400|bad_request"],
        [{"act": "close_cases", "version": (v), "reason": (long)}, "400|bad_request"]
    ]
    Set it = rows.%GetIterator()
    While it.%GetNext(.i, .row) {
        Set status = ..Act(g, row.%Get(0), .reply)
        Do $$$AssertEquals(+status _ "|" _ reply.%Get("error"), row.%Get(1), "row " _ i _ ": " _ $EXTRACT(row.%Get(0).%ToJSON(), 1, 120) _ " " _ reply.%Get("detail"))
        If +status = 409 Do $$$AssertEquals(reply.%Get("currentVersion"), v, "with the version of now")
    }
    Do ##class(Shutter.Store.Group).Close(g.%Id(), v, "done", "unit")
    Do g.%Reload()
    For act = "handled_by_hand", "close_cases" {
        Do $$$AssertEquals(..Act(g, {"act": (act), "version": (g.Version), "namespace": "UNITNS", "headerId": "61", "note": "x", "reason": "x"}, .reply) _ "|" _ reply.%Get("error"), "409 Conflict|wrong_state", act _ " on a closed group")
    }
    Do c.%Reload()
    Do $$$AssertEquals(..Records() _ "|" _ c.State _ "|" _ c.Version, "0|escalated|1", "nothing was written, and the case is as it was")
}

/// The linked cases closed together: 200 a call, and never one that waits for an approval. A second call has only that one left.
Method TestCloseCases()
{
    Set waiting = ..NewCase("awaiting_approval"), g = ..Put(1000, waiting.CaseId)
    For i = 1:1:200 { Set g = ..Put(1000 + i, ..NewCase($CASE(i # 3, 0: "escalated", 1: "blocked", : "failed")).CaseId) }
    Do $$$AssertTrue(..Has(##class(Shutter.API.Groups).One(g).acts, "close_cases"), "the group lists the act")
    If '$$$AssertEquals(..Act(g, {"act": "close_cases", "version": (g.Version), "reason": "The table is fixed", "by": "somebody else"}, .reply), "200 OK", "asked") Quit
    Do $$$AssertEquals($SELECT($ISOBJECT(reply.%Get("closing")): reply.closing.asked _ "|" _ reply.closing.left, 1: reply.%ToJSON()), "200|1", "200 asked, 1 left")
    Do $$$AssertEquals(reply.%Get("id") _ "|" _ reply.%Get("state"), g.%Id() _ "|open", "the answer is the group")
    If '$$$AssertTrue(..Reach("resolved", 200), "200 are closed: " _ ..InState("resolved")) Quit
    Do waiting.%Reload()
    Do $$$AssertEquals(waiting.State _ "|" _ waiting.Version, "awaiting_approval|1", "the one that waits is untouched")
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP 1 Outcome, Disposition FROM Shutter_Store.""Case"" WHERE CaseId %STARTSWITH ? AND State = 'resolved' ORDER BY ID DESC", ..Prefix)
    Do rs.%Next()
    Do $$$AssertEquals(rs.%Get("Disposition"), "handled_by_hand", "closed as handled by hand")
    Do $$$AssertTrue((rs.%Get("Outcome") [ "recorded by appr1: The table is fixed") && (rs.%Get("Outcome") [ ("group " _ g.%Id())), "by the signed-in person, for the reason given: " _ rs.%Get("Outcome"))
    Do $$$AssertEquals(..Records(), 0, "closing a case says nothing about the message: no row in the ledger")
    Set events = ##class(Shutter.Store.GroupEvent).Of(g.%Id()), said = ""
    Set it = events.%GetIterator()
    While it.%GetNext(.i, .e) { If e.kind = "close_cases" Set said = said _ e.by _ ": " _ e.detail }
    Do $$$AssertTrue((said [ "appr1: 200 cases asked to close, 1 left") && (said [ "The table is fixed"), "the group's history: " _ said)
    // The next call, once those are closed.
    Do $$$AssertNotTrue(..Has(##class(Shutter.API.Groups).One(g).acts, "close_cases"), "nothing more to close, so the act is not listed")
    Do $$$AssertEquals(+..ActNow(g, {"act": "close_cases", "reason": "again"}, .reply), 200, "and asking all the same")
    Do $$$AssertEquals($SELECT($ISOBJECT(reply.%Get("closing")): reply.closing.asked _ "|" _ reply.closing.left, 1: reply.%ToJSON()), "0|1", "closes nothing")
}

/// Which cases count: each once, though two messages name it; not a finished one; one still moving is left.
Method TestWhichCasesCount()
{
    Set twice = ..NewCase("escalated"), moving = ..NewCase("investigating"), done = ..NewCase("resolved"), given = ..NewCase("failed")
    Set given.Disposition = "abandoned"
    Do given.%Save()
    For i = 1:1:5 { Set g = ..Put(2000 + i, $LIST($LISTBUILD(twice.CaseId, twice.CaseId, moving.CaseId, done.CaseId, given.CaseId), i)) }
    If '$$$AssertEquals(+..ActNow(g, {"act": "close_cases", "reason": "fixed"}, .reply), 200, "asked") Quit
    Do $$$AssertEquals($SELECT($ISOBJECT(reply.%Get("closing")): reply.closing.asked _ "|" _ reply.closing.left, 1: reply.%ToJSON()), "1|1", "one asked, the moving one left")
    Do $$$AssertTrue(..Reach("resolved", 2), "closed")
    Do moving.%Reload(), given.%Reload()
    Do $$$AssertEquals(moving.State _ "|" _ given.State, "investigating|failed", "the others are as they were")
}

/// Without Shutter_Approve the route refuses each act, and the tick on a case's close, before it writes anything.
Method TestWithoutTheRight()
{
    If $SYSTEM.Security.CheckUserPermission("operator", "Shutter_Operate") '[ "USE" Do $$$AssertSkipped("no user operator here: the roles check asks the same over HTTP") Quit
    Set c = ..NewCase("escalated", 71), g = ..Put(71, c.CaseId)
    Job ##class(Shutter.Test.GroupActs).AsTheOperator($JOB, g.%Id(), g.Version, c.CaseId)::60
    Set started = $TEST
    For i = 1:1:1200 { Quit:'started||$DATA(^Shutter.Test("acts", $JOB, "done"))  Hang .05 }
    Do $$$AssertEquals($GET(^Shutter.Test("acts", $JOB, "done")), "operator", "a process signed in as the operator has asked")
    For what = "handled_by_hand", "close_cases", "typedIn" {
        Do $$$AssertEquals($GET(^Shutter.Test("acts", $JOB, what)), "403 Forbidden|forbidden", what _ " is refused")
    }
    Do c.%Reload()
    Do g.%Reload()
    Do $$$AssertEquals(..Records() _ "|" _ c.State _ "|" _ g.OpenCount, "0|escalated|1", "nothing was written")
}

/// The three requests, in a process of its own that has signed in as the operator.
ClassMethod AsTheOperator(parent As %String, group As %String, version As %Integer, caseId As %String)
{
    Try {
        If '$SYSTEM.Security.Login("operator") Quit
        Set call = "Shutter.Test.ScenarioGuard"
        For act = "handled_by_hand", "close_cases" {
            Set body = {"act": (act), "version": (version), "namespace": "UNITNS", "headerId": "71", "note": "typed in", "reason": "fixed"}
            Set status = $CLASSMETHOD(call, "Call", "GroupAct", .body, group)
            Set ^Shutter.Test("acts", parent, act) = status _ "|" _ body.%Get("error")
        }
        Set body = {"reason": "typed in", "typedIn": true}
        Set status = $CLASSMETHOD(call, "Call", "CaseClose", .body, caseId)
        Set ^Shutter.Test("acts", parent, "typedIn") = status _ "|" _ body.%Get("error")
    } Catch ex {
        Set ^Shutter.Test("acts", parent, "error") = ex.DisplayString()
    }
    Set ^Shutter.Test("acts", parent, "done") = $USERNAME
}

}
