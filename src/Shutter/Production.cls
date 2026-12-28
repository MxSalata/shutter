Include Ensemble

/// The Shutter production: the ADT feed to the downstream system, and the recovery side that opens
/// and works cases. Paths and the downstream system's address come from system default settings written by
/// Shutter.Setup, so this definition carries none. The agent items default to replay so that the
/// production runs without a model; the aihub module's installer switches them to live.
Class Shutter.Production Extends Ens.Production
{

/// The connector item that delivers to the downstream system (the demo bed-management system): the receiver that
/// the feed, the case workflow, evidence, verification and the blind-resend preview use when nothing names another.
Parameter RECEIVER = "Downstream Out";

/// When the container's environment carries a provider key (ANTHROPIC_API_KEY or OPENAI_API_KEY; SHUTTER_PROVIDER
/// chooses between them, Shutter.Setup.EnvironmentProvider) and the provider configuration is
/// not there yet, was written from another key or for the other provider (the .env changed), or lost its wallet
/// secret or its Config Store configuration (a container recreated on the same volume: the record is in the volume,
/// the secret in the instance), write it, so live agents need no manual step. A SHUTTER_PROVIDER that names a provider
/// with no key, or one the install does not configure, is logged and changes nothing. Replay mode needs
/// nothing. The mode SHUTTER_AGENT_MODE names is recorded, and a refusal logged; the API mimic's switch, when set, is logged too. The knowledge files (block reasons,
/// catalogue, site profile seed, recordings) are re-read when they changed since the last start: a
/// rebuilt image brings its knowledge to the data the volume kept.
ClassMethod OnStart(pTimeStarted As %String) As %Status
{
    // Nothing here stops the start: a failure is written to the event log, and the production runs without what
    // failed (no provider configured from the environment, or the knowledge as last read).
    // In a container, the production starts with the instance, after the two known startup alerts are
    // logged: clear them here, so Docker's health check shows the instance's real state.
    Try {
        // It catches its own errors and answers "error: ..." rather than throw.
        Set r = ##class(Shutter.Setup).ClearStartupAlerts()
        If $EXTRACT(r, 1, 6) = "error:" $$$LOGWARNING("Clearing the startup alerts failed: " _ r)
    } Catch ex {
        $$$LOGWARNING("Clearing the startup alerts failed: " _ ex.DisplayString())
    }
    Try {
        Set provider = ##class(Shutter.Setup).EnvironmentProvider(.key, .model, .problem)
        If problem '= "" {
            $$$LOGWARNING("The model provider was not configured from the environment: " _ problem)
        } ElseIf (provider '= "") && ##class(Shutter.Setup).ProviderNeedsRewrite(key, .reason, 1, provider) {
            Set r = ##class(Shutter.Setup).ConfigureProvider(key, model, provider)
            Set variable = ##class(Shutter.Setup).ProviderFact(provider, "variable")
            If $EXTRACT(r, 1, 3) '= "ok:" {
                $$$LOGWARNING("The model provider was not configured from " _ variable _ " (" _ reason _ "): " _ r)
            } Else {
                $$$LOGINFO("The model provider was configured from " _ variable _ " (" _ reason _ "): " _ r)
            }
        }
        // A mode set by hand (record, for the recordings) survives a restart: only an environment that names one
        // changes it. An answer other than the mode asked for (a refusal: record while the API mimic is on; or a word
        // that is no mode, which leaves auto to decide) is logged, since the environment's word was not applied.
        Set wanted = $SYSTEM.Util.GetEnviron("SHUTTER_AGENT_MODE")
        If wanted '= "" {
            Set r = ##class(Shutter.Setup).RecordAgentMode(wanted)
            If r '= $ZCONVERT($ZSTRIP(wanted, "<>W"), "L") $$$LOGWARNING("SHUTTER_AGENT_MODE=" _ wanted _ " was not applied: " _ $SELECT(r = "auto": "not a mode, so auto decides", 1: r))
        }
        // The API mimic's switch (tests/mock, a test fixture that answers every live run without a model) at the start:
        // it counts on a demo instance only, a site ignores it, and either way an operator should know it is set.
        Set switch = $GET(^Shutter.Config("aihub", "mock"))
        If switch '= "" {
            If $GET(^Shutter.Config("demo")) {
                $$$LOGWARNING("The API mimic's switch is set (" _ switch _ "): every agent item set to auto runs live through the mimic, with no model and at no cost, until Shutter.Mock.Setup_Disable() removes it")
            } Else {
                $$$LOGWARNING("The API mimic's switch is set (" _ switch _ ") on an instance that is not a demo, so it is ignored and the agents run as the instance says; Shutter.Mock.Setup_Disable() removes it")
            }
        }
    } Catch ex {
        $$$LOGWARNING("The model provider setup failed: " _ ex.DisplayString())
    }
    Try {
        // The container's environment (v1.34): the model budget, the public demo's logins and the live hospital, as .env
        // says, so `docker compose up` needs no build argument for them; a variable that is empty leaves its setting alone.
        Set applied = ##class(Shutter.Setup).ApplyEnvironment(120)
        If applied [ """errors""" {
            $$$LOGWARNING("The environment was applied in part: " _ applied)
        } ElseIf applied '= "{}" {
            $$$LOGINFO("The environment was applied: " _ applied)
        }
    } Catch ex {
        $$$LOGWARNING("Applying the environment failed: " _ ex.DisplayString())
    }
    Try {
        Set r = ##class(Shutter.Setup).RefreshKnowledge()
        // A file that failed reads "error: ...", and a search collection that failed to build "unavailable: ..." or
        // "failed: ..." (Shutter.Knowledge.Library's BuildAll).
        If (r [ """error") || (r [ """unavailable: ") || (r [ """failed: ") $$$LOGERROR("Re-reading the knowledge files failed in part: " _ r)
    } Catch ex {
        $$$LOGERROR("Re-reading the knowledge files failed: " _ ex.DisplayString())
    }
    Try {
        // The cases a stop left in a working state: each gets a note saying the production started while it was there,
        // and that an approver can abandon it if it does not move on (Shutter.Store.Case.MarkOpenAtStart). Marking only:
        // a clean stop and start resumes the work in flight, so nothing here closes a case.
        Set n = ##class(Shutter.Store.Case).MarkOpenAtStart()
        If n > 0 $$$LOGINFO("The production started with " _ n _ " case" _ $SELECT(n = 1: "", 1: "s") _ " in a working state; each carries a note, and an approver can abandon one that does not move on within " _ ##class(Shutter.Store.Case).AbandonAfterMinutes() _ " minutes (POST /cases/{id}/abandon)")
    } Catch ex {
        $$$LOGWARNING("Noting the cases in a working state failed: " _ ex.DisplayString())
    }
    Quit $$$OK
}

XData ProductionDefinition
{
<Production Name="Shutter.Production" TestingEnabled="true" LogGeneralTraceEvents="true">
  <Description>Shutter: supervised recovery for IRIS Interoperability. A failed message is a case, not a retry.</Description>
  <ActorPoolSize>1</ActorPoolSize>
  <Item Name="ADT In" Category="Feed" ClassName="EnsLib.HL7.Service.FileService" PoolSize="1" Enabled="true" Foreground="false" Comment="Synthetic ADT messages, one per file" LogTraceEvents="true" Schedule="">
    <Setting Target="Adapter" Name="FileSpec">*.hl7</Setting>
    <Setting Target="Adapter" Name="CallInterval">1</Setting>
    <Setting Target="Adapter" Name="DeleteFromServer">1</Setting>
    <Setting Target="Host" Name="TargetConfigNames">ADT to Downstream,ADT to Records</Setting>
    <Setting Target="Host" Name="MessageSchemaCategory">2.5.1</Setting>
    <Setting Target="Host" Name="AckMode">Never</Setting>
    <Setting Target="Host" Name="UseAckCommitCodes">0</Setting>
  </Item>
  <Item Name="HL7 Index" Category="Feed" ClassName="Shutter.Index.Indexer" PoolSize="1" Enabled="true" Foreground="false" Comment="The exact index of the watched HL7 traffic: one row per message with the visit number, patient, event, time, location, operation key and route, filled a few seconds behind the feed" LogTraceEvents="false" Schedule="">
    <Setting Target="Adapter" Name="CallInterval">5</Setting>
    <Setting Target="Adapter" Name="Routes">ADT In,Case Intake,Other Route In</Setting>
  </Item>
  <Item Name="Case Releaser" Category="Recovery" ClassName="Shutter.Operation.Releaser" PoolSize="1" Enabled="true" Foreground="false" Comment="Releases the cases no other host can: those waiting on a message a watched production has since delivered, and those held for a schema that is loaded now; one sweep every few seconds, each with candidates recorded as a run" LogTraceEvents="false" Schedule="">
    <Setting Target="Adapter" Name="CallInterval">5</Setting>
  </Item>
  <Item Name="Receiver Watch" Category="Recovery" ClassName="Shutter.Operation.ReceiverWatch" PoolSize="1" Enabled="true" Foreground="false" Comment="Reads what the engine shows about each receiver the site profile watches, and opens one outage per receiver; it opens no connection, sends nothing, and does nothing with no watch block" LogTraceEvents="false" Schedule="">
    <Setting Target="Adapter" Name="CallInterval">5</Setting>
  </Item>
  <Item Name="Group Watch" Category="Recovery" ClassName="Shutter.Operation.GroupWatch" PoolSize="1" Enabled="true" Foreground="false" Comment="Gathers the messages that share a problem into one group: refusals with one cause, messages the application never answered, failures with no case; it sends nothing, changes no case, and does nothing until the site profile turns a part on" LogTraceEvents="false" Schedule="">
    <Setting Target="Adapter" Name="CallInterval">10</Setting>
  </Item>
  <Item Name="Engine Resend" Category="Recovery" ClassName="Shutter.Operation.EngineResend" PoolSize="1" Enabled="true" Foreground="false" Comment="Sends again, one at a time through the engine, the messages of a receiver's outage that a person approved; it does nothing until an approval, and only at a receiver whose profile entry says engine_resend" LogTraceEvents="false" Schedule="">
    <Setting Target="Adapter" Name="CallInterval">2</Setting>
  </Item>
  <Item Name="ADT to Downstream" Category="Feed" ClassName="Shutter.Process.ADTToWard" PoolSize="1" Enabled="true" Foreground="false" Comment="Builds the downstream operation, delivers it, opens a case on failure" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Downstream Out" Category="Feed,Recovery" ClassName="Shutter.Operation.Ward" PoolSize="1" Enabled="true" Foreground="false" Comment="The one connector to the downstream system (the demo bed-management system): feed, rehearsals and recovery writes" LogTraceEvents="true" Schedule="">
    <Setting Target="Adapter" Name="Credentials">DownstreamAPI</Setting>
    <Setting Target="Adapter" Name="ResponseTimeout">15</Setting>
    <Setting Target="Adapter" Name="ConnectTimeout">5</Setting>
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
  </Item>
  <Item Name="ADT to Records" Category="Feed" ClassName="Shutter.Process.ADTToWard" PoolSize="1" Enabled="true" Foreground="false" Comment="The same feed to the demo patient records system (category history_of_record): builds the operation, delivers it to Records Out, opens a case on failure" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="WardTarget">Records Out</Setting>
  </Item>
  <Item Name="Records Out" Category="Feed,Recovery" ClassName="Shutter.Operation.Ward" PoolSize="1" Enabled="true" Foreground="false" Comment="The connector to the demo patient records system (the second demo receiver, /records/api): feed, rehearsals and recovery writes" LogTraceEvents="true" Schedule="">
    <Setting Target="Adapter" Name="Credentials">DownstreamAPI</Setting>
    <Setting Target="Adapter" Name="ResponseTimeout">15</Setting>
    <Setting Target="Adapter" Name="ConnectTimeout">5</Setting>
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
  </Item>
  <Item Name="Escalation Mail" Category="Recovery" ClassName="Shutter.Operation.EscalationMail" PoolSize="1" Enabled="true" Foreground="false" Comment="Escalation emails a person reviewed: through the site's mail server, or as .eml files under the output folder when no server is set" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
  </Item>
  <Item Name="Case Workflow" Category="Recovery" ClassName="Shutter.Process.CaseWorkflow" PoolSize="1" Enabled="true" Foreground="false" Comment="One instance per case: evidence, the board, the gate, approval, execution, verification" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="SettleSeconds">15</Setting>
  </Item>
  <Item Name="Case Review" Category="Recovery" ClassName="Shutter.Process.Review" PoolSize="1" Enabled="true" Foreground="false" Comment="One instance per production review: the read-only sweep of a production's settings, errors and failures over a window, stored, then the review agent's ranking of the findings" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Failure Census" Category="Recovery" ClassName="Shutter.Operation.FailureCensus" PoolSize="1" Enabled="true" Foreground="false" Comment="On demand, or on the site profile's schedule, and off unless the profile turns it on: compares a watched receiver's failed deliveries with the cases. It reads, reports and groups what has no case, and never opens a case or sends anything" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Case Question" Category="Recovery" ClassName="Shutter.Process.Question" PoolSize="1" Enabled="true" Foreground="false" Comment="One instance per question about a case: the Explain agent, or the board's members and then the coordinator, asked through the Agent Board item with the case's model view and the what-if facts; the answer checked against them before it is stored; nothing written" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Case Intake" Category="Recovery" ClassName="Shutter.Process.Intake" PoolSize="1" Enabled="true" Foreground="false" Comment="A failed delivery another production reported through POST /api/shutter/intake: stores Shutter's own copy of the message, maps it and opens the case through the case workflow" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Case Intake Store" Category="Recovery" ClassName="Shutter.Operation.IntakeStore" PoolSize="1" Enabled="true" Foreground="false" Comment="Receives the intake's copy of the HL7 message, so it has a message header in this namespace for the evidence, the model view and the index" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Incident Workflow" Category="Recovery" ClassName="Shutter.Process.IncidentWorkflow" PoolSize="1" Enabled="true" Foreground="false" Comment="One instance per incident: the quiet period, chains per encounter, the plan and its approval, the ordered release through each case's own dispatch" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Evidence Collector" Category="Recovery" ClassName="Shutter.Operation.Evidence" PoolSize="1" Enabled="true" Foreground="false" Comment="An immutable snapshot of the message store, the downstream system's state and receipts, and the route" LogTraceEvents="true" Schedule="">
    <Setting Target="Adapter" Name="Credentials">DownstreamAPI</Setting>
    <Setting Target="Adapter" Name="ResponseTimeout">15</Setting>
    <Setting Target="Adapter" Name="ConnectTimeout">5</Setting>
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
    <Setting Target="Host" Name="FreshSeconds">3600</Setting>
  </Item>
  <Item Name="Agent Conformance" Category="Board" ClassName="Shutter.Bridge.Operation.Agent" PoolSize="1" Enabled="true" Foreground="false" Comment="Conformance specialist" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="AgentClass">Shutter.Agent.Conformance</Setting>
    <Setting Target="Host" Name="Mode">auto</Setting>
  </Item>
  <Item Name="Agent Encounter" Category="Board" ClassName="Shutter.Bridge.Operation.Agent" PoolSize="1" Enabled="true" Foreground="false" Comment="Encounter integrity specialist" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="AgentClass">Shutter.Agent.Encounter</Setting>
    <Setting Target="Host" Name="Mode">auto</Setting>
  </Item>
  <Item Name="Agent Impact" Category="Board" ClassName="Shutter.Bridge.Operation.Agent" PoolSize="1" Enabled="true" Foreground="false" Comment="Impact analysis specialist" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="AgentClass">Shutter.Agent.Impact</Setting>
    <Setting Target="Host" Name="Mode">auto</Setting>
  </Item>
  <Item Name="Agent Coordinator" Category="Board" ClassName="Shutter.Bridge.Operation.Agent" PoolSize="1" Enabled="true" Foreground="false" Comment="The coordinator: one plan from the findings" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="AgentClass">Shutter.Agent.Coordinator</Setting>
    <Setting Target="Host" Name="Mode">auto</Setting>
  </Item>
  <Item Name="Agent Board" Category="Board" ClassName="Shutter.Bridge.Operation.Agent" PoolSize="1" Enabled="true" Foreground="false" Comment="Any library member whose request names its agent class; the single investigator runs here" LogTraceEvents="true" Schedule="">
    <Setting Target="Host" Name="Mode">auto</Setting>
  </Item>
  <Item Name="Gate" Category="Recovery" ClassName="Shutter.Operation.Gate" PoolSize="1" Enabled="true" Foreground="false" Comment="The deterministic checks: pass, block or unknown per check" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Shutter Approvers" Category="Recovery" ClassName="EnsLib.Workflow.Operation" PoolSize="1" Enabled="true" Foreground="false" Comment="Approval tasks for the Workflow role of the same name" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Shutter API" Category="Recovery" ClassName="Shutter.Service.API" PoolSize="0" Enabled="true" Foreground="false" Comment="Requests the REST API sends into the production, so that they show in the trace" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Other Route In" Category="Demo" ClassName="Shutter.Scenarios.Route" PoolSize="0" Enabled="true" Foreground="false" Comment="S14's route: a message on a route whose delivery Shutter does not watch, seen only by the index" LogTraceEvents="false" Schedule="">
    <Setting Target="Host" Name="TargetConfigName">Case Intake Store</Setting>
  </Item>
  <Item Name="Site Feed In" Category="Demo" ClassName="Shutter.Scenarios.Route" PoolSize="0" Enabled="true" Foreground="false" Comment="S26's feed: a site's messages whose schema, named in MSH-12, may not be loaded here" LogTraceEvents="false" Schedule="">
    <Setting Target="Host" Name="TargetConfigName">ADT to Downstream</Setting>
  </Item>
  <Item Name="Scenario Player" Category="Demo" ClassName="Shutter.Operation.ScenarioPlayer" PoolSize="1" Enabled="true" Foreground="false" Comment="Plays a demo scenario's steps in its own job, so a run never needs a new process and shows in the trace" LogTraceEvents="true" Schedule="">
  </Item>
  <Item Name="Second Parser" Category="Recovery" ClassName="Shutter.Operation.SecondParser" PoolSize="1" Enabled="true" Foreground="false" Comment="An independent HL7 parser (HAPI, Java, through PEX) asked by the Evidence Collector when IRIS cannot read a message: well-formed and of a schema this namespace lacks, or malformed and where (CONTRACTS 6.7). Its classpath is set at start from the jars pex/build.sh installed; off when shutter-pex.jar is not installed" LogTraceEvents="false" Schedule="">
    <Setting Target="Host" Name="%remoteClassname">shutter.pex.SecondParser</Setting>
    <Setting Target="Host" Name="%gatewayName">%Java Server</Setting>
  </Item>
  <Item Name="Verifier" Category="Recovery" ClassName="Shutter.Operation.Verify" PoolSize="1" Enabled="true" Foreground="false" Comment="Reads the receiver's committed history and receipts after an attempt" LogTraceEvents="true" Schedule="">
    <Setting Target="Adapter" Name="Credentials">DownstreamAPI</Setting>
    <Setting Target="Adapter" Name="ResponseTimeout">15</Setting>
    <Setting Target="Adapter" Name="ConnectTimeout">5</Setting>
    <Setting Target="Host" Name="FailureTimeout">0</Setting>
  </Item>
</Production>
}

}
