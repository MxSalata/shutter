import type { SeenRegistration } from '@/api/types';
import { answerLost, describeError, isApiError } from '@/lib/errors';
import { formatDay, formatInt, formatZonedTime, plural } from '@/lib/format';
import type { Status } from '@/lib/tone';
import type {
  AnswerType,
  Closing,
  GroupActAnswer,
  GroupMessage,
  MessageGroup,
  ReceiverAnswers,
} from './types';

/*
 * The words of the groups and the answers (CONTRACTS 21) that the page adds to the server's own sentences. What a message
 * carried never reaches them: names and labels come from the site profile, the rest are counts, header ids and times.
 */

/** How the server signs a group that closed because nothing in it was open any more. */
const BY_ITSELF = 'Group Watch';

/** How the server signs a message that settled with its case: a sentence of its own, not a person. */
const WITH_ITS_CASE = ['the case closed', 'a case opened'];

/** "2 Jan 14:10": a moment inside a sentence, in the feed's zone, which the page names once in its header. */
export function moment(iso: string | null | undefined): string {
  const time = formatZonedTime(iso, false).slice(0, 5);
  return time ? `${formatDay(iso)} ${time}` : '';
}

/** Text that starts lower case after a colon, unless it opens with a name or a code (two capitals, a digit). */
const afterColon = (t: string) => (/^[A-Z][a-z]/.test(t) ? `${t[0].toLowerCase()}${t.slice(1)}` : t);

/** The server's own sentence with its full stop, which some come without. */
export const fullStop = (t: string) => (/[.!?…]$/.test(t) ? t : `${t}.`);

const KIND_LABEL: Record<string, string> = {
  cause: 'One cause',
  no_answer: 'Not answered',
  no_case: 'No case',
};

/** The group's badge: what kind of problem it is while it is open. A refusal no rule names is not called one cause. */
export function kindStatus(g: Pick<MessageGroup, 'kind' | 'state' | 'ruleId' | 'cause'>): Status {
  if (g.state === 'closed') return { tone: 'neutral', label: 'Closed' };
  const unnamed = g.kind === 'cause' && !g.ruleId && !g.cause;
  return { tone: 'attention', label: unnamed ? 'Cause not recognised' : (KIND_LABEL[g.kind] ?? g.kind) };
}

const CODE_LENGTH = 40;

/** A receiver's refusal code, cut at 40 characters: it is the receiver's text and may be anything. */
export function cutCode(code: string | null | undefined): string {
  if (!code) return '';
  return code.length > CODE_LENGTH ? `${code.slice(0, CODE_LENGTH)}…` : code;
}

/** When a group was closed, by whom and why: "on 3 Jan by A. Smith: table fixed", or "by itself". */
function closedWords(c: {
  closedAt?: string | null;
  closedBy?: string | null;
  reason?: string | null;
}): string {
  const itself = c.closedBy === BY_ITSELF;
  const who = itself ? 'by itself' : c.closedBy ? `by ${c.closedBy}` : '';
  const when = c.closedAt ? `on ${formatDay(c.closedAt)}` : '';
  const why = c.reason ? `: ${itself ? afterColon(c.reason) : c.reason}` : '';
  return `${[when, who].filter(Boolean).join(' ')}${why}`;
}

/** The last closed group of the same problem, in one line; empty when there was none. */
export function previousLine(g: Pick<MessageGroup, 'kind' | 'previous'>): string {
  if (!g.previous) return '';
  const what = g.kind === 'cause' ? 'The same cause' : 'The same problem';
  return `${what} was closed ${closedWords(g.previous) || 'before'}`;
}

/** How this group was closed. */
export const closedLine = (g: Pick<MessageGroup, 'closedAt' | 'closedBy' | 'reason'>) =>
  `Closed ${closedWords(g)}`.trim();

/** Whether one of the server's sentences already says this, so the card doesn't say it twice. */
export const said = (words: string[], text: string | null | undefined): boolean =>
  !!text && words.some((w) => w.includes(text));

