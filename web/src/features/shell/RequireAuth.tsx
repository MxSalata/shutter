import { Container } from '@mantine/core';
import { Navigate, Outlet, useLocation } from 'react-router';
import { useMe } from '@/api/hooks';
import { useUnconfirmedSignOuts } from '@/api/signOut';
import { ErrorAlert } from '@/components/ErrorAlert';
import { PageSkeleton } from '@/components/PageSkeleton';

/**
 * The gate for every signed-in page: asks the API who is signed in (GET /me), and sends anyone else to sign in. After a
 * sign-out the server did not confirm it would still name the person who left, so everyone signs in again.
 */
export function RequireAuth() {
  const me = useMe();
  const location = useLocation();
  const unconfirmed = useUnconfirmedSignOuts((s) => s.count > 0);
  const signIn = <Navigate to="/login" replace state={{ from: location.pathname + location.search }} />;
  if (unconfirmed) return signIn;
  if (me.isPending) return <PageSkeleton label="Checking your session…" />;
  if (me.isError)
    return (
      <Container size="sm" py={80}>
        <ErrorAlert title="Cannot reach Shutter's API" error={me.error} onRetry={() => void me.refetch()} />
      </Container>
    );
  if (!me.data) return signIn;
  return <Outlet />;
}
