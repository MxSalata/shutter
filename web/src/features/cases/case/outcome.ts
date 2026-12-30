import type {
  AgentRun,
  ApprovalsView,
  AttemptView,
  BlockedReason,
  CaseDetail,
  CaseEvent,
  Escalation,
  PlanView,
  Snapshot,
} from '@/api/types';
import { TRIAL } from '@/env/mode';
import { displayZone, formatZoned, humanize } from '@/lib/format';
import type { EvidenceRef } from '@/lib/evidenceRefs';
import { clampHeadline } from '@/lib/headline';
import { asArray, asObject } from '@/lib/json';
import {
  APPROVALS,
  caseState,
  gateOutcome,
  mayHoldTwice,
  PROVENANCE,
  ranOnIris,
  wentOn,
  type OutcomeCase,
} from '@/lib/status';
import type { Status } from '@/lib/tone';
import {
  checksOf,
  failureKindInWords,
  kindOfAttempts,
  NO_MARKER,
  orderOrResult,
  outageResend,
  quotedVersion,
  receiverKind,
} from './derive';
import { planLeader } from './follows';
import { decisionLabels } from './planAction';
import { approvalsByPlan, WRITE_OUTCOMES, type SafetyReceipt } from './receipt';
import { NOT_CHECKED, notCheckedAtReceiver } from './receiver';
import { encounterTimeline } from './timeline';

/**
 * The case page's sentences: the outcome at the top, the next action and the one line each story step shows before
 * it is opened. Every one is put together from the case's structured facts (its state, plan, gate decisions,
 * approvals, attempts, blocked reason and evidence), never written by a model, and a fact that was not read says
 * Unknown rather than being guessed: a missing attempt list is not 0 writes.
 */
export interface CaseFacts {
  c: CaseDetail;
  receipt: SafetyReceipt;
  plan: PlanView | null | undefined;
  /** The plan's read error, when it failed: the plan's panels show it instead of loading. */
  planError?: unknown;
  retryPlan?: () => void;
  approvals: ApprovalsView | null | undefined;
  /** Undefined while the attempts are not read: the writes are then unknown. */
  attempts: AttemptView[] | null | undefined;
  blocked: BlockedReason | null | undefined;
  snapshot: Snapshot | null | undefined;
  /** Undefined while not read: whether a hand-off went out is then unknown. */
  escalations?: Escalation[] | null;
  runs?: AgentRun[] | null;
  /** Whether the agent runs have been read, or failed to be: until then the page cannot tell where the board goes. */
  runsSettled?: boolean;
}

const str = (v: unknown) => (v === undefined || v === null ? '' : String(v));
const CLOSED = ['resolved', 'blocked', 'escalated', 'failed'];

/** A list of facts as one sentence: the first letter raised, a full stop at the end. */
function sentence(parts: string[]): string {
  const text = parts.filter(Boolean).join('; ');
  if (!text) return 'Unknown.';
  const raised = text.charAt(0).toUpperCase() + text.slice(1);
  return /[.?!…]$/.test(raised) ? raised : `${raised}.`;
}

const plural = (n: number, one: string) => `${n} ${one}${n === 1 ? '' : 's'}`;

/** The systems that sent an operation for the encounter at the same event time as another: S8's two movers. */
export function sameTimeSystems(snapshot: Snapshot | null | undefined): string[] {
  if (!snapshot) return [];
  const rows = encounterTimeline(snapshot.summary, displayZone()).filter((r) => r.sameTime);
  return [...new Set(rows.map((r) => r.system).filter(Boolean))];
}

/** S8's second source in words, where the page says who moved the patient. */
const glossSystem = (system: string) => (system === 'BEDMGR' ? 'the bed manager (BEDMGR)' : system);

function sameTimeFact(snapshot: Snapshot | null | undefined): string {
  const systems = sameTimeSystems(snapshot);
  if (systems.length < 2) return '';
  return `${systems.map(glossSystem).join(' and ')} moved the encounter at the same event time, so the times can't say which movement is current`;
}

/** The latest gate decision, or undefined before the gate has checked a plan. */
const lastGate = (plan: PlanView | null | undefined) => plan?.gateDecisions?.at(-1);

/**
 * Whether the gate stopped the case: the blocked reason lists the checks that failed, or the latest gate decision did
 * not pass. A plan a person rejected is blocked too, but not by the gate.
 */
function gateStopped(f: CaseFacts): boolean {
  if (f.blocked?.checks?.length) return true;
  const d = lastGate(f.plan);
  return !!d && d.outcome !== 'pass';
}

/** Whether a person's rejection, not revoked, stands on the case: a blocked case's headline then names the person. */
const personRejected = (f: CaseFacts) =>
  (f.approvals?.approvals ?? []).some((a) => a.decision === 'rejected' && !a.revoked);

const lowerFirst = (t: string) => t.charAt(0).toLowerCase() + t.slice(1);

/**
 * Whether a later scenario run closed the case (Shutter.Store.Case Open): that run's reset of the receiver left the case
 * nothing to act on, so the server closed it with disposition abandoned, though no person acted. Told apart from an
 * approver's abandon ("Abandoned by <who>. <reason>") by the server's own headline, or its outcome.
 */
