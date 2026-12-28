import { expect, test, type Page, type Route } from './test';
import fixtures from '../src/mocks/fixtures.json' with { type: 'json' };
import {
  answersOf,
  emptyAnswers,
  sampleAnswers,
  sampleGroup,
  sampleMessage,
  sampleParts,
} from '../src/mocks/groupSamples';
import type { AnswersView, GroupMessage, MessageGroup } from '../src/features/incidents/group/types';
import type { SiteProfile } from '../src/api/types';
import { audit } from './axe';
import { area } from './areas/incidents';

/**
 * The groups and the receivers' answers live (CONTRACTS 21), against a stand-in for a 1.6.0 server, on the build IRIS
 * serves: the `iris-trial` project picks this file up by its name's ending, since only that build has a live page and the
 * recorded trial answers the group routes not_in_trial on purpose. The stub answers `/api/shutter` in the browser with one
 * group of each kind, their messages and three receivers' answers, a case that is in one of them and a profile with the
 * settings behind them, and takes an act as the server does. Nothing here reaches IRIS.
 */

const HOURS_AGO = (h: number) => new Date(Date.now() - h * 3_600_000).toISOString().replace(/\.\d+Z$/, 'Z');

/** One group of each kind, as a site with every part on could have them on a bad day. */
function groups(): MessageGroup[] {
  return [
    sampleGroup({
      firstAt: HOURS_AGO(5),
      lastAt: HOURS_AGO(1),
      previous: {
        id: '3',
        closedAt: '2026-10-03T10:00:00Z',
        closedBy: 'A. Smith',
        reason: 'the lab added the code to its table',
      },
    }),
    sampleGroup({
      id: '8',
      receiver: 'Nerve Centre',
      item: 'ADT to Nerve Centre',
      cause: 'demographics_mismatch',
      ruleId: 'nc-merge',
      label: 'Two records, one NHS number',
      openCount: 2,
      listed: 5,
      codes: [
        { code: 'DEMOGRAPHICS_DO_NOT_MATCH_EXISTING_PATIENT_RECORD', count: 3 },
        { code: '204', count: 1 },
        { code: null, count: 1 },
      ],
      firstAt: HOURS_AGO(30),
      lastAt: HOURS_AGO(3),
      call: 'PAS team, extension 5678',
      runbook: null,
      words: [
        'Nerve Centre refused 5 messages for one cause: Two records, one NHS number.',
        "Shutter sees a failed merge only when the receiver refuses the message. One that waits in the receiver's own queue can't be seen from here: check that queue too.",
      ],
    }),
    sampleGroup({
      id: '9',
      kind: 'no_answer',
      receiver: 'Imaging',
      item: 'Imaging Out',
      cause: null,
      ruleId: null,
      label: null,
      openCount: 5000,
      listed: 5000,
      overflow: 2310,
      codes: [],
      firstAt: HOURS_AGO(9),
      lastAt: HOURS_AGO(4),
      call: null,
      runbook: null,
      words: [
        'Imaging accepted 7310 messages and its application has not answered them within 4 hours.',
        'It answered 318 others in that time. They may not have been filed.',
        'Do not send them again before the receiver has been checked: it may hold them.',
        '5000 of 7310 are listed. This group does not close by itself.',
      ],
      acts: ['close'],
    }),
    sampleGroup({
      id: '10',
      kind: 'no_case',
      receiver: 'Pharmacy Router',
      item: 'Pharmacy Router',
      cause: null,
      ruleId: null,
      label: null,
      openCount: 1,
      listed: 1,
      codes: [],
      firstAt: HOURS_AGO(2),
      lastAt: HOURS_AGO(2),
      call: null,
      runbook: null,
      words: [
        'Pharmacy Router did not send on 1 message that did not pass its validation, and it has no case in Shutter.',
        'Nobody has been told by Shutter.',
        'Find it in the Message Viewer of PHARMSITE by the header id below.',
      ],
      acts: ['close'],
    }),
  ];
}

