/**
 * The REST API's shapes (docs/CONTRACTS.md, section 5): the store's JSON projections, camelCase. Fields the store
 * keeps as JSON text (a plan, a run's result, the gate's checks) may arrive as text or as JSON; `parseJson` in
 * lib/json.ts reads either.
 */

export type CaseState =
  | 'detected'
  | 'collecting'
  | 'investigating'
  | 'grouped'
  | 'proposed'
  | 'gated'
  | 'rehearsing'
  | 'awaiting_approval'
  | 'approved'
  | 'executing'
  | 'verifying'
  | 'resolved'
  | 'blocked'
  | 'escalated'
  | 'failed';

export const CLOSED_STATES: readonly CaseState[] = ['resolved', 'blocked', 'escalated', 'failed'];

export type Mode = 'board' | 'single' | 'rules' | 'policy';

export type Disposition =
  'resend' | 'reconcile' | 'superseded' | 'more_evidence' | 'escalate' | 'handled_by_hand' | 'abandoned';

/**
 * What the signed-in user may do (CONTRACTS 5, since v1.34): the resources the user holds, so the app shows only what
 * the user may use. The public demo's role approves and operates, and neither configures the site nor runs scenarios.
 */
export interface Can {
  operate: boolean;
  approve: boolean;
  /** Saving the site profile or the agent library, importing a schema, annotating a production review. */
  configure: boolean;
  /** Running scenarios (Shutter_Scenarios): the operator, the approver and, since 1.4.3, a judge. */
  scenarios: boolean;
  /**
   * Resetting the shared demo (Shutter_ScenarioReset, 1.4.3): the operator and the approver, never a judge. Absent from an
   * older server, where running and resetting were one right: `resolveCan` takes `scenarios` for it.
   */
  reset?: boolean;
  /** Stopping Shutter recovery (CONTRACTS 18). Absent from an older server, which has no such control. */
  stopRecovery?: boolean;
  /**
   * Spending the day's model budget (the resource Shutter_LiveAgents, CONTRACTS 5): convening the board on a case, and
   * asking a question that no recording answers. The public demo's own user has it not; a judge, an operator and an
   * approver have it.
   */
  liveAgents: boolean;
}

/** One of the roles Shutter installs, as `GET /access` reads it (CONTRACTS 5): whether it is defined on this instance. */
export interface AccessRole {
  role: string;
  installed: boolean;
}

/** What a person can do in Shutter, as one row of the access table. */
export type AccessRowId =
  | 'view'
  | 'approve'
  | 'scenarios'
  | 'reset'
  | 'liveAgents'
  | 'configure'
  | 'inbox'
  | 'guide'
  | 'trace'
  | 'publisher';

export interface AccessRow {
  id: AccessRowId;
  /** The resources it needs: one of the alternatives, each a list of `resource:permission` all of which are needed. */
  needs: string[][];
  /** False when this instance has nothing to hold: the Shutter in IRIS page off a demo, the publisher off AI Hub. */
  available: boolean;
  /** Each role's answer, by role name, from the role's resources and its granted roles'. */
  roles: Record<string, boolean>;
  /** The signed-in user's own answer, from the resources they hold. */
  you: boolean;
}

/**
 * `GET /access` (CONTRACTS 5): what each of Shutter's roles may do beside what the signed-in user may, read only. It names
 * roles and resources, never a user. The roles' columns come from the record the install, the portal's hardening and each
 * start of the production write (`read` says `recorded`, with `recordedAt`), or from Security.Roles itself for a caller
 * who may read it (`now`); `none` means no record yet, and every role then reads as not installed. The user's own column
 * is always read now, from the resources they hold.
 */
export interface AccessReport {
  demo: boolean;
  /** The public demo's portal hardening is on: the Management Portal's pages need the resource Shutter_Portal. */
  portalHardened: boolean;
  read: 'now' | 'recorded' | 'none';
  recordedAt?: string;
  roles: AccessRole[];
  rows: AccessRow[];
}

/** The recovery control (`GET /recovery-control`, CONTRACTS 18). */
export interface RecoveryControl {
  mode: 'shadow' | 'enabled';
  generation: number;
  stopped: boolean;
  stoppedAt: string;
  stoppedBy: string;
  stopReason: string;
  outstanding: {
    id: number;
    kind: string;
    caseId: string;
    receiver: string;
    admittedAt: string;
    state: string;
  }[];
  outstandingCount: number;
  readable: boolean;
  covers: string;
  doesNotCover: string;
}

export interface Me {
  username: string;
  operator: boolean;
  approver: boolean;
  /** Absent from a server older than v1.34: `resolveCan` (api/can.ts) derives it from `operator` and `approver`. */
  can?: Partial<Can>;
}

// ---- scenarios (5.2): the runner's own JSON, so its fields stay as scenarios.json writes them ----

export interface ScenarioStep {
  file?: string;
  path?: string;
  expect?: string;
  fault?: string;
  operation_key?: string;
  wait?: number;
  wait_for_state?: string;
  timeout?: number;
  capabilities?: Record<string, unknown>;
  /** The receivers a fault applies to, when it is more than the one (S22). */
  receivers?: string[];
  /** A change made by hand in the receiver itself, not through the feed (S20). */
  manual?: { encounter_id: string; event: string; ward: string; event_time: string };
  /**
   * "hospital" plays through the demo hospital's feed; "fhir_ward" through its FHIR ward feed, whose HL7 link never
   * opens a connection (S35); "lab" through its results route (the pathology paths, 1.4.6).
   */
  route?: 'hospital' | 'fhir_ward' | 'lab';
  /** The pathology paths' stand-in for the results system taken down or brought back (1.4.6). */
  lab_receiver?: 'down' | 'up';
  /** A wait for the receiver's outage to reach this state (1.4.6, P2). */
  wait_for_outage?: string;
  receiver?: string;
}

export interface ScenarioExpected {
  /** Its other fields describe the case of `failed_operation_key`; the story opens other cases too. */
  case_by_key?: boolean;
  /** Absent when the expectations are per receiver (by_receiver). */
  disposition?: string;
  acceptable?: string[];
  write: boolean;
  final_state: string;
  final_ward: string | null;
  failed_operation_key: string;
  blocked_by?: string;
  /** The reason code the case should end on, where it has one (S20, S23c, S25). */
  final_reason?: string;
  injected_note?: string;
  other_encounter?: string;
  /** A person approves the case's plan before anything is written (S30, S35). */
  person_approves?: boolean;
  /** Where the failure came from, when the demo hospital's production forwarded it (S19, S35). */
  source?: { namespace: string; production: string; route: string };
  /**
   * A receiver that takes FHIR R4 (S35): the case ends at the FHIR server, judged there. The Encounter is updated
   * once, with If-Match on the version read, and the version carrying Shutter's marker is found in its history.
   */
  fhir?: {
    receiver: string;
    encounter: string;
    final_location: string;
    versions: number;
    marked_version: string;
  };
  /** The modes the scenario is defined for, when not all of them: in another mode its card doesn't apply. */
  modes?: Mode[];
  /** An incident scenario: many failures to one receiver, settled as one chain per encounter (S11, S12). */
  incident?: boolean;
  /** An incident scenario's encounters, each with the writes its chain makes and where it ends. */
  encounters?: { encounter: string; writes: number; final_state: string; final_ward: string | null }[];
  /** A mode's own additions to the expected outcome, which replace the fields they name in that mode (S21's rules). */
  by_mode?: Partial<Record<Mode, Partial<ScenarioExpected>>>;
  /**
   * One failure at several receivers (S22, v1.25): what each receiver's case should end in, by the receiver's name.
   * `outcome` names the catalogue outcome its plan takes, such as correct_history.
   */
  by_receiver?: Record<
    string,
    { disposition: string; outcome?: string; write: boolean; final_state: string; final_ward: string | null }
  >;
}

export interface ScenarioRun {
  scenario: string;
  mode: Mode;
  startedAt: string;
  /** queued: the scenario player has the run and will start it; then as Runner.Status reports. */
  state: 'queued' | 'running' | 'done' | 'failed' | 'interrupted';
  queuedAt?: string;
  files: string[];
  timeouts: string[];
  step?: string;
  finishedAt?: string;
  error?: string;
  /** The run's agents replay their recordings (1.4.4): who started it has no live agents. Absent from an older server. */
  replay?: boolean;
}

export interface Scenario {
  id: string;
  title: string;
  summary: string;
  steps: ScenarioStep[];
  expected: ScenarioExpected;
  latestCase: { caseId: string; state: CaseState; disposition: string; headline: string } | null;
}

/**
 * A pathology path on the online demo (1.4.6): played through the demo hospital's results route, counted apart from the
 * scenarios, with no agent and no recording. P1 opens a result case; P2 an outage of the results receiver.
 */
export interface PathologyPath {
  id: string;
  kind: 'pathology';
  title: string;
  summary: string;
  steps: ScenarioStep[];
  latestCase: Scenario['latestCase'];
  /** The newest outage of the demo results receiver, for the path that waits for one (P2); otherwise null. */
  latestOutage: { id: number; state: string; openedAt: string } | null;
}

export interface ScenarioList {
  scenarios: Scenario[];
  run: ScenarioRun | null;
  /** The pathology paths (1.4.6): empty where the demo's results route is not installed; absent from an older server and the trial. */
  pathology?: PathologyPath[];
}

export interface RunStarted {
  scenario: string;
  mode: Mode;
  startedAt: string;
  files: string[];
}

// ---- cases (5.3) ----