export function closedByReset(c: Pick<CaseDetail, 'disposition' | 'headline' | 'outcome'>): boolean {
  return (
    c.disposition === 'abandoned' &&
    ((c.headline ?? '').startsWith('Abandoned: another scenario run reset the receiver') ||
      (c.outcome ?? '').startsWith('Abandoned: a new scenario run reset the downstream system'))
  );
}

const CLOSED_BY_RESET = 'Closed when another scenario run reset the receiver';

/** The write the receiver acknowledged, as "version 1 to 2", from the attempt's receipt. */
function appliedVersions(attempts: AttemptView[] | null | undefined): string {
  for (const x of [...(attempts ?? [])].reverse()) {
    const r = asObject(x.attempt?.receipt);
    if (r && r.version_after !== undefined)
      return `version ${str(r.version_before) || 'none'} to ${str(r.version_after)}`;
  }
  return '';
}

/**
 * What came of the case, as the case list and the outcome band colour it (lib/status.ts caseOutcome): its state and
 * disposition, and what it wrote and what the verifier found once the attempts are read. Only a verifier's own outcome
 * counts as a verification, as the case list's summary counts it; until the attempts are read both stay unknown, so the
 * outcome reads "Resolved" rather than guessing.
 */
export function outcomeCaseOf(f: CaseFacts): OutcomeCase {
  const { c, receipt } = f;
  const base: OutcomeCase = {
    state: c.state,
    disposition: c.disposition,
    receiver: c.receiver,
    mode: c.mode,
    headline: c.headline,
  };
  if (f.attempts === undefined) return base;
  return {
    ...base,
    writes: receipt.writes,
    verification: VERIFIER_OUTCOMES.includes(receipt.verificationState) ? receipt.verificationState : '',
  };
}

/** The verifier's own outcomes; the receipt's other verification states say why there was none. */
const VERIFIER_OUTCOMES = ['verified', 'unresolved', 'not_committed', 'failed'];

/** Whether the receiver's dry run of the plan's exact write passed. */
const rehearsed = (f: CaseFacts) => f.plan?.rehearsal?.wouldApply === true;

/** Whether a case is a FHIR case: its evidence's route.kind, else what its attempts say. */
const isFhir = (f: Pick<CaseFacts, 'snapshot' | 'attempts'>) =>
  (receiverKind(f.snapshot) ?? kindOfAttempts(f.attempts)) === 'fhir_r4';

/** A FHIR case's write, in place of "Sent the transfer again": the HL7 message is not sent again. */
const fhirUpdated = (n: number) =>
  `Updated the Encounter's location ${n === 1 ? 'once' : n === 2 ? 'twice' : `${n} times`}, by another route than the original HL7 delivery`;

/** A FHIR case's write that was not verified: sent, which is all that is known of it. */
const fhirSent = (n: number) =>
  `Sent ${n === 1 ? 'one update' : `${n} updates`} of the Encounter's location, by another route than the original HL7 delivery`;

/** "once", "twice", "3 times". */
const times = (n: number) => (n === 1 ? 'once' : n === 2 ? 'twice' : `${n} times`);

/**
 * The writes of a case that stopped after sending one. A write whose answer was lost may have landed, and may still land,
 * and one the receiver acknowledged was sent whatever the verifier then found, so neither reads as nothing sent.
 */
function stoppedWrites(f: CaseFacts, event: string): string {
  const sent = f.receipt.writes;
  const last = [...(f.attempts ?? [])]
    .reverse()
    .find((x) => WRITE_OUTCOMES.includes(str(x.attempt?.outcome)));
  const answer =
    str(last?.attempt?.outcome) === 'uncertain'
      ? sent === 1
        ? 'and the answer was lost'
        : 'and the last answer was lost'
      : sent === 1
        ? 'and the receiver acknowledged it'
        : 'and the receiver acknowledged the last';
  if (isFhir(f))
    return `${f.receipt.verificationState === 'verified' ? fhirUpdated(sent) : fhirSent(sent)}, ${answer}`;
  return `Sent the ${event} again, ${times(sent)}, ${answer}`;
}

/**
 * The gate as a sentence names it: Plain says what it is, "the safety checks (the gate)", as the guided tour does (the
 * deterministic checks every plan meets before a write), so a first-time reader needs no glossary; Technical keeps
 * "the gate".
 */
const theGate = (technical: boolean) => (technical ? 'the gate' : 'the safety checks (the gate)');

/**
 * Who closed a case by hand and what they typed, whole, from the outcome the server records (Case.CloseByHand: "Handled by
 * hand, recorded by <who>: <reason>"); empty where it records neither.
 */
export function handClosure(c: Pick<CaseDetail, 'outcome'>): { who: string; reason: string } {
  const m = /^Handled by hand, recorded by ([^:]+): (.+)$/s.exec(c.outcome ?? '');
  return { who: m?.[1] ?? '', reason: m?.[2].trim() ?? '' };
}

