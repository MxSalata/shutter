import { MutationCache, QueryCache, QueryClient } from '@tanstack/react-query';
import { SIGNED_OUT, sessionEnded } from '@/api/endedSession';
import { followOtherTabs } from '@/api/signOut';
import { isApiError } from '@/lib/errors';

/**
 * A 401 from any call but the session's own means the session ended (it expired, or the person signed out in
 * another tab): forget who was signed in (keys.me), so RequireAuth sends them to sign in and back again.
 */
export function forgetSessionOn401(error: unknown) {
  if (isApiError(error) && error.isUnauthorized && error.path !== '/me' && error.path !== '/session') {
    rememberWhoLeft();
    queryClient.setQueryData(['me'], null);
  }
}

/** Who it was, so that someone else signing in next on this tab gets none of their page's state. */
function rememberWhoLeft() {
  sessionEnded(queryClient.getQueryData<{ username?: string } | null>(['me'])?.username);
}

export const queryClient = new QueryClient({
  queryCache: new QueryCache({ onError: forgetSessionOn401 }),
  mutationCache: new MutationCache({ onError: forgetSessionOn401 }),
  defaultOptions: {
    queries: {
      staleTime: 5_000,
      refetchOnWindowFocus: false,
      // A 4xx is an answer, not a glitch: retrying it only delays the message.
      retry: (failureCount, error) => {
        if (isApiError(error) && error.status >= 400 && error.status < 500) return false;
        return failureCount < 2;
      },
    },
    mutations: { retry: false },
  },
});

/**
 * Another tab signed out, or somebody signed in there after a sign-out the server did not confirm: the session is the
 * browser's, so this tab asks again who is signed in.
 */
followOtherTabs((signedOut) => {
  rememberWhoLeft();
  if (signedOut) {
    // As in the tab that signed out: the next person may open this one without a sign-in of their own here
    window.dispatchEvent(new Event(SIGNED_OUT));
    queryClient.removeQueries({ predicate: (query) => query.queryKey[0] !== 'me' });
  }
  void queryClient.resetQueries({ queryKey: ['me'] });
});