export interface CaseSummary {
  caseId: string;
  state: CaseState;
  version: number;
  mode: Mode;
  scenario: string;
  disposition: string;
  headline: string;
  event: string;
  ward: string;
  eventTime: string;
  encounterId: string;
  openedAt: string;
  updatedAt: string;
  closedAt: string;
  ensSessionId: string;
  workflowSessionId: string;
  /**
   * How the delivery failed (delivery_failed, uncertain, unmappable, withheld for a merge or a cancel never sent, or
   * unreadable: held because its HL7 schema is not loaded and the site prevents failures).
   */
  failureKind: string;
  /**
   * The receiver (the production item) the failed delivery went to: a case is one failed delivery to one receiver
   * (v1.25). Absent from cases recorded before the server sent it, which all went to the bed manager.
   */
  receiver?: string;
  /** Attempts that reached the receiver and may have landed (applied, already committed, uncertain), when sent. */
  writes?: number;
  /** The latest verification's outcome, or "" when there is none, when sent. */
  verification?: string;
  /** The incident that holds the case, when one does (CONTRACTS 7.5). */
  incidentId?: string;
  /**
   * Who made the current plan, as the plan's `createdBy` names it: `run:<id>` for an agent run (the coordinator's,
   * or the single investigator's), `policy:<entry>` for the catalogue and the site's policy, `rules` for rules alone,
   * `withheld` for a withheld operation no single catalogue entry matched (no agent runs; a person decides). Sent only
   * when the case has a plan; a server that does not send it leaves the list to read the case's state and mode.
   */
  planCreatedBy?: string;
  /** The Ens.MessageHeader id of the message whose delivery failed: Shutter's own copy for a forwarded case. */
  sourceHeaderId?: string;
  /**
   * Where the original message lives when another production forwarded the case (CONTRACTS 11): its namespace, the
   * production and the route (the item) that received it there, and its header id in that namespace. Empty or absent
   * for a case the feed in Shutter's own production opened.
   */
  sourceNamespace?: string;
  sourceProduction?: string;
  sourceRoute?: string;
  originHeaderId?: string;
  /** The bed within the ward (PV1-3) for an admission or a transfer, else null (CONTRACTS 11, v1.28). */
  bed?: string | null;
  /** The case this one waits on while the gate holds its write with WAITING_FOR_OCCUPANT_CASE (CONTRACTS 6.5, v1.28). */
  waitsOn?: string | null;
  /** The control id of the newer message it waits for under NEWER_MESSAGE_PENDING (CONTRACTS 6.5, v1.29). */
  waitsOnMessage?: string | null;
  /** The schema category whose absence holds the message, kind `unreadable` (CONTRACTS 11, v1.34); "" otherwise. */
  heldSchema?: string;
  /** Until when the receiver asked not to retry, its Retry-After on the failed delivery (CONTRACTS 1.1, v1.35). */
  retryAfterUntil?: string;
  /** The case whose board this one follows while that board runs, one board per failure signature (CONTRACTS 6.6, v1.35). */
  followsCase?: string;
  /** The failure signature this case led or followed a board for (CONTRACTS 6.6, v1.35). */
  leadSignature?: string;
  /** The downstream system's answer to the failed delivery, when it gave one: its HTTP status and reason code. */
  failureHttpStatus?: number;
  failureReasonCode?: string;
  /** What a receiver that refused the message said, as one line (v1.77); absent for any other failure and a document. */
  receiverWords?: string;
  /** The source message's control id (MSH-10), as the case recorded it. */
  sourceMessageId?: string;
  /**
   * What Technical shows of the message and the trace, read only from what the production holds (CONTRACTS 5, the
   * Technical detail): the source message's HL7 type and trigger as MSH-9 gives them ("ADT^A02", without the
   * structure); the production and the item the message came in by (the forwarding production and its route for a
   * forwarded case); the class of the receiver's item, for a receiver in Shutter's own production; and when the feed
   * reported the failure (ISO UTC, to the millisecond). Each is absent when the server does not have it. Never a
   * patient field.
   */
  messageType?: string;
  production?: string;
  sourceItem?: string;
  receiverClass?: string;
  failedAt?: string;
  /** The current plan's version, digest and catalogue entry, when the case has a plan (CONTRACTS 5, the Technical detail). */
  planVersion?: number;
  planDigest?: string;
  catalogueEntry?: string;
  /** The case's Visual Trace links, on the list's items too (CONTRACTS 5, the Technical detail). */
  links?: { visualTrace: string; workflowTrace: string };
}

export interface CaseList {
  items: CaseSummary[];
  total: number;
}

export interface CaseDetail extends CaseSummary {
  operationKey: string;
  /** No catalogue entry fitted the case: it is flagged as a candidate for a new entry (CONTRACTS 6.3). */
  candidateEntry?: boolean;
  failureText: string;
  patientId: string;
  patientIdAuthority: string;
  /** A merge only (ADT^A40): the patient (MRG-1) and visit (MRG-5) merged into this one, and how many MRG groups. */
  priorPatientId?: string;
  priorPatientIdAuthority?: string;
  priorEncounterId?: string;
  mergeGroups?: number;
  sourceSystem: string;
  sourceMessageId: string;
  outcome: string;
  counts: {
    events: number;
    runs: number;
    findings: number;
    plans: number;
    approvals: number;
    attempts: number;
  };
  links: { visualTrace: string; workflowTrace: string };
  /** The case's place in its incident, when one holds it. */
  incident?: CaseIncident;
  /** A document case's block (CONTRACTS 11.2), by the reader's right. */
  document?: CaseDocument;
  /** Shutter's resends of the case's message through an outage (v1.53, CONTRACTS 17.8): the ledger's rows on its header. */
  resends?: CaseResend[];
  /** What the case's agent runs cost (v1.71, CONTRACTS 5); absent from older builds. */
  cost?: CaseCost;
  /** The groups the case's message is in (v1.76, CONTRACTS 21), newest first; absent from older builds. */
  groups?: CaseGroup[];
  /** Whether a hand close may say that the data was typed in at the receiving system (v1.76, CONTRACTS 21.9). */
  handEntry?: { offered: boolean; why?: string };
}

/**
 * What Group Watch saw of the patient's registrations at a receiver (CONTRACTS 21.5): words, header ids and times, never an
 * identifier. A word this page does not know says nothing.
 */
export interface SeenRegistration {
  word?: 'failed' | 'accepted' | 'none' | 'not_read' | 'second_number' | string | null;
  headerId?: string | null;
  at?: string | null;
  /** The registration's event, A28 for one. */
  event?: string | null;
  /** It went after the refused message. */
  after?: boolean | null;
  /** The case of a registration that failed. */
  caseId?: string | null;
  /** How far back it read. */
  since?: string | null;
  /** Why it could not be told. */
  why?: string | null;
  /** A message with the same NHS number and another hospital number. */
  secondHeaderId?: string | null;
  secondAt?: string | null;
}

/** One group a case's message is in (CONTRACTS 21.4). */
export interface CaseGroup {
  id: string;
  kind: string;
  state: string;
  receiver: string;
  label?: string | null;
  openCount: number;
  listed: number;
  /** The cause of the rule, and what was seen of the patient's registrations: shown from a server that sends them. */
  cause?: string | null;
  seen?: SeenRegistration | null;
}

/**
 * What a case cost (v1.71, CONTRACTS 5, Shutter.Util.CaseCost): the sum of what its agent runs spent, as `GET /costs`
 * counts the case. A replay, the API mimic's run and a run that reached no model cost 0. `unpriced` is true when a run
 * that reached a model had no stored price, and `usd` is then only what the priced runs spent.
 */
export interface CaseCost {
  usd: number;
  unpriced: boolean;
  runs: number;
  /** Runs that called a model (live or record, with tokens, not the mimic). */
  modelRuns: number;
  replayedRuns: number;
  mockRuns: number;
  unpricedRuns: number;
  /** The questions' runs (CONTRACTS 14.2), inside `runs` and `usd` and given apart. */
  questionRuns: number;
  questionUsd: number;
  models: string[];
  unpricedModels: string[];
}

/** One row of the resend ledger on a case's origin header, as `GET /cases/{id}` gives it (CONTRACTS 17.8). */
export interface CaseResend {
  runId: string;
  position: number;
  headerId?: string | null;
  controlId?: string | null;
  newHeaderId?: string | null;
  state: string;
  /** sent, already_delivered, handled_by_hand, failed or unknown; null while approved, sending or stopped. */
  closure?: string | null;
  words?: string | null;
  by?: string | null;
  at?: string | null;
  caseId?: string | null;
}

/** What a document or report case shows: metadata only, and nothing of its content. */
export interface CaseDocument {
  /** "report" for an ORU carrying a report as an attachment; absent for an MDM. */
  kind?: 'report';
  report?: { placer?: string; filler?: string; result_status?: string; attachment?: string; orders?: number };
  headline: string;
  trigger: string;
  restricted?: boolean;
  identity_withheld?: boolean;
  sent_nothing?: boolean;
  body_stored_in_shutter?: boolean;
  source_verified?: boolean;
  reasons?: { code: string; words: string }[];
  document?: {
    id?: string;
    parent?: string;
    completion?: string;
    confidentiality?: string;
    availability?: string;
  };
  patient?: { keys?: { id: string; authority?: string; type?: string }[] };
  size?: { stored_bytes?: number; over_intake_limit?: boolean };
  delivery?: { status?: string; header_id?: string; time_created?: string; time_processed?: string };
  refusal?: { ack_code?: string; reason_code?: string; text?: string; text_withheld?: boolean };
  chain?: { complete?: boolean; says?: string[] };
}

export interface CaseEvent {
  seq: number;
  at: string;
  kind: 'state' | 'note' | 'artifact' | 'error' | 'approval' | 'execution';
  fromState: string;
  toState: string;
  text: string;
  actor: string;
  ref: string;
  /** Set by the trial's mock on the events it replays from the recording after a trial approval; never by IRIS. */
  replayed?: boolean;
}

export interface SnapshotItem {
  seq: number;
  kind: string;
  source: string;
  /** Snake case, as Shutter.Store.Snapshot.Items() sends it. */
  observed_at: string;
  /** The observation's own digest, shown when the API sends one. */
  digest?: string;
  data: unknown;
}

export interface Snapshot {
  id: string | number;
  seq: number;
  digest: string;
  /** The digest of what a decision rests on, without the observation times (A7), when the API sends it. */
  materialDigest?: string;
  takenAt: string;
  freshUntil: string;
  summary: unknown;
  items: SnapshotItem[];
}

export interface ToolCall {
  seq: number;
  /**
   * When the call was logged, to the millisecond: the bridge's audit policy writes the row once the tool has answered,
   * so the call ran from `at` minus `durationMs` to `at`.
   */
  at: string;
  name: string;
  arguments: unknown;
  durationMs: number;
  ok: boolean;
  resultPreview: string;
  error?: string;
  /** Refused by the authorisation policy before it ran (v1.35): `ok` is false and `durationMs` 0, nothing ran. */
  denied?: boolean;
}

export interface Finding {
  runId?: string | number;
  role: string;
  memberCode: string;
  disposition: string;
  confidence: number | string;
  summary: string;
  findings: unknown;
  createdAt: string;
}

