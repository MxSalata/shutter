import type { UnusedApprovals } from '@/api/hooks';
import type { ChainKind, ReceiverCategory, SiteProfile, SiteReceiver, SiteTeam } from '@/api/types';
import { CATEGORY_TEXT, ORDERS_RESULTS_BRIEF, categoryOf, historyPolicyOf } from '@/lib/categories';
import { plural } from '@/lib/format';
import type { GlossaryKey } from '@/lib/glossary';
import {
  censusProblem,
  describeGroupPath,
  groupFieldId,
  noticesProblem,
  receiverGroupChanges,
  receiverGroupsProblem,
  siteGroupChanges,
} from './groupSettings';
import { DETAIL_LABELS, REMINDER_DEFAULTS } from './reminderPreview';

/**
 * The site profile's questionnaire, without React: labels, the diff the review and the history show, the port of
 * Shutter.Store.SiteProfile.Validate (the mock uses it too, so a profile the demo accepts is one the server accepts),
 * the PUT body and the mapping of the server's error path to a field.
 */

export const TIERS = ['1', '2', '3'] as const;
export const KINDS: ChainKind[] = ['single', 'ordered', 'interleaved'];

export const TIER_LABELS: Record<string, string> = {
  '1': '1, information',
  '2': '2, operations',
  '3': '3, clinical safety',
};

export const TIER_HINTS: Record<string, string> = {
  '1': 'Reporting feeds, a data warehouse',
  '2': 'Bed management, porters, the ward board',
  '3': 'Pharmacy, results, allergies',
};

export const KIND_LABELS: Record<ChainKind, string> = {
  single: 'single failures',
  ordered: 'ordered chains',
  interleaved: 'interleaved chains',
};

/** What an answer does, in words: the legend at the top of the answers, and each question's icon (tooltip and name). */
export const EFFECT_WORDS = {
  acts: 'Changes what Shutter does',
  record: 'Kept on record; nothing reads it yet',
} as const;

/** What happens to a failure a later event has overtaken, in one line, by the receiver's history policy. */
export const OVERTAKEN_LINE = {
  current: 'Overtaken failure: closes, no write.',
  correct: 'Overtaken failure: asks a person to correct by hand.',
} as const;

/** The same line for a FHIR receiver: its gate stops an overtaken failure for a person, whatever the policy. */
export const FHIR_OVERTAKEN_LINE = 'Overtaken failure: stops for a person; nothing is sent.';

/**
 * The category's line for a receiver (or for a category no receiver has), from its history policy. Orders and results
 * has no overtaken failure to speak of: its line is the category's own words in brief, what a case gets and the one
 * resend there is, an outage's.
 */
export const overtakenLine = (category: ReceiverCategory, policy: 'current' | 'correct'): string =>
  category === 'orders_results' ? ORDERS_RESULTS_BRIEF : OVERTAKEN_LINE[policy];

/** The tiers' names, for the release matrix's row heads ("Tier 3: clinical safety"). */
export const TIER_NAMES: Record<string, string> = {
  '1': 'information',
  '2': 'operations',
  '3': 'clinical safety',
};

/**
 * Each chain kind in the words a manager uses, as the glossary defines them from the code's own definitions: the
 * release matrix's column heads and the plain line under each approval select. The kind's own name (`single`,
 * `ordered`, `interleaved`) sits beside the head in Technical.
 */
export const KIND_TERMS = {
  single: 'one-failure',
  ordered: 'in-a-row',
  interleaved: 'with-deliveries-between',
} as const satisfies Record<ChainKind, GlossaryKey>;

/** The choices of an approval select, short enough that the select never cuts its value. */
export const POLICY_LABELS: Record<string, string> = {
  automatic: 'Automatic (written policy)',
  approval: 'One approval',
  per_chain: 'One approval per chain',
  board: 'The board decides',
};

/** Short forms for the summary and the change lists. */
export const POLICY_SHORT: Record<string, string> = {
  automatic: 'automatic',
  approval: 'one approval',
  per_chain: 'an approval per chain',
  board: 'the board',
};

export const APPLIES_LABELS: Record<string, string> = {
  arrival_order: 'in arrival order',
  event_time: 'by event time',
};

export const RESEND_LABELS: Record<string, string> = {
  original: 'its original MSH-7',
  fresh: 'a fresh MSH-7',
};

export const HISTORY_LABELS: Record<string, string> = {
  current: 'keep what is current',
  correct: 'correct history',
};

export const SEED_SOURCE = 'knowledge/site/profile.json';

/** "Saved in Shutter", "Seeded from knowledge/site/profile.json" or the built-in defaults. */
export function describeSource(source: string | undefined): string {
  if (source === 'api') return 'Saved in Shutter';
  if (!source || source === 'defaults') return 'The built-in defaults, never stored';
  const tail = source.split('/').slice(-3).join('/');
  return `Seeded from ${tail.endsWith(SEED_SOURCE) ? SEED_SOURCE : tail}`;
}

/** The shipped answers are in force until someone saves the profile in Shutter. */
export const isShipped = (source: string | undefined) => source !== 'api';

/** The demo's own release policy, kept by a demo install and marked in the profile's source (" (demo)"). */
export const isDemoPolicy = (source: string | undefined) => (source ?? '').includes('(demo)');

/** A team as the form adds it: every required field empty, for the person to fill. */
export function newTeam(): SiteTeam {
  return { id: '', name: '', mailbox: '', cc: [], receivers: [], sources: [] };
}

/** "a@x.nhs.uk, b@x.nhs.uk" as a list, without the empty entries a trailing comma leaves. */
export const parseList = (text: string) =>
  text
    .split(/[,;\s]+/)
    .map((s) => s.trim())
    .filter(Boolean);

/** The feed's zone choices. A fixed offset is the third, with its own value. */
export const ZONE_LABELS: Record<string, string> = {
  'Europe/London': 'UK time (Europe/London)',
  UTC: 'UTC',
};

export function newReceiver(): SiteReceiver {
  return {
    name: '',
    system: '',
    category: 'current_state',
    tier: 2,
    applies: 'arrival_order',
    resend_timestamp: 'original',
    cancels: false,
    merges: false,
  };
}

/** A number as ObjectScript writes it: 0.5 is ".5" and -0.5 is "-.5". */
const canonical = (n: number) => String(n).replace(/^(-?)0\./, '$1.');

/**
 * ObjectScript's (x '= +x) on what %Get hands back: a JSON boolean arrives as 1 or 0, a number passes, and a string
 * passes only when it is the number written canonically ("2", not "2.0", " 2" or "0.5").
 */
function numeric(x: unknown): boolean {
  if (typeof x === 'boolean') return true;
  if (typeof x === 'number') return Number.isFinite(x);
  if (typeof x !== 'string' || x === '') return false;
  const n = Number(x);
  return Number.isFinite(n) && canonical(n) === x;
}

const asNumber = (x: unknown) => (typeof x === 'boolean' ? (x ? 1 : 0) : Number(x));

/** $ISOBJECT: a JSON object or a JSON array. */
const isObject = (x: unknown): x is Record<string, unknown> => typeof x === 'object' && x !== null;

/** %GetIterator over an object or an array: its keys, or its indexes. */
const members = (x: object): [string, unknown][] =>
  Array.isArray(x) ? x.map((v, i): [string, unknown] => [String(i), v]) : Object.entries(x);

const ZONES = ['UTC', 'Europe/London'];
const FIXED_OFFSET = /^[+-](0[0-9]|1[0-4]):[0-5][0-9]$/;
/**
 * The shape of an IANA zone name with a region (Europe/Paris, America/Argentina/Buenos_Aires). The server accepts any
 * zone its Python knows (CONTRACTS 11, v1.30), a list the page does not have, so a name of this shape passes here and
 * the server has the last word: its 400 lands on the field. A one-word name (GMT, Japan) is refused as before.
 */
