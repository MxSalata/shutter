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
  seen?: Record<string, unknown> | null;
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
