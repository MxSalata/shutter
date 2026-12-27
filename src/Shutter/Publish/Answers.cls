/// What the publisher's tools answer (Shutter.Publish.Tools, which hands each call here; docs/CONTRACTS.md, section 15). It
/// is a class of the core, with nothing of the %AI package in it, so the tests of what may leave run on the core edition too.
Class Shutter.Publish.Answers Extends %RegisteredObject
{

/// The cases, newest first: id, state, event, receiver, failure kind, times, version, incident and headline. Filter by state (for example awaiting_approval, blocked, escalated, resolved) and receiver; at most limit (200 at most).
/// state: a case state to filter by, or empty for every state
/// receiver: a receiver item name to filter by, or empty for every receiver
/// limit: how many cases at most, 20 by default
ClassMethod ListCases(state As %String = "", receiver As %String = "", limit As %Integer = 20) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set out = {"cases": []}
    Set where = "", args = 0
    If state '= "" Set where = where _ " AND State = ?", args = args + 1, args(args) = state
    If receiver '= "" Set where = where _ " AND Receiver = ?", args = args + 1, args(args) = receiver
    Set n = $SELECT(+limit < 1: 20, +limit > 200: 200, 1: +limit)
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP " _ n _ " ID FROM Shutter_Store.""Case"" WHERE 1=1" _ where _ " ORDER BY ID DESC", args...)
    While rs.%Next() {
        Set case = ##class(Shutter.Store.Case).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(case)
        Do out.cases.%Push(..Masked(case, ..CaseRow(case), 1))
    }
    Set out.count = out.cases.%Size()
    Do ..Audit("ListCases", $SELECT(state '= "": state, 1: "all") _ $SELECT(receiver '= "": "@" _ receiver, 1: ""), "", start)
    Return out
}

/// One case: its public fields, its current plan (digest, disposition, summary), the approval of record, where it stands in its incident, and the precedents for its conditions at its receiver. The version lets a client see that the case changed between two reads.
/// caseId: the case identifier, for example C-000012
ClassMethod GetCase(caseId As %String) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Return ..Unknown(caseId)
    Set o = ..CaseRow(case)
    Set o.failureText = case.FailureText
    Set o.outcome = case.Outcome
    Set o.failureOutcome = case.FailureOutcome, o.failureReasonCode = case.FailureReasonCode
    If case.FailureHttpStatus '= "" Set o.failureHttpStatus = case.FailureHttpStatus
    Set o.disposition = case.Disposition, o.scenario = case.Scenario
    Set o.sourceNamespace = case.SourceNamespace, o.sourceProduction = case.SourceProduction, o.sourceRoute = case.SourceRoute
    Set o.closedAt = case.ClosedAt
    Set o.waitsOnCase = case.WaitsOnCase, o.heldSchema = case.HeldSchema, o.retryAfterUntil = case.RetryAfterUntil
    Set plan = case.CurrentPlan
    If $ISOBJECT(plan) {
        Set o.plan = {"digest": (plan.Digest), "version": (plan.Version), "disposition": (plan.Disposition), "actionType": (plan.ActionType), "expectedVersion": (plan.ExpectedVersion), "catalogueEntry": (plan.CatalogueEntry), "outcome": (plan.Outcome), "summary": (plan.Summary), "createdBy": (plan.CreatedBy)}
    } Else {
        Do o.%Set("plan", "", "null")
    }
    Set a = case.CurrentApproval
    If $ISOBJECT(a) {
        Set o.approval = {"approver": (a.Approver), "decision": (a.Decision), "decidedAt": (a.DecidedAt), "expiresAt": (a.ExpiresAt), "planDigest": (a.PlanDigest), "policyVersion": (a.PolicyVersion), "siteProfileVersion": (a.SiteProfileVersion)}
        Do o.approval.%Set("revoked", ''a.Revoked, "boolean")
    } Else {
        Do o.%Set("approval", "", "null")
    }
    If $ISOBJECT(case.Incident) Set o.incident = ##class(Shutter.Store.ChainItem).IncidentContext(case)
    Set o.precedents = ##class(Shutter.Store.Precedent).SummaryFor(case)
    Do ..Audit("GetCase", case.CaseId, case.Version, start)
    Return ..Masked(case, o)
}

/// The case's evidence snapshot as a board member sees it: the failed operation and the failure, the message's fields and validation, the receiver's state and history for the encounter, the receipt lookup, the timeline, the route and the catalogue match. Identifiers are tokens.
/// caseId: the case identifier
ClassMethod GetEvidence(caseId As %String) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Return ..Unknown(caseId)
    Set o = ..Evidence("GetSnapshot", case)
    Do ..Audit("GetEvidence", case.CaseId, case.Version, start)
    Return o
}

/// How the delivery failed: the connector's answer and the operation that failed, from the evidence snapshot.
/// caseId: the case identifier
ClassMethod GetFailure(caseId As %String) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Return ..Unknown(caseId)
    Set o = ..Evidence("GetFailure", case)
    Do ..Audit("GetFailure", case.CaseId, case.Version, start)
    Return o
}

/// Every operation the feed sent for the case's encounter, in order, with its delivery outcome and whether it came later than the failed one, from the evidence snapshot.
/// caseId: the case identifier
ClassMethod GetTimeline(caseId As %String) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Return ..Unknown(caseId)
    Set o = ..Evidence("GetTimeline", case)
    Do ..Audit("GetTimeline", case.CaseId, case.Version, start)
    Return o
}

