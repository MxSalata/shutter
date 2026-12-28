/// Shadow mode and the recovery stop (CONTRACTS 18): the admission at the connector's last line, counted at its adapter; the
/// race with a stop; a stop and an unanswered call across a lost job; what a clear does not release; the ordinary feed; the
/// email; the seed; the report. Each test puts back the profile and the control row as it found them.
Class Shutter.Test.RecoveryControl Extends %UnitTest.TestCase
{

Property SavedProfile As %String(MAXLEN = "");

Property HadProfile As %Boolean;

Property SavedDemo As %String;

/// The control row's fields, and the newest permit before the test.
Property SavedControl As %String(MAXLEN = "");

Property PermitsFrom As %Integer;

/// The stored profile's version, and the newest row of its history, before the test.
Property SavedVersion As %Integer;

Property HistoryFrom As %Integer;

Property SavedSource As %String(MAXLEN = 500);

Parameter CASEA = "C-TEST-RECCTL-A";

Parameter FEEDITEM = "UT Recovery Feed";

Method OnBeforeOneTest() As %Status
{
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    Set ..HadProfile = $ISOBJECT(row), ..SavedProfile = $SELECT($ISOBJECT(row): row.Json, 1: ""), ..SavedVersion = $SELECT($ISOBJECT(row): row.Version, 1: 0), ..SavedSource = $SELECT($ISOBJECT(row): row.Source, 1: "")
    Set newest = ""
    &sql(SELECT MAX(ID) INTO :newest FROM Shutter_Store.SiteProfileVersion)
    Set ..HistoryFrom = +$GET(newest)
    Set ..SavedDemo = $GET(^Shutter.Config("demo"), "unset")
    Do ##class(Shutter.Util.RecoveryControl).Ensure()
    Set c = ##class(Shutter.Util.RecoveryControl).Control()
    Set ..SavedControl = $LISTBUILD(c.StopLatched, c.StoppedAt, c.StoppedBy, c.StopReason)
    Set c.StopLatched = 0, c.StoppedAt = "", c.StoppedBy = "", c.StopReason = ""
    Do c.%Save()
    Set last = ""
    &sql(SELECT MAX(ID) INTO :last FROM Shutter_Store.DispatchPermit)
    Set ..PermitsFrom = +$GET(last)
    Do ##class(Shutter.Test.CountingAdapter).Clear()
    Do ##class(Shutter.Test.CountingAdapter).Answer()
    Set ^Ens.Runtime("ConfigItem", ..#FEEDITEM, "ClassName") = "Shutter.Process.ADTToWard"
    Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
    Kill ^Ens.Runtime("ConfigItem", ..#FEEDITEM)
    Do ##class(Shutter.Test.NoAnswer).Drop(..#CASEA)
    Do ##class(Shutter.Test.CountingAdapter).Clear()
    Set from = ..PermitsFrom
    &sql(DELETE FROM Shutter_Store.DispatchPermit WHERE ID > :from)
    Set c = ##class(Shutter.Util.RecoveryControl).Control()
    Set c.StopLatched = $LIST(..SavedControl, 1), c.StoppedAt = $LIST(..SavedControl, 2), c.StoppedBy = $LIST(..SavedControl, 3), c.StopReason = $LIST(..SavedControl, 4)
    Do c.%Save()
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    Set history = ..HistoryFrom
    &sql(DELETE FROM Shutter_Store.SiteProfileVersion WHERE ID > :history)
    If ..HadProfile { Set row.Json = ..SavedProfile, row.Version = ..SavedVersion, row.Source = ..SavedSource Do row.%Save() } ElseIf $ISOBJECT(row) { Do ##class(Shutter.Store.SiteProfile).%DeleteId(row.%Id()) }
    If ..SavedDemo = "unset" { Kill ^Shutter.Config("demo") } Else { Set ^Shutter.Config("demo") = ..SavedDemo }
    Quit $$$OK
}

// ---- helpers ----

/// The profile's mode, stored through the store, as a person's save would: "" takes the field away.
Method SetMode(mode As %String)
{
    Set p = ##class(Shutter.Store.SiteProfile).Current()
    Do p.%Remove("version")
    If mode = "" { Do p.%Remove("recovery") } Else { Do p.%Set("recovery", {"mode": (mode)}) }
    Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).Store(p.%ToJSON(), "unit test", "unit test"), "the profile is stored, mode [" _ mode _ "]")
}

/// A saved case with a current resend plan, made now.
Method PlannedCase(Output plan As Shutter.Store.Plan) As Shutter.Store.Case
{
    Do ##class(Shutter.Test.NoAnswer).Drop(..#CASEA)
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = ..#CASEA, c.Receiver = "Downstream Out", c.OperationKey = "PAS^HOSP^MRN9005^ENC-9005^transfer^2026-10-15T08:20:00Z"
    Set c.Event = "transfer", c.Ward = "WARD-B", c.EventTime = "2026-10-15T08:20:00Z", c.EncounterId = "ENC-9005", c.PatientId = "MRN9005"
    Set c.FailureKind = "delivery_failed", c.FailureText = "x", c.State = "executing", c.Headline = "The transfer was not delivered"
    Set c.OpenedAt = ##class(Shutter.Util.Time).NowUTC(), c.UpdatedAt = c.OpenedAt
    Do $$$AssertStatusOK(c.%Save(), "the case is saved")
    Set snap = ##class(Shutter.Store.Snapshot).Begin(c)
    Do $$$AssertStatusOK(snap.%Save(), "its snapshot")
    Set action = {"type": "resend", "operation_key": (c.OperationKey), "expected_version": 1}
    Do $$$AssertStatusOK(##class(Shutter.Store.Plan).Create(c, snap, {"disposition": "resend", "summary": "resend", "action": (action)}, "rules", .plan), "its plan")
    Set c = ##class(Shutter.Store.Case).ByCaseId(..#CASEA)
    Set c.CurrentPlan = plan
    Do $$$AssertStatusOK(c.%Save(), "the plan is current")
    Quit c
}

/// A write of the planned case, as the workflow builds it.
ClassMethod Write(caseId As %String = "") As Shutter.Msg.WardOperation
{
    Set w = ##class(Shutter.Test.ShadowWire).Operation("recovery")
    Set w.CaseId = caseId
    Quit w
}

/// One call through the connector with the counting adapter, the sender's item named.
Method Send(request As Shutter.Msg.WardOperation, Output result As Shutter.Msg.WardResult, source As %String = "")
{
    Set op = ##class(Shutter.Test.ShadowWire).Connector()
    If source '= "" {
        Set header = ##class(Ens.MessageHeader).%New()
        Set header.SourceConfigName = source
        Set op.%RequestHeader = header
    }
    Do $$$AssertStatusOK(op.OnWardOperation(request, .result), "the connector ran")
}

ClassMethod Posts() As %Integer
{
    Quit ##class(Shutter.Test.CountingAdapter).Count("POST")
}

/// The permits this test made, newest first in the array.
Method Permits(state As %String = "") As %DynamicArray
{
    Set out = [], from = ..PermitsFrom
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, State, Orphaned, Generation FROM Shutter_Store.DispatchPermit WHERE ID > ? ORDER BY ID DESC", from)
    While rs.%Next() {
        Continue:(state'="")&&(rs.%Get("State")'=state)
        Do out.%Push({"id": (rs.%Get("ID")), "state": (rs.%Get("State")), "orphaned": (rs.%Get("Orphaned")), "generation": (rs.%Get("Generation"))})
    }
    Quit out
}

/// The control row's stored data damaged, as RepairControl puts it back.
ClassMethod DamageControl()
{
    Do ##class(Shutter.Store.RecoveryControl).NameIdxExists("current", .id)
    Set location = ##class(%Dictionary.CompiledStorage).%OpenId("Shutter.Store.RecoveryControl||Default").DataLocation
    Set ^Shutter.TestWire("control") = @location@(id)
    Set @location@(id) = $LISTBUILD("", "current")
}

ClassMethod RepairControl()
{
    Do ##class(Shutter.Store.RecoveryControl).NameIdxExists("current", .id)
    Set location = ##class(%Dictionary.CompiledStorage).%OpenId("Shutter.Store.RecoveryControl||Default").DataLocation
    Set @location@(id) = ^Shutter.TestWire("control")
}

// ---- jobs: a process of its own, for a lock that really is someone else's ----

/// Admit a call and end, with no answer: what a restart does to a call in progress.
ClassMethod JobAdmitAndEnd(caseId As %String, flag As %String)
{
    Do ##class(Shutter.Util.RecoveryControl).Admit("rehearsal", caseId, "Downstream Out", "K", "D", .permit, .code, .text)
    Set ^Shutter.TestWire("job", flag) = $SELECT($ISOBJECT(permit): permit.%Id(), 1: "refused:" _ code)
}

/// Ask for an admission and report what it said: it waits on the lock if someone holds it.
ClassMethod JobAdmit(flag As %String)
{
    Set ^Shutter.TestWire("job", flag, "started") = 1
    Set ok = ##class(Shutter.Util.RecoveryControl).Admit("rehearsal", "", "Downstream Out", "K", "D", .permit, .code, .text)
    Set ^Shutter.TestWire("job", flag) = $SELECT(ok: "admitted", 1: "refused:" _ code)
    If ok Do ##class(Shutter.Util.RecoveryControl).Finish(permit, ##class(Shutter.Msg.WardResult).%New())
}

/// Admit and finish until the flag falls, counting.
ClassMethod JobHammer(flag As %String)
{
    Set result = ##class(Shutter.Msg.WardResult).%New()
    Set result.Outcome = "would_apply"
    While '$GET(^Shutter.TestWire("stop", flag)) {
        If ##class(Shutter.Util.RecoveryControl).Admit("rehearsal", "", "Downstream Out", "K", "D", .permit, .code, .text) {
            Do ##class(Shutter.Util.RecoveryControl).Finish(permit, result)
            If $INCREMENT(^Shutter.TestWire("hammer", "admitted"))
        } Else {
            If $INCREMENT(^Shutter.TestWire("hammer", "refused"))
        }
    }
    If $INCREMENT(^Shutter.TestWire("hammer", "done"))
}

