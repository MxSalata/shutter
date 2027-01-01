import { create } from 'zustand';
import { createJSONStorage, persist } from 'zustand/middleware';
import { TRIAL } from '@/env/mode';

interface SignOuts {
  /**
   * How many sign-outs in a row the server has not confirmed: 0 once it does, once somebody signs in, or once it says
   * that nobody is signed in (useMe).
   */
  count: number;
  /** This tab has asked the server to end the session and has no answer yet. */
  asking: boolean;
}

const KEY = TRIAL ? 'shutter:trial:unconfirmed-sign-outs' : 'shutter:unconfirmed-sign-outs';

/**
 * The sign-outs the server has not confirmed. The browser forgets the person either way, but their session may still be
 * open, so the sign-in page says so and offers another try, and until then every page of the app leads there
 * (RequireAuth).
 *
 * It is kept apart from the query cache, which a sign-out empties, and in `localStorage`, since every tab of the browser
 * has the one session: a reload or a new tab would otherwise open the app as the person who meant to leave it. One that
 * is still being asked is stored as not confirmed, so a new tab doesn't open the app behind a server that hangs, nor
 * after the tab that asked was closed. A trial page has a count of its own, in its tab: it opens in the same tab, and its
 * sign-out says nothing about the live session.
 */
export const useUnconfirmedSignOuts = create<SignOuts>()(
  persist((): SignOuts => ({ count: 0, asking: false }), {
    name: KEY,
    storage: createJSONStorage(() => (TRIAL ? sessionStorage : localStorage)),
    partialize: ({ count, asking }) => ({ count: count + Number(asking) }),
  }),
);

/**
 * Takes over what another tab of this browser records here, then calls `changed`. Answers the way to stop. A tab that is
 * asking itself waits for its own answer: what is changed under it would take the page away that leads to the sign-in.
 */
export function followOtherTabs(changed: () => void): () => void {
  const stored = (e: StorageEvent) => {
    if (e.key !== KEY || useUnconfirmedSignOuts.getState().asking) return;
    void useUnconfirmedSignOuts.persist.rehydrate();
    changed();
  };
  window.addEventListener('storage', stored);
  return () => window.removeEventListener('storage', stored);
}
