import type { AppAckSettings, CauseRule, SiteProfile, SiteReceiver } from '@/api/types';
import type { Change } from './profile';

/*
 * The settings behind the groups (CONTRACTS 21.2) on the Site profile page: what a save refuses, in the server's own words
 * and order (Shutter.Util.GroupSettings, and Shutter.Util.FailureCensus.ProfileProblem for the census), which control each
 * refusal belongs to, and what a change says in the review. Everything is off when absent.
 */

/** What a cause may be, as `refusal_causes.rules[].cause` names it, in the words a notice uses (Shutter.Util.Notices). */
export const CAUSE_LABELS: Record<string, string> = {
  unknown_code: 'A code it does not know',
  patient_not_found: 'A patient it does not have',
  demographics_mismatch: 'Patient details that do not match its own',
  merge_failed: 'A merge it could not make',
  duplicate: 'A message it already has',
  character: 'A character it cannot read',
  other: 'Something else',
};

/** What the site's alert process may be told of, as `notices.events` names it. None named means all of them. */
export const NOTICE_LABELS: Record<string, string> = {
  approval_waiting: 'An approval that waits',
  approval_expiring: 'An approval about to expire',
  no_case: 'Failures with no case',
  no_answer: 'Messages with no answer in time',
  cause: 'Refusals with one cause',
  cant_judge: "Answers that can't be judged",
};

const MODES = ['off', 'measure', 'on'];
export const MODE_LABELS: Record<string, string> = {
  off: 'Not read',
  measure: 'Measured: how long they take, judging nothing',
  on: 'Waited for: a message with none in time joins a group',
};

/** The profile's own values where a setting is absent, as the server's readers fill them in. */
export const EXPIRING_HOURS = 4;
export const CENSUS_WINDOW = 24;

export const answersMode = (r: SiteReceiver) => r.app_ack?.mode ?? 'off';

/** Why a receiver's later answers can't be asked for: its connection brings them already, or nothing names its item. */
export const answersRefused = (r: SiteReceiver): 'connection' | 'watch' | '' =>
  r.ack_level === 'application' ? 'connection' : r.watch ? '' : 'watch';

/** Names typed as a list, read at commas alone: an item's name often holds spaces ("ADT to Lab"). */
export const parseNames = (text: string) =>
  text
    .split(/[,\n]+/)
    .map((s) => s.trim())
    .filter(Boolean);

export const noticeEvents = (p: SiteProfile) => p.notices?.events ?? Object.keys(NOTICE_LABELS);

/** "Lab, Imaging and Pharmacy". */
export const joinNames = (names: string[]) =>
  names.length < 2 ? (names[0] ?? '') : `${names.slice(0, -1).join(', ')} and ${names.at(-1)}`;

const plain = (x: unknown): x is Record<string, unknown> =>
  typeof x === 'object' && x !== null && !Array.isArray(x);
const words = (x: unknown): x is string => typeof x === 'string' && x !== '';
const whole = (x: unknown, from: number, to: number) =>
  typeof x === 'number' && Number.isInteger(x) && x >= from && x <= to;
const unknownKey = (o: Record<string, unknown>, known: string[]) =>
  Object.keys(o).find((k) => !known.includes(k));

/** What is wrong with app_ack or refusal_causes on one receiver's entry: the port of `ReceiverProblem`. */
export function receiverGroupsProblem(r: Record<string, unknown>, at: string): string {
  return appAckProblem(r, `${at}.app_ack`) || causesProblem(r, `${at}.refusal_causes`);
}