/// Stop recovery from a process of its own, and report when it returned.
ClassMethod JobStop(flag As %String)
{
    Set ^Shutter.TestWire("job", flag, "started") = 1
    Set sc = ##class(Shutter.Util.RecoveryControl).Stop("a stop racing a resend", "tester")
    Set ^Shutter.TestWire("job", flag) = $SELECT($$$ISOK(sc): "stopped", 1: $SYSTEM.Status.GetErrorText(sc))
}

/// Hold the control's lock for a moment, as a stop in progress would.
ClassMethod JobHoldLock(flag As %String, seconds As %Integer)
{
    LOCK +^Shutter.RecoveryControl
    Set ^Shutter.TestWire("job", flag) = "held"
    Hang seconds
    LOCK -^Shutter.RecoveryControl
}

Method WaitFor(ref As %String, seconds As %Integer = 20) As %Boolean
{
    For i = 1:1:(seconds * 10) {
        If $DATA(@ref) Quit
        Hang 0.1
    }
    Quit ''$DATA(@ref)
}

// ---- modes ----

/// Anything but an explicit enabled is shadow, and the validator refuses what isn't one of the two.
Method TestTheModeIsShadowUnlessEnabled()
{
    Set rc = "Shutter.Util.RecoveryControl", sp = "Shutter.Store.SiteProfile"
    Do $$$AssertEquals($CLASSMETHOD(rc, "ModeOfProfile", $CLASSMETHOD(sp, "Default")), "shadow", "the shipped defaults")
    Do $$$AssertEquals($CLASSMETHOD(rc, "ModeOfJson", ""), "shadow", "no profile")
    Do $$$AssertEquals($CLASSMETHOD(rc, "ModeOfJson", "not json"), "shadow", "an unreadable profile")
    Do $$$AssertEquals($CLASSMETHOD(rc, "ModeOfJson", "{""recovery"":{}}"), "shadow", "no mode")
    Do $$$AssertEquals($CLASSMETHOD(rc, "ModeOfJson", "{""recovery"":{""mode"":""ENABLED""}}"), "shadow", "an invalid mode")
    Do $$$AssertEquals($CLASSMETHOD(rc, "ModeOfJson", "{""recovery"":""enabled""}"), "shadow", "a mode in the wrong place")
    Do $$$AssertEquals($CLASSMETHOD(rc, "ModeOfJson", "{""recovery"":{""mode"":""enabled""}}"), "enabled", "enabled, explicitly")
    Set p = $CLASSMETHOD(sp, "Default")
    Do $$$AssertEquals($CLASSMETHOD(sp, "Validate", p), "", "a profile with no recovery field is valid")
    Do p.%Set("recovery", {"mode": "enabled"})
    Do $$$AssertEquals($CLASSMETHOD(sp, "Validate", p), "", "enabled is valid")
    Do p.%Set("recovery", {"mode": "on"})
    Do $$$AssertTrue($CLASSMETHOD(sp, "Validate", p) [ "recovery.mode", "another word is refused, named")
    Do p.%Set("recovery", {"mood": "enabled"})
    Do $$$AssertTrue($CLASSMETHOD(sp, "Validate", p) [ "recovery.mood", "a misspelt key is refused, named")
}

/// A site's install reads the shipped file as shadow; the demo adds enabled, and a restart's reseed keeps it.
Method TestTheSeed()
{
    Set path = ##class(%File).TempFilename("json")
    Set f = ##class(%Stream.FileCharacter).%New()
    Do f.LinkToFile(path)
    Set seed = ##class(Shutter.Store.SiteProfile).Default()
    Do seed.%Remove("version")
    Do f.Write(seed.%ToJSON())
    Do $$$AssertStatusOK(f.%Save(), "a seed file with no recovery field")
    // A row the seed follows, standing in for an empty store: a stored profile's history keeps its version numbers.
    Do ..SetMode("enabled")
    Set row = ##class(Shutter.Store.SiteProfile).Row()
    Set row.Source = path
    Do row.%Save()
    Set ^Shutter.Config("demo") = 0
    Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).SeedFromFile(path), "seeded on a site")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "shadow", "a new site's install is in shadow")
    Set ^Shutter.Config("demo") = 1
    Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).SeedFromFile(path), "seeded on the demo")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "enabled", "the demo is enabled, explicitly")
    Set version = ##class(Shutter.Store.SiteProfile).Row().Version
    Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).SeedFromFile(path), "a restart's reseed")
    Do $$$AssertEquals(##class(Shutter.Store.SiteProfile).Row().Version, version, "finds nothing to change")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "enabled", "and it stays enabled")
    Set live = ##class(Shutter.Store.SiteProfile).Row()
    Set live.Source = path _ " (live hospital)", live.Json = seed.%ToJSON()
    Do live.%Save()
    Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).SeedFromFile(path), "the live hospital's stored form from before")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "enabled", "is brought to enabled too")
    // The demo's own policy and the live hospital's mark on it, as 1.1.0 stored them, with no recovery field.
    For source = path _ " (demo)", path _ " (demo) (live hospital)" {
        Set marked = ##class(Shutter.Store.SiteProfile).Row()
        Set marked.Source = source, marked.Json = seed.%ToJSON()
        Do marked.%Save()
        Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "shadow", "stored by 1.1.0 as " _ source _ ": shadow before the seed")
        Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).SeedFromFile(path), "the upgrade's seed")
        Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "enabled", "is brought to enabled: " _ source)
        Do $$$AssertEquals(##class(Shutter.Store.SiteProfile).Row().Source, source, "and keeps its source")
    }
    // A person's own profile on the demo is theirs, recovery or none.
    Set saved = ##class(Shutter.Store.SiteProfile).Row()
    Set saved.Source = "api", saved.Json = seed.%ToJSON()
    Do saved.%Save()
    Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).SeedFromFile(path), "a person's profile on the demo")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "shadow", "is left as they saved it")
    Do ##class(%File).Delete(path)
}

// ---- the wire ----

/// The negative control: enabled, one authorised write is exactly one POST, so the counter counts.
Method TestEnabledSendsExactlyOne()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(..Posts(), 1, "one POST")
    Do $$$AssertNotEquals(result.Outcome, "refused", "and it wasn't refused: " _ result.Error)
    Set p = ..Permits()
    Do $$$AssertEquals(p.%Size(), 1, "one permit")
    Do $$$AssertEquals(p.%Get(0).state, "answered", "answered")
}