/** Whether the case went to a team by email before it was closed: sent, or saved as a file to pass on. */
const handedOver = (f: CaseFacts) =>
  (f.escalations ?? []).some((e) => e.state === 'sent' || e.state === 'saved');

/**
 * What Shutter did, leading with the action, since the outcome band above it says what came of it: "Sent the transfer
 * again, once, after a test run", "Asked a person to decide; sent nothing", "Sent nothing: a later event already moved
 * the patient on", "Sent the transfer again, once, and the answer was lost; a person decides". Built from the
 * disposition, the writes and whether the rehearsal passed; a write count not read yet is never guessed. Plain
 * (`technical` false) says what the gate is where it names it, "the safety checks (the gate)".
 */
export function actionHeadline(f: CaseFacts, technical = true): string {
  const { c, receipt } = f;
  const event = humanize(c.event).toLowerCase() || 'message';
  const disposition = f.plan?.plan?.disposition || c.disposition;
  const unknown = f.attempts === undefined;
  const sent = receipt.writes;
  const sentAgain = isFhir(f)
    ? fhirUpdated(sent)
    : `Sent the ${event} again, ${times(sent)}${rehearsed(f) ? ', after a test run' : ''}`;
  // What the person did about it is theirs to say (the reason below): nobody need have corrected anything
  if (c.disposition === 'handled_by_hand')
    return handedOver(f)
      ? 'Handed it to the team; a person closed the case'
      : 'A person checked it and closed the case';
  // Closed by another run's reset, not given up by a person: what it had sent, as a failed case says it
  if (closedByReset(c)) {
    if (unknown) return `${CLOSED_BY_RESET}; what it sent is not read yet`;
    return sent > 0
      ? `${sentAgain}; then ${lowerFirst(CLOSED_BY_RESET)}`
      : `${CLOSED_BY_RESET}; sent nothing`;
  }
  if (c.disposition === 'abandoned') return 'Gave the case up when its workflow stopped moving';
  if (c.disposition === 'already_delivered')
    return 'Already delivered: resent with the outage, and the receiver reported it already holds it';
  // Resent through the engine with its receiver's outage, under an approver's approval on the outage card
  const resent = outageResend(c);
  if (resent?.closure === 'sent')
    return `Resent it through the engine with the outage, under approval ${resent.runId}`;
  if (c.state === 'resolved' && !sent && wentOn(c)?.by === 'shutter')
    return 'Resent it through the engine with the outage, under an approval';
  switch (c.state) {
    case 'resolved':
      if (unknown) return 'Closed the case; what it sent is not read yet';
      if (sent > 0) return sentAgain;
      if (disposition === 'superseded') return 'Sent nothing: a later event already moved the patient on';
      if (disposition === 'reconcile') return 'Sent nothing: the receiver already has it';
      return 'Closed the case; sent nothing';
    case 'escalated':
      if (unknown) return 'Asked a person to decide; what it sent is not read yet';
      return sent > 0
        ? `${stoppedWrites(f, event)}; a person decides`
        : 'Asked a person to decide; sent nothing';
    case 'blocked': {
      const why = personRejected(f)
        ? 'a person rejected the plan'
        : gateStopped(f)
          ? `${theGate(technical)} stopped the plan`
          : 'the case was stopped';
      if (unknown) return `Stopped: ${why}; what it sent is not read yet`;
      return sent > 0 ? `${stoppedWrites(f, event)}; then ${why}` : `Sent nothing: ${why}`;
    }
    case 'failed':
      if (unknown) return 'Stopped when the workflow failed; what it sent is not read yet';
      return sent === 0
        ? 'Stopped when the workflow failed; sent nothing'
        : `${sentAgain}; then the workflow failed`;
    case 'awaiting_approval':
      return rehearsed(f)
        ? 'Tested the fix at the receiver; sent nothing yet'
        : 'Prepared the fix; sent nothing yet';
    default:
      return `Working on it: ${caseState(c.state).label.toLowerCase()}`;
  }
}

/**
 * When the recorded case was approved: the time its events record the move out of awaiting approval, in the feed's zone
 * as the rest of the case page gives it ("2 Nov, 14:16:41 GMT"), for the note the trial shows once it has replayed what
 * the case did after a reader's approval. Empty when the events record no approval.
 */
export function recordedApprovalTime(events: CaseEvent[] | null | undefined): string {
  const e = (events ?? []).find(
    (x) => x.kind === 'state' && x.fromState === 'awaiting_approval' && x.toState === 'approved',
  );
  return formatZoned(e?.at);
}

/**
 * The short reason under What Shutter did; Plain names the safety checks (the gate), as `actionHeadline` does. A plan
 * they blocked reads "Blocked: <reason>" when the headline above it has already named them; when it named a person's
 * rejection instead, the reason still says the safety checks (the gate) blocked it.
 */
