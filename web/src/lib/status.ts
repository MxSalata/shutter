import {
  IconBroadcast,
  IconChecks,
  IconCircleCheck,
  IconCircleMinus,
  IconCircleOff,
  IconCircleX,
  IconClock,
  IconCode,
  IconCopyCheck,
  IconDeviceDesktop,
  IconFileDescription,
  IconHandStop,
  IconListDetails,
  IconLockCancel,
  IconMinus,
  IconPlayerPlay,
  IconPlayerSkipForward,
  IconProgress,
  IconQuestionMark,
  IconRepeat,
  IconSend,
  IconShieldCheck,
  IconShieldQuestion,
  IconShieldX,
  IconTargetOff,
  IconTool,
  IconUserCheck,
  IconUserQuestion,
  IconUsers,
  IconAlertCircle,
  IconAlertTriangle,
  IconInfoCircle,
} from '@tabler/icons-react';
import type { AgentRun, CaseState, CaseSummary, IncidentSummary, Mode, Scenario } from '@/api/types';
import { humanize, plural } from './format';
import type { Status, Tone } from './tone';

/**
 * Every status the app shows, by role, in the five tones of tone.ts. Each role is a field of its own (the case's
 * state, its disposition, the gate, the approval, the writes, the verification, where an agent's answer came from),
 * never one status read off another: a resolved case is not by itself a verified write, and an escalation is a
 * person's turn, not a failure.
 */

const s = (tone: Tone, label: string, hint?: string, icon?: Status['icon']): Status => ({
  tone,
  label,
  hint,
  icon,
});

const RUNNING = IconProgress;

/** The case workflow's states: information while it runs, attention when a person is needed, blocking when stopped. */
export const CASE_STATES: Record<string, Status> = {
  detected: s('info', 'Detected', 'The failure was seen; the case is open', RUNNING),
  collecting: s(
    'info',
    'Collecting',
    'Reading the message, the downstream system and the message store',
    RUNNING,
  ),
  investigating: s('info', 'Investigating', 'The board is reviewing the evidence', RUNNING),
  grouped: s(
    'info',
    'Grouped',
    'Held by an incident: released in order with the other failures to the same receiver',
    IconListDetails,
  ),
  proposed: s('info', 'Proposed', 'A plan was proposed', RUNNING),
  gated: s('info', 'Gated', 'The gate checked the plan', RUNNING),
  rehearsing: s('info', 'Rehearsing', "The downstream system's dry run of the exact action", RUNNING),
  awaiting_approval: s(
    'attention',
    'Waiting for approval',
    'A person with the approver role must approve or reject the plan',
    IconUserQuestion,
  ),
  approved: s(
    'info',
    'Released',
    "Released by a person or the site's written policy; the receiver is read once more and the gate checks again before dispatch",
    RUNNING,
  ),
  executing: s('info', 'Executing', 'The conditional write is being sent', RUNNING),
  verifying: s('info', 'Verifying', "Reading the receiver's committed history and receipts", RUNNING),
  resolved: s(
    'neutral',
    'Resolved',
    'Closed with an outcome; the receipt says what was written and what the verifier found',
    IconCircleCheck,
  ),
  blocked: s(
    'blocking',
    'Blocked',
    'Stopped: a check or a person said no; nothing more is sent',
    IconHandStop,
  ),
  escalated: s('attention', 'Escalated', 'Handed to a person to decide', IconUserQuestion),
  failed: s('blocking', 'Failed', 'The workflow itself failed', IconAlertCircle),
};

export const caseState = (state: string): Status =>
  CASE_STATES[state] ?? s('neutral', humanize(state), undefined, IconMinus);

/** How a case was handled. A disposition is a decision, not a result: neutral, except where a person is needed. */
export const DISPOSITIONS: Record<string, Status> = {
  resend: s(
    'neutral',
    'Resend',
    'Send the same operation again, conditional on the receiver version, after rehearsal and the gate',
    IconRepeat,
  ),
  reconcile: s('neutral', 'Reconcile', 'It was applied already: record that, send nothing', IconChecks),
  superseded: s(
    'neutral',
    'Superseded',
    'A later event moved the encounter on: sending it now would undo that',
    IconPlayerSkipForward,
  ),
  more_evidence: s('attention', 'More evidence', 'The evidence does not decide it yet', IconQuestionMark),
  escalate: s('attention', 'Escalate', 'A person must decide', IconUserQuestion),
  handled_by_hand: s(
    'neutral',
    'Handled by hand',
    'The team corrected the systems by hand, and a person closed the case; Shutter did not verify the correction',
    IconTool,
  ),
  abandoned: s(
    'neutral',
    'Abandoned',
    'An approver gave the case up after its workflow stopped moving; nothing more is sent, and it can be reinvestigated',
    IconCircleOff,
  ),
};