/** The messages of the group: those with a row, and those only counted. */
export const totalOf = (g: Pick<MessageGroup, 'listed' | 'overflow'>) => g.listed + g.overflow;

export function messagesLabel(g: Pick<MessageGroup, 'listed' | 'overflow'>): string {
  return g.overflow > 0
    ? `The messages (${formatInt(g.listed)} of ${formatInt(totalOf(g))} are listed)`
    : `The messages (${formatInt(g.listed)})`;
}

const SEEN_LABEL: Record<string, string> = {
  none: 'no registration seen',
  not_read: 'registrations not read',
};

/** The short form of what stands on many messages alike; the sentence itself is then said once, above them. */
export const seenLabel = (seen: SeenRegistration | null | undefined) =>
  seen?.word === 'second_number' && !seen.secondHeaderId
    ? seen.since
      ? 'no other hospital number seen'
      : 'another hospital number not looked for'
    : (SEEN_LABEL[seen?.word ?? ''] ?? '');

const header = (id: string | null | undefined) => (id ? ` (header ${id})` : '');

/** The events that make a patient where there was none. */
const MAKES = ['A28', 'A01', 'A04', 'A05'];

/** Why it could not be told (CONTRACTS 21.5), as the end of a sentence. */
const WHY: Record<string, string> = {
  no_message: 'the refused message is no longer in the engine',
  no_identifier: 'the message names no patient number with its authority',
  several_patients: 'the message holds more than one patient',
  empty: 'no message went to the items that carry its registrations, as far back as Shutter read',
  no_items: "the receiver's own item carries no registrations, and the site has named no other",
  no_nhs: 'the message has no NHS number',
  no_hospital_number: 'the message has no hospital number with its authority',
  unread_numbers: 'the message holds more numbers of its patient than Shutter reads',
  unread_messages: "a message that went there could not be read in full, and it may be this patient's",
};

function because(seen: SeenRegistration): string {
  if (seen.why === 'queued')
    return `: ${seen.event ? `an ${seen.event}` : 'a registration'} for this patient is still waiting in the engine${header(seen.headerId)}`;
  const why = WHY[seen.why ?? ''];
  return why ? `: ${why}` : '';
}

/**
 * What was seen of the patient's registrations (design 5.3 and 5.4), as sentences. It never says that no A28 exists: only
 * what this production sent, and how far back Shutter read.
 */
export function seenWords(seen: SeenRegistration | null | undefined, receiver: string): string[] {
  if (!seen) return [];
  const words: string[] = [];
  const on = seen.at ? ` on ${moment(seen.at)}` : '';
  const registration = seen.event ? `An ${seen.event}` : 'An A28 or other registration';
  if (seen.word === 'failed')
    words.push(
      `${registration} for this patient failed${on}${header(seen.headerId)}, ${seen.after ? 'after' : 'before'} this message. ${
        !seen.event || MAKES.includes(seen.event)
          ? 'Without it the patient does not exist there.'
          : 'The patient may not exist there.'
      }`,
    );
  if (seen.word === 'accepted')
    words.push(
      `${registration} for this patient was accepted${on}${header(seen.headerId)}${seen.after ? ', after this message' : ''}. The receiver may have refused it later.`,
    );
  if (seen.word === 'none')
    words.push(
      `No A28 or other registration for this patient was sent to ${receiver} from this production${
        seen.since ? ` since ${moment(seen.since)}, which is as far back as Shutter read` : ''
      }. The patient may have come with the go-live bulk load or by another route.`,
    );
  if (seen.word === 'not_read') words.push(`Shutter could not read whether one was sent${because(seen)}.`);
  if (seen.secondHeaderId)
    words.push(
      `The NHS number in this message was also sent with another hospital number${
        seen.secondAt ? ` on ${moment(seen.secondAt)}` : ''
      } (header ${seen.secondHeaderId}). The receiver may have tried to merge the two records by itself and failed because their details differ. Shutter does not merge or correct either. The PAS team decides which record is right.`,
    );
  else if (seen.word === 'second_number')
    words.push(
      seen.since
        ? `Another hospital number under this NHS number was not seen since ${moment(seen.since)}, which is as far back as Shutter read.`
        : `Shutter could not look for another hospital number${because(seen)}.`,
    );
  return words;
}

