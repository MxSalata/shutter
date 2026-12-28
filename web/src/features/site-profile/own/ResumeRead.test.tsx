import { MantineProvider } from '@mantine/core';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { http, HttpResponse } from 'msw';
import { MemoryRouter } from 'react-router';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { api } from '@/api/client';
import type { SiteEntryDetail } from '@/api/types';
import { resetMock, SITE_ENTRIES_EXAMPLE } from '@/mocks/handlers';
import { server } from '@/mocks/node';
import type { CaseFixture } from '@/mocks/hold';
import { siteEntryHandlers } from '@/mocks/siteEntries';
import { useAppearance } from '@/stores/appearance';
import { theme } from '@/theme';
import { OwnScenarios } from '../OwnScenarios';

/**
 * A suspended entry resumed after a receiver changed kind (CONTRACTS 21.11): both dialogs list what changed since the
 * suspension, as the core gives it, with what each does to the entry; the button waits for a tick; the tick stands for
 * the list it was put on and for no other; and what is sent names every receiver read. Then the trial's own answers.
 */

const BASE = '/api/shutter';
const LONG = { timeout: 5000 };

const example = SITE_ENTRIES_EXAMPLE.items[0]!;
const at = '2026-12-20T09:00:00Z';

type Change = { receiver: string; from: string; to: string; change: 'leaves' | 'enters' | 'none' };
const LAB: Change = {
  receiver: 'Lab Results Out',
  from: 'current_state',
  to: 'orders_results',
  change: 'leaves',
};
const RECORDS: Change = {
  receiver: 'Records Out',
  from: 'history_of_record',
  to: 'current_state',
  change: 'enters',
};

const proofOf = (action: string) => ({
  id: '20',
  version: 1,
  digest: example.digest,
  action,
  passed: true,
  at,
  by: 'colleague',
  origin: 'api',
  result: {
    passed: true,
    action,
    version: 1,
    digest: example.digest!,
    fixtures: [],
    counts: { match: 0, no_match: 0 },
    problems: [],
  },
});

/** The entry as the core describes it while it is suspended; `over` changes it. */
const suspended = (resumeChanges: Change[], over: Record<string, unknown> = {}) => ({
  ...example,
  state: 'suspended',
  suspended: { by: 'colleague', at, reason: 'Too broad' },
  resumeChanges,
  versions: [
    { version: 1, status: 'approved', digest: example.digest, writtenBy: 'author', approvedBy: 'colleague' },
  ],
  proofs: [proofOf('resume'), proofOf('retire')],
  events: [],
  ...over,
});

const waiting = {
  proposal: {
    action: 'resume',
    version: 1,
    digest: example.digest,
    by: 'colleague',
    at,
    proofId: '20',
    standsOn: '20',
    proofCurrent: true,
  },
};

/** Every body the page sent to a site entry route, by its path. */
let sent: { path: string; body: Record<string, unknown> }[] = [];

/** GET /site-entries/L1 answers what `entry` returns when it is asked. */
const serve = (entry: () => Record<string, unknown>) =>
  server.use(http.get(`${BASE}/site-entries/L1`, () => HttpResponse.json(entry())));

/** A change of L1 that is taken, or refused with these changes while `refused` returns some. */
const answer = (path: 'propose' | 'approvals', refused: () => Change[] | null = () => null) =>
  server.use(
    http.post(`${BASE}/site-entries/L1/${path}`, async ({ request }) => {
      sent.push({ path, body: (await request.json()) as Record<string, unknown> });
      const resumeChanges = refused();
      return resumeChanges
        ? HttpResponse.json(
            { error: 'resume_change_unread', detail: 'The site profile changed since', resumeChanges },
            { status: 409 },
          )
        : HttpResponse.json(suspended([]));
    }),
  );

function page() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={client}>
      <MantineProvider theme={theme}>
        <MemoryRouter initialEntries={['/site-profile?own=L1']}>
          <OwnScenarios />
        </MemoryRouter>
      </MantineProvider>
    </QueryClientProvider>,
  );
}