export const disposition = (d: string): Status =>
  DISPOSITIONS[d] ?? s('neutral', humanize(d), undefined, IconListDetails);

/** A FHIR case's resend: one version-aware update after its own approval; the HL7 message is not sent again. */
export const FHIR_RESEND: Status = s(
  'neutral',
  'One FHIR update',
  "One version-aware update (If-Match) after this case's own approval; no dry run; the HL7 message is not sent again",
  IconRepeat,
);

/** One gate check, in four states: a check a plan that writes nothing does not need is not counted as passed. */
export type CheckState = 'passed' | 'blocked' | 'unknown' | 'not_applicable' | 'later';

export const CHECK_STATES: Record<CheckState, Status> = {
  passed: s('positive', 'Passed', 'The check passed', IconShieldCheck),
  blocked: s('blocking', 'Blocked', 'The check failed: no write', IconShieldX),
  unknown: s(
    'blocking',
    'Unknown: blocks a write',
    'The check could not be decided; an unknown blocks a write as surely as a failure',
    IconShieldQuestion,
  ),
  not_applicable: s(
    'neutral',
    'Not applicable',
    'Not checked here: the plan writes nothing, or there is nothing to check against',
    IconMinus,
  ),
  later: s(
    'neutral',
    'Checked later',
    'Not checked at this stage: it is checked before any write',
    IconMinus,
  ),
};

/**
 * The reason codes the gate (Gate.cls) gives a check it passes without checking anything: no write proposed, a check
 * of a later stage, no catalogue installed, a message that names no encounter to compare; and the FHIR gate's
 * rehearsal row, since no dry run exists for that receiver (its detail says what stands in its place).
 */
export const NOT_APPLICABLE_CODES = [
  'NOT_APPLICABLE',
  'NOT_YET_REQUIRED',
  'NOT_CONFIGURED',
  'NO_ENCOUNTER',
  'FHIR_NO_DRY_RUN_SUBSTITUTED',
];

/** A check that belongs to a later stage: on a case waiting for authorization, "not applicable" would misread. */
const LATER_CODE = 'NOT_YET_REQUIRED';

export function checkState(c: { result: string; reason_code?: string }): CheckState {
  if (c.result === 'block') return 'blocked';
  if (c.result === 'pass') {
    if (c.reason_code === LATER_CODE) return 'later';
    return NOT_APPLICABLE_CODES.includes(c.reason_code ?? '') ? 'not_applicable' : 'passed';
  }
  return 'unknown';
}

/** "6 passed, 3 not applicable": the checks of a decision by state, the empty states left out. */
export function checkCounts(checks: { result: string; reason_code?: string }[]): string {
  const order: CheckState[] = ['passed', 'blocked', 'unknown', 'later', 'not_applicable'];
  const states = checks.map(checkState);
  return order
    .map((k) => [k, states.filter((x) => x === k).length] as const)
    .filter(([, n]) => n > 0)
    .map(([k, n]) => `${n} ${k === 'unknown' ? 'unknown' : CHECK_STATES[k].label.toLowerCase()}`)
    .join(', ');
}

