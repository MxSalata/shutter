import { expect, test, type Page, type Route } from './test';
import fixtures from '../src/mocks/fixtures.json' with { type: 'json' };
import { audit } from './axe';
import { area } from './areas/case';

/**
 * A case whose message has gone since it opened (the engine delivered it, or Shutter sent it again under an outage's
 * approval), and one a person closed, live against a stand-in server that answers `/api/shutter` in the browser, on the
 * build IRIS serves. The page and the list say what became of the message and propose nothing; the close that the next step
 * asks for has its button, and goes to the server with the reason typed.
 */

const CASE = 'C-000003';
const recorded = fixtures.cases[CASE];
const DELIVERED =
  'Delivered by the engine at 07:19 (header 214); accepted on the connection; nothing was resent by Shutter.';
const TWICE = `${DELIVERED} Another attempt reached the receiver too, so it may hold this message twice: check there.`;
const RESENT = 'Resent by Shutter at 07:16 under approval R1-6 by approver; new header 215 Completed.';

type Change = Partial<Record<'state' | 'disposition' | 'headline' | 'outcome' | 'closedAt', string>>;

/** The rows beside the case on the list: one Shutter sent again, one a person closed. */
const OTHERS: (Change & { caseId: string })[] = [
  { caseId: 'C-000901', state: 'resolved', disposition: 'escalate', headline: RESENT },
  {
    caseId: 'C-000902',
    state: 'resolved',
    disposition: 'handled_by_hand',
    headline: 'Handled by the team. RIS holds it once: checked with the RIS desk',
  },
];

async function stubServer(page: Page, first: Change) {
  let now: Change = first;
  const closes: Record<string, unknown>[] = [];
  const unknown: string[] = [];
  const json = (route: Route, body: unknown, status = 200) => route.fulfill({ status, json: body });
  const summary = (c: Change & { caseId?: string }) => ({
    ...recorded.summary,
    writes: 0,
    verification: '',
    scenario: '',
    ...c,
  });
  await page.route('**/api/shutter/**', async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    const path = url.pathname.replace(/^.*\/api\/shutter/, '');
    const c = `/cases/${CASE}`;
    if (request.method() === 'POST') {
      if (path !== `${c}/close`) return json(route, { error: 'not_found', detail: 'Not on the stub' }, 404);
      const body = request.postDataJSON() as { reason: string };
      closes.push(body);
      now = {
        state: 'resolved',
        disposition: 'handled_by_hand',
        headline: `Handled by the team. ${body.reason}`,
        outcome: `Handled by hand, recorded by approver: ${body.reason}`,
        closedAt: '2026-12-30T07:30:00Z',
      };
      return json(route, { caseId: CASE, state: 'closing' }, 202);
    }
    switch (path) {
      case '/me':
        return json(route, {
          username: 'approver',
          operator: true,
          approver: true,
          can: { operate: true, approve: true, configure: true, scenarios: true, liveAgents: true },
        });
      case '/health':
        return json(route, { ok: true, demo: false, version: 'stub', checks: [] });
      case '/settings':
        return json(route, fixtures.settings);
      case '/scenarios':
        return json(route, { scenarios: fixtures.scenarios, run: null });
      case '/site-profile':
        return json(route, fixtures.siteProfile);
      case '/cases': {
        const state = url.searchParams.get('state');
        const rows = [summary({ ...now, caseId: CASE }), ...OTHERS.map(summary)].filter(
          (x) => !state || x.state === state,
        );
        return json(route, { items: rows, total: rows.length });
      }
      case c:
        return json(route, {
          ...recorded.detail,
          outcome: '',
          closedAt: '',
          currentApprovalId: '',
          resends: [],
          scenario: '',
          ...now,
        });
      case `${c}/events`:
        return json(route, []);
      case `${c}/snapshot`:
        return json(route, recorded.snapshot);
      case `${c}/runs`:
      case `${c}/attempts`:
      case `${c}/escalations`:
        return json(route, []);
      case `${c}/approvals`:
        return json(route, { approvals: [], tasks: [] });
      case `${c}/blocked-reason`:
        return json(route, {
          code: 'UNMAPPABLE',
          catalogue: {
            title: 'The engine has delivered this message since',
            prerequisite: "A person's look at the receiver",
            nextAction:
              'Do not send it again and do not enter it by hand: the engine has delivered it since the case opened. Check at the receiver that it is there, then mark the case handled.',
            owner: 'Operator',
            reevaluateWhen: 'A person marks the case handled',
            text: 'A person closes the case.',
          },
          checks: [],
        });
      default:
        // What a server without the route answers: a plan not made, an older server's 404
        unknown.push(path);
        return json(route, { error: 'not_found', detail: 'Not on the stub' }, 404);
    }
  });
  return { closes, unknown };
}

const openCase = async (page: Page) => {
  await page.goto(`./#/cases/${CASE}`);
  await expect(page.getByRole('heading', { name: `Case ${CASE}`, exact: true })).toBeVisible();
};

