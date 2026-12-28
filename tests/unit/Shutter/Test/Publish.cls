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
        Do $$$AssertNotTrue(answer.%GetTypeOf("error") = "string", tool _ " answers, the identifiers learnt first: " _ $EXTRACT(answer.%ToJSON(), 1, 300))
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

/// The case given numbers as a site has them: a hospital number with leading zeros, a visit with a letter before it, and the
/// numbers a sender may keep in PID-2, PID-4 and PID-18, a second visit in PV1-50 and a mother's in PID-21.
Method SiteNumbers() As Shutter.Store.Case
{
    Set text = "MSH|^~\&|PAS|HOSP|DOWNSTREAM|HOSP|20261015082000||ADT^A02^ADT_A02|V00778899-1|P|2.5.1<CR>EVN|A02|20261015082000||||20261015082000<CR>PID|1|EXT55501^^^CLINIC|00412345^^^HOSP^MR~9991001026^^^NHS^NH|ALT-7731~88120|OKAFOR^NGOZI||19800101|F||||||||||600123^^^HOSP|||20551<CR>PV1|1|I|WARD-B^BAY1^01^HOSP||||||||||||||||V00778899|||||||||||||||||||||||||||||||AV4410<CR>"
    Set msg = ##class(EnsLib.HL7.Message).ImportFromString($REPLACE(text, "<CR>", $CHAR(13)), .sc)
    Do msg.PokeDocType("2.5.1:ADT_A02")
    Do $$$AssertStatusOK(msg.%Save(), "the message is saved")
    Do ##class(EnsLib.HL7.Message).%DeleteId(..BodyId)
    Set ..BodyId = msg.%Id(), h = ##class(Ens.MessageHeader).%OpenId(..HeaderId), h.MessageBodyId = msg.%Id()
    Do h.%Save()
    Set c = ##class(Shutter.Store.Case).ByCaseId(..#CASEID)
    Set c.PatientId = "00412345", c.EncounterId = "V00778899", c.OperationKey = "PAS^HOSP^00412345^V00778899^transfer^2026-10-15T08:20:00Z", c.Headline = "The transfer was not delivered"
    Do $$$AssertStatusOK(c.%Save(), "the case has the site's numbers")
    Do ..Forget()
    Quit c
}