export const IANA_ZONE = /^[A-Za-z]+(\/[A-Za-z0-9_+-]+)+$/;

// The ports of Shutter.Util.Mail (CONTRACTS 10): the same address passes or fails here as at the server.
// $ZSTRIP's C class: $CHAR(0) to $CHAR(31) and $CHAR(127) to $CHAR(159).
// eslint-disable-next-line no-control-regex
const CONTROL = /[\u0000-\u001f\u007f-\u009f]/;
const DOMAIN = /^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*$/;

/** The port of ControlProblem: "" when the text has no line break or other control character. */
export function controlProblem(text: string): string {
  return CONTROL.test(text) ? 'must not contain line breaks or control characters' : '';
}

/** The port of DomainProblem: "" when the text is a domain name, case ignored and whitespace not stripped. */
function domainProblem(domain: string): string {
  const d = domain.toLowerCase();
  return d !== '' && d.length <= 253 && DOMAIN.test(d)
    ? ''
    : 'must be a domain name such as example.nhs.uk (letters, digits, hyphens and dots)';
}

/** The port of ShapeProblem: "" when the text is one bare address, local@domain. */
function shapeProblem(address: string): string {
  const control = controlProblem(address);
  if (control) return control;
  const parts = address.split('@');
  if (parts.length !== 2) return 'must be one address with one @';
  if (/\s/.test(address) || /[<>,;"()[\]\\]/.test(address))
    return 'must be a bare address, local@domain, with no display name, brackets or spaces';
  if (parts[0] === '' || parts[1] === '') return 'must be an address';
  if (domainProblem(parts[1])) return 'the domain is not a valid domain name';
  return '';
}

/** The port of Domains: each allowed domain trimmed and lowercased, empty entries left out. */
function allowedDomains(domains: unknown[]): string[] {
  return domains
    .filter((d): d is string => typeof d === 'string')
    .map((d) => d.trim().toLowerCase())
    .filter(Boolean);
}

/** The port of AddressProblem: "" when fine, else why the address is refused. No allowed domains allow no address. */
function mailboxProblem(mailbox: string, domains: string[]): string {
  const shape = shapeProblem(mailbox);
  if (shape) return shape;
  if (domains.length === 0)
    return 'no allowed mail domains are set in the site profile (mail.allowed_domains)';
  const domain = mailbox.split('@')[1].toLowerCase();
  return domains.some((d) => domain === d || domain.endsWith(`.${d}`)) ? '' : 'not in the allowed domains';
}

/**
 * The port of AddressesProblem: the first address of a comma-separated list that is not one bare address inside the
 * allowed domains, as "<address>: <why>"; "" when every address is fine. A control character anywhere refuses the list.
 */
export function addressesProblem(list: string, domains: string[] = []): string {
  const control = controlProblem(list);
  if (control) return control;
  const allowed = allowedDomains(domains);
  for (const a of list.split(',').map((x) => x.trim())) {
    if (!a) continue;
    const problem = mailboxProblem(a, allowed);
    if (problem) return `${a}: ${problem}`;
  }
  return '';
}

const isPlainObject = (x: unknown): x is Record<string, unknown> => isObject(x) && !Array.isArray(x);

const isWhole = (x: unknown): x is number => typeof x === 'number' && Number.isInteger(x);

/**
 * The port of ReceiverWatchProblem: what is wrong with the keys of one receiver's entry that describe its outages, or "".
 * Each key is checked only when present, so an entry with none of them validates as it always did.
 */
function receiverWatchProblem(r: Record<string, unknown>, at: string, domains: string[]): string {
  const category = 'category' in r ? r.category : 'current_state';
  if ('watch' in r) {
    const w = r.watch;
    if (!isPlainObject(w)) return `${at}.watch: must be an object`;
    for (const k of Object.keys(w))
      if (!['namespace', 'item'].includes(k)) return `${at}.watch.${k}: unknown setting`;
    for (const f of ['namespace', 'item'])
      if (typeof w[f] !== 'string' || w[f] === '') return `${at}.watch.${f}: required`;
  }
  for (const f of ['runbook', 'call'])
    if (f in r && typeof r[f] !== 'string') return `${at}.${f}: must be a string`;
  if ('approvers' in r) {
    if (!Array.isArray(r.approvers)) return `${at}.approvers: must be an array of names`;
    for (const [j, m] of members(r.approvers))
      if (typeof m !== 'string' || m === '') return `${at}.approvers[${j}]: must be a name`;
  }
  // What a Completed header proves at this receiver is the site's word, on any category.
  if ('ack_level' in r && !['connection', 'commit', 'application'].includes(r.ack_level as string))
    return `${at}.ack_level: must be connection, commit or application`;
  if ('duplicates' in r) {
    const d = r.duplicates;
    if (!isPlainObject(d)) return `${at}.duplicates: must be an object`;
    for (const k of Object.keys(d))
      if (!['behaviour', 'code', 'phrase', 'refers_to'].includes(k))
        return `${at}.duplicates.${k}: unknown setting`;
    if ('behaviour' in d && !['refuses', 'files_twice', 'unknown'].includes(d.behaviour as string))
      return `${at}.duplicates.behaviour: must be refuses, files_twice or unknown`;
    for (const f of ['code', 'phrase'])
      if (f in d && typeof d[f] !== 'string') return `${at}.duplicates.${f}: must be a string`;
    if ('refers_to' in d && !['message', 'order', 'result', 'unknown'].includes(d.refers_to as string))
      return `${at}.duplicates.refers_to: must be message, order, result or unknown`;
    // A refusal is matched by field, so a declared refusal with neither field could never be recognised.
    if (d.behaviour === 'refuses' && !d.code && !d.phrase)
      return `${at}.duplicates.behaviour: refuses needs a code or a phrase`;
  }
  if ('engine_resend' in r) {
    if (typeof r.engine_resend !== 'boolean') return `${at}.engine_resend: must be true or false`;
    if (r.engine_resend) {
      if (category !== 'orders_results' && r.ack_level !== 'application')
        return `${at}.engine_resend: needs ack_level application on a current_state or history_of_record receiver`;
      // The engine sends the stored body as it stands. fresh is the questionnaire's word for a rewritten MSH-7.
      if (['rewritten', 'fresh'].includes(r.resend_timestamp as string))
        return `${at}.engine_resend: refused beside resend_timestamp rewritten, since the stored message goes out unchanged`;
    }
  }
  if ('hold' in r) {
    const h = r.hold;
    if (!isPlainObject(h)) return `${at}.hold: must be an object`;
    if (category === 'orders_results') return `${at}.hold: is for ADT receivers only, not orders_results`;
    for (const k of Object.keys(h)) if (k !== 'minutes') return `${at}.hold.${k}: unknown setting`;
    if ('minutes' in h && (!isWhole(h.minutes) || h.minutes < 1 || h.minutes > 60))
      return `${at}.hold.minutes: must be a whole number from 1 to 60`;
  }
  if ('mail' in r) {
    const mail = r.mail;
    if (!isPlainObject(mail)) return `${at}.mail: must be an object`;
    for (const k of Object.keys(mail))
      if (!['to', 'on'].includes(k)) return `${at}.mail.${k}: unknown setting`;
    if (!Array.isArray(mail.to) || mail.to.length === 0)
      return `${at}.mail.to: must be an array of one or more addresses`;
    for (const [j, m] of members(mail.to)) {
      if (typeof m !== 'string') return `${at}.mail.to[${j}]: must be an address`;
      const problem = mailboxProblem(m, domains);
      if (problem) return `${at}.mail.to[${j}]: ${problem}`;
    }
    if (!Array.isArray(mail.on) || mail.on.length === 0)
      return `${at}.mail.on: must be an array of one or more of open, needs_person and closed`;
    for (const [j, m] of members(mail.on))
      if (!['open', 'needs_person', 'closed'].includes(m as string))
        return `${at}.mail.on[${j}]: must be open, needs_person or closed`;
  }
  for (const f of ['resend_approval_minutes', 'settle_minutes', 'window_minutes'])
    if (f in r && (!isWhole(r[f]) || (r[f] as number) < 1))
      return `${at}.${f}: must be a whole number of 1 or more`;
  return '';
}

/** The port of ReceiverCheck.ManualCheckProblem: one optional line of plain text, a place to look; "" when it passes. */
export function manualCheckProblem(mc: unknown): string {
  if (!isObject(mc) || Array.isArray(mc)) return 'must be an object';
  for (const k of Object.keys(mc)) if (k !== 'runbook') return `${k}: unknown field`;
  if (!('runbook' in mc)) return '';
  const v = mc.runbook;
  if (typeof v !== 'string') return 'runbook: must be text';
  if (v.trim() === '') return 'runbook: must not be blank';
  if (v.length > 300) return 'runbook: at most 300 characters';
  // eslint-disable-next-line no-control-regex
  if (/[\x00-\x1f\x7f]/.test(v)) return 'runbook: one line, with no control characters';
  if (v.includes('<')) return 'runbook: plain text only, no HTML';
  if (/:\/\/|\bwww\.|\bmailto:|\bjavascript:/i.test(v)) return 'runbook: no links';
  if (/\b(password|passwd|pwd|secret|token|api[ _-]?key)\s*[:=]/i.test(v)) return 'runbook: no credentials';
  if (/\d{6}/.test(v)) return 'runbook: no patient examples or identifiers';
  return '';
}

/** The port of SiteProfile.Validate: "" when the profile is valid, else the server's message for the first problem. */
/** The port of Shutter.Util.CaseReminder.ProfileProblem. */
function remindersProblem(r: unknown, domains: string[]): string {
  if (!isObject(r) || Array.isArray(r)) return 'reminders: must be an object';
  const known = [
    'enabled',
    'team_hours',
    'officer_hours',
    'officer_name',
    'officer_address',
    'window_start',
    'window_end',
    'days',
    'patient_detail',
    'sign_in_url',
  ];
  for (const k of Object.keys(r)) if (!known.includes(k)) return `reminders.${k}: unknown setting`;
  if ('enabled' in r && typeof r.enabled !== 'boolean') return 'reminders.enabled: must be true or false';
  for (const k of ['team_hours', 'officer_hours']) {
    const n = r[k];
    if (k in r && (typeof n !== 'number' || !Number.isInteger(n) || n < 1 || n > 720))
      return `reminders.${k}: must be a whole number of hours from 1 to 720`;
  }
  const teamHours = (r.team_hours as number | undefined) ?? REMINDER_DEFAULTS.team_hours;
  const officerHours = (r.officer_hours as number | undefined) ?? REMINDER_DEFAULTS.officer_hours;
  if (officerHours <= teamHours) return 'reminders.officer_hours: must be later than team_hours';
  const time = /^([01][0-9]|2[0-3]):[0-5][0-9]$/;
  const start = r.window_start ?? REMINDER_DEFAULTS.window_start;
  const end = r.window_end ?? REMINDER_DEFAULTS.window_end;
  if (typeof start !== 'string' || !time.test(start))
    return 'reminders.window_start: must be a time such as 08:00';
  if (typeof end !== 'string' || !time.test(end)) return 'reminders.window_end: must be a time such as 08:00';
  if (end <= start) return 'reminders.window_end: must be later than window_start';
  if ('days' in r) {
    if (!Array.isArray(r.days) || r.days.length === 0) return 'reminders.days: must name at least one day';
    for (const [j, d] of r.days.entries())
      if (!['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'].includes(d as string))
        return `reminders.days[${j}]: must be mon, tue, wed, thu, fri, sat or sun`;
  }
  if ('patient_detail' in r && !Object.hasOwn(DETAIL_LABELS, String(r.patient_detail)))
    return 'reminders.patient_detail: must be none, identifiers or identifiers_initial';
  for (const k of ['officer_name', 'officer_address', 'sign_in_url'])
    if (k in r && typeof r[k] !== 'string') return `reminders.${k}: must be text`;
  const name = controlProblem((r.officer_name as string | undefined) ?? '');
  if (name) return `reminders.officer_name: ${name}`;
  if (r.officer_address) {
    const problem = mailboxProblem(r.officer_address as string, domains);
    if (problem) return `reminders.officer_address: ${problem}`;
  }
  // eslint-disable-next-line no-control-regex
  if (r.sign_in_url && !/^https?:\/\/[^\s\u0000-\u001f\u007f-\u009f]+$/.test(r.sign_in_url as string))
    return 'reminders.sign_in_url: must be an address starting http:// or https://, with no spaces';
  return '';
}

/** Whether a key of an object holds a non-empty string. */
const isText = (o: Record<string, unknown>, key: string): boolean =>
  typeof o[key] === 'string' && o[key] !== '';

const FHIR_KEYS = [
  'base',
  'recovery_enabled',
  'encounter_identifier',
  'patient_identifier',
  'marker',
  'location_map',
];
const FHIR_LOCATION = /^Location\/[A-Za-z0-9.-]{1,64}$/;
const FHIR_MIN_WARDS = 2;
const FHIR_MAX_WARDS = 25;

/** An object of the block that holds only the named keys, each a non-empty string: "" or the problem. */
function fhirKeysProblem(f: Record<string, unknown>, name: string, keys: string[]): string {
  const at = `.${name}`;
  const o = f[name];
  if (!isPlainObject(o)) return `${at}.${keys[0]}: required`;
  for (const k of Object.keys(o)) if (!keys.includes(k)) return `${at}.${k}: unknown setting`;
  for (const k of keys) if (!isText(o, k)) return `${at}.${k}: required`;
  return '';
}

/** The location map: 2 to 25 wards, each with its own ward code, its own Location and the Location's identifier. */
function fhirMapProblem(f: Record<string, unknown>): string {
  const whole = `.location_map: must be an array of ${FHIR_MIN_WARDS} to ${FHIR_MAX_WARDS} wards`;
  const map = f.location_map;
  if (!Array.isArray(map) || map.length < FHIR_MIN_WARDS || map.length > FHIR_MAX_WARDS) return whole;
  if (!map.every(isPlainObject)) return whole;
  const wards = new Set<string>();
  const locations = new Set<string>();
  for (const [j, e] of (map as Record<string, unknown>[]).entries()) {
    const at = `.location_map[${j}]`;
    for (const k of Object.keys(e))
      if (!['ward', 'location', 'identifier'].includes(k)) return `${at}.${k}: unknown setting`;
    if (!isText(e, 'ward')) return `${at}.ward: required`;
    if (wards.has(e.ward as string)) return `${at}.ward: must be unique`;
    wards.add(e.ward as string);
    if (!isText(e, 'location')) return `${at}.location: required`;
    if (!FHIR_LOCATION.test(e.location as string)) return `${at}.location: must be Location/{id}`;
    if (locations.has(e.location as string)) return `${at}.location: must be unique`;
    locations.add(e.location as string);
    const problem = fhirKeysProblem(e, 'identifier', ['system', 'value']);
    if (problem) return `${at}${problem}`;
  }
  return '';
}

/**
 * What is wrong with a receiver entry that has a fhir key, the port of Shutter.FHIR.Profile.SettingsProblem: "" or the
 * problem as a suffix starting with a dot, to go after "receivers[index]". One FHIR receiver per install in this version.
 */
export function fhirSettingsProblem(r: Record<string, unknown>, receivers: unknown[], index: number): string {
  const f = r.fhir;
  if (!isPlainObject(f)) return '.fhir: must be an object';
  for (const k of Object.keys(f)) if (!FHIR_KEYS.includes(k)) return `.fhir.${k}: unknown setting`;
  if (typeof f.base !== 'string' || !f.base.startsWith('/'))
    return '.fhir.base: must be a path starting with /';
  // Absent reads false: a site turns recovery on by saying so.
  if ('recovery_enabled' in f && typeof f.recovery_enabled !== 'boolean')
    return '.fhir.recovery_enabled: must be true or false';
  for (const [name, keys] of [
    ['encounter_identifier', ['system']],
    ['patient_identifier', ['system', 'hl7_authority']],
    ['marker', ['system']],
  ] as const) {
    const problem = fhirKeysProblem(f, name, [...keys]);
    if (problem) return `.fhir${problem}`;
  }
  const map = fhirMapProblem(f);
  if (map) return `.fhir${map}`;
  // Beside a fhir block: one read route and one write route, both the FHIR server's own.
  if ('api' in r) return '.fhir: an entry with a fhir block has no api';
  if ('features' in r) return '.fhir: capability is read from the server, so features is refused';
  if (r.engine_resend === true) return '.engine_resend: refused beside fhir, one write route per receiver';
  if ('category' in r && r.category !== 'current_state')
    return '.category: must be current_state beside fhir';
  if (r.strict_answers === false) return '.strict_answers: refused beside fhir';
  if ('documents' in r) return '.documents: refused beside fhir';
  if (r.history_policy === 'correct') return '.history_policy: refused beside fhir';
  for (const earlier of receivers.slice(0, index))
    if (isObject(earlier) && 'fhir' in earlier) return '.fhir: one FHIR receiver per install in this version';
  return '';
}

export function validateProfile(p: unknown): string {
  if (!isObject(p)) return 'the profile must be a JSON object';
  const top = [
    'version',
    'receivers',
    'history_policy',
    'authoritative_source',
    'unconditional_resend',
    'merges',
    'policy',
    'approvers',
    'incident',
    'model_content',
    'teams',
    'mail',
    'feed',
    'further_messages',
    'recovery',
    'notifications',
    'reminders',
    'failure_census',
    'notices',
  ];
  for (const key of Object.keys(p)) if (!top.includes(key)) return `${key}: unknown field`;
  if ('version' in p && (!numeric(p.version) || asNumber(p.version) < 0))
    return 'version: must be a whole number';
  const rcv = p.receivers;
  if (!isObject(rcv) || members(rcv).length === 0) return 'receivers: must be a non-empty array';
  for (const [i, r] of members(rcv)) {
    const at = `receivers[${i}]`;
    if (!isObject(r)) return `${at}: must be an object`;
    if (typeof r.name !== 'string' || r.name === '') return `${at}.name: required`;
    if (!numeric(r.tier) || asNumber(r.tier) < 1 || asNumber(r.tier) > 3)
      return `${at}.tier: must be 1, 2 or 3`;
    // The receiver's category (v1.23) and its own history policy, which the category derives when absent.
    if (
      'category' in r &&
      !['current_state', 'history_of_record', 'orders_results'].includes(r.category as string)
    )
      return `${at}.category: must be current_state, history_of_record or orders_results`;
    if ('history_policy' in r && !['current', 'correct'].includes(r.history_policy as string))
      return `${at}.history_policy: must be current or correct`;
    // A demo receiver's namespace (v1.25): where the scenario runner resets it and sets its faults.
    if ('demo' in r) {
      if (!isObject(r.demo) || Array.isArray(r.demo)) return `${at}.demo: must be an object`;
      if ('namespace' in r.demo && typeof r.demo.namespace !== 'string')
        return `${at}.demo.namespace: must be a string`;
    }
    if ('manual_check' in r) {
      const problem = manualCheckProblem(r.manual_check);
      if (problem) return `${at}.manual_check.${problem}`;
    }
    if ('cancels' in r && typeof r.cancels !== 'boolean') return `${at}.cancels: must be true or false`;
    // A FHIR R4 receiver (DESIGN 2.1): the block's own rules, checked only when the key is present.
    if ('fhir' in r) {
      const list = members(rcv).map(([, v]) => v);
      const problem = fhirSettingsProblem(r, list, list.indexOf(r));
      if (problem) return `${at}${problem}`;
    }
    if ('merges' in r && typeof r.merges !== 'boolean') return `${at}.merges: must be true or false`;
    if ('api' in r) {
      if (!isObject(r.api)) return `${at}.api: must be an object`;
      for (const [k, v] of members(r.api)) {
        if (!['base', 'state', 'receipt', 'capabilities', 'operations'].includes(k))
          return `${at}.api.${k}: unknown path`;
        if (typeof v !== 'string') return `${at}.api.${k}: must be a string`;
      }
      // Without a state path nothing can be read, and without an operations path nothing can be sent.
      if (!r.api.state) return `${at}.api.state: required when api is given`;
      if (!r.api.operations) return `${at}.api.operations: required when api is given`;
    }
    if ('features' in r) {
      if (!isObject(r.features)) return `${at}.features: must be an object`;
      for (const [k, v] of members(r.features)) {
        if (!['conditional_writes', 'receipts', 'history', 'dry_run'].includes(k))
          return `${at}.features.${k}: unknown feature`;
        if (typeof v !== 'boolean') return `${at}.features.${k}: must be true or false`;
      }
    }
  }
  if ('unconditional_resend' in p && !['forbidden', 'allowed'].includes(p.unconditional_resend as string))
    return 'unconditional_resend: must be forbidden or allowed';
  if ('merges' in p && !['forbidden', 'allowed'].includes(p.merges as string))
    return 'merges: must be forbidden or allowed';
  if ('history_policy' in p && typeof p.history_policy !== 'string')
    return 'history_policy: must be a string';
  const pol = p.policy;
  if (!isObject(pol)) return 'policy: must be an object with the tiers 1, 2 and 3';
  for (const [tier, row] of members(pol)) {
    if (!(TIERS as readonly string[]).includes(tier)) return `policy.${tier}: the tiers are 1, 2 and 3`;
    if (!isObject(row)) return `policy.${tier}: must be an object with single, ordered and interleaved`;
    for (const [kind, value] of members(row)) {
      if (!(KINDS as string[]).includes(kind))
        return `policy.${tier}.${kind}: the chain kinds are single, ordered and interleaved`;
      if (!['automatic', 'approval', 'per_chain', 'board'].includes(value as string))
        return `policy.${tier}.${kind}: must be automatic, approval, per_chain or board`;
    }
  }
  // Who approves what; close_needs_approver is the two-person rule for closing a case by hand, off unless the site says
  // so. Every key is named, so a misspelt switch cannot pass as off.
  if ('approvers' in p) {
    if (!isObject(p.approvers) || Array.isArray(p.approvers)) return 'approvers: must be an object';
    for (const [k, v] of members(p.approvers)) {
      if (!['role', 'escalation', 'close_needs_approver'].includes(k))
        return `approvers.${k}: unknown setting`;
      if (k === 'close_needs_approver' && typeof v !== 'boolean')
        return 'approvers.close_needs_approver: must be true or false';
      if (k !== 'close_needs_approver' && typeof v !== 'string') return `approvers.${k}: must be a string`;
    }
  }
  // The count of failures with no case and the notices (CONTRACTS 19 and 21.2).
  const groups = censusProblem(p) || noticesProblem(p);
  if (groups) return groups;
  // Whether Shutter attempts recovery at all, and whether email goes out while it doesn't (CONTRACTS 18).
  if ('recovery' in p) {
    if (!isObject(p.recovery)) return 'recovery: must be an object';
    for (const [k, v] of members(p.recovery)) {
      if (k !== 'mode') return `recovery.${k}: unknown setting`;
      if (v !== 'shadow' && v !== 'enabled') return 'recovery.mode: must be shadow or enabled';
    }
  }
  if ('notifications' in p) {
    if (!isObject(p.notifications)) return 'notifications: must be an object';
    for (const [k, v] of members(p.notifications)) {
      if (k !== 'shadow_delivery') return `notifications.${k}: unknown setting`;
      if (v !== 'disabled' && v !== 'enabled')
        return 'notifications.shadow_delivery: must be disabled or enabled';
    }
  }
  // The feed: the time zone of timestamps that carry no offset, and whether a message whose schema is not loaded is held.
  if ('feed' in p) {
    if (!isObject(p.feed)) return 'feed: must be an object';
    for (const [k, v] of members(p.feed)) {
      if (k === 'prevent_failures') {
        if (typeof v !== 'boolean') return 'feed.prevent_failures: must be true or false';
        continue;
      }
      if (k === 'prove_origin') {
        if (typeof v !== 'boolean') return 'feed.prove_origin: must be true or false';
        continue;
      }
      if (k === 'source_skew_seconds') {
        if (typeof v !== 'number' || !Number.isInteger(v) || v < 0 || v > 3600)
          return 'feed.source_skew_seconds: must be a whole number of seconds from 0 to 3600';
        continue;
      }
      if (k !== 'time_zone') return `feed.${k}: unknown setting`;
      if (typeof v !== 'string' || !(ZONES.includes(v) || FIXED_OFFSET.test(v) || IANA_ZONE.test(v)))
        return 'feed.time_zone: must be UTC, Europe/London, a fixed offset such as +01:00 (up to 14:00), or an IANA zone name this IRIS knows (for example Europe/Paris)';
    }
  }
  // How rigid the check of further messages for the patient is.
  if ('further_messages' in p) {
    const fm = p.further_messages;
    if (!isObject(fm) || Array.isArray(fm)) return 'further_messages: must be an object';
    for (const [k, v] of members(fm)) {
      if (k === 'in_patient_movement') {
        if (v !== 'stop' && v !== 'show') return 'further_messages.in_patient_movement: must be stop or show';
      } else if (k === 'a08_location') {
        if (v !== 'stop' && v !== 'show') return 'further_messages.a08_location: must be stop or show';
      } else if (k === 'admission_not_found') {
        if (v !== 'person' && v !== 'policy')
          return 'further_messages.admission_not_found: must be person or policy';
      } else if (k === 'scan_seconds') {
        if (typeof v !== 'number' || !Number.isInteger(v) || v < 1 || v > 600)
          return 'further_messages.scan_seconds: must be a whole number of seconds from 1 to 600';
      } else return `further_messages.${k}: unknown setting`;
    }
  }
  // What may leave IRIS for a model: free text off unless the site says so, and so is reading what a person types in
  // Set up the site (setup_answers, CONTRACTS 14.7).
  if ('model_content' in p) {
    if (!isObject(p.model_content)) return 'model_content: must be an object';
    for (const [k, v] of members(p.model_content)) {
      if (k !== 'free_text' && k !== 'setup_answers') return `model_content.${k}: unknown setting`;
      if (typeof v !== 'boolean') return `model_content.${k}: must be true or false`;
    }
  }
  // The teams an escalation can go to, and the mail rules: the sender and every mailbox are bare addresses, and a
  // mailbox needs a domain in mail.allowed_domains, so a team while the list is empty or absent is refused.
  let domains: string[] = [];
  if ('mail' in p) {
    if (!isObject(p.mail)) return 'mail: must be an object';
    for (const [k, v] of members(p.mail)) {
      if (!['from', 'allowed_domains'].includes(k)) return `mail.${k}: unknown setting`;
      if (k === 'from') {
        if (typeof v !== 'string') return 'mail.from: must be a string';
        const problem = v === '' ? '' : shapeProblem(v);
        if (problem) return `mail.from: ${problem}`;
      }
      if (k === 'allowed_domains') {
        if (!Array.isArray(v)) return 'mail.allowed_domains: must be an array of domains';
        for (const [j, d] of members(v)) {
          if (typeof d !== 'string' || d === '') return `mail.allowed_domains[${j}]: must be a domain`;
          const problem = domainProblem(d);
          if (problem) return `mail.allowed_domains[${j}]: ${problem}`;
        }
        domains = allowedDomains(v);
      }
    }
  }
  if ('teams' in p) {
    if (!Array.isArray(p.teams)) return 'teams: must be an array';
    const ids: unknown[] = [];
    for (const [i, t] of members(p.teams)) {
      const at = `teams[${i}]`;
      if (!isObject(t)) return `${at}: must be an object`;
      for (const k of Object.keys(t))
        if (!['id', 'name', 'mailbox', 'cc', 'receivers', 'sources'].includes(k))
          return `${at}.${k}: unknown field`;
      for (const f of ['id', 'name', 'mailbox'])
        if (typeof t[f] !== 'string' || t[f] === '') return `${at}.${f}: required`;
      if (ids.includes(t.id)) return `${at}.id: must be unique`;
      ids.push(t.id);
      const problem = mailboxProblem(t.mailbox as string, domains);
      if (problem) return `${at}.mailbox: ${problem}`;
      if ('cc' in t) {
        if (!Array.isArray(t.cc)) return `${at}.cc: must be an array of mailboxes`;
        for (const [j, m] of members(t.cc)) {
          if (typeof m !== 'string') return `${at}.cc[${j}]: must be a mailbox`;
          const ccProblem = mailboxProblem(m, domains);
          if (ccProblem) return `${at}.cc[${j}]: ${ccProblem}`;
        }
      }
      if ('receivers' in t) {
        if (!Array.isArray(t.receivers)) return `${at}.receivers: must be an array of receiver names`;
        for (const [j, m] of members(t.receivers))
          if (typeof m !== 'string' || m === '') return `${at}.receivers[${j}]: must be a receiver name`;
      }
      // The sending applications (MSH-3) whose merges the team decides, such as PAS
      if ('sources' in t) {
        if (!Array.isArray(t.sources)) return `${at}.sources: must be an array of sending applications`;
        for (const [j, m] of members(t.sources))
          if (typeof m !== 'string' || m === '')
            return `${at}.sources[${j}]: must be a sending application (MSH-3)`;
      }
    }
  }
  // What a receiver's outage needs. After the mail rules, because a receiver's mail.to needs their domains.
  for (const [i, r] of members(rcv)) {
    const at = `receivers[${i}]`;
    const entry = r as Record<string, unknown>;
    const problem = receiverWatchProblem(entry, at, domains) || receiverGroupsProblem(entry, at);
    if (problem) return problem;
  }
  if ('reminders' in p) {
    const problem = remindersProblem(p.reminders, domains);
    if (problem) return problem;
  }
  if ('incident' in p) {
    if (!isObject(p.incident)) return 'incident: must be an object';
    for (const [k, n] of members(p.incident)) {
      if (!['threshold', 'window_minutes', 'quiet_seconds', 'max_intake_seconds'].includes(k))
        return `incident.${k}: unknown setting`;
      const zero = k === 'quiet_seconds' || k === 'max_intake_seconds';
      if (!numeric(n) || asNumber(n) < (zero ? 0 : 1))
        return `incident.${k}: must be a whole number${zero ? '' : ' of 1 or more'}`;
    }
  }
  return '';
}

/**
 * What the page checks beyond the server: a receiver's name must be unique (the core takes the first match, so a
 * second one would be silently shadowed) and the incident numbers whole.
 */
export function checkDraft(p: SiteProfile): string {
  const seen = new Set<string>();
  for (const [i, r] of p.receivers.entries()) {
    if (r.name && seen.has(r.name)) return `receivers[${i}].name: another receiver already has this name`;
    seen.add(r.name);
  }
  for (const [k, n] of Object.entries(p.incident ?? {}))
    if (typeof n === 'number' && !Number.isInteger(n)) return `incident.${k}: must be a whole number`;
  return validateProfile(p);
}

/** The body of PUT /site-profile: the whole profile as read and edited, without its inner version, plus expectedVersion. */
export function toPutBody(draft: SiteProfile, version: number): SiteProfile & { expectedVersion: number } {
  const { version: _inner, ...rest } = draft;
  return { ...rest, expectedVersion: version };
}

const PREFIX = /^.*?6\.4\):\s*/;

/** The field the server's 400 names: "receivers[0].tier: must be 1, 2 or 3" gives that path and message. */
export function problemField(text: string): { path: string; message: string } | null {
  const body = text.replace(PREFIX, '');
  const m = /^([A-Za-z_][\w.[\]]*):\s*(.+)$/.exec(body);
  return m ? { path: m[1], message: m[2] } : null;
}

/** The DOM id of the control for a path, or "" when the page has no control for it (api, features). */
export function fieldId(path: string): string {
  let m =
    /^receivers\[(\d+)\]\.(name|system|category|history_policy|tier|applies|resend_timestamp|cancels|merges|manual_check\.runbook)$/.exec(
      path,
    );
  if (m) return `site-receivers-${m[1]}-${m[2]}`;
  m = /^policy\.([123])\.(single|ordered|interleaved)$/.exec(path);
  if (m) return `site-policy-${m[1]}-${m[2]}`;
  m = /^incident\.(threshold|window_minutes|quiet_seconds)$/.exec(path);
  if (m) return `site-incident-${m[1]}`;
  m = /^approvers\.(role|escalation|close_needs_approver)$/.exec(path);
  if (m) return `site-approvers-${m[1]}`;
  if (path === 'history_policy') return 'site-history-policy';
  m = /^teams\[(\d+)\]\.(id|name|mailbox|cc|receivers|sources)(\[\d+\])?$/.exec(path);
  if (m) return `site-teams-${m[1]}-${m[2]}`;
  m = /^mail\.(from|allowed_domains)(\[\d+\])?$/.exec(path);
  if (m) return `site-mail-${m[1]}`;
  if (path === 'merges') return 'site-merges';
  m = /^reminders\.(\w+)(\[\d+\])?$/.exec(path);
  if (m) return `site-reminders-${m[1]}`;
  if (path === 'feed.time_zone') return 'site-feed-time_zone';
  if (path === 'feed.prevent_failures') return 'site-feed-prevent_failures';
  if (path === 'recovery.mode') return 'site-recovery-mode';
  if (path === 'model_content.free_text') return 'site-model_content-free_text';
  if (path === 'model_content.setup_answers') return 'site-model_content-setup_answers';
  return groupFieldId(path);
}

/** "Receiver 1, name: required" for the form's alert. */
export function describePath(path: string): string {
  const group = describeGroupPath(path);
  if (group) return group;
  let m = /^receivers\[(\d+)\]\.?(.*)$/.exec(path);
  if (m) return `Receiver ${Number(m[1]) + 1}${m[2] ? `, ${m[2].replace(/_/g, ' ')}` : ''}`;
  m = /^policy\.(\w+)\.(\w+)$/.exec(path);
  if (m) return `Tier ${m[1]}, ${m[2]} chains`;
  m = /^incident\.(\w+)$/.exec(path);
  if (m) return `Incidents, ${m[1].replace(/_/g, ' ')}`;
  m = /^teams\[(\d+)\]\.?([a-z_]*)(?:\[(\d+)\])?$/.exec(path);
  if (m)
    return `Team ${Number(m[1]) + 1}${m[2] ? `, ${m[2] === 'cc' ? 'copies' : m[2]}` : ''}${m[3] ? ` ${Number(m[3]) + 1}` : ''}`;
  m = /^mail\.(\w+)(?:\[(\d+)\])?$/.exec(path);
  if (m) return `Mail, ${m[1].replace(/_/g, ' ')}${m[2] ? ` ${Number(m[2]) + 1}` : ''}`;
  m = /^reminders\.(\w+)(?:\[\d+\])?$/.exec(path);
  if (m) return `Reminders, ${m[1].replace(/_/g, ' ')}`;
  if (path === 'feed.time_zone') return 'Feed, time zone';
  if (path === 'feed.prevent_failures') return 'Feed, prevent failures';
  if (path === 'recovery.mode') return 'Recovery, mode';
  if (path === 'model_content.free_text') return 'Model, note text';
  if (path === 'model_content.setup_answers') return 'Model, typed answers in Set up the site';
  if (path === 'approvers.close_needs_approver') return 'Approvers, closing a case by hand';
  return path.replace(/_/g, ' ');
}

const show = (labels: Record<string, string>, v: unknown) =>
  v === undefined || v === null || v === '' ? 'not set' : (labels[String(v)] ?? String(v));

/** A change between two profiles, in words. */
export interface Change {
  path: string;
  text: string;
  /** A change that takes a person out of a release: a policy moved to automatic, or a tier into an automatic row. */
  lessOversight?: boolean;
  /** Tier 3 moved to automatic, which the review asks the approver to acknowledge (CONTRACTS 6.4). */
  tier3Automatic?: boolean;
}

const same = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);

