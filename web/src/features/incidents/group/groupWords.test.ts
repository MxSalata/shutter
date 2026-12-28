import { describe, expect, it } from 'vitest';
import { ApiError } from '@/lib/errors';
import { sampleGroup, sampleMessage } from '@/mocks/groupSamples';
import {
  actRefusal,
  answerTimes,
  closedLine,
  closingLine,
  cutCode,
  kindStatus,
  limitWords,
  looseAnswers,
  memberStatus,
  previousLine,
  said,
  seenLabel,
  seenWords,
  settledBy,
  sharedSeen,
} from './groupWords';

const refusal = (status: number, error: string, detail = '') =>
  new ApiError({ status, method: 'POST', path: '/groups/7/acts', body: { error, detail } });

describe('what kind of group it is', () => {
  it('names a group no rule of the site matched as that, never as one cause', () => {
    expect(kindStatus(sampleGroup()).label).toBe('One cause');
    expect(kindStatus(sampleGroup({ ruleId: null, cause: null, label: null })).label).toBe(
      'Cause not recognised',
    );
    expect(kindStatus(sampleGroup({ kind: 'no_answer' })).label).toBe('Not answered');
    expect(kindStatus(sampleGroup({ kind: 'no_case' })).label).toBe('No case');
  });

  it('needs a person while it is open, and nothing once it is closed', () => {
    expect(kindStatus(sampleGroup()).tone).toBe('attention');
    expect(kindStatus(sampleGroup({ state: 'closed' }))).toMatchObject({ tone: 'neutral', label: 'Closed' });
  });
});

describe('a refusal code', () => {
  it('is cut at 40 characters, and one that was never given says so', () => {
    expect(cutCode('103')).toBe('103');
    expect(cutCode('A'.repeat(40))).toBe('A'.repeat(40));
    expect(cutCode('A'.repeat(41))).toBe(`${'A'.repeat(40)}…`);
    expect(cutCode(null)).toBe('');
  });
});

describe('the last closed group', () => {
  it('is one line: when, by whom and why', () => {
    const line = previousLine(
      sampleGroup({
        previous: { id: '3', closedAt: '2025-01-03T10:00:00Z', closedBy: 'A. Smith', reason: 'table fixed' },
      }),
    );
    expect(line).toBe('The same cause was closed on 3 Jan 2025 by A. Smith: table fixed');
  });

  it('says nothing when there was none, and only what is known of one', () => {
    expect(previousLine(sampleGroup())).toBe('');
    expect(previousLine(sampleGroup({ kind: 'no_answer', previous: { id: '3' } }))).toBe(
      'The same problem was closed before',
    );
  });
});

describe('a group that closed by itself', () => {
  it('says so, and never names the part that closed it as if it were a person', () => {
    const closed = {
      closedAt: '2025-01-03T10:00:00Z',
      closedBy: 'Group Watch',
      reason: 'Every message in it is settled',
    };
    expect(closedLine(closed)).toBe('Closed on 3 Jan 2025 by itself: every message in it is settled');
    expect(previousLine(sampleGroup({ previous: { id: '3', ...closed } }))).toBe(
      'The same cause was closed on 3 Jan 2025 by itself: every message in it is settled',
    );
  });
});

