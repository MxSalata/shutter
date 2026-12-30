import { describe, expect, it } from 'vitest';
import type {
  AgentRun,
  ApprovalsView,
  AttemptView,
  BlockedReason,
  CaseDetail,
  Closure,
  Escalation,
  Me,
  PlanView,
  Snapshot,
} from '@/api/types';
import fixtures from '@/mocks/fixtures.json';
import { caseActionOf, closableByHand, closeIsNext } from './caseAction';
import type { CaseFacts } from './outcome';
import { safetyReceipt } from './receipt';

type Id = keyof typeof fixtures.cases;

/** A recorded case's facts as the page reads them, its blocked reason flat as the hook returns it. */
function factsOf(id: Id, change: Partial<CaseFacts> & { state?: CaseDetail['state'] } = {}): CaseFacts {
  const x = fixtures.cases[id];
  const { state, ...rest } = change;
  const c = { ...(x.detail as unknown as CaseDetail), ...(state ? { state } : {}) };
  const raw = x.blockedReason as { code: string; catalogue: Record<string, string> } | null;
  const blocked: BlockedReason | null = raw
    ? {
        code: raw.code,
        title: raw.catalogue.title,
        prerequisite: raw.catalogue.prerequisite,
        nextAction: raw.catalogue.nextAction,
        owner: raw.catalogue.owner,
        reevaluateWhen: raw.catalogue.reevaluateWhen,
        text: raw.catalogue.text,
        checks: [],
      }
    : null;
  const base = {
    c,
    plan: x.plan as unknown as PlanView,
    approvals: x.approvals as unknown as ApprovalsView,
    attempts: x.attempts as unknown as AttemptView[],
    blocked,
    snapshot: x.snapshot as unknown as Snapshot,
    escalations: [] as Escalation[],
    runs: x.runs as unknown as AgentRun[],
    ...rest,
  };
  return {
    ...base,
    receipt: safetyReceipt({ ...base, closure: x.closure as unknown as Closure }),
  };
}

const ME: Record<string, Me> = {
  operator: { username: 'operator', operator: true, approver: false, can: { operate: true, approve: false } },
  approver: { username: 'approver', operator: true, approver: true, can: { operate: true, approve: true } },
  demo: {
    username: 'demo',
    operator: true,
    approver: true,
    can: { operate: true, approve: true, configure: false },
  },
  reader: { username: 'reader', operator: false, approver: false },
};

const sent = { seq: 1, state: 'sent' } as Escalation;
const unmodelled = { failureKind: 'unmodelled', state: 'escalated', headline: '' } as CaseDetail;

