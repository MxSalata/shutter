import type { CaseGroup } from '@/api/types';
import { formatInt } from '@/lib/format';

/**
 * How the case's message stands in one group (CONTRACTS 21.4). A group with no label may be one that no rule of the site's
 * names, so it is never called one cause.
 */
export function groupLineWords(g: CaseGroup): string {
  const n = formatInt(g.listed);
  const one = g.listed <= 1;
  const closed = g.state === 'closed' ? ' The group is closed.' : '';
  const cause = g.label
    ? `${one ? 'The only one so far refused for this cause' : `One of ${n} refused for the same cause`}: ${g.label}.`
    : one
      ? 'The only one so far in its group.'
      : `One of ${n} messages ${g.receiver} refused.`;
  const words: Record<string, string> = {
    cause,
    no_answer: one
      ? `${g.receiver} accepted this message and has not answered in time.`
      : `One of ${n} messages ${g.receiver} accepted and has not answered in time.`,
    no_case: one ? 'A failure that had no case.' : `One of ${n} failures at ${g.receiver} that had no case.`,
  };
  return `${words[g.kind] ?? `One of ${n} messages in a group.`}${closed}`;
}

const MERGE_CAUSES = ['merge_failed', 'demographics_mismatch'];

/** What a failed merge's case has to say beside it: a merge that waits at the receiver is not a refusal (design 5.4). */
export const queuedMerge = (g: Pick<CaseGroup, 'cause'>): string[] =>
  MERGE_CAUSES.includes(g.cause ?? '')
    ? [
        "Shutter sees a failed merge only when the receiver refuses the message. One that waits in the receiver's own queue can't be seen from here: check that queue too.",
      ]
    : [];
