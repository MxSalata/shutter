import { MantineProvider } from '@mantine/core';
import { Notifications, notifications } from '@mantine/notifications';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { http, HttpResponse } from 'msw';
import { MemoryRouter } from 'react-router';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { sampleGroup, sampleMessage, sampleMessages, sampleParts } from '@/mocks/groupSamples';
import { mockGroups, moveGroupOn, type GroupsMock } from '@/mocks/groups';
import { resetMock } from '@/mocks/handlers';
import { server } from '@/mocks/node';
import { layer1Words } from '@/test/words';
import { theme } from '@/theme';
import { GROUP_CARD_BUDGET } from '../wordBudget';
import { GroupSection } from './GroupSection';

beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => {
  server.resetHandlers();
  mockGroups(null);
});
afterAll(() => server.close());
beforeEach(() => {
  resetMock('approver');
  notifications.clean();
  server.events.removeAllListeners();
});

/** The section over a live system's groups; `at` is the address it was opened at. */
function show(state: Partial<GroupsMock> & Pick<GroupsMock, 'groups'>, at = '/incidents') {
  mockGroups({ parts: sampleParts(['causes']), ...state });
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const drawn = render(
    <MantineProvider theme={theme}>
      <Notifications />
      <QueryClientProvider client={client}>
        <MemoryRouter initialEntries={[at]}>
          <GroupSection />
        </MemoryRouter>
      </QueryClientProvider>
    </MantineProvider>,
  );
  return { ...drawn, client };
}

/** Every request the section makes: what it read, and each change with its body and the two headers the contract asks for. */
function recordRequests() {
  const gets: string[] = [];
  const posts: { path: string; body: Record<string, unknown>; csrf: string | null; key: string | null }[] =
    [];
  server.events.on('request:start', async ({ request }) => {
    const url = new URL(request.url);
    if (request.method === 'GET') gets.push(url.pathname + url.search);
    else
      posts.push({
        path: url.pathname,
        body: (await request.clone().json()) as Record<string, unknown>,
        csrf: request.headers.get('X-Requested-With'),
        key: request.headers.get('Idempotency-Key'),
      });
  });
  return { gets, posts };
}

const card = () => screen.findByTestId('group');
const openMessages = async () =>
  userEvent.click(within(await card()).getByRole('button', { name: /^The messages/ }));