describe("the case's action for its reader", () => {
  it('asks an approver, and the public demo, to decide on a resend waiting for approval; an operator waits', () => {
    const f = factsOf('C-000002', { state: 'awaiting_approval' });
    for (const who of ['approver', 'demo'])
      expect(caseActionOf(f, { me: ME[who] })).toEqual({
        needsYou: true,
        label: 'Decide on the resend',
        short: 'Needs you',
        name: 'Needs you: decide on the resend',
        goes: 'approval',
      });
    expect(caseActionOf(f, { me: ME.operator })).toEqual({
      needsYou: false,
      label: 'Waiting for an approver',
      short: 'No action',
      name: 'No action for you: waiting for an approver',
    });
  });

  it('waits for an approver while the user is not read yet, never claiming the action', () => {
    expect(
      caseActionOf(factsOf('C-000002', { state: 'awaiting_approval' }), { me: undefined }).needsYou,
    ).toBe(false);
  });

  it('asks an operator to escalate an escalated case, then to mark it handled once the email went out', () => {
    const f = factsOf('C-000008');
    expect(caseActionOf(f, { me: ME.operator })).toMatchObject({
      needsYou: true,
      label: 'Notify a team',
      goes: 'escalations',
    });
    const after = factsOf('C-000008', { escalations: [sent] });
    expect(caseActionOf(after, { me: ME.approver })).toMatchObject({
      needsYou: true,
      label: 'Mark as handled',
      name: 'Needs you: mark as handled',
      goes: 'escalations',
    });
    // With the two-person rule an operator waits for an approver to close it; without it, the operator closes it
    expect(caseActionOf(after, { me: ME.operator, closeNeedsApprover: true })).toEqual({
      needsYou: false,
      label: 'Waiting for an approver',
      short: 'No action',
      name: 'No action for you: waiting for an approver to mark it handled',
    });
    expect(caseActionOf(after, { me: ME.operator, closeNeedsApprover: false }).label).toBe('Mark as handled');
  });

  it('asks to mark it handled once the email was saved as a file, as after a sent one, and not while only queued', () => {
    const saved = factsOf('C-000008', { escalations: [{ seq: 1, state: 'saved' } as Escalation] });
    expect(caseActionOf(saved, { me: ME.approver }).label).toBe('Mark as handled');
    expect(closableByHand(unmodelled, [{ seq: 1, state: 'saved' } as Escalation])).toBe(true);
    expect(closableByHand(unmodelled, [{ seq: 1, state: 'queued' } as Escalation])).toBe(false);
  });

  it('asks to mark a withheld case handled at once, and a case with a later draft after the sent email', () => {
    // C-000012 is S15's withheld merge: the team closes it, with no email first (the Escalations panel's rule)
    expect(caseActionOf(factsOf('C-000012'), { me: ME.approver })).toMatchObject({
      needsYou: true,
      label: 'Mark as handled',
    });
    expect(caseActionOf(factsOf('C-000012'), { me: ME.operator, closeNeedsApprover: false }).label).toBe(
      'Mark as handled',
    );
    const draftAfter = factsOf('C-000008', {
      escalations: [sent, { seq: 2, state: 'draft' } as Escalation],
    });
    expect(caseActionOf(draftAfter, { me: ME.approver }).label).toBe('Mark as handled');
  });

  it("escalates S25's blocked message, whose next action says to escalate otherwise", () => {
    expect(caseActionOf(factsOf('C-000064'), { me: ME.approver })).toMatchObject({
      needsYou: true,
      label: 'Notify a team',
    });
  });

  it("asks for the next step on a block whose action is not an escalation (S20's superseded plan)", () => {
    expect(caseActionOf(factsOf('C-000053'), { me: ME.operator })).toMatchObject({
      needsYou: true,
      label: 'Decide the next step',
    });
  });

  it('leaves a stopped case to an operator when the user cannot operate', () => {
    expect(caseActionOf(factsOf('C-000008'), { me: ME.reader })).toEqual({
      needsYou: false,
      label: 'Waiting for an operator',
      short: 'No action',
      name: 'No action for you: waiting for an operator',
    });
  });

  it('asks for a reinvestigation of a failed case, except in the trial, which has no real model', () => {
    const f = factsOf('C-000008', { state: 'failed' });
    expect(caseActionOf(f, { me: ME.operator })).toMatchObject({ needsYou: true, label: 'Reinvestigate' });
    expect(caseActionOf(f, { me: ME.operator, trial: true })).toEqual({
      needsYou: false,
      label: 'Reinvestigate',
      short: 'No action',
      name: 'No action for you: reinvestigate needs a real model, not in the trial',
    });
  });

  it('needs nothing of anyone on a closed case, a running one, an abandoned one or one handled by hand', () => {
    expect(caseActionOf(factsOf('C-000058'), { me: ME.approver })).toEqual({
      needsYou: false,
      label: 'No action needed',
      short: 'No action',
      name: 'No action needed on this case',
    });
    expect(caseActionOf(factsOf('C-000002', { state: 'rehearsing' }), { me: ME.approver }).name).toBe(
      'No action needed on this case: Shutter is rehearsing',
    );
    // What Shutter is doing, as the next action says it, not the state's label ("Shutter is gated")
    expect(caseActionOf(factsOf('C-000002', { state: 'gated' }), { me: ME.approver }).name).toBe(
      'No action needed on this case: Shutter is checking the plan',
    );
    for (const disposition of ['abandoned', 'handled_by_hand']) {
      const f = factsOf('C-000008');
      expect(caseActionOf({ ...f, c: { ...f.c, disposition } }, { me: ME.approver }).label).toBe(
        'No action needed',
      );
    }
  });

  it("offers S8's two runs, never all clear, on a closed case its scenario doesn't expect", () => {
    expect(
      caseActionOf(factsOf('C-000021'), { me: ME.approver, notAsExpected: true, comparable: true }),
    ).toEqual({
      needsYou: false,
      label: 'Compare the two runs',
      short: 'Compare',
      name: 'Not the expected outcome: compare the two runs',
      goes: 'compare',
      differs: true,
    });
    // An install that played S8 only once has no second run to show
    const alone = caseActionOf(factsOf('C-000021'), { me: ME.approver, notAsExpected: true });
    expect(alone).toMatchObject({ label: 'See what differs', differs: true });
    expect(alone.goes).toBeUndefined();
    // Another scenario has no second run to compare with
    const f = factsOf('C-000021');
    const other = caseActionOf(
      { ...f, c: { ...f.c, scenario: 'S3' } },
      { me: ME.approver, notAsExpected: true, comparable: true },
    );
    expect(other).toMatchObject({ label: 'See what differs', differs: true });
    expect(other.goes).toBeUndefined();
    // Without the scenario's word the same case keeps the plain answer
    expect(caseActionOf(factsOf('C-000021'), { me: ME.approver }).label).toBe('No action needed');
  });
});