/** A gate decision's outcome, counting only the applicable checks as passed. */
export function gateOutcome(outcome: string, checks: { result: string; reason_code?: string }[]): Status {
  const states = checks.map(checkState);
  const n = (k: CheckState) => states.filter((x) => x === k).length;
  const applicable = states.length - n('not_applicable') - n('later');
  const na = [
    n('not_applicable') ? `; ${n('not_applicable')} not applicable` : '',
    n('later') ? `; ${n('later')} checked later` : '',
  ].join('');
  if (outcome === 'pass')
    return s(
      'positive',
      applicable
        ? `Passed ${n('passed')} of ${applicable} applicable check${applicable === 1 ? '' : 's'}`
        : 'Passed',
      `Every check that applies to this plan passed${na}`,
      IconShieldCheck,
    );
  if (outcome === 'block')
    return s(
      'blocking',
      'Blocked',
      `${n('blocked')} check${n('blocked') === 1 ? '' : 's'} blocked the write${n('unknown') ? `, ${n('unknown')} unknown` : ''}`,
      IconShieldX,
    );
  return s(
    'blocking',
    'Unknown: write blocked',
    'A check could not be decided, and an unknown blocks a write',
    IconShieldQuestion,
  );
}

/** What the downstream system answered a write. An acknowledgement is never called verified. */
export const ATTEMPTS: Record<string, Status> = {
  applied: s(
    'info',
    'Acknowledged',
    'The downstream system answered 201; verification reads what it committed',
    IconSend,
  ),
  already_committed: s(
    'info',
    'Already committed',
    'The downstream system had committed this operation before',
    IconSend,
  ),
  uncertain: s(
    'attention',
    'Outcome unknown',
    'The write may or may not have been committed; reconciled by its key',
    IconQuestionMark,
  ),
  version_conflict: s(
    'blocking',
    'Refused: the receiver changed',
    'The expected version no longer matched; nothing was written',
    IconCircleX,
  ),
  refused: s('blocking', 'Refused', 'The downstream system refused the write', IconCircleX),
  error: s('blocking', 'Error', 'The write could not be sent', IconAlertCircle),
};

export const attempt = (outcome: string): Status => ATTEMPTS[outcome] ?? s('neutral', humanize(outcome));

/**
 * What a FHIR server answered the one version-aware update (If-Match) of a FHIR case: its own hints, since the shared
 * ones speak of a 201 and a receipt key that a FHIR server has neither of.
 */
export const FHIR_ATTEMPTS: Record<string, Status> = {
  applied: s(
    'info',
    'Acknowledged',
    'The FHIR server accepted the update; verification reads the version it committed from its history',
    IconSend,
  ),
  uncertain: s(
    'attention',
    'Outcome unknown',
    'The update may or may not have been committed; the verifier looks for its marker in the history',
    IconQuestionMark,
  ),
  version_conflict: s(
    'blocking',
    'Refused: the Encounter changed',
    'The version named in If-Match was no longer current; nothing was written',
    IconCircleX,
  ),
  refused: s('blocking', 'Refused', 'The FHIR server refused the update', IconCircleX),
  error: s('blocking', 'Error', 'The update could not be sent', IconAlertCircle),
};

export const fhirAttempt = (outcome: string): Status => FHIR_ATTEMPTS[outcome] ?? attempt(outcome);

/** A FHIR update that Shutter's own last check before the socket stopped: nothing reached the FHIR server. */
export const FHIR_NOT_SENT: Status = s(
  'blocking',
  "Not sent: Shutter's last check stopped it",
  'Shutter checked once more just before sending and stopped; nothing reached the FHIR server',
  IconHandStop,
);

/** What the verifier found at the receiver; the two last are what a case without a verification says. */
export const VERIFICATIONS: Record<string, Status> = {
  verified: s('positive', 'Effect verified at the receiver', undefined, IconCircleCheck),
  unresolved: s('attention', 'Not established', undefined, IconQuestionMark),
  not_committed: s('blocking', 'Not committed at the receiver', undefined, IconCircleX),
  failed: s('blocking', 'Contradiction: a person must check', undefined, IconCircleX),
  pending: s('info', 'Verification pending', undefined, IconClock),
  not_applicable: s('neutral', 'Not applicable: no Shutter write', undefined, IconMinus),
  by_hand: s(
    'neutral',
    'Not verified by Shutter',
    'A person closed the case; Shutter did not check the receiver itself',
    IconMinus,
  ),
};

export const verification = (outcome: string): Status =>
  VERIFICATIONS[outcome] ?? s('neutral', humanize(outcome));

/**
 * A FHIR case's verifier outcomes where they differ: a history the receiver returned is not proof that no version was
 * committed, and an unsettled write is an unknown outcome.
 */
