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
  const forget = () => {
    localStorage.clear();
    sessionStorage.clear();
  };
  beforeEach(forget);
  afterEach(() => {
    vi.doUnmock('@/env/mode');
    forget();
  });

  it('outlasts a reload of a live page', async () => {
    (await onPage(false)).setState({ count: 1 });
    expect((await onPage(false)).getState().count).toBe(1);
  });

  it('is there for a new tab, which has the same session and a sessionStorage of its own', async () => {
    (await onPage(false)).setState({ count: 1 });
    sessionStorage.clear();
    expect((await onPage(false)).getState().count).toBe(1);
  });

  it('counts a sign-out that has no answer yet as not confirmed for a new tab, and not for the one that asks', async () => {
    const asks = await onPage(false);
    asks.setState({ asking: true });
    expect(asks.getState().count).toBe(0);
    // The tab that asked can be closed before the answer: nothing is left to take it back, or to say it failed
    expect((await onPage(false)).getState()).toEqual({ count: 1, asking: false });
    asks.setState({ count: 0, asking: false });
    expect((await onPage(false)).getState().count).toBe(0);
  });

  it('is right in this tab when the storage is full, so a confirmed sign-out is not shown as one that was not', async () => {
    const mine = await onPage(false);
    const { recordSignOut } = await import('./signOut');
    const full = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new DOMException('full', 'QuotaExceededError');
    });
    recordSignOut(() => ({ asking: true }));
    expect(mine.getState().asking).toBe(true);
    recordSignOut(() => ({ count: 0, asking: false }));
    expect(mine.getState()).toEqual({ count: 0, asking: false });
    full.mockRestore();
  });

  it('follows what another tab records, and nothing else that it stores', async () => {
    const mine = await onPage(false);
    const { followOtherTabs } = await import('./signOut');
    const changed = vi.fn();
    const stop = followOtherTabs(changed);
    const says = (key: string, count: number) => {
      const oldValue = localStorage.getItem(key);
      const newValue = JSON.stringify({ state: { count }, version: 0 });
      localStorage.setItem(key, newValue);
      window.dispatchEvent(new StorageEvent('storage', { key, oldValue, newValue }));
    };
    says('shutter:something-else', 3);
    expect(changed).not.toHaveBeenCalled();
    says(LIVE, 1);
    expect(mine.getState().count).toBe(1);
    says(LIVE, 0);
    expect(mine.getState().count).toBe(0);
    expect(changed).toHaveBeenCalledTimes(2);
    // Its own sign-out has no answer yet: that answer settles it, not the other tab's
    mine.setState({ asking: true });
    says(LIVE, 0);
    expect(changed).toHaveBeenCalledTimes(2);
    stop();
  });

  it("is not the trial's, which opens from the sign-in page in the same tab and signs out of nothing on the server", async () => {
    (await onPage(false)).setState({ count: 1 });
    const trial = await onPage(true);
    expect(trial.getState().count).toBe(0);
    // Its own sign-out is confirmed in the page, and says nothing of the live system's
    trial.setState({ count: 0 });
    expect(localStorage.getItem(LIVE)).toContain('"count":1');
    expect((await onPage(false)).getState().count).toBe(1);
  });
});
