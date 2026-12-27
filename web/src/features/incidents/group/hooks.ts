import { useQuery } from '@tanstack/react-query';
import { api } from '@/api/client';
import type { MessageGroupList } from './types';

/*
 * The group routes' hooks, kept with the incidents page as the outages' are. A server or trial with no group routes (404, or
 * 501 not_in_trial) reads as "no groups, nothing turned on".
 */

function absent(e: unknown): boolean {
  const status = (e as { status?: number } | null)?.status;
  return status === 404 || status === 501;
}

/** The open groups and the parts of Group Watch; null when this server has no group routes. */
export function useGroups() {
  return useQuery({
    queryKey: ['groups'],
    queryFn: async (): Promise<MessageGroupList | null> => {
      try {
        return await api.get<MessageGroupList>('/groups?state=open');
      } catch (e) {
        if (absent(e)) return null;
        throw e;
      }
    },
    refetchInterval: 15_000,
  });
}
