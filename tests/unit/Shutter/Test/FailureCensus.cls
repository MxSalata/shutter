/// The failure coverage census (CONTRACTS 19): it compares a watched receiver's failed deliveries with Shutter's cases, and
/// never opens or closes a case and never sends anything. The fixture here uses real Ens.MessageHeader rows and real cases in
/// this namespace, under its own item names, all taken away afterwards; tests/e2e/census_check.py plays it on real failures in a
/// real watched namespace.
Class Shutter.Test.FailureCensus Extends %UnitTest.TestCase
{

Parameter ITEM = "UT Census Out";

Method OnAfterAllTests() As %Status
{
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM Ens.MessageHeader WHERE SourceConfigName = ?", "UT Census Source")
    While rs.%Next() { Do ##class(Ens.MessageHeader).%DeleteId(rs.%Get("ID")) }
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM Shutter_Store.""Case"" WHERE Receiver %STARTSWITH ?", ..#ITEM)
    While rs.%Next() { Do ##class(Shutter.Store.Case).PurgeCase(rs.%Get("ID")) }
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT RunId FROM Shutter_Store.CensusRun WHERE Item %STARTSWITH ?", ..#ITEM)
    While rs.%Next() { Do ##class(Shutter.Store.CensusRun).Remove(rs.%Get("RunId")) }
    // The groups, the marks, the log rows and the forwards of the census by itself. This namespace is never a watched one, so
    // its marks are the tests' own.
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM Shutter_Store.ProblemGroup WHERE Receiver %STARTSWITH ?", ..#ITEM)
    While rs.%Next() {
        For table = "GroupMember", "GroupEvent" { Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Store." _ table _ " WHERE GroupId = ?", rs.%Get("ID")) }
        Do ##class(Shutter.Store.Group).%DeleteId(rs.%Get("ID"))
        Kill ^Shutter.Group("mark", "census-look", rs.%Get("ID"))
    }
    Set name = ""
    For { Set name = $ORDER(^Shutter.Group("mark", "census", name)) Quit:name=""  Kill:$EXTRACT(name,1,$LENGTH(..#ITEM))=..#ITEM ^Shutter.Group("mark", "census", name) }
    Kill ^Shutter.Group("mark", "census-ns", $NAMESPACE), ^Shutter.Group("mark", "census-ns", "NOSUCHNAMESPACE")
    For part = "census-counted", "census-completed" {
        Set key = ""
        For { Set key = $ORDER(^Shutter.Group("mark", part, key)) Quit:key=""  Kill:key[..#ITEM ^Shutter.Group("mark", part, key) }
    }
    Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Store.Notice WHERE Receiver %STARTSWITH ?", ..#ITEM)
    Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Store.ResendRecord WHERE Item %STARTSWITH ?", ..#ITEM)
    Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Ens_Util.Log WHERE ConfigName %STARTSWITH ? OR (SourceClass = 'Shutter.Util.CensusSchedule' AND Text LIKE ?)", ..#ITEM, "% for " _ ..#ITEM _ "%")
    Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Intake.Forward WHERE Receiver %STARTSWITH ? OR FailureText = 'SECRETNAME'", ..#ITEM)
    Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Shutter_Intake.Forwarded WHERE State = ?", ..#ITEM)
    Quit $$$OK
}

/// An item name no other test has used, so that one test's rows stay out of another's window.
Method Fresh() As %String
{
    Quit ..#ITEM _ " " _ $INCREMENT(^||censusItem)
}

/// A real header: a delivery to the item (or a header of the session when type says so), made so many seconds ago.
Method Header(target As %String, session As %Integer, status As %Integer, body As %String = "", bodyClass As %String = "EnsLib.HL7.Message", isError As %Boolean = 0, description As %String = "", type As %Integer = 1, ago As %Integer = 0) As %String
{
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.Type = type, h.SessionId = session, h.Status = status, h.IsError = isError
    Set h.SourceConfigName = "UT Census Source", h.TargetConfigName = target
    Set h.MessageBodyClassName = bodyClass, h.MessageBodyId = body, h.Description = description
    Set h.TimeCreated = $SELECT(ago = 0: $ZDATETIME($ZTIMESTAMP, 3, 1, 3), 1: ..Ago(ago))
    If ago '= 0 Set h.TimeProcessed = h.TimeCreated
    Do $$$AssertStatusOK(h.%Save(), "a header to " _ target)
    Quit h.%Id()
}

/// A time in the message store's form, so many seconds ago.
Method Ago(seconds As %Integer) As %String
{
    Quit $TRANSLATE($PIECE(##class(Shutter.Util.Time).FromNow(-seconds), "Z", 1), "T", " ")
}

/// A failed delivery to the item, ten minutes old: inside the window RunNow reads.
Method Failed(item As %String, session As %Integer, control As %String, status As %Integer = 8) As %String
{
    Quit ..Header(item, session, status, ..Body(control), , (status = 8), , , 600)
}

/// A real HL7 body with this control id.
Method Body(control As %String) As %String
{
    Set m = ##class(EnsLib.HL7.Message).ImportFromString("MSH|^~\&|UT|HOSP|X|HOSP|20261106010000||ADT^A01^ADT_A01|" _ control _ "|P|2.5.1" _ $CHAR(13) _ "PID|1||MRN" _ control _ "^^^HOSP^MR||SYNTH^SECRETNAME" _ $CHAR(13))
    Do m.%Save()
    Quit m.%Id()
}

/// A real case of a forwarded failure, as Case Intake leaves it.
Method Case(receiver As %String, origin As %String, tag As %String) As %String
{
    Set op = {"operation_key": ("PAS^HOSP^MRN-UT-FC^ENC-" _ tag _ "^admit^2026-11-06T01:00:00Z"), "encounter_id": ("ENC-" _ tag), "patient_id": "MRN-UT-FC", "patient_id_authority": "HOSP", "event": "admit", "ward": "WARD-A", "event_time": "2026-11-06T01:00:00Z", "source_system": "PAS"}
    Set sc = ##class(Shutter.Store.Case).Open(op, "delivery_failed", "UT census", "", "", "policy", .case, .opened, receiver)
    Do $$$AssertStatusOK(sc, "a case for " _ tag)
    Set case.SourceNamespace = $NAMESPACE, case.SourceProduction = "UT.Production", case.SourceRoute = "UT In", case.OriginHeaderId = origin
    Do $$$AssertStatusOK(case.%Save(), "its source")
    Quit case.CaseId
}

/// The settings a test runs under: on, with nothing settling, as a site would set them.
Method Settings(maxHeaders As %Integer = 10000) As %DynamicObject
{
    Quit {"enabled": true, "max_window_hours": 24, "max_headers": (maxHeaders), "retention_days": 30, "settle_seconds": 0}
}

/// A session number no other test uses.
Method Session() As %Integer
{
    Quit 900000000 + $INCREMENT(^||censusSession) + ($RANDOM(9000000) * 10)
}

Method TestItIsOffUnlessTheProfileSaysOn()
{
    Set util = "Shutter.Util.FailureCensus"
    Set p = ##class(Shutter.Store.SiteProfile).Default()
    Do $$$AssertNotTrue(p.%IsDefined("failure_census"), "the shipped default names no census")
    Set s = $CLASSMETHOD(util, "Settings", p)
    Do $$$AssertEquals(s.%Get("enabled"), 0, "so it is off")
    Do $$$AssertEquals(s."max_window_hours" _ "|" _ s."max_headers" _ "|" _ s."retention_days" _ "|" _ s."settle_seconds", "24|10000|30|120", "the limits' defaults")
    Do p.%Set("failure_census", {"enabled": true, "max_headers": 50})
    Set s = $CLASSMETHOD(util, "Settings", p)
    Do $$$AssertEquals(s.%Get("enabled"), 1, "the profile turns it on")
    Do $$$AssertEquals(s."max_headers", 50, "and sets a limit")
    Do $$$AssertEquals(##class(Shutter.Store.SiteProfile).Validate(p), "", "the validator takes the block")
    For bad = {"enabled": "yes"}, {"max_window_hours": 0}, {"max_window_hours": 1000}, {"max_headers": -1}, {"max_headers": 1.5}, {"retention_days": "x"}, {"settle_seconds": -1}, {"nonsense": 1} {
        Do p.%Set("failure_census", bad)
        Do $$$AssertNotEquals(##class(Shutter.Store.SiteProfile).Validate(p), "", "refused: " _ bad.%ToJSON())
    }
    Do p.%Set("failure_census", "on")
    Do $$$AssertNotEquals(##class(Shutter.Store.SiteProfile).Validate(p), "", "refused: not an object")
}

Method TestAWindowIsWholeAndInsideTheLimit()
{
    Set util = "Shutter.Util.FailureCensus", s = ..Settings()
    Set now = ##class(Shutter.Util.Time).NowUTC(), hour = ##class(Shutter.Util.Time).FromNow(-3600), old = ##class(Shutter.Util.Time).FromNow(-90000), soon = ##class(Shutter.Util.Time).FromNow(3600)
    Do $$$AssertEquals($CLASSMETHOD(util, "WindowProblem", hour, now, s), "", "an hour up to now")
    Do $$$AssertNotEquals($CLASSMETHOD(util, "WindowProblem", now, hour, s), "", "refused: it ends before it starts")
    Do $$$AssertNotEquals($CLASSMETHOD(util, "WindowProblem", old, now, s), "", "refused: 25 hours over a limit of 24")
    Do $$$AssertNotEquals($CLASSMETHOD(util, "WindowProblem", hour, soon, s), "", "refused: it ends in the future, so the count is not final")
    Do $$$AssertNotEquals($CLASSMETHOD(util, "WindowProblem", "yesterday", now, s), "", "refused: not a time")
    Do $$$AssertNotEquals($CLASSMETHOD(util, "WindowProblem", "2026-13-45T99:00:00Z", now, s), "", "refused: no such date")
    Do $$$AssertNotEquals($CLASSMETHOD(util, "WindowProblem", hour _ "' OR 1=1 --", now, s), "", "refused: SQL text")
}

/// The link rule, on plain data: a case is tied to a delivery only as far as the record establishes it.
Method TestTheLinkRule()
{
    Set util = "Shutter.Util.FailureCensus"
    Set origins = {"100": "7", "101": "7", "200": "8", "300": ""}
    Set cands = [{"origin": "100", "caseId": "C-1"}]
    Set r = $CLASSMETHOD(util, "Link", "101", "7", 1, cands, origins)
    Do $$$AssertEquals(r.quality _ "|" _ r.code, "exact|only_delivery_in_session", "the session's one message to the receiver: exact")
    Do $$$AssertEquals(r.cases.%Get(0), "C-1", "with its case")
    Set r = $CLASSMETHOD(util, "Link", "101", "7", 2, cands, origins)
    Do $$$AssertEquals(r.quality _ "|" _ r.code, "ambiguous|several_deliveries_in_session", "two different messages to the receiver in the session: ambiguous, not guessed")
    Do $$$AssertEquals(r.cases.%Get(0), "C-1", "and it still names the candidate")
    Set r = $CLASSMETHOD(util, "Link", "100", "7", 2, cands, origins)
    Do $$$AssertEquals(r.quality _ "|" _ r.code, "exact|origin_is_this_delivery", "a case that names this very delivery is exact, however many others the session has")
    Set r = $CLASSMETHOD(util, "Link", "200", "8", 1, cands, origins)
    Do $$$AssertEquals(r.quality _ "|" _ r.code, "none|no_case", "another session: no link")
    Do $$$AssertEquals(r.cases.%Size(), 0, "and no case")
    Set r = $CLASSMETHOD(util, "Link", "102", "7", 1, [{"origin": "100", "caseId": "C-1"}, {"origin": "101", "caseId": "C-2"}], origins)
    Do $$$AssertEquals(r.cases.%Size(), 2, "two cases for one delivery are both named")
    Set r = $CLASSMETHOD(util, "Link", "101", "7", 1, [{"origin": "300", "caseId": "C-3"}], origins)
    Do $$$AssertEquals(r.quality, "none", "an origin that is gone ties to nothing")
}

/// The fixture: ten deliveries, four failures, two exactly linked, one never forwarded, one ambiguous; a real run.
Method TestTheFixtureGivesItsExactCategories()
{
    Set item = ..Fresh(), other = item _ " Other"
    Set from = ##class(Shutter.Util.Time).FromNow(-2)
    // Six that completed; one shares its session with the ambiguous failure.
    For i = 1:1:5 { Do ..Header(item, ..Session(), 9, ..Body("C" _ i)) }
    // Exact: the session's only delivery, the case naming the session's first header.
    Set s1 = ..Session(), first1 = ..Header("UT Router", s1, 9, ..Body("E1")), f1 = ..Header(item, s1, 8, ..Body("E1B"), , 1)
    Set c1 = ..Case(item, first1, "FC1" _ s1)
    // Exact: the case names the delivery itself.
    Set s2 = ..Session(), f2 = ..Header(item, s2, 5, ..Body("E2"), , 1)
    Set c2 = ..Case(item, f2, "FC2" _ s2)
    // Never forwarded.
    Set s3 = ..Session(), f3 = ..Header(item, s3, 8, ..Body("N1"), , 1)
    // Ambiguous: two different messages to the item in one session, one failed, the case naming the session's first header.
    Set s4 = ..Session(), first4 = ..Header("UT Router", s4, 9, ..Body("A0")), ok4 = ..Header(item, s4, 9, ..Body("A1")), f4 = ..Header(item, s4, 8, ..Body("A2"), , 1)
    Set c4 = ..Case(item, first4, "FC4" _ s4)
    // The same control id at another receiver: its failure and case do not touch this receiver's count.
    Set s5 = ..Session(), o1 = ..Header(other, s5, 8, ..Body("N1"), , 1)
    Set c5 = ..Case(other, o1, "FC5" _ s5)
    Set before = ..Counts()
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, ##class(Shutter.Util.Time).FromNow(2), "ut", ..Settings(), .run)
    If '$$$AssertStatusOK(sc, "the run") Quit
    Set t = ##class(%DynamicObject).%FromJSON(run.TotalsJson)
    Do $$$AssertEquals(t.deliveries, 10, "ten deliveries")
    Do $$$AssertEquals(t.completed, 6, "six completed, outside the denominator")
    Do $$$AssertEquals(t.eligible, 4, "four engine-visible failures")
    Do $$$AssertEquals(t.exact, 2, "two exactly linked")
    Do $$$AssertEquals(t.none, 1, "one with no linked case")
    Do $$$AssertEquals(t.ambiguous, 1, "one ambiguous")
    Do $$$AssertEquals(t.excluded, 0, "none excluded")
    Do $$$AssertEquals(t.unassessable, 0, "none unassessable")
    Do $$$AssertEquals(..LinkOf(run, f1), "exact|" _ c1, "the session's only delivery")
    Do $$$AssertEquals(..LinkOf(run, f2), "exact|" _ c2, "the delivery the case names")
    Do $$$AssertEquals(..LinkOf(run, f3), "none|", "the unforwarded failure, in spite of the same control id at another receiver")
    Do $$$AssertEquals(..LinkOf(run, f4), "ambiguous|" _ c4, "the two-message session")
    Do $$$AssertEquals(..LinkOf(run, ok4), "", "a completed delivery has no row")
    Do $$$AssertEquals(..Counts(), before, "the run opened, closed and changed no case, and wrote no header")
    Set text = ##class(Shutter.Util.FailureCensus).Report(run).%ToJSON()
    Do $$$AssertTrue(text '[ "SECRETNAME", "no message content in the report")
    Do $$$AssertTrue(text '[ "MRN", "nor the patient's number")
    Do $$$AssertEquals(##class(Shutter.Util.FailureCensus).Report(run).items.%Get(0).family, "ADT", "the family, not the content")
    Do $$$AssertEquals(##class(Shutter.Util.FailureCensus).Report(run).items.%Get(0).%GetTypeOf("deliveryHeaderId"), "string", "a header id is text in the report")
    Set stream = ##class(Shutter.Util.FailureCensus).Csv(run)
    Set csv = stream.Read(1000000)
    Do $$$AssertTrue(csv '[ "SECRETNAME", "no message content in the CSV")
    Do $$$AssertEquals($LENGTH(csv, $CHAR(13, 10)) - 1, 6, "the header, the run's row and four rows")
    Do $$$AssertTrue($PIECE(csv, $CHAR(13, 10), 1) = ##class(Shutter.Util.FailureCensus).#CSVCOLUMNS, "the columns")
}

/// Two failures that went to one open case: both exact, one case, through the intake trail in Shutter's own messages.
Method TestAFurtherFailureOnOneCaseIsManyToOne()
{
    Set util = "Shutter.Util.FailureCensus"
    Set data = {"readable": true, "error": "", "scanned": 2, "truncated": false, "completed": 0, "notFinished": 0, "missingIds": 0, "reachesBack": false,
        "failures": [{"id": "11", "session": "5", "status": 8, "isError": true, "time": "2026-11-06 01:00:00.000", "bodyClass": "EnsLib.HL7.Message", "bodyPresent": true, "family": "ADT", "hl7InSession": true, "toTarget": 1, "resendOf": ""},
                     {"id": "12", "session": "6", "status": 8, "isError": true, "time": "2026-11-06 01:00:01.000", "bodyClass": "EnsLib.HL7.Message", "bodyPresent": true, "family": "ADT", "hl7InSession": true, "toTarget": 1, "resendOf": ""}],
        "origins": {"11": "5", "12": "6"}}
    Set cands = [{"origin": "11", "caseId": "C-9", "inWindow": true}, {"origin": "12", "caseId": "C-9", "inWindow": true}]
    Set out = $CLASSMETHOD(util, "Compare", data, cands, ..Settings(), 0)
    Do $$$AssertEquals(out.totals.exact, 2, "two failures are exactly linked")
    Do $$$AssertEquals(out.totals.distinctCases, 1, "to one case, counted once")
    Do $$$AssertEquals(out.completeness, "complete", "and nothing is missing")
}

/// No answer from the source is unknown: no total reads zero, and none reads as covered.
Method TestAnUnreadableSourceIsUnknownNotZero()
{
    For ns = "NOSUCHNAMESPACE", "%SYS" {
        Set sc = ##class(Shutter.Util.FailureCensus).RunScope(..#ITEM, ns, ..#ITEM, ##class(Shutter.Util.Time).FromNow(-60), ##class(Shutter.Util.Time).NowUTC(), "ut", ..Settings(), .run)
        If '$$$AssertStatusOK(sc, "the run ends with its answer, " _ ns) Continue
        Do $$$AssertEquals(run.Completeness, "unknown", ns _ ": unknown")
        Do $$$AssertEquals(run.SourceRead, "unavailable", ns _ ": the source could not be read")
        Do $$$AssertNotEquals(run.SourceError, "", ns _ ": and it says why")
        Set r = ##class(Shutter.Util.FailureCensus).Report(run)
        Do $$$AssertEquals(r.totals.%GetTypeOf("eligible"), "null", ns _ ": failures are null, not 0")
        Do $$$AssertEquals(r.totals.%GetTypeOf("none"), "null", ns _ ": and so is no linked case")
        Do $$$AssertEquals(r.totals.%GetTypeOf("deliveries"), "null", ns _ ": and the deliveries")
        Set csv = ##class(Shutter.Util.FailureCensus).Csv(run).Read(100000)
        Do $$$AssertTrue($PIECE(csv, $CHAR(13, 10), 2) [ "unknown", ns _ ": the CSV says unknown on its run row")
    }
}

/// A cap hit is an incomplete census, however good the part read looks.
Method TestACapHitIsIncomplete()
{
    Set item = ..Fresh(), from = ##class(Shutter.Util.Time).FromNow(-2)
    For i = 1:1:4 { Do ..Header(item, ..Session(), 9, ..Body("K" _ i)) }
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, ##class(Shutter.Util.Time).FromNow(2), "ut", ..Settings(3), .run)
    If '$$$AssertStatusOK(sc, "the run") Quit
    Do $$$AssertEquals(run.Completeness, "incomplete", "incomplete")
    Do $$$AssertEquals(run.Scanned, 3, "it stopped at the cap")
    Do $$$AssertTrue(run.ReasonsJson [ "header_cap_hit", "and says so: " _ run.ReasonsJson)
    Do $$$AssertEquals(##class(Shutter.Util.FailureCensus).Report(run).complete, 0, "the report never says complete")
    // On plain data: no failure seen and a cap hit is still not complete.
    Set data = {"readable": true, "error": "", "scanned": 3, "truncated": true, "completed": 3, "notFinished": 0, "missingIds": 0, "reachesBack": false, "failures": [], "origins": {}}
    Do $$$AssertEquals(##class(Shutter.Util.FailureCensus).Compare(data, [], ..Settings(3), 0).completeness, "incomplete", "no failures in the part read proves nothing")
}

/// A header deleted from the store is an evidence gap, and so is a case whose origin is gone.
Method TestAPurgedHeaderIsAnEvidenceGap()
{
    Set item = ..Fresh(), from = ##class(Shutter.Util.Time).FromNow(-2), to = ##class(Shutter.Util.Time).FromNow(2)
    Set s = ..Session(), a = ..Header(item, s, 8, ..Body("P1"), , 1), b = ..Header(item, ..Session(), 8, ..Body("P2"), , 1), c = ..Header(item, ..Session(), 9, ..Body("P3"))
    Set caseB = ..Case(item, b, "FCP" _ s)
    Do ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, to, "ut", ..Settings(), .before)
    Do ##class(Ens.MessageHeader).%DeleteId(b)
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, to, "ut", ..Settings(), .after)
    If '$$$AssertStatusOK(sc, "the run") Quit
    Set t0 = ##class(%DynamicObject).%FromJSON(before.TotalsJson), t1 = ##class(%DynamicObject).%FromJSON(after.TotalsJson)
    Do $$$AssertEquals(t1.missingIds, t0.missingIds + 1, "the missing header is counted")
    Do $$$AssertEquals(after.Completeness, "incomplete", "so the census is incomplete")
    Do $$$AssertTrue(after.ReasonsJson [ "header_ids_missing", "for that reason: " _ after.ReasonsJson)
    Do $$$AssertTrue(after.ReasonsJson [ "case_origin_purged", "and for the case: " _ after.ReasonsJson)
    Set row = ..RowOfCase(after, caseB)
    Do $$$AssertEquals(row, "unknown|none|case_origin_purged", "the case's row says the evidence is gone")
    // A window reaching back past what the store keeps.
    Set data = {"readable": true, "error": "", "scanned": 0, "truncated": false, "completed": 0, "notFinished": 0, "missingIds": 0, "reachesBack": true, "failures": [], "origins": {}}
    Do $$$AssertEquals(##class(Shutter.Util.FailureCensus).Compare(data, [], ..Settings(), 0).completeness, "incomplete", "no headers in a window older than the store is not zero failures")
}

/// What a failure is, and what it is not: the completed transport answer stays outside; an error flag on a completed header
/// is inside; a failure with no HL7 in its session is excluded, since the intake takes HL7 only; a very new one with no case
/// may still be on its way; a body that is gone is unassessable.
Method TestWhatCountsAndWhatDoesNot()
{
    Set item = ..Fresh(), from = ##class(Shutter.Util.Time).FromNow(-2)
    Set comp = ..Header(item, ..Session(), 9, ..Body("W1"))
    Set flagged = ..Header(item, ..Session(), 9, ..Body("W2"), , 1)
    Set sus = ..Header(item, ..Session(), 5, ..Body("W3"))
    Set queued = ..Header(item, ..Session(), 2, ..Body("W4"))
    Set plain = ..Header(item, ..Session(), 8, "1", "Ens.StringRequest", 1)
    Set gone = ..Header(item, ..Session(), 8, "999999999", , 1)
    Set resent = ..Header(item, ..Session(), 8, ..Body("W5"), , 1, "Resent " _ sus)
    Set response = ..Header(item, ..Session(), 8, ..Body("W6"), , 1, "", 2)
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, ##class(Shutter.Util.Time).FromNow(2), "ut", ..Settings(), .run)
    If '$$$AssertStatusOK(sc, "the run") Quit
    Do $$$AssertEquals(..LinkOf(run, comp), "", "completed: no row")
    Do $$$AssertEquals(..LinkOf(run, queued), "", "queued: no row")
    Do $$$AssertEquals(..LinkOf(run, response), "", "a response is not a delivery")
    Do $$$AssertEquals(..LinkOf(run, flagged), "none|", "completed with the error flag: a failure")
    Do $$$AssertEquals(..LinkOf(run, sus), "none|", "suspended: a failure")
    Do $$$AssertEquals(..EligibilityOf(run, plain), "excluded|no_hl7_in_session", "no HL7 in the session: excluded")
    Do $$$AssertEquals(..EligibilityOf(run, gone), "unknown|body_missing", "the body is gone: unassessable")
    Set row = ##class(Shutter.Store.CensusItem).Of(run, resent)
    Do $$$AssertEquals(row.ResendOf, sus, "the engine's own record of a resend")
    Set t = ##class(%DynamicObject).%FromJSON(run.TotalsJson)
    Do $$$AssertEquals(t.completed, 1, "completed counted")
    Do $$$AssertEquals(t.notFinished, 1, "unfinished counted apart")
    Do $$$AssertEquals(t.excluded, 1, "excluded counted")
    // Settling: a failure younger than the setting, with no case yet.
    Set s = ..Settings(), s."settle_seconds" = 3600
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, ##class(Shutter.Util.Time).FromNow(2), "ut", s, .young)
    Do $$$AssertEquals(..EligibilityOf(young, sus), "unknown|settling", "too new to say it has no case")
    Do $$$AssertEquals(young.Completeness, "incomplete", "so the census is not complete yet")
}

Method TestTheScopeIsOnlyWhatIsRegistered()
{
    Set util = "Shutter.Util.FailureCensus"
    Merge keep = ^Shutter.Config("onboard")
    Kill ^Shutter.Config("onboard")
    Set ^Shutter.Config("onboard", "UTWARD", "receivers", "Lab Out") = "UTWARD Lab Out"
    Set ^Shutter.Config("onboard", $NAMESPACE, "receivers", "Own Out") = "Own Out"
    Set found = $CLASSMETHOD(util, "ScopeOf", "UTWARD Lab Out", .ns, .item)
    Do $$$AssertEquals(found _ "|" _ ns _ "|" _ item, "1|UTWARD|Lab Out", "the reported name finds the namespace and the item, past the prefix")
    Do $$$AssertEquals($CLASSMETHOD(util, "ScopeOf", "Lab Out", .ns, .item), 0, "the bare item is not what was registered")
    Do $$$AssertEquals($CLASSMETHOD(util, "ScopeOf", "Own Out", .ns, .item), 0, "Shutter's own namespace is not a watched one")
    Do $$$AssertEquals($CLASSMETHOD(util, "ScopeOf", "' OR 1=1 --", .ns, .item), 0, "nor is free text")
    Set offered = "", iter = $CLASSMETHOD(util, "Scopes").%GetIterator()
    While iter.%GetNext(.i, .one) { Set offered = offered _ "|" _ one.receiver }
    Do $$$AssertTrue(offered [ "|UTWARD Lab Out", "it is offered")
    Do $$$AssertTrue(offered '[ "Own Out", "and Shutter's own is not")
    Kill ^Shutter.Config("onboard")
    Merge ^Shutter.Config("onboard") = keep
}

Method TestTheCsvCannotRunInASpreadsheet()
{
    Set util = "Shutter.Util.FailureCensus"
    Do $$$AssertEquals($CLASSMETHOD(util, "Cell", "plain"), "plain", "plain text")
    Do $$$AssertEquals($CLASSMETHOD(util, "Cell", "a,b"), """a,b""", "a comma is quoted")
    Do $$$AssertEquals($CLASSMETHOD(util, "Cell", "say ""hi"""), """say """"hi""""""", "a quote is doubled")
    For bad = "=1+1", "+1", "-1", "@x" {
        Do $$$AssertEquals($EXTRACT($CLASSMETHOD(util, "Cell", bad), 1), "'", "a formula is defused: " _ bad)
    }
}

Method TestOldRunsGo()
{
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(..#ITEM, "NOSUCHNAMESPACE", ..#ITEM, ##class(Shutter.Util.Time).FromNow(-60), ##class(Shutter.Util.Time).NowUTC(), "ut", ..Settings(), .old)
    Set id = old.RunId, old.StartedAt = ##class(Shutter.Util.Time).FromNow(-40 * 86400)
    Do old.%Save()
    Do $$$AssertEquals(##class(Shutter.Store.CensusRun).PurgeOlder(30) >= 1, 1, "a run past the retention goes")
    Do $$$AssertNotTrue($ISOBJECT(##class(Shutter.Store.CensusRun).ByRunId(id)), "and is gone")
}

/// ---- The census by itself (CONTRACTS 21.8). The clock is an argument, so nothing here waits. ----

/// The settings of a site that runs it every hour, with the router part on.
Method Hourly(settle As %Integer = 0, maxHeaders As %Integer = 10000) As %DynamicObject
{
    Set s = ..Settings(maxHeaders)
    Do s.%Set("schedule_hours", 1, "number"), s.%Set("settle_seconds", settle, "number"), s.%Set("routers", 1, "boolean")
    Quit s
}

/// This namespace stands in for a watched one, with the item as its receiver.
Method ScopeHere(item As %String) As %DynamicArray
{
    Quit [{"receiver": (item), "namespace": ($NAMESPACE), "item": (item)}]
}

/// An ISO UTC time moved by so many seconds.
Method Shifted(iso As %String, seconds As %Integer) As %String
{
    Quit $PIECE(##class(Shutter.Util.Time).PlusMillis(iso, seconds * 1000), ".", 1) _ "Z"
}

/// What the item Failure Census is sent for one part of a plan.
Method Asked(one As %DynamicObject) As Ens.Request
{
    Set m = $CLASSMETHOD("Shutter.Msg.ScheduledCensus", "%New")
    Set m.Receiver = one.receiver, m.Namespace = one.namespace, m.Item = one.item, m.FromUTC = one.from, m.ToUTC = one.to
    Quit m
}

/// One round on the schedule for the item: what is due is planned and run, as Group Watch and the item Failure Census do it. The
/// first window is the hour that ended a minute and ten seconds ago; later says how many hours after that. Returns how many
/// runs there were.
Method RunNow(item As %String, settings As %DynamicObject = "", later As %Integer = 0) As %Integer
{
    Set util = "Shutter.Util.CensusSchedule", n = 0
    If '$ISOBJECT(settings) Set settings = ..Hourly()
    Set now = ##class(Shutter.Util.Time).FromNow((later * 3600) - 60)
    If later = 0 {
        Kill ^Shutter.Group("mark", "census-ns", $NAMESPACE)
        Set (^Shutter.Group("mark", "census", item), ^Shutter.Group("mark", "census-ns", $NAMESPACE)) = ..Shifted(now, -(settings."settle_seconds" + 3610))
    }
    Set iter = $CLASSMETHOD(util, "Plan", ..ScopeHere(item), now, settings).%GetIterator()
    While iter.%GetNext(.i, .one) {
        Do $$$AssertStatusOK($CLASSMETHOD(util, "RunOne", ..Asked(one), now, settings), "the run for " _ $SELECT(one.receiver = "": one.namespace, 1: one.receiver))
        Set n = n + 1
    }
    Quit n
}

/// The open no_case group's messages still open, by header, comma-separated; "none" when there is no open group.
Method InGroup(name As %String, router As %Boolean = 0) As %String
{
    Set g = ##class(Shutter.Store.Group).Active("no_case", name, $SELECT(router: "router:" _ $NAMESPACE, 1: ""))
    If '$ISOBJECT(g) Quit "none"
    Set out = "", id = g.%Id()
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT HeaderId FROM Shutter_Store.GroupMember WHERE GroupId = ? AND State = 'open' ORDER BY ID", id)
    While rs.%Next() { Set out = out _ $SELECT(out = "": "", 1: ",") _ rs.%Get("HeaderId") }
    Quit out
}

/// Due on time and not before, from where the last run ended to now less settle_seconds and ten seconds.
Method TestARunIsDueWhenItsWindowHasSettled()
{
    Set util = "Shutter.Util.CensusSchedule", s = ..Hourly(120)
    Set d = $CLASSMETHOD(util, "Due", "", "2026-11-06T09:00:00Z", s)
    Do $$$AssertEquals(d.due _ "|" _ d.readTo, "0|2026-11-06T08:57:50Z", "switched on: it reads from here on, 130 seconds back")
    Set d = $CLASSMETHOD(util, "Due", "2026-11-06T08:57:50Z", "2026-11-06T09:59:59Z", s)
    Do $$$AssertEquals(d.due, 0, "a second early: not due")
    Set d = $CLASSMETHOD(util, "Due", "2026-11-06T08:57:50Z", "2026-11-06T10:00:00Z", s)
    Do $$$AssertEquals(d.due _ "|" _ d.from _ "|" _ d.to, "1|2026-11-06T08:57:50Z|2026-11-06T09:57:50Z", "an hour on: due, up to now less 120 and 10 seconds")
    Set d = $CLASSMETHOD(util, "Due", "2026-11-06T12:00:00Z", "2026-11-06T10:00:00Z", s)
    Do $$$AssertEquals(d.due _ "|" _ d.readTo, "0|2026-11-06T09:57:50Z", "a clock that was set back: it reads from here again, and does not wait for the old time to come round")
}

/// After a stop, one window at a time, none skipped and none read twice; over seven days back it leaves the rest out and says so.
Method TestAfterAStopItCatchesUpOneWindowAtATime()
{
    Set util = "Shutter.Util.CensusSchedule", s = ..Hourly(120)
    Kill ^Shutter.Group("mark", "census-ns", $NAMESPACE)
    Set readTo = "2026-11-06T08:57:50Z", now = "2026-11-06T12:05:00Z", seen = ""
    For i = 1:1:10 {
        Set d = $CLASSMETHOD(util, "Due", readTo, now, s)
        Quit:'d.due
        Set seen = seen _ $SELECT(seen = "": "", 1: ",") _ $EXTRACT(d.from, 12, 16) _ "-" _ $EXTRACT(d.to, 12, 16), readTo = d.to
        Do $$$AssertEquals(d.%GetTypeOf("leftOut"), "null", "nothing left out")
    }
    Do $$$AssertEquals(seen, "08:57-09:57,09:57-10:57,10:57-11:57", "a stop of three windows: three runs, end to end")
    // Eight days.
    Set readTo = "2026-11-06T00:00:00Z", now = "2026-11-14T00:02:10Z", runs = 0, left = 0
    For i = 1:1:500 {
        Set d = $CLASSMETHOD(util, "Due", readTo, now, s)
        Quit:'d.due
        If d.%GetTypeOf("leftOut") = "object" {
            Set left = left + 1
            Do $$$AssertEquals(d.leftOut.from _ "|" _ d.leftOut.to, "2026-11-06T00:00:00Z|2026-11-07T00:00:00Z", "the day before the last seven is left out, and named")
            Do $$$AssertEquals(d.from, d.leftOut.to, "and the first window starts where that ends")
        } Else {
            Do:d.from'=readTo $$$AssertEquals(d.from, readTo, "each window starts where the last one ended")
        }
        Set runs = runs + 1, readTo = d.to
    }
    Do $$$AssertEquals(runs _ "|" _ left _ "|" _ readTo, "168|1|2026-11-14T00:00:00Z", "seven days of hours, one left-out span, up to now less the settle time")
    // It is marked, said once in the event log, and the Doctor has it.
    Set item = ..Fresh(), ^Shutter.Group("mark", "census", item) = "2026-11-06T00:00:00Z"
    Set due = $CLASSMETHOD(util, "Plan", ..ScopeHere(item), "2026-11-14T00:02:10Z", s)
    Do $$$AssertEquals(due.%Size() _ "|" _ due.%Get(0).from, "1|2026-11-07T00:00:00Z", "the plan starts seven days back")
    Set line = $CLASSMETHOD(util, "Doctor", ..ScopeHere(item), s).receivers.%Get(0)
    Do $$$AssertEquals(line."left_out".from _ "|" _ line."left_out".to, "2026-11-06T00:00:00Z|2026-11-07T00:00:00Z", "the Doctor says what was left out")
    // Polled at any moment, with stops in between: no second is skipped, read twice, or read before it has settled.
    Set at = "2026-11-06T00:00:00Z", readTo = "", last = "", bad = 0, runs = 0
    For i = 1:1:2000 {
        Set at = ..Shifted(at, $CASE(i # 7, 0: 9000, 3: 1, : 10 + (i # 400)))
        Set d = $CLASSMETHOD(util, "Due", readTo, at, s)
        Set readTo = d.readTo
        Continue:'d.due
        Set runs = runs + 1
        If (last '= "") && (d.from '= last) Set bad = bad + 1
        If ##class(Shutter.Util.Time).SecondsBetween(d.to, at) < 130 Set bad = bad + 1
        If ##class(Shutter.Util.Time).SecondsBetween(d.from, d.to) '= 3600 Set bad = bad + 1
        Set readTo = d.to, last = d.to
    }
    Do $$$AssertEquals(bad, 0, runs _ " windows, end to end, each an hour long and settled before it was read")
    Do $$$AssertTrue(runs > 100, "over " _ runs _ " hours")
}

/// What starts: one run for the receiver and one for its namespace, once, and nothing while the schedule is off.
Method TestOnlyWhatIsDueStartsAndOnlyOnce()
{
    Set util = "Shutter.Util.CensusSchedule", item = ..Fresh(), scopes = ..ScopeHere(item), s = ..Hourly()
    Kill ^Shutter.Group("mark", "census-ns", $NAMESPACE)
    For off = ..Settings(), {"enabled": false, "schedule_hours": 1, "settle_seconds": 0, "max_headers": 10} {
        Do $$$AssertEquals($CLASSMETHOD(util, "Plan", scopes, "2026-11-06T09:00:10Z", off).%Size(), 0, "off: nothing starts, " _ off.%ToJSON())
        Do $$$AssertEquals($DATA(^Shutter.Group("mark", "census", item)), 0, "and nothing is marked")
    }
    Set p = {"failure_census": {"enabled": true, "schedule_hours": 0}}
    Do $$$AssertEquals(##class(Shutter.Util.FailureCensus).Scheduled(p), 0, "schedule_hours 0 is off, whatever enabled says")
    Do $$$AssertEquals($CLASSMETHOD(util, "Plan", scopes, "2026-11-06T09:00:10Z", s).%Size(), 0, "switched on: the first window has to pass")
    Do $$$AssertEquals($GET(^Shutter.Group("mark", "census", item)), "2026-11-06T09:00:00Z", "and starts here")
    Set due = $CLASSMETHOD(util, "Plan", scopes, "2026-11-06T10:00:10Z", s)
    Do $$$AssertEquals(due.%Size(), 2, "an hour on: the receiver's run and the namespace's")
    Do $$$AssertEquals(due.%Get(0).receiver _ "|" _ due.%Get(0).namespace _ "|" _ due.%Get(0).item _ "|" _ due.%Get(0).from _ "|" _ due.%Get(0).to, item _ "|" _ $NAMESPACE _ "|" _ item _ "|2026-11-06T09:00:00Z|2026-11-06T10:00:00Z", "with its scope and window")
    Do $$$AssertEquals(due.%Get(1).receiver _ "|" _ due.%Get(1).namespace, "|" _ $NAMESPACE, "the namespace's names no receiver")
    Do $$$AssertEquals($CLASSMETHOD(util, "Plan", scopes, "2026-11-06T10:00:20Z", s).%Size(), 0, "while they are out, no second one starts")
    Do $$$AssertEquals($CLASSMETHOD(util, "Plan", scopes, "2026-11-06T11:30:00Z", s).%Size(), 2, "a run that never ended is sent again after an hour")
}

/// A receiver the profile names only by its watch block is counted too, once, under its own name.
Method TestAReceiverWithOnlyAWatchBlockIsCounted()
{
    Set util = "Shutter.Util.FailureCensus"
    Merge keep = ^Shutter.Config("onboard")
    Kill ^Shutter.Config("onboard")
    Set ^Shutter.Config("onboard", "UTWARD", "receivers", "Lab Out") = "Lab Out"
    Set p = {"receivers": [
        {"name": "Pathology", "watch": {"namespace": "utsite", "item": "Path Out"}},
        {"name": "The same lab", "watch": {"namespace": "UTWARD", "item": "Lab Out"}},
        {"name": "Our own", "watch": {"namespace": ($NAMESPACE), "item": "Own Out"}},
        {"name": "Named", "namespace": "UTSITE", "item": "Named Out", "watch": {"namespace": "UTSITE", "item": "Another Out"}},
        {"name": "Neither"}]}
    Set got = "", iter = $CLASSMETHOD(util, "Scopes", p).%GetIterator()
    While iter.%GetNext(.i, .one) { Set got = got _ one.receiver _ "/" _ one.namespace _ "/" _ one.item _ ";" }
    Do $$$AssertEquals(got, "Lab Out/UTWARD/Lab Out;Named/UTSITE/Named Out;Pathology/UTSITE/Path Out;", "the onboarded one, the named one, the watched one; no item twice, and never Shutter's own namespace")
    Kill ^Shutter.Config("onboard")
    Merge ^Shutter.Config("onboard") = keep
}

/// What has no case is in its receiver's group; what has one is not. One that gets its case later leaves the group: by the case's own
/// origin, and by a case that names the session's first header.
Method TestAFailureWithNoCaseIsInItsReceiversGroup()
{
    Set util = "Shutter.Util.CensusSchedule", item = ..Fresh()
    Set with = ..Failed(item, ..Session(), "G1"), c = ..Case(item, with, "FG1" _ with)
    Set own = ..Failed(item, ..Session(), "G2"), s3 = ..Session()
    Set first = ..Header("UT Router", s3, 9, ..Body("G3"), , , , , 601), other = ..Failed(item, s3, "G3B")
    Set done = ..Header(item, ..Session(), 9, ..Body("G4"), , , , , 600), plain = ..Header(item, ..Session(), 8, "1", "Ens.StringRequest", 1, , , 600)
    Do $$$AssertEquals(..RunNow(item), 2, "two runs were due")
    Do $$$AssertEquals(..InGroup(item), own _ "," _ other, "the two failures with no case, not the one with a case, the completed one or the one with no HL7")
    Set g = ##class(Shutter.Store.Group).Active("no_case", item)
    If '$ISOBJECT(g) Quit
    Do $$$AssertEquals(g.Namespace _ "|" _ g.Item _ "|" _ g.OpenCount, $NAMESPACE _ "|" _ item _ "|2", "the group names the namespace and the item")
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), $NAMESPACE, own))
    Do $$$AssertEquals(m.ControlId _ "|" _ m.CaseId _ "|" _ m.At, "G2||" _ $TRANSLATE(..HeaderTime(own), " ", "T") _ "Z", "a message has its control id and the delivery's own time")
    Do $$$AssertEquals(##class(Shutter.API.Groups).Detail(g).members.items.%Get(0).%GetTypeOf("headerId"), "string", "its id is text in the answer")
    Set run = ..LastRun(item)
    Do $$$AssertEquals($ISOBJECT(run) && (run.RequestedBy = "Group Watch"), 1, "the run is kept as a report, under Group Watch's name")
    // The card says that nobody was told, until a notice about the group has gone out.
    Do $$$AssertTrue(##class(Shutter.Util.FailureCensus).GroupWords(g).%ToJSON() [ "Nobody has been told by Shutter", "the card says that nobody was told")
    Set notice = ##class(Shutter.Store.Notice).%New(), notice.Event = "no_case", notice.Subject = "group:" _ g.%Id(), notice.Receiver = item, notice.State = "raised"
    Do $$$AssertStatusOK(notice.%Save(), "a notice about the group")
    Do $$$AssertTrue(##class(Shutter.Util.FailureCensus).GroupWords(g).%ToJSON() '[ "Nobody has been told", "and stops saying it once a notice went out")
    // A case for the delivery itself.
    Do ..Case(item, own, "FG2" _ own)
    Do $$$AssertStatusOK(##class(Shutter.Store.Group).SettleAll(.closed), "the groups are compared with the cases")
    Do $$$AssertEquals(..InGroup(item), other, "a case that names the delivery takes it out")
    // A case for the session's first header.
    Set c3 = ..Case(item, first, "FG3" _ s3)
    Do $$$AssertStatusOK(##class(Shutter.Store.Group).SettleAll(.closed), "the base compares by the delivery's header alone")
    Do $$$AssertEquals(..InGroup(item), other, "so the other one stays")
    Do $$$AssertStatusOK($CLASSMETHOD(util, "Look", ##class(Shutter.Util.Time).FromNow(120)), "the census looks by its own link")
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), $NAMESPACE, other))
    Do m.%Reload()
    Do $$$AssertEquals(m.State _ "|" _ m.By _ "|" _ m.CaseId, "closed|a case opened|" _ c3, "and that case takes it out")
    Do ##class(Shutter.Store.Group).SettleAll(.closed)
    Do $$$AssertEquals(..InGroup(item), "none", "a group with nothing open closes")
}

/// A message an outage's resend has delivered, or a person has recorded as typed in, waits for nobody: it does not go in, and one that
/// is there already goes out, or somebody would send it a second time. One whose resend failed stays.
Method TestWhatTheResendLedgerSettledIsNotShownAsLeft()
{
    Set item = ..Fresh()
    For name = "sent", "there", "typed", "failed", "before", "copy" { Set h(name) = ..Failed(item, ..Session(), "D" _ $EXTRACT(name)) }
    Do ..Resent(item, h("before"), "handled_by_hand"), ..Resent(item, h("failed"), "failed", h("copy"))
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h("sent") _ "," _ h("there") _ "," _ h("typed") _ "," _ h("failed"), "one recorded as typed in before the run does not go in, nor does a copy Shutter sent itself")
    Do ..Resent(item, h("sent"), "completed"), ..Resent(item, h("there"), "closed_as_present"), ..Resent(item, h("typed"), "handled_by_hand")
    Set g = ##class(Shutter.Store.Group).Active("no_case", item)
    Do $$$AssertStatusOK(##class(Shutter.Util.CensusSchedule).Look(##class(Shutter.Util.Time).FromNow(120)), "the census looks at the ledger too")
    Do $$$AssertEquals(..InGroup(item), h("failed"), "what was delivered, was there already or was typed in goes out")
    If '$ISOBJECT(g) Quit
    Set text = ""
    For name = "sent", "there", "typed" {
        Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), $NAMESPACE, h(name)))
        Set text = text _ m.State _ " by " _ m.By _ ","
    }
    Do $$$AssertEquals(text, "closed by Shutter's resend,closed by Shutter's resend,handled_by_hand by ut person,", "and each says how")
    // A copy that failed was sent again in its turn, and that one got through: its row is under the copy.
    Do ..Resent(item, h("copy"), "completed")
    Do $$$AssertStatusOK(##class(Shutter.Util.CensusSchedule).Look(##class(Shutter.Util.Time).FromNow(240)), "the census looks again")
    Do ##class(Shutter.Store.Group).SettleAll(.closed)
    Do $$$AssertEquals(..InGroup(item), "none", "a message that got through by the copy of its copy goes out too, and the group closes")
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), "none", "and read again it opens no new one")
}

/// A message somebody sent again from the engine's own pages, and that the receiver took, waits for nobody. The engine records it: a
/// copy names the delivery (Resend, edited or not), or the delivery itself ran again (Resubmit). One whose copy failed or went to
/// another item stays, and so does one that read completed all along, whose failure only its forward told of.
Method TestOneSentAgainAndTakenIsNotLeft()
{
    Set item = ..Fresh(), s = ..Session(), early = ..Failed(item, s, "A1")
    Do ..Header(item, s, 9, ..Body("A1"), , , "Resent " _ early, , 590)
    For name = "copied", "twice", "itself", "elsewhere" { Set s(name) = ..Session(), h(name) = ..Failed(item, s(name), "A" _ name) }
    Set s("told") = ..Session(), h("told") = ..Header(item, s("told"), 9, ..Body("Atold"), , , "Resubmitted", , 609)
    Do ..Forwarded(item, s("told"), h("told"), "refused"), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h("copied") _ "," _ h("twice") _ "," _ h("itself") _ "," _ h("elsewhere") _ "," _ h("told"), "one sent again and taken before the run does not go in")
    Set g = ##class(Shutter.Store.Group).Active("no_case", item)
    Do ..Header(item, s("copied"), 9, ..Body("Aedited"), , , "Resent " _ h("copied"), , 300)
    Set second = ..Header(item, s("twice"), 8, ..Body("Atwice"), , 1, "Resent " _ h("twice"), , 300)
    Do ..Header("UT Other", s("elsewhere"), 9, ..Body("Aelsewhere"), , , "Resent " _ h("elsewhere"), , 300), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h("twice") _ "," _ h("itself") _ "," _ h("elsewhere") _ "," _ h("told") _ "," _ second, "the edited copy was taken; a copy that failed is one more, and one sent elsewhere is not taken here")
    Do ..Header(item, s("twice"), 9, ..Body("Atwice"), , , "Resent " _ second _ "," _ h("twice"), , 200)
    Set again = ##class(Ens.MessageHeader).%OpenId(h("itself")), again.Status = 9, again.IsError = 0, again.Description = "Resubmitted", again.TimeProcessed = ..Ago(200)
    Do again.%Save(), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h("elsewhere") _ "," _ h("told"), "the copy of the copy settles both, and a delivery that ran again and was taken settles itself; one that read completed all along stays")
    Do ..Header(item, s("told"), 9, ..Body("Atold"), , , "Resent " _ h("told"), , 100), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h("elsewhere"), "until a copy of it is taken")
    If '$ISOBJECT(g) Quit
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(g.%Id(), $NAMESPACE, h("copied")))
    Do $$$AssertEquals(m.State _ " by " _ m.By, "closed by a resend", "and it says how")
}

/// A row of the ledger of an outage's resends.
Method Resent(item As %String, header As %String, state As %String, copy As %String = "")
{
    Set r = ##class(Shutter.Store.ResendRecord).%New()
    Set r.RunId = item, r.Namespace = $NAMESPACE, r.Item = item, r.OriginHeaderId = header, r.NewHeaderId = copy, r.State = state
    If state = "handled_by_hand" Set r.RecordedBy = "ut person"
    Do $$$AssertStatusOK(r.%Save(), "a row of the ledger: " _ state)
}

/// The same failure in two runs is one message, also after its group was closed by a person or was full.
Method TestTheSameFailureInTwoRunsIsOneMessage()
{
    Set item = ..Fresh(), a = ..Failed(item, ..Session(), "T1")
    Do ..RunNow(item)
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), a, "read twice, there once")
    Set g = ##class(Shutter.Store.Group).Active("no_case", item)
    If '$ISOBJECT(g) Quit
    Do $$$AssertStatusOK(##class(Shutter.Store.Group).Close(g.%Id(), g.Version, "sent by hand", "ut", .moved), "a person closes it")
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), "none", "read again, it opens no new group")
    Do ..RunNow(item, , 1)
    Do $$$AssertEquals(..InGroup(item), "none", "nor does the next window")
    Set b = ..Failed(item, ..Session(), "T2"), c = ..Failed(item, ..Session(), "T3")
    Set ^Shutter.Group("maxMembers") = 1
    Do ..RunNow(item)
    Do ..RunNow(item)
    Kill ^Shutter.Group("maxMembers")
    Set g = ##class(Shutter.Store.Group).Active("no_case", item)
    Do $$$AssertEquals($SELECT($ISOBJECT(g): g.OpenCount _ "|" _ g.Overflow, 1: ""), "1|1", "past the cap it is counted once, not at every run")
}

/// A delivery that was still on its way when its window was read, or had only just failed, is looked at again: the window is by the
/// time it was sent, so no later window would hold it.
Method TestADeliveryStillOnItsWayIsLookedAtAgain()
{
    Set item = ..Fresh(), s = ..Hourly(300)
    Set waiting = ..Header(item, ..Session(), 2, ..Body("L1"), , , , , 900), late = ..Failed(item, ..Session(), "L2"), good = ..Header(item, ..Session(), 3, ..Body("L3"), , , , , 900)
    Set h = ##class(Ens.MessageHeader).%OpenId(late), h.TimeProcessed = ..Ago(200)
    Do h.%Save()
    Do ..RunNow(item, s)
    Do $$$AssertEquals(..InGroup(item), "none", "one queued, one that failed two minutes ago with a case perhaps on its way: nothing is said yet")
    Set h = ##class(Ens.MessageHeader).%OpenId(waiting), h.Status = 8, h.IsError = 1, h.TimeProcessed = ..Ago(100)
    Do h.%Save()
    Set h = ##class(Ens.MessageHeader).%OpenId(good), h.Status = 9
    Do h.%Save()
    Do ..RunNow(item, s, 1)
    Do $$$AssertEquals(..InGroup(item), waiting _ "," _ late, "an hour later both have failed with no case, and the third was delivered")
    Do ..RunNow(item, s, 2)
    Do $$$AssertEquals(..InGroup(item) _ "|" _ $DATA(^Shutter.Group("mark", "census", item, "later")), waiting _ "," _ late _ "|0", "and nothing is left to look at")
}

/// A window with more deliveries than one run may read is read in parts, each from where the one before stopped.
Method TestACutWindowGoesOnWhereItStopped()
{
    Set item = ..Fresh(), s = ..Hourly(0, 2), want = ""
    For i = 1:1:5 { Set want = want _ $SELECT(i = 1: "", 1: ",") _ ..Failed(item, ..Session(), "X" _ i) }
    Do ..RunNow(item, s)
    Do $$$AssertEquals($LENGTH(..InGroup(item), ","), 2, "two are read")
    Do $$$AssertEquals(##class(Shutter.Util.Time).SecondsBetween($GET(^Shutter.Group("mark", "census", item)), ##class(Shutter.Util.Time).NowUTC()) > 3600, 1, "and the window is not over")
    Set now = ##class(Shutter.Util.Time).FromNow(-60)
    For i = 1:1:5 {
        Set due = $CLASSMETHOD("Shutter.Util.CensusSchedule", "Plan", ..ScopeHere(item), now, s)
        Quit:due.%Size()=0
        Do $CLASSMETHOD("Shutter.Util.CensusSchedule", "RunOne", ..Asked(due.%Get(0)), now, s)
    }
    Do $$$AssertEquals(..InGroup(item), want, "the rest at once, without waiting for the next hour")
    Do $$$AssertEquals(i, 3, "in two more runs")
    Do $$$AssertTrue(..LastRun(item).ReasonsJson [ "header_cap_hit", "a part of a window never reads as the whole of it")
}

/// A forward Shutter refused, and one that ended in an error, are failures nobody was told about, though the delivery itself may read
/// Completed. A forward that Shutter took is not one.
Method TestAForwardShutterRefusedIsCounted()
{
    Set item = ..Fresh(), want = ""
    For kind = "refused", "error", "taken", "again" {
        Set s = ..Session(), first = ..Header("UT Router", s, 9, ..Body("F" _ kind), , , , , 610), delivery = ..Header(item, s, 9, ..Body("FD" _ kind), , , , , $SELECT(kind = "error": 9001, 1: 609))
        Do ..Forwarded(item, s, first, kind)
        If (kind = "refused") || (kind = "error") Set want = want _ $SELECT(want = "": "", 1: ",") _ delivery
        // Refused once, and taken the second time.
        If kind = "again" Do ..Forwarded(item, s, first, "refused"), ..Case(item, first, "FF" _ s)
    }
    Do ..RunNow(item)
    // From a site's own process, which names the delivery itself and leaves the receiver out.
    Set s = ..Session(), own = ..Header(item, s, 9, ..Body("FOWN"), , , , , 609), want = want _ "," _ own
    Do ..Forwarded("", s, own, "refused")
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), want, "the refused ones and the one that ended in an error, each by the delivery's own header")
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), want, "read twice, there once")
}

/// A message a service refused goes to the forwarder as it is. When Shutter refuses it too, it is counted under the service, as a
/// router's refusal is; one that Shutter took has its case.
Method TestAHeldMessageShutterRefusedIsCounted()
{
    Set item = ..Fresh(), service = ..Fresh()
    For refused = 1, 0 {
        Set s = ..Session(), held(refused) = ..Header("Shutter Forwarder", s, 9, ..Body("H" _ refused), , , , , 605), h = ##class(Ens.MessageHeader).%OpenId(held(refused)), h.SourceConfigName = service
        Do $$$AssertStatusOK(h.%Save(), "from the service"), ..Answered(held(refused), s, refused)
    }
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(service, 1), held(1), "the refused one, under the service")
    // Sent on again from the message viewer, and taken: the case names the new header, of the same message.
    Set again = ##class(Ens.MessageHeader).%OpenId(..Header("Shutter Forwarder", ##class(Ens.MessageHeader).%OpenId(held(1)).SessionId, 9, ##class(Ens.MessageHeader).%OpenId(held(1)).MessageBodyId)), again.SourceConfigName = service
    Do $$$AssertStatusOK(again.%Save(), "sent again"), ..Case(item, again.%Id(), "FH" _ again.%Id()), ..RunNow(item)
    Do ##class(Shutter.Store.Group).SettleAll(.closed)
    Do $$$AssertEquals(..InGroup(service, 1), "none", "and then it has its case")
    For id = held(0), held(1), again.%Id() { Set h = ##class(Ens.MessageHeader).%OpenId(id), h.SourceConfigName = "UT Census Source" Do h.%Save() }
}

/// Shutter was away, so a forward was given up, and the same delivery was tried again and taken: by the engine, which alerts at the
/// first try that fails and tries again every few seconds, or by a person. When it ended tells it from one that completed as it failed.
Method TestADeliveryTakenAfterItsForwardIsNotLeft()
{
    Set item = ..Fresh()
    For kind = "refused", "error" {
        Set s = ..Session(), h = ..Header(item, s, 9, ..Body("R" _ kind), , , $SELECT(kind = "error": "Resubmitted", 1: ""), , 610)
        Set again = ##class(Ens.MessageHeader).%OpenId(h), again.TimeProcessed = ..Ago($SELECT(kind = "error": 300, 1: 601))
        Do $$$AssertStatusOK(again.%Save(), "it ended later"), ..Forwarded(item, s, h, kind)
    }
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), "none", "the receiver took both since")
    Do ..Forwarded(item, s, h, "refused", 299), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h, "told of once more as it ended: it failed that time too")
    // Still being tried when it came in.
    Set s = ..Session(), trying = ..Header(item, s, 2, ..Body("Rtrying"), , , , , 610)
    Do ..Forwarded(item, s, trying, "refused"), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h _ "," _ trying, "one the engine still tries is in, since nobody took its alert")
    Set again = ##class(Ens.MessageHeader).%OpenId(trying), again.Status = 9, again.TimeProcessed = ..Ago(200)
    Do again.%Save(), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(item), h, "and it leaves when the receiver took it")
    Set m = ##class(Shutter.Store.GroupMember).%OpenId(##class(Shutter.Store.GroupMember).IdOf(##class(Shutter.Store.Group).Active("no_case", item).%Id(), $NAMESPACE, trying))
    Do $$$AssertEquals(m.State _ " by " _ m.By, "closed by a later try", "and it says how")
}

/// The engine's record of what was sent again is read for every receiver's group, also for an item the profile does not name, which
/// has no run of its own.
Method TestOneSentAgainAtAnItemTheProfileDoesNotName()
{
    Set item = ..Fresh(), other = ..Fresh(), s = ..Session(), h = ..Failed(other, s, "U1")
    Do ..Forwarded(other, s, h, "refused"), ..RunNow(item)
    Do $$$AssertEquals(..InGroup(other), h, "its refused forward is counted under the item")
    Do ..Header(other, s, 9, ..Body("U1"), , , "Resent " _ h, , 300), ..RunNow(item)
    Do ##class(Shutter.Store.Group).SettleAll(.closed)
    Do $$$AssertEquals(..InGroup(other), "none", "it leaves when a copy was taken, and the group closes")
}

/// A forward of the session's first header, as a process hands it over, and what came of it.
Method Forwarded(item As %String, session As %Integer, origin As %String, kind As %String, ago As %Integer = 605)
{
    Set f = ##class(Shutter.Intake.Forward).%New()
    Set f.HeaderId = origin, f.Receiver = item, f.FailureKind = "rejected", f.FailureText = "SECRETNAME"
    Do $$$AssertStatusOK(f.%Save(), "a forward")
    Set h = ..Header("Shutter Forwarder", session, $SELECT(kind = "error": 8, 1: 9), f.%Id(), "Shutter.Intake.Forward", (kind = "error"), , , ago)
    If kind = "error" {
        // It was kept and tried again for hours before it ended: the window it counts in is the one it ended in.
        Set sent = ##class(Ens.MessageHeader).%OpenId(h), sent.TimeCreated = ..Ago(9000)
        Do $$$AssertStatusOK(sent.%Save(), "sent long before")
        Quit
    }
    Do ..Answered(h, session, (kind = "refused"), ago - 1)
}

/// The forwarder's answer to one header.
Method Answered(h As %String, session As %Integer, refused As %Boolean, ago As %Integer = 604)
{
    Set r = ##class(Shutter.Intake.Forwarded).%New()
    Set r.State = ..#ITEM, r.Error = $SELECT(refused: "HTTP 400 SECRETNAME", 1: ""), r.CaseId = $SELECT(refused: "", 1: "C-UT")
    Do $$$AssertStatusOK(r.%Save(), "its answer")
    Set reply = ##class(Ens.MessageHeader).%OpenId(..Header("UT Router", session, 9, r.%Id(), "Shutter.Intake.Forwarded", , , 2, ago))
    Set reply.CorrespondingMessageId = h
    Do $$$AssertStatusOK(reply.%Save(), "for that forward")
}

/// What a router's log shows, on 2026.2 and on 2027.1: a message its validation refused is counted, under the router's name;
/// ordinary filtering leaves no row, and a router that failed leaves other words and a header in Error.
Method TestARoutersRefusalIsToldFromOrdinaryFiltering()
{
    Set router = ..Fresh(), item = ..Fresh(), want = ""
    Set refused = "ERROR <Ens>ErrGeneral: Not forwarding message 3 with message body Id=2, Doc Identifier=SECRETNAME, SessionId=3 because of validation failure: ERROR <EnsEDI>ErrMapRequired: Missing required PID element at segment 3 (PV1)"
    // An IRIS in another language has its own word for an error in front, and English after it.
    Set german = "FEHLER" _ $EXTRACT(refused, 6, *)
    For kind = "stock", "alert", "handler", "german", "quoted", "nothing", "transform", "target", "deleted" {
        Set s = ..Session(), body = ..Body("R" _ kind), failed = $LISTFIND($LISTBUILD("transform", "target", "deleted"), kind) > 0
        Set h = ..Header(router, s, $SELECT(failed: 8, 1: 9), body, , , , , 600)
        If (kind = "stock") || (kind = "handler") Do ..LogRow(router, 2, "OnError", refused, s, h)
        If kind = "alert" Do ..LogRow(router, 6, "SendAlert", refused _ " (alert request ID=1)", s, h)
        If kind = "german" Do ..LogRow(router, 2, "OnError", german, s, h)
        If kind = "quoted" Do ..LogRow(router, 2, "OnError", "Seen: " _ refused, s, h)
        If kind = "handler" Do ..Header("UT Bad Messages", s, 9, body, , , , , 599)
        If kind = "transform" Do ..LogRow(router, 2, "doOneAction", "ERROR <Ens>ErrException: <CLASS DOES NOT EXIST>doOneAction+26^EnsLib.MsgRouter.RoutingEngine.1 *Spike.NoSuchTransform", s, h)
        If kind = "target" Do ..LogRow(router, 2, "SendRequestAsyncInternal", "ERROR <Ens>ErrBusinessDispatchNameNotRegistered: Business dispatch name 'No Such Item' is not registered to run", s, h)
        If failed Do ..LogRow(router, 2, "MessageHeaderHandler", "ERROR <Ens>ErrBPTerminated: Terminating BP " _ router _ " # due to error: ERROR #5809", s, h, "Ens.Actor")
        If 'failed && (kind '= "nothing") && (kind '= "quoted") Set want = want _ $SELECT(want = "": "", 1: ",") _ h
        // Both rows for one message, and a site's own item that logs the alert's words again.
        If kind = "stock" Do ..LogRow(router, 6, "SendAlert", refused _ " (alert request ID=2)", s, h), ..LogRow(router _ " Mailer", 2, "OnMessage", refused, s, h, "Ens.BusinessOperation")
    }
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(router, 1), want, "the refused ones, each once: stock, with alerts on, with a bad-message handler, from an IRIS in German")
    Do $$$AssertEquals(..InGroup(router _ " Mailer", 1), "none", "an item that is no router has no refusals")
    Set g = ##class(Shutter.Store.Group).Active("no_case", router, "router:" _ $NAMESPACE)
    If $ISOBJECT(g) {
        Do $$$AssertEquals(g.Item _ "|" _ g.Namespace, router _ "|" _ $NAMESPACE, "the group is the router's")
        Set text = ##class(Shutter.API.Groups).Detail(g).%ToJSON()
        Do $$$AssertTrue(text '[ "SECRETNAME", "none of the log's text is kept, since it can hold what the message held")
        Do $$$AssertTrue(text [ "did not pass its validation", "and the words say what happened: " _ ##class(Shutter.API.Groups).One(g).words.%ToJSON())
    }
    // A handler that is Shutter's forwarder: the case names the header that went to it.
    Set s = ..Session(), body = ..Body("RF"), h = ..Header(router, s, 9, body, , , , , 500)
    Set sent = ##class(Ens.MessageHeader).%OpenId(..Header("Shutter Forwarder", s, 9, body, , , , , 499)), sent.SourceConfigName = router
    Do sent.%Save(), ..LogRow(router, 2, "OnError", refused, s, h)
    Do ..Case(item, sent.%Id(), "FR" _ s)
    Do ..RunNow(item)
    Do $$$AssertEquals(..InGroup(router, 1), want, "one that went on to Shutter has its case")
    Set sent.SourceConfigName = "UT Census Source"
    Do sent.%Save()
    // Off: the router is not read.
    Set quiet = ..Fresh(), s = ..Session(), h = ..Header(quiet, s, 9, ..Body("RQ"), , , , , 600), off = ..Hourly()
    Do ..LogRow(quiet, 2, "OnError", refused, s, h), off.%Set("routers", 0, "boolean")
    Do ..RunNow(item, off)
    Do $$$AssertEquals(..InGroup(quiet, 1), "none", "with routers off nothing of a router is counted")
}

/// A row of the event log, as a router writes it.
Method LogRow(config As %String, type As %Integer, method As %String, text As %String, session As %Integer, header As %String, class As %String = "EnsLib.HL7.MsgRouter.RoutingEngine")
{
    Set r = ##class(Ens.Util.Log).%New()
    Set r.ConfigName = config, r.Type = type, r.SourceClass = class, r.SourceMethod = method, r.Text = text
    Set r.SessionId = session, r.MessageId = header, r.TimeLogged = ..Ago(600)
    Do $$$AssertStatusOK(r.%Save(), "a log row of " _ config)
}

/// A source that cannot be read opens no group and moves no mark, and both the poll and the Doctor say so: never a count of 0.
Method TestAnUnreadableSourceIsSaidAndNeverZero()
{
    Set util = "Shutter.Util.CensusSchedule", item = ..Fresh(), s = ..Hourly(), now = ##class(Shutter.Util.Time).NowUTC()
    Set scopes = [{"receiver": (item), "namespace": "NOSUCHNAMESPACE", "item": (item)}], readTo = ##class(Shutter.Util.Time).FromNow(-3700)
    Set ^Shutter.Group("mark", "census", item) = readTo, ^Shutter.Group("mark", "census-ns", "NOSUCHNAMESPACE") = readTo
    Set iter = $CLASSMETHOD(util, "Plan", scopes, now, s).%GetIterator(), n = 0
    While iter.%GetNext(.i, .one) { Set n = n + 1 Do $$$AssertStatusOK($CLASSMETHOD(util, "RunOne", ..Asked(one), now, s), "a run ends with its answer") }
    Do $$$AssertEquals(n, 2, "the receiver's run and the namespace's")
    Do $$$AssertEquals(..InGroup(item), "none", "no group")
    Do $$$AssertEquals($GET(^Shutter.Group("mark", "census", item)), readTo, "the window is still to be read")
    Set said = $CLASSMETHOD(util, "Trouble", scopes)
    Do $$$AssertTrue((said [ "NOSUCHNAMESPACE") && (said [ "not zero"), "the poll says it: " _ said)
    Set d = $CLASSMETHOD(util, "Doctor", scopes, s)
    Do $$$AssertEquals(d.receivers.%Get(0).%GetTypeOf("no_case"), "null", "the Doctor gives no count: " _ d.%ToJSON())
    Do $$$AssertNotEquals(d.receivers.%Get(0).error, "", "and says why")
    Do $$$AssertEquals($CLASSMETHOD(util, "Plan", scopes, ..Shifted(now, 60), s).%Size(), 0, "a minute later it does not hammer")
    Set again = $CLASSMETHOD(util, "Plan", scopes, ..Shifted(now, 660), s)
    Do $$$AssertEquals(again.%Size(), 2, "ten minutes later it tries the same window again")
    If again.%Size() > 0 Do $$$AssertEquals(again.%Get(0).from, readTo, "from where it was")
    // Readable again: the words go, and a count that was made is a count, 0 included.
    Set here = ..Fresh(), scopes = ..ScopeHere(here)
    Do ..RunNow(here)
    Do $$$AssertEquals($CLASSMETHOD(util, "Trouble", scopes), "", "nothing to say for a source that was read")
    Set d = $CLASSMETHOD(util, "Doctor", scopes, s)
    Do $$$AssertEquals(d.receivers.%Get(0).%GetTypeOf("no_case") _ "|" _ d.receivers.%Get(0)."no_case", "number|0", "read, and none without a case")
}

/// A log shorter than the messages makes the router count incomplete, and that is said.
Method TestALogShorterThanTheMessagesIsSaid()
{
    Set util = "Shutter.Util.CensusSchedule"
    Do $$$AssertEquals($CLASSMETHOD(util, "LogShort", "2026-11-06 09:00:00.000", "2026-11-06 10:00:00.000"), 0, "the log starts before the first message of the window")
    Do $$$AssertEquals($CLASSMETHOD(util, "LogShort", "2026-11-06 11:00:00.000", "2026-11-06 10:00:00.000"), 1, "it starts after: rows are gone")
    Do $$$AssertEquals($CLASSMETHOD(util, "LogShort", "", "2026-11-06 10:00:00.000"), 1, "no log at all")
    Do $$$AssertEquals($CLASSMETHOD(util, "LogShort", "", ""), 0, "no message in the window: nothing to miss")
}

/// What a card says: what is still open, never that nobody was told when there is nothing open.
Method TestTheCardsWords()
{
    Set util = "Shutter.Util.FailureCensus", g = ##class(Shutter.Store.Group).%New()
    Set g.Kind = "no_case", g.Receiver = "Lab", g.Item = "Lab Out", g.Namespace = "SITE", g.State = "open", g.OpenCount = 1
    Do $$$AssertEquals($CLASSMETHOD(util, "GroupWords", g).%Get(0), "1 message to Lab failed and has no case in Shutter.", "one")
    Set g.OpenCount = 7, g.Overflow = 3, words = $CLASSMETHOD(util, "GroupWords", g)
    Do $$$AssertEquals(words.%Get(0) _ "|" _ words.%Get(1) _ "|" _ words.%Get(2), "10 messages to Lab failed and have no case in Shutter.|Nobody has been told by Shutter.|Find them in the Message Viewer of SITE by the header ids below.", "many, the uncounted rows among them")
    Set g.RuleId = "router:SITE", g.Receiver = "ADT Router", g.Item = "ADT Router", g.Overflow = 0, g.OpenCount = 2
    Do $$$AssertEquals($CLASSMETHOD(util, "GroupWords", g).%Get(0), "ADT Router did not send on 2 messages that did not pass its validation, and they have no case in Shutter.", "a router's")
    Set g.State = "closed", g.OpenCount = 0
    Do $$$AssertTrue($CLASSMETHOD(util, "GroupWords", g).%ToJSON() '[ "have no case", "a closed group does not say so of now")
}

/// A run a person started opens no group, whatever it finds.
Method TestAPersonsRunOpensNoGroup()
{
    Set item = ..Fresh(), from = ##class(Shutter.Util.Time).FromNow(-900)
    Do ..Failed(item, ..Session(), "P1")
    Set sc = ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, ##class(Shutter.Util.Time).NowUTC(), "ut", ..Settings(), .run)
    Do $$$AssertEquals(##class(%DynamicObject).%FromJSON(run.TotalsJson).none, 1, "it finds the failure")
    Do $$$AssertEquals(..InGroup(item), "none", "and opens no group")
}

/// The page's list has a person's runs, and of the runs on the schedule each receiver's last one, so that they don't push a
/// person's off it.
Method TestTheListKeepsAPersonsRuns()
{
    Set item = ..Fresh(), from = ##class(Shutter.Util.Time).FromNow(-900), to = ##class(Shutter.Util.Time).NowUTC(), n = 0, shown = ""
    For user = "ut", "Group Watch", "Group Watch", "ut", "Group Watch" {
        Set sc = ##class(Shutter.Util.FailureCensus).RunScope(item, $NAMESPACE, item, from, to, user, ..Settings(), .run)
        Do $$$AssertStatusOK(sc, "a run by " _ user)
        Set n = n + 1, made(run.%Id()) = n
    }
    Set ids = ##class(Shutter.Util.FailureCensus).Latest()
    For i = 1:1:$LISTLENGTH(ids) { Set shown = shown _ $GET(made($LIST(ids, i))) }
    Do $$$AssertEquals(shown, "541", "the newest first: the last one by itself, and both of the person's")
}

Method HeaderTime(id As %String) As %String
{
    Set h = ##class(Ens.MessageHeader).%OpenId(id)
    Quit $PIECE(h.TimeCreated, ".", 1)
}

/// The newest run for an item.
Method LastRun(item As %String) As Shutter.Store.CensusRun
{
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS M FROM Shutter_Store.CensusRun WHERE Item = ?", item)
    Quit $SELECT(rs.%Next() && (rs.%Get("M") '= ""): ##class(Shutter.Store.CensusRun).%OpenId(rs.%Get("M")), 1: "")
}

/// The cases' states, versions and events, and the headers: all the run may not touch.
Method Counts() As %String
{
    Set out = ""
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS N, SUM(Version) AS V FROM Shutter_Store.""Case""")
    Do rs.%Next() Set out = out _ rs.%Get("N") _ "/" _ rs.%Get("V")
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS N FROM Shutter_Store.CaseEvent")
    Do rs.%Next() Set out = out _ "/" _ rs.%Get("N")
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS N FROM Shutter_Store.ExecutionAttempt")
    Do rs.%Next() Set out = out _ "/" _ rs.%Get("N")
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS N FROM Ens.MessageHeader")
    Do rs.%Next() Set out = out _ "/" _ rs.%Get("N")
    Quit out
}

Method LinkOf(run As Shutter.Store.CensusRun, header As %String) As %String
{
    Set row = ##class(Shutter.Store.CensusItem).Of(run, header)
    If '$ISOBJECT(row) Quit ""
    Quit row.LinkQuality _ "|" _ row.CaseIds
}

Method EligibilityOf(run As Shutter.Store.CensusRun, header As %String) As %String
{
    Set row = ##class(Shutter.Store.CensusItem).Of(run, header)
    If '$ISOBJECT(row) Quit ""
    Quit row.Eligibility _ "|" _ row.Explanation
}

Method RowOfCase(run As Shutter.Store.CensusRun, caseId As %String) As %String
{
    Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Eligibility, LinkQuality, Explanation FROM Shutter_Store.CensusItem WHERE Run = ? AND CaseIds = ?", run.%Id(), caseId)
    If 'rs.%Next() Quit ""
    Quit rs.%Get("Eligibility") _ "|" _ rs.%Get("LinkQuality") _ "|" _ rs.%Get("Explanation")
}

}
