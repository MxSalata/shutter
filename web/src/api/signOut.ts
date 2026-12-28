import { create } from 'zustand';
import { createJSONStorage, persist } from 'zustand/middleware';

/**
 * How many sign-outs in a row the server has not confirmed: 0 once it does, or once somebody signs in. The browser
 * forgets the person either way, but their session may still be open, so the sign-in page says so and offers another try.
 * It is kept apart from the query cache, which a sign-out empties, and in the tab's `sessionStorage`, since a reload of
 * the sign-in page would otherwise open the app as the person who meant to leave it.
 */
export const useUnconfirmedSignOuts = create<{ count: number }>()(
  persist(() => ({ count: 0 }), {
    name: 'shutter:unconfirmed-sign-outs',
    storage: createJSONStorage(() => sessionStorage),
  }),
);