async function open(button: string, dialog: string) {
  const user = userEvent.setup();
  page();
  await user.click(await screen.findByRole('button', { name: button }, LONG));
  return { user, dialog: await screen.findByRole('dialog', { name: dialog }) };
}
const openProposal = () => open('Propose resuming it…', 'Propose resuming L1');
const openReview = () => open('Review the proposal…', 'Approve or reject: L1 version 1');

const TICK = { name: 'I have read what changed.' };

beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());
beforeEach(() => {
  resetMock('approver');
  useAppearance.setState({ detail: 'plain' });
  sent = [];
});

describe('proposing that a suspended entry applies again', () => {
  it('lists each receiver that changed kind with what it does to the entry, and waits for the tick', async () => {
    serve(() =>
      suspended([
        LAB,
        RECORDS,
        { receiver: 'New Out', from: '', to: 'current_state', change: 'none' },
        { receiver: 'Old Out', from: 'current_state', to: '', change: 'none' },
      ]),
    );
    answer('propose');
    const { user, dialog } = await openProposal();
    const list = within(dialog).getByTestId('own-resume-changes');
    expect(list).toHaveTextContent('Receivers whose kind changed since it was suspended (4)');
    const lines = within(list)
      .getAllByRole('listitem')
      .map((l) => l.textContent);
    expect(lines).toEqual([
      "Lab Results Out: was Current state, is now Orders and results. It leaves this entry's pattern: its cases are no longer stopped.",
      "Records Out: was History of record, is now Current state. It comes into this entry's pattern: its cases are stopped too.",
      'New Out: added since, as Current state. It changes nothing for this entry.',
      'Old Out: removed since, was Current state. It changes nothing for this entry.',
    ]);
    const send = within(dialog).getByRole('button', { name: 'Send for approval' });
    expect(send).toBeDisabled();
    await user.click(within(dialog).getByRole('checkbox', TICK));
    expect(send).toBeEnabled();
    await user.click(send);
    await waitFor(() => expect(screen.queryByRole('dialog')).not.toBeInTheDocument(), LONG);
    expect(sent).toEqual([
      {
        path: 'propose',
        body: {
          action: 'resume',
          version: 1,
          digest: example.digest,
          resumeChangesRead: ['Lab Results Out', 'Records Out', 'New Out', 'Old Out'],
        },
      },
    ]);
  }, 60_000);

  it('asks for nothing when no receiver changed, and names nothing as read', async () => {
    serve(() => suspended([]));
    answer('propose');
    const { user, dialog } = await openProposal();
    expect(within(dialog).queryByTestId('own-resume-changes')).not.toBeInTheDocument();
    expect(within(dialog).queryByRole('checkbox')).not.toBeInTheDocument();
    await user.click(within(dialog).getByRole('button', { name: 'Send for approval' }));
    await waitFor(() => expect(sent).toHaveLength(1), LONG);
    expect(sent[0]!.body).toEqual({ action: 'resume', version: 1, digest: example.digest });
  }, 60_000);

  it("says so when what changed can't be told, and asks for a tick all the same", async () => {
    serve(() => suspended([{ receiver: '', from: '', to: '', change: 'none' }]));
    answer('propose');
    const { user, dialog } = await openProposal();
    const list = within(dialog).getByTestId('own-resume-changes');
    expect(list).toHaveTextContent("What changed since it was suspended can't be told");
    expect(within(list).queryByRole('listitem')).not.toBeInTheDocument();
    const send = within(dialog).getByRole('button', { name: 'Send for approval' });
    expect(send).toBeDisabled();
    await user.click(within(dialog).getByRole('checkbox', { name: "I have read that it can't be told." }));
    await user.click(send);
    await waitFor(() => expect(sent).toHaveLength(1), LONG);
    expect(sent[0]!.body.resumeChangesRead).toEqual(['']);
  }, 60_000);

  it('clears the tick when the list changes: refused because another receiver changed since, it shows both and asks again', async () => {
    let changes = [LAB];
    serve(() => suspended(changes));
    answer('propose', () => (changes.length === 1 ? (changes = [LAB, RECORDS]) : null));
    const { user, dialog } = await openProposal();
    await user.click(within(dialog).getByRole('checkbox', TICK));
    await user.click(within(dialog).getByRole('button', { name: 'Send for approval' }));
    expect(await within(dialog).findByRole('alert', {}, LONG)).toHaveTextContent(
      /changed again since you opened this/,
    );
    expect(within(dialog).getAllByRole('listitem')).toHaveLength(2);
    expect(within(dialog).getByRole('checkbox', TICK)).not.toBeChecked();
    const send = within(dialog).getByRole('button', { name: 'Send for approval' });
    expect(send).toBeDisabled();
    await user.click(within(dialog).getByRole('checkbox', TICK));
    await user.click(send);
    await waitFor(() => expect(sent).toHaveLength(2), LONG);
    expect(sent.map((s) => s.body.resumeChangesRead)).toEqual([
      ['Lab Results Out'],
      ['Lab Results Out', 'Records Out'],
    ]);
  }, 60_000);

  it('takes the same receiver changed to another kind for another list', async () => {
    let changes = [LAB];
    serve(() => suspended(changes));
    answer('propose', () =>
      changes[0]!.to === 'orders_results' ? (changes = [{ ...LAB, to: 'history_of_record' }]) : null,
    );
    const { user, dialog } = await openProposal();
    await user.click(within(dialog).getByRole('checkbox', TICK));
    await user.click(within(dialog).getByRole('button', { name: 'Send for approval' }));
    await within(dialog).findByRole('alert', {}, LONG);
    expect(within(dialog).getByRole('listitem')).toHaveTextContent('is now History of record');
    expect(within(dialog).getByRole('checkbox', TICK)).not.toBeChecked();
  }, 60_000);

  it("draws a receiver's name as text, and a kind it doesn't know as the core names it", async () => {
    serve(() => suspended([{ receiver: '<b>Out</b>', from: 'current_state', to: 'imaging', change: 'leaves' }]));
    const { dialog } = await openProposal();
    const line = within(within(dialog).getByTestId('own-resume-changes')).getByRole('listitem');
    expect(line).toHaveTextContent('<b>Out</b>: was Current state, is now imaging.');
    expect(line.querySelector('b')).toBeNull();
  }, 60_000);

  it('asks nothing of a retirement, whatever changed', async () => {
    serve(() => suspended([LAB]));
    answer('propose');
    const { user, dialog } = await open('Propose retiring it…', 'Propose retiring L1');
    expect(within(dialog).queryByTestId('own-resume-changes')).not.toBeInTheDocument();
    await user.click(within(dialog).getByRole('button', { name: 'Send for approval' }));
    await waitFor(() => expect(sent).toHaveLength(1), LONG);
    expect(sent[0]!.body).toEqual({ action: 'retire', version: 1, digest: example.digest });
  }, 60_000);
});

