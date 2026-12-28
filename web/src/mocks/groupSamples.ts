import type {
  AnswersView,
  GroupMessage,
  GroupPart,
  MessageGroup,
  ReceiverAnswers,
} from '@/features/incidents/group/types';

/**
 * Made-up groups and answers in the routes' shapes (CONTRACTS 21.4, 21.6), for the tests of the pages that read them. The
 * trial has none and loads none of this: its routes answer 501 (groups.ts).
 */

/** The parts of Group Watch, each as the site turned it on. */
export function sampleParts(
  on: string[] = [],
  changes: Record<string, Partial<GroupPart>> = {},
): GroupPart[] {
  return ['notices', 'causes', 'settle', 'answers', 'census'].map((name) => ({
    name,
    on: name === 'settle' || on.includes(name),
    inBuild: true,
    lastAt: '2026-12-27T09:12:00Z',
    lastOkAt: '2026-12-27T09:12:00Z',
    error: null,
    ...changes[name],
  }));
}

/** One cause at one receiver, with everything a card can hold. */
export function sampleGroup(changes: Partial<MessageGroup> = {}): MessageGroup {
  return {
    id: '7',
    kind: 'cause',
    state: 'open',
    version: 38,
    receiver: 'Lab',
    namespace: 'SITE',
    item: 'Lab Out',
    cause: 'unknown_code',
    ruleId: 'lab-code',
    label: "Test code not in the lab's table",
    openCount: 37,
    listed: 37,
    overflow: 0,
    codes: [{ code: '103', count: 37 }],
    firstAt: '2026-12-27T09:12:00Z',
    lastAt: '2026-12-27T14:20:00Z',
    openedAt: '2026-12-27T09:12:10Z',
    call: 'Lab systems, extension 1234',
    runbook: "The lab's test code table, screen T4",
    closedBy: null,
    closedAt: null,
    reason: null,
    previous: null,
    words: ["Lab refused 37 messages for one cause: Test code not in the lab's table."],
    acts: ['close', 'close_cases'],
    ...changes,
  };
}

export function sampleMessage(n: number, changes: Partial<GroupMessage> = {}): GroupMessage {
  return {
    namespace: 'SITE',
    headerId: String(4700 + n),
    controlId: `N${n}`,
    caseId: `C-${String(1000 + n).padStart(6, '0')}`,
    at: '2026-12-27T09:12:00Z',
    code: '103',
    state: 'open',
    by: null,
    stateAt: null,
    seen: null,
    acts: ['handled_by_hand'],
    ...changes,
  };
}

export const sampleMessages = (count: number, changes: Partial<GroupMessage> = {}): GroupMessage[] =>
  Array.from({ length: count }, (_, i) => sampleMessage(i + 1, changes));

/** A receiver whose answers have been measured for a week. */
export function sampleAnswers(changes: Partial<ReceiverAnswers> = {}): ReceiverAnswers {
  return {
    receiver: 'Lab',
    namespace: 'SITE',
    item: 'Lab Out',
    feed: 'Lab Answers',
    mode: 'measure',
    limitMinutes: null,
    state: 'measuring',
    why: null,
    since: '2026-12-20T08:00:00Z',
    types: [
      {
        type: 'ORM^O01',
        listed: false,
        sent: 1240,
        answered: 1231,
        refused: 6,
        unanswered: 3,
        p50Seconds: 95,
        p95Seconds: 2400,
        p99Seconds: 6840,
        maxSeconds: 15_120,
        note: null,
      },
      {
        type: 'ADT^A08',
        listed: false,
        sent: 803,
        answered: 11,
        refused: 0,
        unanswered: 792,
        p50Seconds: 40,
        p95Seconds: 210,
        p99Seconds: 260,
        maxSeconds: 262,
        note: 'not answered by this receiver',
      },
    ],
    unmatched: 12,
    ambiguous: 2,
    gone: 0,
    unreadable: 1,
    unmatchedHeaders: ['9120', '9133'],
    suggestedLimitMinutes: 228,
    secondAnswers: { count: 0, lastAt: null, canTell: true },
    ...changes,
  };
}

/** A receiver nothing has been measured at yet: every number is null (CONTRACTS 21.6). */
export function emptyAnswers(changes: Partial<ReceiverAnswers> = {}): ReceiverAnswers {
  return sampleAnswers({
    since: null,
    types: [
      {
        type: 'ORM^O01',
        listed: false,
        sent: null,
        answered: null,
        refused: null,
        unanswered: null,
        p50Seconds: null,
        p95Seconds: null,
        p99Seconds: null,
        maxSeconds: null,
        note: null,
      },
    ],
    unmatched: null,
    ambiguous: null,
    gone: null,
    unreadable: null,
    unmatchedHeaders: [],
    suggestedLimitMinutes: null,
    secondAnswers: { count: null, lastAt: null, canTell: false },
    ...changes,
  });
}

export const answersOf = (...receivers: ReceiverAnswers[]): AnswersView => ({ receivers });