describe('the card', () => {
  it('reads in the order a person needs: what happened, who to call, what to check, the codes, since when, the last one', async () => {
    show({
      groups: [
        sampleGroup({
          previous: {
            id: '3',
            closedAt: '2025-01-03T10:00:00Z',
            closedBy: 'A. Smith',
            reason: 'table fixed',
          },
          words: ['Lab refused 37 messages for one cause.', 'The codes below are what it sent.'],
        }),
      ],
    });
    const text = (await card()).textContent ?? '';
    const order = [
      'Lab refused 37 messages for one cause.',
      'The codes below are what it sent.',
      'Lab systems, extension 1234',
      "The lab's test code table, screen T4",
      '103',
      '27 Dec',
      'The same cause was closed on 3 Jan 2025 by A. Smith: table fixed',
      'The messages (37)',
    ].map((t) => text.indexOf(t));
    expect(order.every((at) => at >= 0)).toBe(true);
    expect([...order].sort((a, b) => a - b)).toEqual(order);
  });

  it('says that nobody is named to call, and leaves out what nobody gave', async () => {
    show({ groups: [sampleGroup({ call: null, runbook: null, codes: [{ code: null, count: 37 }] })] });
    const c = within(await card());
    expect(c.getByText('Nobody is named in the site profile')).toBeInTheDocument();
    expect(c.queryByText('Check')).toBeNull();
    expect(c.queryByText('Codes')).toBeNull();
  });

  it('does not repeat what the server’s sentences say already', async () => {
    show({
      groups: [
        sampleGroup({
          words: ['Lab has not answered 42 messages.', 'Call: Lab systems, extension 1234.'],
        }),
      ],
    });
    expect(within(await card()).getAllByText(/Lab systems, extension 1234/)).toHaveLength(1);
  });

  it('draws markup in a name, a label and a code as text', async () => {
    const { container } = show({
      groups: [
        sampleGroup({
          receiver: '<img src=x onerror=alert(1)>Lab',
          label: '<script>alert(2)</script>',
          words: ['<b>Lab</b> refused 37 messages for one cause: <script>alert(2)</script>.'],
          codes: [{ code: '<i>103</i>', count: 37 }],
          call: '<a href="https://example.org">the lab</a>',
        }),
      ],
      members: { '7': [sampleMessage(1, { code: '<u>103</u>', controlId: '<s>N1</s>' })] },
    });
    await openMessages();
    expect(await screen.findByText('<u>103</u>')).toBeInTheDocument();
    expect(screen.getByRole('heading', { name: '<img src=x onerror=alert(1)>Lab' })).toBeInTheDocument();
    expect(screen.getByText('<i>103</i>')).toBeInTheDocument();
    expect(screen.getByText(/<s>N1<\/s>/)).toBeInTheDocument();
    expect(container.querySelector('img, script, b, i, u, s, a[href^="https://example.org"]')).toBeNull();
  });

  it('puts each code in a fixed-width chip, cut at 40 characters, with how many came with it', async () => {
    show({
      groups: [
        sampleGroup({
          codes: [
            { code: '103', count: 30 },
            { code: 'X'.repeat(60), count: 5 },
            { code: null, count: 2 },
          ],
        }),
      ],
    });
    const c = within(await card());
    expect(c.getByText('103')).toHaveClass('code-chip');
    expect(c.getByText(`${'X'.repeat(40)}…`)).toHaveClass('code-chip');
    expect(c.getByText('no code')).toBeInTheDocument();
    expect(c.getByText('30 messages')).toBeInTheDocument();
  });

  it('says how many are still open when some are done', async () => {
    show({ groups: [sampleGroup({ openCount: 12 })] });
    expect(within(await card()).getByText('12 of 37')).toBeInTheDocument();
  });

  it('keeps its first layer within the word budget', async () => {
    show({ groups: [sampleGroup()] });
    expect(layer1Words(await card()).length).toBeLessThanOrEqual(GROUP_CARD_BUDGET);
  });
});

