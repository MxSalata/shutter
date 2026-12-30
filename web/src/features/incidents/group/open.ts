import { useQuery } from '@tanstack/react-query';
import { api } from '@/api/client';
import type { MessageGroupList } from './types';

/*
 * The read of the open groups, in a module of its own: the navigation counts them on every page, and the rest of the
 * group routes' hooks stays in the Incidents page's own script.
 */

/** Whether an error means that this server or trial has no group routes: 404, or 501 not_in_trial. */
export function absent(e: unknown): boolean {
  const status = (e as { status?: number } | null)?.status;
  return status === 404 || status === 501;
}

export const KEY = ['groups'] as const;

export async function openGroups(): Promise<MessageGroupList | null> {
  try {
    return await api.get<MessageGroupList>('/groups?state=open');
  } catch (e) {
    if (absent(e)) return null;
    throw e;
  }
}

/** How many groups are open, for the navigation and Home: the same read as the Incidents page's, once a minute elsewhere. */
export function useOpenGroupCount(): number | undefined {
  return useQuery({
    queryKey: KEY,
    queryFn: openGroups,
    refetchInterval: 60_000,
    select: (l) => l?.items?.length ?? 0,
  }).data;
}