function receiverChanges(a: SiteReceiver, b: SiteReceiver, p: SiteProfile): Change[] {
  const out: Change[] = [];
  const name = b.name || a.name || 'a receiver';
  const fields: [keyof SiteReceiver, string, Record<string, string>][] = [
    ['system', 'what it does', {}],
    ['category', 'category', {}],
    ['applies', 'applies messages', APPLIES_LABELS],
    ['resend_timestamp', 'resends need', RESEND_LABELS],
  ];
  for (const [key, label, labels] of fields)
    if (!same(a[key], b[key]))
      out.push({
        path: String(key),
        text: `${name}, ${label}: from ${show(labels, a[key])} to ${show(labels, b[key])}`,
      });
  if (categoryOf(a) !== categoryOf(b))
    out.push({
      path: 'category',
      text: `${name}, category: from ${CATEGORY_TEXT[categoryOf(a)].label.toLowerCase()} to ${CATEGORY_TEXT[categoryOf(b)].label.toLowerCase()}`,
    });
  if (historyPolicyOf(a, p) !== historyPolicyOf(b, p) || !same(a.history_policy, b.history_policy))
    out.push({
      path: 'history_policy',
      text: `${name}, an overtaken failure: ${historyPolicyOf(b, p) === 'correct' ? 'the history is corrected by hand' : 'kept as current, closed with no write'}${b.history_policy ? ' (set on the receiver, not from its category)' : ' (from its category)'}`,
    });
  if (!same(a.tier, b.tier)) {
    const toRow = p.policy?.[String(b.tier)] ?? {};
    const fromRow = p.policy?.[String(a.tier)] ?? {};
    const lessOversight = KINDS.some((k) => toRow[k] === 'automatic' && fromRow[k] !== 'automatic');
    out.push({
      path: 'tier',
      text: `${name}, tier: from ${show(TIER_LABELS, a.tier)} to ${show(TIER_LABELS, b.tier)}`,
      lessOversight,
      tier3Automatic: String(b.tier) === '3' && KINDS.some((k) => toRow[k] === 'automatic'),
    });
  }
  if (!same(a.cancels, b.cancels))
    out.push({ path: 'cancels', text: `${name}, accepts cancels: ${b.cancels ? 'yes' : 'no'}` });
  if (!same(a.merges ?? false, b.merges ?? false))
    out.push({
      path: 'merges',
      text: `${name}, takes merges: ${b.merges ? 'yes' : 'no'}`,
      lessOversight: b.merges === true,
    });
  if (!same(a.api, b.api)) out.push({ path: 'api', text: `${name}, its endpoints changed` });
  if (!same(a.manual_check, b.manual_check))
    out.push({ path: 'manual_check', text: `${name}, the site's runbook line changed` });
  if (!same(a.features, b.features))
    out.push({ path: 'features', text: `${name}, its declared features changed` });
  // The outage keys. A person still approves every engine resend, so none of these counts as less oversight, and the
  // ones holding contact details read as changed, with no value.
  if (!same(a.engine_resend, b.engine_resend))
    out.push({
      path: 'engine_resend',
      text: `${name}, the engine resend: ${b.engine_resend === true ? 'on' : 'off'}`,
    });
  const values: [keyof SiteReceiver, string][] = [
    ['ack_level', 'what a Completed header proves'],
    ['resend_approval_minutes', 'minutes an approval to resend lasts'],
    ['settle_minutes', 'minutes to settle'],
    ['window_minutes', 'minutes in the window'],
  ];
  for (const [key, label] of values)
    if (!same(a[key], b[key]))
      out.push({
        path: String(key),
        text: `${name}, ${label}: from ${show({}, a[key])} to ${show({}, b[key])}`,
      });
  const blocks: [keyof SiteReceiver, string][] = [
    ['watch', 'its watch changed'],
    ['mail', 'its outage mail changed'],
    ['approvers', 'its approvers changed'],
    ['duplicates', 'how it treats duplicates changed'],
    ['hold', 'its hold changed'],
    ['runbook', 'its runbook changed'],
    ['call', 'who to call changed'],
  ];
  for (const [key, words] of blocks)
    if (!same(a[key], b[key])) out.push({ path: String(key), text: `${name}, ${words}` });
  out.push(...receiverGroupChanges(a, b, name));
  return out;
}