/// The case's current plan with the gate's decisions on it (proposal, approval, dispatch: pass, block or unknown with reason codes) and the rehearsal's outcome.
/// caseId: the case identifier
ClassMethod GetPlan(caseId As %String) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Return ..Unknown(caseId)
    Set plan = case.CurrentPlan
    If '$ISOBJECT(plan) Return {"caseId": (case.CaseId), "error": "no_plan", "detail": "The case has no plan yet"}
    Set o = {"caseId": (case.CaseId), "caseVersion": (case.Version)}
    Set o.plan = {"digest": (plan.Digest), "version": (plan.Version), "disposition": (plan.Disposition), "actionType": (plan.ActionType), "expectedVersion": (plan.ExpectedVersion), "payloadDigest": (plan.PayloadDigest), "catalogueEntry": (plan.CatalogueEntry), "outcome": (plan.Outcome), "summary": (plan.Summary), "why": (plan.Why), "createdBy": (plan.CreatedBy)}
    Set refs = ##class(Shutter.Util.Json).Parse(plan.EvidenceRefsJSON, .psc)
    If $ISOBJECT(refs) Set o.plan.evidenceRefs = refs
    Set o.gateDecisions = []
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.GateDecision WHERE Plan = ? ORDER BY ID", plan.%Id())
    While rs.%Next() {
        Set d = ##class(Shutter.Store.GateDecision).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(d)
        Set g = {"stage": (d.Stage), "outcome": (d.Outcome), "policyVersion": (d.PolicyVersion), "at": (d.At), "summary": (d.Summary)}
        Set checks = ##class(Shutter.Util.Json).Parse(d.ChecksJSON, .csc)
        If $ISOBJECT(checks) {
            Set g.checks = [], ci = checks.%GetIterator()
            While ci.%GetNext(, .c) { Do g.checks.%Push({"check": (c.%Get("check")), "result": (c.%Get("result")), "reason_code": (c.%Get("reason_code")), "detail": (c.%Get("detail"))}) }
        }
        Do o.gateDecisions.%Push(g)
    }
    Set rid = "", planId = plan.%Id()
    &sql(SELECT TOP 1 ID INTO :rid FROM Shutter_Store.Rehearsal WHERE Plan = :planId ORDER BY ID DESC)
    If (SQLCODE = 0) && (rid '= "") {
        Set r = ##class(Shutter.Store.Rehearsal).%OpenId(rid)
        If $ISOBJECT(r) { Set o.rehearsal = {"reason": (r.Reason), "httpStatus": (r.HttpStatus), "receiverVersion": (r.ReceiverVersion), "at": (r.At)} Do o.rehearsal.%Set("wouldApply", r.WouldApply, "boolean") }
    } Else {
        Do o.%Set("rehearsal", "", "null")
    }
    Do ..Audit("GetPlan", case.CaseId, case.Version, start)
    Return ..Masked(case, o)
}

/// The case's events, newest first: what happened, when, by whom (system, policy or a user), with the texts' identifiers as tokens; at most limit (500 at most).
/// caseId: the case identifier
/// limit: how many events at most, 50 by default
ClassMethod GetEvents(caseId As %String, limit As %Integer = 50) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Return ..Unknown(caseId)
    Set n = $SELECT(+limit < 1: 50, +limit > 500: 500, 1: +limit)
    Set rows = ##class(Shutter.Util.Json).Rows("Shutter.Store.CaseEvent", "SELECT TOP " _ n _ " ID FROM Shutter_Store.CaseEvent WHERE ""Case"" = ? ORDER BY ID DESC", case.%Id())
    Set o = {"caseId": (case.CaseId), "caseVersion": (case.Version), "events": []}
    Set it = rows.%GetIterator()
    While it.%GetNext(, .e) {
        Set kept = {}
        For k = "seq", "kind", "at", "createdAt", "actor", "ref", "fromState", "toState", "state" {
            If e.%IsDefined(k) Do kept.%Set(k, e.%Get(k))
        }
        // What a person typed for an unredacted file: no map covers it, so it stays in IRIS.
        If e.%Get("ref") = "bundle:unredacted" {
            Set kept.text = "An approver took an unredacted bundle; the reason stays in IRIS"
        } ElseIf e.%IsDefined("text") {
            Set kept.text = e.%Get("text")
        }
        Do o.events.%Push(kept)
    }
    Set o.count = o.events.%Size()
    Do ..Audit("GetEvents", case.CaseId, case.Version, start)
    Return ..Masked(case, o)
}

