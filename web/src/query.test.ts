import { afterEach, describe, expect, it, vi } from 'vitest';
import { SIGNED_OUT } from '@/api/endedSession';
import { useUnconfirmedSignOuts } from '@/api/signOut';
import { ApiError } from '@/lib/errors';
import { forgetSessionOn401, queryClient } from './query';

const unauthorized = (path: string) => new ApiError({ status: 401, method: 'GET', path, body: null });

describe('forgetSessionOn401', () => {
  it('signs the person out when a page call says the session ended', () => {
    queryClient.setQueryData(['me'], { username: 'approver' });
    forgetSessionOn401(unauthorized('/cases'));
    expect(queryClient.getQueryData(['me'])).toBeNull();
  });

  it('leaves the session alone for a wrong password or the session check itself', () => {
    queryClient.setQueryData(['me'], { username: 'approver' });
    forgetSessionOn401(unauthorized('/session'));
    forgetSessionOn401(unauthorized('/me'));
    forgetSessionOn401(new ApiError({ status: 403, method: 'GET', path: '/cases', body: null }));
    expect(queryClient.getQueryData(['me'])).toEqual({ username: 'approver' });
  });
});

describe("another tab's sign-out", () => {
  const KEY = 'shutter:unconfirmed-sign-outs';
  const stored = (count: number) => JSON.stringify({ state: { count }, version: 0 });
  const elsewhere = (count: number) => {
    const oldValue = localStorage.getItem(KEY);
    localStorage.setItem(KEY, stored(count));
    window.dispatchEvent(new StorageEvent('storage', { key: KEY, oldValue, newValue: stored(count) }));
  };
  const broughtBack = () => window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }));
  afterEach(() => {
    useUnconfirmedSignOuts.setState({ count: 0, asking: false });
    localStorage.clear();
  });

  it('is this one too: who was signed in is forgotten here', () => {
    queryClient.setQueryData(['me'], { username: 'approver' });
    elsewhere(1);
    expect(useUnconfirmedSignOuts.getState().count).toBe(1);
    expect(queryClient.getQueryData(['me'])).toBeUndefined();
  });

  it('takes with it what this tab held, so that whoever signs in there finds nothing of it here', () => {
    const heard = vi.fn();
    window.addEventListener(SIGNED_OUT, heard);
    queryClient.setQueryData(['cases'], [{ id: 1 }]);
    elsewhere(1);
    expect(heard).toHaveBeenCalledTimes(1);
    expect(queryClient.getQueryData(['cases'])).toBeUndefined();
    // A second try there, and the sign-in after it, are no new sign-out
    elsewhere(2);
    elsewhere(0);
    expect(heard).toHaveBeenCalledTimes(1);
    window.removeEventListener(SIGNED_OUT, heard);
  });

  it('takes it along in a tab that was asleep too, and hears of it when the server has confirmed it', () => {
    queryClient.setQueryData(['cases'], [{ id: 1 }]);
    localStorage.setItem(KEY, stored(0));
    window.dispatchEvent(new StorageEvent('storage', { key: KEY, oldValue: null, newValue: stored(1) }));
    expect(queryClient.getQueryData(['cases'])).toBeUndefined();
    expect(useUnconfirmedSignOuts.getState().count).toBe(0);
  });

  it('is found by a page that Back brings back as it was left, which heard of nothing', () => {
    queryClient.setQueryData(['me'], { username: 'approver' });
    queryClient.setQueryData(['cases'], [{ id: 1 }]);
    localStorage.setItem(KEY, stored(1));
    window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: false }));
    expect(queryClient.getQueryData(['cases'])).toBeDefined();
    broughtBack();
    expect(useUnconfirmedSignOuts.getState().count).toBe(1);
    expect(queryClient.getQueryData(['me'])).toBeUndefined();
    expect(queryClient.getQueryData(['cases'])).toBeUndefined();
  });

  it('or nobody signed out: that page asks who is signed in now, and keeps what it shows until it knows', () => {
    queryClient.setQueryData(['me'], { username: 'approver' });
    broughtBack();
    expect(queryClient.getQueryData(['me'])).toEqual({ username: 'approver' });
    expect(queryClient.getQueryState(['me'])?.isInvalidated).toBe(true);
  });

  it('asks again who is signed in once it is over, so the page opens for nobody it knew before', () => {
    elsewhere(1);
    // The sign-in page asked meanwhile, and the session was still there
    queryClient.setQueryData(['me'], { username: 'approver' });
    elsewhere(0);
    expect(queryClient.getQueryData(['me'])).toBeUndefined();
  });
});