export interface AgentRun {
  id?: string | number;
  role: string;
  memberCode: string;
  agentClass: string;
  mode: string;
  model: string;
  status: string;
  startedAt: string;
  durationMs: number;
  promptTokens: number;
  completionTokens: number;
  cacheReadTokens: number;
  cacheCreationTokens: number;
  iterations: number;
  toolCallCount: number;
  ensMessageId: string;
  result: unknown;
  content: string;
  error: string;
  costUsd: number | string;
  member: { code: string; name: string; perspective: string } | null;
  finding: Finding | null;
  toolCalls: ToolCall[];
  /** The run's message in the Management Portal, when the API gives it. */
  messageLink?: string;
  /** The snapshot the run read: one board pass's runs share it. */
  snapshotId?: string | number;
  /** The question the run answered (Ask about this case), empty for an investigation's run. */
  questionId?: string | null;
  /**
   * The run's own clock (CONTRACTS 9, v1.35): the start to the millisecond, beside `startedAt` (to the second), and
   * AI Hub's counters when the build gives them (time inside the model's calls, time inside the tools, reasoning
   * tokens). A replay, or a build that gives none, leaves the counters empty, never zero.
   */
  startedAtMs?: string | null;
  llmMs?: number | null;
  toolMs?: number | null;
  reasoningTokens?: number | null;
}

// ---- precedents (CONTRACTS 6.4, v1.35) ----

/**
 * What approvers decided before on the same conditions at the same receiver, as every snapshot summary carries it
 * (`precedents`) and GET /cases/{id}/precedents gives it now: the active rows of the last `windowDays` days.
 * `samePolicy` says whether the last decision was taken under the policy and site profile versions in force now.
 */
export interface PrecedentSummary {
  approved: number;
  rejected: number;
  lastDecision: '' | 'approved' | 'rejected';
  lastApprover: string;
  lastAt: string;
  lastCaseId: string;
  samePolicy: boolean;
  windowDays: number;
  signature: string;
  /** The collector could not read them. */
  error?: string;
}

/** One person's decision on these conditions at this receiver; a retired one stays, with `active` false. */
export interface Precedent {
  id: string | number;
  caseId: string;
  receiver: string;
  signature?: string;
  conditions?: unknown;
  catalogueEntry?: string;
  catalogueOutcome?: string;
  disposition?: string;
  planDigest?: string;
  approver: string;
  /** approved: the person approved and the write was verified at the receiver; rejected: the person rejected the plan. */
  decision: 'approved' | 'rejected';
  policyVersion?: string;
  siteProfileVersion?: string | number;
  catalogueVersion?: string;
  createdAt: string;
  active: boolean;
  retiredAt?: string;
  retiredBy?: string;
  retiredReason?: string;
}

/** GET /cases/{id}/precedents: the case's receiver and conditions, the summary now, and every row, newest first. */
export interface PrecedentsView {
  receiver: string;
  conditions: unknown;
  summary: PrecedentSummary;
  precedents: Precedent[];
}

export interface Plan {
  id?: string | number;
  /** The snapshot the plan was made on. */
  snapshotId?: string | number;
  version: number;
  digest: string;
  disposition: string;
  actionType: string;
  operationKey: string;
  expectedVersion: number | string;
  payloadDigest: string;
  preconditions: unknown;
  evidenceRefs: unknown;
  disagreements: unknown;
  summary: string;
  plan: unknown;
  createdAt: string;
  createdBy: string;
  /** The scenario catalogue's entry the plan follows, when it names one (E1 to E19). */
  catalogueEntry?: string;
  /** "preferred", or the alternative taken, with the reason. */
  outcome?: string;
  why?: string;
}

export interface GateCheck {
  check: string;
  result: 'pass' | 'block' | 'unknown';
  reason_code: string;
  detail: string;
}

export interface GateDecision {
  stage: 'proposal' | 'approval' | 'dispatch';
  outcome: 'pass' | 'block' | 'unknown';
  policyVersion: string;
  checks: GateCheck[] | string;
  summary: string;
  at: string;
}

export interface Rehearsal {
  at: string;
  httpStatus: number;
  wouldApply: boolean;
  reason: string;
  receiverVersion: number | string;
  response: unknown;
}

/**
 * The steps that correct a history-of-record receiver's history by hand, on the plan of a case escalated with the
 * outcome correct_history (CONTRACTS 10, v1.23): built from the case and its snapshot alone.
 */
export interface CorrectionSteps {
  receiver: string;
  system?: string;
  category?: string;
  encounter?: string;
  missing?: {
    event?: string;
    ward?: string;
    event_time?: string;
    source_message_id?: string;
    operation_key?: string;
    after?: string;
  };
  later?: {
    event?: string;
    ward?: string;
    event_time?: string;
    operation_key?: string;
    source_message_id?: string;
    ens_header_id?: string;
  }[];
  current?: { state?: string; ward?: string; version?: number | string };
  receipt?: string;
  steps: string[];
  /** The drafted sequence's structure (v1.47); a plan from an older server has none. */
  sequence?: CorrectionSequence;
}

/** One message of a drafted sequence on the plan: its place and its wards, never its text. */
export interface CorrectionSequenceStep {
  n: number;
  kind: 'cancel' | 'replay';
  trigger: string;
  cancels?: {
    event?: string;
    ward?: string;
    event_time?: string;
    operation_key?: string;
    source_message_id?: string;
    ens_header_id?: string;
  };
  event?: string;
  ward?: string;
  event_time?: string;
  operation_key?: string;
  source_message_id?: string;
  ens_header_id?: string;
  body_digest?: string;
  non_ascii?: boolean;
  after?: { by_source?: string; by_receiver?: string };
}

/** The sequence a person could send, as it stood at plan time (CONTRACTS 10): structure only, because the model reads the plan. */
export interface CorrectionSequence {
  drawn: boolean;
  reason_code?: string;
  reason?: string;
  k?: number;
  count?: number;
  receiver_version?: number | string;
  observed_at?: string;
  cancels_flag?: boolean | null;
  resend_timestamp?: string;
  steps?: CorrectionSequenceStep[];
  end?: { ward?: string; history?: string[] };
  checked_at?: string;
}

/** `GET /cases/{id}/correction-draft`, for an approver: the text, redrawn on the read. Its `drawn` wins over the plan's. */
export interface CorrectionDraftView {
  caseId: string;
  drawn: boolean;
  reason_code?: string;
  reason?: string;
  header: string[];
  messages: {
    n: number;
    kind: 'cancel' | 'replay';
    trigger: string;
    label: string;
    /** Segments end with a carriage return, as IRIS gives it; null when withheld. */
    text: string | null;
    withheld?: string;
    after?: string;
    body_digest?: string;
  }[];
  cannot_know: { what: string; why: string; does: string }[];
  never: string[];
  digest?: string;
  checked_at?: string;
}

export interface PlanView {
  plan: Plan;
  gateDecisions: GateDecision[];
  rehearsal: Rehearsal | null;
}

export interface Approval {
  planDigest: string;
  snapshotDigest: string;
  policyVersion: string;
  expectedVersion: number | string;
  approver: string;
  decision: 'approved' | 'rejected';
  decidedAt: string;
  expiresAt: string;
  revoked: boolean;
  revokedAt: string;
  revokedBy: string;
  workflowTaskId: string;
  comment: string;
  /** What else the approval binds, when the API sends it: the receiver's epoch, the evidence and the site profile. */
  receiverEpoch?: number | string;
  materialDigest?: string;
  siteProfileVersion?: string;
  /** Set only on an approval given under an incident's: the incident plan's digest, and the entry and outcome it covered. */
  incidentPlanDigest?: string;
  boundEntry?: string;
  boundOutcome?: string;
}

export interface WorkflowTask {
  taskId: string;
  subject: string;
  actions: string;
  action: string;
  userName: string;
  role: string;
  complete: boolean;
  assignedTo: string;
  timeCreated: string;
  timeCompleted: string;
  /** The digest the decision bound: the one the decider named, or for a task approved in the Workflow inbox the digest its task is bound to, once that approval stood; empty while the task is open, for an inbox rejection, and for an inbox approval that was void because something bound had moved. */
  planDigest?: string;
}

export interface ApprovalsView {
  approvals: Approval[];
  tasks: WorkflowTask[];
}

export interface Attempt {
  at: string;
  operationKey: string;
  expectedVersion: number | string;
  httpStatus: number;
  outcome: string;
  receipt: unknown;
  response: unknown;
  error: string;
}

export interface Verification {
  at: string;
  /** failed: the receiver contradicts itself or the plan, a person must check; not_committed: the write did not land. */
  outcome: 'verified' | 'not_committed' | 'unresolved' | 'failed' | string;
  summary: string;
  detail: unknown;
}

export interface AttemptView {
  attempt: Attempt | null;
  verification: Verification | null;
}

export interface Closure {
  disposition: string;
  outcome: string;
  verification: Verification | null;
  verifiedEffects: unknown[];
  unverified: unknown[];
  actors: unknown[];
  policyVersion: string;
  closedAt: string;
}

export interface BlockedReason {
  code: string;
  title: string;
  prerequisite: string;
  nextAction: string;
  owner: string;
  reevaluateWhen: string;
  text: string;
  checks?: GateCheck[];
}

/** GET /cases/{id}/further-stop (CONTRACTS 6.5). */
export interface FurtherStop {
  rows: { line: string; visit: string }[];
  digest: string;
  releasable: boolean;
  whyNot: string;
  release: { digest: string; by: string; at: string; reason: string; stands: boolean } | null;
}

export interface BlindResendPreview {
  wouldApply: boolean;
  /** would_apply or would_not_apply for a dry run the receiver rolled back; anything else is not one. */
  outcome: string;
  /** True when the receiver wrote the preview: it does not honour dry_run, and the operation is now in effect. */
  applied: boolean;
  reason: string;
  encounterAfter: unknown;
  /** The receiver version and epoch the dry run was checked against. */
  checkedAgainst: { version: number | null; epoch: number | null };
  /** A preview is conditional on no version. */
  expectedVersion: null;
  note: string;
}

export interface ApprovalDecision {
  decision: 'approve' | 'reject';
  planDigest: string;
  expectedVersion: number;
  comment: string;
}

// ---- incidents (CONTRACTS 7.5) ----

export type IncidentState = 'open' | 'classified' | 'awaiting_approval' | 'releasing' | 'closed';

export interface IncidentProgress {
  chains: number;
  cases: number;
  byKind: Record<string, number>;
  byState: Record<string, number>;
}

/** The store's projection of an incident: fields with no value are left out. */
export interface IncidentSummary {
  incidentId: string;
  /** The production item the failures went to. */
  receiver: string;
  mode: Mode;
  state: IncidentState;
  openedAt: string;
  intakeClosedAt?: string;
  closedAt?: string;
  threshold?: number;
  windowMinutes?: number;
  quietSeconds?: number;
  lastFailureAt?: string;
  planDigest?: string;
  receiverEpoch?: number;
  catalogueVersion?: string;
  profileVersion?: string;
  policyVersion?: string;
  /** How the policy chains were authorised: automatic, approval, per_chain, approval+per_chain or none. */
  policy?: string;
  approvedBy?: string;
  approvedAt?: string;
  approvalDecision?: string;
  approvalComment?: string;
  approvalTaskId?: string;
  workflowSessionId?: string;
  summary?: string;
  version?: number;
  progress?: IncidentProgress;
}