/// The incidents (bursts of failures to one receiver), newest first: id, receiver, state, when it opened and closed, threshold and window, the policy and who approved. Filter by state (open, classified, awaiting_approval, releasing, closed); at most limit (200 at most).
/// state: an incident state to filter by, or empty for every state
/// limit: how many incidents at most, 20 by default
ClassMethod ListIncidents(state As %String = "", limit As %Integer = 20) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set out = {"incidents": []}
    Set where = "", args = 0
    If state '= "" Set where = " AND State = ?", args = 1, args(1) = state
    Set n = $SELECT(+limit < 1: 20, +limit > 200: 200, 1: +limit)
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT TOP " _ n _ " ID FROM Shutter_Store.Incident WHERE 1=1" _ where _ " ORDER BY ID DESC", args...)
    While rs.%Next() {
        Set inc = ##class(Shutter.Store.Incident).%OpenId(rs.%Get("ID"))
        Continue:'$ISOBJECT(inc)
        Do out.incidents.%Push(..IncidentRow(inc))
    }
    Set out.count = out.incidents.%Size()
    Do ..Audit("ListIncidents", $SELECT(state '= "": state, 1: "all"), "", start)
    Return out
}

/// One incident with its chains: each chain's sequence, state and policy, and its cases in order (case id, state, event). Identifiers are tokens.
/// incidentId: the incident identifier, for example I-000003
ClassMethod GetIncident(incidentId As %String) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set inc = ""
    Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.Incident WHERE IncidentId = ?", incidentId)
    If rs.%Next() Set inc = ##class(Shutter.Store.Incident).%OpenId(rs.%Get("ID"))
    If '$ISOBJECT(inc) Return {"incidentId": (incidentId), "error": "not_found", "detail": ("No incident " _ incidentId)}
    Set o = ..IncidentRow(inc)
    Set o.chains = []
    Set chains = inc.Chains()
    If $ISOBJECT(chains) {
        Set ci = chains.%GetIterator()
        While ci.%GetNext(, .ch) {
            Set kept = {}
            For k = "seq", "state", "policy", "kind", "decides", "entry", "releasedAt", "approvedBy" {
                If ch.%IsDefined(k) Do kept.%Set(k, ch.%Get(k))
            }
            // A chain that stopped quotes the headline of the case it stopped at, which can name the patient or the visit.
            If ch.%IsDefined("outcome") Set kept.outcome = ..ChainText(ch.%Get("outcome"), ch.%Get("items"))
            Set kept.items = []
            Set items = ch.%Get("items")
            If $ISOBJECT(items) {
                Set ii = items.%GetIterator()
                While ii.%GetNext(, .item) {
                    Set row = {}
                    For k = "caseId", "caseState", "state", "event", "position", "seq" {
                        If item.%IsDefined(k) Do row.%Set(k, item.%Get(k))
                    }
                    Do kept.items.%Push(row)
                }
            }
            Do o.chains.%Push(kept)
        }
    }
    Do ..Audit("GetIncident", inc.IncidentId, "", start)
    Return o
}

/// What approvers decided before on the same conditions at the same receiver as this case (the precedents): the counts, the last decision, and the rows, newest first.
/// caseId: the case identifier
ClassMethod GetPrecedents(caseId As %String) As %DynamicObject
{
    Set start = $ZHOROLOG
    Set case = ##class(Shutter.Store.Case).ByCaseId(caseId)
    If '$ISOBJECT(case) Return ..Unknown(caseId)
    Set o = {"caseId": (case.CaseId), "caseVersion": (case.Version), "receiver": (case.Receiver)}
    Set o.summary = ##class(Shutter.Store.Precedent).SummaryFor(case)
    Set o.precedents = ##class(Shutter.Store.Precedent).RowsFor(case)
    // Why a person retired one is their own typed words, which may be about another case, and no map covers them.
    Set it = o.precedents.%GetIterator()
    While it.%GetNext(, .p) { Do p.%Remove("retiredReason") }
    Do ..Audit("GetPrecedents", case.CaseId, case.Version, start)
    Return ..Masked(case, o)
}

/// Shutter's state: the edition (aihub or core), the production and its mode, how many cases are open and awaiting approval, how many incidents are open, and the publisher's own call count today.
ClassMethod Health() As %DynamicObject
{
    Set start = $ZHOROLOG
    Set o = {}
    Try {
        Set d = ##class(%DynamicObject).%FromJSON(##class(Shutter.Setup).Doctor())
        For k = "edition", "production", "production_running", "mode", "namespace", "policy_version", "catalogue_version", "last_live_run", "release_sweep", "live" {
            If d.%IsDefined(k) Do o.%Set(k, d.%Get(k))
        }
    } Catch ex {
        Set o.doctorError = ex.DisplayString()
    }
    Set open = 0, awaiting = 0, incidents = 0
    &sql(SELECT COUNT(*) INTO :open FROM Shutter_Store."Case" WHERE State NOT IN ('resolved', 'blocked', 'escalated', 'failed'))
    &sql(SELECT COUNT(*) INTO :awaiting FROM Shutter_Store."Case" WHERE State = 'awaiting_approval')
    &sql(SELECT COUNT(*) INTO :incidents FROM Shutter_Store.Incident WHERE State <> 'closed')
    Set o.casesOpen = +open, o.casesAwaitingApproval = +awaiting, o.incidentsOpen = +incidents
    Set o.publisherCallsToday = ##class(Shutter.Store.PublishCall).CountSince($EXTRACT(##class(Shutter.Util.Time).NowUTC(), 1, 10) _ "T00:00:00Z")
    Do ..Audit("Health", "", "", start)
    Return o
}

