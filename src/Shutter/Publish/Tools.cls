/// The publisher's tools (docs/CONTRACTS.md, section 15, v1.35): read-only access to Shutter's cases, incidents,
/// evidence, plans and precedents for an MCP client, as an operator sees them in the app, with the patients'
/// identifiers replaced by the model view's tokens and no demographics or free text. Every public ClassMethod is a
/// stateless tool (%AI.Tool); nothing here writes anything but an audit row per call (Shutter.Store.PublishCall: the
/// tool, the case id and its version, never the answer). Shutter.Publish.Service serves them at /mcp/shutter.
Class Shutter.Publish.Tools Extends %AI.Tool
{

Property Name As %String [ InitialExpression = "Shutter publisher" ];

Property Description As %String(MAXLEN = "") [ InitialExpression = "Read-only access to Shutter's cases, incidents, evidence, plans and precedents, as an operator sees them, with the patients' identifiers replaced by tokens. Nothing here writes." ];

/// The cases, newest first: id, state, event, receiver, failure kind, times, version, incident and headline. Filter by state (for example awaiting_approval, blocked, escalated, resolved) and receiver; at most limit (200 at most).
/// state: a case state to filter by, or empty for every state
/// receiver: a receiver item name to filter by, or empty for every receiver
/// limit: how many cases at most, 20 by default
ClassMethod ListCases(state As %String = "", receiver As %String = "", limit As %Integer = 20) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).ListCases(state, receiver, limit)
}

/// One case: its public fields, its current plan (digest, disposition, summary), the approval of record, where it stands in its incident, and the precedents for its conditions at its receiver. The version lets a client see that the case changed between two reads.
/// caseId: the case identifier, for example C-000012
ClassMethod GetCase(caseId As %String) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetCase(caseId)
}

/// The case's evidence snapshot as a board member sees it: the failed operation and the failure, the message's fields and validation, the receiver's state and history for the encounter, the receipt lookup, the timeline, the route and the catalogue match. Identifiers are tokens.
/// caseId: the case identifier
ClassMethod GetEvidence(caseId As %String) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetEvidence(caseId)
}

/// How the delivery failed: the connector's answer and the operation that failed, from the evidence snapshot.
/// caseId: the case identifier
ClassMethod GetFailure(caseId As %String) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetFailure(caseId)
}

/// Every operation the feed sent for the case's encounter, in order, with its delivery outcome and whether it came later than the failed one, from the evidence snapshot.
/// caseId: the case identifier
ClassMethod GetTimeline(caseId As %String) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetTimeline(caseId)
}

/// The case's current plan with the gate's decisions on it (proposal, approval, dispatch: pass, block or unknown with reason codes) and the rehearsal's outcome.
/// caseId: the case identifier
ClassMethod GetPlan(caseId As %String) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetPlan(caseId)
}

/// The case's events, newest first: what happened, when, by whom (system, policy or a user), with the texts' identifiers as tokens; at most limit (500 at most).
/// caseId: the case identifier
/// limit: how many events at most, 50 by default
ClassMethod GetEvents(caseId As %String, limit As %Integer = 50) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetEvents(caseId, limit)
}

/// The incidents (bursts of failures to one receiver), newest first: id, receiver, state, when it opened and closed, threshold and window, the policy and who approved. Filter by state (open, classified, awaiting_approval, releasing, closed); at most limit (200 at most).
/// state: an incident state to filter by, or empty for every state
/// limit: how many incidents at most, 20 by default
ClassMethod ListIncidents(state As %String = "", limit As %Integer = 20) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).ListIncidents(state, limit)
}

/// One incident with its chains: each chain's sequence, state and policy, and its cases in order (case id, state, event). Identifiers are tokens.
/// incidentId: the incident identifier, for example I-000003
ClassMethod GetIncident(incidentId As %String) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetIncident(incidentId)
}

/// What approvers decided before on the same conditions at the same receiver as this case (the precedents): the counts, the last decision, and the rows, newest first.
/// caseId: the case identifier
ClassMethod GetPrecedents(caseId As %String) As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).GetPrecedents(caseId)
}

/// Shutter's state: the edition (aihub or core), the production and its mode, how many cases are open and awaiting approval, how many incidents are open, and the publisher's own call count today.
ClassMethod Health() As %DynamicObject
{
    Return ##class(Shutter.Publish.Answers).Health()
}

}
