import { MantineProvider } from '@mantine/core';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor } from '@testing-library/react';
import { http, HttpResponse } from 'msw';
import { MemoryRouter } from 'react-router';
import { afterAll, afterEach, beforeAll, beforeEach, expect, it } from 'vitest';
import { resetMock } from '@/mocks/handlers';
import { server } from '@/mocks/node';
import { theme } from '@/theme';
import { GroupSection } from './GroupSection';
import type { GroupPart, MessageGroup, MessageGroupList } from './types';

beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());
beforeEach(() => resetMock('approver'));

const part = (name: string, changes: Partial<GroupPart> = {}): GroupPart => ({
  name,
  on: name === 'settle',
  inBuild: name === 'settle',
  lastAt: null,
  lastOkAt: null,
  error: null,
  ...changes,
});
const OFF = ['notices', 'causes', 'settle', 'answers', 'census'].map((n) => part(n));

const group: MessageGroup = {
  id: '7',
  kind: 'cause',
  state: 'open',
  version: 38,
  receiver: 'Lab',
  openCount: 37,
  listed: 37,
  overflow: 0,
  codes: [{ code: '103', count: 37 }],
  words: ['Lab refused 37 messages for one cause: <b>No such test</b>.'],
  acts: ['close'],
};

/** Renders the section over an answer, and waits until it was asked for. */
async function show(answer: MessageGroupList | null, status = 200) {
  let asked = 0;
  if (answer)
    server.use(
      http.get('*/api/shutter/groups', () => {
        asked += 1;
        return HttpResponse.json(answer, { status });
      }),
    );
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const view = render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={client}>
        <MemoryRouter>
          <GroupSection />
        </MemoryRouter>
      </QueryClientProvider>
    </MantineProvider>,
  );
  await waitFor(() => expect(client.getQueryState(['groups'])?.status).not.toBe('pending'));
  if (answer) expect(asked).toBeGreaterThan(0);
  return view;
}

it('shows nothing after an upgrade: no group, every part off', async () => {
  await show({ items: [], parts: OFF });
  expect(screen.queryByTestId('groups')).toBeNull();
  expect(screen.queryByText('Groups')).toBeNull();
});

it('shows nothing where the server has no such route, as the trial', async () => {
  await show(null);
  expect(screen.queryByTestId('groups')).toBeNull();
});

it('shows an open group with the server’s sentences, as text', async () => {
  await show({ items: [group], parts: OFF });
  expect(await screen.findByRole('heading', { name: 'Lab' })).toBeInTheDocument();
  expect(screen.getByText('Lab refused 37 messages for one cause: <b>No such test</b>.')).toBeInTheDocument();
});

it('says that a part is on with nothing found, and which part this release does nothing with', async () => {
  await show({
    items: [],
    parts: [part('causes', { on: true, inBuild: true }), part('notices', { on: true }), part('settle')],
  });
  expect(await screen.findByText('No groups are open.')).toBeInTheDocument();
  expect(screen.getByText(/does nothing with it yet: Notices\./)).toBeInTheDocument();
});

it('names a part whose last poll failed', async () => {
  await show({
    items: [],
    parts: [part('causes', { on: true, inBuild: true, error: 'the namespace SITE cannot be read' })],
  });
  expect(
    await screen.findByText(/Grouping refusals by cause: the namespace SITE cannot be read/),
  ).toBeInTheDocument();
});

it('says when the groups could not be read', async () => {
  await show({ items: [], parts: [] }, 500);
  expect(await screen.findByText('The groups could not be read')).toBeInTheDocument();
});