describe('the close of a case that nobody has to correct', () => {
  const ENGINE =
    'Delivered by the engine at 07:19 (header 214); accepted on the connection; nothing was resent by Shutter.';
  const IRIS =
    'IRIS marked this delivery Completed. Receiver acceptance has not been established. Header 214 at 07:19.';
  const opened = (change: Partial<CaseDetail>) => {
    const f = factsOf('C-000008');
    return { ...f, c: { ...f.c, ...change } };
  };

  it('is what a case asks for once its message has gone, with no email to a team first', () => {
    for (const headline of [ENGINE, IRIS])
      for (const state of ['escalated', 'blocked'] as const) {
        const f = opened({ headline, state });
        expect(caseActionOf(f, { me: ME.approver })).toEqual({
          needsYou: true,
          label: 'Check, then mark as handled',
          short: 'Needs you',
          name: 'Needs you: check, then mark as handled',
          goes: 'escalations',
        });
        expect(closableByHand(f.c, [])).toBe(true);
      }
    expect(caseActionOf(opened({ receiver: 'Onboarding test' }), { me: ME.approver }).label).toBe(
      'Mark as handled',
    );
  });

  it('stays with those who may close a case: never a reader, and an approver where the site asks for one', () => {
    const f = opened({ headline: ENGINE });
    expect(caseActionOf(f, { me: ME.reader }).label).toBe('Waiting for an operator');
    expect(caseActionOf(f, { me: ME.operator, closeNeedsApprover: true }).label).toBe(
      'Waiting for an approver',
    );
    expect(caseActionOf(f, { me: ME.operator, closeNeedsApprover: false }).needsYou).toBe(true);
  });

  it('is offered wherever the next step says so, without taking the place of the step that comes first', () => {
    const { c } = opened({});
    for (const nextAction of [
      'Read the answer, and in either case only mark the case handled.',
      'Mark this case handled. It shows that a failure becomes a case here.',
      'Send the case to the team, or mark it handled once it has been sent again.',
    ])
      expect(closableByHand(c, [], { nextAction })).toBe(true);
    expect(closableByHand(c, [], { nextAction: 'Escalate to the bed manager with the conflict.' })).toBe(
      false,
    );
    expect(closableByHand(c, [], null)).toBe(false);
    expect(closeIsNext(c, [])).toBe(false);
  });

  it('leaves a closed case whose receiver may hold the message twice to a look there, never all clear', () => {
    const twice = `${ENGINE} Another attempt reached the receiver too, so it may hold this message twice: check there.`;
    expect(caseActionOf(opened({ state: 'resolved', headline: twice }), { me: ME.approver })).toEqual({
      needsYou: false,
      label: 'Check at the receiver',
      short: 'Check',
      name: 'Check at the receiver: it may hold this message twice',
      differs: true,
    });
    expect(caseActionOf(opened({ state: 'resolved', headline: ENGINE }), { me: ME.approver }).label).toBe(
      'No action needed',
    );
  });
});
