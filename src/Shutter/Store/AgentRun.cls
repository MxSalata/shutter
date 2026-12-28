/// One run of a board member (an agent) on a snapshot, as the bridge reported it: status, model,
/// tokens, cost, time, and where the full transcript and the tool calls are.
Class Shutter.Store.AgentRun Extends (%Persistent, %JSON.Adaptor)
{

/// The case the run was for; empty only for the run that answered a question about a page (QuestionId P-nnnnnn, CONTRACTS
/// 14.6), which has no case and is still counted by the day's budget and the costs page.
Property Case As Shutter.Store.Case(%JSONFIELDNAME = "caseId", %JSONREFERENCE = "ID");

Index CaseIdx On Case;

Property Snapshot As Shutter.Store.Snapshot(%JSONFIELDNAME = "snapshotId", %JSONREFERENCE = "ID");

/// specialist, coordinator or generalist.
Property Role As %String(%JSONFIELDNAME = "role", MAXLEN = 32);

/// The library member that ran, for example conformance.
Property MemberCode As %String(%JSONFIELDNAME = "memberCode", MAXLEN = 32);

Property AgentClass As %String(%JSONFIELDNAME = "agentClass", MAXLEN = 200);

Property ConfigVersion As %String(%JSONFIELDNAME = "configVersion", MAXLEN = 32);

/// live, record, replay or rules.
Property Mode As %String(%JSONFIELDNAME = "mode", MAXLEN = 16);

Property Model As %String(%JSONFIELDNAME = "model", MAXLEN = 100);

Property ProviderConfig As %String(%JSONFIELDNAME = "providerConfig", MAXLEN = 100);

/// ok, schema_failed, budget_exceeded, timeout, model_error, denied, loop_detected, no_record, refused, error.
Property Status As %String(%JSONFIELDNAME = "status", MAXLEN = 32);

Property StartedAt As %String(%JSONFIELDNAME = "startedAt", MAXLEN = 30);

Property DurationMs As %Integer(%JSONFIELDNAME = "durationMs");

Property PromptTokens As %Integer(%JSONFIELDNAME = "promptTokens");

Property CompletionTokens As %Integer(%JSONFIELDNAME = "completionTokens");

Property CacheReadTokens As %Integer(%JSONFIELDNAME = "cacheReadTokens");

Property CacheCreationTokens As %Integer(%JSONFIELDNAME = "cacheCreationTokens");

Property Iterations As %Integer(%JSONFIELDNAME = "iterations");

Property ToolCallCount As %Integer(%JSONFIELDNAME = "toolCallCount");

/// The persisted conversation (the agent session id in the aihub module), when there is one.
Property SessionId As %String(%JSONFIELDNAME = "sessionId", MAXLEN = 50);

/// The production message that carried the request: the Visual Trace link for this run.
Property EnsMessageId As %String(%JSONFIELDNAME = "ensMessageId", MAXLEN = 20);

/// The structured result the agent submitted (findings or a plan), as JSON.
Property ResultJSON As %String(%JSONFIELDNAME = "result", MAXLEN = "");

/// The agent's final text, if any.
Property Content As %String(%JSONFIELDNAME = "content", MAXLEN = "");

Property Error As %String(%JSONFIELDNAME = "error", MAXLEN = 2000);

/// Estimated cost in US dollars from Shutter.Store.ModelPrice.
Property CostUSD As %Numeric(%JSONFIELDNAME = "costUsd", SCALE = 6);

/// The question this run answered (Shutter.Store.CaseQuestion, CONTRACTS 14.2), or empty for an investigation's run.
Property QuestionId As %String(%JSONFIELDNAME = "questionId", MAXLEN = 32);

/// Who asked for the run (v1.34): a question's asker, a judge who convened the board; "system" for the feed's own.
Property RequestedBy As %String(%JSONFIELDNAME = "requestedBy", MAXLEN = 100);

/// When the run started, to the millisecond (v1.35), so the case page can draw the run's timeline against its tool calls.
Property StartedAtMs As %String(%JSONFIELDNAME = "startedAtMs", MAXLEN = 30);

/// AI Hub's own counters (v1.35): milliseconds inside the model's calls, milliseconds inside the tools, reasoning tokens.
Property LlmMs As %Integer(%JSONFIELDNAME = "llmMs");

Property ToolMs As %Integer(%JSONFIELDNAME = "toolMs");

Property ReasoningTokens As %Integer(%JSONFIELDNAME = "reasoningTokens");

/// Why the run was made when it was not for a case or a question: "diagnostic" for the SQL diagnostic AIHub.TestRun
/// (R145-04), which has no case and no question, so no case's runs, events or counts read it while the day's budget and
/// GET /costs count its cost. Empty for every other run. Not in the JSON: no route lists such a row as a case's run.
Property Purpose As %String(%JSONINCLUDE = "none", MAXLEN = 16);

Index QuestionIdx On QuestionId;

/// Record a run from the bridge's response. A run that answered a question names it (questionId).
/// The newest run that reached a model (live or record, not the API mimic; v1.35): {at, status, member, model, mode}, or "" when
/// none has. The Doctor and the health route show it beside the configured mode, so a capped or failing afternoon is
/// visible as what was last observed, not only as what is configured.
ClassMethod LastLive() As %DynamicObject
{
    Set at = "", status = "", member = "", model = "", mode = ""
    &sql(SELECT TOP 1 StartedAt, Status, MemberCode, Model, Mode INTO :at, :status, :member, :model, :mode FROM Shutter_Store.AgentRun WHERE Mode IN ('live', 'record') AND Model <> 'mock' ORDER BY ID DESC)
    If (SQLCODE '= 0) || (at = "") Quit ""
    Set o = {}
    Set o.at = at, o.status = status, o.member = member, o.model = ##class(Shutter.Util.Secret).CleanModel(model), o.mode = mode
    Quit o
}

/// Record a diagnostic run (R145-04, Shutter.Bridge.Runner.Diagnostic): who asked, the member, mode, model, status,
/// tokens, time and cost, with Purpose "diagnostic" and no case, no snapshot and no question, so the day's spend and the
/// asker's share count it and no case reads it. The answer itself is not kept: the caller has it.
ClassMethod FromDiagnostic(memberCode As %String, response As Shutter.Bridge.Msg.AgentResponse, Output run As Shutter.Store.AgentRun) As %Status
{
    Set run = ..%New()
    Set run.Purpose = "diagnostic", run.MemberCode = memberCode
    Set run.AgentClass = response.AgentClass, run.ConfigVersion = response.ConfigVersion
    Set run.Mode = response.Mode, run.Model = ##class(Shutter.Util.Secret).CleanModel(response.Model), run.ProviderConfig = ##class(Shutter.Util.Secret).Clean(response.ProviderConfig)
    Set run.Status = response.Status, run.StartedAt = response.StartedAt, run.StartedAtMs = response.StartedAtMs, run.DurationMs = response.DurationMs
    Set run.PromptTokens = response.PromptTokens, run.CompletionTokens = response.CompletionTokens
    Set run.CacheReadTokens = response.CacheReadTokens, run.CacheCreationTokens = response.CacheCreationTokens
    Set run.Iterations = response.Iterations, run.ToolCallCount = response.ToolCalls, run.SessionId = response.SessionId
    Set run.RequestedBy = response.RequestedBy, run.LlmMs = response.LlmMs, run.ToolMs = response.ToolMs, run.ReasoningTokens = response.ReasoningTokens
    Set run.Error = $EXTRACT(response.Error, 1, 2000)
    // Priced as every run is: a replay or a run the API mimic answered costs 0.
    Set run.CostUSD = ..CostOf(response)
    Quit run.%Save()
}

/// What a run cost, as its row records it: one formula for every writer of a run's cost (FromResponse, FromDiagnostic,
/// Shutter.Store.Review StoreAgent) and for the Agent item, which holds it in the run's reservation until the row is saved
/// (Shutter.Util.Budget Hold). A replayed run spends nothing: its tokens are the recording's, kept for the record, and cost
/// 0. Nor does a run the API mimic answered (model mock): its tokens are estimates and no model was called. Any other run
/// is priced by ModelPrice; "" when its model has no price.
ClassMethod CostOf(response As Shutter.Bridge.Msg.AgentResponse) As %String
{
    Quit $SELECT(response.Mode = "replay": 0, response.Model = "mock": 0, 1: ##class(Shutter.Store.ModelPrice).Cost(response.Model, response.PromptTokens, response.CompletionTokens, response.CacheReadTokens, response.CacheCreationTokens))
}

ClassMethod FromResponse(case As Shutter.Store.Case, snapshot As Shutter.Store.Snapshot, role As %String, memberCode As %String, response As Shutter.Bridge.Msg.AgentResponse, ensMessageId As %String, Output run As Shutter.Store.AgentRun, questionId As %String = "") As %Status
{
    Set run = ..%New()
    Set run.QuestionId = questionId
    // By id, not the caller's copy, as Snapshot.Begin does: a save of the run never writes the case whole. A page
    // question's run has no case (CONTRACTS 14.6).
    If $ISOBJECT(case) Do run.CaseSetObjectId(case.%Id())
    If $ISOBJECT(snapshot) Set run.Snapshot = snapshot
    Set run.Role = role, run.MemberCode = memberCode
    Set run.AgentClass = response.AgentClass, run.ConfigVersion = response.ConfigVersion
    // A key typed into the item's Model or ProviderConfig is stored as "hidden" (Shutter.Util.Secret).
    Set run.Mode = response.Mode, run.Model = ##class(Shutter.Util.Secret).CleanModel(response.Model), run.ProviderConfig = ##class(Shutter.Util.Secret).Clean(response.ProviderConfig)
    Set run.Status = response.Status, run.StartedAt = response.StartedAt, run.DurationMs = response.DurationMs
    Set run.PromptTokens = response.PromptTokens, run.CompletionTokens = response.CompletionTokens
    Set run.CacheReadTokens = response.CacheReadTokens, run.CacheCreationTokens = response.CacheCreationTokens
    Set run.Iterations = response.Iterations, run.ToolCallCount = response.ToolCalls
    Set run.SessionId = response.SessionId, run.EnsMessageId = ensMessageId
    Set run.RequestedBy = response.RequestedBy
    Set run.StartedAtMs = response.StartedAtMs, run.LlmMs = response.LlmMs, run.ToolMs = response.ToolMs, run.ReasoningTokens = response.ReasoningTokens
    // The run is read by people inside IRIS: the case's tokens become the identifiers again (T27).
    // A page question's run saw no case and no tokens: its texts are kept as they came.
    If $ISOBJECT(case) {
        Set run.ResultJSON = ##class(Shutter.Util.ModelView).RestoreJSON(case, response.ResultJSON)
        Set run.Content = ##class(Shutter.Util.ModelView).RestoreText(case, response.Content)
        Set run.Error = ##class(Shutter.Util.ModelView).RestoreText(case, response.Error)
    } Else {
        Set run.ResultJSON = response.ResultJSON, run.Content = response.Content, run.Error = $EXTRACT(response.Error, 1, 2000)
    }
    // A replayed run spends nothing, nor does a run the API mimic answered (CostOf).
    Set run.CostUSD = ..CostOf(response)
    Set sc = run.%Save()
    // The row carries the run's cost now: the reservation the Agent item held for it under the request's message goes
    // (Shutter.Util.Budget Recorded), so the cost counted as reserved until here and as spent from here.
    If $$$ISOK(sc) Do ##class(Shutter.Util.Budget).Recorded(ensMessageId)
    Quit sc
}

Storage Default
{
<Data name="AgentRunDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>Case</Value>
</Value>
<Value name="3">
<Value>Snapshot</Value>
</Value>
<Value name="4">
<Value>Role</Value>
</Value>
<Value name="5">
<Value>MemberCode</Value>
</Value>
<Value name="6">
<Value>AgentClass</Value>
</Value>
<Value name="7">
<Value>ConfigVersion</Value>
</Value>
<Value name="8">
<Value>Mode</Value>
</Value>
<Value name="9">
<Value>Model</Value>
</Value>
<Value name="10">
<Value>ProviderConfig</Value>
</Value>
<Value name="11">
<Value>Status</Value>
</Value>
<Value name="12">
<Value>StartedAt</Value>
</Value>
<Value name="13">
<Value>DurationMs</Value>
</Value>
<Value name="14">
<Value>PromptTokens</Value>
</Value>
<Value name="15">
<Value>CompletionTokens</Value>
</Value>
<Value name="16">
<Value>CacheReadTokens</Value>
</Value>
<Value name="17">
<Value>CacheCreationTokens</Value>
</Value>
<Value name="18">
<Value>Iterations</Value>
</Value>
<Value name="19">
<Value>ToolCallCount</Value>
</Value>
<Value name="20">
<Value>SessionId</Value>
</Value>
<Value name="21">
<Value>EnsMessageId</Value>
</Value>
<Value name="22">
<Value>ResultJSON</Value>
</Value>
<Value name="23">
<Value>Content</Value>
</Value>
<Value name="24">
<Value>Error</Value>
</Value>
<Value name="25">
<Value>CostUSD</Value>
</Value>
<Value name="26">
<Value>QuestionId</Value>
</Value>
<Value name="27">
<Value>RequestedBy</Value>
</Value>
<Value name="28">
<Value>StartedAtMs</Value>
</Value>
<Value name="29">
<Value>LlmMs</Value>
</Value>
<Value name="30">
<Value>ToolMs</Value>
</Value>
<Value name="31">
<Value>ReasoningTokens</Value>
</Value>
<Value name="32">
<Value>Purpose</Value>
</Value>
</Data>
<DataLocation>^Shutter.Store.AgentRunD</DataLocation>
<DefaultData>AgentRunDefaultData</DefaultData>
<IdLocation>^Shutter.Store.AgentRunD</IdLocation>
<IndexLocation>^Shutter.Store.AgentRunI</IndexLocation>
<StreamLocation>^Shutter.Store.AgentRunS</StreamLocation>
<Type>%Storage.Persistent</Type>
}
}