Method TestShadowSendsNoWriteRehearsalOrPreview()
{
    Do ..SetMode("shadow")
    Set c = ..PlannedCase()
    Set dry = ##class(Shutter.Test.ShadowWire).Operation("rehearsal")
    Set dry.CaseId = c.CaseId
    Do ..Send(dry, .result)
    Do $$$AssertEquals(result.ReasonCode, "recovery_shadow", "a dry run, which a preview also is, is refused")
    Do $$$AssertTrue(result.Error [ "Not sent", "and says so: " _ result.Error)
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(result.ReasonCode, "recovery_shadow", "a write is refused")
    Do $$$AssertEquals(..Posts(), 0, "no POST")
    Do $$$AssertEquals(..Permits().%Size(), 0, "and no permit")
    Do $$$AssertTrue(##class(Shutter.Util.RecoveryControl).Refusal(.code) '= "", "the route and the workflow get the same refusal")
    Do $$$AssertEquals(code, "recovery_shadow", "with its code")
}

Method TestStopBeforeADispatch()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester"), "stopped")
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(result.ReasonCode, "recovery_stopped", "the approved write is refused")
    Do $$$AssertEquals(..Posts(), 0, "no POST")
    Do $$$AssertNotTrue($$$ISOK(##class(Shutter.Util.RecoveryControl).Stop("", "tester")), "a stop needs a reason")
}

/// The call that was on its way to admission when the stop committed: the job waits on the lock, the stop commits, and
/// the job is refused.
Method TestAdmissionPausedWhileAStopCommits()
{
    Do ..SetMode("enabled")
    LOCK +^Shutter.RecoveryControl
    Job ##class(Shutter.Test.RecoveryControl).JobAdmit("paused")
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""paused"",""started"")"), "the admission has started")
    Hang 0.5
    Do $$$AssertEquals($GET(^Shutter.TestWire("job", "paused")), "", "and waits for the lock")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester"), "the stop commits")
    LOCK -^Shutter.RecoveryControl
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""paused"")"), "the admission resumes")
    Hang 0.5
    Do $$$AssertEquals($GET(^Shutter.TestWire("job", "paused")), "refused:recovery_stopped", "and is refused")
    Do $$$AssertEquals(..Permits().%Size(), 0, "with no permit")
}

/// Four jobs admitting flat out and a stop in the middle: nothing is admitted at or after the stop's generation.
Method TestAStopRacingManyAdmissions()
{
    Do ..SetMode("enabled")
    For i = 1:1:4 { Job ##class(Shutter.Test.RecoveryControl).JobHammer("race") }
    For i = 1:1:50 { Quit:$GET(^Shutter.TestWire("hammer", "admitted"))>=40  Hang 0.1 }
    Do $$$AssertTrue($GET(^Shutter.TestWire("hammer", "admitted")) > 0, "the jobs are admitting")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester", .control), "the stop commits in the middle")
    Set generation = control.Generation
    Set admittedAtStop = ..Permits().%Size()
    For i = 1:1:20 { Quit:$GET(^Shutter.TestWire("hammer", "refused"))>=20  Hang 0.1 }
    Set ^Shutter.TestWire("stop", "race") = 1
    For i = 1:1:50 { Quit:$GET(^Shutter.TestWire("hammer", "done"))=4  Hang 0.1 }
    Do $$$AssertEquals(+$GET(^Shutter.TestWire("hammer", "done")), 4, "the jobs ended")
    Do $$$AssertTrue($GET(^Shutter.TestWire("hammer", "refused")) > 0, "and were refused after the stop")
    Set late = 0, it = ..Permits().%GetIterator()
    While it.%GetNext(, .p) { If p.generation >= generation Set late = late + 1 }
    Do $$$AssertEquals(late, 0, "no permit carries the stop's generation or a later one")
    Do $$$AssertEquals(..Permits().%Size(), admittedAtStop, "and none was added after the stop committed, of " _ admittedAtStop)
}

/// A call admitted before the stop may still complete: it is listed, and a read of the receiver still goes.
Method TestAdmittedThenStoppedIsOutstanding()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Do $$$AssertTrue(##class(Shutter.Util.RecoveryControl).Admit("recovery", c.CaseId, "Downstream Out", "K", "D", .permit, .code, .text), "admitted: " _ text)
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester"), "stopped")
    Set view = ##class(Shutter.Util.RecoveryControl).Read()
    Do $$$AssertEquals(view.outstandingCount, 1, "the call is outstanding")
    Do $$$AssertEquals(view.outstanding.%Get(0).id, permit.%Id(), "by id")
    Do $$$AssertEquals(view.stopped, 1, "while stopped")
    Set id = "", from = ..PermitsFrom
    &sql(SELECT TOP 1 ID INTO :id FROM Shutter_Store.RecoveryControlEvent WHERE Action = 'stop' ORDER BY ID DESC)
    Set event = ##class(Shutter.Store.RecoveryControlEvent).%OpenId(id)
    Do $$$AssertEquals(event.OutstandingIds, permit.%Id(), "and the stop's event names it")
    Do $$$AssertEquals(event.Actor, "tester", "with who stopped")
    Do ##class(Shutter.Test.CountingAdapter).Answer(200, "{""version"":3,""state"":""admitted""}")
    Set read = ##class(Shutter.Test.ShadowWire).Operation("read")
    Do ..Send(read, .result)
    Do $$$AssertEquals(result.Outcome, "read", "read-back goes on")
    Do $$$AssertEquals(##class(Shutter.Test.CountingAdapter).Count("GET"), 1, "one GET")
    Set result = ##class(Shutter.Msg.WardResult).%New()
    Set result.Outcome = "applied"
    Do ##class(Shutter.Util.RecoveryControl).Finish(permit, result)
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().outstandingCount, 0, "and once answered it's no longer outstanding")
}

/// Engine Resend's check before each message (17.8): held, it keeps a stop waiting until the engine has the message, so the
/// stop commits after the hand-over and the next check is refused; refused, it holds no lock. Shadow mode refuses it too.
Method TestAResendHoldsTheStopUntilItsHandOver()
{
    Do ..SetMode("enabled")
    Set rc = "Shutter.Util.RecoveryControl"
    Do $$$AssertTrue($CLASSMETHOD(rc, "HoldForResend", .code, .text), "held, enabled and not stopped: " _ code)
    Job ##class(Shutter.Test.RecoveryControl).JobStop("resend")
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""resend"",""started"")"), "the stop has started")
    Hang 1
    Do $$$AssertEquals($GET(^Shutter.TestWire("job", "resend")), "", "and waits while the resend is handed over")
    Do $$$AssertNotTrue(##class(Shutter.Store.RecoveryControl).%OpenId(##class(Shutter.Util.RecoveryControl).Control().%Id(), 0).StopLatched, "nothing stopped yet")
    Do $CLASSMETHOD(rc, "ResendHandedOver")
    For i = 1:1:100 { Quit:$GET(^Shutter.TestWire("job", "resend"))'=""  Hang 0.1 }
    Do $$$AssertEquals($GET(^Shutter.TestWire("job", "resend")), "stopped", "and commits after the hand-over")
    Do $$$AssertNotTrue($CLASSMETHOD(rc, "HoldForResend", .code, .text), "the next message is refused")
    Do $$$AssertEquals(code, "recovery_stopped", "recovery_stopped")
    Do $$$AssertTrue(text [ "Shutter recovery was stopped by tester", text)
    Kill ^Shutter.TestWire("job", "free")
    Job ##class(Shutter.Test.RecoveryControl).JobHoldLock("free", 0)
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""free"")", 5), "a refused check holds no lock")
    Set c = ##class(Shutter.Util.RecoveryControl).Control()
    Do $$$AssertStatusOK($CLASSMETHOD(rc, "ClearStop", "a test", c.Generation, "tester"), "cleared")
    Do ..SetMode("shadow")
    Do $$$AssertNotTrue($CLASSMETHOD(rc, "HoldForResend", .code, .text), "refused in shadow mode")
    Do $$$AssertEquals(code, "recovery_shadow", "recovery_shadow")
    Do $$$AssertEquals($CLASSMETHOD(rc, "OutageApprovalRefusal", .code) '= "", 1, "and the outage approval with it")
    Do $$$AssertEquals(code, "recovery_shadow", "the same code")
}

/// Another process reads the stop from the database, and an install's and a start's refresh leave it alone.
Method TestAStopIsStoredNotHeld()
{
    Do ..SetMode("enabled")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester"), "stopped")
    Do ##class(Shutter.Util.RecoveryControl).Ensure()
    Do ##class(Shutter.Setup).RefreshKnowledge()
    Job ##class(Shutter.Test.RecoveryControl).JobAdmit("other")
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""other"")"), "another process asks")
    Hang 0.2
    Do $$$AssertEquals($GET(^Shutter.TestWire("job", "other")), "refused:recovery_stopped", "and it is stopped there too")
}

/// A call whose job ended with no answer reads as uncertain, stops recovery until a person has seen it, and isn't sent again.
Method TestACallCutOffIsUncertainAndNotRetried()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Job ##class(Shutter.Test.RecoveryControl).JobAdmitAndEnd(c.CaseId, "cut")
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""cut"")"), "the job admitted a call")
    Set id = ^Shutter.TestWire("job", "cut")
    Do $$$AssertTrue(id = +id, "with a permit: " _ id)
    For i = 1:1:50 { Quit:'$DATA(^$JOB($ZCHILD))  Hang 0.1 }
    Do $$$AssertEquals(##class(Shutter.Store.DispatchPermit).%OpenId(id).State, "admitted", "the record still says admitted")
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(result.ReasonCode, "recovery_stopped", "the next call finds it, and is refused")
    Do $$$AssertEquals(..Posts(), 0, "no retry on the wire")
    Set permit = ##class(Shutter.Store.DispatchPermit).%OpenId(id)
    Do $$$AssertEquals(permit.State, "uncertain", "the call is uncertain, not not-sent")
    Do $$$AssertEquals(permit.Orphaned, 1, "and marked cut off")
    Set view = ##class(Shutter.Util.RecoveryControl).Read()
    Do $$$AssertEquals(view.stopped, 1, "recovery is stopped")
    Do $$$AssertEquals(view.stoppedBy, "system", "by the control itself")
    Do $$$AssertEquals(view.outstandingCount, 1, "and the call is listed")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).ClearStop("seen it", view.generation, "a person"), "a person clears it")
    Set permit = "", permit = ##class(Shutter.Store.DispatchPermit).%OpenId(id)
    Do $$$AssertEquals(permit.State, "uncertain", "and the call stays uncertain: clearing says nothing of the receiver")
    Do $$$AssertEquals(permit.ReviewedBy, "a person", "with who saw it")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().outstandingCount, 0, "and it's off the list")
}

