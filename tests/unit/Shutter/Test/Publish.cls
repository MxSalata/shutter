/// The publisher's answers (Shutter.Publish.Answers, the core's; Shutter.Publish.Tools hands each call to it; CONTRACTS 15): the
/// shapes, that no patient or visit number leaves by any tool for a case no agent has looked at, what stays in IRIS, and the
/// audit row per call. The %AI tool class itself is checked where the AI Hub package is.
Class Shutter.Test.Publish Extends %UnitTest.TestCase
{

Property CaseRowId As %String;

Property HeaderId As %String;

Property BodyId As %String;

Property IncidentRowId As %String;

Parameter CASEID = "UT-PUBLISH";

Parameter INCIDENTID = "UT-PUBLISH-I";

Parameter KEY = "PAS^HOSP^MRN9203^ENC-9203^transfer^2026-10-15T08:20:00Z";

Parameter MESSAGE = "MSH|^~\&|PAS|HOSP|DOWNSTREAM|HOSP|20261015082000||ADT^A02^ADT_A02|UTPB1|P|2.5.1<CR>EVN|A02|20261015082000||||20261015082000<CR>PID|1||MRN9203^^^HOSP^MR~9991001026^^^NHS^NH||OKAFOR^NGOZI||19800101|F<CR>PV1|1|I|WARD-B^BAY1^01^HOSP||||||||||||||||ENC-9203";

/// What must never leave: the hospital, NHS and visit numbers of the patient and of the merged one, the other visit and the
/// bed's occupant the texts name, and the name.
Parameter SECRETS = "MRN9203,9991001026,ENC-9203,MRN9204,ENC-9204,ENC-9299,ENC-9288,OKAFOR,Okafor";

/// A case settled by site policy: a snapshot, a plan and its gate decision, no board, no question and no token learnt.
Method OnBeforeOneTest(testname As %String) As %Status
{
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString($REPLACE(..#MESSAGE, "<CR>", $CHAR(13)), .sc)
    Quit:$$$ISERR(sc) sc
    Do msg.PokeDocType("2.5.1:ADT_A02")
    Set sc = msg.%Save()
    Quit:$$$ISERR(sc) sc
    Set ..BodyId = msg.%Id()
    Set h = ##class(Ens.MessageHeader).%New()
    Set h.MessageBodyClassName = "EnsLib.HL7.Message", h.MessageBodyId = msg.%Id()
    Set sc = h.%Save()
    Quit:$$$ISERR(sc) sc
    Set ..HeaderId = h.%Id()
    Set c = ##class(Shutter.Store.Case).%New()
    Set c.CaseId = ..#CASEID, c.OperationKey = ..#KEY, c.Event = "transfer", c.EncounterId = "ENC-9203", c.State = "resolved", c.Mode = "policy"
    Set c.PatientId = "MRN9203", c.PatientIdAuthority = "HOSP", c.PriorPatientId = "MRN9204", c.PriorEncounterId = "ENC-9204"
    Set c.FailureKind = "rejected", c.SourceHeaderId = h.%Id(), c.Receiver = "Bed Manager"
    Set c.Headline = "The transfer for encounter ENC-9203 was not delivered; MRN9204 is merged into MRN9203"
    Set c.FailureText = "422 for OKAFOR, NGOZI (mrn9203)", c.Outcome = "Committed and current for ENC-9203"
    Set sc = c.%Save()
    Quit:$$$ISERR(sc) sc
    Set ..CaseRowId = c.%Id()
    Set s = ##class(Shutter.Store.Snapshot).Begin(c)
    Set sc = s.Seal({"case_id": (..#CASEID), "operation": {"operation_key": (..#KEY), "encounter_id": "ENC-9203", "patient_id": "MRN9203"}})
    Quit:$$$ISERR(sc) sc
    Set plan = {"disposition": "resend", "summary": "Resend the transfer of ENC-9203", "why": "MRN9203 was refused", "action": {"type": "resend", "operation_key": (..#KEY), "expected_version": 3}, "preconditions": [], "evidence_refs": ["ward_state", (..#KEY)]}
    Set sc = ##class(Shutter.Store.Plan).Create(c, s, plan, "policy", .p)
    Quit:$$$ISERR(sc) sc
    Set checks = [{"check": "identity", "result": "pass", "reason_code": "IDENTITY_MATCHES", "detail": "The receiver's encounter ENC-9203 belongs to MRN9203 (HOSP), NHS 999 100 1026"}]
    Set sc = ##class(Shutter.Store.GateDecision).Create(c, p, "proposal", "1", "pass", checks, "Passed for ENC-9203", .d)
    Quit:$$$ISERR(sc) sc
    Set c.CurrentPlan = p
    Set sc = c.%Save()
    Quit:$$$ISERR(sc) sc
    Set sc = c.SetSnapshot(s)
    Quit:$$$ISERR(sc) sc
    // Texts naming what no evidence row holds: another visit of the patient, and the bed's occupant.
    Do ##class(Shutter.Store.CaseEvent).Append(c, "note", "", "", "Another visit for patient MRN9203 (HOSP): a transfer (ADT^A02) on visit ENC-9299 timed 2026-10-15T09:00:00Z", "system", "")
    Do ##class(Shutter.Store.CaseEvent).Append(c, "note", "", "", "The bed is held by encounter ENC-9288, operation " _ ..#KEY, "system", "")
    Set inc = ##class(Shutter.Store.Incident).%New()
    Set inc.IncidentId = ..#INCIDENTID, inc.Receiver = "Bed Manager", inc.State = "closed", inc.OpenedAt = "2026-10-15T08:20:00Z"
    Set sc = inc.%Save()
    Quit:$$$ISERR(sc) sc
    Set ..IncidentRowId = inc.%Id()
    Set ch = ##class(Shutter.Store.Chain).%New()
    Set ch.Incident = inc, ch.Seq = 1, ch.State = "stopped", ch.Outcome = "Stopped at item 1 (case " _ ..#CASEID _ " blocked): " _ c.Headline
    Set item = ##class(Shutter.Store.ChainItem).%New()
    Set item.Chain = ch, item.Position = 1, item.Case = c
    Quit item.%Save()
}

Method OnAfterOneTest(testname As %String) As %Status
{
    Set iid = ..IncidentRowId
    If iid '= "" {
        &sql(DELETE FROM Shutter_Store.ChainItem WHERE Chain IN (SELECT ID FROM Shutter_Store.Chain WHERE Incident = :iid))
        &sql(DELETE FROM Shutter_Store.Chain WHERE Incident = :iid)
        &sql(DELETE FROM Shutter_Store.Incident WHERE ID = :iid)
        Set ..IncidentRowId = ""
    }
    Set id = ..CaseRowId
    If id '= "" {
        &sql(UPDATE Shutter_Store."Case" SET CurrentSnapshot = NULL, CurrentPlan = NULL WHERE ID = :id)
        &sql(DELETE FROM Shutter_Store.GateDecision WHERE "Case" = :id)
        &sql(DELETE FROM Shutter_Store.Plan WHERE "Case" = :id)
        &sql(DELETE FROM Shutter_Store.SnapshotItem WHERE Snapshot IN (SELECT ID FROM Shutter_Store.Snapshot WHERE "Case" = :id))
        &sql(DELETE FROM Shutter_Store.Snapshot WHERE "Case" = :id)
        &sql(DELETE FROM Shutter_Store.CaseToken WHERE "Case" = :id)
        &sql(DELETE FROM Shutter_Store.CaseEvent WHERE "Case" = :id)
        Kill ^Shutter.Counter("event", id), ^Shutter.Counter("snapshot", id), ^Shutter.Counter("plan", id)
        Do ##class(Shutter.Store.Case).%DeleteId(id)
        Set ..CaseRowId = ""
    }
    Do ##class(Ens.MessageHeader).%DeleteId(..HeaderId)
    Do ##class(EnsLib.HL7.Message).%DeleteId(..BodyId)
    Quit $$$OK
}

Method Tokens() As %Integer
{
    Set id = ..CaseRowId, n = 0
    &sql(SELECT COUNT(*) INTO :n FROM Shutter_Store.CaseToken WHERE "Case" = :id)
    Quit n
}

Method Forget()
{
    Set id = ..CaseRowId
    &sql(DELETE FROM Shutter_Store.CaseToken WHERE "Case" = :id)
}

Method HoldsNone(answer As %DynamicObject, tool As %String)
{
    Set text = answer.%ToJSON(), left = ""
    For i = 1:1:$LENGTH(..#SECRETS, ",") { Set one = $PIECE(..#SECRETS, ",", i) Set:text[one left = left _ $SELECT(left = "": "", 1: ", ") _ one }
    If text [ "999 100 1026" Set left = left _ ", the NHS number as it is written"
    Do $$$AssertEquals(left, "", tool _ " lets no identifier leave" _ $SELECT(left = "": "", 1: ": " _ $EXTRACT(text, 1, 1500)))
}

/// Each tool on its own, with the map empty before it: whichever a client calls first gives nothing away.
Method TestNoIdentifierLeavesForACaseNoAgentSaw()
{
    Set t = "Shutter.Publish.Answers"
    Do $$$AssertEquals(..Tokens(), 0, "the case has no token before the first call")
    Set list = $CLASSMETHOD(t, "ListCases", "resolved", "Bed Manager", 200)
    Set row = "", it = list.cases.%GetIterator()
    While it.%GetNext(, .one) { If one.caseId = ..#CASEID Set row = one }
    Do $$$AssertTrue($ISOBJECT(row), "ListCases lists the case")
    If $ISOBJECT(row) {
        Do ..HoldsNone(row, "ListCases")
        Do $$$AssertEquals(row.headline, "The transfer for encounter ENC-T1 was not delivered; PID-T1 is merged into MRN-T1", "and its headline reads, with tokens")
        For k = "patientId", "encounterId", "ward", "bed", "patientIdAuthority", "priorPatientId" { Do $$$AssertNotTrue(row.%IsDefined(k), "a case row carries no " _ k) }
    }
    Do ..Forget()
    Set one = $CLASSMETHOD(t, "GetCase", ..#CASEID)
    Do ..HoldsNone(one, "GetCase")
    Do $$$AssertTrue(one.%IsDefined("plan") && one.%IsDefined("approval") && one.%IsDefined("precedents"), "with its plan, approval and precedents (null when none)")
    Do $$$AssertEquals(one.state _ "|" _ one.receiver _ "|" _ one.outcome, "resolved|Bed Manager|Committed and current for ENC-T1", "its fixed fields are as they are")
    Do ..Forget()
    Set plan = $CLASSMETHOD(t, "GetPlan", ..#CASEID)
    Do ..HoldsNone(plan, "GetPlan")
    Do $$$AssertTrue(plan.gateDecisions.%Get(0).checks.%Get(0).detail [ "ENC-T1 belongs to MRN-T1 (HOSP)", "and the gate's words read, with tokens: " _ plan.%ToJSON())
    Do ..Forget()
    Set events = $CLASSMETHOD(t, "GetEvents", ..#CASEID, 50)
    Do ..HoldsNone(events, "GetEvents")
    Do $$$AssertTrue(events.count >= 2, "GetEvents answers the case's events")
    Do ..Forget()
    Set inc = $CLASSMETHOD(t, "GetIncident", ..#INCIDENTID)
    Do ..HoldsNone(inc, "GetIncident")
    Do $$$AssertTrue(inc.chains.%Get(0).outcome [ "Stopped at item 1", "a chain's outcome still reads: " _ inc.%ToJSON())
    Do ..Forget()
    Do ..HoldsNone($CLASSMETHOD(t, "GetPrecedents", ..#CASEID), "GetPrecedents")
    Do ..HoldsNone($CLASSMETHOD(t, "ListIncidents", "", 200), "ListIncidents")
    For tool = "GetEvidence", "GetFailure", "GetTimeline" {
        Do ..Forget()
        Set answer = $CLASSMETHOD(t, tool, ..#CASEID)
        Do ..HoldsNone(answer, tool)
        If ##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Tools.Evidence") {
            Do $$$AssertNotTrue(answer.%GetTypeOf("error") = "string", tool _ " answers, the identifiers learnt first: " _ $EXTRACT(answer.%ToJSON(), 1, 300))
        } Else {
            Do $$$AssertEquals(answer.error, "not_available", tool _ " says the core has no evidence tools")
        }
    }
}

/// A case whose message can't be read: its identifiers can't be learnt, so no text goes, and the tool says why.
Method TestWhatCannotBeMaskedStaysInIRIS()
{
    Set t = "Shutter.Publish.Answers"
    Do ##class(EnsLib.HL7.Message).%DeleteId(..BodyId)
    For tool = "GetCase", "GetPlan", "GetEvents" {
        Set answer = $CLASSMETHOD(t, tool, ..#CASEID)
        Do $$$AssertEquals(answer.error, "identifiers_not_known", tool _ " answers an error")
        Do ..HoldsNone(answer, tool)
    }
    Set it = $CLASSMETHOD(t, "ListCases", "resolved", "Bed Manager", 200).cases.%GetIterator(), row = ""
    While it.%GetNext(, .one) { If one.caseId = ..#CASEID Set row = one }
    Do $$$AssertTrue($ISOBJECT(row) && (row.headline = "") && (row.withheld '= ""), "the list keeps the row, with no headline and why")
    Do ..HoldsNone(row, "ListCases")
    Do $$$AssertTrue($CLASSMETHOD(t, "GetIncident", ..#INCIDENTID).chains.%Get(0).outcome [ "stay in IRIS", "and the chain's words stay")
}

Method TestShapesAndAudit()
{
    Set t = "Shutter.Publish.Answers", audit = "Shutter.Store.PublishCall"
    Set before = $CLASSMETHOD(audit, "CountSince", "2000-01-01T00:00:00Z")
    Set h = $CLASSMETHOD(t, "Health")
    Do $$$AssertTrue(h.%IsDefined("edition") && h.%IsDefined("casesOpen") && h.%IsDefined("publisherCallsToday"), "Health names the edition and the counts: " _ h.%ToJSON())
    Set list = $CLASSMETHOD(t, "ListCases", "", "", 3)
    Do $$$AssertTrue((list.count = list.cases.%Size()) && (list.count <= 3), "ListCases answers at most three cases: " _ list.count)
    Do $$$AssertTrue($CLASSMETHOD(t, "ListIncidents", "", 2).count <= 2, "ListIncidents answers at most two")
    Set case = ##class(Shutter.Store.Case).ByCaseId(..#CASEID)
    Set one = $CLASSMETHOD(t, "GetCase", ..#CASEID)
    Do $$$AssertEquals(one.caseId _ "|" _ one.version, case.CaseId _ "|" _ case.Version, "GetCase names the case and its version")
    // An unredacted file's reason is a person's words, which no map covers: the event says one was taken, and no more.
    Do ##class(Shutter.Store.CaseEvent).Append(case, "note", "", "", "Unredacted case bundle downloaded by ut-records; reason: UT-TYPED-WORDS; SHA-256 sha256:0", "ut-records", "bundle:unredacted")
    Set events = $CLASSMETHOD(t, "GetEvents", ..#CASEID, 5)
    Do $$$AssertTrue(events.count <= 5, "GetEvents answers at most five")
    Do $$$AssertNotTrue(events.%ToJSON() [ "UT-TYPED-WORDS", "an unredacted file's reason does not leave")
    Do $$$AssertTrue(events.%ToJSON() [ "bundle:unredacted", "and the event is still there")
    Set pre = $CLASSMETHOD(t, "GetPrecedents", ..#CASEID)
    Do $$$AssertTrue(pre.%IsDefined("summary") && pre.%IsDefined("precedents"), "GetPrecedents answers the summary and the rows")
    Do $$$AssertEquals($CLASSMETHOD(audit, "CountSince", "2000-01-01T00:00:00Z") - before, 6, "every call that found its subject wrote an audit row")
    // Unknown subjects write none.
    Do $$$AssertEquals($CLASSMETHOD(t, "GetCase", "C-NOSUCH").error, "not_found", "an unknown case is not_found")
    Do $$$AssertEquals($CLASSMETHOD(t, "GetIncident", "I-NOSUCH").error, "not_found", "and so is an unknown incident")
    Do $$$AssertEquals($CLASSMETHOD(audit, "CountSince", "2000-01-01T00:00:00Z") - before, 6, "and neither is audited")
    Set recent = $CLASSMETHOD(audit, "Recent", 1)
    Do $$$AssertTrue((recent.%Size() = 1) && (recent.%Get(0).tool '= ""), "the newest row names its tool: " _ recent.%ToJSON())
}

/// The tool class an MCP client reaches, where the AI Hub package is: each tool hands its call to the answers.
Method TestTheToolClassAnswersTheSame()
{
    Set t = "Shutter.Publish.Tools"
    If '##class(%Dictionary.CompiledClass).%ExistsId(t) {
        Do $$$AssertSkipped("Shutter.Publish.Tools is not compiled here (the core edition); its answers are tested above")
        Quit
    }
    For tool = "GetCase", "GetPlan", "GetEvents", "GetPrecedents" {
        Do ..Forget()
        Set answer = $CLASSMETHOD(t, tool, ..#CASEID)
        Do ..HoldsNone(answer, "Tools." _ tool)
        Do $$$AssertEquals(answer.%ToJSON(), $CLASSMETHOD("Shutter.Publish.Answers", tool, ..#CASEID).%ToJSON(), tool _ " hands its call on")
    }
    Do ..HoldsNone($CLASSMETHOD(t, "GetIncident", ..#INCIDENTID), "Tools.GetIncident")
    Do $$$AssertTrue($CLASSMETHOD(t, "ListCases", "", "", 3).count <= 3, "ListCases takes its limit")
}

}