function appAckProblem(r: Record<string, unknown>, at: string): string {
  if (!('app_ack' in r)) return '';
  const a = r.app_ack;
  if (!plain(a)) return `${at}: must be an object`;
  const extra = unknownKey(a, ['mode', 'feed', 'types', 'limit_minutes']);
  if (extra !== undefined) return `${at}.${extra}: unknown setting`;
  if ('mode' in a && !MODES.includes(a.mode as string)) return `${at}.mode: must be off, measure or on`;
  if ('feed' in a && !words(a.feed)) return `${at}.feed: must be the item that receives the answers`;
  const types = a.types;
  if ('types' in a) {
    if (!Array.isArray(types)) return `${at}.types: must be an array of message types, such as ORM^O01`;
    const bad = types.findIndex(
      (t) => typeof t !== 'string' || !/^[A-Z][A-Z0-9]{2}\^[A-Z][A-Z0-9]{2}$/.test(t),
    );
    if (bad >= 0) return `${at}.types[${bad}]: must be a message type and event, such as ORM^O01`;
  }
  if ('limit_minutes' in a && !whole(a.limit_minutes, 5, 10080))
    return `${at}.limit_minutes: must be a whole number from 5 to 10080`;
  // The connection itself carries the application's answer there, so there is no second one to wait for
  if (r.ack_level === 'application') return `${at}: is not for a receiver whose ack_level is application`;
  if (!plain(r.watch)) return `${at}: needs watch, which names the item the messages go to`;
  const mode = 'mode' in a ? (a.mode as string) : 'off';
  if (mode !== 'off' && !('feed' in a)) return `${at}.feed: needed when mode is ${mode}`;
  if (mode === 'on' && !(Array.isArray(types) && types.length)) return `${at}.types: needed when mode is on`;
  if (mode === 'on' && !('limit_minutes' in a))
    return `${at}.limit_minutes: needed when mode is on: take it from what measure showed`;
  return '';
}

/** The most rules a receiver may have, and the most items its ADT may come by. */
export const MAX_RULES = 50;
const MAX_ITEMS = 20;

function causesProblem(r: Record<string, unknown>, at: string): string {
  if (!('refusal_causes' in r)) return '';
  const c = r.refusal_causes;
  if (!plain(c)) return `${at}: must be an object`;
  const extra = unknownKey(c, ['enabled', 'adt_items', 'rules']);
  if (extra !== undefined) return `${at}.${extra}: unknown setting`;
  if ('enabled' in c && typeof c.enabled !== 'boolean') return `${at}.enabled: must be true or false`;
  if ('adt_items' in c) {
    if (!Array.isArray(c.adt_items)) return `${at}.adt_items: must be an array of item names`;
    if (c.adt_items.length > MAX_ITEMS) return `${at}.adt_items: must be ${MAX_ITEMS} items or fewer`;
    const bad = c.adt_items.findIndex((item) => !words(item));
    if (bad >= 0) return `${at}.adt_items[${bad}]: must be an item's name`;
  }
  if (!('rules' in c)) return '';
  if (!Array.isArray(c.rules)) return `${at}.rules: must be an array`;
  if (c.rules.length > MAX_RULES) return `${at}.rules: must be ${MAX_RULES} rules or fewer`;
  const ids = new Set<string>();
  for (const [i, rule] of c.rules.entries()) {
    const problem = ruleProblem(rule, `${at}.rules[${i}]`, ids);
    if (problem) return problem;
  }
  return '';
}

function ruleProblem(rule: unknown, at: string, ids: Set<string>): string {
  if (!plain(rule)) return `${at}: must be an object`;
  for (const [k, v] of Object.entries(rule)) {
    if (!['id', 'cause', 'label', 'code', 'phrase', 'call'].includes(k)) return `${at}.${k}: unknown setting`;
    if (typeof v !== 'string') return `${at}.${k}: must be a string`;
  }
  const text = (k: string) => (rule[k] ?? '') as string;
  if (!/^[A-Za-z0-9-]{1,64}$/.test(text('id')))
    return `${at}.id: must be 1 to 64 letters, digits and hyphens`;
  if (ids.has(text('id'))) return `${at}.id: must be unique`;
  ids.add(text('id'));
  if (!(text('cause') in CAUSE_LABELS))
    return `${at}.cause: must be one of ${Object.keys(CAUSE_LABELS).join(', ')}`;
  const limits: [string, number][] = [
    ['label', 80],
    ['call', 400],
    ['code', 40],
  ];
  for (const [k, most] of limits)
    if (text(k).length > most) return `${at}.${k}: must be ${most} characters or fewer`;
  const phrase = text('phrase').trim();
  if (text('code') === '' && phrase === '') return `${at}: needs a code, a phrase or both`;
  // A short phrase would fit refusals that have nothing to do with it
  if (phrase !== '' && (phrase.length < 6 || phrase.length > 200))
    return `${at}.phrase: must be 6 to 200 characters`;
  return '';
}

