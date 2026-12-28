/// A message typed in by hand (CONTRACTS 21.9). Shutter.Util.HandEntry writes the one ledger row that keeps Shutter from sending the
/// message again: once, and under the header the engine first made for the delivery, whichever of its headers a group or a case
/// names. The headers, their log rows and their copies are made as Shutter.Test.ResendSet makes them. Every receiver and message is
/// made up, and all of it goes after each test. A wait ends as soon as what it waits for is there; its limit is five minutes.
Class Shutter.Test.HandEntry Extends %UnitTest.TestCase
{

/// Makes the headers, the log rows and the copies, to an item of its own in each test.
Property Kit As Shutter.Test.ResendSet;

Property Receiver As %String;

Property Cases As %String(MAXLEN = "");

Method OnBeforeOneTest() As %Status
{
    Set ..Receiver = "Unit Lab " _ $JOB _ " " _ $INCREMENT(^||n), ..Cases = ""
    Set ..Kit = ##class(Shutter.Test.ResendSet).%New(..Manager)
    Quit ..Kit.OnBeforeOneTest("")
}

Method OnAfterOneTest() As %Status
{
    Kill ^Shutter.Test("hand", $JOB)
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.ResendRecord WHERE Item = ?", ..Kit.Item)
    Do ..Kit.OnAfterOneTest("")
    For table = "GroupMember", "GroupEvent" {
        Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId IN (SELECT ID FROM Shutter_Store.ProblemGroup WHERE Receiver = ?)", ..Receiver)
    }
    Do ##class(%SQL.Statement).%ExecDirectNoPriv(, "DELETE FROM Shutter_Store.ProblemGroup WHERE Receiver = ?", ..Receiver)
    For i = 1:1:$LISTLENGTH(..Cases) { Do ##class(Shutter.Store.Case).PurgeCase($LIST(..Cases, i)) }
    Quit $$$OK
}

/// A message that failed on a connection that never opened, so the resend set offers it: its header.
Method Lost(control As %String) As %String
{
    Quit ..Kit.Failed((9990000400 + $INCREMENT(^||patient)) _ "^^^NHS^NH", 8, $PARAMETER("Shutter.Test.ResendSet", "NEVER"), control)
}

/// Shutter's own copy of a header, which did not get through either.
Method CopyOf(header As %String) As %String
{
    Quit ..Kit.Copy(header, 8, 1, $PARAMETER("Shutter.Test.ResendSet", "NEVER"))
}

/// The control ids the resend set offers now.
Method Offered(Output lists As %DynamicObject) As %String
{
    Set lists = ..Kit.Run().lists
    Quit ..Kit.Controls(lists.offered)
}

/// Where the resend set puts one header now, with its row.
Method Placed(header As %String, Output row As %DynamicObject) As %String
{
    Set h = ##class(Shutter.Operation.EngineResend).Header($NAMESPACE, header), row = ##class(Shutter.Util.ResendSet).Row($NAMESPACE, h)
    Quit ##class(Shutter.Util.ResendSet).Place($NAMESPACE, h, row)
}

/// A group at the test's receiver and item with these messages: [{"headerId", "controlId", "caseId"}].
Method NewGroup(messages As %DynamicArray, item As %String = {..Kit.Item}) As Shutter.Store.Group
{
    Set problem = {"kind": "cause", "receiver": (..Receiver), "namespace": ($NAMESPACE), "item": (item), "ruleId": "no-code", "cause": "unknown_code"}
    Set it = messages.%GetIterator()
    While it.%GetNext(.i, .m) {
        Set m.namespace = $NAMESPACE
        Do $$$AssertStatusOK(##class(Shutter.Store.Group).Put(problem, m, .g), "a message of a group")
    }
    Quit g
}

ClassMethod ForMember(g As Shutter.Store.Group, header As %String, note As %String, by As %String, Output reply As %DynamicObject) As %String
{
    Quit $CLASSMETHOD("Shutter.Util.HandEntry", "ForMember", g, $NAMESPACE, header, note, by, .reply)
}

ClassMethod MemberOf(g As Shutter.Store.Group, header As %String) As Shutter.Store.GroupMember
{
    Quit ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), $NAMESPACE, header))
}