describe('the messages', () => {
  it('are read only when opened, 100 a page, the next page on its own', async () => {
    const { gets } = recordRequests();
    show({ groups: [sampleGroup({ openCount: 230, listed: 230 })], members: { '7': sampleMessages(230) } });
    await card();
    expect(gets.filter((g) => g.includes('/groups/7'))).toEqual([]);
    await openMessages();
    const list = await screen.findByRole('list', { name: 'Messages 1 to 100 of 230' });
    expect(within(list).getAllByRole('listitem')).toHaveLength(100);
    expect(gets.filter((g) => g.includes('/groups/7'))).toEqual(['/api/shutter/groups/7?page=1']);
    await userEvent.click(screen.getByRole('button', { name: 'Page 3' }));
    const last = await screen.findByRole('list', { name: 'Messages 201 to 230 of 230' });
    expect(within(last).getAllByRole('listitem')).toHaveLength(30);
    expect(gets.at(-1)).toBe('/api/shutter/groups/7?page=3');
  });

  it('says that 5,000 of 7,310 are listed', async () => {
    show({
      groups: [
        sampleGroup({
          kind: 'no_answer',
          openCount: 5000,
          listed: 5000,
          overflow: 2310,
          words: [
            'Lab accepted 7310 messages and its application has not answered them within 4 hours.',
            '5000 of 7310 are listed. This group does not close by itself.',
          ],
        }),
      ],
      members: { '7': sampleMessages(120) },
    });
    const c = within(await card());
    expect(c.getByText('5000 of 7310 are listed. This group does not close by itself.')).toBeInTheDocument();
    await userEvent.click(c.getByRole('button', { name: 'The messages (5,000 of 7,310 are listed)' }));
    expect(await screen.findByRole('list', { name: 'Messages 1 to 100 of 5,000' })).toBeInTheDocument();
  });

  it('give what the Message Viewer needs, the case, and what was seen of the patient', async () => {
    show({
      groups: [sampleGroup({ cause: 'patient_not_found', openCount: 2, listed: 3 })],
      members: {
        '7': [
          sampleMessage(1, { seen: { word: 'failed', headerId: '4650', at: '2025-01-02T14:10:00Z' } }),
          sampleMessage(2, { controlId: null, caseId: null }),
          sampleMessage(3, {
            state: 'handled_by_hand',
            by: 'A. Smith',
            stateAt: '2026-12-27T15:00:00Z',
            acts: [],
          }),
        ],
      },
    });
    await openMessages();
    expect(await screen.findByText(/Header ids are in SITE/)).toBeInTheDocument();
    const [first, second, third] = within(
      await screen.findByRole('list', { name: 'Messages 1 to 3 of 3' }),
    ).getAllByRole('listitem');
    expect(first).toHaveTextContent('Control id N1 (header 4701)');
    expect(within(first).getByRole('link', { name: 'C-001001' })).toHaveAttribute('href', '/cases/C-001001');
    expect(first).toHaveTextContent(/failed on 2 Jan 2025 14:10 \(header 4650\)/);
    expect(second).toHaveTextContent('Control id not read (header 4702)');
    expect(second).toHaveTextContent('No case');
    expect(within(third).getByText('Typed in by hand')).toBeInTheDocument();
    expect(within(third).getByText(/^by A\. Smith/)).toHaveTextContent(/^by A\. Smith, 27 Dec, 15:00:00$/);
    expect(within(third).queryByRole('button')).toBeNull();
  });

  it('say once what stands on many of them alike', async () => {
    const seen = { word: 'none', since: '2024-12-27T09:00:00Z' };
    show({
      groups: [sampleGroup({ cause: 'patient_not_found', openCount: 3, listed: 3 })],
      members: { '7': sampleMessages(3, { seen }) },
    });
    await openMessages();
    const all = await screen.findAllByText(/which is as far back as Shutter read/);
    expect(all).toHaveLength(1);
    expect(all[0]).toHaveTextContent(/^3 of these messages: No A28 or other registration/);
    expect(screen.getAllByText(/, no registration seen/)).toHaveLength(3);
  });

  it('list what people did with the group', async () => {
    show({
      groups: [sampleGroup()],
      members: { '7': sampleMessages(1) },
      events: {
        '7': [
          { at: '2026-12-27T09:12:10Z', kind: 'opened', detail: '', by: 'system' },
          {
            at: '2026-12-27T15:00:00Z',
            kind: 'close_cases',
            detail: '20 cases: table fixed',
            by: 'A. Smith',
          },
        ],
      },
    });
    await openMessages();
    const done = await screen.findByRole('list', { name: 'What was done' });
    expect(within(done).getAllByRole('listitem')).toHaveLength(1);
    expect(done).toHaveTextContent('20 cases: table fixed');
    expect(done).toHaveTextContent('A. Smith');
  });

  it('say when they could not be read, with a way to try again', async () => {
    show({ groups: [sampleGroup()] });
    server.use(
      http.get('*/api/shutter/groups/7', () => HttpResponse.json({ error: 'server_error' }, { status: 500 })),
    );
    await openMessages();
    expect(await screen.findByText("The group's messages could not be read")).toBeInTheDocument();
    expect(await screen.findByRole('button', { name: 'Try again' })).toBeInTheDocument();
  });
});

describe('what a person may do', () => {
  it('is only what the server lists', async () => {
    show({ groups: [sampleGroup({ acts: ['close'] })], members: { '7': [sampleMessage(1, { acts: [] })] } });
    const c = within(await card());
    expect(await c.findByRole('button', { name: 'Close the group…' })).toBeInTheDocument();
    expect(c.queryByRole('button', { name: /Close its cases/ })).toBeNull();
    await openMessages();
    await screen.findByRole('list', { name: /^Messages 1/ });
    expect(screen.queryByRole('button', { name: /Typed in/ })).toBeNull();
  });

  it('is nothing for a reader without the approver role', async () => {
    resetMock('operator');
    show({ groups: [sampleGroup()], members: { '7': sampleMessages(2) } });
    await openMessages();
    await screen.findByRole('list', { name: /^Messages 1/ });
    expect(screen.queryByRole('button', { name: /Close|Typed in/ })).toBeNull();
  });

  it('an act of a later version that this page does not know is not offered', async () => {
    show({ groups: [sampleGroup({ acts: ['send_again'] })] });
    await card();
    expect(screen.queryByRole('button', { name: /send/i })).toBeNull();
    expect(screen.queryByTestId('group-acts')).toBeNull();
  });
});