/**
 * The changes from a to b in words, receivers keyed by name (a rename reads as one removed and one added). The inner
 * version is ignored: the store numbers versions itself.
 */
export function diffProfiles(a: SiteProfile | undefined, b: SiteProfile): Change[] {
  const out: Change[] = [];
  const before = a ?? ({ receivers: [], policy: {} } as SiteProfile);
  const byName = new Map(before.receivers.map((r) => [r.name, r]));
  const names = new Set(b.receivers.map((r) => r.name));
  for (const r of b.receivers) {
    const old = byName.get(r.name);
    if (!old) out.push({ path: 'receivers', text: `Receiver added: ${r.name || 'unnamed'}` });
    else out.push(...receiverChanges(old, r, b));
  }
  for (const r of before.receivers)
    if (!names.has(r.name)) out.push({ path: 'receivers', text: `Receiver removed: ${r.name || 'unnamed'}` });
  if (!same(before.history_policy, b.history_policy))
    out.push({
      path: 'history_policy',
      text: `Site-wide history policy, read only for a receiver with no category: from ${show(HISTORY_LABELS, before.history_policy)} to ${show(HISTORY_LABELS, b.history_policy)}`,
    });
  for (const tier of TIERS)
    for (const kind of KINDS) {
      const from = before.policy?.[tier]?.[kind];
      const to = b.policy?.[tier]?.[kind];
      if (from !== to)
        out.push({
          path: `policy.${tier}.${kind}`,
          text: `Tier ${tier} ${KIND_LABELS[kind]}: from ${show(POLICY_SHORT, from)} to ${show(POLICY_SHORT, to)}`,
          lessOversight: to === 'automatic',
          tier3Automatic: tier === '3' && to === 'automatic',
        });
    }
  if (!same(before.approvers?.role, b.approvers?.role))
    out.push({ path: 'approvers.role', text: `Who approves: ${b.approvers?.role || 'not set'}` });
  if (!same(before.approvers?.escalation, b.approvers?.escalation))
    out.push({
      path: 'approvers.escalation',
      text: `When nobody is available: ${b.approvers?.escalation || 'not set'}`,
    });
  if (closeNeedsApprover(before) !== closeNeedsApprover(b))
    out.push({
      path: 'approvers.close_needs_approver',
      text: closeNeedsApprover(b)
        ? 'Closing a case by hand: only an approver, from now on'
        : 'Closing a case by hand: an operator too, from now on',
    });
  const inc: [keyof NonNullable<SiteProfile['incident']>, string][] = [
    ['threshold', 'failures'],
    ['window_minutes', 'within (minutes)'],
    ['quiet_seconds', 'quiet period (seconds)'],
  ];
  for (const [k, label] of inc)
    if (!same(before.incident?.[k], b.incident?.[k]))
      out.push({
        path: `incident.${k}`,
        text: `Incidents, ${label}: from ${show({}, before.incident?.[k])} to ${show({}, b.incident?.[k])}`,
      });
  out.push(...teamChanges(before, b));
  out.push(...reminderChanges(before, b));
  out.push(...siteGroupChanges(before, b));
  const domains = (p: SiteProfile) => (p.mail?.allowed_domains ?? []).join(', ');
  if (domains(before) !== domains(b))
    out.push({ path: 'mail.allowed_domains', text: `Allowed mail domains: ${domains(b) || 'any'}` });
  if (!same(before.mail?.from ?? '', b.mail?.from ?? ''))
    out.push({
      path: 'mail.from',
      text: `Emails sent from: ${b.mail?.from || "the mail operation's own setting"}`,
    });
  if (!same(before.feed?.time_zone, b.feed?.time_zone))
    out.push({
      path: 'feed.time_zone',
      text: `Feed time zone: from ${before.feed?.time_zone || 'not answered (read as UTC)'} to ${b.feed?.time_zone || 'not answered (read as UTC)'}. Every operation key read from now on uses it`,
    });
  if ((before.recovery?.mode === 'enabled') !== (b.recovery?.mode === 'enabled'))
    out.push({
      path: 'recovery.mode',
      text:
        b.recovery?.mode === 'enabled'
          ? 'Recovery enabled: Shutter may rehearse and send what its gate and the policy allow. A plan made before this save stays refused; reinvestigate it'
          : 'Shadow mode: from now on Shutter investigates and sends no recovery write, rehearsal, resend preview or outage resend',
    });
  if ((before.feed?.prevent_failures === true) !== (b.feed?.prevent_failures === true))
    out.push({
      path: 'feed.prevent_failures',
      text:
        b.feed?.prevent_failures === true
          ? "Prevent failures: from now on, a message whose HL7 schema isn't loaded here is held as a case, and nothing is sent until the schema is imported"
          : "Prevent failures off: a message whose HL7 schema isn't loaded here is delivered as before",
    });
  if ((before.further_messages?.a08_location ?? 'stop') !== (b.further_messages?.a08_location ?? 'stop'))
    out.push({
      path: 'further_messages.a08_location',
      text:
        b.further_messages?.a08_location === 'show'
          ? "An A08's location: from now on, a failed or later A08 that names another ward or bed goes on the plan and doesn't stop the write"
          : "An A08's location: a failed or later A08 that names another ward or bed stops the write for a person",
    });
  if ((before.model_content?.free_text === true) !== (b.model_content?.free_text === true))
    out.push({
      path: 'model_content.free_text',
      text:
        b.model_content?.free_text === true
          ? 'Note text: sent to the model from now on'
          : 'Note text: no longer sent to the model; it sees a flag instead',
    });
  if ((before.model_content?.setup_answers === true) !== (b.model_content?.setup_answers === true))
    out.push({
      path: 'model_content.setup_answers',
      text:
        b.model_content?.setup_answers === true
          ? 'Set up the site: what a person types there may be read by a model from now on, which drafts answers for review'
          : 'Set up the site: typed answers are no longer read by a model; its controls answer',
    });
  if ((before.merges ?? 'forbidden') !== (b.merges ?? 'forbidden'))
    out.push({
      path: 'merges',
      text:
        b.merges === 'allowed'
          ? 'Merges may be sent to receivers that take them'
          : 'Merges are never sent: each goes to the PAS team',
      lessOversight: b.merges === 'allowed',
    });
  if (!same(before.unconditional_resend, b.unconditional_resend))
    out.push({
      path: 'unconditional_resend',
      text: `Unconditional resends: from ${show({}, before.unconditional_resend)} to ${show({}, b.unconditional_resend)}`,
    });
  if (!same(before.authoritative_source, b.authoritative_source))
    out.push({
      path: 'authoritative_source',
      text: `Authoritative source: from ${show({}, before.authoritative_source)} to ${show({}, b.authoritative_source)}`,
    });
  return out;
}