/// A case whose first header is first, with these findings in its newest evidence, or with none.
Method NewCase(first As %String, findings As %DynamicObject = "", state As %String = "escalated") As Shutter.Store.Case
{
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = "C-UH-" _ $JOB _ "-" _ $INCREMENT(^||n), c.OperationKey = "UT^HAND^" _ c.CaseId, c.State = state, c.FailureKind = "rejected"
    Set c.SourceNamespace = $NAMESPACE, c.OriginHeaderId = first
    Do $$$AssertStatusOK(c.%Save(), "a case that names header " _ first)
    Set ..Cases = ..Cases _ $LISTBUILD(c.%Id())
    Set snapshot = ##class(Shutter.Store.Snapshot).Begin(c), summary = {"message": {"message_control_id": "HE-CASE"}}
    If $ISOBJECT(findings) Set summary.findings = findings
    Do $$$AssertStatusOK(snapshot.Seal(summary), "its evidence")
    Do $$$AssertStatusOK(c.SetSnapshot(snapshot), "which is its newest")
    Quit c
}

/// The findings Shutter.Util.CaseFindings stores, as far as the tick reads them.
Method Findings(header As %String, item As %String = {..Kit.Item}) As %DynamicObject
{
    Quit {"namespace": ($NAMESPACE), "item": (item), "header_id": (header), "custody": {}, "reply": {}, "character": {}, "obx": {}, "why": ""}
}

ClassMethod ForCase(c As Shutter.Store.Case, note As %String, by As %String, Output reply As %DynamicObject) As %String
{
    Quit $CLASSMETHOD("Shutter.Util.HandEntry", "ForCase", c, note, by, .reply)
}

/// The rows a person's records left at the test's item, as "header|run|person" in order; the last one in row.
Method Records(Output row As Shutter.Store.ResendRecord) As %String
{
    Set out = "", row = ""
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.ResendRecord WHERE Item = ? AND State = 'handled_by_hand' ORDER BY ID", ..Kit.Item)
    While rs.%Next() {
        Set row = ##class(Shutter.Store.ResendRecord).%OpenId(rs.%Get("ID"))
        Set out = out _ $SELECT(out = "": "", 1: ",") _ row.OriginHeaderId _ "|" _ row.RunId _ "|" _ row.RecordedBy
    }
    Quit out
}

/// Waits until a process has left its mark for the test's process: whether it came.
ClassMethod Until(parent As %String, mark As %String) As %Boolean
{
    For i = 1:1:6000 {
        If $DATA(^Shutter.Test("hand", parent, mark)) Return 1
        Hang .05
    }
    Quit 0
}