/** The messages of each group, with everything a row can hold in the first ones. */
function messages(): Record<string, GroupMessage[]> {
  const at = HOURS_AGO(5);
  const none = { word: 'none', since: HOURS_AGO(120) };
  return {
    '7': Array.from({ length: 37 }, (_, i) => sampleMessage(i + 1, { at })),
    '8': [
      sampleMessage(1, {
        at,
        code: 'DEMOGRAPHICS_DO_NOT_MATCH_EXISTING_PATIENT_RECORD',
        seen: {
          word: 'accepted',
          headerId: '4650',
          at: HOURS_AGO(40),
          secondHeaderId: '4655',
          secondAt: HOURS_AGO(52),
        },
      }),
      sampleMessage(2, {
        at,
        code: '204',
        controlId: null,
        caseId: null,
        seen: { word: 'failed', headerId: '4651', at: HOURS_AGO(41) },
      }),
      sampleMessage(3, {
        at,
        state: 'handled_by_hand',
        by: 'A. Smith',
        stateAt: HOURS_AGO(1),
        acts: [],
        seen: none,
      }),
      sampleMessage(4, {
        at,
        state: 'closed',
        by: 'the case closed',
        stateAt: HOURS_AGO(1),
        acts: [],
        seen: none,
      }),
      sampleMessage(5, {
        at,
        code: null,
        state: 'closed',
        by: 'the case closed',
        stateAt: HOURS_AGO(1),
        acts: [],
      }),
    ],
    '9': Array.from({ length: 5000 }, (_, i) =>
      sampleMessage(i + 1, { at, code: null, caseId: null, acts: ['handled_by_hand'] }),
    ),
    '10': [sampleMessage(1, { at: HOURS_AGO(2), code: null, caseId: null, acts: [] })],
  };
}

const answers = (): AnswersView =>
  answersOf(
    sampleAnswers({ since: HOURS_AGO(170) }),
    sampleAnswers({
      receiver: 'Imaging',
      item: 'Imaging Out',
      feed: 'Imaging Answers',
      mode: 'on',
      state: 'cant_judge',
      limitMinutes: 240,
      why: '34% of its answers name no message Shutter knows',
      types: [
        {
          type: 'ORM^O01',
          listed: true,
          sent: 7400,
          answered: 318,
          refused: 0,
          unanswered: 7082,
          p50Seconds: 95,
          p95Seconds: 2400,
          p99Seconds: 6840,
          maxSeconds: 15_120,
          note: null,
        },
      ],
      unmatched: 164,
      ambiguous: 0,
      unreadable: 0,
      secondAnswers: { count: 14, lastAt: HOURS_AGO(2), canTell: true },
    }),
    emptyAnswers({ receiver: 'Pharmacy', item: 'Pharmacy Out', feed: 'Pharmacy Answers' }),
  );

/** A recorded case that waits for a person, as a 1.6.0 server gives one whose message is in a group. */
const CASE = 'C-000008';
const recorded = fixtures.cases[CASE];
const CASE_DETAIL = {
  ...recorded.detail,
  groups: [
    {
      id: '8',
      kind: 'cause',
      state: 'open',
      receiver: 'Nerve Centre',
      label: 'Two records, one NHS number',
      openCount: 2,
      listed: 5,
    },
  ],
  handEntry: { offered: true },
};
const ESCALATIONS = [
  {
    seq: 1,
    caseId: CASE,
    state: 'sent',
    teamId: 'integration',
    teamName: 'Integration team',
    to: 'integration@example.nhs.uk',
    cc: '',
    subject: `Case ${CASE}`,
    body: 'Please correct it by hand',
    bodyDigest: 'sha256:1',
    createdAt: '2026-10-15T10:00:00Z',
    sentAt: '2026-10-15T10:01:00Z',
  },
];