/// Job numbers repeat after a restart, so a dead call's number can be this job's own. It is still cut off, not this job's
/// call in progress: the permit is found, recovery stops and the message that comes round again isn't sent twice.
Method TestACutOffCallIsFoundWhenItsJobNumberComesBack()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Job ##class(Shutter.Test.RecoveryControl).JobAdmitAndEnd(c.CaseId, "reused")
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""reused"")"), "the job admitted a call")
    Set id = ^Shutter.TestWire("job", "reused")
    For i = 1:1:50 { Quit:'$DATA(^$JOB($ZCHILD))  Hang 0.1 }
    Set permit = ##class(Shutter.Store.DispatchPermit).%OpenId(id)
    Set permit.Job = $JOB
    Do $$$AssertStatusOK(permit.%Save(), "the dead call now has the number this job has, as after a restart")
    Kill permit
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(result.ReasonCode, "recovery_stopped", "the next call finds it, and is refused")
    Do $$$AssertEquals(..Posts(), 0, "no retry on the wire")
    Set permit = ##class(Shutter.Store.DispatchPermit).%OpenId(id)
    Do $$$AssertEquals(permit.State, "uncertain", "the call is uncertain")
    Do $$$AssertEquals(permit.Orphaned, 1, "and marked cut off")
}

/// A call nobody answered, with the job alive: uncertain, as the connector says. The case reads it back, so it stops nothing.
Method TestAnUnansweredCallReadsUncertain()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Do ##class(Shutter.Test.CountingAdapter).Answer(0)
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(..Posts(), 1, "it was sent")
    Do $$$AssertEquals(result.Outcome, "uncertain", "the connector says uncertain")
    Set p = ..Permits()
    Do $$$AssertEquals(p.%Get(0).state, "uncertain", "and so does its record")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().stopped, 0, "the case's own read-back settles it, so recovery isn't stopped")
}