/**
 * A team in words, by its place in the list as the server routes (EscalationDraft.Team): a merge goes to the first team
 * whose sources name its sending application; any case to the first team whose receivers name its receiver, else to
 * the first team; a later team that names neither gets a case only when a person picks it.
 */
function teamText(t: SiteTeam, first: boolean) {
  const parts = [
    ...(t.receivers?.length ? [t.receivers.join(', ')] : []),
    ...(first ? ['any receiver no team names'] : []),
    ...(t.sources?.length ? [`merges from ${t.sources.join(', ')}`] : []),
  ];
  const routes = parts.join(', and ') || 'no receiver: only when a person picks it on the case';
  return `${t.name || 'unnamed'} <${t.mailbox || 'no mailbox'}>${t.cc?.length ? `, copies ${t.cc.join(', ')}` : ''}, for ${routes}`;
}

/** The reminder's settings that changed, in words; switching it on says plainly that nobody reviews the mail. */
function reminderChanges(a: SiteProfile, b: SiteProfile): Change[] {
  const out: Change[] = [];
  const from = a.reminders ?? {};
  const to = b.reminders ?? {};
  if ((from.enabled ?? false) !== (to.enabled ?? false))
    out.push({
      path: 'reminders.enabled',
      text: to.enabled
        ? 'Reminders for cases left open: on, sent with nobody reviewing them'
        : 'Reminders for cases left open: off',
    });
  if ((from.patient_detail ?? 'identifiers') !== (to.patient_detail ?? 'identifiers'))
    out.push({
      path: 'reminders.patient_detail',
      text: `Patient detail in reminders: ${DETAIL_LABELS[to.patient_detail ?? 'identifiers'] ?? to.patient_detail}`,
    });
  const rest: [keyof typeof to, string][] = [
    ['team_hours', 'first reminder (hours)'],
    ['officer_hours', 'later reminder (hours)'],
    ['officer_name', 'officer'],
    ['officer_address', 'officer address'],
    ['window_start', 'window start'],
    ['window_end', 'window end'],
    ['days', 'days'],
    ['sign_in_url', 'sign-in address'],
  ];
  for (const [k, label] of rest)
    if (!same(from[k], to[k]))
      out.push({ path: `reminders.${k}`, text: `Reminders, ${label}: ${show({}, to[k])}` });
  return out;
}