/** The sentences that would stand on more than one message alike, with how many: they are said once, above the list. */
export function sharedSeen(messages: GroupMessage[], receiver: string): Map<string, number> {
  const counts = new Map<string, number>();
  for (const m of messages)
    if (seenLabel(m.seen))
      for (const text of seenWords(m.seen, receiver)) counts.set(text, (counts.get(text) ?? 0) + 1);
  return new Map([...counts].filter(([, n]) => n > 1));
}

const MEMBER_LABEL: Record<string, string> = {
  open: 'Open',
  answered_late: 'Answered late',
  refused_later: 'Refused later',
  handled_by_hand: 'Typed in by hand',
  closed: 'Closed',
};

export const memberStatus = (m: Pick<GroupMessage, 'state'>): Status => ({
  tone: m.state === 'open' ? 'attention' : 'neutral',
  label: MEMBER_LABEL[m.state] ?? m.state.replace(/_/g, ' '),
});

/** Who or what settled a message: "by A. Smith", or the server's own words; nothing when the receiver's answer did. */
export const settledBy = (m: Pick<GroupMessage, 'by'>) =>
  !m.by || m.by === BY_ITSELF ? '' : WITH_ITS_CASE.includes(m.by) ? m.by : `by ${m.by}`;

const EVENT_LABEL: Record<string, string> = {
  handled_by_hand: 'a message typed in by hand',
  close_cases: 'its cases closed',
  closed: 'the group closed',
};

/** One thing done with the group, after its time and its person: what, then the server's detail in its own words. */
export function eventWords(e: { kind: string; detail?: string }): string {
  const what = EVENT_LABEL[e.kind] ?? e.kind.replace(/_/g, ' ');
  return e.detail ? `${what}. ${e.detail}` : what;
}

const HELD = 'waits for an approval or is still moving';

/** What a `close_cases` did: the cases are closed by the workflow a moment later, so they are being closed, not closed. */
export function closingLine({ asked, left }: Closing): string {
  const done =
    asked > 0
      ? `${plural(asked, 'case')} ${asked === 1 ? 'is' : 'are'} being closed as handled by hand.`
      : 'No case could be closed now.';
  if (left <= 0) return asked > 0 ? `${done} None is left.` : done;
  const rest = `${formatInt(left)} ${left === 1 ? 'is' : 'are'} left`;
  return left > 1 && asked > 0
    ? `${done} ${rest}: close again for the next ones. One that ${HELD} is never closed from here.`
    : `${done} ${rest}: one that ${HELD} is never closed from here.`;
}

/** The sentence every record of a message typed in by hand carries (design 3.4). */
export const STILL_RESENDABLE =
  'Shutter will not send this message. Somebody can still resend it from the Message Viewer: tell the integration team.';

const NEXT_ONE: Record<string, string> = {
  cause: 'The next refusal with this cause opens a new group',
  no_answer: 'The next message with no answer in time opens a new group',
  no_case: 'The next failure with no case opens a new group',
};

/** Everything an act's button, dialog and message say, so an act keeps one name from its button to its end. */
export interface ActWords {
  button: string;
  title: string;
  consequence: string;
  more: string;
  field: string;
  hint: string;
  go: string;
  /** What is said once it went through, on a card that may be gone by then; null where the card itself says it. */
  done: ((answer: GroupActAnswer) => Said) | null;
}

export interface Said {
  title: string;
  message: string;
  /** What did not follow, for a person to do: said where the act was asked, and until it is closed. */
  left?: { heading: string; lines: string[] };
}