/// A case's public row: no field of the patient's or the visit's. Its headline is masked with the rest of the answer.
ClassMethod CaseRow(case As Shutter.Store.Case) As %DynamicObject [ Private ]
{
    Set o = {}
    Set o.caseId = case.CaseId, o.state = case.State, o.mode = case.Mode, o.event = case.Event, o.receiver = case.Receiver
    Set o.failureKind = case.FailureKind, o.openedAt = case.OpenedAt, o.updatedAt = case.UpdatedAt, o.version = case.Version
    Set o.eventTime = case.EventTime
    Set o.headline = case.Headline
    If $ISOBJECT(case.Incident) { Set o.incidentId = case.Incident.IncidentId } Else { Do o.%Set("incidentId", "", "null") }
    Return o
}

/// An incident's public row.
ClassMethod IncidentRow(inc As Shutter.Store.Incident) As %DynamicObject [ Private ]
{
    Set o = {}
    Set o.incidentId = inc.IncidentId, o.receiver = inc.Receiver, o.mode = inc.Mode, o.state = inc.State
    Set o.openedAt = inc.OpenedAt, o.intakeClosedAt = inc.IntakeClosedAt, o.closedAt = inc.ClosedAt, o.lastFailureAt = inc.LastFailureAt
    Set o.threshold = inc.Threshold, o.windowMinutes = inc.WindowMinutes, o.quietSeconds = inc.QuietSeconds
    Set o.policy = inc.Policy, o.approvedBy = inc.ApprovedBy, o.approvedAt = inc.ApprovedAt, o.planDigest = inc.PlanDigest
    Set o.policyVersion = inc.PolicyVersion, o.profileVersion = inc.ProfileVersion
    Return o
}

/// Keys whose values are Shutter's or the site's own fixed words, ids and times, never a text about a patient: they go as
/// they are, so a patient called New does not change a state.
Parameter FIXEDKEYS = ",caseId,caseState,state,mode,event,receiver,failureKind,failureOutcome,disposition,scenario,sourceNamespace,sourceProduction,sourceRoute,heldSchema,openedAt,updatedAt,closedAt,eventTime,at,createdAt,kind,fromState,toState,stage,result,check,reason_code,policyVersion,siteProfileVersion,catalogueVersion,catalogueEntry,digest,planDigest,payloadDigest,actionType,decision,incidentId,incident_id,incident_state,chain_kind,chain_policy,item_state,waitsOnCase,signature,conditions,";

/// What goes out for a case: every string and number of the answer with the patient's and the visits' numbers and names
/// hidden. A value the case's map holds becomes the model view's token (CONTRACTS 9); one the map does not hold, another
/// number of the patient's in the message or one a text names, becomes "(number withheld)". The values are gathered first,
/// from the case, its message, its evidence and the answer itself, whether or not an agent ever looked at the case: site
/// policy and rules settle most cases with no agent. When they can't be gathered nothing of the texts goes: an error in the
/// answer's place or, for a row of a list, the row's fixed fields and a note.
ClassMethod Masked(case As Shutter.Store.Case, answer As %DynamicObject, row As %Boolean = 0, fixed As %String = {..#FIXEDKEYS}) As %DynamicObject [ Private ]
{
    Set why = ..Learn(case, answer, .list)
    If why '= "" {
        If 'row Return ..Withheld(case, why)
        Set answer.headline = "", answer.withheld = why
        Return answer
    }
    Return ..MaskNode(answer, list, fixed)
}

/// A chain's outcome with the numbers and names of each of its cases hidden; when one can't be learnt, the words stay in IRIS.
ClassMethod ChainText(text As %String, items As %DynamicArray) As %String [ Private ]
{
    If (text = "") || '$ISOBJECT(items) Return text
    Set it = items.%GetIterator()
    While it.%GetNext(, .item) {
        Set case = ##class(Shutter.Store.Case).ByCaseId(item.%Get("caseId"))
        If '$ISOBJECT(case) || (..Learn(case, {"text": (text)}, .list) '= "") Return "The outcome's words stay in IRIS: the identifiers of case " _ item.%Get("caseId") _ " can't be read"
        Set text = ..MaskText(text, list)
    }
    Return text
}

/// Why the case's values can't be gathered, or "" with list: $LISTBUILD(what stands in, value, kind) each, the map's first, longest first.
/// The token map learns what it would for the board and no more, so a board that reads the case later gets the tokens it
/// always had; what only the publisher hides is not stored.
ClassMethod Learn(case As Shutter.Store.Case, answer As %DynamicObject, Output list As %List) As %String [ Private ]
{
    Set why = "", list = ""
    Try {
        Set known = {"operation_key": (case.OperationKey), "patient_id": (case.PatientId), "encounter_id": (case.EncounterId), "prior_patient_id": (case.PriorPatientId), "prior_encounter_id": (case.PriorEncounterId)}
        // Every snapshot: a later one can name a visit the first did not.
        Set known.evidence = []
        Set rs = ##class(%SQL.Statement).%ExecDirectNoPriv(, "SELECT ID FROM Shutter_Store.Snapshot WHERE ""Case"" = ? ORDER BY Seq", case.%Id())
        While rs.%Next() {
            Set snapshot = ##class(Shutter.Store.Snapshot).%OpenId(rs.%Get("ID"))
            Set summary = $SELECT($ISOBJECT(snapshot): snapshot.SummaryObject(), 1: "")
            If $ISOBJECT(summary) Do known.evidence.%Push(summary)
        }
        Set sc = ##class(Shutter.Util.ModelView).Learn(case, known)
        If $$$ISERR(sc) Set why = "The case's message can't be read for the identifiers to replace, so its texts stay in IRIS" Quit
        If ##class(Shutter.Util.ModelView).Reduce(case, {}).%IsDefined("error") Set why = "The case's identifiers have no tokens, so its texts stay in IRIS" Quit
        Set map = ##class(Shutter.Store.CaseToken).Map(case)
        For i = 1:1:$LISTLENGTH(map) { Set one = $LIST(map, i), known($LIST(one, 2)) = "", list = list _ $LISTBUILD(one) }
        Do ..InMessage(case, .more)
        Do ..Said(answer, .more)
        Set value = ""
        For {
            Set value = $ORDER(more(value)) Quit:value=""
            If '$DATA(known(value)) Set bySize(-$LENGTH(value), value) = $LISTBUILD(..#WITHHELD, value, "")
        }
        Set size = ""
        For {
            Set size = $ORDER(bySize(size)) Quit:size=""
            Set value = ""
            For { Set value = $ORDER(bySize(size, value)) Quit:value=""  Set list = list _ $LISTBUILD(bySize(size, value)) }
        }
    } Catch ex {
        Set why = "The case's identifiers could not be read, so its texts stay in IRIS"
    }
    Quit why
}