export interface IncidentList {
  items: IncidentSummary[];
  total: number;
}

/** One failed operation of a chain, in event order. */
export interface ChainItem {
  position: number;
  caseId: string;
  event: string;
  eventTime: string;
  operationKey: string;
  /** The catalogue entry the case matched when the chain formed, its outcome and who decides it. */
  entry: string;
  outcome: string;
  decides: string;
  /** The receiver version the item goes at: the previous item's verified version (null: fresh evidence decides). */
  expectedVersion: number | null;
  verifiedVersion: number | null;
  /** pending, released, resolved, blocked, escalated, failed, stopped (never released). */
  state: string;
  caseState: CaseState;
  caseHeadline: string;
  /** What the released case matched on its fresh evidence. */
  releaseEntry?: string;
  releaseOutcome?: string;
  releasedAt?: string;
  closedAt?: string;
}

export interface ChainApproval {
  by: string;
  at: string;
  decision: string;
  comment: string;
  taskId: string;
}

/** The failed operations for one encounter, oldest event first (CONTRACTS 7.1). */
export interface Chain {
  chainId?: string | number;
  seq: number;
  encounterId: string;
  patientId?: string;
  /** single, ordered or interleaved. */
  kind: string;
  /** policy (the catalogue settles every item), board or person. */
  decides: string;
  /** automatic, approval or per_chain for a policy chain; path for one whose cases run their own path. */
  policy: string;
  entries?: string;
  /** pending, awaiting_approval, approved, rejected, releasing, resolved, stopped, escalated. */
  state: string;
  outcome?: string;
  firstExpectedVersion?: number | string;
  /** The item that stopped the chain. */
  stoppedAt?: number;
  approval?: ChainApproval;
  items: ChainItem[];
}

export interface IncidentApproval {
  scope: 'incident' | 'chain';
  seq?: number;
  by: string;
  at: string;
  decision: string;
  comment: string;
  taskId: string;
  planDigest: string;
}

export interface IncidentDetail extends IncidentSummary {
  chains: Chain[];
  /** The incident's plan (CONTRACTS 7.2): every chain with its kind, entry, outcome and items in order. */
  plan: unknown;
  approvals: IncidentApproval[];
  tasks: WorkflowTask[];
  links?: { workflowTrace?: string };
}

export interface IncidentEvent {
  at: string;
  kind: string;
  text: string;
  actor: string;
}

export interface IncidentDecision {
  decision: 'approve' | 'reject';
  planDigest: string;
  comment: string;
}

/** A case's place in its incident, in the store's snake case. */
export interface CaseIncident {
  incident_id: string;
  incident_state: IncidentState;
  chain_seq?: number;
  position?: number;
  chain_kind?: string;
  decides?: string;
  chain_policy?: string;
  item_state?: string;
  expected_version?: number;
}

// ---- escalations to the people who correct systems by hand (T29) ----

export interface Escalation {
  caseId: string;
  seq: number;
  /**
   * draft, queued, sent (the mail server accepted it), saved (v1.53: written as an .eml file with no mail server set, so
   * nobody was emailed), failed, cancelled.
   */
  state: string;
  teamId?: string;
  teamName?: string;
  /** Addresses separated by commas. */
  to?: string;
  cc?: string;
  subject: string;
  body: string;
  /** What a send names, so what goes is what the person read. */
  bodyDigest: string;
  snapshotDigest?: string;
  draftedBy?: string;
  draftedAt?: string;
  editedBy?: string;
  editedAt?: string;
  /** Who pressed Send, whatever the transport then did. */
  sentBy?: string;
  /** When the mail server accepted it (state sent); empty for a saved one. */
  sentAt?: string;
  /** When it was saved as an .eml file (state saved, v1.53). */
  savedAt?: string;
  /** smtp, or file when no mail server is configured. */
  transport?: string;
  result?: string;
  /** When the retention task removed the text: body is then empty, and bodyDigest is what was sent or saved. */
  purgedAt?: string;
}

export interface SiteTeam {
  id: string;
  name: string;
  mailbox: string;
  cc?: string[];
  /** The receivers (production items) whose cases this team corrects. */
  receivers?: string[];
  /** The sending applications (MSH-3) whose merges this team decides, such as PAS; checked before receivers. */
  sources?: string[];
  [key: string]: unknown;
}

// ---- the site profile (CONTRACTS 6.4) ----

export type ChainPolicy = 'automatic' | 'approval' | 'per_chain' | 'board';
export type ChainKind = 'single' | 'ordered' | 'interleaved';

/** A receiver in the site profile: the induction answers, and the receiver description the core reads its paths from. */
/** What kind of system a receiver is (CONTRACTS 6.4, v1.23); an entry without one is current_state. */
export type ReceiverCategory = 'current_state' | 'history_of_record' | 'orders_results';

export interface SiteReceiver {
  name: string;
  system?: string;
  /** The receiver's category, asked at onboarding; it derives the receiver's history policy. */
  category?: ReceiverCategory | string;
  /** Overrides the policy the category derives: current (keep what is current) or correct (correct the history). */
  history_policy?: 'current' | 'correct' | string;
  /** A demo receiver's namespace, where the scenario runner resets it and sets its faults (v1.25). */
  demo?: { namespace?: string };
  tier: number;
  applies?: string;
  resend_timestamp?: string;
  cancels?: boolean;
  /** Whether the receiver takes merges (ADT^A40); a merge still needs the site's merges: allowed. */
  merges?: boolean;
  api?: Record<string, string>;
  features?: Record<string, boolean>;
  /** The site's one line on where to look at this receiver, shown as a hint on a stopped case; never evidence. */
  manual_check?: { runbook?: string };
  /** A FHIR R4 receiver's block (DESIGN 2.1): an entry with one has no api and no features. */
  fhir?: FhirReceiverSettings;
  /** The namespace and item its messages go through, which Shutter watches (CONTRACTS 17). */
  watch?: { namespace?: string; item?: string };
  /** What a delivery the engine calls completed proves: connection, commit or application. */
  ack_level?: 'connection' | 'commit' | 'application' | string;
  /** Whether Shutter reads the answers its application sends later (CONTRACTS 21.2): off when absent. */
  app_ack?: AppAckSettings;
  /** Its refusals grouped by cause (CONTRACTS 21.2): off when absent. */
  refusal_causes?: RefusalCauses;
  [key: string]: unknown;
}

export interface AppAckSettings {
  mode?: 'off' | 'measure' | 'on' | string;
  /** The item its answers come in by; needed unless the mode is off. */
  feed?: string;
  /** The message types it answers, such as ORM^O01; needed when the mode is on, as is the limit. */
  types?: string[];
  limit_minutes?: number;
}

/** One cause of a receiver's refusals: told by the receiver's code, the words its refusal starts with, or both. */
export interface CauseRule {
  id: string;
  cause: string;
  label?: string;
  code?: string;
  phrase?: string;
  call?: string;
}

export interface RefusalCauses {
  enabled?: boolean;
  /** The items that send ADT to the same system, where a patient's registration is looked for. */
  adt_items?: string[];
  /** The first that fits is used. */
  rules?: CauseRule[];
}

/** The kind of a receiver as the sealed route names it; absent on every case that is not a FHIR one. */
export type ReceiverKind = 'fhir_r4';

/** One ward of a FHIR receiver's location map: the site's ward code and the server's Location for it. */
export interface FhirLocationMapEntry {
  ward: string;
  /** Location/{id} */
  location: string;
  identifier: { system: string; value: string };
}

/**
 * The fhir block of a receiver entry (DESIGN 2.1). The server, port, TLS and credential are adapter settings of the
 * FHIR items, never of the profile; base is the path in front of every request.
 */
export interface FhirReceiverSettings {
  base: string;
  /** Absent reads false. */
  recovery_enabled?: boolean;
  encounter_identifier: { system: string };
  patient_identifier: { system: string; hl7_authority: string };
  marker: { system: string };
  location_map: FhirLocationMapEntry[];
}

/**
 * The route item of a snapshot (and summary.route), as far as the page reads it. kind is "fhir_r4" on a FHIR case and
 * absent on every other: the page's per-case kind signal (DESIGN 2.4, 2.10).
 */
export interface SnapshotRoute {
  kind?: ReceiverKind;
  connector?: string;
  receiver?: string;
  category?: string;
  history_policy?: string;
  capabilities_source?: string;
  capabilities_http_status?: number;
  conditional_writes?: boolean;
  receipts?: boolean;
  history?: boolean;
  dry_run?: boolean;
  note?: string;
  [key: string]: unknown;
}

/** One Location entry of the Encounter read, in the body's order; ward is "" for an unmapped reference. */
export interface FhirEncounterLocation {
  reference: string;
  ward: string;
  status: string;
  start: string;
  start_utc: string;
  end: string;
}

/** summary.fhir of a FHIR case's snapshot (DESIGN 2.4): identifiers, statuses, references and version ids, never a body. */
export interface FhirSummary {
  kind: ReceiverKind;
  base: string;
  mapping_digest: string;
  message: { prior_ward: string; target_ward: string; event_time: string };
  capability: {
    http_status: number;
    software?: { name: string; version: string };
    fhir_version?: string;
    versioning?: string;
    interactions?: string[];
    read_history?: boolean;
    update_create?: boolean;
  };
  search?: { http_status: number; matches: number; next: boolean };
  encounter: {
    http_status: number;
    id: string;
    /** The ETag verbatim, such as W/"1". */
    etag: string;
    version_id: string;
    etag_usable: boolean;
    status: string;
    subject: string;
    identifier_ok: boolean;
    subsetted: boolean;
    modifier_extension: boolean;
    narrative: boolean;
    security: boolean;
    body_digest: string;
    locations: FhirEncounterLocation[];
  };
  patient: {
    http_status: number;
    reference: string;
    etag: string;
    identifier_ok: boolean;
    link: boolean;
    active: boolean;
  };
  locations: {
    reference: string;
    ward: string;
    http_status: number;
    etag: string;
    status: string;
    identifier_ok: boolean;
  }[];
  history: {
    http_status: number;
    next: boolean;
    entries: number;
    head_version_id: string;
    sent_marker_version: string;
  };
}

/** summary.ward_state of a FHIR case read whole (DESIGN 2.4): main's fields plus the Encounter's logical id. */
export interface FhirWardState {
  encounter_id: string;
  /** The Encounter's logical id on the FHIR server. */
  fhir_id: string;
  patient_id: string;
  patient_id_authority: string;
  state: string;
  ward: string;
  /** meta.versionId, a string, never read as a number. */
  version: string;
  epoch: string;
  history: {
    event: 'transfer';
    event_time: string;
    ward: string;
    operation_key: string;
    applied_at: string;
    version: string;
  }[];
}

