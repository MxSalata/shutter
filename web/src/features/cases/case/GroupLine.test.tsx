import { MantineProvider } from '@mantine/core';
import { Notifications, notifications } from '@mantine/notifications';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { http, HttpResponse } from 'msw';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { CaseGroup } from '@/api/types';
import fixtures from '@/mocks/fixtures.json';
import { resetMock } from '@/mocks/handlers';
import { server } from '@/mocks/node';
import { theme } from '@/theme';
import CasePage from '../CasePage';
import { groupLineWords } from './groupLineWords';

const group = (changes: Partial<CaseGroup> = {}): CaseGroup => ({
  id: '7',
  kind: 'cause',
  state: 'open',
  receiver: 'Lab',
  label: "Test code not in the lab's table",
  openCount: 37,
  listed: 37,
  ...changes,
});

describe('the words of a case’s group', () => {
  it('say how many share the cause, with the site’s label for it', () => {
    expect(groupLineWords(group())).toBe(
      "One of 37 refused for the same cause: Test code not in the lab's table.",
    );
    expect(groupLineWords(group({ listed: 1210 }))).toMatch(/^One of 1,210 refused/);
  });

  it('claim no shared cause where the group carries no label: no rule may have named one', () => {
    expect(groupLineWords(group({ label: null }))).toBe('One of 37 messages Lab refused.');
  });

  it('are right for one alone, for the other kinds, and once the group is closed', () => {
    expect(groupLineWords(group({ listed: 1 }))).toBe(
      "The only one so far refused for this cause: Test code not in the lab's table.",
    );
    expect(groupLineWords(group({ kind: 'no_answer', label: null, listed: 42 }))).toBe(
      'One of 42 messages Lab accepted and has not answered in time.',
    );
    expect(groupLineWords(group({ kind: 'no_case', label: null, listed: 3 }))).toBe(
      'One of 3 failures at Lab that had no case.',
    );
    expect(groupLineWords(group({ state: 'closed' }))).toBe(
      "One of 37 refused for the same cause: Test code not in the lab's table. The group is closed.",
    );
  });
});

const CASE = 'C-000008';
const detail = fixtures.cases[CASE].detail;

beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());
beforeEach(() => {
  resetMock('approver');
  notifications.clean();
  server.events.removeAllListeners();
});

