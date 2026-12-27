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
Parameter FIXEDKEYS = ",caseId,caseState,state,mode,event,receiver,failureKind,failureReasonCode,failureOutcome,disposition,scenario,sourceNamespace,sourceProduction,sourceRoute,heldSchema,openedAt,updatedAt,closedAt,eventTime,at,createdAt,kind,fromState,toState,stage,result,check,reason_code,policyVersion,siteProfileVersion,catalogueVersion,catalogueEntry,digest,planDigest,payloadDigest,actionType,decision,incidentId,incident_id,incident_state,chain_kind,chain_policy,item_state,waitsOnCase,signature,conditions,";

/// What goes out for a case: every string and number of the answer with the case's identifiers replaced by the model
/// view's tokens (CONTRACTS 9). The identifiers are learnt first, from the case's own message, its evidence and the answer
/// itself, whether or not an agent ever looked at the case: site policy and rules settle most cases with no agent. When
/// they can't be learnt nothing of the texts goes: an error in the answer's place or, for a row of a list, the row's fixed
/// fields and a note.
ClassMethod Masked(case As Shutter.Store.Case, answer As %DynamicObject, row As %Boolean = 0) As %DynamicObject [ Private ]
{
    Set why = ..Learn(case, answer)
    If why '= "" {
        If 'row Return ..Withheld(case, why)
        Set answer.headline = "", answer.withheld = why
        Return answer
    }
    Set list = ##class(Shutter.Store.CaseToken).Map(case)
    Return ..MaskNode(case, answer, list)
}

/// A chain's outcome with the identifiers of each of its cases replaced; when one can't be learnt, the words stay in IRIS.
ClassMethod ChainText(text As %String, items As %DynamicArray) As %String [ Private ]
{
    If (text = "") || '$ISOBJECT(items) Return text
    Set it = items.%GetIterator()
    While it.%GetNext(, .item) {
        Set case = ##class(Shutter.Store.Case).ByCaseId(item.%Get("caseId"))
        If '$ISOBJECT(case) || (..Learn(case, {"text": (text)}) '= "") Return "The outcome's words stay in IRIS: the identifiers of case " _ item.%Get("caseId") _ " can't be read"
        Set text = ..MaskText(text, ##class(Shutter.Store.CaseToken).Map(case))
    }
    Return text
}

/// The case's identifiers learnt, or why they could not be. The map only grows, and a token once given stays.
ClassMethod Learn(case As Shutter.Store.Case, answer As %DynamicObject) As %String [ Private ]
{
    Set why = ""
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
        // What the texts themselves name: another visit of the patient, or a bed's occupant, that no evidence row holds.
        Set known.said = []
        Do ..Said(answer, known.said)
        Set sc = ##class(Shutter.Util.ModelView).Learn(case, known)
        If $$$ISERR(sc) Set why = "The case's message can't be read for the identifiers to replace, so its texts stay in IRIS" Quit
        If ##class(Shutter.Util.ModelView).Reduce(case, {}).%IsDefined("error") Set why = "The case's identifiers have no tokens, so its texts stay in IRIS"
    } Catch ex {
        Set why = "The case's identifiers could not be read, so its texts stay in IRIS"
    }
    Quit why
}

/// The visit and patient numbers an answer's texts name, as Shutter writes them (an operation key; "encounter X", "visit
/// X", "belongs to X", "patient X"), one object each for the model view to learn. A value with no digit is a word, not a
/// number, and a case's or an incident's own id is left.
ClassMethod Said(node As %DynamicAbstractObject, out As %DynamicArray) [ Private ]
{
    Set iter = node.%GetIterator()
    While iter.%GetNext(.key, .value) {
        If $ISOBJECT(value) Do ..Said(value, out) Continue
        Continue:node.%GetTypeOf(key)'="string"
        Set pos = 1
        For {
            Set at = $LOCATE(value, "(?i)\b(encounter|visit|patient|belongs to)(?: number| id)? ([A-Za-z0-9][A-Za-z0-9_./-]*)", pos, after, found)
            Quit:at=0
            Set pos = after
            Set word = $ZCONVERT($PIECE(found, " ", 1), "L"), number = $ZSTRIP($PIECE(found, " ", *), ">", "./-")
            Continue:(number'?.E1N.E)||(number?1(1"C-",1"I-")1.N)
            If (word = "encounter") || (word = "visit") { Do out.%Push({"encounter_id": (number)}) } Else { Do out.%Push({"patient_id": (number)}) }
        }
        If $LENGTH(value, "^") > 4 {
            For i = 1:1:$LENGTH(value, " ") {
                Set word = $PIECE(value, " ", i)
                If $LENGTH(word, "^") > 4 Do out.%Push({"operation_key": (word)})
            }
        }
    }
}

/// An answer with every string outside FIXEDKEYS masked, and every number of five digits or more that is an identifier
/// (a version or a count is short).
ClassMethod MaskNode(case As Shutter.Store.Case, node As %DynamicAbstractObject, list As %List) As %DynamicAbstractObject [ Private ]
{
    Set isArray = node.%IsA("%DynamicArray"), out = $SELECT(isArray: [], 1: {}), iter = node.%GetIterator()
    While iter.%GetNext(.key, .value) {
        Set type = node.%GetTypeOf(key)
        If $ISOBJECT(value) {
            Set value = ..MaskNode(case, value, list)
        } ElseIf (type = "string") && (isArray || '(..#FIXEDKEYS [ ("," _ key _ ","))) {
            Set value = ..MaskText(value, list)
        } ElseIf (type = "number") && ($LENGTH(value) > 4) {
            For i = 1:1:$LISTLENGTH(list) { If $LIST($LIST(list, i), 2) = value Set value = $LIST($LIST(list, i), 1), type = "string" Quit }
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

/// A text with each identifier of the map replaced by its token, as the model view does it (whatever its case from three
/// characters), then any ten-digit number left, written as an NHS number is.
ClassMethod MaskText(text As %String, list As %List) As %String [ Private ]
{
    If text = "" Quit text
    For i = 1:1:$LISTLENGTH(list) {
        Set one = $LIST(list, i)
        Set text = ##class(Shutter.Util.ModelView).ReplaceBounded(text, $LIST(one, 2), $LIST(one, 1), $LENGTH($LIST(one, 2)) > 2)
    }
    Set pos = 1
    For {
        Set at = $LOCATE(text, "(?<![A-Za-z0-9.-])[0-9]{3}[ -]?[0-9]{3}[ -]?[0-9]{4}(?![A-Za-z0-9-])", pos, after)
        Quit:at=0
        Set text = $EXTRACT(text, 1, at - 1) _ "(number withheld)" _ $EXTRACT(text, after, *), pos = at + 17
    }
    Quit text
}

ClassMethod Withheld(case As Shutter.Store.Case, why As %String) As %DynamicObject [ Private ]
{
    Return {"caseId": (case.CaseId), "error": "identifiers_not_known", "detail": (why)}
}

/// One of the board's evidence tools (Shutter.Tools.Evidence, the AI Hub build's), as it answers a board member.
ClassMethod Evidence(tool As %String, case As Shutter.Store.Case) As %DynamicObject [ Private ]
{
    If '##class(%Dictionary.CompiledClass).%ExistsId("Shutter.Tools.Evidence") Return {"caseId": (case.CaseId), "error": "not_available", "detail": "The evidence tools are part of the AI Hub build"}
    Set why = ..Learn(case, {})
    If why '= "" Return ..Withheld(case, why)
    Return $CLASSMETHOD("Shutter.Tools.Evidence", tool, case.CaseId)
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