export const FHIR_VERIFICATIONS: Record<string, Status> = {
  not_committed: s('attention', 'Not found in the history read', undefined, IconQuestionMark),
  unresolved: s('attention', 'Outcome unknown', undefined, IconQuestionMark),
};

export const fhirVerification = (outcome: string): Status =>
  FHIR_VERIFICATIONS[outcome] ?? verification(outcome);

/** The writes a run made: information when there were some, neutral when none. Proposed and made are kept apart. */
export function writes(n: number): Status {
  return n
    ? s('info', `${n} write${n === 1 ? '' : 's'}`, 'Writes that reached the receiver', IconSend)
    : s('neutral', '0 writes', 'Nothing was written to the receiver', IconMinus);
}

export function proposedWrites(n: number): Status {
  return s(
    'info',
    `Proposed: ${n} write${n === 1 ? '' : 's'}`,
    'What the plan would write; nothing is sent before the gate and the release',
    IconFileDescription,
  );
}

/**
 * Where an answer came from, which is how a run executed and never who proposed its plan (the mode says that): a live
 * model call on IRIS, a recorded run replayed on IRIS, the rules with no model at all, or the trial's recording, which
 * is shown in the browser and runs nothing. Each is read from what the run or the page itself records, never from the
 * address or the account.
 */
export const PROVENANCE: Record<'live' | 'replay' | 'rules' | 'recording', Status> = {
  live: s('info', 'Live model', 'A model was called for this run', IconBroadcast),
  replay: s(
    'neutral',
    'Recorded replay',
    'Replayed from a recorded live run: no model was called now',
    IconPlayerPlay,
  ),
  rules: s('neutral', 'Rules only', 'No model: the deterministic rules decided', IconCode),
  recording: s(
    'neutral',
    'Browser recording',
    'A recording shown in this browser: no new inference, and nothing reached IRIS',
    IconDeviceDesktop,
  ),
};

/** A run a model answered: neither a replay nor one the API mimic (a test fixture, model `mock`) answered. */
const calledAModel = (r: AgentRun) => r.mode !== 'replay' && r.model !== 'mock';

/**
 * Where an agent's answer came from on a case as IRIS ran it: the rules, a live model, a recorded replay, or the site's
 * policy. It is read from the case's own investigation runs (Ask's left out), so a run that fell back to its recordings,
 * or that the API mimic answered, is never called live. The case page says it through `provenanceOf`, and a scenario
 * run's banner from the run's own case; both read this one rule.
 */
export function ranOnIris(mode: string, runs: AgentRun[] | null | undefined): Status {
  if (mode === 'rules') return PROVENANCE.rules;
  if (runs === undefined) return { tone: 'neutral', label: 'Unknown' };
  // Ask's runs answer questions about the case, not the investigation (runClock's investigationRuns)
  const list = (runs ?? []).filter((r) => !r.questionId);
  if (!list.length)
    return {
      ...PROVENANCE.rules,
      label: mode === 'policy' ? "No model: the site's policy" : 'No agent run yet',
      hint: undefined,
    };
  if (list.some(calledAModel)) return PROVENANCE.live;
  if (list.some((r) => r.mode !== 'replay'))
    return {
      ...PROVENANCE.rules,
      label: 'API mimic',
      hint: 'No model was called: the API mimic, a test fixture, answered',
    };
  return PROVENANCE.replay;
}

/** The release of a write: a person or the site's written policy releases it, after the gate. */
export const APPROVALS: Record<string, Status> = {
  awaiting: s(
    'attention',
    'Waiting for approval',
    'A person with the approver role must approve or reject the plan',
    IconUserQuestion,
  ),
  approved: s('info', 'Approved', 'Released by a person; the gate checks again at dispatch', IconUserCheck),
  policy: s(
    'info',
    "Released by the site's written policy",
    'The site profile releases this kind of write without a person; the gate still checks it',
    IconFileDescription,
  ),
  rejected: s('blocking', 'Rejected', 'A person rejected the plan: nothing is sent', IconCircleX),
  revoked: s(
    'blocking',
    'Approval revoked',
    'An earlier approval no longer authorises a write: its plan, evidence or receiver changed, or its write was spent',
    IconLockCancel,
  ),
  not_required: s(
    'neutral',
    'Not required',
    'The plan writes nothing, so nothing needs releasing',
    IconMinus,
  ),
};