/** What is wrong with a profile's notices block: the port of `NoticesProblem`. */
export function noticesProblem(p: Record<string, unknown>): string {
  if (!('notices' in p)) return '';
  const n = p.notices;
  if (!plain(n)) return 'notices: must be an object';
  const extra = unknownKey(n, ['enabled', 'events', 'approval_expiring_hours']);
  if (extra !== undefined) return `notices.${extra}: unknown setting`;
  if ('enabled' in n && typeof n.enabled !== 'boolean') return 'notices.enabled: must be true or false';
  if ('events' in n) {
    if (!Array.isArray(n.events)) return 'notices.events: must be an array';
    const bad = n.events.findIndex((e) => typeof e !== 'string' || !(e in NOTICE_LABELS));
    if (bad >= 0) return `notices.events[${bad}]: must be one of ${Object.keys(NOTICE_LABELS).join(', ')}`;
  }
  if ('approval_expiring_hours' in n && !whole(n.approval_expiring_hours, 1, 168))
    return 'notices.approval_expiring_hours: must be a whole number from 1 to 168';
  return '';
}

const CENSUS_LIMITS: Record<string, [number, number]> = {
  max_window_hours: [1, 744],
  max_headers: [1, 1000000],
  retention_days: [1, 3650],
  settle_seconds: [0, 86400],
  schedule_hours: [0, 24],
};

/** What is wrong with a profile's failure_census block: the port of `FailureCensus.ProfileProblem`. */
export function censusProblem(p: Record<string, unknown>): string {
  if (!('failure_census' in p)) return '';
  const c = p.failure_census;
  if (!plain(c)) return 'failure_census: must be an object';
  for (const [k, v] of Object.entries(c)) {
    if (k === 'enabled' || k === 'routers') {
      if (typeof v !== 'boolean') return `failure_census.${k}: must be true or false`;
      continue;
    }
    const limits = CENSUS_LIMITS[k];
    if (!limits) return `failure_census.${k}: unknown setting`;
    if (!whole(v, ...limits))
      return `failure_census.${k}: must be a whole number from ${limits.join(' to ')}`;
  }
  // A run on a schedule covers the time since the last one, so it can't be longer than one run may be
  const window = (c.max_window_hours as number | undefined) ?? CENSUS_WINDOW;
  if (((c.schedule_hours as number | undefined) ?? 0) > window)
    return `failure_census.schedule_hours: must be no more than max_window_hours (${window})`;
  return '';
}

const RECEIVER = /^receivers\[(\d+)\]\.(app_ack|refusal_causes)(?:\.(\w+))?(?:\[(\d+)\])?(?:\.(\w+))?$/;

/** The control a refusal of these settings belongs to: a whole block's is its switch, a whole cause's is its code. */
export function groupFieldId(path: string): string {
  const m = RECEIVER.exec(path);
  if (m) {
    const [, i, block, key, at, part] = m;
    const stem = `site-receivers-${i}-${block}`;
    if (block === 'app_ack')
      return ['feed', 'types', 'limit_minutes'].includes(key) ? `${stem}-${key}` : `${stem}-mode`;
    if (key === 'adt_items') return `${stem}-adt_items`;
    if (key !== 'rules' || at === undefined) return `${stem}-enabled`;
    // The page gives a cause its id, so what is wrong with one is shown on the words that name the cause
    const field = part === undefined ? 'code' : part === 'id' ? 'label' : part;
    return `${stem}-rules-${at}-${field}`;
  }
  const site = /^(notices|failure_census)(?:\.(\w+))?(?:\[\d+\])?$/.exec(path);
  if (!site) return '';
  const [, block, key = 'enabled'] = site;
  const known =
    block === 'notices'
      ? ['enabled', 'events', 'approval_expiring_hours']
      : ['enabled', 'schedule_hours', 'routers'];
  return known.includes(key) ? `site-${block}-${key}` : '';
}