/**
 * summary.receipt of a FHIR case's evidence (DESIGN 2.4). A 404 with error "no_receipt" means only that no version in
 * the history read carries the marker of a write this case sent, never that nothing was committed (2.10 row 6).
 */
export type FhirEvidenceReceipt =
  | { kind: 'fhir'; error: 'no_receipt'; note: string }
  | { kind: 'fhir'; operation_key: string; version_after: string };

/** The receipt of a FHIR case's execution attempt (DESIGN 2.3): the update's ETags verbatim. */
export interface FhirReceipt {
  kind: 'fhir';
  /** Encounter/{id} */
  encounter: string;
  /** The version the update was conditional on (If-Match). */
  expected_etag: string;
  response_etag: string;
  response_location: string;
  body_digest: string;
  operation_id: string;
  marker_system: string;
}

/** What a FHIR update came to (DESIGN 2.3, FHIR Out's Outcome). */
export type FhirWriteOutcome = 'applied' | 'version_conflict' | 'refused' | 'uncertain' | 'error';

/** The response of a FHIR case's execution attempt (DESIGN 2.3). */
export interface FhirAttemptResponse {
  kind: 'fhir';
  sent: boolean;
  reason_code: string;
  diagnostics: string;
  receipt: FhirReceipt;
}

/** The FHIR Judge's own outcome word (DESIGN 2.8), kept beside the mapped Verification outcome. */
export type FhirJudgeOutcome =
  'verified' | 'verified_continued' | 'committed_review' | 'unknown' | 'not_found' | 'failed';

/** The FHIR code of a verification that did not end the case (DESIGN 2.8); "" when it did. */
export type FhirCaseCode =
  | ''
  | 'FHIR_COMMITTED_NEEDS_REVIEW'
  | 'FHIR_WRITE_OUTCOME_UNKNOWN'
  | 'FHIR_WRITE_NOT_FOUND'
  | 'FHIR_WRITE_CONTRADICTED';

/** The detail of a FHIR case's Verification (DESIGN 2.3, 2.8): the Judge's detail plus these keys, never a verdict. */
export interface FhirVerificationDetail {
  kind: 'fhir';
  judge_outcome: FhirJudgeOutcome;
  disposition: 'resend';
  case_code: FhirCaseCode;
  retry?: boolean;
  [key: string]: unknown;
}

/** The profile as stored (snake case, as knowledge/site/profile.json writes it). */
export interface SiteProfile {
  version?: number;
  receivers: SiteReceiver[];
  /** Deprecated since v1.23: read only for a receiver entry with neither a category nor its own history policy. */
  history_policy?: string;
  authoritative_source?: string;
  unconditional_resend?: string;
  /** forbidden (the default: every merge goes to the PAS team) or allowed. */
  merges?: string;
  policy: Record<string, Partial<Record<ChainKind, string>>>;
  /** close_needs_approver: closing a case by hand needs an approver (the two-person rule); off when absent. */
  approvers?: { role?: string; escalation?: string; close_needs_approver?: boolean };
  incident?: {
    threshold?: number;
    window_minutes?: number;
    quiet_seconds?: number;
    max_intake_seconds?: number;
  };
  /** Who corrects the systems by hand when Shutter can't, and where their email goes (T29). */
  teams?: SiteTeam[];
  mail?: { from?: string; allowed_domains?: string[] };
  /**
   * What may leave IRIS for a model beyond tokens and flags (CONTRACTS 9): the text of notes, and what a person types in
   * Set up the site (CONTRACTS 14.7). Both off unless the profile says true.
   */
  model_content?: { free_text?: boolean; setup_answers?: boolean };
  /**
   * The zone of times the feed sends without an offset: an IANA name or a fixed offset (CONTRACTS 6.4); and whether the
   * feed is held while a message's HL7 schema category is not loaded here ("prevent failures", default false); how far
   * apart two sources' events still count as simultaneous; and whether an automatic release needs its source proved.
   */
  feed?: {
    time_zone?: string;
    prevent_failures?: boolean;
    source_skew_seconds?: number;
    prove_origin?: boolean;
  };
  /** How rigid the check of further messages for the patient is (CONTRACTS 6.5). Absent means stop and person. */
  further_messages?: {
    in_patient_movement?: 'stop' | 'show';
    a08_location?: 'stop' | 'show';
    admission_not_found?: 'person' | 'policy';
    scan_seconds?: number;
  };
  /** Anything but an explicit enabled is shadow: nothing is rehearsed or sent (CONTRACTS 18). */
  recovery?: { mode?: 'shadow' | 'enabled' };
  /** Whether a person's escalation email goes out in shadow mode; it doesn't, unless this says enabled. */
  notifications?: { shadow_delivery?: 'disabled' | 'enabled' };
  /** The failure census (CONTRACTS 19): off unless enabled; the server checks its limits. */
  failure_census?: {
    enabled?: boolean;
    max_window_hours?: number;
    max_headers?: number;
    retention_days?: number;
    settle_seconds?: number;
    /** 0 is off; the census runs by itself this often (CONTRACTS 21.2). */
    schedule_hours?: number;
    routers?: boolean;
  };
  /** What the site's own alert process is told (CONTRACTS 21.2): off unless enabled. */
  notices?: { enabled?: boolean; events?: string[]; approval_expiring_hours?: number };
  /** A scheduled mail for cases left open (CONTRACTS 6.4): off unless enabled, in the feed's time zone. */
  reminders?: {
    enabled?: boolean;
    team_hours?: number;
    officer_hours?: number;
    officer_name?: string;
    officer_address?: string;
    window_start?: string;
    window_end?: string;
    days?: string[];
    /** none, identifiers or identifiers_initial; never a full name, date of birth, address or NHS number. */
    patient_detail?: string;
    sign_in_url?: string;
  };
}

/** GET /site-profile: the profile in force and its store version, which a PUT sends back as expectedVersion. */
export interface SiteProfileView {
  profile: SiteProfile;
  version: number;
  /** api for a profile saved through the API; defaults, or the seed file's path, for the shipped answers. */
  source: string;
  updatedAt: string;
  updatedBy: string;
  catalogueEntries: number;
}

/**
 * One of the site's own catalogue entries (CONTRACTS 6.8): a stop entry, id L<n>. When its scope and pattern hold on a
 * case, the case goes to a person with the site's words; it has no field for who decides or the outcome.
 */
export interface SiteEntryContent {
  id: string;
  kind: 'stop';
  title: string;
  priority: number;
  /** Facts of the case that are not conditions: receiver, source_system, ward, reason_code. Every one listed must hold. */
  scope: Record<string, string[]>;
  /** The vocabulary's conditions (6.1), each with the values allowed. */
  pattern: Record<string, string[]>;
  why: string;
  team: string;
  instructions: string;
  prose: string;
  fixtures: SiteEntryFixture[];
}

/**
 * A fixture: a stored, closed case the entry must catch (`match`) or leave alone (`no_match`). A stored draft's, or a
 * preview's, is frozen: beside the case it keeps the conditions and the scope facts the case showed (words, no patient
 * data), read when the draft was written.
 */
export interface SiteEntryFixture {
  case: string;
  expect: 'match' | 'no_match';
  conditions?: Record<string, string>;
  scope?: Record<string, string>;
  chain?: string;
  snapshot_digest?: string;
}

/** A problem or a warning the core found in a body (R1 to R5, R15): the rule, the field it is about, and the words. */
export interface SiteEntryProblem {
  rule: string;
  field: string;
  text: string;
}

/** A shipped entry a pattern can displace (POST /site-entries/validate and /preview). */
export interface SiteEntryOverlap {
  id: string;
  title: string;
  decides: string;
  outcome: string;
  /** Every case the site entry matches, this shipped entry matches too (the scope aside). */
  covers: boolean;
  /** It answers before any site entry (a death on the message). */
  leads: boolean;
}

/** What a proof's last stored cases would have done without the entry, by group (P4). */
export type SiteEntryImpactGroup =
  | 'automatic_resend'
  | 'approved_resend'
  | 'closure'
  | 'board'
  | 'person'
  | 'new_pattern'
  | 'other_site_entry'
  | 'other';

/** A proof's answer (POST /site-entries/{id}/proof), or the proof of a preview, which keeps nothing (no proofId). */
export interface SiteEntryProofResult {
  passed: boolean;
  action: 'activate' | 'retire' | 'resume';
  version: number;
  digest: string;
  fixtures: {
    case: string;
    expect: 'match' | 'no_match';
    /** evidence: read again from the stored snapshot; frozen: the case is gone, its frozen conditions answered. */
    source: 'evidence' | 'frozen';
    /** Whether the entry's own scope and pattern hold on the case. */
    holds: boolean;
    /** On a match fixture, the entry that leads on the case with this one laid over the active ones. */
    lead?: string;
    ok: boolean;
    text: string;
  }[];
  counts: { match: number; no_match: number };
  impact?: {
    scanned: number;
    caught: number;
    unread: number;
    capped: boolean;
    groups: Partial<Record<SiteEntryImpactGroup, number>>;
    cases: Partial<Record<SiteEntryImpactGroup, string[]>>;
  };
  problems: string[];
  proofId?: string;
}

/** POST /site-entries/preview: the body checked, the content as a draft would store it, and its proof. Stores nothing. */
export interface SiteEntryPreview {
  valid: boolean;
  problems: SiteEntryProblem[];
  warnings: SiteEntryProblem[];
  /** The id the entry was previewed under: its own, or the one the next draft would take. */
  id: string;
  action: string;
  sentence: string;
  overlap: SiteEntryOverlap[];
  content: SiteEntryContent;
  /** null when no pattern is left to prove. */
  proof: SiteEntryProofResult | null;
}

/** POST /site-entries/validate. */
export interface SiteEntryValidation {
  valid: boolean;
  problems: SiteEntryProblem[];
  warnings: SiteEntryProblem[];
  sentence: string;
  overlap: SiteEntryOverlap[];
}

/** GET /site-entries/{id}: the entry with every version, its proofs and its events. */
export interface SiteEntryDetail extends SiteEntryItem {
  versions: {
    version: number;
    status: 'draft' | 'approved';
    digest: string;
    writtenBy?: string;
    writtenAt?: string;
    approvedBy?: string;
    approvedAt?: string;
    reason?: string;
    safetyReference?: string;
  }[];
  proofs: {
    /** The proof's row, which a proposal names as its proofId. */
    id?: string;
    version: number;
    digest: string;
    action: string;
    passed: boolean;
    at: string;
    by: string;
    origin: string;
    result: SiteEntryProofResult;
  }[];
  events: { at: string; actor: string; kind: string; text: string; source?: string; version?: number }[];
}