/**
 * A precedent's decision (CONTRACTS 6.4): approved means a person approved and the write was verified at the receiver,
 * so it is positive, as a verified effect is; rejected is blocking, as a rejection is. A retired one counts for nothing
 * and is neutral. These say what happened before, never what to do now.
 */
export const PRECEDENT_DECISIONS: Record<string, Status> = {
  approved: s(
    'positive',
    'Approved, verified',
    'A person approved the plan and the write was verified at the receiver',
    IconUserCheck,
  ),
  rejected: s('blocking', 'Rejected', 'A person rejected the plan: nothing was sent', IconCircleX),
  retired: s(
    'neutral',
    'Retired',
    'Retired by an approver: it stays on record and counts for nothing',
    IconCircleOff,
  ),
};

/** A production review's finding severities: blocking, attention, information and neutral, highest first. */
export const SEVERITY_STATUS: Record<string, Status> = {
  high: s('blocking', 'High', undefined, IconAlertCircle),
  medium: s('attention', 'Medium', undefined, IconAlertTriangle),
  low: s('info', 'Low', undefined, IconInfoCircle),
  info: s('neutral', 'Info', undefined, IconInfoCircle),
};

/**
 * Who releases a write of a kind at a tier, as the site profile answers it: the site's written policy (information, so
 * it stands out), a person (attention: a person is needed), a person for each chain, or the board (neutral). One map
 * for the site profile's matrix, its receiver cards and a case's receiver line.
 */
export const RELEASES: Record<string, Status> = {
  automatic: s(
    'info',
    "The site's written policy",
    'Released by the site profile without a person, after the gate',
    IconFileDescription,
  ),
  approval: s('attention', 'A person', 'One approval by a person with the approver role', IconUserCheck),
  per_chain: s(
    'attention',
    'A person, per chain',
    "A person approves each chain's release on its own",
    IconUserCheck,
  ),
  board: s(
    'neutral',
    'The board decides',
    'The board of agents decides; a person releases its plan',
    IconUsers,
  ),
};

export const release = (value: string): Status => RELEASES[value] ?? s('neutral', humanize(value));

/** The states a case passes through while its workflow runs, before it ends or waits for a person. */
const RUNNING_STATES: readonly CaseState[] = [
  'detected',
  'collecting',
  'investigating',
  'grouped',
  'proposed',
  'gated',
  'rehearsing',
  'approved',
  'executing',
  'verifying',
];

/** What a case needs for its outcome: the summary's state and disposition, and what it wrote and verified when sent. */
export type OutcomeCase = Pick<CaseSummary, 'state' | 'disposition'> &
  Partial<Pick<CaseSummary, 'writes' | 'verification' | 'receiver' | 'headline'>> & { mode?: Mode | string };

/** The part of a scenario its cases are compared with. */
export type ExpectedScenario = Pick<Scenario, 'id' | 'expected'>;

export interface Expectation {
  /** as-expected: matches; stopped: blocked by the gate where the scenario expects no block; differs: not expected. */
  kind: 'as-expected' | 'stopped' | 'differs' | 'unknown';
  label: string;
  /** The disposition the scenario expects of this case, when one applies. */
  expects?: string;
}

/**
 * How a case compares with its scenario's expectation, where one applies: the receiver's own expectation when the
 * scenario names one (S22), the mode's own additions when it has them (S21 in Rules only mode), and none for an incident
 * scenario (S11, S12: their expectation is per encounter) or a scenario with no expected disposition. Unknown, too,
 * while the case has not ended or waits for a person's approval.
 */