/** The recorded profile with a laboratory, an imaging system and a pharmacy, with every setting of the groups in use. */
const SITE_PROFILE = (() => {
  const profile = structuredClone(fixtures.siteProfile.profile) as unknown as SiteProfile;
  const watched = (name: string) => ({
    name,
    category: 'orders_results' as const,
    tier: 3,
    watch: { namespace: 'SITE', item: name },
  });
  profile.receivers.push(
    {
      ...watched('Lab Orders Out'),
      ack_level: 'commit',
      app_ack: { mode: 'on', feed: 'Lab Answers', types: ['ORM^O01', 'OML^O21'], limit_minutes: 240 },
      refusal_causes: {
        enabled: true,
        adt_items: ['ADT to Lab'],
        rules: [
          {
            id: 'lab-code',
            cause: 'unknown_code',
            label: "Test code not in the lab's table",
            code: '103',
            call: 'Lab systems, extension 1234',
          },
          {
            id: 'lab-patient',
            cause: 'patient_not_found',
            label: 'No such patient at the lab',
            phrase: 'Patient not found',
          },
        ],
      },
    },
    { ...watched('Imaging Out'), ack_level: 'application' },
  );
  profile.failure_census = { enabled: true, schedule_hours: 6 };
  profile.notices = { enabled: true, approval_expiring_hours: 6 };
  return { ...fixtures.siteProfile, profile };
})();

/** A site with no scenarios of its own. */
const NO_SITE_ENTRIES = {
  items: [],
  status: {
    active: 0,
    proposed: 0,
    generation: 1,
    limit: 50,
    suspended: [],
    needsReview: [],
    onePerson: null,
    warnings: [],
  },
  catalogueVersion: '',
  waitingPlans: 0,
};

const ME = {
  approver: {
    username: 'approver',
    operator: true,
    approver: true,
    can: { operate: true, approve: true, configure: true, scenarios: true, liveAgents: true },
  },
  operator: {
    username: 'operator',
    operator: true,
    approver: false,
    can: { operate: true, approve: false, configure: false, scenarios: true, liveAgents: true },
  },
};

interface Post {
  path: string;
  body: Record<string, unknown>;
  csrf: string | null;
  key: string | null;
}