export function outcomeReason(f: CaseFacts, technical = true): string {
  const { c } = f;
  const target = `${humanize(c.event)}${c.ward ? ` to ${c.ward}` : ''}`;
  const sameTime = sameTimeFact(f.snapshot);
  const approvals = f.approvals?.approvals ?? [];
  if (c.disposition === 'handled_by_hand') {
    const gate = lastGate(f.plan);
    const { who, reason } = handClosure(c);
    return sentence([
      reason ? `closed by ${who || 'a person'}, who wrote: "${reason}"` : 'a person closed the case',
      approvals.some((a) => a.revoked)
        ? `an earlier approval was revoked${approvals.find((a) => a.revoked)?.revokedBy ? ` by ${approvals.find((a) => a.revoked)?.revokedBy}` : ''}`
        : '',
      gate?.outcome === 'block'
        ? `the latest plan was blocked by the gate at ${gate.stage}`
        : gate && gate.outcome !== 'pass'
          ? `the gate's result on the latest plan at ${gate.stage} was ${gateOutcome(gate.outcome, checksOf(gate)).label.toLowerCase()}`
          : '',
      'Shutter did not check the receiver itself',
    ]);
  }
  switch (c.state) {
    case 'resolved': {
      if (f.receipt.writes > 0) {
        const versions = appliedVersions(f.attempts);
        return sentence([
          `${target} applied at the receiver${versions ? `, ${versions}` : ''}`,
          f.receipt.verificationState === 'verified' ? 'the verifier found the effect there' : '',
        ]);
      }
      return sentence([c.outcome || 'Unknown']);
    }
    case 'blocked':
    case 'escalated': {
      // The reason in words; its code stays with the next action's details and the gate's checks
      const reason =
        f.blocked === undefined
          ? 'reason not read yet'
          : f.blocked?.title || f.blocked?.code || 'reason unknown';
      // Plain leaves out the general hand-off's title ("Handed to a person") when a fact says why: the headline above
      // already says a person decides, and the title stays behind Why? under What needs you now
      const restated = !technical && c.state === 'escalated' && f.blocked?.code === 'ESCALATED' && !!sameTime;
      return sentence([
        c.state === 'blocked' && f.blocked && gateStopped(f)
          ? `${technical || personRejected(f) ? `blocked by ${theGate(technical)}` : 'blocked'}: ${lowerFirst(reason)}`
          : restated
            ? ''
            : reason,
        sameTime,
      ]);
    }
    case 'failed':
      // The server's outcome says "Abandoned", but no person acted: say who closed it
      if (closedByReset(c))
        return 'Another scenario run reset the receiver after this case was opened, so Shutter closed the case; no person gave it up, and nothing more is sent.';
      return sentence([
        c.disposition === 'abandoned'
          ? 'an approver gave the case up after its workflow stopped moving'
          : 'the workflow failed',
        c.outcome,
      ]);
    case 'awaiting_approval':
      return sentence([
        `the plan passed ${theGate(technical)} and waits for a person with the approver role to approve or reject it`,
        sameTime,
      ]);
    default:
      return sentence([caseState(c.state).hint ?? `the case is ${humanize(c.state).toLowerCase()}`]);
  }
}

/** What has to happen next, who does it, and what blocks the case until then. */
export interface NextAction {
  /** none: nothing is waiting; shutter: Shutter is working; person: a person must act. */
  kind: 'none' | 'shutter' | 'person';
  action: string;
  role: string;
  blocking: string;
  lookAgain: string;
  /** For a stopped case: whether the hand-off to the team went out. */
  handoff: string;
  /** Whether escalating to the team is the next step itself, not only a way out of it. */
  escalate: boolean;
}

function handoff(f: CaseFacts): string {
  if (f.escalations === undefined) return 'Unknown';
  const list = f.escalations ?? [];
  const sent = list.filter((e) => ['sent', 'saved', 'queued'].includes(e.state)).at(-1);
  // Shown beside the label Escalation, so the text does not repeat the word
  if (sent) {
    const team = sent.teamName || sent.to || "the downstream system's team";
    // Saved as an .eml file with no mail server: nobody was emailed, and the line says so
    if (sent.state === 'saved') return `Saved as an email file for ${team}, not delivered`;
    return `${sent.state === 'sent' ? 'Sent' : 'Queued'} to ${team}`;
  }
  if (list.some((e) => e.state === 'draft' || e.state === 'failed')) return 'Drafted, not sent';
  return 'Not sent';
}

/**
 * What Shutter is doing while no person is needed, as a verb: a state's label ("Detected", "Gated") says where the case
 * is, not what happens to it next. A state not named keeps its label.
 */
const DOING: Record<string, string> = {
  detected: 'collecting evidence',
  collecting: 'collecting evidence',
  investigating: 'investigating',
  proposed: 'checking the plan',
  gated: 'checking the plan',
  rehearsing: 'rehearsing',
  grouped: 'holding it with its incident',
};

/** "collecting evidence", "checking the plan": what Shutter is doing in a state, for the next action and the header button. */
export const shutterDoing = (state: string): string => DOING[state] ?? caseState(state).label.toLowerCase();

/** The receiver the onboarding's own test case names (Shutter.Util.Onboard, TESTRECEIVER): no message failed. */
export const isOnboardingTest = (c: Pick<CaseDetail, 'receiver'>) => c.receiver === 'Onboarding test';

/**
 * Whether an open case asks a person only to look and to close it, as its next step says: its message has gone since, or
 * the onboarding made it. Its close is offered at once, with no email to a team first.
 */
