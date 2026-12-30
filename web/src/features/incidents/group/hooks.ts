import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { createContext } from 'react';
import { api, newIdempotencyKey, seg } from '@/api/client';
import { isApiError } from '@/lib/errors';
import type { AnswersView, GroupActAnswer, MessageGroupDetail, MessageGroupList } from './types';

/*
 * The group routes' hooks, kept with the incidents page as the outages' are. A server or trial with no group routes (404, or
 * 501 not_in_trial) reads as "no groups, nothing turned on".
 */

function absent(e: unknown): boolean {
  const status = (e as { status?: number } | null)?.status;
  return status === 404 || status === 501;
}

const KEY = ['groups'] as const;

async function openGroups(): Promise<MessageGroupList | null> {
  try {
    return await api.get<MessageGroupList>('/groups?state=open');
  } catch (e) {
    if (absent(e)) return null;
    throw e;
  }
}

/** The open groups and the parts of Group Watch; null when this server has no group routes. */
export function useGroups() {
  return useQuery({ queryKey: KEY, queryFn: openGroups, refetchInterval: 15_000 });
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

/**
 * One group with a page of its messages, the open ones first. The version is in the key, so a group that moved on in the
 * list is read again; the page before stays in view until the next has come.
 */
export function useGroup(id: string, page: number, version: number) {
  return useQuery({
    queryKey: [...KEY, id, page, version],
    queryFn: () => api.get<MessageGroupDetail>(`/groups/${seg(id)}?page=${page}`),
    placeholderData: keepPreviousData,
  });
}

/** A group a link names that is not among the open ones: closed by now, or null when it is no longer kept. */
export function useLinkedGroup(id: string) {
  return useQuery({
    queryKey: [...KEY, id, 'linked'],
    queryFn: async (): Promise<MessageGroupDetail | null> => {
      try {
        return await api.get<MessageGroupDetail>(`/groups/${seg(id)}?page=1`);
      } catch (e) {
        if (absent(e)) return null;
        throw e;
      }
    },
  });
}

export interface GroupActBody {
  act: 'close' | 'close_cases' | 'handled_by_hand';
  /** The version of the group as it was read. */
  version: number;
  reason?: string;
  note?: string;
  namespace?: string;
  headerId?: string;
}

/**
 * How an act ended, where a person still has something to read: `lines` are the server's sentences or this page's, `places`
 * where the keyboard goes once they are read.
 */
export interface Outcome {
  title: string;
  heading: string;
  lines: string[];
  places: HTMLElement[];
}

/** Says an outcome in a dialog of the section's own, which stays although the row or the card it was asked on has gone. */
export const TellOutcome = createContext<(outcome: Outcome) => void>(() => {});

/** The version a refusal says the group has moved on to; undefined for every other error. */
const movedTo = (e: unknown) =>
  isApiError(e) && e.code === 'version_changed'
    ? (e.body as { currentVersion?: number }).currentVersion
    : undefined;

/**
 * An act on a group (CONTRACTS 21.4). A refusal because the group moved on ends only once the group has been read again, so
 * the page can say that it was, and the next try names the version the reader now sees. What is recorded of one message holds
 * whatever joined its group meanwhile, and a busy group moves with each one, so that is sent once more by itself: the server
 * still refuses a message that has ended.
 */
export function useGroupAct(id: string) {
  const client = useQueryClient();
  const readAgain = () => client.invalidateQueries({ queryKey: KEY });
  return useMutation({
    mutationFn: async ({ idempotencyKey, ...body }: GroupActBody & { idempotencyKey: string }) => {
      const send = (act: GroupActBody, key: string) =>
        api.post<GroupActAnswer>(`/groups/${seg(id)}/acts`, act, { idempotencyKey: key });
      try {
        return await send(body, idempotencyKey);
      } catch (e) {
        const version = body.act === 'handled_by_hand' ? movedTo(e) : undefined;
        if (version === undefined) throw e;
        return await send({ ...body, version }, newIdempotencyKey());
      }
    },
    onSuccess: async (_answer, { act }) => {
      // The cases it closes move on their own page and list
      if (act !== 'close')
        for (const queryKey of [['cases'], ['case']]) void client.invalidateQueries({ queryKey });
      await readAgain();
    },
    onError: (e) => {
      const again = readAgain();
      return isApiError(e) && e.isConflict ? again : undefined;
    },
  });
}

/**
 * What the receivers' applications answered (CONTRACTS 21.6), asked for only where the site reads answers; null when this
 * server has no such route.
 */
export function useAnswers(on: boolean) {
  return useQuery({
    queryKey: ['answers'],
    queryFn: async (): Promise<AnswersView | null> => {
      try {
        return await api.get<AnswersView>('/answers');
      } catch (e) {
        if (absent(e)) return null;
        throw e;
      }
    },
    enabled: on,
    refetchInterval: 60_000,
  });
}
