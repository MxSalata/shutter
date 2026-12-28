import { create } from 'zustand';
import { createJSONStorage, persist } from 'zustand/middleware';
import { TRIAL } from '@/env/mode';

/**
 * How many sign-outs in a row the server has not confirmed: 0 once it does, or once somebody signs in. The browser
 * forgets the person either way, but their session may still be open, so the sign-in page says so and offers another try,
 * and until then every page of the app leads there (RequireAuth).
 * It is kept apart from the query cache, which a sign-out empties, and in the tab's `sessionStorage`, since a reload
 * would otherwise open the app as the person who meant to leave it. A trial page has a count of its own: it opens in the
 * same tab, and its sign-out says nothing about the live session.
 */
export const useUnconfirmedSignOuts = create<{ count: number }>()(
  persist(() => ({ count: 0 }), {
    name: TRIAL ? 'shutter:trial:unconfirmed-sign-outs' : 'shutter:unconfirmed-sign-outs',
    storage: createJSONStorage(() => sessionStorage),
  }),
);