/** The case page over the recorded case with a 1.6.0 server's two fields; every body sent to /close is recorded. */
function open(more: Record<string, unknown>) {
  const closes: Record<string, unknown>[] = [];
  server.events.on('request:start', async ({ request }) => {
    if (request.method === 'POST' && request.url.endsWith('/close'))
      closes.push((await request.clone().json()) as Record<string, unknown>);
  });
  server.use(
    http.get(`/api/shutter/cases/${CASE}`, () => HttpResponse.json({ ...detail, ...more })),
    // An escalation already sent: the case may then be closed as handled
    http.get(`/api/shutter/cases/${CASE}/escalations`, () =>
      HttpResponse.json([
        {
          seq: 1,
          caseId: CASE,
          state: 'sent',
          teamId: 'integration',
          teamName: 'Integration team',
          to: 'integration@example.nhs.uk',
          cc: '',
          subject: 'Case C-000008',
          body: 'Please correct it by hand',
          bodyDigest: 'sha256:1',
          createdAt: '2026-10-15T10:00:00Z',
          sentAt: '2026-10-15T10:01:00Z',
        },
      ]),
    ),
  );
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const router = createMemoryRouter([{ path: '/cases/:caseId', element: <CasePage /> }], {
    initialEntries: [`/cases/${CASE}`],
  });
  render(
    <MantineProvider theme={theme}>
      <Notifications />
      <QueryClientProvider client={client}>
        <RouterProvider router={router} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  return closes;
}

describe('the group on the case’s page', () => {
  it('links to its card, and draws the label as text', async () => {
    open({ groups: [group({ label: '<img src=x>No such test' })] });
    const line = await screen.findByTestId('case-groups');
    expect(line).toHaveTextContent('One of 37 refused for the same cause: <img src=x>No such test.');
    expect(line.querySelector('img')).toBeNull();
    expect(within(line).getByRole('link', { name: 'See group 7' })).toHaveAttribute(
      'href',
      '/incidents#group-7',
    );
  });

  it('lists each group the case is in', async () => {
    open({ groups: [group({ id: '9' }), group({ id: '7', state: 'closed' })] });
    const line = await screen.findByTestId('case-groups');
    expect(
      within(line)
        .getAllByRole('link')
        .map((a) => a.textContent),
    ).toEqual(['See group 9', 'See group 7']);
  });

  it('says what was seen of the patient, and that a queued merge can’t be seen, from a server that sends them', async () => {
    open({
      groups: [
        group({
          cause: 'merge_failed',
          seen: { word: 'failed', headerId: '4711', at: '2025-01-02T14:10:00Z' },
        }),
      ],
    });
    const line = await screen.findByTestId('case-groups');
    expect(line).toHaveTextContent(/failed on 2 Jan 2025 14:10 \(header 4711\), before this message\./);
    expect(line).toHaveTextContent(
      "Shutter sees a failed merge only when the receiver refuses the message. One that waits in the receiver's own queue can't be seen from here: check that queue too.",
    );
  });

  it('shows nothing for a case in no group, or from an older server', async () => {
    open({});
    await screen.findByRole('region', { name: 'Escalations' });
    expect(screen.queryByTestId('case-groups')).toBeNull();
  });
});

describe('the tick on a hand close', () => {
  const TICK = 'The data was typed in at the receiving system';
  const openDialog = async () => {
    await userEvent.click(await screen.findByRole('button', { name: /Mark as handled by the team/ }));
    return within(await screen.findByRole('dialog', { name: `Mark ${CASE} as handled` }));
  };
  const closesWell = () =>
    server.use(
      http.post(`/api/shutter/cases/${CASE}/close`, () =>
        HttpResponse.json({ caseId: CASE, state: 'closing', requestedBy: 'approver' }, { status: 202 }),
      ),
    );

  it('is offered where the server offers it, says what it does not stop, and goes with the close', async () => {
    const closes = open({ handEntry: { offered: true } });
    closesWell();
    const dialog = await openDialog();
    const tick = dialog.getByRole('checkbox', { name: TICK });
    expect(tick).not.toBeChecked();
    expect(dialog.queryByText(/resend it from the Message Viewer/)).toBeNull();
    await userEvent.click(tick);
    expect(
      dialog.getByText(
        'Shutter will not send this message. Somebody can still resend it from the Message Viewer: tell the integration team.',
      ),
    ).toBeInTheDocument();
    await userEvent.type(
      dialog.getByRole('textbox', { name: /What the team did/ }),
      'Typed in with the ward',
    );
    await userEvent.click(dialog.getByRole('button', { name: 'Close the case' }));
    expect(await screen.findByText(`${CASE} marked as handled`)).toBeInTheDocument();
    expect(closes).toEqual([
      { reason: 'Typed in with the ward', expectedVersion: detail.version, typedIn: true },
    ]);
  });

  it('left alone changes nothing about the close', async () => {
    const closes = open({ handEntry: { offered: true } });
    closesWell();
    const dialog = await openDialog();
    await userEvent.type(dialog.getByRole('textbox', { name: /What the team did/ }), 'Corrected');
    await userEvent.click(dialog.getByRole('button', { name: 'Close the case' }));
    await waitFor(() => expect(closes).toHaveLength(1));
    expect(closes[0]).toEqual({ reason: 'Corrected', expectedVersion: detail.version });
  });

  it('is replaced by the reason where the server does not offer it', async () => {
    // The server's own sentence, as it wrote it: no full stop, and with its capital
    const why =
      "Shutter can't tell which delivery this case is about, so a record would not keep the message from being sent again";
    open({ handEntry: { offered: false, why } });
    const dialog = await openDialog();
    expect(dialog.queryByRole('checkbox')).toBeNull();
    expect(
      dialog.getByText(`This close can't record that the data was typed in at the receiving system. ${why}.`),
    ).toBeInTheDocument();
  });

  it('is for a holder of the approver role alone: an operator who may close sees neither the tick nor the reason', async () => {
    resetMock('operator');
    open({ handEntry: { offered: true } });
    server.use(
      http.get('/api/shutter/site-profile', () =>
        HttpResponse.json({
          ...fixtures.siteProfile,
          profile: {
            ...fixtures.siteProfile.profile,
            approvers: { ...fixtures.siteProfile.profile.approvers, close_needs_approver: false },
          },
        }),
      ),
    );
    const dialog = await openDialog();
    expect(dialog.queryByRole('checkbox')).toBeNull();
    expect(dialog.queryByText(/typed in at the receiving system/)).toBeNull();
  });

  it('says so when the server refuses the record, and the case stays open', async () => {
    open({ handEntry: { offered: true } });
    const dialog = await openDialog();
    await userEvent.click(dialog.getByRole('checkbox', { name: TICK }));
    await userEvent.type(dialog.getByRole('textbox', { name: /What the team did/ }), 'Typed in');
    await userEvent.click(dialog.getByRole('button', { name: 'Close the case' }));
    expect(await dialog.findByText(/does not record that a message was typed in/)).toBeInTheDocument();
    expect(screen.queryByText(`${CASE} marked as handled`)).toBeNull();
  });
});