const PART_WORDS: Record<string, string> = {
  'app_ack.mode': 'its answers',
  'app_ack.feed': 'the item its answers come in by',
  'app_ack.types': 'the message types it answers',
  'app_ack.limit_minutes': 'the minutes it has to answer',
  'refusal_causes.enabled': 'its refusals by cause',
  'refusal_causes.adt_items': 'the items that send it ADT',
  'refusal_causes.rules': 'its causes',
  'rules.id': 'its id',
  'rules.cause': 'what it is',
  'rules.label': 'the words on the card',
  'rules.code': "the receiver's code",
  'rules.phrase': 'the words the refusal starts with',
  'rules.call': 'who to call',
  'notices.enabled': 'on or off',
  'notices.events': 'what they are about',
  'notices.approval_expiring_hours': 'the hours before an approval expires',
  'failure_census.enabled': 'on or off',
  'failure_census.schedule_hours': 'the hours between runs',
  'failure_census.routers': 'what a router refuses',
};

/** Where a refusal is, in the page's words: "Receiver 1, cause 2, the receiver's code"; "" for a path that is not here. */
export function describeGroupPath(path: string): string {
  const m = RECEIVER.exec(path);
  if (m) {
    const [, i, block, key, at, part] = m;
    const where = `Receiver ${Number(i) + 1}`;
    if (key === 'rules' && at !== undefined)
      return `${where}, cause ${Number(at) + 1}${part ? `, ${PART_WORDS[`rules.${part}`] ?? part}` : ''}`;
    const first = block === 'app_ack' ? 'mode' : 'enabled';
    return `${where}, ${PART_WORDS[`${block}.${key ?? first}`] ?? `${block}.${key}`.replace(/_/g, ' ')}`;
  }
  const site = /^(notices|failure_census)(?:\.(\w+))?(?:\[\d+\])?$/.exec(path);
  if (!site) return '';
  const [, block, key] = site;
  const what = block === 'notices' ? 'Notices' : 'The count of failures with no case';
  return key ? `${what}, ${PART_WORDS[`${block}.${key}`] ?? key.replace(/_/g, ' ')}` : what;
}

// ---- what a change says in the review ----

const same = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);
const orNone = (v: unknown) => (v === undefined || v === null || v === '' ? 'not set' : String(v));
const listOf = (v: string[] | undefined) => (v?.length ? v.join(', ') : 'none');

const SHORT_MODE: Record<string, string> = { off: 'not read', measure: 'measured', on: 'waited for' };

/** A cause in the review: its label, else what it is, with what it is told by. */
function causeWords(rule: CauseRule): string {
  const by = [rule.code ? `code ${rule.code}` : '', rule.phrase ? `"${rule.phrase}"` : ''].filter(Boolean);
  return `${rule.label || CAUSE_LABELS[rule.cause] || rule.cause}${by.length ? ` (${by.join(' and ')})` : ''}`;
}