export const closesAfterCheck = (c: Pick<CaseDetail, 'state' | 'headline' | 'receiver'>): boolean =>
  (c.state === 'blocked' || c.state === 'escalated') && (!!wentOn(c) || isOnboardingTest(c));

export function nextAction(f: CaseFacts): NextAction {
  const { c } = f;
  const none = { blocking: '', lookAgain: '', handoff: '', escalate: false };
  if (c.state === 'resolved')
    return {
      kind: 'none',
      // Nothing is pending on the case, and somebody still has to look: only the receiver can say what it holds
      action: mayHoldTwice(c)
        ? 'Check at the receiver whether it holds this message twice'
        : 'No pending action',
      role: '',
      ...none,
    };
  // An abandoned case was given up on purpose: nothing is pending, and the card keeps Reinvestigate for when the cause
  // is fixed, in the neutral tone, as the action button at the top says no action is needed
  if (c.state === 'failed' && c.disposition === 'abandoned')
    return { kind: 'none', action: 'No pending action: the case was abandoned', role: '', ...none };
  if (c.state === 'failed')
    return {
      kind: 'person',
      action: 'Reinvestigate once the cause is fixed, or leave the case closed',
      role: 'Operator',
      blocking: 'The workflow failed',
      lookAgain: '',
      handoff: '',
      escalate: false,
    };
  if (c.state === 'blocked' || c.state === 'escalated') {
    const b = f.blocked;
    const unknown = b === undefined ? 'Not read yet' : 'Unknown';
    return {
      kind: 'person',
      action: b?.nextAction || unknown,
      role: b?.owner || unknown,
      blocking: b?.prerequisite || b?.text || unknown,
      lookAgain: b?.reevaluateWhen ?? '',
      handoff: handoff(f),
      // An escalated case goes to the team; a blocked one only when its reason says to escalate; one that asks only for a
      // look and a close, to nobody
      escalate: !closesAfterCheck(c) && (c.state === 'escalated' || /escalat/i.test(b?.nextAction ?? '')),
    };
  }
  if (c.state === 'awaiting_approval')
    return {
      kind: 'person',
      // Named for the action, as the buttons are: "Approve or reject the resend"
      action: decisionLabels(f.plan?.plan).nextAction,
      role: 'Approver',
      blocking: 'The write waits for a person to release it; the gate checks it again at dispatch',
      lookAgain: '',
      handoff: '',
      escalate: false,
    };
  return {
    kind: 'shutter',
    action: `No action needed now: Shutter is ${shutterDoing(c.state)}`,
    role: '',
    ...none,
  };
}

// ---- the story steps' one-line summaries ----

const FAILURES: Record<string, string> = {
  delivery_failed: 'was not delivered',
  uncertain_outcome: 'has an unknown outcome',
  rejected: 'was refused',
  unmappable: 'could not be mapped',
  unreadable: 'was held: its HL7 schema is not loaded here',
  withheld: 'was withheld, never sent',
};

/** How a delivery failed in a few words; a message Shutter does not model by what the receiver did with it. */
function failedHow(c: CaseDetail): string {
  return FAILURES[failureKindInWords(c)] ?? (humanize(c.failureKind).toLowerCase() || 'failed');
}

/**
 * What was sent, in a few words: "PAS transfer to WARD-B", or for an order or a result "QUILLON result": it goes to no
 * ward, so the location its PV1 carries is not named as a destination.
 */
export function whatWasSent(c: CaseDetail): string {
  const system = c.sourceSystem ? `${c.sourceSystem} ` : '';
  const kind = orderOrResult(c);
  if (kind) return `${system}${kind}`;
  return `${system}${humanize(c.event).toLowerCase()}${c.ward ? ` to ${c.ward}` : ''}`;
}

/** The codes that say only by which way the failure was reported, an alert of the engine: no cause, so no page shows one. */
const REPORTED_BY = ['alert', 'alert_unread'];

/** The failure's own reason code, or empty when all it says is how the failure was reported. */
export function reasonCode(c: Pick<CaseDetail, 'failureReasonCode'>): string {
  const code = str(c.failureReasonCode);
  return REPORTED_BY.includes(code) ? '' : code;
}

/**
 * "PAS transfer to WARD-B was not delivered: HTTP 503, ward_unavailable.", or what a receiver that refused it said:
 * "QUILLON order was refused: "TEST CODE NOT IN DICTIONARY"."
 */
export function failedSummary(c: CaseDetail, what = whatWasSent(c)): string {
  const how = failedHow(c);
  if (c.receiverWords) return `${what} ${how}: "${c.receiverWords}".`;
  // A withheld message was never sent, so its reason code ("merge") is no error, and a code that only repeats the event
  // reads as a slip: the words already say what happened
  const reason =
    failureKindInWords(c) === 'withheld' || str(c.failureReasonCode) === str(c.event) ? '' : reasonCode(c);
  const detail = [c.failureHttpStatus ? `HTTP ${str(c.failureHttpStatus)}` : '', reason]
    .filter(Boolean)
    .join(', ');
  return sentence([`${what} ${how}${detail ? `: ${detail}` : ''}`]);
}