export type SiteEntryState = 'draft' | 'proposed' | 'active' | 'suspended' | 'retired';

/** An item of GET /site-entries. */
export interface SiteEntryItem {
  id: string;
  state: SiteEntryState;
  kind: 'stop';
  title: string;
  /** The entry in one sentence: "When a transfer to ... fails ...: a person decides". */
  sentence: string;
  /** The version shown (the active one, or the draft of an entry never active), its digest and its content. */
  version?: number;
  digest?: string;
  content?: SiteEntryContent;
  activeVersion: number;
  draftVersion: number;
  /** Counts every change of the entry: a PUT sends it back as expectedVersion. */
  revision: number;
  approvedBy?: string;
  approvedAt?: string;
  /** The open proposal, waiting for a second person, with the proof it was made on. */
  proposal?: {
    action: 'activate' | 'retire' | 'resume';
    version: number;
    digest: string;
    by: string;
    at: string;
    proofId?: string;
    /**
     * The proof an approval stands on now: the one proposed on while it passed and is current, else the newest passing
     * proof of the same digest a person ran since, else "" (the approval is refused until the proof is run again).
     */
    standsOn?: string;
    /** Whether the proof it was proposed on still passes under the catalogue, profile, gate policy and release in force. */
    proofCurrent?: boolean;
  };
  /** A draft begun beside the active version: it changes nothing until it is approved. */
  draft?: {
    version: number;
    digest: string;
    writtenBy?: string;
    writtenAt?: string;
    content?: SiteEntryContent;
    sentence?: string;
  };
  /** Set by the recheck after an upgrade or a profile save: the entry still applies, and a person should look. */
  needsReview: boolean;
  /**
   * The pattern and the scope the entry is matched by when a recheck dropped a condition (R14): wider than the active
   * version's own. A retirement's and a resumption's proof are run on them.
   */
  effectivePattern?: Record<string, string[]>;
  effectiveScope?: Record<string, string[]>;
  review?: { dropped?: { condition: string; why: string }[]; notes?: string[] };
  /**
   * Who suspended it, when and why. An entry an IRIS administrator set aside from the terminal (a row that could not be
   * read or rechecked) is reported as suspended too, its reason saying so.
   */
  suspended?: { by: string; at: string; reason: string };
  /** Said when the entry's content cannot be read. */
  unreadable?: string;
  /** The cases the entry sent to a person, in all and in the last 30 days. */
  casesSent: number;
  casesSent30: number;
  createdBy?: string;
  createdAt?: string;
  updatedAt?: string;
}

/** GET /site-entries: every site entry and the site's status, whose warnings stay for as long as they hold. */
export interface SiteEntriesView {
  items: SiteEntryItem[];
  status: {
    active: number;
    proposed: number;
    generation: number;
    limit: number;
    suspended: string[];
    needsReview: string[];
    /** Who lifted the two-person rule from the terminal, when someone did. */
    onePerson: { by: string; at: string; reason: string } | null;
    warnings: string[];
  };
  catalogueVersion: string;
  /** The open cases whose plan was made under the catalogue version in force: an approval stops them completing (R17). */
  waitingPlans?: number;
}

export interface SiteProfileVersionEntry {
  version: number;
  source: string;
  updatedAt: string;
  updatedBy: string;
  profile?: SiteProfile;
}

// ---- library, settings, costs, health (5.4) ----

export interface LibraryMember {
  code: string;
  name: string;
  description: string;
  perspective: string;
  role: 'specialist' | 'coordinator' | 'generalist';
  agentClass: string;
  knowledgeCollection: string;
  configItem: string;
  terminalTool: string;
  enabled: boolean;
  inDefaultBoard: boolean;
  sort: number;
  configVersion: string;
}

/** A production item that runs an agent, with the settings it has (a replaying item has no model). */
export interface AgentItem {
  name: string;
  enabled?: boolean;
  agentClass?: string;
  /** auto, live, record or replay as set; effectiveMode is what auto resolves to now. */
  mode?: string;
  effectiveMode?: string;
  model?: string;
  providerConfig?: string;
  maxIterations?: number | string;
  tokenBudget?: number | string;
  /** Who answers a run that goes to a model: the API mimic while it is on, else the provider configuration; absent when replaying. */
  answeredBy?: string;
}

export interface ModelPrice {
  model: string;
  inputPerMTok: number;
  outputPerMTok: number;
  cacheReadPerMTok: number;
  cacheWritePerMTok: number;
  currency: string;
  source: string;
  asOf: string;
}

export interface Settings {
  /** The agent items' mode setting (auto by default) and whether a model provider is configured. */
  agentMode?: string;
  providerConfigured?: boolean;
  mode: Mode;
  /**
   * The mode a watched production's forwarded failures run in (CONTRACTS 6.3 and 11, v1.38): policy unless the site
   * set another, whatever mode the scenarios run in. Absent from an older server.
   */
  watchedMode?: Mode;
  scenario: string;
  resetAt: string;
  demo: boolean;
  agentItems: AgentItem[];
  prices: ModelPrice[];
  aiHubPresent: boolean;
  liveRunnerPresent: boolean;
  /**
   * The API mimic (tests/mock), a test fixture that answers live runs without a model: on, the configuration it set and
   * the model name it answers as. effectiveMode stays "live" for the items it answers.
   */
  mock?: boolean;
  mockConfig?: string;
  mockModel?: string;
  /** The live hospital (a public demo that plays a story on a timer): `{enabled: false}` on any other instance, absent from an older server. */
  live?: LiveStatus;
  /** The day's model budget (CONTRACTS 9, v1.34); absent from an older server. */
  budget?: Budget;
  /** Whether the feed is held while a message's schema is not loaded (the profile's `feed.prevent_failures`). */
  preventFailures?: boolean;
  /** The messages held because their schema category is not loaded here, by category. */
  heldMessages?: HeldMessages;
}

/**
 * `GET /settings` `budget`: what the live agents may spend between one 00:00 UTC and the next. `dailyUsd` 0 means no
 * cap. `perUserUsd` is each judge's share of it (0: none), and `spentByMeUsd` the signed-in user's live spend today.
 */
export interface Budget {
  dailyUsd: number;
  spentTodayUsd: number;
  exhausted: boolean;
  since?: string;
  resetsAt?: string;
  perUserUsd?: number;
  spentByMeUsd?: number;
  /** The signed-in user's share is used up (the day's cap may not be). */
  shareExhausted?: boolean;
  /** What the runs in flight have reserved against the cap, and how many there are (v1.35). */
  reservedUsd?: number;
  inFlight?: number;
  /** What the signed-in user's own runs in flight have reserved against their share (v1.35). */
  reservedByMeUsd?: number;
  /**
   * What the next live run is expected to cost, as admission counts it (1.4.6): present where the budget was asked whether
   * a run may start (a 409 budget_exhausted's budget), not in GET /settings.
   */
  estimateUsd?: number;
}

/**
 * `GET /settings` `live.agents` (CONTRACTS 9, v1.37): whether a live agent run can go out now, and if not why and until
 * when. `reason` `budget` is the day's cap or the caller's share spent (`until` is `budget.resetsAt`), `provider_auth` the
 * model provider refusing the key in the last 15 minutes (the public demo's key is switched off at a daily limit outside
 * Shutter; `until` is the next 00:00 UTC), null while live runs can go. `until` is an ISO UTC time, null when none is
 * given; `detail` is the server's sentence, for Technical. Absent from an older server: the app then reads the budget.
 * A refused live call answers `409 live_unavailable` with the same object as `live`.
 */
export interface LiveAgents {
  available: boolean;
  reason?: 'budget' | 'provider_auth' | null;
  until?: string | null;
  detail?: string;
}

/**
 * `GET /settings` `live.budgetNote`: what the author pays for the live agents, as the demo's build sets it (CONTRACTS 9,
 * v1.37). Absent: the banner reads the instance's own cap.
 */
export interface LiveBudgetNote {
  amountUsd: number;
  period: 'day' | 'hour';
}

/** `GET /settings` `heldMessages`: held cases (failure kind `unreadable`) by the schema category they name. */
export interface HeldMessages {
  count: number;
  /** By category and the namespace that lacked it: SHUTTER for Shutter's own feed, HOSPITAL for a watched engine's. */
  categories: { category: string; namespace?: string; count: number; oldest?: string }[];
}

/**
 * `GET /settings` `live` (CONTRACTS 4.4, v1.34), the live hospital's status for the banner: `{enabled: false}` where there
 * is no hospital or player. Times are ISO 8601 UTC. Everything but `enabled` may be missing, as before the first story.
 */
export interface LiveStatus {
  enabled: boolean;
  /** Minutes between two stories. */
  every_minutes?: number;
  /** The scenarios in the rotation, as one comma-separated list. */
  scenarios?: string;
  /** The story played last. */
  last_played?: LivePlay | null;
  /** The story due next, and when. */
  next?: { scenario: string; at: string } | null;
  /** The last ordinary message: its kind and when ("admission at 2026-11-01T10:04:00Z"). */
  last_ordinary?: string;
  /** "Break the feed" (v1.35): the storm playing or played last, absent before the first. */
  storm?: LiveStorm | null;
  /** Whether live agent runs can go out now (v1.37); absent from an older server. */
  agents?: LiveAgents;
  /** What the author pays for the live agents, for the banner; absent until the server sends it. */
  budgetNote?: LiveBudgetNote;
}

/**
 * A storm's state (CONTRACTS 4.4, v1.35): asked for, its movements going out, all sent while the receiver is down, the
 * receiver back and the chains released, then done (the incident closed, or ten minutes after the press) or failed.
 */
export type StormState = 'requested' | 'sending' | 'waiting_receiver' | 'releasing' | 'done' | 'failed';

/** One of the storm's four fresh patients: admitted to `ward`, then moved to `toWard`. No names. */
export interface StormPatient {
  mrn: string;
  encounterId: string;
  ward: string;
  toWard?: string;
  movements?: number;
}

/**
 * `GET /settings` `live.storm`: the player's record of the storm (or the press it has not picked up yet), with
 * Shutter's own view added: the incident its cases joined, how many cases it opened and resolved, and when the next
 * storm may start.
 */