export function expectationOf(c: OutcomeCase, scenario?: ExpectedScenario | null): Expectation {
  const unknown: Expectation = { kind: 'unknown', label: '' };
  const base = scenario?.expected;
  if (!scenario || !base || base.incident) return unknown;
  const byMode = c.mode ? base.by_mode?.[c.mode as Mode] : undefined;
  const e = byMode ? { ...base, ...byMode } : base;
  const receiver = c.receiver ? e.by_receiver?.[c.receiver] : undefined;
  const expects = receiver ? receiver.disposition : e.disposition;
  const write = receiver ? receiver.write : e.write;
  if (!expects) return unknown;
  const matches = c.disposition === expects || (e.acceptable ?? []).includes(c.disposition);
  if (c.state === 'blocked')
    return e.blocked_by
      ? { kind: 'as-expected', label: 'As expected', expects }
      : { kind: 'stopped', label: `Stopped by the gate; ${scenario.id} expects ${expects}`, expects };
  if (c.state === 'resolved') {
    const wroteWrongly = (c.writes ?? 0) > 0 && write === false;
    return !matches || wroteWrongly
      ? { kind: 'differs', label: `Not the expected outcome: ${scenario.id} expects ${expects}`, expects }
      : { kind: 'as-expected', label: 'As expected', expects };
  }
  if (c.state === 'escalated' && matches) return { kind: 'as-expected', label: 'As expected', expects };
  return unknown;
}

/** The case outcome's kinds, one per row of the rule below, for counting and filtering. */
export type CaseOutcomeKey =
  | 'handled-by-hand'
  | 'abandoned'
  | 'closed-by-reset'
  | 'already-delivered'
  | 'delivered-by-engine'
  | 'resent-by-shutter'
  | 'awaiting-approval'
  | 'escalated'
  | 'blocked'
  | 'failed'
  | 'running'
  | 'not-as-expected'
  | 'not-committed'
  | 'contradiction'
  | 'unverified'
  | 'delivered'
  | 'nothing-to-send-verified'
  | 'nothing-to-send'
  | 'resolved';

export type CaseOutcome = Status & { short: string; key: CaseOutcomeKey };

const o = (
  key: CaseOutcomeKey,
  tone: Tone,
  label: string,
  short: string,
  icon: Status['icon'],
  hint?: string,
): CaseOutcome => ({ key, tone, label, short, icon, hint });

/**
 * The engine's own sentence on a case whose message it delivered without Shutter (EngineWords.DeliveredWords), which is the
 * case's headline then: "Delivered by the engine at 03:43 (header 633400); ...". Empty on any other case.
 */
export function engineDelivered(c: { state: string; headline?: string | null }): string {
  if (!['resolved', 'blocked', 'escalated'].includes(c.state)) return '';
  const words = c.headline ?? '';
  return /^(Delivered by the engine|IRIS marked (this|the) delivery Completed)/.test(words) ? words : '';
}

/** How a case's message went on by another way than a write of Shutter's own, in the words each part of a page needs. */
export interface WentOn {
  /** The sentence the server put at the head of the case, whole. */
  words: string;
  /** Who sent it on: the engine by itself, the engine with acceptance not established, or Shutter under an approval. */
  by: 'engine' | 'completed' | 'shutter';
  /** What became of it, for the hop on the map and beside what happened first: "Delivered by the engine". */
  label: string;
  /** The badge while the case is still open: a person has yet to look and close it. */
  open: { label: string; short: string };
  /** In place of a proposed action, which would tell a person to send a message again that has gone. */
  nothingProposed: string;
}

/**
 * A case whose message the engine delivered, or that Shutter sent again under an outage's approval, open or closed: the one
 * place that says so for the case's headline, its map, "What happened", its badge and the list. Undefined on any other
 * case, one that a person has closed among them, whose headline is what that person wrote.
 */
export function wentOn(c: { state: string; headline?: string | null }): WentOn | undefined {
  const delivered = engineDelivered(c);
  if (delivered)
    return delivered.startsWith('IRIS')
      ? {
          words: delivered,
          by: 'completed',
          label: 'Completed by the engine, acceptance not established',
          open: { label: 'Completed by the engine: a person checks', short: 'Completed, to check' },
          nothingProposed: 'None: the engine has finished with it',
        }
      : {
          words: delivered,
          by: 'engine',
          label: 'Delivered by the engine',
          open: { label: 'Delivered by the engine: a person checks', short: 'Delivered, to check' },
          nothingProposed: 'None: the engine has delivered it',
        };
  const words = c.headline ?? '';
  if (['resolved', 'blocked', 'escalated'].includes(c.state) && words.startsWith('Resent by Shutter'))
    return {
      words,
      by: 'shutter',
      label: 'Sent again by Shutter, approved',
      open: { label: 'Sent again by Shutter: a person checks', short: 'Sent again, to check' },
      nothingProposed: 'None: Shutter has sent it again',
    };
  return undefined;
}