/** Saves a picture for the record when E2E_SHOTS names a folder. */
async function shot(page: Page, name: string) {
  if (!process.env.E2E_SHOTS) return;
  await page.screenshot({ path: `${process.env.E2E_SHOTS}/${name}.png`, fullPage: true });
}

test.beforeEach(({ page }) =>
  page.addInitScript(() => localStorage.setItem('shutter:live-welcome:v1', '2026-11-02T09:00:00Z')),
);

for (const width of [1440, 390])
  test.describe(`a case whose message has gone since, ${width} px ${area.tag}`, () => {
    test.use({ viewport: { width, height: 900 } });

    test('says so in every part, and is closed from its page with what was checked', async ({ page }) => {
      const { closes } = await stubServer(page, {
        state: 'escalated',
        disposition: 'escalate',
        headline: DELIVERED,
      });
      await openCase(page);
      await expect(page.locator('.page-lead-strong')).toHaveText(DELIVERED);
      const outcome = page.getByRole('region', { name: 'Outcome' });
      await expect(outcome.getByTestId('outcome-line')).toHaveText(
        'Delivered by the engine: a person checks',
      );
      await expect(outcome.getByText('Transfer: delivered by the engine', { exact: true })).toBeVisible();
      await expect(
        page.getByRole('img', { name: /^Where it failed: .*: delivered by the engine\./ }),
      ).toBeVisible();
      // Nobody has looked there, so it is not drawn as good news
      await expect(page.getByText('Not checked at the receiver', { exact: true }).first()).toBeVisible();
      await expect(page.locator('.fm-now')).toHaveCount(0);
      await expect(page.getByText(/^Proposed:/)).toHaveCount(0);
      const action = page.getByTestId('case-action');
      await expect(action).toHaveAccessibleName('Needs you: check, then mark as handled');
      await shot(page, `gone-open-${width}`);
      expect(await audit(page)).toEqual([]);
      await action.click();
      const panel = page.getByRole('region', { name: 'Escalations' });
      await panel.getByRole('button', { name: 'Mark as handled…' }).click();
      const dialog = page.getByRole('dialog', { name: `Mark ${CASE} as handled` });
      await dialog.getByRole('textbox', { name: /What was checked or done/ }).fill('RIS holds it once');
      await dialog.getByRole('button', { name: 'Close the case' }).click();
      await expect(dialog).toBeHidden();
      expect(closes).toEqual([expect.objectContaining({ reason: 'RIS holds it once' })]);
      // Closed: what the person wrote, and nothing about a correction nobody made
      await expect(page.locator('.page-lead-strong')).toHaveText('Handled by the team. RIS holds it once');
      await expect(page.getByText(/corrected/)).toHaveCount(0);
      await shot(page, `gone-closed-by-a-person-${width}`);
    });

    test('is never all clear once closed where the receiver may hold it twice', async ({ page }) => {
      await stubServer(page, { state: 'resolved', disposition: 'resend', headline: TWICE, outcome: TWICE });
      await openCase(page);
      await expect(page.locator('.page-lead-strong')).toHaveText(TWICE);
      await expect(page.getByTestId('case-action')).toHaveAccessibleName(
        'Check at the receiver: it may hold this message twice',
      );
      await shot(page, `gone-twice-${width}`);
      await page.goto('./#/cases');
      const row = page.getByRole('row').filter({ has: page.getByRole('link', { name: CASE }) });
      await expect(row).toContainText('it may hold this message twice: check there.');
      await expect(row).toContainText('None: the engine has delivered it');
      const again = page.getByRole('row').filter({ has: page.getByRole('link', { name: 'C-000901' }) });
      await expect(again).toContainText('None: Shutter has sent it again');
      const sideways = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
      expect(sideways).toBeLessThanOrEqual(0);
      await shot(page, `gone-list-${width}`);
    });
  });

test.describe(`the tiles of the Cases list with both kinds of them ${area.tag}`, () => {
  test('stand in one row for each group, none alone under the others and none stretched', async ({
    page,
  }) => {
    await stubServer(page, { state: 'resolved', disposition: 'resend', headline: DELIVERED });
    await page.goto('./#/cases');
    await expect(page.getByRole('button', { name: /^1 Delivered by the engine/ })).toBeVisible();
    await expect(page.getByRole('button', { name: /^1 Sent again, approved/ })).toBeVisible();
    for (const width of [1280, 1440, 1920]) {
      await page.setViewportSize({ width, height: 900 });
      const groups = await page.evaluate(() =>
        [...document.querySelectorAll('.cases-tiles')].map((g) =>
          [...g.querySelectorAll('.stat-tile')].map((t) => {
            const r = t.getBoundingClientRect();
            return { top: Math.round(r.top), height: r.height };
          }),
        ),
      );
      expect(groups.map((g) => g.length)).toEqual([3, 5]);
      for (const g of groups) expect(new Set(g.map((t) => t.top)).size, `one row at ${width}`).toBe(1);
      const heights = groups.flat().map((t) => t.height);
      expect(Math.max(...heights), `none stretched at ${width}`).toBeLessThan(1.5 * Math.min(...heights));
    }
  });
});