/** What changed in a receiver's answers and causes, key by key, so a switch put back as it was is no change. */
export function receiverGroupChanges(a: SiteReceiver, b: SiteReceiver, name: string): Change[] {
  const out: Change[] = [];
  const add = (path: string, text: string) => out.push({ path, text: `${name}, ${text}` });
  const from: AppAckSettings = a.app_ack ?? {};
  const to: AppAckSettings = b.app_ack ?? {};
  if (answersMode(a) !== answersMode(b)) {
    const say = (mode: string) => SHORT_MODE[mode] ?? mode;
    add('app_ack.mode', `its application's answers: from ${say(answersMode(a))} to ${say(answersMode(b))}`);
  }
  if (!same(from.feed ?? '', to.feed ?? ''))
    add('app_ack.feed', `the item its answers come in by: from ${orNone(from.feed)} to ${orNone(to.feed)}`);
  if (!same(from.types ?? [], to.types ?? []))
    add('app_ack.types', `the message types it answers: ${listOf(to.types)}`);
  if (!same(from.limit_minutes, to.limit_minutes))
    add(
      'app_ack.limit_minutes',
      `the minutes it has to answer: from ${orNone(from.limit_minutes)} to ${orNone(to.limit_minutes)}`,
    );
  const was = a.refusal_causes ?? {};
  const now = b.refusal_causes ?? {};
  if ((was.enabled ?? false) !== (now.enabled ?? false))
    add(
      'refusal_causes.enabled',
      `its refusals grouped by cause: ${now.enabled ? 'yes, from now on' : 'no'}`,
    );
  if (!same(was.adt_items ?? [], now.adt_items ?? []))
    add('refusal_causes.adt_items', `the items that send it ADT: ${listOf(now.adt_items)}`);
  const before = new Map((was.rules ?? []).map((r) => [r.id, r]));
  const after = new Map((now.rules ?? []).map((r) => [r.id, r]));
  for (const [id, rule] of after) {
    const old = before.get(id);
    if (!old) add('refusal_causes.rules', `a cause added: ${causeWords(rule)}`);
    else if (!same(old, rule)) add('refusal_causes.rules', `a cause changed: ${causeWords(rule)}`);
  }
  for (const [id, rule] of before)
    if (!after.has(id)) add('refusal_causes.rules', `a cause removed: ${causeWords(rule)}`);
  const kept = (xs: Map<string, CauseRule>, ys: Map<string, CauseRule>) =>
    [...xs.keys()].filter((id) => ys.has(id));
  if (!same(kept(before, after), kept(after, before)))
    add('refusal_causes.rules', 'its causes are tried in another order: the first that fits is used');
  return out;
}

/** What changed in the notices and the census, key by key. */
export function siteGroupChanges(a: SiteProfile, b: SiteProfile): Change[] {
  const out: Change[] = [];
  const from = a.notices ?? {};
  const to = b.notices ?? {};
  if ((from.enabled ?? false) !== (to.enabled ?? false))
    out.push({
      path: 'notices.enabled',
      text: to.enabled
        ? "Notices to the site's alert process: on, sent with nobody reading them first"
        : "Notices to the site's alert process: off",
    });
  const events = (p: SiteProfile) => [...noticeEvents(p)].sort();
  if (!same(events(a), events(b)))
    out.push({
      path: 'notices.events',
      text: `Notices are about: ${
        noticeEvents(b)
          .map((e) => (NOTICE_LABELS[e] ?? e).toLowerCase())
          .join('; ') || 'nothing'
      }`,
    });
  const hours = (p: SiteProfile) => p.notices?.approval_expiring_hours ?? EXPIRING_HOURS;
  if (hours(a) !== hours(b))
    out.push({
      path: 'notices.approval_expiring_hours',
      text: `Notices, the hours before an approval expires: from ${hours(a)} to ${hours(b)}`,
    });
  const was = a.failure_census ?? {};
  const now = b.failure_census ?? {};
  if ((was.enabled ?? false) !== (now.enabled ?? false))
    out.push({
      path: 'failure_census.enabled',
      text: `The count of failures with no case: ${now.enabled ? 'on' : 'off'}`,
    });
  const every = (n: number | undefined) =>
    n ? `by itself every ${n === 1 ? 'hour' : `${n} hours`}` : 'only when a person runs it';
  if ((was.schedule_hours ?? 0) !== (now.schedule_hours ?? 0))
    out.push({ path: 'failure_census.schedule_hours', text: `The count runs ${every(now.schedule_hours)}` });
  if ((was.routers ?? false) !== (now.routers ?? false))
    out.push({
      path: 'failure_census.routers',
      text: `The count takes in what a router refuses: ${now.routers ? 'yes' : 'no'}`,
    });
  // No question asks for these: they are named so a version that moved one does not read "no changes"
  for (const [k, label] of [
    ['max_window_hours', 'the longest period of one run (hours)'],
    ['max_headers', 'the most headers one run reads'],
    ['retention_days', 'the days its runs are kept'],
    ['settle_seconds', 'the seconds a failure is given to get its case'],
  ] as const)
    if (!same(was[k], now[k]))
      out.push({
        path: `failure_census.${k}`,
        text: `The count, ${label}: from ${orNone(was[k])} to ${orNone(now[k])}`,
      });
  return out;
}