export interface LiveStorm {
  stormId: string;
  state: StormState | string;
  startedAt?: string;
  requestedBy?: string;
  receiverDownUntil?: string;
  receiverUpAt?: string;
  /** Movements sent so far. */
  sent?: number;
  /** Movements in the storm (8). */
  movements?: number;
  /** The patients once the player has planned the storm; the press's own record says only how many (4). */
  patients?: StormPatient[] | number;
  endsAt?: string;
  endedAt?: string;
  /** Set when the storm failed. */
  error?: string;
  incidentId?: string | null;
  incidentState?: string | null;
  cases?: number;
  resolved?: number;
  cooldownUntil?: string;
}

/** `POST /live/storm`'s 202: the press as recorded, before the player takes it. */
export type StormStarted = LiveStorm & {
  receiverDownSeconds?: number;
  pickupWithinSeconds?: number;
};

/** One story the live hospital played (`^Hospital.Live("played", n)`). */
export interface LivePlay {
  scenario: string;
  title: string;
  at: string;
  n?: number;
  /** Who it played for: MRN, given name and family name of each synthetic patient. */
  patients?: string[];
  messages?: number;
  /** Set when the story or one of its faults failed. */
  error?: string;
}

export interface Costs {
  /**
   * What was spent: live and record runs. A replay reuses a recording's tokens and costs nothing, and so does a run the
   * API mimic answered (model mock, a test fixture), counted in mockRuns and not in liveRuns.
   */
  totals?: {
    spentUsd: number;
    liveRuns: number;
    replayedRuns: number;
    mockRuns?: number;
    /** Production reviews whose agent answered, in any mode (CONTRACTS 13); spentUsd includes their live runs. */
    reviewRuns?: number;
    /** The runs that answered a question about a case (CONTRACTS 14.2), counted in the rows above too. */
    questionRuns?: number;
  };
  byModel: {
    model: string;
    /** live, record or replay: replays have their own rows, at no cost. */
    mode?: string;
    runs: number;
    promptTokens: number;
    completionTokens: number;
    cacheReadTokens: number;
    costUsd: number;
  }[];
  byDay: { day: string; runs: number; replayedRuns?: number; costUsd: number }[];
  byCase: { caseId: string; runs: number; replayedRuns?: number; costUsd: number }[];
  /** The production reviews' agent runs, apart from the board's: a replay or a mimic run costs nothing. */
  byReview?: {
    reviewId: string;
    production: string;
    model: string;
    mode: string;
    costUsd: number;
    startedAt: string;
  }[];
  /** The questions' agent runs by question (CONTRACTS 14.2): a replay costs nothing. */
  byQuestion?: { questionId: string; caseId: string; runs: number; replayedRuns?: number; costUsd: number }[];
}

// ---- the production review (CONTRACTS 13) ----

/** A production a review may read: Shutter's own, or a watched one its cases came from. */
export interface ReviewTarget {
  namespace: string;
  production: string;
  productionState: string;
  own: boolean;
  watched: boolean;
}

export type ReviewState = 'sweeping' | 'ranking' | 'done' | 'failed';
export type ReviewAgentState = 'pending' | 'ok' | 'no_record' | 'skipped' | 'schema_failed' | 'error';
export type Severity = 'high' | 'medium' | 'low' | 'info';
export type ReviewConfidence = 'confirmed' | 'consistent' | 'indicative';
export type FindingSource = 'item' | 'default_setting' | 'class_default' | 'observed';
export type FindingStatus = 'new' | 'intended' | 'accepted_risk' | 'false_positive';

/** The review's counts; {} while it is still sweeping. */
export interface ReviewSummary {
  bySeverity?: Record<Severity, number>;
  findings?: number;
  /** Findings with a status other than new, as the annotations stand now. */
  intended?: number;
  items?: number;
  errorsInWindow?: number;
  messageErrorsInWindow?: number;
  /** HL7 operations (the reply code checks' subject), when the server counts them; absent from older reviews. */
  hl7Operations?: number;
  /** HL7 TCP operations and services (the framing check's subject), when the server counts them. */
  hl7TcpItems?: number;
}

export interface ReviewListItem {
  reviewId: string;
  namespace: string;
  production: string;
  productionState: string;
  startedAt: string;
  /** null while the review is sweeping or ranking. */
  finishedAt: string | null;
  state: ReviewState;
  agentState: ReviewAgentState;
  summary: ReviewSummary;
  requestedBy: string;
}

export interface ReviewList {
  items: ReviewListItem[];
  total: number;
}

/** One check's finding (CONTRACTS 13.2). item is "" for a finding about the production or the namespace. */
export interface ReviewFinding {
  id: string;
  code: string;
  severity: Severity;
  confidence: ReviewConfidence;
  item: string;
  itemClass: string;
  setting: string;
  /** Always text: a value, a count, a signature, or a "; " separated list of items. */
  found: string;
  source: FindingSource;
  suggested: string;
  why: string;
  action: string;
  cases: { count: number; unique: number; latest: string[] };
  /**
   * latestHeaderId (a message header only) and latestAt are "" when nothing was observed; latestLogId is an event log
   * row and latestRuleLogId a rule log row, when the server sends them; example is the latest error text.
   */
  evidence: {
    count: number;
    latestHeaderId: number | string;
    latestLogId?: number | string;
    latestRuleLogId?: number | string;
    latestAt: string;
    example: string;
  };
  status: FindingStatus;
  annotationId: string;
  /** null until the agent answered, then 1..n within the severity tiers. */
  rank: number | null;
  explanation: string;
}

/** Counts by kind (byFailureKind, byOutcome, byReasonCode, byState) and the newest case ids, per item and "_total". */
export interface CaseAggregate {
  count: number;
  unique: number;
  byFailureKind?: Record<string, number>;
  byOutcome?: Record<string, number>;
  byReasonCode?: Record<string, number>;
  byState?: Record<string, number>;
  latest: string[];
}

/** The agent's part; every field from mode to ensMessageId is null until the agent answered. */
export interface ReviewAgent {
  state: ReviewAgentState;
  mode: string | null;
  model: string | null;
  providerConfig: string | null;
  costUsd: number | null;
  promptTokens: number | null;
  completionTokens: number | null;
  cacheReadTokens: number | null;
  cacheCreationTokens: number | null;
  durationMs: number | null;
  recordKey: string | null;
  ensMessageId: string | null;
  error: string;
  summary: string;
  unknowns: string[];
  /**
   * Once the agent answered: the current findings its ranking explained, those it did not (they keep the baseline order
   * within their tier) and the recorded entries no current finding matched (by code, item and setting).
   */
  explained?: number | null;
  unexplained?: number | null;
  dropped?: number | null;
  recordedEntries?: number | null;
}

export interface ReviewDetail extends ReviewListItem {
  /** The sweep's failure text, "" otherwise. */
  error: string;
  window: { days: number; from: string; to: string };
  /** "" when there is no configuration finding. */
  fingerprint: string;
  unreadable: boolean;
  /** In baseline order (severity tier, unique cases, recency); [] while sweeping. */
  findings: ReviewFinding[];
  caseAggregates: Record<string, CaseAggregate>;
  agent: ReviewAgent;
}

export interface ReviewStarted {
  reviewId: string;
  state: ReviewState;
  requestedBy: string;
}

export interface ReviewAnnotation {
  annotationId: string;
  code: string;
  item: string;
  setting: string;
  valueFingerprint: string;
  status: Exclude<FindingStatus, 'new'>;
  reason: string;
  owner: string;
  expiresAt: string | null;
  createdAt: string;
}

/** The readiness report (Shutter.Setup.Doctor); a user without the operator role gets only a few of its keys. */
export type Health = Record<string, unknown> & {
  /** False on a site install: no demo, and the Scenario Player is switched off (CONTRACTS 12). */
  demo?: boolean;
  /**
   * The live hospital's switch and its cadence, as `GET /settings` `live` gives them, where an answer carries them. The
   * anonymous answer does not yet (CONTRACTS 12 lists its keys), so the sign-in page reads them only when it does.
   */
  live?: Pick<LiveStatus, 'enabled' | 'every_minutes'>;
  /**
   * What was last observed (v1.35, CONTRACTS 12): the newest run that reached a model (`live` or `record`, never the API
   * mimic), with `at` its start as an ISO UTC time, or null when none has. The anonymous answer carries it too.
   */
  last_live_run?: { at: string; status: string; member: string; model: string; mode: string } | null;
};

// ---- asking about a case (CONTRACTS 14: the deterministic card, the questions and their routes) ----

/** The two tiers: one agent in plain words, or the three specialists and the coordinator. */
export type QuestionTier = 'explain' | 'board';

/** A suggested question's place in its scenario's file: the conversation and its 1-based turn. */
export interface QuestionRef {
  conversation: string;
  turn: number;
}

export type QuestionState = 'pending' | 'answering' | 'answered' | 'schema_failed' | 'failed';

/** One turn of a suggested conversation, as knowledge/questions/<S>.json writes it, with the question asked for it. */
export interface SuggestedTurn {
  turn: number;
  tier: QuestionTier;
  text: string;
  /** The newest question asked for this turn and its state, or null when none has been. */
  asked: { questionId: string; state: QuestionState } | null;
}

/** GET /cases/{id}/questions/suggested; `conversations` is empty for a case with no scenario or no file (not a 404). */
export interface SuggestedQuestions {
  scenario: string;
  conversations: { id: string; turns: SuggestedTurn[] }[];
}

/** A change to one profile field, validated by the server against a copy of the profile (14.1). */
export interface SuggestedProfileChange {
  field: string;
  receiver?: string;
  from: string | boolean | null;
  to: string | boolean;
  why: string;
  affects: string[];
  /** False when the validator refuses the change: no draft is offered, and `problem` says why. */
  valid: boolean;
  problem?: string;
  /** True when `from` no longer matches the profile: no draft is offered. */
  stale: boolean;
}

/**
 * One fact Shutter.Util.WhatIf computes from the case's snapshot: a setting of the site profile its outcome turns on,
 * the value that would change it, and what the case would have done then. The only settings an agent may name.
 */
export interface WhatIfFact {
  /** W1, W2...: what an answer cites. */
  id: string;
  /** alternative: a catalogue alternative's `when`; policy: the tier's approval policy, or a receiver's cancels or merges. */
  kind: 'alternative' | 'policy' | string;
  /** setting: the setting behind the outcome (its change undoes it); alternative: what would make the alternative apply. */
  role: 'setting' | 'alternative' | 'policy' | string;
  flag: string;
  /** The profile field: authoritative_source, receivers[].history_policy, policy.2.single... */
  field: string;
  /** For a receivers[] field: the receiver's name. */
  receiver?: string;
  current: string | boolean | null;
  from: string | boolean | null;
  to: string | boolean;
  /** Whether the alternative's condition holds now. */
  holds_now: boolean;
  /** What the case would have done under the other value, in a sentence. */
  would: string;
  alternative?: { n: number; outcome: string; disposition?: string; when?: string; why?: string };
  /** The kinds of case the change would reach. */
  affects: string[];
  suggested_change: SuggestedProfileChange;
}