/**
 * Whether the engine's sentence says that the receiver may hold the message twice (EngineCheck, CONTRACTS 5): somebody
 * has to look there, closed case or not.
 */
export const mayHoldTwice = (c: { state: string; headline?: string | null }): boolean =>
  /may hold this message twice/.test(engineDelivered(c));

/**
 * What came of a case, coloured by its outcome rather than its workflow state: the first rule that matches wins. A
 * verification knows a write landed, not that it was right, so a delivery reads "Delivered: verified at the receiver",
 * never "recovered"; and a resolved case its scenario did not expect (rules alone's S8 resend, C-000021) is blocking,
 * however verified. The writes and the verification count only when the summary sends them; without them a resolved
 * case is "Resolved", as before. `label` is the long form (the case page, a list badge's tooltip), `short` the list's.
 */
export function caseOutcome(c: OutcomeCase, scenario?: ExpectedScenario | null): CaseOutcome {
  if (c.disposition === 'handled_by_hand')
    return o('handled-by-hand', 'neutral', 'Handled by hand', 'Handled by hand', IconTool);
  // A later scenario run's reset closed it (Shutter.Store.Case Open, 1.4.8): abandoned by the system, not by a person
  if (
    c.disposition === 'abandoned' &&
    (c.headline ?? '').startsWith('Abandoned: another scenario run reset the receiver')
  )
    return o(
      'closed-by-reset',
      'neutral',
      'Closed when another scenario run reset the receiver',
      'Closed by a reset',
      IconCircleOff,
    );
  if (c.disposition === 'abandoned')
    return o('abandoned', 'neutral', 'Abandoned', 'Abandoned', IconCircleOff);
  // An outage's resend the receiver refused as already held (v1.53): its word, not a verification
  if (c.disposition === 'already_delivered')
    return o('already-delivered', 'neutral', 'Already delivered', 'Already delivered', IconCopyCheck);
  if (c.state === 'awaiting_approval')
    return o(
      'awaiting-approval',
      'attention',
      'Waiting for approval',
      'Waiting for approval',
      IconUserQuestion,
    );
  // Still open, and its message has gone: that before the state, which stays the case's own and counts as before
  const gone = ['escalated', 'blocked'].includes(c.state) && !c.writes ? wentOn(c) : undefined;
  if (gone)
    return o(
      c.state === 'escalated' ? 'escalated' : 'blocked',
      'attention',
      gone.open.label,
      gone.open.short,
      IconUserQuestion,
      'The message has gone since the case opened; the case stays open until a person has checked and closes it',
    );
  if (c.state === 'escalated')
    return o('escalated', 'attention', 'Escalated: a person decides', 'Escalated', IconUserQuestion);
  // "Nothing sent" only when the writes were read: a case reopened after a lost answer can be blocked with its write held
  if (c.state === 'blocked')
    return o(
      'blocked',
      'blocking',
      c.writes === 0 ? 'Blocked: nothing sent' : c.writes ? 'Blocked: an earlier write went out' : 'Blocked',
      'Blocked',
      IconHandStop,
    );
  if (c.state === 'failed') return o('failed', 'blocking', 'Failed', 'Failed', IconAlertCircle);
  if (RUNNING_STATES.includes(c.state)) {
    const label = caseState(c.state).label;
    return o('running', 'info', label, label, IconProgress);
  }
  if (c.state === 'resolved') {
    // The engine got it through by itself: its record, not a verification
    const sent = c.writes ? undefined : wentOn(c);
    if (sent && sent.by !== 'shutter')
      return o(
        'delivered-by-engine',
        'neutral',
        'Delivered by the engine',
        'Delivered by the engine',
        IconCircleCheck,
        'The engine delivered it by itself after the case opened; Shutter sent nothing',
      );
    // An outage's resend, approved by a person: the engine sent the stored message again, which is no write of Shutter's own
    if (sent)
      return o(
        'resent-by-shutter',
        'neutral',
        'Sent again by Shutter, approved with the outage',
        'Sent again, approved',
        IconCircleCheck,
        'A person approved it with the outage, and the engine sent the stored message again',
      );
    const expectation = expectationOf(c, scenario);
    if (expectation.kind === 'differs')
      return o('not-as-expected', 'blocking', expectation.label, 'Not as expected', IconTargetOff);
    const known = c.writes !== undefined && c.verification !== undefined;
    if (known && c.verification === 'not_committed')
      return o(
        'not-committed',
        'blocking',
        "Didn't take effect at the receiver",
        "Didn't take effect",
        IconCircleX,
      );
    if (known && c.verification === 'failed')
      return o(
        'contradiction',
        'blocking',
        'Contradiction at the receiver: a person must check',
        'Contradiction',
        IconCircleX,
      );
    if (known && c.verification === 'unresolved')
      return o(
        'unverified',
        'attention',
        "Couldn't verify at the receiver",
        "Couldn't verify",
        IconQuestionMark,
      );
    if (known && c.verification === 'verified')
      return (c.writes ?? 0) > 0
        ? o(
            'delivered',
            'positive',
            'Delivered: verified at the receiver',
            'Delivered, verified',
            IconCircleCheck,
          )
        : o(
            'nothing-to-send-verified',
            'positive',
            'Nothing to send: verified at the receiver',
            'Nothing to send, verified',
            IconCircleCheck,
          );
    // A superseded or reconciled case sends nothing by its nature, so its writes need not be sent to say so
    if ((c.writes === undefined || c.writes === 0) && ['superseded', 'reconcile'].includes(c.disposition))
      return o('nothing-to-send', 'neutral', 'Nothing to send', 'Nothing to send', IconCircleMinus);
  }
  return o(
    'resolved',
    'neutral',
    c.state === 'resolved' ? 'Resolved' : humanize(c.state),
    c.state === 'resolved' ? 'Resolved' : humanize(c.state),
    IconCircleCheck,
    'Closed. The record does not say what was written or verified.',
  );
}