export function closeWords(g: MessageGroup): ActWords {
  const open = totalOf({ listed: g.openCount, overflow: g.overflow });
  return {
    button: 'Close the group',
    title: 'Close the group',
    consequence: `The group leaves this page${
      open > 0 ? ` with its ${plural(open, 'open message')}` : ''
    }. Nothing is sent, and no case is closed.`,
    more: `${NEXT_ONE[g.kind] ?? 'The next message with this problem opens a new group'}, which names this one.`,
    field: 'Why it is closed',
    hint: 'Recorded on the group under your name, and shown on the next one',
    go: 'Close the group',
    done: () => ({
      title: 'Group closed',
      message: `${g.receiver}: nothing was sent, and no case was closed.`,
    }),
  };
}

export function closeCasesWords(g: MessageGroup): ActWords {
  return {
    button: 'Close its cases',
    title: 'Close its cases',
    consequence:
      "The group's open cases are closed as handled by hand, up to 200 at a time. Nothing is sent.",
    more: `Choose this once ${g.receiver} holds the data. A case that ${HELD} is left as it is.`,
    field: 'What was done',
    hint: 'Recorded on the group and on each case under your name',
    go: 'Close its cases',
    done: null,
  };
}

export const controlOf = (m: Pick<GroupMessage, 'controlId' | 'headerId'>) =>
  m.controlId ? `control id ${m.controlId}` : `header ${m.headerId}`;

const capital = (t: string) => `${t[0].toUpperCase()}${t.slice(1)}`;

export function typedInWords(m: GroupMessage): ActWords {
  return {
    button: 'Typed in by hand',
    title: 'Typed in by hand',
    consequence: STILL_RESENDABLE,
    more: `Choose this once the receiving system shows the data of ${controlOf(m)} (header ${m.headerId}).${
      m.caseId ? ` Case ${m.caseId} is then closed as handled by hand.` : ''
    } It can't be undone here.`,
    field: 'What was checked, and with whom',
    hint: 'Recorded on the group and the message under your name',
    go: 'Record it',
    // The record stands whatever failed after it (a case that waits for an approval, say), so both are said
    done: ({ notDone }) => ({
      title: `${capital(controlOf(m))}: typed in by hand`,
      message: 'Recorded. Shutter will not send it.',
      ...(notDone?.length
        ? {
            left: {
              heading: 'Recorded, with something left to do',
              lines: [`Shutter will not send ${controlOf(m)}.`, ...notDone.map(fullStop)],
            },
          }
        : {}),
    }),
  };
}

/** Why an act was not taken, in words. An answer that never came is no refusal, and says so. */
export function actRefusal(e: unknown): string {
  if (answerLost(e))
    return `No answer came back (${describeError(e)}), so this page can't tell whether it was recorded. Close this and look at the group once it is read again: it shows what was recorded.`;
  if (!isApiError(e)) return 'Nothing was changed. The server could not be reached.';
  if (e.code === 'version_changed')
    return 'Nothing was changed. The group moved on since you read it. It has been read again: check what it shows now, then try again.';
  return `Nothing was changed. ${fullStop(e.detail || describeError(e))}`;
}

// ---- the answers ----

/** A length of time as a person says it: "40 min", "3 h 48 min", "2 days". The smaller part goes when it is nothing. */
function spell(seconds: number): string {
  const s = Math.max(0, Math.round(seconds));
  const two = (big: number, unit: string, small: number, smaller: string) =>
    small ? `${big} ${unit} ${small} ${smaller}` : `${big} ${unit}`;
  if (s < 60) return `${s} s`;
  if (s < 3600) return two(Math.floor(s / 60), 'min', s % 60, 's');
  if (s < 86_400) return two(Math.floor(s / 3600), 'h', Math.round((s % 3600) / 60) % 60, 'min');
  const days = Math.floor(s / 86_400);
  return two(days, days === 1 ? 'day' : 'days', Math.floor((s % 86_400) / 3600), 'h');
}

/** A limit as the profile holds it, in minutes, with the hours or days a person thinks in: "240 minutes (4 hours)". */
export function limitWords(minutes: number): string {
  const said = plural(minutes, 'minute');
  if (minutes < 60) return said;
  if (minutes % 1440 === 0) return `${said} (${plural(minutes / 1440, 'day')})`;
  if (minutes % 60 === 0 && minutes < 1440) return `${said} (${plural(minutes / 60, 'hour')})`;
  return `${said} (${spell(minutes * 60)})`;
}