/// What stands in for a number the case's map does not hold.
Parameter WITHHELD = "(number withheld)";

/// Every patient and visit number of the case's message, whatever field a sender keeps it in: PID-2, 3, 4, 18, 19, 20 and
/// 21, MRG-1 to 6 and PV1-5, 19 and 50, each repetition's first component, of every such segment.
ClassMethod InMessage(case As Shutter.Store.Case, ByRef more) [ Private ]
{
    Set header = $SELECT(case.SourceHeaderId = "": "", 1: ##class(Ens.MessageHeader).%OpenId(case.SourceHeaderId))
    Quit:'$ISOBJECT(header)
    Set msg = ##class(EnsLib.HL7.Message).%OpenId(header.MessageBodyId)
    Quit:'$ISOBJECT(msg)
    For i = 1:1 {
        Set seg = msg.GetSegmentAt(i)
        Quit:'$ISOBJECT(seg)
        Set fields = $CASE(seg.GetValueAt(0), "PID": $LISTBUILD(2, 3, 4, 18, 19, 20, 21), "MRG": $LISTBUILD(1, 2, 3, 4, 5, 6), "PV1": $LISTBUILD(5, 19, 50), : "")
        For f = 1:1:$LISTLENGTH(fields) {
            Set field = seg.GetValueAt($LIST(fields, f))
            For r = 1:1:$LENGTH(field, "~") { Do ..Take($PIECE($PIECE($PIECE(field, "~", r), "^", 1), "&", 1), .more) }
        }
    }
}

/// A value to hide, when it holds a digit and three characters or more; a case's or an incident's own id is left, and so
/// is a date and a version or a field's place ("3.1").
ClassMethod Take(value As %String, ByRef more) [ Private ]
{
    Set value = $ZSTRIP(value, "<>W")
    If ($LENGTH(value) < 3) || (value'?.E1N.E) || (value?1(1"C-",1"I-")6.N) || (value?1.2N1"."1.2N) || (value?4N1"-"2N1"-"2N) || (value?4N1"-"2N1"-"2N1"T".E) Quit
    Set more(value) = ""
}

/// What an escape writes in place of a character, a character that is neither a letter nor a digit (nor one of MaskText's own),
/// or either: what may stand inside a number and between a word and its number.
Parameter ESCAPE = "%[0-9A-Fa-f]{2}|\\u[0-9A-Fa-f]{4}|&#x?[0-9A-Fa-f]{1,6};|&(?:nbsp|quot|apos|lt|gt|amp);";

Parameter MARK = "[^A-Za-z0-9\uE000-\uF8FF]";

/// Where a word starts: not after a letter, unless that letter ends an escape or the word begins with a capital after a small
/// letter ("sourcePatientId").
Parameter WORDSTART = "(?:(?<![A-Za-z])|(?-i:(?<=[a-z])(?=[A-Z]))|(?<=%[0-9A-Fa-f]{2})|(?<=\\u[0-9A-Fa-f]{4})|(?<=\\[nrtbf]))";

/// The words a patient's or a visit's number follows or precedes, in any case, one or several: whole words, so "return" holds
/// no "urn" and "rapid" no "pid". MRN and NHS, which SaidIn adds, end no other word, and a system may join its own name to
/// them ("HOSPMRN").
Parameter LABEL = "(?:(?:in|out|day)-?patient|re-?admission|encounter|visit|patient|person|hospital|episode|spell|account|admission|attendance|appointment|pid|chi|urn|unit (?:no|number)|case ?note|belongs to)";

/// The words that may be joined to such a word ("patientId") and those that stand between it and the number.
Parameter IDWORD = "(?:nos?|numbers?|num|nr|identifiers?|ids?|ref|reference|code|value)";

/// The visit and patient numbers an answer's texts name: an operation key's, and what stands beside one of the words of LABEL,
/// as a sentence, a field, a key, JSON or XML writes it: in brackets or quotes, after "is", "no", "number", "id" and the like,
/// and with those joined to it by "and" or a comma (after a name or another word, only with five digits). A digit run of five or more right before the word counts too.
ClassMethod Said(node As %DynamicAbstractObject, ByRef more) [ Private ]
{
    Set iter = node.%GetIterator(), isArray = node.%IsA("%DynamicArray")
    While iter.%GetNext(.key, .value) {
        If $ISOBJECT(value) Do ..Said(value, .more) Continue
        Set type = node.%GetTypeOf(key)
        Continue:(type'="string")&&(type'="number")
        Do ..SaidIn($SELECT(isArray: "", 1: key _ "=") _ value, .more)
        If $LENGTH(value, "^") > 4 {
            For i = 1:1:$LENGTH(value, " ") {
                Set word = $PIECE(value, " ", i)
                If $LENGTH(word, "^") > 4 Do ..Take($PIECE(word, "^", 3), .more), ..Take($PIECE(word, "^", 4), .more)
            }
        }
    }
}

ClassMethod SaidIn(text As %String, ByRef more) [ Private ]
{
    Set mark = "(?:" _ ..#ESCAPE _ "|" _ ..#MARK _ ")"
    Set filler = "(?:(?:" _ ..#IDWORD _ "|(?<![A-Za-z])(?:s|is|was|are|were|of|for|with|has|the|called|known|as))(?![A-Za-z]))"
    Set label = "(?:" _ ..#WORDSTART _ ..#LABEL _ "|mrn|nhs)"
    Set after = "(?i)" _ label _ "s?(?:" _ mark _ "|" _ filler _ "){0,16}(?=[A-Za-z0-9])", pos = 1
    For {
        Set at = $LOCATE(text, after, pos, end)
        Quit:at=0
        Set pos = end, rest = $EXTRACT(text, end, end + 999)
        For {
            // Digits in groups, whatever stands between them, as well as the word as it is written.
            If $LOCATE(rest, "^[A-Za-z]{0,4}[0-9]{1,5}(?:" _ mark _ "{1,3}[0-9]{1,5})+(?![0-9])", 1, , grouped) {
                Set digits = $ZSTRIP(grouped, "*E", "", "0123456789")
                If ($LENGTH(digits) > 4) && ($LENGTH(digits) < 21) && (grouped'?4N1"-"2N1"-"2N.E) Do ..Take(digits, .more)
            }
            Quit:$LOCATE(rest, "^[A-Za-z0-9][A-Za-z0-9_./-]*", 1, end, number)=0
            Do ..Take($ZSTRIP(number, ">", "./-"), .more)
            Set rest = $EXTRACT(rest, end, *)
            Quit:$LOCATE(rest, "^(?i)" _ mark _ "{0,4}(?:,|;|/|\band\b|\bor\b|\binto\b|\bto\b|&)" _ mark _ "{0,4}(?=" _ $SELECT(number?.E1N.E: "[A-Za-z0-9_./-]*[0-9]", 1: "[A-Za-z]{0,4}[0-9]{5}") _ ")", 1, end)=0
            Set rest = $EXTRACT(rest, end, *)
        }
    }
    Set before = "(?i)[A-Za-z]{0,4}[0-9]{5,20}(?=" _ mark _ "{1,4}(?:is |was |the |a |an ){0,2}" _ label _ "s?" _ ..#IDWORD _ "?(?![A-Za-z]))", pos = 1
    For {
        Set at = $LOCATE(text, before, pos, end, number)
        Quit:at=0
        Do ..Take(number, .more)
        Set pos = end
    }
}

/// An answer with every string outside the fixed keys masked, and every number of five digits or more that one of the
/// values would hide (a version or a count is short).
ClassMethod MaskNode(node As %DynamicAbstractObject, list As %List, fixed As %String) As %DynamicAbstractObject [ Private ]
{
    Set isArray = node.%IsA("%DynamicArray"), out = $SELECT(isArray: [], 1: {}), iter = node.%GetIterator()
    While iter.%GetNext(.key, .value) {
        Set type = node.%GetTypeOf(key)
        If $ISOBJECT(value) {
            Set value = ..MaskNode(value, list, fixed)
        } ElseIf (type = "string") && (isArray || '(fixed [ ("," _ key _ ","))) {
            Set value = ..MaskText(value, list)
        } ElseIf (type = "number") && ($LENGTH(value) > 4) {
            Set text = ..MaskText(value, list)
            If text '= value Set value = text, type = "string"
        }
        If isArray {
            If $ISOBJECT(value) { Do out.%Push(value) } Else { Do out.%Push(value, type) }
        } ElseIf $ISOBJECT(value) {
            Do out.%Set(key, value)
        } Else {
            Do out.%Set(key, value, type)
        }
    }
    Quit out
}

/// Where a digit run may start: not after another digit, unless those digits end a URL's or a JSON string's escape.
Parameter RUNSTART = "(?:(?<![0-9])|(?<=%[0-9A-Fa-f]{2})|(?<=\\u[0-9A-Fa-f]{4}))";

/// A text with each value of the list hidden wherever it stands (PatternsOf says where), then any ten-digit number left,
/// written as an NHS number is. A SHA-256 digest and a token already there are set aside first, so neither is broken up,
/// and no ten digits are looked for in a digest cut short.
/// What stands in goes in as one private character and is spelt out at the end, so no value is looked for inside it.
ClassMethod MaskText(text As %String, list As %List) As %String [ Private ]
{
    If text = "" Quit text
    Set text = $TRANSLATE(text, $CHAR(63000)), kept = 0, pos = 1
    For {
        Set at = $LOCATE(text, "(?:sha256:[0-9A-Fa-f]{64}|\b(?:MRN|NHS|PID|ENC|VISIT|NAME|DOB)-T[0-9]+\b)", pos, after, found)
        Quit:(at=0)||(kept>1999)
        Set kept = kept + 1, kept(kept) = found
        Set text = $EXTRACT(text, 1, at - 1) _ $CHAR(61000 + kept) _ $EXTRACT(text, after, *), pos = at + 1
    }
    // A value whose digits (or, for a name, letters) aren't there in their order is passed over: a case can name hundreds.
    Set low = $ZCONVERT(text, "L"), bare = $ZSTRIP(text, "*E", "", "0123456789"), plain = bare
    If $LOCATE(text, ..#ESCAPE) Set matcher = ##class(%Regex.Matcher).%New(..#ESCAPE, text), plain = $ZSTRIP(matcher.ReplaceAll(" "), "*E", "", "0123456789")
    For i = 1:1:$LISTLENGTH(list) {
        Set value = $LIST($LIST(list, i), 2), core = ..Longest(value)
        If value?.E1N.E { Continue:'((bare [ core)||(plain [ core)) } Else { Continue:low'[$ZCONVERT(value,"L") }
        Set one = $LIST(list, i), patterns = ..PatternsOf($LIST(one, 2), $LIST(one, 3))
        For p = 1:1:$LISTLENGTH(patterns) {
            Set pos = 1
            For {
                Set at = $LOCATE(text, $LIST(patterns, p), pos, after, found)
                Quit:at=0
                // Inside a longer number it may be somebody else's: hidden, and not given this one's token.
                Set same = ..Digits(found) = ..Digits($LIST(one, 2))
                If p > 1 Set same = ..Digits($LIST(one, 2)) [ ..Digits(found)
                Set text = $EXTRACT(text, 1, at - 1) _ $CHAR($SELECT(same && ($LIST(one, 1) '= ..#WITHHELD): 57344 + i, 1: 63000)) _ $EXTRACT(text, after, *), pos = at + 1
            }
        }
    }
    Set pos = 1, gap = "(?:" _ ..#ESCAPE _ "|" _ ..#MARK _ "){0,3}"
    For {
        Set at = $LOCATE(text, ..#RUNSTART _ "(?<!sha256:[0-9A-Fa-f]{0,54})[0-9]{3}" _ gap _ "[0-9]{3}" _ gap _ "[0-9]{4}(?![0-9])", pos, after)
        Quit:at=0
        Set text = $EXTRACT(text, 1, at - 1) _ $CHAR(63000) _ $EXTRACT(text, after, *), pos = at + 1
    }
    For i = 1:1:$LISTLENGTH(list) { Set text = $REPLACE(text, $CHAR(57344 + i), $LIST($LIST(list, i), 1)) }
    For i = 1:1:kept { Set text = $REPLACE(text, $CHAR(61000 + i), kept(i)) }
    Quit $REPLACE(text, $CHAR(63000), ..#WITHHELD)
}

/// A value's digits with the leading zeros dropped, to tell one number from another.
ClassMethod Digits(value As %String) As %String [ Private ]
{
    Quit $ZSTRIP($ZSTRIP(value, "*E", "", "0123456789"), "<", "0")
}

/// The longest of a value's runs of digits, its leading zeros dropped: every text that holds the value holds these in a row,
/// once what stands between digits is taken out.
ClassMethod Longest(value As %String) As %String [ Private ]
{
    Set longest = "", run = ""
    For i = 1:1:$LENGTH(value) + 1 {
        Set c = $EXTRACT(value, i)
        If c?1N Set run = run _ c Continue
        Set run = $ZSTRIP(run, "<", "0")
        If $LENGTH(run) > $LENGTH(longest) Set longest = run
        Set run = ""
    }
    Quit longest
}

/// Where a value starts and ends in a text, as one or two patterns: when in doubt it is hidden. Punctuation never matters,
/// so a file name, a control id, a path, a URL, JSON and XML all hide it, and nor does upper or lower case.
/// - Six digits or more: anywhere, with up to three marks or escapes of any kind between two digits ("(999) 100 1026",
///   "999,100,1026"), and with the rest of a longer run of digits around it.
/// - Fewer digits, five characters or more: next to letters, but not next to a digit, which makes another number. Five digits
///   may have one mark between two of them ("70,551"), other than a colon, which makes a time.
/// - Three or four characters: next to no letter or digit, or "A12" would be found in every digest.
/// - Letters and digits ("MRN-1002"): whatever stands between them; and the digits alone when there are five or more.
/// - Leading zeros may be more or fewer, fewer only when five digits or more are left, or letters stand before them.
/// - A name (no digit): next to no letter; one of two letters only as written. A birth date: next to no letter or digit.
ClassMethod PatternsOf(value As %String, kind As %String) As %List [ Private ]
{
    Set digits = $LENGTH($ZSTRIP(value, "*E", "", "0123456789")), size = $LENGTH($ZSTRIP(value, "*P")), edge = "[A-Za-z0-9]"
    If digits = 0 {
        Quit:$LENGTH(value)<3 $LISTBUILD("(?<![\p{L}0-9])" _ ..Quoted(value) _ "(?![\p{L}0-9])")
        Quit $LISTBUILD("(?i)(?<!\p{L})" _ ..Quoted(value) _ "(?!\p{L})")
    }
    If kind = "DOB" Quit $LISTBUILD("(?<!" _ edge _ ")" _ ..Quoted(value) _ "(?!" _ edge _ ")")
    // The value's runs of letters and of digits, whatever stands between them dropped.
    Set runs = "", was = "", run = ""
    For i = 1:1:$LENGTH(value) + 1 {
        Set c = $EXTRACT(value, i), is = $SELECT(c = "": "", c?1N: "N", c?1P: "", 1: "A")
        If (is '= was) && (run '= "") Set runs = runs _ $LISTBUILD(run), run = ""
        Set was = is
        If is '= "" Set run = run _ c
    }
    Set mark = "(?:" _ ..#ESCAPE _ "|" _ ..#MARK _ ")", gap = mark _ "{0,4}", group = $SELECT(digits > 5: mark _ "{0,3}", digits = 5: "[^A-Za-z0-9:\uE000-\uF8FF]?", 1: ""), body = "", longest = ""
    For r = 1:1:$LISTLENGTH(runs) {
        Set run = $LIST(runs, r)
        If run'?1.N { Set piece = ..Quoted(run) } Else { Set piece = ..RunPattern(run, $SELECT(r > 1: 3, 1: 5), group, (r = 1) && (digits > 5)) Set:$LENGTH(run)>$LENGTH(longest) longest = run }
        Set body = body _ $SELECT(r > 1: gap, 1: "") _ piece
    }
    Set first = $LIST(runs, 1)?1.N, last = $LIST(runs, *)?1.N
    Set left = $SELECT(first && (digits > 5): "[0-9]*", first && (size > 4): ..#RUNSTART, first: ..#RUNSTART _ "(?<![A-Za-z])", size > 4: "", 1: "(?<!" _ edge _ ")")
    Set right = $SELECT(last && (digits > 5): "[0-9]*", last && (size > 4): "(?![0-9])", size > 4: "", 1: "(?!" _ edge _ ")")
    Set out = $LISTBUILD("(?i)" _ left _ body _ right)
    If ($LISTLENGTH(runs) > 1) && ($LENGTH($ZSTRIP(longest, "<", "0")) > 4) {
        Set wide = $LENGTH($ZSTRIP(longest, "<", "0")) > 5
        Set out = out _ $LISTBUILD($SELECT(wide: "[0-9]*", 1: ..#RUNSTART) _ ..RunPattern(longest, 5, group, wide) _ $SELECT(wide: "[0-9]*", 1: "(?![0-9])"))
    }
    Quit out
}

/// A run of digits, with more leading zeros or, when that leaves enough of them, fewer; group is what may stand between two.
/// open is set when the pattern already begins with any digits: those take the zeros too, and two repeats that both match a
/// zero would try every way to share a long row of them.
ClassMethod RunPattern(run As %String, enough As %Integer, group As %String, open As %Boolean = 0) As %String [ Private ]
{
    Set core = $ZSTRIP(run, "<", "0"), out = $SELECT(open: "", 1: "0*")
    If $LENGTH(core) < enough Set core = run
    For i = 1:1:$LENGTH(core) { Set out = out _ $SELECT(i > 1: group, 1: "") _ $EXTRACT(core, i) }
    Quit out
}

/// A text taken literally in a pattern.
ClassMethod Quoted(text As %String) As %String [ Private ]
{
    Quit "\Q" _ $REPLACE(text, "\E", "\E\\E\Q") _ "\E"
}

ClassMethod Withheld(case As Shutter.Store.Case, why As %String) As %DynamicObject [ Private ]
{
    Return {"caseId": (case.CaseId), "error": "identifiers_not_known", "detail": (why)}
}

/// The evidence keys that are Shutter's own ids, digests and times; what a receiver or a message said is a text.
Parameter EVIDENCEKEYS = ",case_id,snapshot_id,snapshot_digest,taken_at,fresh_until,";

/// One of the board's evidence tools, as it answers a board member (Shutter.Util.CaseEvidence), then masked as every other
/// answer is: the model view leaves a number that "_" or "-" joins to something else, such as a control id's.
ClassMethod Evidence(tool As %String, case As Shutter.Store.Case) As %DynamicObject [ Private ]
{
    Set why = ..Learn(case, {}, .list)
    If why '= "" Return ..Withheld(case, why)
    Return ..Masked(case, $CLASSMETHOD("Shutter.Util.CaseEvidence", tool, case.CaseId), 0, ..#EVIDENCEKEYS)
}

ClassMethod Unknown(caseId As %String) As %DynamicObject [ Private ]
{
    Return {"caseId": (caseId), "error": "not_found", "detail": ("No case " _ caseId)}
}

/// The audit row: who called which tool on what, at which version, how long it took; never the answer.
ClassMethod Audit(tool As %String, target As %String, version As %String, start As %Numeric) [ Private ]
{
    Try { Do ##class(Shutter.Store.PublishCall).Record(tool, target, version, (($ZHOROLOG - start) * 1000) \ 1) } Catch ex {}
}

}