describe("approving that a suspended entry applies again", () => {
  it('asks the approver for a tick of their own, and sends what they read with the approval', async () => {
    serve(() => suspended([LAB], waiting));
    answer('approvals');
    const { user, dialog } = await openReview();
    expect(within(dialog).getByTestId('own-resume-changes')).toHaveTextContent('Lab Results Out');
    const approve = within(dialog).getByRole('button', { name: 'Approve' });
    expect(approve).toBeDisabled();
    await user.type(within(dialog).getByLabelText(/^Reason/), 'Agreed with the ward');
    expect(approve).toBeDisabled();
    await user.click(within(dialog).getByRole('checkbox', TICK));
    await user.click(approve);
    await waitFor(() => expect(sent).toHaveLength(1), LONG);
    expect(sent[0]!.body).toEqual({
      action: 'resume',
      version: 1,
      digest: example.digest,
      decision: 'approve',
      reason: 'Agreed with the ward',
      resumeChangesRead: ['Lab Results Out'],
    });
  }, 60_000);

  it('rejects without a tick, and names nothing as read', async () => {
    serve(() => suspended([LAB], waiting));
    answer('approvals');
    const { user, dialog } = await openReview();
    await user.type(within(dialog).getByLabelText(/^Reason/), 'Not yet');
    await user.click(within(dialog).getByRole('button', { name: 'Reject' }));
    await waitFor(() => expect(sent).toHaveLength(1), LONG);
    expect(sent[0]!.body).toMatchObject({ decision: 'reject' });
    expect(sent[0]!.body).not.toHaveProperty('resumeChangesRead');
  }, 60_000);

  it('shows the new list and asks again when a receiver changed after the dialog was opened', async () => {
    let changes = [LAB];
    serve(() => suspended(changes, waiting));
    answer('approvals', () => (changes.length === 1 ? (changes = [LAB, RECORDS]) : null));
    const { user, dialog } = await openReview();
    await user.type(within(dialog).getByLabelText(/^Reason/), 'Agreed with the ward');
    await user.click(within(dialog).getByRole('checkbox', TICK));
    await user.click(within(dialog).getByRole('button', { name: 'Approve' }));
    expect(await within(dialog).findByRole('alert', {}, LONG)).toHaveTextContent(
      /changed again since you opened this/,
    );
    expect(within(dialog).getAllByRole('listitem')).toHaveLength(2);
    expect(within(dialog).getByRole('checkbox', TICK)).not.toBeChecked();
    expect(within(dialog).getByRole('button', { name: 'Approve' })).toBeDisabled();
    // What they had written is kept
    expect(within(dialog).getByLabelText(/^Reason/)).toHaveValue('Agreed with the ward');
  }, 60_000);

  it('offers no tick to who proposed it: they read the list, and a second person approves', async () => {
    serve(() => suspended([LAB], { proposal: { ...waiting.proposal, by: 'approver' } }));
    const { dialog } = await openReview();
    expect(within(dialog).getByTestId('own-resume-changes')).toHaveTextContent('Lab Results Out');
    expect(within(dialog).queryByRole('checkbox')).not.toBeInTheDocument();
    expect(within(dialog).getByRole('button', { name: 'Approve' })).toHaveAttribute('aria-disabled', 'true');
  }, 60_000);
});

