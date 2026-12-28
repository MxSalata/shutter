import { MantineProvider } from '@mantine/core';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { http, HttpResponse } from 'msw';
import { MemoryRouter } from 'react-router';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { answersOf, emptyAnswers, sampleAnswers, sampleGroup, sampleParts } from '@/mocks/groupSamples';
import { mockGroups, type GroupsMock } from '@/mocks/groups';
import { resetMock } from '@/mocks/handlers';
import { server } from '@/mocks/node';
import { theme } from '@/theme';
import { GroupSection } from './GroupSection';

beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => {
  server.resetHandlers();
  mockGroups(null);
});
afterAll(() => server.close());
beforeEach(() => {
  resetMock('operator');
  server.events.removeAllListeners();
});

function show(state: Partial<GroupsMock>) {
  mockGroups({ parts: sampleParts(['answers']), groups: [], ...state });
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={client}>
        <MemoryRouter>
          <GroupSection />
        </MemoryRouter>
      </QueryClientProvider>
    </MantineProvider>,
  );
}

const of = (receiver: string) => screen.findByRole('region', { name: `Answers from ${receiver}` });

describe('the answers of a receiver', () => {
  it('give the week’s figures by message type, and how long answers took', async () => {
    show({ answers: answersOf(sampleAnswers()) });
    const lab = within(await of('Lab'));
    expect(lab.getByText('Measuring')).toBeInTheDocument();
    const table = within(lab.getByRole('table', { name: 'The last 7 days, by message type' }));
    const row = table.getByRole('row', { name: /ORM\^O01/ });
    expect(
      within(row)
        .getAllByRole('cell')
        .map((c) => c.textContent),
    ).toEqual([
      '1,240',
      '1,237',
      '6',
      '3',
      'half within 1 min 35 s, 95% within 40 min, 99% within 1 h 54 min, longest 4 h 12 min',
    ]);
    expect(table.getByRole('row', { name: /ADT\^A08/ })).toHaveTextContent('not answered by this receiver');
    expect(lab.getByText(/12 answers named no message Shutter sent/)).toBeInTheDocument();
    expect(lab.getByText(/2 fitted more than one/)).toBeInTheDocument();
    expect(lab.getByText(/1 could not be read/)).toBeInTheDocument();
  });

  it('suggest a limit for a person to copy, and never as one that was set', async () => {
    const user = userEvent.setup();
    show({ answers: answersOf(sampleAnswers()) });
    const lab = within(await of('Lab'));
    expect(lab.getByText(/Suggested limit: 228 minutes \(3 h 48 min\)/)).toBeInTheDocument();
    expect(lab.getByText(/No limit is in force\. Shutter never sets it/)).toBeInTheDocument();
    await user.click(lab.getByRole('button', { name: 'Copy 228' }));
    expect(await lab.findByRole('button', { name: 'Copied' })).toBeInTheDocument();
    expect(await navigator.clipboard.readText()).toBe('228');
  });

  it('read as not measured yet when every number is null', async () => {
    show({ answers: answersOf(emptyAnswers()) });
    const lab = await of('Lab');
    const row = within(lab).getByRole('row', { name: /ORM\^O01/ });
    expect(
      within(row)
        .getAllByRole('cell')
        .map((c) => c.textContent),
    ).toEqual(['none yet', 'none yet', 'none yet', 'none yet', 'not measured yet']);
    expect(lab).toHaveTextContent('No limit can be suggested yet: that takes 7 days and 100 answers.');
    expect(lab).toHaveTextContent(
      "Shutter can't tell whether this receiver sends a second answer on the connection.",
    );
    expect(lab.textContent).not.toMatch(/null|NaN|undefined|named no message/);
    expect(within(lab).queryByRole('button', { name: /^Copy/ })).toBeNull();
  });

  it('say that they are waited for, with the limit in force', async () => {
    show({
      answers: answersOf(sampleAnswers({ mode: 'on', state: 'judging', limitMinutes: 240 })),
    });
    const lab = within(await of('Lab'));
    expect(lab.getByText('Waiting for answers')).toBeInTheDocument();
    expect(
      lab.getByText(/A message with no answer after 240 minutes \(4 hours\) goes into a group/),
    ).toBeInTheDocument();
    expect(lab.getByText(/The limit in force is 240 minutes \(4 hours\)/)).toBeInTheDocument();
  });

  it('say when Shutter is still catching up', async () => {
    show({ answers: answersOf(sampleAnswers({ mode: 'on', state: 'catching_up', limitMinutes: 240 })) });
    const lab = within(await of('Lab'));
    expect(lab.getByText('Catching up')).toBeInTheDocument();
    expect(lab.getByText(/Nothing is judged until it has/)).toBeInTheDocument();
  });

  it('say that a second answer is thrown away by the engine', async () => {
    show({
      answers: answersOf(
        sampleAnswers({ secondAnswers: { count: 14, lastAt: '2025-01-02T14:10:00Z', canTell: true } }),
      ),
    });
    expect(await of('Lab')).toHaveTextContent(
      'This receiver sends a second answer that the engine throws away. Shutter cannot read it. 14 so far, the last on 2 Jan 2025 14:10.',
    );
  });

  it('say when a second answer could not be seen, and nothing about one before Shutter has looked', async () => {
    const second = (canTell: boolean | null) => ({ count: null, lastAt: null, canTell });
    show({
      answers: answersOf(
        sampleAnswers({ secondAnswers: second(false) }),
        sampleAnswers({ receiver: 'Imaging', secondAnswers: second(null) }),
      ),
    });
    expect(await of('Lab')).toHaveTextContent(
      "Shutter can't tell whether this receiver sends a second answer on the connection.",
    );
    expect(await of('Imaging')).not.toHaveTextContent('second answer');
  });

  it('name the headers of the answers that matched nothing, one click away', async () => {
    show({ answers: answersOf(sampleAnswers()) });
    const lab = within(await of('Lab'));
    await userEvent.click(lab.getByRole('button', { name: 'Answers that named no message (2)' }));
    expect(lab.getByText('9120')).toHaveClass('code-chip');
  });

  it('draw a receiver’s name and the server’s words as text', async () => {
    const { container } = show({
      answers: answersOf(
        sampleAnswers({ receiver: '<b>Lab</b>', state: 'cant_judge', why: '<img src=x> of its answers' }),
      ),
    });
    // In the notice above the groups, and on the receiver's own card
    expect(await screen.findAllByText(/<img src=x> of its answers/)).toHaveLength(2);
    expect(container.querySelector('b, img')).toBeNull();
  });
});