/** Teams added, removed or changed, matched by id (a team whose id changed reads as removed and added). */
function teamChanges(a: SiteProfile, b: SiteProfile): Change[] {
  const out: Change[] = [];
  const before = new Map((a.teams ?? []).map((t) => [t.id, t]));
  const ids = new Set((b.teams ?? []).map((t) => t.id));
  for (const [i, t] of (b.teams ?? []).entries()) {
    const old = before.get(t.id);
    if (!old) out.push({ path: 'teams', text: `Team added: ${teamText(t, i === 0)}` });
    else if (!same(old, t))
      out.push({ path: 'teams', text: `Team ${t.id} changed: ${teamText(t, i === 0)}` });
  }
  for (const t of a.teams ?? [])
    if (!ids.has(t.id)) out.push({ path: 'teams', text: `Team removed: ${t.name || t.id || 'unnamed'}` });
  // The order routes: the first team takes the cases no team names, and the earlier of two naming a receiver wins
  const kept = (x: SiteProfile, y: SiteProfile) =>
    (x.teams ?? []).map((t) => t.id).filter((id) => (y.teams ?? []).some((u) => u.id === id));
  const firstBefore = a.teams?.[0];
  const firstAfter = b.teams?.[0];
  if (firstBefore && firstAfter && firstBefore.id !== firstAfter.id)
    out.push({
      path: 'teams',
      text: `Cases no team names: now to ${firstAfter.name || firstAfter.id}, before to ${firstBefore.name || firstBefore.id}`,
    });
  else if (!same(kept(a, b), kept(b, a)))
    out.push({
      path: 'teams',
      text: 'Teams reordered: where two teams name a receiver, the earlier one gets its cases',
    });
  return out;
}