/// A group's message, named by Shutter's own copy of it: the row has the delivery's first header, the group's item and the
/// person, and the resend set closes the message under either header, before and after an approval.
Method TestAGroupsMessage()
{
    Set first = ..Lost("HE1"), copy = ..CopyOf(first), other = ..Lost("HE2")
    Do $$$AssertEquals(..Offered(), "HE1,HE2", "both are offered before")
    Set g = ..NewGroup([{"headerId": (copy), "controlId": "HE1"}, {"headerId": (other), "controlId": "HE2"}]), version = g.Version
    Do $$$AssertEquals(..ForMember(g, copy, " typed in with the duty desk ", "appr1", .reply), "200 OK", "recorded")
    Do $$$AssertEquals(..Records(.row), first _ "|G" _ g.%Id() _ "|appr1", "one row, under the delivery's first header")
    If '$ISOBJECT(row) Quit
    Do $$$AssertEquals(row.Namespace _ "|" _ row.Item _ "|" _ row.ControlId _ "|" _ row.OutageId _ "|" _ row.StartedAt, $NAMESPACE _ "|" _ ..Kit.Item _ "|HE1||", "in the message's namespace, at the group's item")
    Do $$$AssertTrue((row.Words [ "Handled by hand, recorded by appr1 at ") && (row.Words [ ": typed in with the duty desk."), "in words: " _ row.Words)
    Do $$$AssertNotTrue(row.Words [ "Shutter sent nothing", "Shutter had tried this one, so the words don't say it sent nothing")
    For h = first, copy {
        Do $$$AssertEquals(..Placed(h, .at), "closed", "header " _ h _ " is closed for the resend set")
        Do $$$AssertEquals(at.closure _ "|" _ at.closedBy, "handled_by_hand|appr1", "by whom")
        Set check = ##class(Shutter.Operation.EngineResend).Recheck($NAMESPACE, ..Kit.Item, h, "Results Out", "")
        Do $$$AssertEquals(check.verdict, "stop", "a run approved before the record stops at it")
        Do $$$AssertTrue(check.%Get("why") [ "handled by hand, recorded by appr1", "and says why: " _ check.%Get("why"))
    }
    Do $$$AssertEquals(..Offered(.lists), "HE2", "only the other is still offered")
    Do $$$AssertEquals(..Kit.Controls(lists.closed), "HE1", "this one is listed as closed")
    // The group follows.
    Set m = ..MemberOf(g, copy)
    Do $$$AssertEquals(m.State _ "|" _ m.By, "handled_by_hand|appr1", "the message in the group")
    Do g.%Reload()
    Do $$$AssertEquals(g.OpenCount _ "|" _ (g.Version > version) _ "|" _ reply.%ToJSON(), "1|1|{""notDone"":[]}", "the group's count and version, with nothing left undone")
    Set events = ##class(Shutter.Store.GroupEvent).Of(g.%Id()), last = events.%Get(events.%Size() - 1)
    Do $$$AssertEquals(last.kind _ "|" _ last.by, "handled_by_hand|appr1", "its history names the person")
    Do $$$AssertTrue((last.detail [ ("header " _ copy)) && (last.detail [ "typed in with the duty desk"), last.detail)
    // A message Shutter never sent says so.
    Do $$$AssertEquals(..ForMember(g, other, "typed in", "appr1", .reply), "200 OK", "the other one")
    Do ..Records(.row)
    Do $$$AssertTrue(row.Words [ ": typed in. Shutter sent nothing for it.", row.Words)
}

/// One message, one row. The next record of it, from a case, a group or a copy's header, is refused with who made the first.
Method TestOnlyOnce()
{
    // From a group, then from the case.
    Set h = ..Lost("HE3"), g = ..NewGroup([{"headerId": (h)}]), c = ..NewCase(h, ..Findings(h))
    Do $$$AssertEquals(..ForMember(g, h, "typed in", "appr1", .reply), "200 OK", "a group's message")
    Do $$$AssertEquals(..ForCase(c, "typed in too", "appr2", .reply) _ "|" _ reply.%Get("error"), "409 Conflict|not_offered", "then its case is refused")
    Do $$$AssertTrue((reply.%Get("detail") [ "recorded by appr1 on 20") && (reply.%Get("detail") [ " UTC"), "with who and when: " _ reply.%Get("detail"))
    Do $$$AssertEquals(..Records(), h _ "|G" _ g.%Id() _ "|appr1", "one row")
    // From a case, then from a group that names Shutter's copy: the group's list follows the first record.
    Set h = ..Lost("HE4"), copy = ..CopyOf(h), c = ..NewCase(h, ..Findings(h)), g = ..NewGroup([{"headerId": (copy)}])
    Do $$$AssertEquals(..ForCase(c, "typed in", "appr2", .reply), "200 OK", "a case")
    Do $$$AssertEquals(..ForMember(g, copy, "typed in too", "appr1", .reply) _ "|" _ reply.%Get("error"), "409 Conflict|wrong_state", "then the group's message is refused")
    Do $$$AssertTrue(reply.%Get("detail") [ "recorded by appr2 on 20", "with who and when: " _ reply.%Get("detail"))
    Do $$$AssertEquals($LENGTH(..Records(.row), ",") _ "|" _ row.RunId, "2|C" _ c.%Id(), "no third row")
    Do $$$AssertEquals(..MemberOf(g, copy).State _ "|" _ ..MemberOf(g, copy).By, "handled_by_hand|appr2", "the group shows whose record it is")
    // A row an earlier version wrote under the copy it was offering counts as well.
    Set h = ..Lost("HE5"), copy = ..CopyOf(h), g = ..NewGroup([{"headerId": (h)}])
    Do ..Kit.Ledger(copy, "handled_by_hand", "", "appr0", "Handled by hand")
    Do $$$AssertEquals(..ForMember(g, h, "typed in", "appr1", .reply), "409 Conflict", "a row under the copy")
    Do $$$AssertTrue(reply.%Get("detail") [ "recorded by appr0", reply.%Get("detail"))
}

/// Two people at the same moment, one on the message and one on Shutter's copy of it: both wait for the one lock, then one row is
/// there and the other person is told whose.
Method TestTwoAtTheSameMoment()
{
    Set h = ..Lost("HE6"), copy = ..CopyOf(h), started = 1
    For pair = "appr1|" _ h, "appr2|" _ copy {
        Job ##class(Shutter.Test.HandEntry).RecordInAJob($JOB, $PIECE(pair, "|", 1), $PIECE(pair, "|", 2), ..Kit.Item)::60
        Set:'$TEST started = 0
    }
    If '$$$AssertTrue(started && ..Until($JOB, "appr1 ready") && ..Until($JOB, "appr2 ready"), "two processes are ready") Quit
    Lock +^Shutter.HandEntry($ZCONVERT($NAMESPACE, "U"), h):60
    Set ^Shutter.Test("hand", $JOB, "go") = 1
    Set both = 0
    For i = 1:1:6000 {
        Set both = ..Waits(^Shutter.Test("hand", $JOB, "appr1 ready")) && ..Waits(^Shutter.Test("hand", $JOB, "appr2 ready"))
        Quit:both||$DATA(^Shutter.Test("hand", $JOB, "appr1 said"))||$DATA(^Shutter.Test("hand", $JOB, "appr2 said"))
        Hang .05
    }
    Do $$$AssertTrue(both, "both wait for the lock on the delivery's first header")
    Do $$$AssertEquals(..Records(), "", "and neither has written")
    Lock -^Shutter.HandEntry($ZCONVERT($NAMESPACE, "U"), h)
    Do $$$AssertTrue(..Until($JOB, "appr1 said") && ..Until($JOB, "appr2 said"), "both have an answer")
    Set one = $GET(^Shutter.Test("hand", $JOB, "appr1 said")), two = $GET(^Shutter.Test("hand", $JOB, "appr2 said"))
    Set winner = $SELECT(one = "": "appr1", 1: "appr2"), told = $SELECT(one = "": two, 1: one)
    Do $$$AssertEquals(..Records(), h _ "|GUT|" _ winner, "one row, the first one's")
    Do $$$AssertTrue(told [ ("recorded by " _ winner), "the other is told who: " _ told)
}

/// One of the two, in a process of its own. A record that waited too long says to try again, and so it does: how long the other needs
/// to come this far is the machine's business.
ClassMethod RecordInAJob(parent As %String, by As %String, header As %String, item As %String)
{
    Set ^Shutter.Test("hand", parent, by _ " ready") = $JOB
    If '..Until(parent, "go") Quit
    Try {
        For i = 1:1:30 {
            Set sc = $CLASSMETHOD("Shutter.Util.HandEntry", "Record", $NAMESPACE, item, header, "", "", "GUT", "typed in", by, .id, .who)
            Set said = $SELECT($$$ISERR(sc): $SYSTEM.Status.GetErrorText(sc), 1: "")
            Quit:said'["try again"
        }
    } Catch ex {
        Set said = ex.DisplayString()
    }
    Set ^Shutter.Test("hand", parent, by _ " said") = said
}

/// Whether a process is waiting for a lock.
ClassMethod Waits(pid As %String) As %Boolean
{
    Set p = ##class(%SYS.ProcessQuery).%OpenId(pid)
    Quit $SELECT($ISOBJECT(p): p.State [ "LOCK", 1: 0)
}

/// The findings name the delivery; the case's first header may be the router's. The row is under the findings' header.
Method TestTheFindingsHeader()
{
    Set routed = ..Lost("HE7"), delivery = ..Lost("HE8"), c = ..NewCase(routed, ..Findings(delivery))
    Set offer = $CLASSMETHOD("Shutter.Util.HandEntry", "Offer", c)
    Do $$$AssertEquals(offer.%ToJSON(), "{""offered"":true}", "offered")
    Do $$$AssertEquals(..Records(), "", "asking writes nothing")
    Do $$$AssertEquals(..ForCase(c, "typed in with the ward clerk", "appr1", .reply), "200 OK", "recorded")
    Do $$$AssertEquals(..Records(.row), delivery _ "|C" _ c.%Id() _ "|appr1", "under the findings' header")
    If $ISOBJECT(row) Do $$$AssertEquals(row.CaseId _ "|" _ row.ControlId, c.CaseId _ "|HE-CASE", "with the case and the control id its evidence read")
    Do $$$AssertEquals(..Placed(delivery) _ "|" _ ..Placed(routed), "closed|candidate", "the delivery is closed, the other header is not touched")
    Set offer = $CLASSMETHOD("Shutter.Util.HandEntry", "Offer", c)
    Do $$$AssertTrue('offer.offered && (offer.why [ "recorded by appr1 on 20"), "not offered twice: " _ offer.why)
    Do c.%Reload()
    Do $$$AssertEquals(c.State, "escalated", "the case itself is the caller's to close")
}

/// Without the delivery's header or its item a row would protect nothing: no offer, the reason in words, and nothing written.
Method TestACaseThatNamesNoDelivery()
{
    Set h = ..Lost("HE9")
    Set rows = [{"what": "no findings"}, {"what": "no header", "findings": (..Findings(""))}, {"what": "no item", "findings": (..Findings(h, ""))}]
    Set it = rows.%GetIterator()
    While it.%GetNext(.i, .r) {
        Set c = ..NewCase(h, r.%Get("findings")), offer = $CLASSMETHOD("Shutter.Util.HandEntry", "Offer", c)
        Do $$$AssertTrue('offer.offered && (offer.why [ "Shutter can't tell which "), r.what _ ": " _ offer.why)
        Do $$$AssertEquals(..ForCase(c, "typed in", "appr1", .reply) _ "|" _ reply.%Get("error"), "409 Conflict|not_offered", r.what _ ": refused")
        Do $$$AssertEquals(reply.%Get("detail"), offer.why, "for the same reason")
    }
    Set c = ##class(Shutter.Store.Case).%New()
    Do $$$AssertEquals($CLASSMETHOD("Shutter.Util.HandEntry", "Offer", c).offered, 0, "a case with no evidence yet")
    Set c = ..NewCase(h, ..Findings(h))
    Do $$$AssertEquals(..ForCase(c, $TRANSLATE($JUSTIFY("", 1001), " ", "x"), "appr1", .reply) _ "|" _ reply.%Get("error"), "400 Bad Request|bad_request", "a reason too long for the ledger is refused, never cut")
    Do $$$AssertEquals(..Records(), "", "nothing was written")
}

/// What the writer needs, and what it does without it.
Method TestWhatARecordNeeds()
{
    Set h = ..Lost("HE10"), good = {"namespace": ($NAMESPACE), "item": (..Kit.Item), "header": (h), "run": "GUT", "note": "typed in", "by": "appr1"}
    For bad = "namespace", "item", "header", "run", "note", "by", "long" {
        Set o = {}.%FromJSON(good.%ToJSON())
        If bad = "long" { Set o.note = $TRANSLATE($JUSTIFY("", 1001), " ", "x") } Else { Do o.%Set(bad, $SELECT(bad = "note": "  ", 1: "")) }
        Set sc = $CLASSMETHOD("Shutter.Util.HandEntry", "Record", o.namespace, o.item, o.header, "", "", o.run, o.note, o.by, .id, .who)
        Do $$$AssertTrue($$$ISERR(sc) && (id = "") && (who = ""), bad _ ": " _ $SYSTEM.Status.GetErrorText(sc))
    }
    Do $$$AssertEquals(..Records(), "", "nothing was written")
}

/// What comes after the ledger row can fail: the row stays, and the answer names what did not happen. Here another process holds
/// the groups' lock, and the message's case waits for an approval. Pressing again finds the row, and the group follows it.
Method TestTheRecordStaysWhenTheRestFails()
{
    Set h = ..Lost("HE11"), c = ..NewCase(h, , "awaiting_approval"), was = c.Version
    Set g = ..NewGroup([{"headerId": (h), "caseId": (c.CaseId)}])
    Job ##class(Shutter.Test.HandEntry).HoldTheGroups($JOB)::60
    If '$$$AssertTrue($TEST && ..Until($JOB, "held"), "another process holds the groups") Quit
    Set status = ..ForMember(g, h, "typed in", "appr1", .reply)
    Set ^Shutter.Test("hand", $JOB, "let go") = 1
    Do $$$AssertEquals(status, "200 OK", "the record was made")
    Do $$$AssertEquals(..Records(), h _ "|G" _ g.%Id() _ "|appr1", "the row stays")
    Do $$$AssertEquals(..Placed(h), "closed", "so the message is protected")
    Set left = reply.%Get("notDone")
    If $$$AssertTrue($ISOBJECT(left) && ($SELECT($ISOBJECT(left): left.%Size(), 1: 0) = 2), "two things did not happen: " _ reply.%ToJSON()) {
        Do $$$AssertTrue(left.%Get(0) [ "still reads open in this group", left.%Get(0))
        Do $$$AssertTrue((left.%Get(1) [ c.CaseId) && (left.%Get(1) [ "waiting for an approval"), left.%Get(1))
    }
    Do $$$AssertEquals(..MemberOf(g, h).State, "open", "the message in the group")
    Do c.%Reload()
    Do $$$AssertEquals(c.State _ "|" _ c.Version, "awaiting_approval|" _ was, "the case is as it was")
    Set id = c.%Id(), text = ""
    &sql(SELECT TOP 1 Text INTO :text FROM Shutter_Store.CaseEvent WHERE "Case" = :id ORDER BY ID DESC)
    Do $$$AssertTrue(text [ "Handled by hand, recorded by appr1 at ", "and whoever decides on it can read of the record: " _ text)
    If '$$$AssertTrue(..Until($JOB, "gone"), "the groups are free") Quit
    Do $$$AssertEquals(..ForMember(g, h, "typed in", "appr2", .reply), "409 Conflict", "pressed again")
    Do $$$AssertEquals(..MemberOf(g, h).State _ "|" _ ..MemberOf(g, h).By, "handled_by_hand|appr1", "the group follows the row")
}

ClassMethod HoldTheGroups(parent As %String)
{
    Lock +^Shutter.Group("write"):60
    Set ^Shutter.Test("hand", parent, "held") = $JOB
    Set told = ..Until(parent, "let go")
    Lock -^Shutter.Group("write")
    Set ^Shutter.Test("hand", parent, "gone") = 1
}

/// The tick through the route, as the page sends it: the row first, then the case closes.
Method TestTheTickOnAClose()
{
    If '##class(Ens.Director).IsProductionRunning() Do $$$AssertSkipped("The production is not running: the route closes nothing") Quit
    Set h = ..Lost("HE12"), c = ..NewCase(h, ..Findings(h)), call = "Shutter.Test.ScenarioGuard"
    Set o = ""
    Do $$$AssertEquals($CLASSMETHOD(call, "Call", "CaseGet", .o, c.CaseId), "200 OK", "the case's page")
    Do $$$AssertEquals(o.%Get("handEntry").offered, 1, "offers the tick")
    Set body = {"reason": "typed in with the duty desk", "typedIn": true}
    If '$$$AssertEquals($CLASSMETHOD(call, "Call", "CaseClose", .body, c.CaseId), "202 Accepted", "closed with the tick") Quit
    Do $$$AssertEquals(..Records(), h _ "|C" _ c.%Id() _ "|" _ $USERNAME, "the row names the signed-in person")
    For i = 1:1:6000 { Do c.%Reload() Quit:c.State="resolved"  Hang .05 }
    Do $$$AssertEquals(c.State _ "|" _ c.Disposition, "resolved|handled_by_hand", "and the case is closed")
}

}