describe('a watch that has gone blind', () => {
  it('is as loud as a part that fails: the same notice, above the groups, with why', async () => {
    show({
      groups: [sampleGroup()],
      parts: sampleParts(['answers', 'causes'], { causes: { error: 'the namespace SITE cannot be read' } }),
      answers: answersOf(
        sampleAnswers({
          mode: 'on',
          state: 'cant_judge',
          limitMinutes: 240,
          why: '34% of its answers name no message Shutter sent',
        }),
      ),
    });
    const blind = (await screen.findByText("Shutter can't judge whether Lab answers")).closest(
      '[data-tone]',
    )!;
    const fault = screen.getByText('Not working').closest('[data-tone]')!;
    expect(blind).toHaveTextContent('34% of its answers name no message Shutter sent');
    expect(blind).toHaveTextContent('A message its application lost would not show here.');
    expect(blind.getAttribute('data-tone')).toBe('attention');
    expect(blind.className).toBe(fault.className);
    const card = screen.getByTestId('group');
    expect(blind.compareDocumentPosition(card) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    const lab = within(await of('Lab'));
    expect(lab.getByText("Can't judge")).toBeInTheDocument();
    expect(
      lab.getByText(
        /34% of its answers name no message Shutter sent\. Nothing is judged until this is mended/,
      ),
    ).toBeInTheDocument();
  });
});

describe('a site that does not wait for answers', () => {
  it('is asked for none, and shows none', async () => {
    const asked: string[] = [];
    server.events.on('request:start', ({ request }) => asked.push(new URL(request.url).pathname));
    show({ parts: sampleParts(['causes']), groups: [sampleGroup()], answers: answersOf(sampleAnswers()) });
    await screen.findByTestId('group');
    expect(asked).toContain('/api/shutter/groups');
    expect(asked).not.toContain('/api/shutter/answers');
    expect(screen.queryByText(/Answers from/)).toBeNull();
  });

  it('says when the answers could not be read, and keeps the groups', async () => {
    show({ groups: [sampleGroup()] });
    server.use(
      http.get('*/api/shutter/answers', () => HttpResponse.json({ error: 'server_error' }, { status: 500 })),
    );
    expect(await screen.findByText("The receivers' answers could not be read")).toBeInTheDocument();
    expect(screen.getByTestId('group')).toBeInTheDocument();
  });

  it('shows none where the server has no such route', async () => {
    const seen: number[] = [];
    show({ groups: [sampleGroup()] });
    server.use(
      http.get('*/api/shutter/answers', () => {
        seen.push(404);
        return HttpResponse.json({ error: 'not_found' }, { status: 404 });
      }),
    );
    await screen.findByTestId('group');
    await waitFor(() => expect(seen.length).toBeGreaterThan(0));
    expect(screen.queryByText("The receivers' answers could not be read")).toBeNull();
  });
});
