import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const LIVE = 'shutter:unconfirmed-sign-outs';

/** The count as a page of the tab has it when it loads: a live page, or a trial page (`?trial`). */
async function onPage(trial: boolean) {
  vi.resetModules();
  vi.doMock('@/env/mode', async (importOriginal) => ({
    ...(await importOriginal<typeof import('@/env/mode')>()),
    TRIAL: trial,
  }));
  return (await import('./signOut')).useUnconfirmedSignOuts;
}

describe('the count of sign-outs that were not confirmed', () => {
  beforeEach(() => sessionStorage.clear());
  afterEach(() => {
    vi.doUnmock('@/env/mode');
    sessionStorage.clear();
  });

  it('outlasts a reload of a live page', async () => {
    (await onPage(false)).setState({ count: 1 });
    expect((await onPage(false)).getState().count).toBe(1);
  });

  it("is not the trial's, which opens from the sign-in page in the same tab and signs out of nothing on the server", async () => {
    (await onPage(false)).setState({ count: 1 });
    const trial = await onPage(true);
    expect(trial.getState().count).toBe(0);
    // Its own sign-out is confirmed in the page, and says nothing of the live system's
    trial.setState({ count: 0 });
    expect(sessionStorage.getItem(LIVE)).toContain('"count":1');
    expect((await onPage(false)).getState().count).toBe(1);
  });
});