describe('what was seen of the patient’s registrations', () => {
  const at = '2025-01-02T14:10:00Z';

  it('says that one failed, with its header, and what that means', () => {
    expect(seenWords({ word: 'failed', headerId: '4711', at }, 'Lab')).toEqual([
      'An A28 or other registration for this patient failed on 2 Jan 2025 14:10 (header 4711), before this message. Without it the patient does not exist there.',
    ]);
  });

  it('names the event, and whether it went before or after the message', () => {
    expect(seenWords({ word: 'failed', headerId: '4711', at, event: 'A28', after: false }, 'Lab')).toEqual([
      'An A28 for this patient failed on 2 Jan 2025 14:10 (header 4711), before this message. Without it the patient does not exist there.',
    ]);
    expect(seenWords({ word: 'accepted', headerId: '4711', at, event: 'A28', after: true }, 'Lab')).toEqual([
      'An A28 for this patient was accepted on 2 Jan 2025 14:10 (header 4711), after this message. The receiver may have refused it later.',
    ]);
  });

  it('does not say the patient is missing when only an update failed', () => {
    expect(seenWords({ word: 'failed', headerId: '4711', at, event: 'A31', after: true }, 'Lab')).toEqual([
      'An A31 for this patient failed on 2 Jan 2025 14:10 (header 4711), after this message. The patient may not exist there.',
    ]);
  });

  it('says that one was accepted, and that the receiver may have refused it later', () => {
    expect(seenWords({ word: 'accepted', headerId: '4711', at }, 'Lab')).toEqual([
      'An A28 or other registration for this patient was accepted on 2 Jan 2025 14:10 (header 4711). The receiver may have refused it later.',
    ]);
  });

  it('never says that no A28 exists: only how far back it read, and how the patient may have come', () => {
    const [words] = seenWords({ word: 'none', since: '2024-12-27T09:00:00Z' }, 'Lab');
    expect(words).toBe(
      'No A28 or other registration for this patient was sent to Lab from this production since 27 Dec 2024 09:00, which is as far back as Shutter read. The patient may have come with the go-live bulk load or by another route.',
    );
    expect(words).not.toMatch(/no A28 exists|does not exist/i);
  });

  it('says when it could not be read', () => {
    expect(seenWords({ word: 'not_read' }, 'Lab')).toEqual(['Shutter could not read whether one was sent.']);
    expect(seenWords({ word: 'not_read', why: 'no_message' }, 'Lab')).toEqual([
      'Shutter could not read whether one was sent: the refused message is no longer in the engine.',
    ]);
    expect(seenWords({ word: 'not_read', why: 'queued', event: 'A28', headerId: '4712' }, 'Lab')).toEqual([
      'Shutter could not read whether one was sent: an A28 for this patient is still waiting in the engine (header 4712).',
    ]);
    expect(seenWords({ word: 'not_read', why: 'unread_messages' }, 'Lab')).toEqual([
      "Shutter could not read whether one was sent: a message that went there could not be read in full, and it may be this patient's.",
    ]);
    expect(seenWords({ word: 'not_read', why: 'a reason of a later version' }, 'Lab')).toEqual([
      'Shutter could not read whether one was sent.',
    ]);
  });

  it('names the header of another number, never the number, and leaves the decision to the PAS team', () => {
    expect(seenWords({ word: 'second_number', secondHeaderId: '4650', secondAt: at }, 'Lab')).toEqual([
      'The NHS number in this message was also sent with another hospital number on 2 Jan 2025 14:10 (header 4650). The receiver may have tried to merge the two records by itself and failed because their details differ. Shutter does not merge or correct either. The PAS team decides which record is right.',
    ]);
  });

  it('says when no other number was seen, and when it could not look', () => {
    expect(seenWords({ word: 'second_number', since: '2024-12-27T09:00:00Z' }, 'Lab')).toEqual([
      'Another hospital number under this NHS number was not seen since 27 Dec 2024 09:00, which is as far back as Shutter read.',
    ]);
    expect(seenWords({ word: 'second_number', why: 'no_nhs' }, 'Lab')).toEqual([
      'Shutter could not look for another hospital number: the message has no NHS number.',
    ]);
    expect(seenLabel({ word: 'second_number', since: at })).toBe('no other hospital number seen');
    expect(seenLabel({ word: 'second_number', why: 'no_nhs' })).toBe(
      'another hospital number not looked for',
    );
    expect(seenLabel({ word: 'second_number', secondHeaderId: '4650', secondAt: at })).toBe('');
  });

  it('says both when both were seen, and nothing for a message nobody looked up', () => {
    expect(
      seenWords({ word: 'accepted', headerId: '1', at, secondHeaderId: '4650', secondAt: at }, 'Lab'),
    ).toHaveLength(2);
    expect(seenWords(null, 'Lab')).toEqual([]);
    expect(seenWords({ word: 'a word of a later version' }, 'Lab')).toEqual([]);
  });
});

describe('a sentence that would stand on many messages alike', () => {
  it('is counted, so the list says it once; one with a header of its own is not', () => {
    const none = { word: 'none', since: '2024-12-27T09:00:00Z' };
    const failed = { word: 'failed', headerId: '4711', at: '2025-01-02T14:10:00Z' };
    const shared = sharedSeen(
      [
        sampleMessage(1, { seen: none }),
        sampleMessage(2, { seen: none }),
        sampleMessage(3, { seen: failed }),
        sampleMessage(4, { seen: failed }),
        sampleMessage(5, { seen: { word: 'not_read' } }),
        sampleMessage(6),
      ],
      'Lab',
    );
    expect([...shared]).toEqual([[seenWords(none, 'Lab')[0], 2]]);
  });
});

describe('a message’s state', () => {
  it('needs a person only while it is open', () => {
    expect(memberStatus(sampleMessage(1))).toMatchObject({ tone: 'attention', label: 'Open' });
    for (const [state, label] of [
      ['answered_late', 'Answered late'],
      ['refused_later', 'Refused later'],
      ['handled_by_hand', 'Typed in by hand'],
      ['closed', 'Closed'],
    ])
      expect(memberStatus(sampleMessage(1, { state }))).toMatchObject({ tone: 'neutral', label });
  });

  it('names the person who settled it, or the server’s own words when nobody did', () => {
    expect(settledBy(sampleMessage(1, { by: 'A. Smith' }))).toBe('by A. Smith');
    expect(settledBy(sampleMessage(1, { by: 'the case closed' }))).toBe('the case closed');
    expect(settledBy(sampleMessage(1, { by: 'a later try' }))).toBe('by a later try');
    expect(settledBy(sampleMessage(1, { by: 'Group Watch' }))).toBe(''); // the receiver answered late
    expect(settledBy(sampleMessage(1))).toBe('');
  });
});

