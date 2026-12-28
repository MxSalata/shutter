import { MantineProvider } from '@mantine/core';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { http, HttpResponse } from 'msw';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import type { CaseQuestion } from '@/api/types';
import { guideCard } from '@/lib/guideDock';
import fixtures from '@/mocks/fixtures.json';
import { resetMock } from '@/mocks/handlers';
import { server } from '@/mocks/node';
import { startingQuestions } from '@/mocks/questions';
import { theme } from '@/theme';
import { AssistantFrame } from './AssistantSurface';
import { resetAssistantForTests, useAssistant } from './store';

// A question of one's own needs a live page: the trial takes none
vi.mock('@/env/mode', async (importOriginal) => ({
  ...(await importOriginal<typeof import('@/env/mode')>()),
  TRIAL: false,
}));

const BASE = '/api/shutter';
const WARNING =
  "Your question may hold a patient's number, and it would be sent to the model as you typed it.";
const TITLE = 'Check your question';
// A made-up NHS number of the test range
const TYPED = 'Why was 999 000 0018 admitted twice?';

let posts: { key: string | null; body: Record<string, unknown> }[] = [];
/** The questions asked about the case, each a turn the panel shows: its example conversation, then the test's own. */
let turns: CaseQuestion[] = [];

/**
 * The two question routes as CONTRACTS 21.10 has them: a question with a number in it is stopped, 409
 * patient_number_seen, unless it comes with sendAsTyped true. `then` is what one that goes on is answered.
 */
function routes(then?: { status: number; body: Record<string, unknown> }) {
  const ask =
    (accepted: Record<string, unknown>) =>
    async ({ request }: { request: Request }) => {
      const body = (await request.json()) as Record<string, unknown>;
      posts.push({ key: request.headers.get('Idempotency-Key'), body });
      if (/\d{3}/.test(String(body.question)) && body.sendAsTyped !== true)
        return HttpResponse.json({ error: 'patient_number_seen', detail: WARNING }, { status: 409 });
      if (then) return HttpResponse.json(then.body, { status: then.status });
      const question = String(body.question);
      turns.push({ ...turns[0]!, ...accepted, source: 'free', question, state: 'pending', answer: null });
      return HttpResponse.json(accepted, { status: 202 });
    };
  server.use(
    http.get(`${BASE}/settings`, () =>
      HttpResponse.json({ ...fixtures.settings, providerConfigured: true, mock: false }),
    ),
    http.post(`${BASE}/page-questions`, ask({ questionId: 'P-000101', page: 'scenarios', state: 'pending' })),
    http.get(`${BASE}/page-questions/:qid`, () =>
      HttpResponse.json({ questionId: 'P-000101', page: 'scenarios', question: TYPED, state: 'pending' }),
    ),
    http.post(`${BASE}/cases/:id/questions`, ask({ questionId: 'Q-000099', conversation: 'c1', turn: 4 })),
    http.get(`${BASE}/cases/:id/questions`, () => HttpResponse.json({ items: turns, total: turns.length })),
  );
}

beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());
beforeEach(() => {
  resetMock('approver');
  resetAssistantForTests();
  posts = [];
  turns = startingQuestions('C-000008', '2026-12-28T09:00:00Z');
});

/**
 * The panel open on a page or a case, without the page itself. jsdom matches no media query: the drawer. It is open once
 * its heading has taken the focus: a key pressed before that could miss the box.
 */
async function open(path: string, panel: string) {
  const router = createMemoryRouter(
    [
      {
        element: <AssistantFrame />,
        children: [
          { path: '/scenarios', element: <h1>Scenarios</h1> },
          { path: '/cases/:caseId', element: <h1>Case C-000008</h1> },
        ],
      },
    ],
    { initialEntries: [path] },
  );
  useAssistant.getState().setOpen(true);
  render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}>
        <RouterProvider router={router} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  await waitFor(() => expect(screen.getByRole('heading', { name: panel })).toHaveFocus());
}

const box = () => screen.findByRole('textbox', { name: 'Your own question' });
const warned = () => screen.findByRole('dialog', { name: TITLE });
const gone = () =>
  waitFor(() => expect(screen.queryByRole('dialog', { name: TITLE })).not.toBeInTheDocument());

/** Types a question and presses Ask. */
async function type(text: string) {
  await userEvent.type(await box(), text);
  await userEvent.click(screen.getByRole('button', { name: 'Ask' }));
}