/** How long a type's answers took: what is known of it, or that nothing was measured. */
export function answerTimes(
  t: Pick<AnswerType, 'p50Seconds' | 'p95Seconds' | 'p99Seconds' | 'maxSeconds'>,
): string {
  const known: [number | null, string][] = [
    [t.p50Seconds, 'half within'],
    [t.p95Seconds, '95% within'],
    [t.p99Seconds, '99% within'],
    [t.maxSeconds, 'longest'],
  ];
  const parts = known.filter(([n]) => typeof n === 'number').map(([n, what]) => `${what} ${spell(n!)}`);
  return parts.length ? parts.join(', ') : 'not measured yet';
}

/** A count that may never have been taken: null is not nought. */
export const countOf = (n: number | null | undefined) => (typeof n === 'number' ? formatInt(n) : 'none yet');

const ANSWERS_STATUS: Record<string, Status> = {
  measuring: { tone: 'info', label: 'Measuring' },
  judging: { tone: 'info', label: 'Waiting for answers' },
  cant_judge: { tone: 'attention', label: "Can't judge" },
  catching_up: { tone: 'info', label: 'Catching up' },
};

export const answersStatus = (a: Pick<ReceiverAnswers, 'state'>): Status =>
  ANSWERS_STATUS[a.state] ?? { tone: 'neutral', label: a.state.replace(/_/g, ' ') };

/** What Shutter does with this receiver's answers now. */
export function answersLine(a: ReceiverAnswers): string {
  const feed = a.feed ? ` in ${a.feed}` : '';
  switch (a.state) {
    case 'measuring':
      return `Shutter reads the answers${feed} and measures how long they take. It judges nothing.`;
    case 'judging':
      return a.limitMinutes
        ? `A message with no answer after ${limitWords(a.limitMinutes)} goes into a group.`
        : 'A message with no answer in time goes into a group.';
    case 'catching_up':
      return 'Shutter is reading what was sent and answered before now. Nothing is judged until it has.';
    case 'cant_judge':
      return `${a.why ? `${a.why}. ` : ''}Nothing is judged until this is mended.`;
    default:
      return '';
  }
}

/** What the week's figures leave out: answers that could not be put to one message, and messages the site deleted. */
export function looseAnswers(
  a: Pick<ReceiverAnswers, 'unmatched' | 'ambiguous' | 'gone' | 'unreadable'>,
): string {
  const loose = (
    [
      [a.unmatched, 'named no message Shutter knows'],
      [a.ambiguous, 'fitted more than one message'],
      [a.unreadable, 'could not be read'],
    ] as [number | null, string][]
  )
    .filter(([n]) => (n ?? 0) > 0)
    .map(([n, what], i) => `${i === 0 ? plural(n!, 'answer') : formatInt(n)} ${what}`);
  const list = loose.length > 1 ? `${loose.slice(0, -1).join(', ')} and ${loose.at(-1)}` : (loose[0] ?? '');
  const gone =
    (a.gone ?? 0) > 0
      ? `${plural(a.gone!, 'message')} ${a.gone === 1 ? 'was' : 'were'} deleted by the site before an answer was read, so not counted as unanswered.`
      : '';
  return [list ? `${list}.` : '', gone].filter(Boolean).join(' ');
}

/** Whether the receiver answers twice on one connection, where only the first answer can be read (design 4.1, shape C). */
export function secondAnswersLine(a: Pick<ReceiverAnswers, 'secondAnswers'>): string {
  const s = a.secondAnswers;
  if (s && (s.count ?? 0) > 0)
    return `This receiver sends a second answer that the engine throws away. Shutter cannot read it. ${formatInt(s.count)} so far${
      s.lastAt ? `, the last on ${moment(s.lastAt)}` : ''
    }.`;
  // Null: nothing has looked yet, which is no answer either way
  if (s?.canTell === false)
    return "Shutter can't tell whether this receiver sends a second answer on the connection.";
  return '';
}
