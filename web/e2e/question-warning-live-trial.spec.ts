import { expect, test, type Page, type Route } from './test';
import fixtures from '../src/mocks/fixtures.json' with { type: 'json' };
import { area } from './areas/shell';
import { audit, choosePastel, MODES } from './axe';

/**
 * A question that may hold a patient's number, in a browser: the server stops it (409 patient_number_seen, CONTRACTS
 * 21.10) and the person decides in a dialog over the panel, which is beside the page on a laptop and over it on a phone.
 * Here for what only a browser shows: the key that presses a button types nothing into the box behind it, Escape closes
 * the dialog and not the panel, and the dialog passes axe in the five appearances. The `iris-trial` project picks this
 * file up by its name's ending, since only the build IRIS serves takes a question of one's own; a stand-in answers
 * `/api/shutter` in the browser, so nothing here reaches IRIS.
 */

const CASE = 'C-000008';
const recorded = fixtures.cases[CASE];
const ME = {
  username: 'approver',
  operator: true,
  approver: true,
  can: { operate: true, approve: true, configure: true, scenarios: true, liveAgents: true },
};
const WARNING =
  "Your question may hold a patient's number, and it would be sent to the model as you typed it.";
// A made-up NHS number of the test range
const TYPED = 'Why was 999 000 0018 admitted twice?';

const SIZES = [
  { size: 'a laptop', viewport: { width: 1280, height: 800 }, panelRole: 'region' },
  { size: 'a phone', viewport: { width: 390, height: 844 }, panelRole: 'dialog' },
] as const;
const PLACES = [
  { about: 'a page', address: './#/cases', name: 'Ask Shutter', route: '/page-questions' },
  {
    about: 'a case',
    address: `./#/cases/${CASE}?ask=1`,
    name: 'Ask about this case',
    route: `/cases/${CASE}/questions`,
  },
] as const;

/** The stand-in: both routes stop a question until it comes with sendAsTyped true. Returns the questions it got. */
async function stubServer(page: Page) {
  const asked: { path: string; body: Record<string, unknown> }[] = [];
  const json = (route: Route, body: unknown, status = 200) => route.fulfill({ status, json: body });
  await page.route('**/api/shutter/**', async (route) => {
    const request = route.request();
    const path = new URL(request.url()).pathname.replace(/^.*\/api\/shutter/, '');
    const c = `/cases/${CASE}`;
    if (request.method() === 'POST') {
      const body = request.postDataJSON() as Record<string, unknown>;
      asked.push({ path, body });
      if (body.sendAsTyped !== true)
        return json(route, { error: 'patient_number_seen', detail: WARNING }, 409);
      return json(
        route,
        path === '/page-questions'
          ? { questionId: 'P-000101', page: 'cases', state: 'pending', askedBy: 'approver' }
          : { questionId: 'Q-000099', conversation: 'c9', turn: 1, tier: 'explain', source: 'free' },
        202,
      );
    }
    switch (path) {
      case '/me':
        return json(route, ME);
      case '/health':
        return json(route, { ok: true, demo: false, version: 'stub', checks: [] });
      case '/settings':
        return json(route, fixtures.settings);
      case '/scenarios':
        return json(route, { scenarios: fixtures.scenarios, run: null });
      case '/site-profile':
        return json(route, fixtures.siteProfile);
      case '/cases':
        return json(route, { items: [recorded.summary], total: 1 });
      case '/page-questions/P-000101':
        return json(route, { questionId: 'P-000101', page: 'cases', question: TYPED, state: 'pending' });
      case c:
        return json(route, recorded.detail);
      case `${c}/events`:
        return json(route, recorded.events);
      case `${c}/snapshot`:
        return json(route, recorded.snapshot);
      case `${c}/runs`:
        return json(route, recorded.runs);
      case `${c}/plan`:
        return json(route, recorded.plan);
      case `${c}/approvals`:
        return json(route, recorded.approvals);
      case `${c}/attempts`:
      case `${c}/escalations`:
        return json(route, []);
      case `${c}/questions`:
        return json(route, { items: [], total: 0 });
      case `${c}/questions/suggested`:
        return json(route, { scenario: 'S8', conversations: [] });
      default:
        return json(route, { error: 'not_found', detail: 'Not on the stub' }, 404);
    }
  });
  return asked;
}