describe("the trial's answers", () => {
  const recorded = (caseId: string, ward: string) =>
    ({
      summary: { caseId, state: 'escalated' },
      detail: { receiver: 'Downstream Out', sourceSystem: 'PAS', ward },
      snapshot: {
        summary: {
          catalogue: {
            conditions: { event: 'transfer', delivery: 'failed', receiver_category: 'current_state' },
          },
        },
      },
    }) as unknown as CaseFixture;
  const cases = [recorded('C-000028', 'WARD-B'), recorded('C-000027', 'WARD-A')];

  type Entry = SiteEntryDetail & { resumeChanges?: Change[] };
  const read = () => api.get<Entry>('/site-entries/L1');
  const history = async (kind: string) => (await read()).events.find((e) => e.kind === kind)?.text ?? '';
  /** What a refusal answered: its code and the changes it lists. */
  const refusal = (p: Promise<unknown>) =>
    p.then(
      () => 'not refused',
      (e: { code: string; body: { resumeChanges?: Change[] } }) => [e.code, e.body.resumeChanges],
    );

  /**
   * The trial's routes on a site of this test's: the receivers' kinds, which it may change, a user who can be another
   * person, and one entry of its own, L1, that stops failed transfers at a receiver that keeps current state, suspended.
   */
  async function site(kinds: Record<string, string>) {
    const user = { name: 'approver' };
    const own = siteEntryHandlers({
      csrf: () => null,
      guard: () => null,
      who: () => user.name,
      cases: () => cases,
      caseOf: (id) => cases.find((c) => c.summary.caseId === id),
      receivers: () => Object.keys(kinds),
      teams: () => [],
      kinds: () => kinds,
    });
    own.clear();
    server.use(...own.handlers);
    const e = await api.post<Entry>('/site-entries', {
      title: 'A failed transfer into Ward B',
      why: 'The ward places its patients by hand',
      scope: { ward: ['WARD-B'] },
      pattern: { event: ['transfer'], receiver_category: ['current_state'] },
      fixtures: [
        { case: 'C-000028', expect: 'match' },
        { case: 'C-000027', expect: 'no_match' },
      ],
    });
    await api.post('/site-entries/L1/proof', { action: 'activate' });
    const named = { action: 'activate', version: 1, digest: e.digest };
    await api.post('/site-entries/L1/propose', named);
    user.name = 'colleague';
    const approved = await api.post<Entry>('/site-entries/L1/approvals', {
      ...named,
      decision: 'approve',
      reason: 'Agreed',
    });
    await api.post('/site-entries/L1/suspend', { reason: 'Too broad', expectedVersion: approved.revision });
    user.name = 'approver';
    return { user, named: { ...named, action: 'resume' } };
  }

  it('compares the kinds at the suspension with those now, as the core does', async () => {
    const kinds: Record<string, string> = {
      'Downstream Out': 'current_state',
      'Records Out': 'history_of_record',
    };
    await site(kinds);
    expect((await read()).resumeChanges).toEqual([]);
    kinds['Downstream Out'] = 'orders_results';
    kinds['Records Out'] = 'current_state';
    kinds['Lab Results Out'] = 'orders_results';
    expect((await read()).resumeChanges).toEqual([
      { receiver: 'Downstream Out', from: 'current_state', to: 'orders_results', change: 'leaves' },
      { receiver: 'Records Out', from: 'history_of_record', to: 'current_state', change: 'enters' },
      { receiver: 'Lab Results Out', from: '', to: 'orders_results', change: 'leaves' },
    ]);
    kinds['Downstream Out'] = 'current_state';
    delete kinds['Lab Results Out'];
    delete kinds['Records Out'];
    expect((await read()).resumeChanges).toEqual([
      { receiver: 'Records Out', from: 'history_of_record', to: '', change: 'enters' },
    ]);
    kinds['Records Out'] = 'history_of_record';
    expect((await read()).resumeChanges).toEqual([]);
  }, 60_000);

  it('refuses each person who has not read the changes, and says in the history who read what', async () => {
    const kinds: Record<string, string> = { 'Downstream Out': 'current_state' };
    const { user, named } = await site(kinds);
    kinds['Downstream Out'] = 'orders_results';
    await api.post('/site-entries/L1/proof', { action: 'resume' });
    const unread = ['resume_change_unread', (await read()).resumeChanges];
    expect(unread[1]).toHaveLength(1);
    expect(await refusal(api.post('/site-entries/L1/propose', named))).toEqual(unread);
    expect(
      await refusal(api.post('/site-entries/L1/propose', { ...named, resumeChangesRead: ['Records Out'] })),
    ).toEqual(unread);
    await api.post('/site-entries/L1/propose', { ...named, resumeChangesRead: ['Downstream Out'] });
    expect(await history('proposed')).toContain('Downstream Out (current_state to orders_results)');
    user.name = 'colleague';
    const decision = { ...named, decision: 'approve', reason: 'Agreed' };
    expect(await refusal(api.post('/site-entries/L1/approvals', decision))).toEqual(unread);
    await api.post('/site-entries/L1/approvals', { ...decision, resumeChangesRead: ['Downstream Out'] });
    expect(await history('approved')).toContain('Downstream Out (current_state to orders_results)');
    expect((await read()).state).toBe('active');
    expect(await read()).not.toHaveProperty('resumeChanges');
  }, 60_000);

  it('proves a resumption in the dialog, which stays open for the tick and the send', async () => {
    const kinds: Record<string, string> = { 'Downstream Out': 'current_state' };
    await site(kinds);
    kinds['Downstream Out'] = 'orders_results';
    const { user, dialog } = await openProposal();
    await user.click(within(dialog).getByRole('button', { name: 'Prove it' }));
    expect(await within(dialog).findByText('The proof passes', { exact: false }, LONG)).toBeInTheDocument();
    await user.click(within(dialog).getByRole('checkbox', TICK));
    await user.click(within(dialog).getByRole('button', { name: 'Send for approval' }));
    expect(await screen.findByTestId('own-proposal', {}, LONG)).toHaveTextContent(
      'approver proposed to resume it',
    );
  }, 60_000);
});