describe('closing the group', () => {
  it('says what it does, asks for a reason, and names the version it read', async () => {
    const { posts } = recordRequests();
    show({ groups: [sampleGroup()] });
    await userEvent.click(await screen.findByRole('button', { name: 'Close the group…' }));
    const dialog = within(await screen.findByRole('dialog', { name: 'Close the group' }));
    expect(dialog.getByTestId('confirm-consequence')).toHaveTextContent(
      'The group leaves this page with its 37 open messages. Nothing is sent, and no case is closed.',
    );
    expect(dialog.getByText(/The next refusal with this cause opens a new group/)).toBeInTheDocument();
    const go = dialog.getByRole('button', { name: 'Close the group' });
    expect(go).toBeDisabled();
    await userEvent.type(dialog.getByLabelText('Why it is closed'), '  The lab added the code  ');
    await userEvent.click(go);
    expect(await screen.findByText('Group closed')).toBeInTheDocument();
    expect(posts).toHaveLength(1);
    expect(posts[0]).toMatchObject({
      path: '/api/shutter/groups/7/acts',
      body: { act: 'close', version: 38, reason: 'The lab added the code' },
      csrf: 'Shutter',
    });
    expect(posts[0].key).toBeTruthy();
    // Closed: it leaves the list, and its dialog with it; the keyboard is left at the groups, not at the top of the page
    await waitFor(() => expect(screen.queryByTestId('group')).toBeNull());
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    await waitFor(() => expect(screen.getByRole('heading', { name: 'Groups' })).toHaveFocus());
  });

  it('on a 409 reads the group again, says so, keeps the reason, and names the new version', async () => {
    const { gets, posts } = recordRequests();
    show({ groups: [sampleGroup()] });
    await userEvent.click(await screen.findByRole('button', { name: 'Close the group…' }));
    const dialog = within(await screen.findByRole('dialog', { name: 'Close the group' }));
    await userEvent.type(dialog.getByLabelText('Why it is closed'), 'table fixed');
    moveGroupOn('7', { openCount: 38, listed: 38, words: ['Lab refused 38 messages for one cause.'] });
    const before = gets.length;
    await userEvent.click(dialog.getByRole('button', { name: 'Close the group' }));
    expect(await dialog.findByRole('alert')).toHaveTextContent(
      'Nothing was changed. The group moved on since you read it. It has been read again',
    );
    expect(await screen.findByText('Lab refused 38 messages for one cause.')).toBeInTheDocument();
    expect(gets.length).toBeGreaterThan(before);
    await userEvent.click(dialog.getByRole('button', { name: 'Close the group' }));
    expect(await screen.findByText('Group closed')).toBeInTheDocument();
    expect(posts.map((p) => p.body)).toEqual([
      { act: 'close', version: 38, reason: 'table fixed' },
      { act: 'close', version: 39, reason: 'table fixed' },
    ]);
    // A refused try is never replayed: the second one has its own key
    expect(posts[0].key).not.toBe(posts[1].key);
  });

  it('still says so when somebody else closed it, and the card has gone', async () => {
    show({ groups: [sampleGroup()] });
    await userEvent.click(await screen.findByRole('button', { name: 'Close the group…' }));
    const dialog = within(await screen.findByRole('dialog', { name: 'Close the group' }));
    await userEvent.type(dialog.getByLabelText('Why it is closed'), 'table fixed');
    moveGroupOn('7', { state: 'closed', acts: [] });
    await userEvent.click(dialog.getByRole('button', { name: 'Close the group' }));
    await waitFor(() => expect(screen.queryByTestId('group')).toBeNull());
    expect(await screen.findByText('Nothing was changed. Group 7 is closed.')).toBeInTheDocument();
  });

  it('does not say again a refusal that was read, when the card goes later', async () => {
    const { client } = show({ groups: [sampleGroup()] });
    await userEvent.click(await screen.findByRole('button', { name: 'Close the group…' }));
    const dialog = within(await screen.findByRole('dialog', { name: 'Close the group' }));
    await userEvent.type(dialog.getByLabelText('Why it is closed'), 'table fixed');
    moveGroupOn('7');
    await userEvent.click(dialog.getByRole('button', { name: 'Close the group' }));
    await dialog.findByRole('alert');
    await userEvent.click(dialog.getByRole('button', { name: 'Cancel' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    moveGroupOn('7', { state: 'closed', acts: [] });
    await client.invalidateQueries();
    await waitFor(() => expect(screen.queryByTestId('group')).toBeNull());
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('never calls an answer that was lost a refusal, and does not let it be sent twice', async () => {
    show({ groups: [sampleGroup()] });
    server.use(http.post('*/api/shutter/groups/7/acts', () => HttpResponse.error()));
    await userEvent.click(await screen.findByRole('button', { name: 'Close the group…' }));
    const dialog = within(await screen.findByRole('dialog', { name: 'Close the group' }));
    await userEvent.type(dialog.getByLabelText('Why it is closed'), 'table fixed');
    await userEvent.click(dialog.getByRole('button', { name: 'Close the group' }));
    expect(await dialog.findByText('No answer came back')).toBeInTheDocument();
    expect(dialog.getByRole('button', { name: 'Close the group' })).toBeDisabled();
  });
});

describe('closing its cases', () => {
  const held = () => ({
    groups: [sampleGroup({ openCount: 201, listed: 201 })],
    members: { '7': sampleMessages(201) },
    heldCases: ['C-001001'],
  });

  it('says what it leaves alone, sends its own body, and then says how many are left', async () => {
    const { posts } = recordRequests();
    show(held());
    await userEvent.click(await screen.findByRole('button', { name: 'Close its cases…' }));
    const dialog = within(await screen.findByRole('dialog', { name: 'Close its cases' }));
    expect(dialog.getByTestId('confirm-consequence')).toHaveTextContent(
      "The group's open cases are closed as handled by hand, up to 200 at a time. Nothing is sent.",
    );
    expect(dialog.getByText(/waits for an approval or is still moving is left as it is/)).toBeInTheDocument();
    await userEvent.type(dialog.getByLabelText('What was done'), 'table fixed, results re-entered');
    await userEvent.click(dialog.getByRole('button', { name: 'Close its cases' }));
    expect(
      await screen.findByText(/200 cases are being closed as handled by hand\. 1 is left/),
    ).toBeInTheDocument();
    expect(posts.map((p) => p.body)).toEqual([
      { act: 'close_cases', version: 38, reason: 'table fixed, results re-entered' },
    ]);
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
  });

  it('on a 409 reads the group again and names the new version', async () => {
    const { posts } = recordRequests();
    show(held());
    await userEvent.click(await screen.findByRole('button', { name: 'Close its cases…' }));
    const dialog = within(await screen.findByRole('dialog', { name: 'Close its cases' }));
    await userEvent.type(dialog.getByLabelText('What was done'), 'table fixed');
    moveGroupOn('7', { words: ['Lab refused 202 messages.'] });
    await userEvent.click(dialog.getByRole('button', { name: 'Close its cases' }));
    expect(await dialog.findByRole('alert')).toHaveTextContent('It has been read again');
    expect(await screen.findByText('Lab refused 202 messages.')).toBeInTheDocument();
    await userEvent.click(dialog.getByRole('button', { name: 'Close its cases' }));
    await waitFor(() => expect(posts).toHaveLength(2));
    expect(posts.map((p) => p.body.version)).toEqual([38, 39]);
  });
});

describe('typed in by hand at the receiving system', () => {
  const two = () => ({
    groups: [sampleGroup({ openCount: 2, listed: 2 })],
    members: { '7': sampleMessages(2) },
  });
  const ask = async () => {
    await openMessages();
    await userEvent.click(await screen.findByRole('button', { name: 'Typed in by hand: control id N2' }));
    return within(await screen.findByRole('dialog', { name: 'Typed in by hand' }));
  };

  it('says what Shutter does and what it cannot stop, asks what was checked and with whom, and names the message', async () => {
    const { posts } = recordRequests();
    show(two());
    const dialog = await ask();
    expect(dialog.getByTestId('confirm-consequence')).toHaveTextContent(
      'Shutter will not send this message. Somebody can still resend it from the Message Viewer: tell the integration team.',
    );
    const go = dialog.getByRole('button', { name: 'Record it' });
    expect(go).toBeDisabled();
    await userEvent.type(
      dialog.getByLabelText('What was checked, and with whom'),
      'Seen on the lab screen with J. Jones',
    );
    await userEvent.click(go);
    expect(await screen.findByText('Control id N2: typed in by hand')).toBeInTheDocument();
    expect(posts).toHaveLength(1);
    expect(posts[0]).toMatchObject({
      path: '/api/shutter/groups/7/acts',
      body: {
        act: 'handled_by_hand',
        version: 38,
        namespace: 'SITE',
        headerId: '4702',
        note: 'Seen on the lab screen with J. Jones',
      },
      csrf: 'Shutter',
    });
    expect(posts[0].key).toBeTruthy();
    // The list is read again: the message is done, and offers it no more
    await waitFor(() =>
      expect(screen.queryByRole('button', { name: 'Typed in by hand: control id N2' })).toBeNull(),
    );
    expect(await screen.findByText('Typed in by hand')).toBeInTheDocument();
    // The button is gone, so the keyboard is left on the message's row: the next one is a Tab away
    await waitFor(() => expect(screen.getByText(/^Control id N2/).closest('li')).toHaveFocus());
  });

  it('says what did not follow the record where it was asked, and announces it', async () => {
    show({ ...two(), heldCases: [sampleMessage(2).caseId!] });
    const dialog = await ask();
    await userEvent.type(dialog.getByLabelText('What was checked, and with whom'), 'Seen on the lab screen');
    await userEvent.click(dialog.getByRole('button', { name: 'Record it' }));
    expect(await screen.findByText('Recorded, with something left to do')).toBeInTheDocument();
    const left = within(screen.getByRole('dialog', { name: 'Typed in by hand' }));
    expect(left.getByRole('alert')).toHaveTextContent(
      'Shutter will not send control id N2.Case C-001002 is not closed: it is waiting for an approval, so its plan has to be decided first.',
    );
    expect(left.queryByRole('textbox')).toBeNull();
    await waitFor(() => expect(left.getByRole('button', { name: 'Done' })).toHaveFocus());
    await userEvent.click(left.getByRole('button', { name: 'Done' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    expect(await screen.findByText(/^by approver/)).toBeInTheDocument();
    await waitFor(() => expect(screen.getByText(/^Control id N2/).closest('li')).toHaveFocus());
  });

  it('keeps saying it when that was the last open message and the group has left the page', async () => {
    show(two());
    server.use(
      http.post('*/api/shutter/groups/7/acts', () => {
        moveGroupOn('7', { state: 'closed', closedBy: 'Group Watch', openCount: 0, acts: [] });
        return HttpResponse.json({
          ...sampleGroup({ state: 'closed', acts: [] }),
          notDone: ['Case C-001002 is not closed: the workflow could not be reached.'],
        });
      }),
    );
    const dialog = await ask();
    await userEvent.type(dialog.getByLabelText('What was checked, and with whom'), 'Seen on the lab screen');
    await userEvent.click(dialog.getByRole('button', { name: 'Record it' }));
    await waitFor(() => expect(screen.queryByTestId('group')).toBeNull());
    expect(await screen.findByRole('alert')).toHaveTextContent(
      'Case C-001002 is not closed: the workflow could not be reached.',
    );
  });

  it('is recorded although another message joined the group meanwhile: sent once more with the new version', async () => {
    const { posts } = recordRequests();
    show(two());
    const dialog = await ask();
    await userEvent.type(dialog.getByLabelText('What was checked, and with whom'), 'Seen on the lab screen');
    moveGroupOn('7', { words: ['Lab refused 3 messages.'] });
    await userEvent.click(dialog.getByRole('button', { name: 'Record it' }));
    expect(await screen.findByText('Recorded. Shutter will not send it.')).toBeInTheDocument();
    expect(posts.map((p) => p.body.version)).toEqual([38, 39]);
    // The key of the refused try would only bring the refusal back
    expect(posts[0].key).not.toBe(posts[1].key);
    expect(await screen.findByText('Lab refused 3 messages.')).toBeInTheDocument();
  });

  it('shows who recorded it when somebody else did meanwhile, and tries no more than once more', async () => {
    const { posts } = recordRequests();
    show(two());
    const dialog = await ask();
    await userEvent.type(dialog.getByLabelText('What was checked, and with whom'), 'Seen on the lab screen');
    moveGroupOn(
      '7',
      { openCount: 1 },
      {
        headerId: '4702',
        state: 'handled_by_hand',
        by: 'A. Smith',
        stateAt: '2026-12-27T14:05:00Z',
        acts: [],
      },
    );
    await userEvent.click(dialog.getByRole('button', { name: 'Record it' }));
    expect(
      await screen.findByText(
        'Nothing was changed. Already recorded by A. Smith on 2026-12-27 at 14:05 UTC.',
      ),
    ).toBeInTheDocument();
    expect(posts.map((p) => p.body.version)).toEqual([38, 39]);
    // The group as it is now: the message is done, by whom, and offers the act no more
    expect(await screen.findByText(/^by A\. Smith/)).toBeInTheDocument();
    expect(
      screen.queryByRole('button', { name: 'Typed in by hand: control id N2', hidden: true }),
    ).toBeNull();
  });

  it('on a second 409 reads the group again, says so and keeps the words', async () => {
    const { posts } = recordRequests();
    show(two());
    let version = 38;
    server.use(
      http.post('*/api/shutter/groups/7/acts', () => {
        version += 1;
        return HttpResponse.json(
          { error: 'version_changed', detail: 'The group has moved on', currentVersion: version },
          { status: 409 },
        );
      }),
    );
    const dialog = await ask();
    const field = dialog.getByLabelText('What was checked, and with whom');
    await userEvent.type(field, 'Seen on the lab screen');
    await userEvent.click(dialog.getByRole('button', { name: 'Record it' }));
    expect(await dialog.findByRole('alert')).toHaveTextContent('It has been read again');
    expect(field).toHaveValue('Seen on the lab screen');
    expect(posts.map((p) => p.body.version)).toEqual([38, 39]);
  });

  it('keeps the server’s word on who recorded it first', async () => {
    show(two());
    server.use(
      http.post('*/api/shutter/groups/7/acts', () =>
        HttpResponse.json(
          { error: 'wrong_state', detail: 'A. Smith recorded this message on 3 Jan at 10:12' },
          { status: 409 },
        ),
      ),
    );
    const dialog = await ask();
    await userEvent.type(dialog.getByLabelText('What was checked, and with whom'), 'Seen on the lab screen');
    await userEvent.click(dialog.getByRole('button', { name: 'Record it' }));
    expect(await dialog.findByRole('alert')).toHaveTextContent(
      'Nothing was changed. A. Smith recorded this message on 3 Jan at 10:12.',
    );
  });
});

describe('a link to one group', () => {
  const scrolled = vi.fn();
  beforeEach(() => {
    scrolled.mockReset();
    Element.prototype.scrollIntoView = function (this: Element) {
      scrolled(this.id);
    };
  });

  it('lands on its card once the list has loaded', async () => {
    show({ groups: [sampleGroup({ id: '9', receiver: 'Imaging' }), sampleGroup()] }, '/incidents#group-7');
    await screen.findAllByTestId('group');
    await waitFor(() => expect(scrolled).toHaveBeenCalledWith('group-7'));
  });

  it('shows a group that is closed by now, with who closed it and why, and nothing to do', async () => {
    show(
      {
        groups: [
          sampleGroup({
            state: 'closed',
            openCount: 0,
            closedBy: 'A. Smith',
            closedAt: '2025-01-03T10:00:00Z',
            reason: 'table fixed',
            acts: [],
          }),
        ],
        parts: sampleParts(),
        members: { '7': sampleMessages(1, { state: 'closed', acts: [] }) },
      },
      '/incidents#group-7',
    );
    const c = within(await card());
    expect(c.getByText('Closed on 3 Jan 2025 by A. Smith: table fixed')).toBeInTheDocument();
    expect(c.queryByRole('button', { name: /Close/ })).toBeNull();
    await waitFor(() => expect(scrolled).toHaveBeenCalledWith('group-7'));
  });

  it('says that a group is no longer kept', async () => {
    show({ groups: [], parts: sampleParts() }, '/incidents#group-99');
    expect(
      await screen.findByText(
        'Group 99 is no longer kept: closed groups are removed after the retention days.',
      ),
    ).toBeInTheDocument();
  });
});
