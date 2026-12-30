import { describe, expect, it } from 'vitest';
import type {
  AgentRun,
  ApprovalsView,
  AttemptView,
  BlockedReason,
  CaseDetail,
  Closure,
  Escalation,
  PlanView,
  Snapshot,
} from '@/api/types';
import fixtures from '@/mocks/fixtures.json';
import { caseOutcome, ranOnIris } from '@/lib/status';
import {
  actionHead,
  actionHeadline,
  closedByReset,
  decisionSummary,
  evidenceSummary,
  failedSummary,
  failedTitle,
  headerSentence,
  nextAction,
  outcomeCaseOf,
  outcomeReason,
  proposedSummary,
  provenanceOf,
  recordedApprovalTime,
  releaseStatus,
  verifiedSummary,
  whatHappenedOf,
  writtenSummary,
  type CaseFacts,
} from './outcome';
import { safetyReceipt } from './receipt';

type Id = keyof typeof fixtures.cases;

/** A recorded case's facts as the page reads them; the blocked reason in the flat shape the hook returns. */
function factsOf(id: Id, change: Partial<CaseFacts> = {}): CaseFacts {
  const x = fixtures.cases[id];
  const c = x.detail as unknown as CaseDetail;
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
    ...change,
  };
  return {
    ...base,
    receipt: safetyReceipt({
      c: base.c,
      plan: base.plan,
      approvals: base.approvals,
      attempts: base.attempts,
      closure: x.closure as unknown as Closure,
      snapshot: base.snapshot,
    }),
  };
}

const outcomeOf = (f: CaseFacts) => caseOutcome(outcomeCaseOf(f));

