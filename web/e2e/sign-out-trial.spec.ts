import { expect, test, type Page, type Route } from './test';
import type { BrowserContext } from '@playwright/test';
import fixtures from '../src/mocks/fixtures.json' with { type: 'json' };

/**
 * Signing out of a live page while the server fails or hangs, on the build IRIS serves against a stand-in for a server.
 * The browser's tabs have one session, so none of them may open the app again as the person who left, and the sign-in
 * page says that the session may still be open and what ends it. Named to end in `trial.spec.ts`, so that the
 * `iris-trial` project, which has the live pages, runs it.
 */
const me = (username: string) => ({
  username,
  operator: true,
  approver: true,
  can: { operate: true, approve: true, configure: true, scenarios: true },
});

/** What the stand-in does with a sign-out. */
type SignOut = 'confirms' | 'fails' | 'hangs';

/** A server with one session for the whole browser, as the real one has: a sign-out that fails leaves it open. */
async function serverFor(context: BrowserContext) {
  const state = { user: 'approver' as string | null, signOut: 'fails' as SignOut, read: [] as string[] };
  await context.addInitScript(() => localStorage.setItem('shutter:live-welcome:v1', 'seen'));
  const json = (route: Route, body: unknown, status = 200) => route.fulfill({ status, json: body });
  await context.route('**/api/shutter/**', async (route) => {
    const request = route.request();
    const path = new URL(request.url()).pathname.replace(/^.*\/api\/shutter/, '');
    if (path === '/health') return json(route, { ok: true, demo: false, version: 'stub', checks: [] });
    if (path === '/session' && request.method() === 'DELETE') {
      if (state.signOut === 'hangs') return; // never answered
      if (state.signOut === 'fails') return json(route, { error: 'unavailable' }, 503);
      state.user = null;
      return json(route, { signedOut: true });
    }
    if (path === '/session') {
      state.user = (request.postDataJSON() as { username: string }).username;
      return json(route, me(state.user));
    }
    if (!state.user) return json(route, { error: 'unauthenticated' }, 401);
    if (path === '/me') return json(route, me(state.user));
    state.read.push(path);
    if (path === '/settings') return json(route, { ...fixtures.settings, live: { enabled: false } });
    if (path === '/site-profile') return json(route, fixtures.siteProfile);
    if (path === '/cases') return json(route, { items: [], total: 0 });
    return json(route, { error: 'not_found', detail: 'Not on the stub' }, 404);
  });
  return state;
}

const account = (page: Page, name: string) => page.getByRole('button', { name: `Signed in as ${name}` });
const said = (page: Page) =>
  page.getByText(
    /^The server did not confirm that you are signed out\. Your session may still be open there/,
  );
const form = (page: Page) => page.getByRole('heading', { level: 1, name: 'Sign in' });

async function open(context: BrowserContext, path: string) {
  const page = await context.newPage();
  await page.goto(`./#${path}`);
  return page;
}

async function signOut(page: Page) {
  await account(page, 'approver').click();
  await page.getByRole('menuitem', { name: 'Sign out' }).click();
}

test('after a sign-out that fails, no tab opens the app before a sign-in', async ({ context }) => {
  const server = await serverFor(context);
  const left = await open(context, '/cases');
  const beside = await open(context, '/cases');
  await expect(account(beside, 'approver')).toBeVisible();
  await expect(account(left, 'approver')).toBeVisible();
  await signOut(left);
  await expect(said(left)).toBeVisible();
  // The tab that was open beside it
  await expect(said(beside)).toBeVisible();
  // A new one, whose server still knows the person who left
  server.read.length = 0;
  const fresh = await open(context, '/cases');
  await expect(said(fresh)).toBeVisible();
  await expect(form(fresh)).toBeVisible();
  await expect(account(fresh, 'approver')).toHaveCount(0);
  expect(server.read).toEqual([]);
  // A try that succeeds there ends it for all of them
  server.signOut = 'confirms';
  await fresh.getByRole('button', { name: 'Try again' }).click();
  for (const page of [fresh, left, beside]) {
    await expect(said(page)).toHaveCount(0);
    await expect(form(page)).toBeVisible();
  }
  expect(server.user).toBeNull();
  expect(server.read).toEqual([]);
});

test('while a sign-out hangs, a new tab asks for a sign-in, and after the tab that asked was closed', async ({
  context,
}) => {
  const server = await serverFor(context);
  server.signOut = 'hangs';
  const left = await open(context, '/cases');
  await expect(account(left, 'approver')).toBeVisible();
  const asked = left.waitForRequest((r) => r.method() === 'DELETE' && r.url().endsWith('/session'));
  await signOut(left);
  await asked;
  const fresh = await open(context, '/cases');
  await expect(said(fresh)).toBeVisible();
  await left.close();
  const later = await open(context, '/cases');
  await expect(said(later)).toBeVisible();
  await expect(account(later, 'approver')).toHaveCount(0);
  // A sign-in opens the page that was asked for, in that tab and in the other
  await later.getByLabel(/User name/).fill('operator');
  await later.getByLabel(/Password/).fill('shutter');
  await later.getByRole('button', { name: /^Sign in$/ }).click();
  await expect(account(later, 'operator')).toBeVisible();
  await expect(account(fresh, 'operator')).toBeVisible();
  await expect(said(fresh)).toHaveCount(0);
});

test('a server that hangs is given 15 seconds, then the page that was open is left and says so', async ({
  context,
}) => {
  const server = await serverFor(context);
  server.signOut = 'hangs';
  const left = await open(context, '/cases');
  await signOut(left);
  await expect(said(left)).toBeVisible({ timeout: 20_000 });
  await expect(account(left, 'approver')).toHaveCount(0);
});

test('a sign-out the server confirms says nothing in any tab', async ({ context }) => {
  const server = await serverFor(context);
  server.signOut = 'confirms';
  const left = await open(context, '/cases');
  const beside = await open(context, '/cases');
  await expect(account(beside, 'approver')).toBeVisible();
  await signOut(left);
  for (const page of [left, beside, await open(context, '/cases')]) {
    await expect(form(page)).toBeVisible();
    await expect(said(page)).toHaveCount(0);
  }
});