describe.each([
  { about: 'a page', path: '/scenarios', panel: 'Ask Shutter', sent: { page: 'scenarios' } },
  {
    about: 'a case',
    path: '/cases/C-000008?ask=1',
    panel: 'Ask about this case',
    sent: { tier: 'explain', conversation: 'c1' },
  },
])("A question about $about that may hold a patient's number", ({ path, panel, sent }) => {
  it('is asked about first, and Change the question keeps what was typed', async () => {
    routes();
    await open(path, panel);
    await type(TYPED);
    const dialog = await warned();
    expect(within(dialog).getByText(WARNING)).toBeInTheDocument();
    const change = within(dialog).getByRole('button', { name: 'Change the question' });
    const send = within(dialog).getByRole('button', { name: 'Send it as it is' });
    await waitFor(() => expect(change).toHaveFocus());
    expect(change.compareDocumentPosition(send)).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
    expect(posts).toHaveLength(1);
    expect(posts[0].body).toMatchObject({ ...sent, question: TYPED });
    expect(posts[0].body).not.toHaveProperty('sendAsTyped');

    await userEvent.click(change);
    await gone();
    expect(await box()).toHaveValue(TYPED);
    expect(await box()).toHaveFocus();
    // Nothing more was sent, and a stop is no fault
    expect(posts).toHaveLength(1);
    expect(screen.queryByText('The question was not asked')).not.toBeInTheDocument();
    expect(screen.queryByText(WARNING)).not.toBeInTheDocument();
  });

  it('takes Escape as Change, and the panel stays open', async () => {
    routes();
    await open(path, panel);
    await type(TYPED);
    await waitFor(async () =>
      expect(within(await warned()).getByRole('button', { name: 'Change the question' })).toHaveFocus(),
    );
    await userEvent.keyboard('{Escape}');
    await gone();
    expect(screen.getByRole('dialog', { name: panel })).toBeInTheDocument();
    expect(await box()).toHaveValue(TYPED);
    expect(await box()).toHaveFocus();
    expect(posts).toHaveLength(1);
    // The next Escape is the panel's again
    await userEvent.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog', { name: panel })).not.toBeInTheDocument());
  });

  it('goes as it is when the person says so, under a key of its own, and the next one is checked again', async () => {
    routes();
    await open(path, panel);
    await type(TYPED);
    await userEvent.click(within(await warned()).getByRole('button', { name: 'Send it as it is' }));
    await gone();
    await waitFor(() => expect(posts).toHaveLength(2));
    expect(posts[1].body).toEqual({ ...posts[0].body, sendAsTyped: true });
    expect(posts[0].key).toBeTruthy();
    expect(posts[1].key).toBeTruthy();
    expect(posts[1].key).not.toBe(posts[0].key);
    // Asked: the box is empty, and the new turn takes the focus, so the next question is typed only after that
    await waitFor(() => expect(screen.getByRole('heading', { name: TYPED })).toHaveFocus());
    expect(await box()).toHaveValue('');

    await type('And 999 000 0026?');
    await warned();
    expect(posts).toHaveLength(3);
    expect(posts[2].body).toMatchObject({ question: 'And 999 000 0026?' });
    expect(posts[2].body).not.toHaveProperty('sendAsTyped');
  });

  it('reads any refusal of the question sent as it is as before, with the text kept', async () => {
    routes({ status: 409, body: { error: 'budget_exhausted', detail: 'The day is spent' } });
    await open(path, panel);
    await type(TYPED);
    await userEvent.click(within(await warned()).getByRole('button', { name: 'Send it as it is' }));
    expect(await screen.findByRole('status')).toHaveTextContent(/budget/i);
    expect(screen.queryByRole('dialog', { name: TITLE })).not.toBeInTheDocument();
    expect(await box()).toHaveValue(TYPED);
  });

  it("says by the box what the check can't see", async () => {
    routes();
    await open(path, panel);
    expect(await box()).toHaveAccessibleDescription(
      /what may be a patient's number, but it can't see a name, a date of birth or a number of a shape it doesn't know\./,
    );
  });

  it('closes alone over the sheet too, which is no dialog of its own', async () => {
    guideCard.set(true);
    try {
      routes();
      await open(path, panel);
      await type(TYPED);
      await waitFor(async () =>
        expect(within(await warned()).getByRole('button', { name: 'Change the question' })).toHaveFocus(),
      );
      await userEvent.keyboard('{Escape}');
      await gone();
      expect(screen.getByRole('region', { name: panel })).toHaveClass('ask-sheet');
      expect(await box()).toHaveValue(TYPED);
      await userEvent.keyboard('{Escape}');
      await waitFor(() => expect(screen.queryByRole('region', { name: panel })).not.toBeInTheDocument());
    } finally {
      guideCard.set(false);
    }
  });
});