/** What failed in a few words, the event and how it failed: "Transfer was not delivered". */
export function failedTitle(c: CaseDetail): string {
  return `${whatFailed(c)} ${failedHow(c)}`;
}

/** The message's kind, to begin a sentence with: "Order", "Transfer". */
function whatFailed(c: CaseDetail): string {
  const kind = orderOrResult(c);
  return kind ? `${kind.charAt(0).toUpperCase()}${kind.slice(1)}` : humanize(c.event) || 'The operation';
}

/** What Shutter read at the time, on a case that has moved on since: no longer what is so. */
const readThen = (snapshot: Snapshot | null | undefined, technical: boolean) =>
  snapshot ? ` What Shutter read then: ${lowerFirst(evidenceSummary(snapshot, technical))}` : '';

/**
 * "What happened" on the case's front: what failed and what the evidence says; once the message has gone, or a person has
 * closed the case, that first, with the failure and the evidence as what was so before.
 */
export function whatHappenedOf(
  c: CaseDetail,
  snapshot: Snapshot | null | undefined,
  technical = true,
): { title: string; text: string } {
  const was = failedHow(c).replace(/^has /, 'had ');
  const gone = wentOn(c);
  if (gone)
    return {
      title: `${whatFailed(c)}: ${lowerFirst(gone.label)}`,
      text: `At first it ${was}.${readThen(snapshot, technical)}`,
    };
  if (c.disposition === 'handled_by_hand')
    return {
      title: `${whatFailed(c)} ${was}`,
      text: `A person has closed the case since.${readThen(snapshot, technical)}`,
    };
  return { title: failedTitle(c), text: evidenceSummary(snapshot, technical) };
}

/** The sending systems in words, for the failure map's list and a screen reader's sentence. */
export const SYSTEMS: Record<string, string> = {
  PAS: 'patient administration system',
  BEDMGR: 'bed manager',
};

/**
 * The header's one sentence: what failed, put together from the case's facts and never cut. What Shutter did about it
 * is the Outcome card's. The sending system is named by its short name ("The PAS transfer..."): the header defines it
 * in a `Term`, a click away, rather than spelling it out in the sentence.
 */
export function headerSentence(c: CaseDetail): string {
  // The message has gone since, or a person has closed the case and said why: that, before what failed, which the first
  // step of the story still tells
  const gone = wentOn(c);
  if (gone) return gone.words;
  if (c.disposition === 'handled_by_hand' && (c.headline ?? '').startsWith('Handled by'))
    return clampHeadline(c.headline);
  const system = c.sourceSystem ? `${c.sourceSystem} ` : '';
  const summary = failedSummary(c, whatWasSent(c));
  // A system's name keeps its capitals; an event's first letter is lowered after "The"
  return `The ${system ? summary : summary.charAt(0).toLowerCase() + summary.slice(1)}`;
}

/**
 * What the evidence says in a few facts, each with the section of the Evidence tab it was read from: what the receiver
 * holds, whether it has a receipt for this operation, and the facts that complicate it.
 */
function evidenceFacts(snapshot: Snapshot, technical = true): { text: string; ref: EvidenceRef }[] {
  const item = (kind: string) => snapshot.items.find((x) => x.kind === kind);
  const facts: { text: string; ref: EvidenceRef }[] = [];
  const fhir = receiverKind(snapshot) === 'fhir_r4';
  const ward = asObject(item('ward_state')?.data);
  if (ward && !ward.not_applicable) {
    const status = Number(ward.http_status);
    const b = asObject(ward.body) ?? {};
    facts.push({
      ref: 'ward_state',
      text:
        status === 200
          ? `when Shutter looked, the receiver held the encounter ${humanize(str(b.state)).toLowerCase()}${b.ward ? ` in ${str(b.ward)}` : ''} at version ${fhir ? quotedVersion(b.version) : str(b.version)}`
          : status === 404
            ? 'the receiver has no such encounter'
            : "the receiver's state is unknown",
    });
  }
  const receipt = asObject(item('receipt')?.data);
  if (receipt && !receipt.not_applicable) {
    const status = Number(receipt.http_status);
    const b = asObject(receipt.body) ?? {};
    facts.push({
      ref: 'receipt',
      text:
        status === 200
          ? `${technical ? '' : 'its receipt shows '}it committed this operation, version ${str(b.version_before)} to ${str(b.version_after)}`
          : status === 404
            ? fhir || b.kind === 'fhir'
              ? lowerFirst(NO_MARKER)
              : `${technical ? '' : 'the receiver has '}no receipt for this operation`
            : 'whether it committed this operation is unknown',
    });
  }
  const later = asObject(item('later_event')?.data);
  if (later)
    facts.push({
      ref: 'later_event',
      text: `a later ${humanize(str(later.event)).toLowerCase()}${later.ward ? ` to ${str(later.ward)}` : ''}`,
    });
  const systems = sameTimeSystems(snapshot);
  if (systems.length > 1)
    facts.push({ ref: 'timeline', text: `${systems.join(' and ')} have the same event time` });
  return facts;
}