async function stubServer(page: Page, who: keyof typeof ME = 'approver') {
  const list = groups();
  const members = messages();
  const posts: Post[] = [];
  const unknown: string[] = [];
  const json = (route: Route, body: unknown, status = 200) => route.fulfill({ status, json: body });
  await page.route('**/api/shutter/**', async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    const path = url.pathname.replace(/^.*\/api\/shutter/, '');
    const state = url.searchParams.get('state');
    const one = /^\/groups\/(\d+)(\/acts)?$/.exec(path);
    const g = list.find((x) => x.id === one?.[1]);
    if (path.startsWith(`/cases/${CASE}`) && request.method() === 'GET') {
      const part = path.slice(`/cases/${CASE}`.length + 1);
      if (part === '') return json(route, CASE_DETAIL);
      if (part === 'escalations') return json(route, ESCALATIONS);
      if (part === 'warehouse-history') return json(route, { enabled: false, read: null });
      if (part in recorded) return json(route, recorded[part as keyof typeof recorded]);
      return json(route, { error: 'not_found', detail: 'None recorded' }, 404);
    }
    if (request.method() === 'POST') {
      const body = (request.postDataJSON() ?? {}) as Record<string, unknown>;
      posts.push({
        path,
        body,
        csrf: request.headers()['x-requested-with'] ?? null,
        key: request.headers()['idempotency-key'] ?? null,
      });
      if (path === `/cases/${CASE}/close`)
        return json(route, { caseId: CASE, state: 'resolved', requestedBy: who, reason: body.reason });
      if (!g || !one?.[2]) return json(route, { error: 'not_found', detail: 'Not on the stub' }, 404);
      if (body.version !== g.version)
        return json(
          route,
          {
            error: 'version_changed',
            detail: 'The group has moved on: read it again',
            currentVersion: g.version,
          },
          409,
        );
      g.version += 1;
      if (body.act === 'close') {
        Object.assign(g, {
          state: 'closed',
          closedBy: 'approver',
          closedAt: HOURS_AGO(0),
          reason: body.reason,
          acts: [],
        });
        return json(route, g);
      }
      if (body.act === 'close_cases') return json(route, { ...g, closing: { asked: g.openCount, left: 1 } });
      const m = members[g.id].find((x) => x.headerId === body.headerId)!;
      Object.assign(m, { state: 'handled_by_hand', by: 'approver', stateAt: HOURS_AGO(0), acts: [] });
      g.openCount -= 1;
      // The third one's case waits for an approval, so it stays open though the message is recorded
      const held = `Case ${m.caseId} is not closed: it is waiting for an approval, so its plan has to be decided first.`;
      return json(route, { ...g, notDone: m.headerId === '4703' ? [held] : [] });
    }
    if (g)
      return json(route, {
        ...g,
        members: {
          page: Number(url.searchParams.get('page') ?? 1),
          pageSize: 100,
          total: g.listed,
          items: members[g.id].slice((Number(url.searchParams.get('page') ?? 1) - 1) * 100).slice(0, 100),
        },
        events: [
          { at: g.openedAt, kind: 'opened', detail: '', by: 'Group Watch' },
          ...(g.id === '8'
            ? [
                {
                  at: HOURS_AGO(1),
                  kind: 'handled_by_hand',
                  detail: 'Header 4703: typed in with the ward clerk',
                  by: 'A. Smith',
                },
              ]
            : []),
        ],
      });
    switch (path) {
      case '/me':
        return json(route, ME[who]);
      case '/health':
        return json(route, { ok: true, demo: false, version: 'stub', checks: [] });
      case '/settings':
        return json(route, fixtures.settings);
      case '/site-profile':
        return json(route, SITE_PROFILE);
      case '/site-profile/history':
        return json(route, fixtures.siteProfileHistory);
      case '/site-entries':
        return json(route, NO_SITE_ENTRIES);
      case '/scenarios':
        return json(route, { scenarios: fixtures.scenarios, run: null });
      case '/incidents': {
        // The two lists the review of a profile's save counts hold one plan; the page's own list is the recorded one
        if (state) return json(route, { items: [], total: state === 'awaiting_approval' ? 1 : 0 });
        const items = Object.values(fixtures.incidents).map((i) => i.summary);
        return json(route, { items, total: items.length });
      }
      case '/cases':
        return json(route, { items: [], total: { approved: 2, awaiting_approval: 4 }[state ?? ''] ?? 0 });
      case '/outages':
        return json(route, { items: [], receivers: [] });
      case '/recovery-control':
        return json(route, {
          mode: 'enabled',
          generation: 1,
          stopped: false,
          outstanding: [],
          readable: true,
        });
      case '/groups':
        return json(route, {
          items: list.filter((x) => x.state === 'open'),
          parts: sampleParts(['causes', 'answers', 'census'], {
            census: { error: 'the namespace PHARMSITE cannot be read' },
          }),
        });
      case '/answers':
        return json(route, answers());
      default:
        unknown.push(path);
        return json(route, { error: 'not_found', detail: 'Not on the stub' }, 404);
    }
  });
  return { posts, unknown };
}

async function openIncidents(page: Page, hash = '') {
  await page.goto(`./#/incidents${hash}`);
  await expect(page.getByRole('heading', { name: 'Incidents', exact: true })).toBeVisible();
  await expect(page.getByRole('region', { name: 'Trial environment' })).toHaveCount(0);
  await expect(page.getByRole('region', { name: 'Group 7, Lab' })).toBeVisible();
}

const noSideways = async (page: Page) =>
  expect(
    await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth),
  ).toBeLessThanOrEqual(0);

