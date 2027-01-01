import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { api } from './client';
import { SIGNED_OUT } from './endedSession';
import { keys, useCasesOnce, useDecideApproval, useMe, useSaveSiteProfile, useSiteEntries } from './hooks';
import type { SiteProfile } from './types';
import { ApiError } from '@/lib/errors';

const client = () => new QueryClient({ defaultOptions: { queries: { retry: false, staleTime: 5_000 } } });
const wrapper =
  (c: QueryClient) =>
  ({ children }: { children: ReactNode }) => <QueryClientProvider client={c}>{children}</QueryClientProvider>;

afterEach(() => {
  vi.restoreAllMocks();
});

describe('useMe', () => {
  const nobody = () => new ApiError({ status: 401, method: 'GET', path: '/me', body: null });
  /** The page while the server names these people, one after the other (null: nobody), and how often it forgot. */
  async function named(...people: (string | null)[]) {
    const c = client();
    const forgets = vi.fn();
    window.addEventListener(SIGNED_OUT, forgets);
    const get = vi.spyOn(api, 'get');
    const answer = (who: string | null) =>
      who ? get.mockResolvedValueOnce({ username: who }) : get.mockRejectedValueOnce(nobody());
    answer(people[0]);
    const { result, unmount } = renderHook(() => useMe(), { wrapper: wrapper(c) });
    await waitFor(() => expect(result.current.data?.username).toBe(people[0]));
    c.setQueryData(keys.case('C-1'), { caseId: 'C-1' });
    for (const who of people.slice(1)) {
      answer(who);
      await act(() => c.invalidateQueries({ queryKey: keys.me }));
      await waitFor(() => expect(result.current.data?.username ?? null).toBe(who));
    }
    window.removeEventListener(SIGNED_OUT, forgets);
    unmount();
    return { kept: c.getQueryData(keys.case('C-1')) !== undefined, forgot: forgets.mock.calls.length };
  }

  it('forgets what the page held once the server names somebody else, who signed in on another tab', async () => {
    expect(await named('ann', 'ben')).toEqual({ kept: false, forgot: 1 });
  });

  it('also when the session had ended in between, and it was this call that heard of it', async () => {
    expect(await named('ann', null, 'ben')).toEqual({ kept: false, forgot: 1 });
  });

  it('keeps it for the same person, in any letter case, after a session that ended', async () => {
    expect(await named('ann', null, 'Ann', 'ann')).toEqual({ kept: true, forgot: 0 });
  });
});

describe('useCasesOnce', () => {
  it('reads the list once: its query is never stale, so a remount asks nothing more', async () => {
    const get = vi.spyOn(api, 'get').mockResolvedValue({ items: [], total: 0 });
    const c = client();
    const filters = { scenario: 'S8', limit: 100 };
    const first = renderHook(() => useCasesOnce(filters), { wrapper: wrapper(c) });
    await waitFor(() => expect(first.result.current.isSuccess).toBe(true));
    const observer = c.getQueryCache().find({ queryKey: keys.cases(filters) })?.observers[0];
    expect(observer?.options.staleTime).toBe(Infinity);
    first.unmount();
    const again = renderHook(() => useCasesOnce(filters), { wrapper: wrapper(c) });
    await waitFor(() => expect(again.result.current.isSuccess).toBe(true));
    expect(get).toHaveBeenCalledTimes(1);
  });

  it('reads the list again after a decision on a held case', async () => {
    const get = vi.spyOn(api, 'get').mockResolvedValue({ items: [], total: 0 });
    vi.spyOn(api, 'post').mockResolvedValue({
      taskId: 't',
      decision: 'approve',
      caseId: 'C1',
      approver: 'a',
    });
    const c = client();
    const filters = { state: 'awaiting_approval', scenario: 'S2', limit: 1 } as const;
    const home = renderHook(() => useCasesOnce(filters), { wrapper: wrapper(c) });
    await waitFor(() => expect(home.result.current.isSuccess).toBe(true));
    home.unmount();
    const decide = renderHook(() => useDecideApproval('C1'), { wrapper: wrapper(c) });
    await act(() =>
      decide.result.current.mutateAsync({
        decision: { decision: 'approve', planDigest: 'd', expectedVersion: 1, comment: '' },
        idempotencyKey: 'k',
      }),
    );
    expect(get).toHaveBeenCalledTimes(1);
    renderHook(() => useCasesOnce(filters), { wrapper: wrapper(c) });
    await waitFor(() => expect(get).toHaveBeenCalledTimes(2));
  });
});

describe('useSiteEntries', () => {
  it('reads the entries again while the page is open, so a suspension made elsewhere shows', async () => {
    vi.spyOn(api, 'get').mockResolvedValue({ items: [], status: {}, catalogueVersion: '' });
    const c = client();
    const entries = renderHook(() => useSiteEntries(), { wrapper: wrapper(c) });
    await waitFor(() => expect(entries.result.current.isSuccess).toBe(true));
    const observer = c.getQueryCache().find({ queryKey: keys.siteEntries })?.observers[0];
    expect(observer?.options.refetchInterval).toBe(15_000);
  });
});

describe('useSaveSiteProfile', () => {
  it("reads the site's own entries again after a save, which rechecks them on the server", async () => {
    const get = vi.spyOn(api, 'get').mockResolvedValue({ items: [], status: {}, catalogueVersion: '' });
    vi.spyOn(api, 'put').mockResolvedValue({ version: 2 });
    const c = client();
    const entries = renderHook(() => useSiteEntries(), { wrapper: wrapper(c) });
    await waitFor(() => expect(entries.result.current.isSuccess).toBe(true));
    expect(get).toHaveBeenCalledTimes(1);
    const save = renderHook(() => useSaveSiteProfile(), { wrapper: wrapper(c) });
    await act(() =>
      save.result.current.mutateAsync({ expectedVersion: 1 } as unknown as SiteProfile & {
        expectedVersion: number;
      }),
    );
    await waitFor(() => expect(get.mock.calls.filter(([path]) => path === '/site-entries')).toHaveLength(2));
  });
});