/**
 * What the receiver holds, whether it has a receipt for this operation, and the facts that complicate it. Plain names
 * the receipt as the receiver's ("its receipt shows", "the receiver has no receipt"), never Shutter's decision receipt.
 */
export function evidenceSummary(snapshot: Snapshot | null | undefined, technical = true): string {
  if (!snapshot) return 'No evidence yet.';
  const facts = evidenceFacts(snapshot, technical);
  return sentence(
    facts.length ? facts.map((f) => f.text) : [`${plural(snapshot.items.length, 'observation')} recorded`],
  );
}

/** The sections of the Evidence tab that the evidence's summary was read from, in the summary's order, each once. */
export function evidenceSummaryRefs(snapshot: Snapshot | null | undefined): EvidenceRef[] {
  return snapshot ? [...new Set(evidenceFacts(snapshot).map((f) => f.ref))] : [];
}

/**
 * The evidence step's line: what was observed and from where, since the outcome's first card already says what the
 * evidence found. "7 observations: the message, the connector, Downstream Out and the encounter's timeline."
 */
export function observationsSummary(snapshot: Snapshot | null | undefined, receiver?: string): string {
  if (!snapshot) return 'No evidence yet.';
  const kinds = new Set(snapshot.items.map((x) => x.kind));
  const from = [
    kinds.has('message') ? 'the message' : '',
    kinds.has('error') || kinds.has('route') ? 'the connector' : '',
    kinds.has('ward_state') || kinds.has('receipt') ? receiver || 'the receiver' : '',
    "the encounter's timeline",
  ].filter(Boolean);
  const list = from.length > 1 ? `${from.slice(0, -1).join(', ')} and ${from.at(-1)}` : from[0];
  return `${plural(snapshot.items.length, 'observation')}: ${list}.`;
}

/** Who proposed what: the coordinator, one agent, the rules or the site's policy, with any dissent kept. */
export function proposedSummary(f: CaseFacts): string {
  const p = f.plan?.plan;
  if (!p) return f.plan === undefined ? 'Not read yet.' : 'No plan yet.';
  const by = p.createdBy ?? '';
  const runs = f.runs ?? [];
  // A withheld merge or cancel has no agent run: nobody proposed a write, and a person decides
  if (by === 'withheld')
    return 'Nobody proposed a write: Shutter withholds merges and cancels; a person decides.';
  const who = by.startsWith('policy:')
    ? `the site's policy, entry ${by.slice('policy:'.length)}`
    : planLeader(by)
      ? `the board of case ${planLeader(by)}`
      : by === 'rules'
        ? 'the rules'
        : runs.some((r) => r.role === 'coordinator')
          ? 'the coordinator'
          : runs.some((r) => r.role === 'generalist')
            ? 'one agent'
            : by.startsWith('run:') || !by
              ? 'unknown'
              : by;
  const action =
    p.disposition === 'resend' && isFhir(f)
      ? "update the Encounter's location once, with If-Match on the version read; the HL7 message is not sent again"
      : p.disposition === 'resend'
        ? `resend the operation unchanged, on condition the receiver is at version ${str(p.expectedVersion)}`
        : `${humanize(p.disposition).toLowerCase()} without writing`;
  // The specialists whose disagreement the coordinator kept, by name, with what each proposed instead
  const dissent = asArray(
    asObject(runs.filter((r) => r.role === 'coordinator').at(-1)?.result)?.disagreements,
  )
    .map((d) => asObject(d) ?? {})
    .map((d) => {
      const name = runs.find((r) => r.memberCode === str(d.member))?.member?.name ?? humanize(str(d.member));
      const said = /^[a-z_]+/.exec(str(d.said))?.[0];
      return `${name} dissented${said ? `, proposing ${humanize(said).toLowerCase()}` : ''}`;
    });
  return sentence([`${who}: ${action}`, ...dissent.map((d) => `${d} (kept in the plan)`)]);
}

/** The gate's latest result and who or what released the write. */
export function decisionSummary(f: CaseFacts): string {
  const d = lastGate(f.plan);
  const gate = d ? `gate ${gateOutcome(d.outcome, checksOf(d)).label.toLowerCase()} at ${d.stage}` : '';
  if (!f.plan?.plan) return f.plan === undefined ? 'Not read yet.' : 'No plan for the gate yet.';
  const by = f.receipt.decidedBy;
  const earlier = f.receipt.earlierApproval;
  return sentence([
    gate || 'the gate has not checked the plan yet',
    f.c.state === 'awaiting_approval'
      ? 'waiting for approval'
      : by === 'Unknown'
        ? 'who released it is unknown'
        : by.charAt(0).toLowerCase() + by.slice(1),
    earlier ? earlier.charAt(0).toLowerCase() + earlier.slice(1) : '',
  ]);
}

