import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import type { SiteProfile, SiteReceiver } from '@/api/types';
import { recordedSiteProfile } from '@/mocks/profile';
import { CAUSE_LABELS, NOTICE_LABELS, parseNames } from './groupSettings';
import { describePath, diffProfiles, fieldId, problemField, validateProfile } from './profile';

const recorded = recordedSiteProfile()!.profile;
const WATCH = { namespace: 'SITE', item: 'Lab Out' };

/** A profile whose one receiver has a watch, with one setting put on the receiver or on the profile. */
function withPart(part: string, value: unknown): SiteProfile {
  const site = part === 'notices' || part === 'failure_census';
  return {
    receivers: [{ name: 'Lab', tier: 2, watch: WATCH, ...(site ? {} : { [part]: value }) }],
    policy: {},
    ...(site ? { [part]: value } : {}),
  } as SiteProfile;
}

describe('what a save refuses, the table Shutter.Test.GroupSettings runs at the server', () => {
  const source = readFileSync(
    join(__dirname, '../../../../tests/unit/Shutter/Test/GroupSettings.cls'),
    'utf8',
  );
  const table = /XData Rows \[ MimeType = application\/json \]\n\{\n(\[[\s\S]*?\n\])\n\}/.exec(source);
  const rows = JSON.parse(table![1]) as [part: string, value: unknown, refusal: string][];

  it('has the rows of the server class', () => {
    expect(rows.length).toBeGreaterThan(35);
  });

  it.each(rows.map((row) => [`${row[0]} ${JSON.stringify(row[1])}`, row] as const))(
    '%s',
    (_name, [part, value, refusal]) => {
      const problem = validateProfile(withPart(part, value));
      if (refusal === '') expect(problem).toBe('');
      else expect(problem).toContain(refusal);
    },
  );
});

describe('the refusals in the server’s words, whole', () => {
  const rule = (changes: object = {}) => ({ rules: [{ id: 'a', cause: 'other', code: '1', ...changes }] });
  const R = 'receivers[0]';
  it.each([
    ['app_ack', { mode: 'sometimes' }, `${R}.app_ack.mode: must be off, measure or on`],
    ['app_ack', { mode: 'measure' }, `${R}.app_ack.feed: needed when mode is measure`],
    ['app_ack', { feed: '' }, `${R}.app_ack.feed: must be the item that receives the answers`],
    [
      'app_ack',
      { types: 'ORM^O01' },
      `${R}.app_ack.types: must be an array of message types, such as ORM^O01`,
    ],
    [
      'app_ack',
      { types: ['ORM^O01', 'orders'] },
      `${R}.app_ack.types[1]: must be a message type and event, such as ORM^O01`,
    ],
    ['app_ack', { limit_minutes: 4 }, `${R}.app_ack.limit_minutes: must be a whole number from 5 to 10080`],
    [
      'app_ack',
      { mode: 'on', feed: 'Lab Answers', types: ['ORM^O01'] },
      `${R}.app_ack.limit_minutes: needed when mode is on: take it from what measure showed`,
    ],
    [
      'refusal_causes',
      { adt_items: Array(21).fill('A') },
      `${R}.refusal_causes.adt_items: must be 20 items or fewer`,
    ],
    ['refusal_causes', { adt_items: 'ADT' }, `${R}.refusal_causes.adt_items: must be an array of item names`],
    [
      'refusal_causes',
      { adt_items: ['ADT', ''] },
      `${R}.refusal_causes.adt_items[1]: must be an item's name`,
    ],
    [
      'refusal_causes',
      { rules: Array.from({ length: 51 }, (_, i) => ({ id: `r${i}`, cause: 'other', code: '1' })) },
      `${R}.refusal_causes.rules: must be 50 rules or fewer`,
    ],
    ['refusal_causes', { rules: ['a'] }, `${R}.refusal_causes.rules[0]: must be an object`],
    [
      'refusal_causes',
      rule({ id: 'a b' }),
      `${R}.refusal_causes.rules[0].id: must be 1 to 64 letters, digits and hyphens`,
    ],
    [
      'refusal_causes',
      rule({ cause: 'bad_luck' }),
      `${R}.refusal_causes.rules[0].cause: must be one of unknown_code, patient_not_found, demographics_mismatch, merge_failed, duplicate, character, other`,
    ],
    [
      'refusal_causes',
      rule({ label: 'x'.repeat(81) }),
      `${R}.refusal_causes.rules[0].label: must be 80 characters or fewer`,
    ],
    [
      'refusal_causes',
      rule({ code: 'x'.repeat(41) }),
      `${R}.refusal_causes.rules[0].code: must be 40 characters or fewer`,
    ],
    [
      'refusal_causes',
      rule({ call: 'x'.repeat(401) }),
      `${R}.refusal_causes.rules[0].call: must be 400 characters or fewer`,
    ],
    ['refusal_causes', rule({ code: '' }), `${R}.refusal_causes.rules[0]: needs a code, a phrase or both`],
    [
      'refusal_causes',
      rule({ phrase: ' error ' }),
      `${R}.refusal_causes.rules[0].phrase: must be 6 to 200 characters`,
    ],
    [
      'notices',
      { events: ['no_case', 'everything'] },
      'notices.events[1]: must be one of approval_waiting, approval_expiring, no_case, no_answer, cause, cant_judge',
    ],
    [
      'notices',
      { approval_expiring_hours: 169 },
      'notices.approval_expiring_hours: must be a whole number from 1 to 168',
    ],
    ['notices', [], 'notices: must be an object'],
    ['failure_census', true, 'failure_census: must be an object'],
    [
      'failure_census',
      { retention_days: 0 },
      'failure_census.retention_days: must be a whole number from 1 to 3650',
    ],
    ['failure_census', { window: 5 }, 'failure_census.window: unknown setting'],
    [
      'failure_census',
      { schedule_hours: 12, max_window_hours: 6 },
      'failure_census.schedule_hours: must be no more than max_window_hours (6)',
    ],
  ])('%s %j', (part, value, refusal) => {
    expect(validateProfile(withPart(part, value))).toBe(refusal);
  });

  it('asks for the watch first, and not for the answers a connection already brings', () => {
    const p = (r: Partial<SiteReceiver>) =>
      validateProfile({
        receivers: [{ name: 'Lab', tier: 2, app_ack: { mode: 'measure', feed: 'Lab Answers' }, ...r }],
        policy: {},
      });
    expect(p({})).toBe(`${R}.app_ack: needs watch, which names the item the messages go to`);
    expect(p({ watch: WATCH, ack_level: 'application' })).toBe(
      `${R}.app_ack: is not for a receiver whose ack_level is application`,
    );
    expect(p({ watch: WATCH, ack_level: 'commit' })).toBe('');
  });

  it('leaves the recorded profile, which has none of them, as it was', () => {
    expect(validateProfile(recorded)).toBe('');
  });
});

