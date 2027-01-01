import { afterEach, describe, expect, it, vi } from 'vitest';
import { SIGNED_OUT, takeEndedSession } from '@/api/endedSession';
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
  const elsewhere = (count: number) => {
    localStorage.setItem(KEY, JSON.stringify({ state: { count }, version: 0 }));
    window.dispatchEvent(new StorageEvent('storage', { key: KEY }));
  };
  afterEach(() => {
    useUnconfirmedSignOuts.setState({ count: 0, asking: false });
    localStorage.clear();
  });

  it('is this one too: who was signed in is forgotten here, and known to a next sign-in', () => {
    queryClient.setQueryData(['me'], { username: 'approver' });
    elsewhere(1);
    expect(useUnconfirmedSignOuts.getState().count).toBe(1);
    expect(queryClient.getQueryData(['me'])).toBeUndefined();
    expect(takeEndedSession()).toBe('approver');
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

  it('asks again who is signed in once it is over, so the page opens for nobody it knew before', () => {
    elsewhere(1);
    // The sign-in page asked meanwhile, and the session was still there
    queryClient.setQueryData(['me'], { username: 'approver' });
    elsewhere(0);
    expect(queryClient.getQueryData(['me'])).toBeUndefined();
  });
});