/**
 * Whether closing a case by hand ("Mark as handled by the team") needs an approver on this site: the two-person rule
 * some trusts keep. Off unless the profile says true, as the server reads it (SiteProfile.CloseNeedsApprover).
 */
export function closeNeedsApprover(p: SiteProfile | undefined): boolean {
  return p?.approvers?.close_needs_approver === true;
}

/**
 * How many approvals a save cancels, from the counts read as its review opened (CONTRACTS 6.4): one given and not yet sent,
 * or an incident's plan, names the version in force until now and is refused at its release. A case that only waits is not
 * cancelled: its page approves it under the new version, while its task in the Workflow inbox is bound to the old one.
 */
export function cancelledWords(n: UnusedApprovals): string[] {
  const total = n.approved + n.incidents;
  const what = [
    n.approved ? plural(n.approved, 'case') : '',
    n.incidents ? plural(n.incidents, 'incident') : '',
  ];
  const [waits, theirs] = n.waiting === 1 ? ['waits', 'it on its'] : ['wait', 'them on their'];
  return [
    total
      ? `This save cancels ${plural(total, 'approval')} not used yet: ${what.filter(Boolean).join(' and ')}.`
      : 'This save cancels no approvals: none is waiting to be used.',
    ...(n.waiting
      ? [
          `${plural(n.waiting, 'case')} ${waits} for an approval. After this save approve ${theirs} page: an approval in the Workflow inbox would block the case instead.`,
        ]
      : []),
  ];
}

/** The receivers at a tier, for the summary. */
export const receiversAt = (p: SiteProfile, tier: string) =>
  p.receivers.filter((r) => String(r.tier) === tier).map((r) => r.name || 'unnamed');

/** The incident rule in one line, with the answers as the page now holds them. */
export function incidentRule(p: SiteProfile): string {
  const i = p.incident ?? {};
  const n = (x: unknown, d: number) => (x === undefined || x === null || x === '' ? d : x);
  return `An incident opens at ${n(i.threshold, 5)} failures to one receiver within ${n(i.window_minutes, 10)} minutes.`;
}

/** The incident rule in full, with what closes its intake and what keeps its own case. */
export function describeIncident(p: SiteProfile): string {
  const i = p.incident ?? {};
  const n = (x: unknown, d: number) => (x === undefined || x === null || x === '' ? d : x);
  return `An incident opens at ${n(i.threshold, 5)} delivery failures or refusals to one receiver within ${n(i.window_minutes, 10)} minutes, and takes no more cases after ${n(i.quiet_seconds, 60)} seconds with no new failure. Uncertain outcomes keep their own cases.`;
}