describe('where a refusal is shown', () => {
  it.each([
    ['receivers[1].app_ack', 'site-receivers-1-app_ack-mode', 'Receiver 2, its answers'],
    [
      'receivers[0].app_ack.feed',
      'site-receivers-0-app_ack-feed',
      'Receiver 1, the item its answers come in by',
    ],
    [
      'receivers[0].app_ack.types[2]',
      'site-receivers-0-app_ack-types',
      'Receiver 1, the message types it answers',
    ],
    [
      'receivers[0].app_ack.limit_minutes',
      'site-receivers-0-app_ack-limit_minutes',
      'Receiver 1, the minutes it has to answer',
    ],
    [
      'receivers[0].refusal_causes',
      'site-receivers-0-refusal_causes-enabled',
      'Receiver 1, its refusals by cause',
    ],
    [
      'receivers[0].refusal_causes.adt_items[1]',
      'site-receivers-0-refusal_causes-adt_items',
      'Receiver 1, the items that send it ADT',
    ],
    [
      'receivers[0].refusal_causes.rules',
      'site-receivers-0-refusal_causes-enabled',
      'Receiver 1, its causes',
    ],
    // A whole cause's refusal is that it has neither a code nor words: the code's field takes it
    [
      'receivers[0].refusal_causes.rules[1]',
      'site-receivers-0-refusal_causes-rules-1-code',
      'Receiver 1, cause 2',
    ],
    [
      'receivers[0].refusal_causes.rules[1].phrase',
      'site-receivers-0-refusal_causes-rules-1-phrase',
      'Receiver 1, cause 2, the words the refusal starts with',
    ],
    [
      'receivers[0].refusal_causes.rules[1].id',
      'site-receivers-0-refusal_causes-rules-1-label',
      'Receiver 1, cause 2, its id',
    ],
    ['notices', 'site-notices-enabled', 'Notices'],
    ['notices.events[0]', 'site-notices-events', 'Notices, what they are about'],
    [
      'notices.approval_expiring_hours',
      'site-notices-approval_expiring_hours',
      'Notices, the hours before an approval expires',
    ],
    [
      'failure_census.schedule_hours',
      'site-failure_census-schedule_hours',
      'The count of failures with no case, the hours between runs',
    ],
    // No question asks for this one: the alert names it, and no control takes it
    ['failure_census.max_headers', '', 'The count of failures with no case, max headers'],
  ])('%s', (path, id, words) => {
    expect(problemField(`The profile is not valid (CONTRACTS 6.4): ${path}: must be x`)?.path).toBe(path);
    expect(fieldId(path)).toBe(id);
    expect(describePath(path)).toBe(words);
  });

  it('leaves every other path to its own control', () => {
    expect(fieldId('receivers[0].name')).toBe('site-receivers-0-name');
    expect(describePath('receivers[0].name')).toBe('Receiver 1, name');
  });
});