describe('the outcome sentence', () => {
  it('reads S2 as delivered and verified, and says what Shutter did, leading with the action', () => {
    const f = factsOf('C-000002');
    expect(outcomeOf(f)).toMatchObject({ key: 'delivered', label: 'Delivered: verified at the receiver' });
    expect(actionHeadline(f)).toBe('Sent the transfer again, once, after a test run');
    expect(outcomeReason(f)).toBe(
      'Transfer to WARD-B applied at the receiver, version 1 to 2; the verifier found the effect there.',
    );
    expect(nextAction(f)).toMatchObject({ kind: 'none', action: 'No pending action' });
  });

  it('reads S8 on the board as escalated with no write, and names the two systems at the same time', () => {
    const f = factsOf('C-000008');
    expect(outcomeOf(f).label).toBe('Escalated: a person decides');
    expect(actionHeadline(f)).toBe('Asked a person to decide; sent nothing');
    expect(outcomeReason(f)).toBe(
      "Handed to a person; PAS and the bed manager (BEDMGR) moved the encounter at the same event time, so the times can't say which movement is current.",
    );
    const next = nextAction(f);
    expect(next).toMatchObject({ kind: 'person', role: 'Operator' });
    expect(next.handoff).toBe('Not sent');
    expect(next.escalate).toBe(true);
    // S20's next step is to close the case as superseded, not to escalate it
    expect(nextAction(factsOf('C-000053')).escalate).toBe(false);
  });

  it('never guesses that nothing was sent while the attempts are not read', () => {
    for (const state of ['escalated', 'blocked', 'failed'] as const) {
      const f = factsOf('C-000008', { attempts: undefined });
      const sentence = actionHeadline({ ...f, c: { ...f.c, state } });
      expect(sentence).toContain('what it sent is not read yet');
      expect(sentence).not.toMatch(/sent nothing/i);
    }
  });

  it('asks for a reinvestigation of a failed case, and nothing of an abandoned one, which was given up on purpose', () => {
    const f = factsOf('C-000008');
    const failed = { ...f, c: { ...f.c, state: 'failed' as const } };
    expect(nextAction(failed)).toMatchObject({
      kind: 'person',
      action: 'Reinvestigate once the cause is fixed, or leave the case closed',
      role: 'Operator',
      blocking: 'The workflow failed',
    });
    const abandoned = { ...failed, c: { ...failed.c, disposition: 'abandoned' as const } };
    expect(nextAction(abandoned)).toMatchObject({
      kind: 'none',
      action: 'No pending action: the case was abandoned',
      role: '',
      escalate: false,
    });
  });

  it('says another scenario run closed a case its reset left behind, never that an approver gave it up', () => {
    // The labels Shutter.Store.Case Open gives a case a later run's reset closes (Shutter.Test.Abandon pins them)
    const reset = (id: Id, change: Partial<CaseFacts> = {}): CaseFacts => {
      const f = factsOf(id, change);
      return {
        ...f,
        c: {
          ...f.c,
          state: 'failed',
          disposition: 'abandoned',
          headline: 'Abandoned: another scenario run reset the receiver',
          outcome:
            'Abandoned: a new scenario run reset the downstream system after this case was opened; nothing more is sent',
        },
      };
    };
    const waiting = reset('C-000008');
    expect(closedByReset(waiting.c)).toBe(true);
    expect(actionHeadline(waiting)).toBe('Closed when another scenario run reset the receiver; sent nothing');
    expect(actionHeadline(waiting, false)).toBe(
      'Closed when another scenario run reset the receiver; sent nothing',
    );
    expect(outcomeReason(waiting)).toBe(
      'Another scenario run reset the receiver after this case was opened, so Shutter closed the case; no person gave it up, and nothing more is sent.',
    );
    expect(nextAction(waiting)).toMatchObject({ kind: 'none', role: '' });
    // A write already out stays said, and a write count not read yet is never guessed
    expect(actionHeadline(reset('C-000002'))).toBe(
      'Sent the transfer again, once, after a test run; then closed when another scenario run reset the receiver',
    );
    expect(actionHeadline(reset('C-000008', { attempts: undefined }))).toBe(
      'Closed when another scenario run reset the receiver; what it sent is not read yet',
    );
    // An approver's abandon keeps its own words
    const f = factsOf('C-000008');
    const byApprover = {
      ...f,
      c: {
        ...f.c,
        state: 'failed' as const,
        disposition: 'abandoned' as const,
        headline: 'Abandoned by approver. the instance died in the restart',
        outcome:
          'Abandoned, recorded by approver: the instance died in the restart. The workflow stopped in collecting; nothing more is sent',
      },
    };
    expect(closedByReset(byApprover.c)).toBe(false);
    expect(actionHeadline(byApprover)).toBe('Gave the case up when its workflow stopped moving');
    expect(outcomeReason(byApprover)).toMatch(
      /^An approver gave the case up after its workflow stopped moving; /,
    );
  });

  it('says whether the hand-off went out', () => {
    const sent = { seq: 1, state: 'sent', teamName: 'Integration team' } as Escalation;
    expect(nextAction(factsOf('C-000008', { escalations: [sent] })).handoff).toBe('Sent to Integration team');
    expect(nextAction(factsOf('C-000008', { escalations: undefined })).handoff).toBe('Unknown');
    // Saved as an email file with no mail server: nobody was emailed, and the line never reads Sent
    const saved = { seq: 1, state: 'saved', teamName: 'Integration team' } as Escalation;
    expect(nextAction(factsOf('C-000008', { escalations: [saved] })).handoff).toBe(
      'Saved as an email file for Integration team, not delivered',
    );
    const queued = { ...saved, state: 'queued' } as Escalation;
    expect(nextAction(factsOf('C-000008', { escalations: [queued] })).handoff).toBe(
      'Queued to Integration team',
    );
  });

  it('says in words that the gate blocked a rules case, leaving its reason code to the details', () => {
    const f = factsOf('C-000053');
    expect(outcomeOf(f).label).toBe('Blocked: nothing sent');
    expect(actionHeadline(f)).toBe('Sent nothing: the gate stopped the plan');
    expect(outcomeReason(f)).toBe('Blocked by the gate: a later event made this movement obsolete.');
  });

  it("under Plain names the safety checks in the reason only when the headline named a person's rejection", () => {
    const f = factsOf('C-000053');
    expect(actionHeadline(f, false)).toBe('Sent nothing: the safety checks (the gate) stopped the plan');
    expect(outcomeReason(f, false)).toBe('Blocked: a later event made this movement obsolete.');
    // An earlier round's rejection stands, so the headline names the person and the reason names the gate
    const [first] = f.approvals!.approvals;
    const rejected = factsOf('C-000053', {
      approvals: { ...f.approvals!, approvals: [{ ...first!, decision: 'rejected', revoked: false }] },
    });
    expect(actionHeadline(rejected, false)).toBe('Sent nothing: a person rejected the plan');
    expect(outcomeReason(rejected, false)).toBe(
      'Blocked by the safety checks (the gate): a later event made this movement obsolete.',
    );
    expect(outcomeReason(rejected)).toBe('Blocked by the gate: a later event made this movement obsolete.');
  });

  it('says writes are unknown, never 0, while the attempts are not read', () => {
    const f = factsOf('C-000002', { attempts: undefined });
    // Nothing guessed: the outcome stays "Resolved" and the action says the writes are not read
    expect(outcomeCaseOf(f).writes).toBeUndefined();
    expect(outcomeOf(f).key).toBe('resolved');
    expect(actionHeadline(f)).toBe('Closed the case; what it sent is not read yet');
    expect(writtenSummary(f)).toBe('Unknown: the attempts are not read yet.');
  });

  it('says the reason is not read yet rather than inventing one', () => {
    const f = factsOf('C-000008', { blocked: undefined });
    expect(outcomeReason(f)).toMatch(/^Reason not read yet/);
    expect(nextAction(f)).toMatchObject({ action: 'Not read yet', role: 'Not read yet' });
  });

  it('reads a hand closure as closed with no Shutter write and the correction not verified by Shutter', () => {
    const recorded = factsOf('C-000053');
    const f = factsOf('C-000053', {
      c: {
        ...recorded.c,
        state: 'resolved',
        disposition: 'handled_by_hand',
        headline: 'Handled by the team. RIS holds it once: checked with the RIS desk',
        outcome: 'Handled by hand, recorded by approver: RIS holds it once: checked with the RIS desk',
      },
      approvals: {
        approvals: [{ ...recorded.approvals!.approvals[0], revoked: true, revokedBy: 'system' }],
        tasks: [],
      },
    });
    expect(outcomeOf(f).label).toBe('Handled by hand');
    // What the person typed is what is known of it: nobody need have corrected anything
    expect(headerSentence(f.c)).toBe('Handled by the team. RIS holds it once: checked with the RIS desk');
    expect(actionHeadline(f)).toBe('A person checked it and closed the case');
    expect(actionHeadline({ ...f, escalations: [{ seq: 1, state: 'saved' } as Escalation] })).toBe(
      'Handed it to the team; a person closed the case',
    );
    expect(outcomeReason(f)).toBe(
      'Closed by approver, who wrote: "RIS holds it once: checked with the RIS desk"; an earlier approval was revoked by system; the latest plan was blocked by the gate at proposal; Shutter did not check the receiver itself.',
    );
    expect(nextAction(f).action).toBe('No pending action');
    // The revoked approval is plan v1's, not the latest plan's: it is history, not the release
    expect(releaseStatus(f)).toBeUndefined();
    expect(f.receipt.decidedBy).toBe('The team, by hand');
  });

  it("does not read a gate's unknown result on a hand closure as blocked", () => {
    const recorded = factsOf('C-000053');
    const plan = recorded.plan!;
    const f = factsOf('C-000053', {
      c: { ...recorded.c, state: 'resolved', disposition: 'handled_by_hand' },
      plan: { ...plan, gateDecisions: plan.gateDecisions.map((d) => ({ ...d, outcome: 'unknown' })) },
    });
    expect(outcomeReason(f)).not.toMatch(/blocked by the gate/);
    expect(outcomeReason(f)).toMatch(/the gate's result on the latest plan at proposal was unknown/);
  });

  it("names only the current plan's approval as the release, and an earlier plan's as history", () => {
    // S7: plan v1 approved, the approval revoked when the receiver changed, plan v2 supersedes and writes nothing
    const s7 = factsOf('C-000007');
    expect(releaseStatus(s7)?.label).toBe('Not required');
    expect(s7.receipt.decidedBy).toBe('No approval needed: the plan writes nothing');
    expect(s7.receipt.planDigest).toBe(s7.plan!.plan.digest);
    expect(decisionSummary(s7)).toMatch(
      /; earlier approval of plan v1 revoked by system: the receiver changed before dispatch\.$/,
    );
    // S20 and S7 on rules: the gate blocked plan v2, which nobody released
    for (const id of ['C-000053', 'C-000020'] as const) {
      const f = factsOf(id);
      expect(releaseStatus(f)).toBeUndefined();
      expect(f.receipt.decidedBy).toBe('Nobody: the gate blocked it');
      expect(decisionSummary(f)).not.toMatch(/approved by/);
      expect(decisionSummary(f)).toMatch(/nobody: the gate blocked it; earlier approval of plan v1 revoked/);
    }
  });

  it('says who released a write is unknown while the approvals are not read', () => {
    const f = factsOf('C-000021', { approvals: undefined });
    expect(f.receipt.decidedBy).toBe('Unknown');
    expect(releaseStatus(f)).toBeUndefined();
    expect(decisionSummary(f)).toMatch(/; who released it is unknown\.$/);
  });

  it('names the approver role while a write waits for release', () => {
    const recorded = factsOf('C-000002');
    const f = factsOf('C-000002', {
      c: { ...recorded.c, state: 'awaiting_approval' },
      approvals: { approvals: [], tasks: [] },
      attempts: [],
    });
    expect(outcomeOf(f).label).toBe('Waiting for approval');
    expect(actionHeadline(f)).toBe('Tested the fix at the receiver; sent nothing yet');
    expect(nextAction(f)).toMatchObject({
      kind: 'person',
      role: 'Approver',
      action: 'Approve or reject the resend',
    });
    expect(releaseStatus(f)?.label).toBe('Waiting for approval');
  });

  it("says what Shutter is doing while a case runs, never a state's bare label", () => {
    const f = factsOf('C-000002');
    const doing = (state: string) => nextAction({ ...f, c: { ...f.c, state } as CaseFacts['c'] }).action;
    expect(doing('detected')).toBe('No action needed now: Shutter is collecting evidence');
    expect(doing('collecting')).toBe('No action needed now: Shutter is collecting evidence');
    expect(doing('investigating')).toBe('No action needed now: Shutter is investigating');
    expect(doing('proposed')).toBe('No action needed now: Shutter is checking the plan');
    expect(doing('gated')).toBe('No action needed now: Shutter is checking the plan');
    expect(doing('rehearsing')).toBe('No action needed now: Shutter is rehearsing');
    expect(doing('grouped')).toBe('No action needed now: Shutter is holding it with its incident');
    expect(doing('verifying')).toBe('No action needed now: Shutter is verifying');
  });
});

describe('what Shutter did, by outcome', () => {
  it('says a superseded case sent nothing because a later event moved the patient on', () => {
    const f = factsOf('C-000007');
    expect(actionHeadline(f)).toBe('Sent nothing: a later event already moved the patient on');
    expect(outcomeOf(f).label).toBe('Nothing to send: verified at the receiver');
  });

  it("reads rules alone's S8 write as not as expected with S8's expectation, and delivered without it", () => {
    const f = factsOf('C-000021');
    const s8 = fixtures.scenarios.find((s) => s.id === 'S8') as unknown as Parameters<typeof caseOutcome>[1];
    expect(caseOutcome(outcomeCaseOf(f), s8)).toMatchObject({
      key: 'not-as-expected',
      tone: 'blocking',
      label: 'Not the expected outcome: S8 expects escalate',
    });
    expect(outcomeOf(f).key).toBe('delivered');
  });

  it('counts only a verifier outcome as a verification', () => {
    expect(outcomeCaseOf(factsOf('C-000008'))).toMatchObject({ writes: 0, verification: '' });
    expect(outcomeCaseOf(factsOf('C-000002'))).toMatchObject({ writes: 1, verification: 'verified' });
  });

  it('names when the recorded case was approved, for the note after a replay in the trial', () => {
    expect(recordedApprovalTime(fixtures.cases['C-000002'].events as never)).toBe('2 Nov, 14:16:41 GMT');
    expect(recordedApprovalTime(fixtures.cases['C-000008'].events as never)).toBe('');
    expect(recordedApprovalTime(undefined)).toBe('');
  });
});

describe("the story steps' summaries", () => {
  it('says what failed', () => {
    expect(failedSummary(factsOf('C-000008').c)).toBe(
      'PAS transfer to WARD-B was not delivered: HTTP 503, ward_unavailable.',
    );
  });

  it('gives no reason code for a withheld message, which was never sent', () => {
    expect(failedSummary(factsOf('C-000012').c)).toBe('PAS merge was withheld, never sent.');
  });

  it('says what the receiver holds and that it has no receipt', () => {
    expect(evidenceSummary(factsOf('C-000008').snapshot)).toBe(
      'When Shutter looked, the receiver held the encounter admitted in WARD-C at version 2; no receipt for this operation; PAS and BEDMGR have the same event time.',
    );
    expect(evidenceSummary(null)).toBe('No evidence yet.');
  });

  it('says who proposed what, with the dissent kept', () => {
    expect(proposedSummary(factsOf('C-000008'))).toBe(
      'The coordinator: escalate without writing; Conformance dissented, proposing resend (kept in the plan).',
    );
    expect(proposedSummary(factsOf('C-000021'))).toBe(
      'The rules: resend the operation unchanged, on condition the receiver is at version 2.',
    );
  });

  it('says nobody proposed a write on a withheld case, and unknown for a run not read', () => {
    const plan = factsOf('C-000008').plan!;
    const withheld = factsOf('C-000008', {
      plan: { ...plan, plan: { ...plan.plan, createdBy: 'withheld' } },
      runs: [],
    });
    expect(proposedSummary(withheld)).toBe(
      'Nobody proposed a write: Shutter withholds merges and cancels; a person decides.',
    );
    const unread = factsOf('C-000008', {
      plan: { ...plan, plan: { ...plan.plan, createdBy: 'run:12' } },
      runs: undefined,
    });
    expect(proposedSummary(unread)).toMatch(/^Unknown: /);
  });

  it("names the leader's board on a plan a follower took from it, not the plan's raw author", () => {
    const plan = factsOf('C-000008').plan!;
    const followed = factsOf('C-000008', {
      plan: { ...plan, plan: { ...plan.plan, createdBy: 'lead:C-000007' } },
      runs: [],
    });
    expect(proposedSummary(followed)).toMatch(/^The board of case C-000007: /);
  });

  it('says the gate and the release apart', () => {
    expect(decisionSummary(factsOf('C-000008'))).toMatch(
      /^Gate passed \d+ of \d+ applicable checks at proposal; no approval needed: the plan writes nothing\.$/,
    );
    expect(decisionSummary(factsOf('C-000021'))).toMatch(/; approved by approver\.$/);
  });

  it('says what was written and verified', () => {
    expect(writtenSummary(factsOf('C-000008'))).toBe('0 writes by Shutter.');
    expect(writtenSummary(factsOf('C-000021'))).toBe(
      '1 conditional write, 1 acknowledged, receiver version 2 to 3.',
    );
    expect(verifiedSummary(factsOf('C-000008'))).toBe('Not applicable: no Shutter write.');
  });

  it("counts a FHIR case's writes as updates with If-Match, told by its route or by its attempts", () => {
    const x = fixtures.cases['C-000021'];
    const [view] = structuredClone(x.attempts) as unknown as AttemptView[];
    const update = (etag: string) =>
      ({
        ...view,
        attempt: {
          ...view.attempt,
          expectedVersion: '',
          receipt: { kind: 'fhir', encounter: 'Encounter/enc-1', expected_etag: etag, response_etag: '' },
        },
      }) as unknown as AttemptView;
    const snapshot = structuredClone(x.snapshot) as unknown as Snapshot;
    snapshot.items = snapshot.items.map((i) =>
      i.kind === 'route' ? { ...i, data: { ...(i.data as object), kind: 'fhir_r4' } } : i,
    );
    expect(writtenSummary(factsOf('C-000021', { snapshot, attempts: [update('W/"1"')] }))).toBe(
      '1 update with If-Match, 1 acknowledged.',
    );
    expect(
      writtenSummary(factsOf('C-000021', { snapshot: null, attempts: [update('W/"1"'), update('W/"2"')] })),
    ).toBe('2 updates with If-Match, 2 acknowledged.');
    // Every other receiver keeps its words
    expect(writtenSummary(factsOf('C-000021'))).toMatch(/^1 conditional write, /);
  });
});

describe('provenance', () => {
  it('tells rules, replays and live runs apart', () => {
    expect(provenanceOf('rules', []).label).toBe('Rules only');
    // A replay says in the label itself, not only in its hint, that nothing was inferred now
    const replayed = provenanceOf('board', factsOf('C-000008').runs);
    expect(replayed.label).toBe('Recorded replay: no new inference');
    expect(replayed.hint).toBe('Replayed from a recorded live run: no model was called now');
    expect(provenanceOf('board', [{ mode: 'live' } as AgentRun]).label).toBe('Live model');
    expect(provenanceOf('board', undefined).label).toBe('Unknown');
    expect(provenanceOf('policy', []).label).toBe("No model: the site's policy");
  });

  it('never calls a run live that the API mimic answered, or one that fell back to its recordings', () => {
    // The mimic is a test fixture: its runs say live and carry the model `mock`, and no model was called
    const mimic = provenanceOf('board', [{ mode: 'live', model: 'mock' } as AgentRun]);
    expect(mimic.label).toBe('API mimic');
    expect(mimic.hint).toBe('No model was called: the API mimic, a test fixture, answered');
    // One real call among replays is a live run; replays alone are not
    expect(
      provenanceOf('board', [{ mode: 'replay' }, { mode: 'live', model: 'claude-opus-5-5' }] as AgentRun[])
        .label,
    ).toBe('Live model');
    expect(provenanceOf('board', [{ mode: 'replay' }, { mode: 'replay' }] as AgentRun[]).label).toBe(
      'Recorded replay: no new inference',
    );
  });

  it("reads the investigation's runs only: a question asked about a replayed case does not make it live", () => {
    const runs = [
      { mode: 'replay' },
      { mode: 'live', model: 'claude-opus-5-5', questionId: 'Q-1' },
    ] as AgentRun[];
    expect(provenanceOf('board', runs, false).label).toBe('Recorded replay: no new inference');
    // The run banner's badge sits beside a sentence that says it, so the shared label stays short
    expect(ranOnIris('board', runs).label).toBe('Recorded replay');
    expect(ranOnIris('board', [{ mode: 'live', model: 'mock', questionId: 'Q-1' }] as AgentRun[]).label).toBe(
      'No agent run yet',
    );
  });

  it("calls the trial's case a browser recording with no new inference, and says what IRIS ran when it was recorded", () => {
    const runs = factsOf('C-000008').runs;
    const recorded = provenanceOf('board', runs, true);
    expect(recorded.label).toBe('Browser recording: no new inference');
    expect(recorded.hint).toBe(
      'A recording shown in this browser: no new inference, and nothing reached IRIS. When it was recorded on IRIS: Recorded replay.',
    );
    // A recording of a live run is still a recording here: the trial never reads as inference made now
    const live = provenanceOf('board', [{ mode: 'live', model: 'claude-opus-5-5' } as AgentRun], true);
    expect(live.label).toBe('Browser recording: no new inference');
    expect(live.hint).toMatch(/When it was recorded on IRIS: Live model\.$/);
    expect(provenanceOf('rules', [], true).hint).toMatch(/When it was recorded on IRIS: Rules only\.$/);
    // While the runs are still being read it says no more than it knows
    expect(provenanceOf('board', undefined, true).label).toBe('Unknown');
    // The same runs on IRIS keep their own label, which says no new inference too
    expect(provenanceOf('board', runs, false).label).toBe('Recorded replay: no new inference');
  });
});

describe("the next action's head and rest", () => {
  it('keeps an action of up to 16 words whole', () => {
    const text = "Read the findings and the gate's notes, then decide how to recover the message by hand.";
    expect(actionHead(text)).toEqual({ head: text, rest: '' });
  });

  it("cuts a longer one after its first sentence, as S25's parse failure", () => {
    const text = fixtures.cases['C-000064'].blockedReason!.catalogue.nextAction;
    const { head, rest } = actionHead(text);
    expect(head).toBe("Read the gate's words.");
    expect(`${head} ${rest}`).toBe(text);
  });

  it('cuts a long first sentence at its first semicolon or colon, dropping no word', () => {
    const text =
      'Hand the merge to the PAS team named for the sending application; mark the case handled when it confirms what it did.';
    expect(actionHead(text)).toEqual({
      head: 'Hand the merge to the PAS team named for the sending application',
      rest: 'Mark the case handled when it confirms what it did.',
    });
  });
});

describe('an order or a result, and a message resent with its outage', () => {
  const result = (more: Partial<CaseDetail> = {}): CaseFacts => {
    const f = factsOf('C-000002');
    return {
      ...f,
      c: {
        ...f.c,
        event: 'r01',
        ward: 'WARD-A',
        bed: 'BAY1-01',
        sourceSystem: 'QUILLON',
        failureKind: 'unmappable',
        failureOutcome: 'error',
        failureHttpStatus: undefined,
        failureReasonCode: 'alert',
        failureText: 'This message is ORU, not ADT: a person decides',
        ...more,
      } as CaseDetail,
    };
  };

  it('says first that the engine delivered it since', () => {
    const { c } = result();
    const words = 'Delivered by the engine at 03:43 (header 633400); nothing was resent by Shutter.';
    expect(headerSentence({ ...c, state: 'escalated', headline: words })).toBe(words);
    expect(failedSummary({ ...c, headline: words })).toBe('QUILLON result was not delivered.');
  });

  it('names a result as a result, going to no ward', () => {
    const { c } = result();
    // "alert" says by which way the failure was reported, which is no cause
    expect(headerSentence(c)).toBe('The QUILLON result was not delivered.');
    expect(failedSummary(c)).toBe('QUILLON result was not delivered.');
    // What the receiver said when it refused it, in place of a code
    const words = 'TEST CODE NOT IN DICTIONARY; BONE IS NOT IN THE TEST DICTIONARY';
    const refused = { ...c, failureOutcome: 'rejected', receiverWords: words };
    expect(headerSentence(refused)).toBe(`The QUILLON result was refused: "${words}".`);
    expect(failedTitle(c)).toBe('Result was not delivered');
  });

  it('says what the outage resend did: who approved it, what the engine sent, and how it ended', () => {
    const words = 'Resent by Shutter at 19:18 under approval R8-3 by appr1; new header 481 Completed.';
    const f = result({
      state: 'resolved',
      disposition: 'escalate',
      resends: [{ runId: 'R8-3', position: 3, state: 'completed', closure: 'sent', words, headerId: '444' }],
    });
    expect(actionHeadline(f)).toBe('Resent it through the engine with the outage, under approval R8-3');
    expect(writtenSummary(f)).toBe(
      'Resent by Shutter at 19:18 under approval R8-3 by appr1; new header 481 Completed; the engine sent the stored message unchanged.',
    );
    expect(releaseStatus(f)?.label).toBe('Approved on the outage (R8-3)');
    // A hand closure is no resend
    const byHand = result({
      state: 'resolved',
      resends: [{ runId: 'H8', position: 0, state: 'handled_by_hand', closure: 'handled_by_hand' }],
    });
    expect(writtenSummary(byHand)).not.toMatch(/Resent/);
  });
});

describe('a case whose message has gone since', () => {
  const lost = (change: Partial<CaseDetail>) => {
    const { c } = factsOf('C-000003');
    return factsOf('C-000003', {
      c: { ...c, state: 'escalated', disposition: 'escalate', resends: [], ...change } as CaseDetail,
      plan: null,
      attempts: [],
    });
  };
  const ENGINE =
    'Delivered by the engine at 07:19 (header 214); accepted on the connection; nothing was resent by Shutter.';
  const IRIS =
    'IRIS marked this delivery Completed. Receiver acceptance has not been established. Header 214 at 07:19.';
  const RESENT = 'Resent by Shutter at 07:16 under approval R1-6 by approver; new header 215 Completed.';

  it('says so first in the headline and in "What happened", open and closed alike', () => {
    for (const state of ['escalated', 'blocked', 'resolved'] as const)
      for (const [headline, title] of [
        [ENGINE, 'Transfer: delivered by the engine'],
        [IRIS, 'Transfer: completed by the engine, acceptance not established'],
        [RESENT, 'Transfer: sent again by Shutter, approved'],
      ]) {
        const f = lost({ state, headline });
        expect(headerSentence(f.c)).toBe(headline);
        const happened = whatHappenedOf(f.c, f.snapshot);
        expect(happened.title).toBe(title);
        // The failure and what was read then stay, as what was so before
        expect(happened.text).toMatch(/^At first it had an unknown outcome\. What Shutter read then: /);
      }
    const before = lost({ headline: 'Escalated to a person.' });
    expect(whatHappenedOf(before.c, before.snapshot)).toEqual({
      title: failedTitle(before.c),
      text: evidenceSummary(before.snapshot),
    });
  });

  it('sends nobody to a team, and names the resend even where the ledger has no row of the case', () => {
    expect(nextAction(lost({})).escalate).toBe(true);
    expect(nextAction(lost({ headline: ENGINE })).escalate).toBe(false);
    expect(nextAction(lost({ receiver: 'Onboarding test' })).escalate).toBe(false);
    expect(actionHeadline(lost({ state: 'resolved', headline: RESENT }))).toBe(
      'Resent it through the engine with the outage, under an approval',
    );
  });

  it('asks for a look at the receiver that may hold it twice, on the closed case too', () => {
    const twice = `${ENGINE} Another attempt reached the receiver too, so it may hold this message twice: check there.`;
    expect(nextAction(lost({ state: 'resolved', headline: twice }))).toMatchObject({
      kind: 'none',
      action: 'Check at the receiver whether it holds this message twice',
    });
    expect(nextAction(lost({ state: 'resolved', headline: ENGINE })).action).toBe('No pending action');
  });

  it('reads "What happened" on a case a person closed as what was so before', () => {
    const f = lost({
      state: 'resolved',
      disposition: 'handled_by_hand',
      headline: 'Handled by the team. Seen.',
    });
    const happened = whatHappenedOf(f.c, f.snapshot);
    expect(happened.title).toBe('Transfer had an unknown outcome');
    expect(happened.text).toMatch(/^A person has closed the case since\. What Shutter read then: /);
  });
});