/** Saves a picture for the record when E2E_SHOTS names a folder: of the window, or of one part without the header over it. */
async function shot(page: Page, name: string, target?: { screenshot: Page['screenshot'] }) {
  if (!process.env.E2E_SHOTS) return;
  await (target ?? page).screenshot({
    path: `${process.env.E2E_SHOTS}/${name}.png`,
    animations: 'disabled',
    style: target ? '.mantine-AppShell-header { visibility: hidden }' : undefined,
  });
}

// A live Home's first visit offers the trial ("New here?"): it was seen before, so a pass through Home finds nothing over it
test.beforeEach(({ page }) =>
  page.addInitScript(() => localStorage.setItem('shutter:live-welcome:v1', '2026-11-02T09:00:00Z')),
);

for (const colorScheme of ['light', 'dark'] as const)
  test.describe(`the groups, live, ${colorScheme} ${area.tag}`, () => {
    // Audited with no motion, as a11y.spec.ts does: axe reads colours mid-transition otherwise
    test.use({ colorScheme, reducedMotion: 'reduce' });

    for (const width of [1280, 390])
      test(`shows each kind of group and the answers at ${width} px, with no sideways scroll, and passes axe`, async ({
        page,
      }) => {
        await page.setViewportSize({ width, height: 900 });
        const stub = await stubServer(page);
        await openIncidents(page);
        const lab = page.getByRole('region', { name: 'Group 7, Lab' });
        await expect(lab.getByText('Lab systems, extension 1234')).toBeVisible();
        await expect(lab.getByRole('button', { name: 'Close its cases…' })).toBeVisible();
        await expect(page.getByText('Not working')).toBeVisible();
        await expect(page.getByText("Shutter can't judge whether Imaging answers")).toBeVisible();
        await expect(page.getByRole('region', { name: 'Answers from Lab' })).toBeVisible();
        await noSideways(page);
        expect(await audit(page)).toEqual([]);
        await shot(page, `groups-${width}-${colorScheme}`, page.getByTestId('groups'));
        await shot(page, `group-card-${width}-${colorScheme}`, lab);

        // The messages of the group whose rows hold the most
        const merges = page.getByRole('region', { name: 'Group 8, Nerve Centre' });
        await merges.getByRole('button', { name: 'The messages (5)' }).click();
        await expect(merges.getByRole('list', { name: 'Messages 1 to 5 of 5' })).toBeVisible();
        await expect(merges.getByText(/before this message/)).toBeVisible();
        await noSideways(page);
        expect(await audit(page)).toEqual([]);
        await shot(page, `group-messages-${width}-${colorScheme}`, merges);

        const many = page.getByRole('region', { name: 'Group 9, Imaging' });
        await many.getByRole('button', { name: 'The messages (5,000 of 7,310 are listed)' }).click();
        await expect(many.getByRole('list', { name: 'Messages 1 to 100 of 5,000' })).toBeVisible();
        await many.getByRole('button', { name: 'Page 2', exact: true }).click();
        await expect(many.getByRole('list', { name: 'Messages 101 to 200 of 5,000' })).toBeVisible();
        await noSideways(page);
        expect(stub.unknown).toEqual([]);
      });

    for (const width of [1280, 390])
      test(`says on the case's page which group it is in, and takes the tick on a hand close at ${width} px`, async ({
        page,
      }) => {
        await page.setViewportSize({ width, height: 900 });
        const stub = await stubServer(page);
        await page.goto(`./#/cases/${CASE}`);
        const line = page.getByTestId('case-groups');
        await expect(line).toHaveText(
          'One of 5 refused for the same cause: Two records, one NHS number. See group 8',
        );
        await noSideways(page);
        expect(await audit(page)).toEqual([]);
        await line.evaluate((e) => e.scrollIntoView({ block: 'center' }));
        await shot(page, `case-group-line-${width}-${colorScheme}`);
        await page.getByRole('button', { name: 'Mark as handled by the team…' }).click();
        const dialog = page.getByRole('dialog', { name: `Mark ${CASE} as handled` });
        await dialog.getByRole('textbox').fill('Both records corrected with the ward clerk');
        const tick = dialog.getByRole('checkbox', { name: 'The data was typed in at the receiving system' });
        await expect(tick).not.toBeChecked();
        await tick.check();
        await expect(dialog.getByText(/Somebody can still resend it from the Message Viewer/)).toBeVisible();
        expect(await audit(page)).toEqual([]);
        await shot(page, `case-typed-in-tick-${width}-${colorScheme}`);
        await dialog.getByRole('button', { name: 'Close the case' }).click();
        await expect(dialog).toHaveCount(0);
        expect(stub.posts[0]).toMatchObject({ path: `/cases/${CASE}/close`, body: { typedIn: true } });
        // The link goes to the group's card
        await line.getByRole('link', { name: 'See group 8' }).click();
        await expect(page.getByRole('region', { name: 'Group 8, Nerve Centre' })).toBeInViewport();
      });

    for (const width of [1280, 390])
      test(`asks for the groups' settings on the Site profile at ${width} px, and says what a save cancels`, async ({
        page,
      }) => {
        await page.setViewportSize({ width, height: 900 });
        const stub = await stubServer(page);
        await page.goto('./#/site-profile');
        const groups = page.locator('#site-groups');
        await expect(groups.getByRole('heading', { name: 'Groups' })).toBeVisible();
        const cause = groups.getByRole('group', {
          name: "Lab Orders Out, cause 1: Test code not in the lab's table",
        });
        await expect(cause.getByRole('textbox', { name: "The receiver's code" })).toHaveValue('103');
        await expect(groups.getByRole('checkbox', { name: 'Failures with no case' })).toBeChecked();
        await noSideways(page);
        expect(await audit(page)).toEqual([]);
        await shot(page, `profile-groups-${width}-${colorScheme}`, groups);

        // A limit past the server's most is refused at its field
        const minutes = groups.getByRole('textbox', { name: 'Minutes Lab Orders Out has to answer' });
        await minutes.fill('20000');
        await page.getByRole('button', { name: 'Review and save…' }).click();
        await expect(minutes).toBeFocused();
        await expect(groups.getByText('must be a whole number from 5 to 10080')).toBeVisible();
        // Clear of the header, on a phone too
        const header = (await page.locator('header').first().boundingBox())!;
        await expect
          .poll(async () => (await minutes.boundingBox())!.y)
          .toBeGreaterThan(header.y + header.height);
        expect(await audit(page)).toEqual([]);
        await shot(page, `profile-groups-refused-${width}-${colorScheme}`);

        await minutes.fill('300');
        await page.getByRole('button', { name: 'Review and save…' }).click();
        const review = page.getByRole('dialog');
        await expect(review.getByTestId('approvals-cancelled')).toContainText(
          'This save cancels 3 approvals not used yet: 2 cases and 1 incident.',
        );
        await expect(
          review.getByText('Lab Orders Out, the minutes it has to answer: from 240 to 300'),
        ).toBeVisible();
        expect(await audit(page)).toEqual([]);
        await shot(page, `profile-review-${width}-${colorScheme}`);
        expect(stub.unknown).toEqual([]);
      });

    test('closes a group with a reason, by the keyboard, and it leaves the page', async ({ page }) => {
      const stub = await stubServer(page);
      await openIncidents(page);
      await page
        .getByRole('region', { name: 'Group 7, Lab' })
        .getByRole('button', { name: 'Close the group…' })
        .click();
      const dialog = page.getByRole('dialog', { name: 'Close the group' });
      await expect(dialog.getByText('Live system')).toBeVisible();
      const why = dialog.getByRole('textbox', { name: /Why it is closed/ });
      await expect(why).toBeFocused();
      await why.fill('The lab added the code to its table');
      expect(await audit(page)).toEqual([]);
      await shot(page, `group-close-dialog-1280-${colorScheme}`);
      await dialog.getByRole('button', { name: 'Close the group' }).click();
      await expect(dialog).toHaveCount(0);
      await expect(page.getByRole('region', { name: 'Group 7, Lab' })).toHaveCount(0);
      expect(stub.posts).toEqual([
        {
          path: '/groups/7/acts',
          body: { act: 'close', version: 38, reason: 'The lab added the code to its table' },
          csrf: 'Shutter',
          key: expect.any(String),
        },
      ]);
    });

    test('records one message typed in by hand, with the sentence about the Message Viewer', async ({
      page,
    }) => {
      await page.setViewportSize({ width: 390, height: 900 });
      const stub = await stubServer(page);
      await openIncidents(page);
      const lab = page.getByRole('region', { name: 'Group 7, Lab' });
      await lab.getByRole('button', { name: 'The messages (37)' }).click();
      await lab.getByRole('button', { name: 'Typed in by hand: control id N2', exact: true }).click();
      const dialog = page.getByRole('dialog', { name: 'Typed in by hand' });
      await expect(dialog.getByTestId('confirm-consequence')).toHaveText(
        'Shutter will not send this message. Somebody can still resend it from the Message Viewer: tell the integration team.',
      );
      await dialog
        .getByRole('textbox', { name: /What was checked, and with whom/ })
        .fill('Seen on the lab screen');
      expect(await audit(page)).toEqual([]);
      await shot(page, `group-typed-in-dialog-390-${colorScheme}`);
      await dialog.getByRole('button', { name: 'Record it' }).click();
      await expect(dialog).toHaveCount(0);
      await expect(
        lab.getByRole('button', { name: 'Typed in by hand: control id N2', exact: true }),
      ).toHaveCount(0);
      // The keyboard is left on the message's row, so the next one is a Tab away
      await expect(
        lab.getByRole('listitem').filter({ hasText: 'Control id N2 (header 4702)' }),
      ).toBeFocused();
      // The toast that says so stays while the pointer is on it, and is closed by its own button
      const toast = page.getByRole('alert').filter({ hasText: 'Recorded. Shutter will not send it.' });
      await toast.hover();
      expect(await audit(page)).toEqual([]);
      await shot(page, `group-typed-in-done-390-${colorScheme}`);
      await toast.getByRole('button', { name: 'Close this message' }).click();
      await expect(toast).toHaveCount(0);
      expect(stub.posts[0]?.body).toEqual({
        act: 'handled_by_hand',
        version: 38,
        namespace: 'SITE',
        headerId: '4702',
        note: 'Seen on the lab screen',
      });
      // What did not follow a record is said where it was asked, and stays until it is read
      await lab.getByRole('button', { name: 'Typed in by hand: control id N3', exact: true }).click();
      await dialog
        .getByRole('textbox', { name: /What was checked, and with whom/ })
        .fill('Seen on the lab screen');
      await dialog.getByRole('button', { name: 'Record it' }).click();
      await expect(dialog.getByRole('alert')).toContainText('Case C-001003 is not closed');
      await expect(dialog.getByRole('button', { name: 'Done' })).toBeFocused();
      expect(await audit(page)).toEqual([]);
      await shot(page, `group-left-to-do-390-${colorScheme}`);
      await dialog.getByRole('button', { name: 'Done' }).click();
      await expect(dialog).toHaveCount(0);
      await expect(
        lab.getByRole('listitem').filter({ hasText: 'Control id N3 (header 4703)' }),
      ).toBeFocused();
    });
  });

test(`a reader without the approver role sees no act, and a link lands on the group's card ${area.tag}`, async ({
  page,
}) => {
  await stubServer(page, 'operator');
  await openIncidents(page, '#group-9');
  await expect(page.getByRole('region', { name: 'Group 9, Imaging' })).toBeInViewport();
  await expect(page.getByRole('button', { name: /Close (the group|its cases)|Typed in/ })).toHaveCount(0);
});