describe('what a change says in the review', () => {
  const lab = (changes: Partial<SiteReceiver> = {}): SiteProfile => ({
    receivers: [{ name: 'Lab', tier: 2, watch: WATCH, ...changes }],
    policy: {},
  });
  const texts = (a: SiteProfile, b: SiteProfile) => diffProfiles(a, b).map((c) => c.text);
  const code = { id: 'c1', cause: 'unknown_code', label: "Test code not in the lab's table", code: '103' };
  const nobody = { id: 'c2', cause: 'patient_not_found', phrase: 'Patient not found' };

  it('names each of a receiver’s settings, from what to what', () => {
    expect(
      texts(
        lab(),
        lab({
          app_ack: { mode: 'on', feed: 'Lab Answers', types: ['ORM^O01', 'OML^O21'], limit_minutes: 240 },
        }),
      ),
    ).toEqual([
      "Lab, its application's answers: from not read to waited for",
      'Lab, the item its answers come in by: from not set to Lab Answers',
      'Lab, the message types it answers: ORM^O01, OML^O21',
      'Lab, the minutes it has to answer: from not set to 240',
    ]);
  });

  it('names the causes added, changed, removed and moved, by their id', () => {
    const from = lab({ refusal_causes: { enabled: true, rules: [code, nobody] } });
    expect(texts(lab(), from)).toEqual([
      'Lab, its refusals grouped by cause: yes, from now on',
      "Lab, a cause added: Test code not in the lab's table (code 103)",
      'Lab, a cause added: A patient it does not have ("Patient not found")',
    ]);
    expect(
      texts(from, lab({ refusal_causes: { enabled: true, rules: [nobody, { ...code, code: '204' }] } })),
    ).toEqual([
      "Lab, a cause changed: Test code not in the lab's table (code 204)",
      'Lab, its causes are tried in another order: the first that fits is used',
    ]);
    expect(texts(from, lab({ refusal_causes: { enabled: true, rules: [nobody] } }))).toEqual([
      "Lab, a cause removed: Test code not in the lab's table (code 103)",
    ]);
  });

  it('reads a switch put back as it was, and a default written out, as no change', () => {
    expect(texts(lab(), lab({ app_ack: { mode: 'off' }, refusal_causes: { enabled: false } }))).toEqual([]);
    expect(
      texts(lab(), {
        ...lab(),
        notices: { enabled: false, events: Object.keys(NOTICE_LABELS).reverse(), approval_expiring_hours: 4 },
        failure_census: { enabled: false, schedule_hours: 0, routers: false },
      }),
    ).toEqual([]);
  });

  it('names the notices and the count', () => {
    expect(
      texts(lab(), {
        ...lab(),
        notices: { enabled: true, events: ['no_case', 'cause'], approval_expiring_hours: 6 },
        failure_census: { enabled: true, schedule_hours: 6, routers: true, retention_days: 60 },
      }),
    ).toEqual([
      "Notices to the site's alert process: on, sent with nobody reading them first",
      'Notices are about: failures with no case; refusals with one cause',
      'Notices, the hours before an approval expires: from 4 to 6',
      'The count of failures with no case: on',
      'The count runs by itself every 6 hours',
      'The count takes in what a router refuses: yes',
      'The count, the days its runs are kept: from not set to 60',
    ]);
  });
});

describe('the lists', () => {
  it('keeps the spaces of an item’s name', () => {
    expect(parseNames(' ADT to Lab,Merges to Lab , ')).toEqual(['ADT to Lab', 'Merges to Lab']);
  });

  it('has a label for each cause and each notice the server knows', () => {
    const server = readFileSync(join(__dirname, '../../../../src/Shutter/Util/GroupSettings.cls'), 'utf8');
    const named = (parameter: string) =>
      new RegExp(`Parameter ${parameter} = "([^"]+)"`).exec(server)![1].split(',');
    expect(Object.keys(CAUSE_LABELS)).toEqual(named('CAUSES'));
    expect(Object.keys(NOTICE_LABELS)).toEqual(named('EVENTS'));
  });
});