/// Clearing enables nothing and releases nothing; a plan made since goes.
Method TestAClearReleasesNoOldPlan()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(.oldPlan)
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester", .control), "stopped")
    Set generation = control.Generation
    Do $$$AssertNotTrue($$$ISOK(##class(Shutter.Util.RecoveryControl).ClearStop("x", generation - 1, "a person")), "a stale generation is refused")
    Do $$$AssertNotTrue($$$ISOK(##class(Shutter.Util.RecoveryControl).ClearStop("", generation, "a person")), "and no reason")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).ClearStop("over", generation, "a person", .control), "cleared")
    Do $$$AssertTrue(control.Generation > generation, "the generation moved on")
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(result.ReasonCode, "plan_predates_control", "the old plan is refused")
    Do $$$AssertEquals(..Posts(), 0, "no POST")
    Set c = ..PlannedCase(.newPlan)
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(..Posts(), 1, "a new plan goes: " _ result.Error)
    // Another plan, whose write has not gone yet: one that has is answered from its record, whatever the control says since.
    Set c = ..PlannedCase()
    Do ..SetMode("shadow")
    Do ..SetMode("enabled")
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(result.ReasonCode, "plan_predates_control", "going to shadow and back releases nothing either")
    Do $$$AssertEquals(..Posts(), 1, "still one POST")
    Do ..SetMode("shadow")
    Set c = ..PlannedCase()
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester", .control), "stopped in shadow")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).ClearStop("over", control.Generation, "a person"), "and cleared")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "shadow", "a clear stays in shadow mode")
}

/// What a person is told at an approval is true at the next step: a plan a stop, a clear or a mode change has voided is
/// refused with its own code, and only a plan made since goes on to the workflow.
Method TestAnApprovalMeetsNoVoidPlan()
{
    Set control = "Shutter.Util.RecoveryControl"
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(.plan)
    Do $$$AssertEquals($CLASSMETHOD(control, "CaseApprovalRefusal", plan, .code), "", "a current plan may be approved")
    Do $$$AssertEquals(code, "", "with no code")
    Do $$$AssertStatusOK($CLASSMETHOD(control, "Stop", "a test", "tester", .row), "stopped")
    Set text = $CLASSMETHOD(control, "CaseApprovalRefusal", plan, .code)
    Do $$$AssertEquals(code, "recovery_stopped", "refused while stopped")
    Do $$$AssertTrue(text [ "stopped", "and says stopped: " _ text)
    Do $$$AssertNotTrue(text [ "disabled", "not disabled")
    Do $$$AssertTrue(text [ "reject it and reinvestigate", "and the way on, as a waiting case can't be reinvestigated until it is rejected")
    Do $$$AssertStatusOK($CLASSMETHOD(control, "ClearStop", "over", row.Generation, "a person"), "cleared")
    Set text = $CLASSMETHOD(control, "CaseApprovalRefusal", plan, .code)
    Do $$$AssertEquals(code, "plan_predates_control", "the old plan is refused at the approval, not after it")
    Do $$$AssertTrue(text [ "reject it and reinvestigate", "with the same way on")
    Set c = ..PlannedCase(.fresh)
    Do $$$AssertEquals($CLASSMETHOD(control, "CaseApprovalRefusal", fresh, .code), "", "a plan made since may be approved")
    Do ..SetMode("shadow")
    Set text = $CLASSMETHOD(control, "CaseApprovalRefusal", fresh, .code)
    Do $$$AssertEquals(code, "recovery_shadow", "refused in shadow")
    Do $$$AssertTrue(text [ "Shadow mode", "and says shadow: " _ text)
    Do ..SetMode("enabled")
    Do $CLASSMETHOD(control, "CaseApprovalRefusal", fresh, .code)
    Do $$$AssertEquals(code, "plan_predates_control", "and enabling releases it no more than a clear does")
    // The row in memory would be opened again as it stands, whatever is on disk.
    Kill row
    Do ..DamageControl()
    Set text = $CLASSMETHOD(control, "CaseApprovalRefusal", fresh, .code)
    Do ..RepairControl()
    Do $$$AssertEquals(code, "control_unreadable", "a control that can't be read refuses")
    Do $$$AssertNotTrue(text [ "reinvestigate", "and promises no way on")
}

/// An incident holds no plan row: its items gather fresh evidence and make their plans when released. So nothing voids it,
/// and its refusal says it waits, never that it needs reinvestigating.
Method TestAnIncidentApprovalWaitsOnTheControl()
{
    Set control = "Shutter.Util.RecoveryControl"
    Do ..SetMode("enabled")
    Do $$$AssertEquals($CLASSMETHOD(control, "IncidentApprovalRefusal", .code), "", "enabled and running: it may be approved")
    Do $$$AssertStatusOK($CLASSMETHOD(control, "Stop", "a test", "tester", .row), "stopped")
    Set text = $CLASSMETHOD(control, "IncidentApprovalRefusal", .code)
    Do $$$AssertEquals(code, "recovery_stopped", "refused while stopped")
    Do $$$AssertTrue(text [ "fresh evidence", "and says what a release does: " _ text)
    Do $$$AssertNotTrue(text [ "reinvestigate", "with no route it hasn't got")
    Do $$$AssertStatusOK($CLASSMETHOD(control, "ClearStop", "over", row.Generation, "a person"), "cleared")
    Do $$$AssertEquals($CLASSMETHOD(control, "IncidentApprovalRefusal", .code), "", "a clear lets it go on")
    Do ..SetMode("shadow")
    Set text = $CLASSMETHOD(control, "IncidentApprovalRefusal", .code)
    Do $$$AssertEquals(code, "recovery_shadow", "refused in shadow")
    Do $$$AssertTrue(text [ "Shadow mode", "and says shadow: " _ text)
}

/// A kind of call the control doesn't know, a control that can't be read and one it can't lock all send nothing.
Method TestUnknownAndUnreadableSendNothing()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Set w = ..Write(c.CaseId)
    Set w.Purpose = "bulk"
    Do ..Send(w, .result)
    Do $$$AssertEquals(result.ReasonCode, "unknown_action", "an unknown kind")
    Set w.Purpose = ""
    Do ..Send(w, .result)
    Do $$$AssertEquals(result.ReasonCode, "unknown_action", "no kind")
    Do $$$AssertEquals(..Posts(), 0, "no POST")
    // Busy: another process holds the lock past the wait.
    Job ##class(Shutter.Test.RecoveryControl).JobHoldLock("busy", 8)
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""busy"")"), "the lock is held")
    Do ..Send(..Write(c.CaseId), .result)
    Do $$$AssertEquals(result.ReasonCode, "control_unavailable", "a control it can't lock")
    Do $$$AssertEquals(..Posts(), 0, "no POST")
    For i = 1:1:50 { Quit:'$DATA(^$JOB($ZCHILD))  Hang 0.2 }
    // Unreadable: the row's stored data damaged.
    Do ..DamageControl()
    Try {
        Do ..Send(..Write(c.CaseId), .result)
        Set reason = result.ReasonCode
        Set view = ##class(Shutter.Util.RecoveryControl).Read()
    } Catch ex {
        Set reason = ex.DisplayString(), view = {}
    }
    Do ..RepairControl()
    Do $$$AssertEquals(reason, "control_unreadable", "a control it can't read")
    Do $$$AssertEquals(..Posts(), 0, "no POST")
    Do $$$AssertEquals(view.stopped, 1, "and the screen reads stopped")
    Do $$$AssertEquals(view.readable, 0, "and says it can't read it")
}

/// The ordinary feed goes on through all of it, and only the feed: the purpose alone isn't a pass.
Method TestTheOrdinaryFeedGoesOn()
{
    Set feed = ##class(Shutter.Test.ShadowWire).Operation("normal")
    Set feed.SourceHeaderId = "1"
    Do ##class(Shutter.Test.CountingAdapter).Answer(201, "{""applied"":true}")
    Do ..SetMode("shadow")
    Do ..Send(feed, .result, ..#FEEDITEM)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "applied|1", "delivered in shadow mode")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester"), "stopped")
    Do ..Send(feed, .result, ..#FEEDITEM)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "applied|2", "delivered while stopped")
    Do ..DamageControl()
    Try {
        Do ..Send(feed, .result, ..#FEEDITEM)
    } Catch ex {
        Do $$$AssertEquals(ex.DisplayString(), "", "the feed throws nothing")
    }
    Do ..RepairControl()
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "applied|3", "delivered with the control unreadable")
    Do $$$AssertEquals(..Permits().%Size(), 0, "with no permit")
    Do ..Send(feed, .result)
    Do $$$AssertEquals(result.ReasonCode, "not_original_feed", "from no known item it's refused")
    Do ..Send(feed, .result, "Shutter API")
    Do $$$AssertEquals(result.ReasonCode, "not_original_feed", "from another item too")
    Set withCase = ##class(Shutter.Test.ShadowWire).Operation("normal")
    Set withCase.SourceHeaderId = "1", withCase.CaseId = "C-1"
    Do ..Send(withCase, .result, ..#FEEDITEM)
    Do $$$AssertEquals(result.ReasonCode, "not_original_feed", "and with a case")
    Do $$$AssertEquals(..Posts(), 3, "none of those was sent")
}

/// In shadow mode an email a person sends goes nowhere, file included, and stays unsent once recovery is enabled.
Method TestShadowSendsNoEmail()
{
    Set c = ..PlannedCase()
    Do ..SetMode("enabled")
    // The profile's own allowed domain when it has one, as the demo's teams need theirs.
    Set domains = ##class(Shutter.Store.SiteProfile).AllowedDomains()
    If $LISTLENGTH(domains) {
        Set domain = $LIST(domains, 1)
    } Else {
        Set domain = "example.org"
        Set p = ##class(Shutter.Store.SiteProfile).Current()
        Do p.%Remove("version")
        Do p.%Set("mail", {"allowed_domains": [(domain)]})
        Do $$$AssertStatusOK(##class(Shutter.Store.SiteProfile).Store(p.%ToJSON(), "unit test", "unit test"), "a domain is allowed")
    }
    Set dir = ##class(%File).NormalizeDirectory(##class(%File).TempFilename("d"))
    Do ##class(%File).CreateDirectoryChain(dir)
    Set op = ##class(Shutter.Operation.EscalationMail).%New("UT Mail")
    Set op.Adapter = ##class(EnsLib.EMail.OutboundAdapter).%New()
    Set op.OutputFolder = dir
    For mode = "shadow", "enabled" {
        Do ..SetMode(mode)
        // SetMode reads the profile, so the domain stays.
        Set e = ##class(Shutter.Store.Escalation).%New()
        Set e.Case = c, e.Seq = $SELECT(mode = "shadow": 1, 1: 2), e.State = "queued", e.ToAddr = "team@" _ domain, e.Subject = "s", e.Body = "b"
        Do $$$AssertStatusOK(e.%Save(), "an escalation")
        Set m = ##class(Shutter.Msg.EscalationSend).%New()
        Set m.EscalationId = e.%Id()
        Do $$$AssertStatusOK(op.OnEscalationSend(m, .resp), "sent to the operation, " _ mode)
        Set e = ##class(Shutter.Store.Escalation).%OpenId(e.%Id(), 0)
        Set written = ##class(%File).Exists(##class(%File).NormalizeFilename(c.CaseId _ "-escalation-" _ e.Seq _ ".eml", dir))
        If mode = "shadow" {
            Do $$$AssertEquals(e.State, "failed", "shadow: not sent")
            Do $$$AssertTrue(e.Result [ "shadow", "and says why: " _ e.Result)
            Do $$$AssertEquals(written, 0, "and no file")
        } Else {
            Do $$$AssertEquals(e.State, "saved", "enabled: the negative control writes it (saved as a file: no mail server here): " _ e.Result)
            Do $$$AssertTrue(##class(%File).Exists(e.Result), "and the file is written: " _ e.Result)
        }
    }
    Do ##class(%File).RemoveDirectoryTree(dir)
}

/// A reminder is mail by the same operation: shadow mode holds it, and with recovery enabled it gets as far as the mail server.
Method TestShadowModeHoldsAReminder()
{
    Set c = ..PlannedCase(.plan)
    Set op = ##class(Shutter.Operation.EscalationMail).%New("UT Mail")
    Set op.Adapter = ##class(EnsLib.EMail.OutboundAdapter).%New()
    For mode = "shadow", "enabled" {
        Do ..SetMode(mode)
        Set items = [{"id": (c.%Id()), "caseId": (c.CaseId), "threshold": "team", "hours": 4}]
        Do $$$AssertStatusOK(##class(Shutter.Store.ReminderDigest).Create("team@example.org", "s", "b", items, ##class(Shutter.Util.Time).NowUTC(), .row, "none"), "a digest")
        Set m = ##class(Shutter.Msg.ReminderSend).%New()
        Set m.DigestId = row.%Id()
        Do $$$AssertStatusOK(op.OnReminderSend(m, .resp), "sent to the operation, " _ mode)
        Set row = ##class(Shutter.Store.ReminderDigest).%OpenId(row.%Id(), 0)
        Do $$$AssertEquals(row.State, "failed", "no mail went, " _ mode)
        If mode = "shadow" {
            Do $$$AssertTrue(row.Result [ "shadow mode", "shadow says why: " _ row.Result)
            Do $$$AssertEquals(row.Body, "", "and keeps no text")
        } Else {
            Do $$$AssertNotTrue(row.Result [ "shadow mode", "enabled: the negative control goes past the check: " _ row.Result)
        }
        Do row.%DeleteId(row.%Id())
    }
    Kill ^Shutter.Reminder("last_error")
}

/// The report's denominator is cases reaching Shutter, a case with no observation stays in it, and it authorises nothing.
Method TestTheReport()
{
    Do ..SetMode("shadow")
    Set c = ..PlannedCase(.plan)
    Set before = ##class(Shutter.Util.RecoveryControl).Control().Generation
    Set result = ##class(Shutter.Msg.GateResult).%New()
    Set result.Outcome = "pass", result.ChecksJSON = "[{""result"":""pass"",""reason_code"":""A""},{""result"":""block"",""reason_code"":""B""}]"
    Set from = c.OpenedAt, to = "9"
    Do ##class(Shutter.Store.ShadowObservation).Capture(c, plan, result)
    Set rows = ##class(Shutter.Util.ShadowReport).Rows(from, to, "Downstream Out", .truncated)
    Set row = "", it = rows.%GetIterator()
    While it.%GetNext(, .r) { If r."case_id" = c.CaseId Set row = r }
    Do $$$AssertTrue($ISOBJECT(row), "the case has a row")
    Do $$$AssertEquals(row."proposed_disposition", "resend", "what was proposed")
    Do $$$AssertEquals(row."candidate_for_rehearsal", "true", "a resend past the gate is a candidate for rehearsal")
    Do $$$AssertEquals(row."blocking_reason_codes", "B", "the failing check's code")
    Do $$$AssertEquals(row."rehearsal_performed" _ row."final_dispatch_tested", "falsefalse", "nothing was tested")
    Do $$$AssertEquals(row."recovery_calls_sent", 0, "no calls")
    Set csv = ##class(Shutter.Util.ShadowReport).Csv(rows)
    Do $$$AssertTrue($PIECE(csv, $CHAR(13, 10), 1) = ##class(Shutter.Util.ShadowReport).#COLUMNS, "the header is the columns")
    Do $$$AssertNotTrue(csv [ "MRN9005", "no patient identifier leaves in the CSV")
    Do $$$AssertTrue(csv [ row."patient_reference", "a local reference instead")
    Do $$$AssertEquals(##class(Shutter.Util.ShadowReport).Cell("=2+2"), "'=2+2", "a formula stays text")
    Do $$$AssertEquals(##class(Shutter.Util.ShadowReport).Cell("a,""b"), """a,""""b""", "a comma and a quote are quoted")
    Set summary = ##class(Shutter.Util.ShadowReport).Summary(rows, truncated)
    Do $$$AssertEquals(summary.denominator, "cases reaching Shutter", "the denominator")
    Do $$$AssertEquals(summary.casesReachingShutter, rows.%Size(), "counted")
    Do $$$AssertEquals(summary.withObservation + summary.unobserved, summary.casesReachingShutter, "observed and not add up")
    Do $$$AssertTrue(summary.candidatesForRehearsal >= 1, "the candidate is counted")
    Do $$$AssertNotTrue($ZCONVERT(summary.%ToJSON() _ csv, "L") [ "would have recovered", "never what it can't say")
    Do $$$AssertTrue(summary.limits [ "authorises nothing", "and it says it authorises nothing")
    // Nothing the report does moves anything.
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Mode(), "shadow", "the mode stands")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Control().Generation, before, "and the generation")
    // A second case with no observation still counts.
    Do ##class(Shutter.Test.NoAnswer).Drop("C-TEST-RECCTL-B")
    Set b = ##class(Shutter.Store.Case).%New()
    Set b.CaseId = "C-TEST-RECCTL-B", b.OperationKey = "K", b.Receiver = "Downstream Out", b.FailureKind = "delivery_failed", b.FailureText = "x", b.State = "detected"
    Set b.OpenedAt = c.OpenedAt, b.UpdatedAt = c.OpenedAt, b.Headline = "h"
    Do $$$AssertStatusOK(b.%Save(), "a case not yet investigated")
    Set again = ##class(Shutter.Util.ShadowReport).Summary(##class(Shutter.Util.ShadowReport).Rows(from, to, "Downstream Out"))
    Do $$$AssertEquals(again.casesReachingShutter, summary.casesReachingShutter + 1, "is in the denominator")
    Do $$$AssertEquals(again.unobserved, summary.unobserved + 1, "as unobserved")
    Do ##class(Shutter.Test.NoAnswer).Drop("C-TEST-RECCTL-B")
    Set id = "", caseId = c.CaseId
    &sql(DELETE FROM Shutter_Store.ShadowObservation WHERE CaseId = :caseId)
}

/// A patient reference can't be worked back from what the report prints: the deployment id is a column of every row, so it
/// can't be what keys the hash, and the key is in no answer.
Method TestAReferenceCannotBeRecomputed()
{
    Do ..SetMode("shadow")
    Set c = ..PlannedCase(.plan)
    Set rows = ##class(Shutter.Util.ShadowReport).Rows(c.OpenedAt, "9", "Downstream Out")
    Set row = "", it = rows.%GetIterator()
    While it.%GetNext(, .r) { If r."case_id" = c.CaseId Set row = r }
    Do $$$AssertTrue($ISOBJECT(row), "the case has a row")
    Set reference = row."patient_reference"
    Do $$$AssertTrue(reference ? 1"P-"16AN, "a reference: " _ reference)
    Set printed = "P-" _ $EXTRACT($PIECE(##class(Shutter.Util.Digest).SHA256Hex(row."deployment_id" _ "|" _ c.PatientIdAuthority _ "|" _ c.PatientId), ":", 2), 1, 16)
    Do $$$AssertNotEquals(reference, printed, "the printed deployment id does not give it")
    Set limits = ##class(Shutter.Util.ShadowReport).Summary(rows).limits
    Do $$$AssertTrue(limits [ "keeps that link", "the report says a person keeps the linkage within a run: " _ limits)
    Set key = ##class(Shutter.Util.RecoveryControl).Control().ReportKey
    Do $$$AssertTrue($LENGTH(key) >= 32, "the deployment keeps a key of its own")
    Do $$$AssertNotEquals(key, row."deployment_id", "which is not the printed id")
    Set everything = ##class(Shutter.Util.ShadowReport).Csv(rows) _ ##class(Shutter.Util.ShadowReport).Summary(rows).%ToJSON() _ rows.%ToJSON() _ ##class(Shutter.Util.RecoveryControl).Read().%ToJSON()
    Do $$$AssertNotTrue(everything [ key, "and it is in no report and no answer")
    Set again = ##class(Shutter.Util.ShadowReport).PatientReference(key, c.PatientIdAuthority, c.PatientId)
    Do $$$AssertEquals(again, reference, "the same patient reads the same")
    Do $$$AssertNotEquals(##class(Shutter.Util.ShadowReport).PatientReference("another deployment's key", c.PatientIdAuthority, c.PatientId), reference, "and not across deployments")
    Do $$$AssertEquals(##class(Shutter.Util.ShadowReport).PatientReference("", c.PatientIdAuthority, c.PatientId), "", "with no key there is no reference, never one from what is printed")
}

/// The demo's purge restarts the plan ids and the case ids: the floor comes down with them, or every new plan would be refused,
/// and the permits go, or a new C-000001 would count an old one's calls.
Method TestAPurgeBringsTheFloorDown()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase()
    Do $$$AssertTrue(##class(Shutter.Util.RecoveryControl).Admit("rehearsal", c.CaseId, "Downstream Out", "K", "D", .permit, .code, .text), "a call")
    Do ##class(Shutter.Util.RecoveryControl).Finish(permit, ##class(Shutter.Msg.WardResult).%New())
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester", .control), "stopped")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).ClearStop("over", control.Generation, "a person", .control), "cleared")
    Do $$$AssertTrue(control.PlanFloor > 0, "the floor is up")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).StoreEmptied(), "the store is emptied")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Control().PlanFloor, 0, "the floor is down")
    Do $$$AssertEquals(..Permits().%Size(), 0, "and the permits are gone")
}

/// A demo reset takes a stop with it; on a site it does nothing.
Method TestADemoResetClearsOnlyOnTheDemo()
{
    Do ..SetMode("enabled")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester"), "stopped")
    Set ^Shutter.Config("demo") = 0
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).DemoReset("tester"), "a site")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().stopped, 1, "stays stopped")
    Set ^Shutter.Config("demo") = 1
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).DemoReset("tester"), "the demo")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().stopped, 0, "starts afresh")
}

/// Admit the case's write and end, with no answer: a restart in the middle of a recovery write.
ClassMethod JobWriteAndEnd(caseId As %String, operationKey As %String, flag As %String)
{
    Do ##class(Shutter.Util.RecoveryControl).Admit("recovery", caseId, "Downstream Out", operationKey, "D", .permit, .code, .text)
    Set ^Shutter.TestWire("job", flag) = $SELECT($ISOBJECT(permit): permit.%Id(), 1: "refused:" _ code)
}

/// A recovery write a restart cut off comes round again from the queue: it is answered uncertain, never refused, since the
/// receiver may have applied it. Nothing is sent again, recovery stops for a person, and a new plan's write is not taken for it.
Method TestAWriteCutOffIsUncertainNotRefused()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).CutOff(c.CaseId, write.OperationKey), "", "a plan with no write on record has none cut off")
    Job ##class(Shutter.Test.RecoveryControl).JobWriteAndEnd(c.CaseId, write.OperationKey, "write")
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""write"")"), "the job admitted the write")
    Set id = ^Shutter.TestWire("job", "write")
    Do $$$AssertTrue(id = +id, "with a permit: " _ id)
    For i = 1:1:50 { Quit:'$DATA(^$JOB($ZCHILD))  Hang 0.1 }
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_cut_off", "the message come round again: the outcome isn't known")
    Do $$$AssertTrue((result.Error [ "may have been applied") && (result.Error '[ "Not sent"), "in words that never say it was not sent: " _ result.Error)
    Do $$$AssertEquals(..Posts(), 0, "nothing on the wire again")
    Set permit = ##class(Shutter.Store.DispatchPermit).%OpenId(id)
    Do $$$AssertEquals(permit.State _ "/" _ permit.Orphaned, "uncertain/1", "the call is on record as cut off")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().stopped, 1, "and recovery is stopped until a person has seen it")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome, "uncertain", "and a second time round it is the same")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).CutOff(c.CaseId, "another operation"), "", "another operation's write is not this one")
}

// ---- a write that was answered, and comes round again ----

/// What the receiver answers from here on: applied, with its version and its receipt.
ClassMethod AnswerApplied()
{
    Do ##class(Shutter.Test.CountingAdapter).Answer(201, "{""applied"":true,""encounter"":{""version"":2},""receipt"":{""status"":""applied"",""version_after"":2}}")
}

/// Another plan on the case as it stands, and current, as a case planned again has.
Method PlannedAgain(c As Shutter.Store.Case, Output plan As Shutter.Store.Plan)
{
    Set action = {"type": "resend", "operation_key": (c.OperationKey), "expected_version": 2}
    Do $$$AssertStatusOK(##class(Shutter.Store.Plan).Create(c, c.CurrentPlan.Snapshot, {"disposition": "resend", "summary": "resend", "action": (action)}, "rules", .plan), "a new plan")
    Set c.CurrentPlan = plan
    Do $$$AssertStatusOK(c.%Save(), "is current")
}

/// Waits until a job has ended, and so holds no lock.
Method Ended(job As %String, seconds As %Integer = 60) As %Boolean
{
    For i = 1:1:(seconds * 10) { Quit:'$DATA(^$JOB(job))  Hang 0.1 }
    Quit '$DATA(^$JOB(job))
}

/// IRIS stops after the answer is recorded and before the engine has marked the message as done, and the same write comes
/// round again. The receiver applied it, so nothing is sent a second time. The permit holds neither the receiver's version
/// nor its receipt: the case is told uncertain and reads the receiver back. The call's end is known, so recovery goes on.
Method TestAnAppliedWriteIsNotSentAgain()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do ..AnswerApplied()
    Do ..Send(write, .first)
    Do $$$AssertEquals(first.Outcome _ "|" _ ..Posts(), "applied|1", "the write is sent, and applied")
    Do $$$AssertEquals(..Permits().%Get(0).state, "answered", "and its answer is on record")
    For time = "once", "twice" {
        Do ..Send(write, .result)
        Do $$$AssertEquals(..Posts(), 1, "handed over again " _ time _ ": nothing on the wire")
        Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_answered_before", "and the case reads the receiver back")
    }
    Do $$$AssertEquals(result.HttpStatus, 201, "with the status the receiver answered")
    Do $$$AssertTrue((result.Error [ "already sent") && (result.Error [ "applied"), "in words that say it went and what the answer was: " _ result.Error)
    Do $$$AssertNotTrue((result.Error [ "Not sent") || (result.Error [ "refused"), "and never that it did not go or was refused")
    Do $$$AssertEquals(..Permits().%Size(), 1, "one call on record")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().stopped, 0, "and recovery is not stopped")
}

/// The same with a refusal: the receiver applied nothing, so the case gets the refusal it would have had, with its status.
Method TestARefusedWriteReadsRefusedAgain()
{
    Do ..SetMode("enabled")
    Set posts = 0
    For answer = $LISTBUILD(422, "invalid_transition", "refused"), $LISTBUILD(409, "bed_occupied", "refused"), $LISTBUILD(409, "version_conflict", "version_conflict"), $LISTBUILD(503, "ward_unavailable", "unavailable"), $LISTBUILD(404, "", "error") {
        Set c = ..PlannedCase(), write = ..Write(c.CaseId), posts = posts + 1
        Do ##class(Shutter.Test.CountingAdapter).Answer($LIST(answer, 1), {"error": ($LIST(answer, 2))}.%ToJSON())
        Do ..Send(write, .first)
        Do $$$AssertEquals(first.Outcome _ "|" _ first.HttpStatus, $LIST(answer, 3) _ "|" _ $LIST(answer, 1), "the receiver answers HTTP " _ $LIST(answer, 1) _ " " _ $LIST(answer, 2))
        // It would take a second one.
        Do ..AnswerApplied()
        Do ..Send(write, .result)
        Do $$$AssertEquals(..Posts(), posts, "handed over again: nothing on the wire")
        Do $$$AssertEquals(result.Outcome _ "|" _ result.HttpStatus, first.Outcome _ "|" _ first.HttpStatus, "and the same answer")
        Do $$$AssertEquals(result.ReasonCode, "write_answered_before", "named as the one on record")
        Do $$$AssertTrue((result.Error [ ("already " _ $SELECT(first.Outcome = "unavailable": "tried", 1: "sent"))) && (result.Error '[ "Not sent"), "in words that say it went: " _ result.Error)
    }
    // A receiver nobody could reach has no status.
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do $$$AssertTrue(##class(Shutter.Util.RecoveryControl).Admit("recovery", c.CaseId, "Downstream Out", write.OperationKey, "D", .permit, .code, .text), "admitted: " _ text)
    Set never = ##class(Shutter.Msg.WardResult).%New(), never.Outcome = "unavailable", never.HttpStatus = 0
    Do ##class(Shutter.Util.RecoveryControl).Finish(permit, never)
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ result.HttpStatus _ "|" _ ..Posts(), "unavailable|0|" _ posts, "a connection that never opened reads the same again: " _ result.Error)
    Do $$$AssertTrue((result.Error [ "already tried") && (result.Error '[ "HTTP"), "as one that was tried, with no answer it did not get")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().stopped, 0, "and recovery is not stopped")
}

/// An answer that is no refusal may stand for a write that landed: held already, one this contract does not name for a write,
/// or none that was read. It is not sent again, and never reads as refused.
Method TestAnyOtherAnswerReadsUncertain()
{
    Do ..SetMode("enabled")
    Set posts = 0
    For answer = $LISTBUILD("already_committed", "{""applied"":false,""reason"":""already_committed"",""receipt"":{""status"":""applied""}}"), $LISTBUILD("would_apply", "{""rehearsal"":true,""would_apply"":true}") {
        Set c = ..PlannedCase(), write = ..Write(c.CaseId), posts = posts + 1
        Do ##class(Shutter.Test.CountingAdapter).Answer(200, $LIST(answer, 2))
        Do ..Send(write, .first)
        Do $$$AssertEquals(first.Outcome, $LIST(answer, 1), "the receiver's answer to the write")
        Do ..Send(write, .result)
        Do $$$AssertEquals(..Posts(), posts, "handed over again: nothing on the wire")
        Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_answered_before", "and the case reads the receiver back: " _ result.Error)
    }
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do $$$AssertTrue(##class(Shutter.Util.RecoveryControl).Admit("recovery", c.CaseId, "Downstream Out", write.OperationKey, "D", .permit, .code, .text), "admitted: " _ text)
    Do ##class(Shutter.Util.RecoveryControl).Finish(permit, ##class(Shutter.Msg.WardResult).%New())
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode _ "|" _ ..Posts(), "uncertain/write_answered_before|" _ posts, "ended with no outcome: " _ result.Error)
}

/// A new plan has a new id: its write goes, whatever the receiver answered the old plan's.
Method TestANewPlansWriteGoes()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do ##class(Shutter.Test.CountingAdapter).Answer(409, "{""error"":""version_conflict""}")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "version_conflict|1", "the first plan's write is refused")
    Do ..AnswerApplied()
    For posts = 2, 3 {
        Do ..PlannedAgain(c)
        Do ..Send(..Write(c.CaseId), .result)
        Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "applied|" _ posts, "the same operation under a new plan is sent: " _ result.Error)
    }
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "uncertain|3", "and once, as the first was")
}

/// Two calls of one plan on record, the older answered with a refusal, the newer cut off: the newer may have been applied, so
/// the message reads as cut off, and recovery stops for a person as after any cut-off.
Method TestACutOffCallCountsBeforeAnAnswer()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do ##class(Shutter.Test.CountingAdapter).Answer(409, "{""error"":""version_conflict""}")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "version_conflict|1", "the older call is refused")
    Job ##class(Shutter.Test.RecoveryControl).JobWriteAndEnd(c.CaseId, write.OperationKey, "newer")
    Set job = $ZCHILD
    Do $$$AssertTrue(..WaitFor("^Shutter.TestWire(""job"",""newer"")", 60) && ..Ended(job), "a newer call is admitted, and its job ends with no answer")
    Do $$$AssertEquals(..Permits("admitted").%Size() _ "|" _ ..Permits("answered").%Size(), "1|1", "one of each on record")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_cut_off", "read as cut off")
    Do $$$AssertEquals(..Posts(), 1, "nothing on the wire")
    Do $$$AssertEquals(##class(Shutter.Util.RecoveryControl).Read().stopped, 1, "and recovery is stopped until a person has seen it")
}

/// Two answers of one plan on record, applied and then refused, as a release before this one could leave them by sending twice:
/// a receiver that holds the write refuses the same one again, so the refusal is not the last word.
Method TestAnAppliedAnswerCountsBeforeALaterRefusal()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do ..AnswerApplied()
    Do ..Send(write, .result)
    Do $$$AssertTrue(##class(Shutter.Util.RecoveryControl).Admit("recovery", c.CaseId, "Downstream Out", write.OperationKey, "D", .permit, .code, .text), "a second call: " _ text)
    Set conflict = ##class(Shutter.Msg.WardResult).%New(), conflict.Outcome = "version_conflict", conflict.HttpStatus = 409
    Do ##class(Shutter.Util.RecoveryControl).Finish(permit, conflict)
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode _ "|" _ result.HttpStatus, "uncertain/write_answered_before|201", "the applied one counts: " _ result.Error)
    Do $$$AssertEquals(..Posts(), 1, "nothing on the wire again")
}

/// A dry run has a permit of its own, which never stands for the write; and the write's holds back no dry run and no read.
Method TestADryRunIsNotTheWrite()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Set dry = ##class(Shutter.Test.ShadowWire).Operation("rehearsal"), dry.CaseId = c.CaseId
    Do ..Send(dry, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "would_apply|1", "the dry run is answered")
    Do ..AnswerApplied()
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "applied|2", "the write after it is sent")
    Do ##class(Shutter.Test.CountingAdapter).Answer()
    Do ..Send(dry, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "would_apply|3", "a dry run after the write is sent")
    Do ##class(Shutter.Test.CountingAdapter).Answer(200, "{""version"":2,""state"":""admitted""}")
    Set read = ##class(Shutter.Test.ShadowWire).Operation("read"), read.CaseId = c.CaseId
    Do ..Send(read, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ##class(Shutter.Test.CountingAdapter).Count("GET"), "read|1", "and so is a read")
}

/// Whatever has happened since the answer, a write on record is answered from it: a stop, shadow mode and the connector's
/// other last lines would each have it say that nothing was sent.
Method TestTheAnswerOnRecordComesBeforeEveryRefusal()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do ..AnswerApplied()
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "|" _ ..Posts(), "applied|1", "applied")
    // The connector sends nothing for a patient it cannot read.
    Set c.PatientId = ""
    Do $$$AssertStatusOK(c.%Save(), "the case's patient identifier is gone")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_answered_before", "before the patient's further messages")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).Stop("a test", "tester", .control), "recovery is stopped")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_answered_before", "before a stop")
    Do $$$AssertStatusOK(##class(Shutter.Util.RecoveryControl).ClearStop("over", control.Generation, "a person"), "and cleared, which voids the plan")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_answered_before", "before a void plan")
    Do ..SetMode("shadow")
    Do ..Send(write, .result)
    Do $$$AssertEquals(result.Outcome _ "/" _ result.ReasonCode, "uncertain/write_answered_before", "before shadow mode")
    Do $$$AssertEquals(..Posts(), 1, "and nothing on the wire again")
}

/// A permit that can't be read says nothing of the write, so the call fails as an error, which the case takes as a write that may
/// have landed. It is never sent, and never reads as refused.
Method TestAPermitThatCannotBeReadThrows()
{
    Do ..SetMode("enabled")
    Set c = ..PlannedCase(), write = ..Write(c.CaseId)
    Do ..AnswerApplied()
    Do ..Send(write, .result)
    Set id = ..Permits().%Get(0).id, op = ##class(Shutter.Test.ShadowWire).Connector()
    Set asked = ##class(Shutter.Msg.WardResult).%New(), thrown = "", failed = ""
    Set location = ##class(%Dictionary.CompiledStorage).%OpenId("Shutter.Store.DispatchPermit||Default").DataLocation
    Set kept = @location@(id), @location@(id) = "damaged"
    Try {
        Do ##class(Shutter.Util.RecoveryControl).AnsweredBefore(c.CaseId, write.OperationKey, asked)
    } Catch ex {
        Set thrown = ex.DisplayString()
    }
    Try {
        Set sc = op.OnWardOperation(write, .result)
        If $$$ISERR(sc) Set failed = $SYSTEM.Status.GetErrorText(sc)
    } Catch ex {
        Set failed = ex.DisplayString()
    }
    Set @location@(id) = kept
    Do $$$AssertTrue(thrown [ "could not be read", "the check throws: " _ thrown)
    Do $$$AssertEquals(asked.Outcome, "", "and gives no outcome")
    Do $$$AssertNotEquals(failed, "", "the connector's call fails with it: " _ failed)
    Do $$$AssertEquals(..Posts(), 1, "with nothing on the wire again")
}

}
