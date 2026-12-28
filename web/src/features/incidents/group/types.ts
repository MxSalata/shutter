/** The groups as the routes give them (CONTRACTS 21.4): messages that share a problem. Null where nothing has filled a field. */

export type GroupKind = 'cause' | 'no_answer' | 'no_case';

export interface MessageGroup {
  id: string;
  kind: GroupKind | string;
  state: 'open' | 'closed' | string;
  /** An act names the version it read. */
  version: number;
  receiver: string;
  namespace?: string | null;
  item?: string | null;
  /** The cause word of the site's rule, its id and the site's own label; null when no rule matched. */
  cause?: string | null;
  ruleId?: string | null;
  label?: string | null;
  openCount: number;
  /** The messages with a row, open or not, and those counted with none. */
  listed: number;
  overflow: number;
  codes: { code: string | null; count: number }[];
  firstAt?: string | null;
  lastAt?: string | null;
  openedAt?: string | null;
  call?: string | null;
  runbook?: string | null;
  closedBy?: string | null;
  closedAt?: string | null;
  reason?: string | null;
  previous?: {
    id: string;
    closedAt?: string | null;
    closedBy?: string | null;
    reason?: string | null;
  } | null;
  /** The card's sentences, in order: the server composes them. */
  words: string[];
  acts: string[];
}

/**
 * What Group Watch saw of the patient's registrations at this receiver (CONTRACTS 21.1, `Note`): a word, header ids and
 * times, never an identifier. A word this page does not know says nothing.
 */
export interface SeenRegistration {
  word?: 'failed' | 'accepted' | 'none' | 'not_read' | 'second_number' | string | null;
  headerId?: string | null;
  at?: string | null;
  /** How far back it read. */
  since?: string | null;
  /** A message with the same NHS number and another hospital number. */
  secondHeaderId?: string | null;
  secondAt?: string | null;
}

export interface GroupMessage {
  namespace: string;
  headerId: string;
  controlId?: string | null;
  caseId?: string | null;
  at?: string | null;
  code?: string | null;
  /** open, answered_late, refused_later, handled_by_hand or closed. */
  state: string;
  by?: string | null;
  stateAt?: string | null;
  seen?: SeenRegistration | null;
  acts: string[];
}

export interface MessageGroupDetail extends MessageGroup {
  members: { page: number; pageSize: number; total: number; items: GroupMessage[] };
  events: { at: string; kind: string; detail?: string; by?: string }[];
}

/** One part of Group Watch: whether the site turned it on, whether this release acts on it, and how its last poll went. */
export interface GroupPart {
  name: 'notices' | 'causes' | 'settle' | 'answers' | 'census' | string;
  on: boolean;
  inBuild: boolean;
  lastAt?: string | null;
  lastOkAt?: string | null;
  error?: string | null;
}

export interface MessageGroupList {
  items: MessageGroup[];
  parts: GroupPart[];
}

/** What a `close_cases` did, beside the group it answers: the cases asked to close, and those it left. */
export interface Closing {
  asked: number;
  left: number;
}

export type GroupActAnswer = MessageGroup & { closing?: Closing | null };

/** One message type's answers over the last seven days; null where nothing was measured. */
export interface AnswerType {
  type: string;
  /** Whether the site profile waits for an answer to it. */
  listed: boolean;
  sent: number | null;
  answered: number | null;
  refused: number | null;
  unanswered: number | null;
  p50Seconds: number | null;
  p95Seconds: number | null;
  p99Seconds: number | null;
  maxSeconds: number | null;
  note?: string | null;
}

/** What one receiver's application answered (CONTRACTS 21.6), for a receiver whose `app_ack` is measure or on. */
export interface ReceiverAnswers {
  receiver: string;
  namespace?: string | null;
  item?: string | null;
  /** The item the answers come in by. */
  feed?: string | null;
  mode: 'measure' | 'on' | string;
  limitMinutes: number | null;
  state: 'measuring' | 'judging' | 'cant_judge' | 'catching_up' | string;
  why?: string | null;
  since?: string | null;
  types: AnswerType[];
  /** Answers that named no message Shutter saw sent, fitted several, named one that is gone, or could not be read. */
  unmatched: number | null;
  ambiguous: number | null;
  gone: number | null;
  unreadable: number | null;
  unmatchedHeaders: string[];
  suggestedLimitMinutes: number | null;
  /** The second answers on one connection, which the engine throws away. */
  secondAnswers?: { count: number | null; lastAt?: string | null; canTell: boolean } | null;
}

export interface AnswersView {
  receivers: ReceiverAnswers[];
}