const dialog = (page: Page) => page.getByRole('dialog', { name: 'Check your question' });
const change = (page: Page) => dialog(page).getByRole('button', { name: 'Change the question' });
const box = (page: Page) => page.getByRole('textbox', { name: 'Your own question' });
const ask = (page: Page) => page.getByRole('button', { name: 'Ask', exact: true }).click();

/** Opens the panel at a place, types the question and presses Ask: the dialog is up, its first button focused. */
async function askThere(page: Page, place: (typeof PLACES)[number]) {
  await page.goto(place.address);
  if (place.about === 'a page') await page.getByRole('button', { name: 'Ask Shutter', exact: true }).click();
  await box(page).fill(TYPED);
  await ask(page);
  await expect(change(page)).toBeFocused();
}

/** Saves a picture for the record when E2E_SHOTS names a folder. */
async function shot(page: Page, name: string) {
  if (process.env.E2E_SHOTS) await page.screenshot({ path: `${process.env.E2E_SHOTS}/${name}.png` });
}

// A live Home's first visit offers the trial ("New here?"): it was seen before, so nothing is over the page
test.beforeEach(({ page }) =>
  page.addInitScript(() => localStorage.setItem('shutter:live-welcome:v1', '2026-11-02T09:00:00Z')),
);

for (const { size, viewport, panelRole } of SIZES)
  test.describe(`a patient's number typed in a question, on ${size} ${area.tag}`, () => {
    test.use({ viewport });

    for (const place of PLACES)
      test(`about ${place.about}: the person decides, by the keyboard alone`, async ({ page }) => {
        const asked = await stubServer(page);
        await askThere(page, place);
        const panel = page.getByRole(panelRole, { name: place.name, exact: true });
        await expect(dialog(page).getByText(WARNING)).toBeVisible();
        expect(asked).toHaveLength(1);
        expect(asked[0]).toMatchObject({ path: place.route, body: { question: TYPED } });

        // Enter on Change the question: the box has the text and the focus, and no line break of that key
        await page.keyboard.press('Enter');
        await expect(dialog(page)).toHaveCount(0);
        await expect(box(page)).toBeFocused();
        await expect(box(page)).toHaveValue(TYPED);

        // Escape says the same, and the panel stays
        await ask(page);
        await expect(change(page)).toBeFocused();
        await page.keyboard.press('Escape');
        await expect(dialog(page)).toHaveCount(0);
        await expect(panel).toBeVisible();
        await expect(box(page)).toBeFocused();
        await expect(box(page)).toHaveValue(TYPED);
        expect(asked).toHaveLength(2);
        expect(asked[1].body).not.toHaveProperty('sendAsTyped');

        // Send it as it is, one Tab further: the same question once more, as typed, and the box is empty
        await ask(page);
        await expect(change(page)).toBeFocused();
        await page.keyboard.press('Tab');
        await expect(dialog(page).getByRole('button', { name: 'Send it as it is' })).toBeFocused();
        await page.keyboard.press('Enter');
        await expect(dialog(page)).toHaveCount(0);
        await expect(box(page)).toHaveValue('');
        expect(asked).toHaveLength(4);
        expect(asked[3].body).toEqual({ ...asked[2].body, sendAsTyped: true });

        // The next Escape is the panel's again
        await expect(panel).toBeVisible();
        await panel.getByRole('heading', { name: place.name, exact: true }).focus();
        await page.keyboard.press('Escape');
        await expect(panel).toHaveCount(0);
      });

    for (const { colorScheme, contrast, palette } of MODES) {
      const mode = `${palette === 'pastel' ? 'pastel' : colorScheme}${contrast === 'more' ? ', high contrast' : ''}`;
      test.describe(`accessibility of the dialog (axe-core, WCAG 2.1 A/AA), ${mode}`, () => {
        test.use({ colorScheme, contrast });
        if (palette === 'pastel') test.beforeEach(({ page }) => choosePastel(page));

        test('over the panel about a page', async ({ page }) => {
          await stubServer(page);
          await askThere(page, PLACES[0]);
          expect(await audit(page)).toEqual([]);
          await shot(page, `question-warning-${size.replace(/^a /, '')}-${mode.replace(/\W+/g, '-')}`);
        });
      });
    }
  });