describe('after closing cases', () => {
  it('says how many were asked for and how many are left, and what those wait for', () => {
    expect(closingLine({ asked: 200, left: 0 })).toBe(
      '200 cases are being closed as handled by hand. None is left.',
    );
    expect(closingLine({ asked: 1, left: 1 })).toBe(
      '1 case is being closed as handled by hand. 1 is left: one that waits for an approval or is still moving is never closed from here.',
    );
    expect(closingLine({ asked: 200, left: 37 })).toBe(
      '200 cases are being closed as handled by hand. 37 are left: close again for the next ones. One that waits for an approval or is still moving is never closed from here.',
    );
    expect(closingLine({ asked: 0, left: 2 })).toBe(
      'No case could be closed now. 2 are left: one that waits for an approval or is still moving is never closed from here.',
    );
  });
});

describe('a refused act, in words', () => {
  it('says that the group moved on and was read again', () => {
    expect(actRefusal(refusal(409, 'version_changed'))).toBe(
      'Nothing was changed. The group moved on since you read it. It has been read again: check what it shows now, then try again.',
    );
  });

  it('keeps the server’s words for the rest, and never calls a lost answer a refusal', () => {
    expect(actRefusal(refusal(409, 'wrong_state', 'Group 7 is closed'))).toBe(
      'Nothing was changed. Group 7 is closed.',
    );
    expect(actRefusal(refusal(409, 'not_offered', 'Recorded already by A. Smith on 3 Jan'))).toBe(
      'Nothing was changed. Recorded already by A. Smith on 3 Jan.',
    );
    expect(actRefusal(new ApiError({ status: 0, method: 'POST', path: '/x', body: 'offline' }))).toMatch(
      /^No answer came back .*can't tell whether it was recorded/,
    );
  });
});

describe('times and limits in plain words', () => {
  it('gives a wait the way a person says it', () => {
    expect(limitWords(30)).toBe('30 minutes');
    expect(limitWords(240)).toBe('240 minutes (4 hours)');
    expect(limitWords(228)).toBe('228 minutes (3 h 48 min)');
    expect(limitWords(2880)).toBe('2,880 minutes (2 days)');
  });

  it('says how long answers took, or that nothing was measured', () => {
    expect(answerTimes({ p50Seconds: 95, p95Seconds: 2400, p99Seconds: 6840, maxSeconds: 15_120 })).toBe(
      'half within 1 min 35 s, 95% within 40 min, 99% within 1 h 54 min, longest 4 h 12 min',
    );
    expect(answerTimes({ p50Seconds: null, p95Seconds: null, p99Seconds: null, maxSeconds: null })).toBe(
      'not measured yet',
    );
    expect(answerTimes({ p50Seconds: 0, p95Seconds: null, p99Seconds: null, maxSeconds: 3 })).toBe(
      'half within 0 s, longest 3 s',
    );
  });
});

describe('what the week’s figures leave out', () => {
  it('is said in one sentence, with a noun whichever comes first', () => {
    const none = { unmatched: 0, ambiguous: 0, gone: 0, unreadable: 0 };
    expect(looseAnswers(none)).toBe('');
    expect(looseAnswers({ unmatched: null, ambiguous: null, gone: null, unreadable: null })).toBe('');
    expect(looseAnswers({ ...none, unmatched: 12, ambiguous: 2, unreadable: 1 })).toBe(
      '12 answers named no message Shutter knows, 2 fitted more than one message and 1 could not be read.',
    );
    expect(looseAnswers({ ...none, ambiguous: 1 })).toBe('1 answer fitted more than one message.');
  });

  it('counts a message the site deleted as neither answered nor unanswered', () => {
    expect(looseAnswers({ unmatched: 0, ambiguous: 0, gone: 3, unreadable: 0 })).toBe(
      '3 messages were deleted by the site before an answer was read, so not counted as unanswered.',
    );
  });
});

describe('what the server’s sentences said already', () => {
  it('is not said twice', () => {
    expect(said(['Call the lab on 1234.', 'Two.'], 'the lab on 1234')).toBe(true);
    expect(said(['One.'], 'the lab')).toBe(false);
    expect(said(['One.'], '')).toBe(false);
    expect(said(['One.'], null)).toBe(false);
  });
});