/// What a text said to an MCP client, by the two tools that send a failure's words.
Method Sends(c As Shutter.Store.Case, text As %String) As %String
{
    Set c.FailureText = text
    Do c.%Save()
    Set got = $CLASSMETHOD("Shutter.Publish.Answers", "GetCase", ..#CASEID).failureText
    Set also = $CLASSMETHOD("Shutter.Publish.Answers", "GetFailure", ..#CASEID).failure.text
    If got '= also Do $$$AssertEquals(also, got, "GetFailure says what GetCase says")
    Quit got
}

/// Where a number starts and ends: file names, control ids, paths, URLs, JSON, XML, zeros dropped or added, groups.
Method TestEveryFormOfANumberIsHidden()
{
    Set c = ..SiteNumbers()
    For row = $LISTBUILD("cannot write 00412345_A02.hl7", "cannot write MRN-T1_A02.hl7"),
        $LISTBUILD("control id PAS-00412345-0007 rejected", "control id PAS-MRN-T1-0007 rejected"),
        $LISTBUILD("NHS-9991001026 not traced", "NHS-NHS-T1 not traced"),
        $LISTBUILD("control id V00778899-2", "control id ENC-T1-2"),
        $LISTBUILD("patient 00412345 visit V00778899", "patient MRN-T1 visit ENC-T1"),
        $LISTBUILD("D:\in\adt\00412345\V00778899.hl7", "D:\in\adt\MRN-T1\ENC-T1.hl7"),
        $LISTBUILD("/data/out/A02_00412345_20261015.hl7", "/data/out/A02_MRN-T1_20261015.hl7"),
        $LISTBUILD("GET https://pas/api/patients/00412345/visits?visit=V00778899&n=1 404", "GET https://pas/api/patients/MRN-T1/visits?visit=ENC-T1&n=1 404"),
        $LISTBUILD("GET /p?id%3D00412345%26v%3Dv00778899", "GET /p?id%3DMRN-T1%26v%3DENC-T1"),
        $LISTBUILD("{""mrn"":""00412345"",""visit"":""V00778899""}", "{""mrn"":""MRN-T1"",""visit"":""ENC-T1""}"),
        $LISTBUILD("{""mrn"":412345}", "{""mrn"":MRN-T1}"),
        $LISTBUILD("<id>00412345</id><v>V00778899</v>", "<id>MRN-T1</id><v>ENC-T1</v>"),
        $LISTBUILD("PID|1||00412345^^^HOSP^MR~9991001026^^^NHS", "PID|1||MRN-T1^^^HOSP^MR~NHS-T1^^^NHS"),
        $LISTBUILD("MRN 412345 unknown", "MRN MRN-T1 unknown"),
        $LISTBUILD("no match for 0000412345", "no match for MRN-T1"),
        $LISTBUILD("MRN00412345X closed", "MRNMRN-T1X closed"),
        $LISTBUILD("visit 778899 and V778899 and V-00778899", "visit ENC-T1 and ENC-T1 and ENC-T1"),
        $LISTBUILD("NHS 999 100 1026, 999-100-1026, nhs9991001026", "NHS NHS-T1, NHS-T1, nhsNHS-T1"),
        $LISTBUILD("hash #00412345; (00412345), 00412345.", "hash #MRN-T1; (MRN-T1), MRN-T1.") {
        Set got = ..Sends(c, $LIST(row, 1))
        Do $$$AssertEquals(got, $LIST(row, 2), $LIST(row, 1))
    }
    // Where the exact words matter less than that no number of theirs is left: hidden whole, or with what it is joined to.
    For text = "/p?id=%2000412345", "id\u002000412345", "00412345202610150820.pdf", "batch 100412345", "004-12345", "0041 2345", "other NHS number 9991001018", "NHS-9991001018", "id%209991001018",
        "external id EXT55501", "EXT-55501_1.pdf", "alternate ALT-7731", "alt7731.txt", "88120-A", "account 600123", "ACC_600123_x", "0600123", "mother 20551", "visit AV4410", "av-4410/2",
        "visit: Q12-77 closed", "patient no. 70551 merged", "MRN 70551", "patients 70551 and 70552", "patientId=""70551""", "<encounterId>70551</encounterId>", "belongs to 70551, 70552", "MRN70551 closed", "70551 is the patient", "70551 (MRN)", "the patient with MRN of 70551", "patients (70551) and (70552)", "[NHS] 999,100,1018", "patient Smith, 70551" {
        Set got = ..Sends(c, text), bare = $ZSTRIP($REPLACE($REPLACE(got, "-T1", ""), "-T2", ""), "*E", "", "0123456789")
        Set left = ""
        For core = "412345", "778899", "9991001026", "9991001018", "55501", "7731", "88120", "600123", "20551", "4410", "1277", "70551", "70552" { If bare [ core Set left = left _ core _ " " }
        Do $$$AssertEquals(left, "", text _ " : " _ got)
    }
    // And a text with none of them is left as it is.
    For text = "HTTP 422 at 2026-10-15T08:20:00Z, version 12, port 52773", "sha256:0041234500412345004123450041234500412345004123450041234500412345", "plan digest sha256:aa1234567890", "C-000012 waits on I-000003", "policy 2026-11-07.1, 70 s, header 4123", "NAME" {
        Do $$$AssertEquals(..Sends(c, text), text, "left as it is: " _ text)
    }
}

/// The three evidence tools' own answers, with the control id made of the visit's number and the receiver's words in it.
Method TestTheEvidenceToolsHideTheSame()
{
    Set c = ..SiteNumbers(), t = "Shutter.Publish.Answers"
    Set c.FailureText = "cannot write 00412345_A02.hl7 for EXT55501"
    Do c.%Save()
    Set s = ##class(Shutter.Store.Snapshot).Begin(c)
    Do s.AddItem("error", "receiver", "2026-10-15T08:20:05Z", {"text": "V00778899-2 refused, account 600123"})
    Set row = {"event": "transfer", "event_time": "2026-10-15T08:20:00Z", "operation_key": (c.OperationKey), "source_message_id": "V00778899-1", "later": true}
    Set summary = {"case_id": (..#CASEID), "operation": {"operation_key": (c.OperationKey), "encounter_id": "V00778899", "patient_id": "00412345", "source_message_id": "PAS-00412345-0007"}, "message": {"message_control_id": "V00778899-1", "visit_number": "V00778899", "message_type": "ADT^A02"}, "ward_state": {"encounter_id": "V00778899", "version": 412345, "error": "held for 00412345_7"}, "timeline": [(row)]}
    Do $$$AssertStatusOK(s.Seal(summary), "a snapshot")
    Do $$$AssertStatusOK(c.SetSnapshot(s), "is the case's")
    For tool = "GetEvidence", "GetFailure", "GetTimeline" {
        Do ..Forget()
        Set answer = $CLASSMETHOD(t, tool, ..#CASEID), text = answer.%ToJSON(), left = ""
        For core = "412345", "778899", "9991001026", "55501", "600123" { If text [ core Set left = left _ core _ " " }
        Do $$$AssertEquals(left, "", tool _ ": " _ $EXTRACT(text, 1, 1800))
        Do $$$AssertNotTrue(answer.%GetTypeOf("error") = "string", tool _ " answers")
    }
    Do $$$AssertEquals($CLASSMETHOD(t, "GetEvidence", ..#CASEID).message."message_control_id", "ENC-T1-1", "a control id made of the visit keeps its shape")
    Do $$$AssertEquals($CLASSMETHOD(t, "GetTimeline", ..#CASEID)."later_events".%Size(), 1, "and the timeline its rows")
}

/// The publisher stores only the tokens the board would have: what it alone hides is not in the map.
Method TestTheBoardsTokensStayItsOwn()
{
    Set c = ..SiteNumbers()
    Do ..Sends(c, "EXT55501 and visit 70551")
    Set map = ##class(Shutter.Store.CaseToken).Map(c), held = ""
    For i = 1:1:$LISTLENGTH(map) { Set held = held _ " " _ $LIST($LIST(map, i), 2) }
    Do $$$AssertNotTrue((held [ "55501") || (held [ "70551"), "neither is stored:" _ held)
}

/// Every way a text may write a number, made up of its parts instead of picked: what stands between the digits, the bracket or
/// quote around it, the word before it and that word's case. First the case's own numbers in groups, then other patients',
/// a new number in each form, so none is hidden because another form named it.
Method TestEveryFormOfALabelledNumberIsHidden()
{
    Set c = ..SiteNumbers(), nb = $CHAR(160)
    Set seps = $LISTBUILD("", " ", "  ", $CHAR(9), ",", ", ", ".", "-", "--", "_", "/", "\", ":", ";", "'", "|", nb, $CHAR(8239), $CHAR(8209), $CHAR(8211), $CHAR(8203), " - ", ") ", "%20", "\u00a0", "&nbsp;", "&#160;")
    Set wraps = $LISTBUILD(" #", "(#)", " (#)", "[#]", " {#}", "<#>", " ""#""", "'#'", "=#", ": #", "|#|", "_#_", "-#", "%20#", " (#", "&quot;#&quot;", nb _ "#", " #" _ nb, "...#")
    Set labels = $LISTBUILD("patient", "patients", "patient id", "patient id is", "patientId", "patient's number:", "patient_no", "MRN", "MRN no.", "NHS", "NHS number", "nhs no. is", "visit", "visit number", "visit was", "encounter", "encounterId", "encounter id:", "hospital number", "hospital no", "episode", "spell", "account", "admission", "belongs to", "PID")
    // The case's own, in groups: no label is needed.
    For own = "004 123 45", "999 100 1026", "V 007 788 99", "600 123" {
        For s = 1:1:$LISTLENGTH(seps) { For w = 1:1:$LISTLENGTH(wraps) {
            Set number = $REPLACE(own, " ", $LIST(seps, s))
            Set form = "error at" _ $REPLACE($LIST(wraps, w), "#", number) _ " here", n = $GET(n) + 1
            Set forms(n) = $LISTBUILD(form, $ZSTRIP($ZSTRIP(own, "*E", "", "0123456789"), "<", "0"))
        } }
    }
    Do ..Forms(c, .forms, "the case's own numbers")
    // Other patients': labels, their case, brackets; then each separator with each label.
    Kill forms
    Set n = 0, id = 70550
    For l = 1:1:$LISTLENGTH(labels) { For case = "", "L", "U" { For w = 1:1:$LISTLENGTH(wraps) {
        Set id = id + 7, n = n + 1, label = $LIST(labels, l)
        If case '= "" Set label = $ZCONVERT(label, case)
        Set forms(n) = $LISTBUILD("error: " _ label _ $REPLACE($LIST(wraps, w), "#", "00" _ id) _ " not found", id)
    } } }
    Do ..Forms(c, .forms, "labelled numbers")
    Kill forms
    Set n = 0, id = 310550
    For l = 1:1:$LISTLENGTH(labels) { For s = 1:1:$LISTLENGTH(seps) {
        Set id = id + 7, n = n + 1
        Set forms(n) = $LISTBUILD("error: " _ $LIST(labels, l) _ " (" _ $EXTRACT(id, 1, 3) _ $LIST(seps, s) _ $EXTRACT(id, 4, 6) _ ") not found", id)
    } }
    Do ..Forms(c, .forms, "labelled numbers in groups")
    // An NHS number's shape needs no label.
    Kill forms
    Set n = 0
    For s = 1:1:$LISTLENGTH(seps) { For w = 1:1:$LISTLENGTH(wraps) {
        Set n = n + 1, id = 4857773456 + (n * 11)
        Set forms(n) = $LISTBUILD("seen" _ $REPLACE($LIST(wraps, w), "#", $EXTRACT(id, 1, 3) _ $LIST(seps, s) _ $EXTRACT(id, 4, 6) _ $LIST(seps, s) _ $EXTRACT(id, 7, 10)) _ " in the answer", id)
    } }
    Do ..Forms(c, .forms, "NHS numbers with no label")
}

/// Puts each form in an event of the case, 400 at a time, and says which numbers GetEvents lets out: each form's own, looked
/// for in that form's text on its digits alone.
Method Forms(c As Shutter.Store.Case, ByRef forms, what As %String = "")
{
    Set id = c.%Id(), n = $ORDER(forms(""), -1), left = 0, seen = 0, some = ""
    Quit:n=""
    For from = 1:400:n {
        &sql(DELETE FROM Shutter_Store.CaseEvent WHERE "Case" = :id)
        For i = from:1:$SELECT(from + 399 > n: n, 1: from + 399) { Do ##class(Shutter.Store.CaseEvent).Append(c, "note", "", "", "n" _ i _ "~" _ $LIST(forms(i), 1), "system", "") }
        Do ..Forget()
        Set it = $CLASSMETHOD("Shutter.Publish.Answers", "GetEvents", ..#CASEID, 500).events.%GetIterator()
        While it.%GetNext(, .event) {
            Set i = +$EXTRACT($PIECE(event.text, "~"), 2, *), text = $PIECE(event.text, "~", 2, *), seen = seen + 1
            Set text = $REPLACE($REPLACE($REPLACE($REPLACE(text, "%20", ""), "\u00a0", ""), "&#160;", ""), "-T1", "")
            If $ZSTRIP(text, "*E", "", "0123456789") [ $LIST(forms(i), 2) Set left = left + 1 If left < 25 Set some = some _ " || " _ $LIST(forms(i), 1) _ " -> " _ text
        }
    }
    Do $$$AssertEquals(seen, n, what _ ": " _ n _ " forms answered")
    Do $$$AssertEquals(left, 0, what _ ": let out " _ left _ " of " _ n _ some)
}

/// What stands beside such a word and is no number of a patient's stays: a date, a status, a case's id, a count.
Method TestWordsBesideALabelStay()
{
    Set c = ..SiteNumbers()
    For text = "patient not found, HTTP 404", "visit started 2026-10-15T08:20:00Z", "visit (2026-10-15) closed", "encounter C-000012", "it names both visits (`FURTHER_MOVEMENT`, `E17`) where the profile says", "version 12 for 3 patients", "patient check failed at 08:20:15 on port 52773", "return code 500", "returns 404", "RETURN CODE 500", "burn id 500", "rapid 404", "rapids: 404", "mochi 1234", "chicken 12345", "12345 chickens", "salesperson 1234", "revisitors 1234" {
        Do $$$AssertEquals(..Sends(c, text), text, "left as it is: " _ text)
    }
}

/// The words match whole, and no form that names a number is lost by it: digits, underscores, capitals and escapes beside each.
Method TestShortLabelsMatchAsWords()
{
    Set c = ..SiteNumbers(), n = 0, id = 70550
    For label = "pid", "chi", "urn", "mrn", "nhs", "visit", "patient" { For case = "L", "U", "C" {
        Set word = $SELECT(case = "C": $ZCONVERT($EXTRACT(label), "U") _ $EXTRACT(label, 2, *), 1: $ZCONVERT(label, case))
        For form = "@#", "@_#", "_@_#", "x_@=#", "2@#", "@s #", "@-#", "@Id=#", "@_id=#", "@No.#", "%2F@%3D#", "%20@%20#", "\n@: #", "\u00a0@: #", """@"":""#""", "<@>#</@>", "/@/#", "?@=#&x=1", "source.@ #", "(@#)", "# (@)", "# is the @ id" {
            Set id = id + 7, n = n + 1, forms(n) = $LISTBUILD("error " _ $REPLACE($REPLACE(form, "@", word), "#", id) _ " here", id)
        }
    } }
    For form = "sourcePatientId=#", "hospMrn #", "HOSPMRN #", "LOCALNHS: #", "myPid=#", "theUrn #", "outpatient #", "in-patient no #", "readmission #", "PATIENTMRN #" { Set id = id + 7, n = n + 1, forms(n) = $LISTBUILD("error " _ $REPLACE(form, "#", id), id) }
    Do ..Forms(c, .forms, "words beside digits, underscores, capitals and escapes")
}

/// A long row of zeros, as a broken sender may write, costs no more than any other text of its length.
Method TestALongRowOfZerosIsQuick()
{
    Set c = ..SiteNumbers(), zeros = $TRANSLATE($JUSTIFY("", 3980), " ", "0")
    For text = zeros, $EXTRACT(zeros, 1, 3900) _ "412345 not found", $EXTRACT(zeros, 1, 3900) _ " sent for 412345", $EXTRACT(zeros, 1, 3900) _ " sent for 778899" {
        Do ##class(Shutter.Store.CaseEvent).Append(c, "note", "", "", text, "system", "")
        Set start = $ZHOROLOG
        Set got = $CLASSMETHOD("Shutter.Publish.Answers", "GetEvents", ..#CASEID, 1).events.%Get(0).text
        Do $$$AssertTrue(($ZHOROLOG - start) < 1, "under a second: " _ $FNUMBER($ZHOROLOG - start, "", 3))
        Do $$$AssertNotTrue((got [ "412345") || (got [ "778899"), "and no number of the case's in it")
    }
}

/// Nor does the text that is the worst for a number of the case: at every two of its digits an escape that may as well be those two.
Method TestTheWorstTextForANumberIsQuick()
{
    Set c = ..SiteNumbers()
    For size = 27, 49 {
        Set number = "", text = ""
        For i = 1:2:size - 1 { Set number = number _ "39", text = text _ "%39%39" }
        Set c.PatientId = number _ "1"
        Do $$$AssertStatusOK(c.%Save())
        Do ##class(Shutter.Store.CaseEvent).Append(c, "note", "", "", text _ " and then 1", "system", "")
        Set start = $ZHOROLOG, got = $CLASSMETHOD("Shutter.Publish.Answers", "GetEvents", ..#CASEID, 1).events.%Get(0).text, took = $ZHOROLOG - start
        Do $$$AssertTrue(took < 1, size _ " digits, under a second: " _ $FNUMBER(took, "", 3))
        Return:took>1
        Do $$$AssertNotTrue(got [ "39", "and what may hold the number is hidden: " _ $EXTRACT(got, 1, 60))
    }
}

/// Texts made to name numbers by the thousand end in good time too: once the time for an answer is over nobody knows all the numbers
/// they name, so nothing of the answer goes out.
Method TestTextsThatNameTooMuchStayInIRIS()
{
    Set c = ..SiteNumbers(), text = $REPLACE($JUSTIFY("", 800), " ", "mrn1,")
    For i = 1:1:3 { Do ##class(Shutter.Store.CaseEvent).Append(c, "note", "", "", text, "system", "") }
    Set start = ##class(Shutter.Util.ValueMatch).Used(), got = $CLASSMETHOD("Shutter.Publish.Answers", "GetEvents", ..#CASEID), took = ##class(Shutter.Util.ValueMatch).Used() - start
    Do $$$AssertTrue(took < 8000, "in " _ took _ " ms of the processor's time")
    Do $$$AssertEquals(got.error, "identifiers_not_known", "and the answer says why it is empty")
}

}