/** The writes Shutter sent, with the receiver's versions when one landed. */
export function writtenSummary(f: CaseFacts): string {
  // A resend through the engine with the outage writes no conditional write of the case's own: the ledger's words say it
  const resent = outageResend(f.c);
  if (resent?.words)
    return sentence([resent.words.replace(/\.$/, ''), 'the engine sent the stored message unchanged']);
  if (f.attempts === undefined) return 'Unknown: the attempts are not read yet.';
  const r = f.receipt;
  if (!r.writes) {
    const extra = r.notWritten ? `; ${plural(r.notWritten, 'attempt')} the receiver did not take` : '';
    return sentence([`0 writes by Shutter${extra}`]);
  }
  const versions = appliedVersions(f.attempts);
  // A FHIR case's write is an update with If-Match, as its scenario card and its dispatch say
  const writes = isFhir(f)
    ? `${plural(r.writes, 'update')} with If-Match`
    : plural(r.writes, 'conditional write');
  return sentence([`${writes}, ${r.acknowledged} acknowledged${versions ? `, receiver ${versions}` : ''}`]);
}

/** What the verifier found, or why there is nothing to verify. */
export function verifiedSummary(f: CaseFacts): string {
  const notChecked = notCheckedAtReceiver(f.c, f.snapshot, f.attempts);
  if (notChecked) return sentence([NOT_CHECKED, notChecked.accepted]);
  const r = f.receipt;
  if (!r.verification) return CLOSED.includes(f.c.state) ? 'Unknown.' : 'Nothing to verify yet.';
  return sentence([r.verification]);
}

/**
 * The release as a status, its badge beside the receipt's words for who decided: a person's approval or rejection of
 * the current plan, the site's written policy, an approval waiting, the current plan's approval revoked, or none
 * needed for a plan that writes nothing. Only the current plan's approval can be its release: an earlier plan's is
 * history, named in the gate and decision step. Undefined when there is no status to show, or the approvals are not
 * read.
 */
export function releaseStatus(f: CaseFacts): Status | undefined {
  // Released on the outage card: an approver approved the outage's list, this message among them
  const resent = outageResend(f.c);
  if (resent) return { ...APPROVALS.approved, label: `Approved on the outage (${resent.runId})` };
  const write = f.plan?.plan?.disposition === 'resend';
  if (f.plan?.plan && !write) return APPROVALS.not_required;
  if (f.c.state === 'awaiting_approval') return APPROVALS.awaiting;
  if (f.approvals === undefined) return undefined;
  const { current } = approvalsByPlan(f.approvals, f.plan);
  const latest = current.filter((a) => !a.revoked).at(-1) ?? current.at(-1);
  if (!latest) return undefined;
  if (latest.decision !== 'approved') return APPROVALS.rejected;
  // Revoked once its write was sent, the approval still released that write; revoked before, it released nothing
  if (latest.revoked && !f.receipt.writes) return APPROVALS.revoked;
  return latest.approver === 'policy' ? { ...APPROVALS.policy, label: 'Site policy' } : APPROVALS.approved;
}

/** What every replay says in its label, on IRIS as in the trial: nothing was inferred for the page being read. */
const NO_NEW_INFERENCE = 'no new inference';

/**
 * Where an agent's answer came from on this case: how it executed, which the mode (who proposed the plan) does not say.
 * On IRIS it is what the case's own runs record, and a replay says in the label itself that it made no new inference,
 * not only in its hint. In the trial the page shows a recording in the browser and runs nothing, so it says that first,
 * and what IRIS ran when the case was recorded second: a recorded board case is never read as inference made now.
 */
export function provenanceOf(mode: string, runs: AgentRun[] | null | undefined, trial = TRIAL): Status {
  const recorded = ranOnIris(mode, runs);
  // While the runs are still being read, a case with agents says Unknown, as on IRIS
  if (!trial || (mode !== 'rules' && runs === undefined))
    return recorded === PROVENANCE.replay
      ? { ...recorded, label: `${recorded.label}: ${NO_NEW_INFERENCE}` }
      : recorded;
  return {
    ...PROVENANCE.recording,
    label: `${PROVENANCE.recording.label}: ${NO_NEW_INFERENCE}`,
    hint: `${PROVENANCE.recording.hint}. When it was recorded on IRIS: ${recorded.label}.`,
  };
}

const wordCount = (t: string) => t.trim().split(/\s+/).filter(Boolean).length;

/**
 * A next action short enough to head its card, and the rest of it for the card's details: an action of up to 16 words
 * stays whole; a longer one is cut after its first sentence, and a first sentence still longer than that at its first
 * colon or semicolon. Never mid-phrase, and no word is dropped: the head and the rest together say all of it.
 */
export function actionHead(text: string, most = 16): { head: string; rest: string } {
  const all = text.trim();
  if (wordCount(all) <= most) return { head: all, rest: '' };
  const sentence = /^(.+?[.!?])\s+(\S.*)$/s.exec(all);
  let head = sentence ? sentence[1] : all;
  let rest = sentence ? sentence[2] : '';
  if (wordCount(head) > most) {
    const clause = /^(.+?)[;:]\s+(\S.*)$/s.exec(head);
    if (clause && wordCount(clause[1]) >= 3) {
      const after = clause[2].charAt(0).toUpperCase() + clause[2].slice(1);
      head = clause[1];
      rest = [after, rest].filter(Boolean).join(' ');
    }
  }
  return { head, rest };
}