/** The incident outcome's kinds, for counting and filtering. */
export type IncidentOutcomeKey =
  'verified' | 'stopped' | 'rejected' | 'person' | 'taking' | 'running' | 'closed';

/**
 * What came of an incident, from its state and its chains' states (`progress.byState`): every chain verified is
 * positive; a chain stopped or rejected is blocking; a chain escalated or waiting for a person is attention; while
 * open, it is taking cases (information).
 */
export function incidentOutcome(
  i: Pick<IncidentSummary, 'state' | 'progress'>,
): Status & { key: IncidentOutcomeKey } {
  const by = i.progress?.byState ?? {};
  const chains = i.progress?.chains ?? Object.values(by).reduce((a, b) => a + b, 0);
  const n = (k: string) => by[k] ?? 0;
  if (n('stopped'))
    return {
      key: 'stopped',
      tone: 'blocking',
      label: `${n('stopped')} stopped`,
      hint: `${plural(n('stopped'), 'chain')} stopped at the first surprise: the rest went to a person`,
      icon: IconHandStop,
    };
  if (n('rejected'))
    return {
      key: 'rejected',
      tone: 'blocking',
      label: `${n('rejected')} rejected`,
      hint: `A person rejected ${plural(n('rejected'), 'chain')}: nothing of ${n('rejected') === 1 ? 'it' : 'them'} was sent`,
      icon: IconCircleX,
    };
  if (n('escalated') || n('awaiting_approval') || i.state === 'awaiting_approval')
    return {
      key: 'person',
      tone: 'attention',
      label: n('escalated') ? `${n('escalated')} escalated` : 'Waiting for approval',
      hint: n('escalated')
        ? `${plural(n('escalated'), 'chain')} handed to a person`
        : 'A person must approve its release',
      icon: IconUserQuestion,
    };
  if (i.state === 'open')
    return {
      key: 'taking',
      tone: 'info',
      label: 'Taking cases',
      hint: 'Failures to the receiver join it',
      icon: IconProgress,
    };
  if (i.state !== 'closed')
    return { key: 'running', tone: 'info', label: humanize(i.state), icon: IconProgress };
  if (chains > 0 && n('resolved') === chains)
    return {
      key: 'verified',
      tone: 'positive',
      label: chains === 1 ? 'Its chain verified' : `All ${chains} chains verified`,
      hint: 'Every operation verified at the receiver',
      icon: IconCircleCheck,
    };
  return { key: 'closed', tone: 'neutral', label: 'Closed', icon: IconCircleCheck };
}
