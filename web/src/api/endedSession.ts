import type { QueryClient } from '@tanstack/react-query';
import { TRIAL } from '@/env/mode';

/** The window event of a sign-out, for the parts of the page that keep state of their own (the guide). */
export const SIGNED_OUT = 'shutter:signed-out';

/** Who was signed in last on the page with these answers, in lower case; nobody after a sign-out. */
const last = new WeakMap<QueryClient, string>();

/** Tells every part of the page that the person has left: each forgets what it held of them. */
export function announceSignOut(client: QueryClient): void {
  last.delete(client);
  window.dispatchEvent(new Event(SIGNED_OUT));
}

/**
 * Takes the person the server names, and answers whether it is somebody else than the page had before, which counts as a
 * sign-out of that one. A session can end without a sign-out (it expired, or the server dropped it), and somebody can sign
 * in on another tab: they must not find the earlier person's drafts here. The same person, in any letter case, keeps them,
 * and so does a trial's visitor, who goes from one role to the other.
 */
export function takeOver(client: QueryClient, username: string): boolean {
  const now = username.toLowerCase();
  const before = last.get(client);
  const somebodyElse = !TRIAL && before !== undefined && before !== now;
  if (somebodyElse) announceSignOut(client);
  last.set(client, now);
  return somebodyElse;
}