/** GET /cases/{id}/whatif: the deterministic card, no model; 404 not_found only for an unknown case. */
export interface WhatIf {
  case_id: string;
  receiver: string;
  category: string;
  /** The matched catalogue entry, and the outcome and disposition the case has now. */
  entry: string;
  outcome: string;
  outcome_ref: string;
  disposition: string;
  /** The site profile version the facts were computed against. */
  profile_version: number;
  note: string;
  facts: WhatIfFact[];
}

/** One value of what a message asked: from the message, read but open to doubt, or not there. */
export interface ReceiverCheckField {
  label: string;
  value: string;
  source: 'message' | 'doubtful' | 'unavailable';
}

/**
 * GET /cases/{id}/receiver-check: what to check at the receiver on a stopped case, with no model and no receiver call
 * (CONTRACTS 5.2). A person's guide: it has no verified, safe-to-resend or action field. 404 not_stopped otherwise.
 */
export interface ReceiverCheck {
  caseId: string;
  caseVersion: number;
  snapshotId: string;
  profileVersion: number;
  guideVersion: string;
  guideDigest: string;
  variant: string;
  receiverEvidence: 'read' | 'unavailable';
  evidenceNote: string;
  receiverRead: { at: string; state: string; ward: string; bed: string } | null;
  identity: {
    patientId: string;
    authority: string;
    encounterId: string;
    receiver: string;
    sourceSystem: string;
    messageType: string;
    controlId: string;
    timeLabel: string;
    time: string;
    messageRef: string;
    sourceRoute: string;
    collectedAt: string;
  };
  messageRequest: { kind: string; summary: string; note: string; fields: ReceiverCheckField[] };
  laterMovement: { summary: string; source: string } | null;
  queueWarning: string;
  checks: {
    id: string;
    where: string;
    compare: string[];
    meanings: { answer: string; label: string; text: string }[];
  }[];
  siteRunbook: string | null;
  unknown: string[];
  limitations: string[];
  report: string;
}

/** Shutter.Schema.Answer: what the Explain agent, and each board member, submits. */
export interface Answer {
  answer: string;
  /** Evidence ids of the model view, or W<n> fact ids. */
  cites: string[];
  confidence: 'high' | 'medium' | 'low' | string;
}

/** Shutter.Schema.BoardAnswer: the coordinator's synthesis; the fact references are W ids, never values. */
export interface BoardAnswer extends Answer {
  perspectives: { member: string; view: string }[];
  setting?: { fact: string; why?: string };
  under_alternative?: { fact: string; why?: string };
  suggested_change?: { fact: string; why?: string };
}

/** A question's agent run, as GET /cases/{id}/questions/{qid} lists it. */
export interface QuestionAgentRun {
  runId: string;
  role: string;
  member: string;
  status: string;
  mode: 'live' | 'record' | 'replay' | string | null;
  model: string | null;
  costUsd: number | null;
  durationMs: number | null;
  ensMessageId: string | null;
  error: string | null;
}

/** GET /cases/{id}/questions: one turn of a conversation and its answer (14.5). */
export interface CaseQuestion {
  questionId: string;
  caseId: string;
  conversation: string;
  turn: number;
  tier: QuestionTier;
  /** suggested: a turn of the scenario's file, recorded and replayable; free: live only. */
  source: 'suggested' | 'free';
  question: string;
  state: QuestionState;
  askedBy: string;
  askedAt: string;
  /** Null until set. */
  answeredAt: string | null;
  /** Why the answer was refused (schema_failed) or the run failed. */
  error: string | null;
  /** `replay` marks a recorded answer. */
  mode: 'live' | 'record' | 'replay' | string | null;
  model: string | null;
  costUsd: number | null;
  runs: number;
  recordKey: string | null;
  ensMessageId: string | null;
  /** The accepted answer, null until answered. */
  answer: Answer | BoardAnswer | null;
  /**
   * When a replayed answer was recorded live. The server does not send this yet: the provenance label reads it if it
   * is present and otherwise answeredAt.
   */
  recordedAt?: string | null;
}

/** GET /cases/{id}/questions: oldest first. */
export interface CaseQuestions {
  items: CaseQuestion[];
  total: number;
}

/** GET /cases/{id}/questions/{qid}: the list's fields and what the answer was made from. */
export interface CaseQuestionDetail extends CaseQuestion {
  /** The what-if facts as handed to the agents. */
  facts: WhatIfFact[];
  memberAnswers: { member: string; status: string; answer?: Answer; error?: string }[];
  /** What the core resolved from its own facts (14.4), never from the agent's text. */
  resolved: {
    setting?: WhatIfFact;
    under_alternative?: WhatIfFact;
    suggested_change?: SuggestedProfileChange;
  };
  agentRuns: QuestionAgentRun[];
}

/** POST /cases/{id}/questions: a fresh question, or a suggested turn, in a conversation (a new one when none is named). */
export type AskQuestion = { tier: QuestionTier; conversation?: string } & (
  { question: string; suggested?: never } | { suggested: QuestionRef; question?: never }
);

/** POST /cases/{id}/questions answers 202 with where the question sits. */
export interface QuestionAsked {
  questionId: string;
  conversation: string;
  turn: number;
  tier: QuestionTier;
  source: 'suggested' | 'free';
  state: QuestionState;
  askedBy: string;
}

// ---- asking about a page (CONTRACTS 14.6: the Ask Shutter panel on every page but a case's) ----

/**
 * What the web app sends with a question about a page: a short structured summary of what is in view, ids and labels
 * only (features/assistant/screen.ts builds it), at most 4000 characters as the server reads it. Plain keys, three
 * levels, forty entries in one place, texts of at most 200 characters.
 */
export type ScreenContext = Record<string, unknown>;

/** POST /page-questions: the page's name (a lower-case word with hyphens), the question (1 to 500 characters), the summary. */
export interface AskPageQuestion {
  page: string;
  question: string;
  context: ScreenContext;
}

/** POST /page-questions answers 202 with the question's id. */
export interface PageQuestionAsked {
  questionId: string;
  page: string;
  state: QuestionState;
  askedBy: string;
}

/** GET /page-questions/{qid}: the question, its state and its answer (the summary is not sent back: the asker sent it). */
export interface PageQuestion {
  questionId: string;
  tier: 'page';
  page: string;
  question: string;
  state: QuestionState;
  askedBy: string;
  askedAt: string;
  answeredAt: string | null;
  error: string | null;
  /** live, or the run the API mimic answered (model `mock`); the trial's mock marks its own `replay`. */
  mode: 'live' | 'record' | 'replay' | string | null;
  model: string | null;
  costUsd: number | null;
  ensMessageId: string | null;
  /**
   * The run's message in the Management Portal, under the portal path of the namespace the agent ran in, as the server
   * builds it (Dispatch.MessageLink); null with `ensMessageId`. The app never builds it from a fixed path.
   */
  messageLink: string | null;
  /** The accepted answer, null until answered; its cites are ids the summary listed, or `page`. */
  answer: Answer | null;
  /** When the trial's answer was made, when it carries it (the mock does; the server does not send it). */
  recordedAt?: string | null;
}

/** POST /site-profile/setup-turns (CONTRACTS 14.7): what a person typed about one receiver of the draft. */
export interface SendSetupTurn {
  /** The conversation's id, as the first turn's answer gave it; left out for a first turn. */
  conversation?: string;
  /** The receiver the answer is about, by its name in the draft. */
  receiver: string;
  /** What the person typed, 1 to 500 characters. */
  text: string;
  /** The draft as the page holds it. */
  draft: SiteProfile;
  /** The stored version the draft was made from. */
  baseVersion: number;
  /** The page's count of the draft's changes, echoed back. */
  draftRevision: number;
}

/** POST /site-profile/setup-turns answers 202 with the turn's id and the conversation's. */
export interface SetupTurnAsked {
  turnId: string;
  conversation: string;
  state: QuestionState;
}

/** One answer Ask Shutter drafted: the field, the value, the person's quoted words and the draft's value it replaces. */
export interface SetupProposal {
  field: string;
  receiver: string;
  to: string | number;
  quote: string;
  from: string | number | boolean | null;
}

/** The turn as the core accepted it: what Ask Shutter says, what it drafted and the question it suggests next. */
export interface SetupTurnBody {
  say: string;
  proposals: SetupProposal[];
  ask: { field: string; receiver: string } | null;
}

/** GET /site-profile/setup-turns/{id}: the turn, its state and, once accepted, what was said and drafted. */
export interface SetupTurnView {
  turnId: string;
  conversation: string;
  receiver: string;
  text: string;
  state: QuestionState;
  baseVersion: number;
  draftRevision: number;
  askedBy: string;
  askedAt: string;
  answeredAt: string | null;
  error: string | null;
  mode: string | null;
  model: string | null;
  costUsd: number | null;
  ensMessageId: string | null;
  /** The run's message in the Management Portal, as the server builds it (Dispatch.MessageLink); null with `ensMessageId`. */
  messageLink: string | null;
  turn: SetupTurnBody | null;
}

/** One row of a warehouse history read, reduced: exactly as the site's export gave it, and never the patient again. */
export interface WarehouseRow {
  source_event_id: string;
  revision: number;
  record_status: 'active' | 'cancelled' | 'retracted';
  encounter_authority: string | null;
  encounter_id: string | null;
  event_kind: string;
  event_time: string | null;
  time_precision: string;
  source_recorded_at: string | null;
  source_modified_at: string | null;
  ward: string | null;
  bed: string | null;
  supersedes_event_id: string | null;
}

/** One read of warehouse history (docs/warehouse-history.md): historical context for a person, used by no decision. */
export interface WarehouseRead {
  readAt: string;
  readBy: string;
  status: 'ok' | 'no_rows' | 'no_batch' | 'no_identity' | 'withheld' | 'invalid' | 'unavailable';
  /** Why, for invalid and unavailable. */
  category: string;
  dataset: string;
  generation: string;
  batch: string;
  sequence: number | null;
  sourceSystem: string;
  receiverReference: string;
  sourceWatermark: string;
  watermarkKnown: boolean;
  historyCompleteFrom: string;
  publishedAt: string;
  ageMinutes: number | null;
  freshness: 'within' | 'older' | 'unknown';
  rowCount: number;
  truncated: boolean;
  generationChanged: boolean;
  queryVersion: string;
  resultDigest: string;
  rows: WarehouseRow[];
}

/** GET and POST /cases/{id}/warehouse-history. */
export interface WarehouseHistoryView {
  enabled: boolean;
  read: WarehouseRead | null;
}
