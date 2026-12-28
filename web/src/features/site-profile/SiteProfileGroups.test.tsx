import { MantineProvider } from '@mantine/core';
import { Notifications, notifications } from '@mantine/notifications';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { http, HttpResponse } from 'msw';
import { createMemoryRouter, RouterProvider } from 'react-router';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import type { UnusedApprovals } from '@/api/hooks';
import type { SiteProfile } from '@/api/types';
import { resetMock } from '@/mocks/handlers';
import { server } from '@/mocks/node';
import { recordedSiteProfile } from '@/mocks/profile';
import { theme } from '@/theme';
import { cancelledWords } from './profile';
import SiteProfilePage from './SiteProfilePage';

/*
 * The groups' settings on the whole page: what a save sends, where a refusal stands, what the review says of the change and
 * of the approvals it cancels. The questions themselves are GroupQuestions.test.tsx's.
 */

const BASE = '/api/shutter';
let puts: SiteProfile[] = [];

beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());
beforeEach(() => {
  resetMock('approver');
  notifications.clean();
  puts = [];
  server.events.removeAllListeners();
  server.events.on('request:start', async ({ request }) => {
    if (request.method === 'PUT') puts.push((await request.clone().json()) as SiteProfile);
  });
});

/** The recorded profile with a laboratory after its two receivers, as a site's profile may stand: some of it no page knows. */
function site(): SiteProfile {
  const p = structuredClone(recordedSiteProfile()!.profile);
  p.receivers.push({
    name: 'Lab Orders Out',
    category: 'orders_results',
    tier: 3,
    watch: { namespace: 'PATHOLOGY', item: 'Lab Orders Out' },
    ack_level: 'commit',
    settle_minutes: 15,
    refusal_causes: {
      enabled: true,
      adt_items: ['ADT to Lab'],
      rules: [{ id: 'lab-code', cause: 'unknown_code', label: 'Test code not in the table', code: '103' }],
    },
  });
  p.failure_census = { enabled: true, max_window_hours: 12, settle_seconds: 600 };
  return p;
}

function serve(profile: SiteProfile) {
  const seed = recordedSiteProfile()!;
  server.use(http.get(`${BASE}/site-profile`, () => HttpResponse.json({ ...seed, profile })));
}

function renderPage() {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const router = createMemoryRouter([{ path: '/site-profile', element: <SiteProfilePage /> }], {
    initialEntries: ['/site-profile'],
  });
  return render(
    <MantineProvider theme={theme}>
      <Notifications />
      <QueryClientProvider client={client}>
        <RouterProvider router={router} />
      </QueryClientProvider>
    </MantineProvider>,
  );
}

async function paste(field: HTMLElement, text: string) {
  await userEvent.clear(field);
  await userEvent.click(field);
  await userEvent.paste(text);
}

const review = async () => {
  await userEvent.click(await screen.findByRole('button', { name: 'Review and save…' }));
  return within(await screen.findByRole('dialog'));
};

describe('what a save sends', () => {
  it('is the profile as it was read, with what was changed and nothing else', async () => {
    const stored = site();
    serve(stored);
    renderPage();
    await userEvent.selectOptions(
      await screen.findByRole('combobox', { name: "The answers of Lab Orders Out's application" }),
      'measure',
    );
    await paste(
      screen.getByRole('textbox', { name: "Item Lab Orders Out's answers come in by" }),
      'Lab Answers',
    );
    await userEvent.click(screen.getByRole('button', { name: 'Add a cause for Lab Orders Out' }));
    const cause = within(screen.getByRole('group', { name: 'Lab Orders Out, cause 2: not named yet' }));
    await userEvent.selectOptions(cause.getByRole('combobox', { name: 'What it is' }), 'patient_not_found');
    await paste(cause.getByRole('textbox', { name: 'Words the refusal starts with' }), 'Patient not found');
    await paste(screen.getByRole('textbox', { name: 'Hours between automatic runs' }), '6');

    const dialog = await review();
    for (const change of [
      "Lab Orders Out, its application's answers: from not read to measured",
      'Lab Orders Out, the item its answers come in by: from not set to Lab Answers',
      'Lab Orders Out, a cause added: A patient it does not have ("Patient not found")',
      'The count runs by itself every 6 hours',
    ])
      expect(dialog.getByText(change)).toBeInTheDocument();
    await userEvent.click(dialog.getByRole('button', { name: 'Save version 8' }));
    expect(await screen.findByText('Version 8 saved')).toBeInTheDocument();

    const [beds, records, lab] = puts[0].receivers;
    expect([beds, records]).toEqual(stored.receivers.slice(0, 2));
    expect(lab).toEqual({
      ...stored.receivers[2],
      app_ack: { mode: 'measure', feed: 'Lab Answers' },
      refusal_causes: {
        ...stored.receivers[2].refusal_causes,
        rules: [
          ...stored.receivers[2].refusal_causes!.rules!,
          { id: expect.any(String), cause: 'patient_not_found', phrase: 'Patient not found' },
        ],
      },
    });
    expect(puts[0].failure_census).toEqual({ ...stored.failure_census, schedule_hours: 6 });
    expect(puts[0]).not.toHaveProperty('notices');
  });
});

describe('a refusal', () => {
  it('of this page’s own check stands at the field before the review opens, and takes the focus there', async () => {
    serve(site());
    renderPage();
    await userEvent.selectOptions(
      await screen.findByRole('combobox', { name: "The answers of Lab Orders Out's application" }),
      'measure',
    );
    await userEvent.click(screen.getByRole('button', { name: 'Review and save…' }));
    const feed = screen.getByRole('textbox', { name: "Item Lab Orders Out's answers come in by" });
    await waitFor(() => expect(feed).toHaveFocus());
    expect(feed).toHaveAccessibleDescription(expect.stringContaining('needed when mode is measure'));
    expect(
      screen.getByRole('button', {
        name: 'Receiver 3, the item its answers come in by: needed when mode is measure',
      }),
    ).toBeInTheDocument();
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(puts).toHaveLength(0);
  });

  it('of the server stands at the field in its own words, under a switch that is off too', async () => {
    serve(site());
    server.use(
      http.put(`${BASE}/site-profile`, () =>
        HttpResponse.json(
          {
            error: 'bad_request',
            detail:
              'The profile is not valid (CONTRACTS 6.4): receivers[2].refusal_causes.rules[0].label: is not one this site uses',
          },
          { status: 400 },
        ),
      ),
    );
    renderPage();
    await userEvent.click(
      await screen.findByRole('switch', { name: "Group Lab Orders Out's refusals by cause" }),
    );
    expect(screen.queryByRole('textbox', { name: 'Words on the card' })).toBeNull();
    const dialog = await review();
    await userEvent.click(dialog.getByRole('button', { name: 'Save version 8' }));
    const label = await screen.findByRole('textbox', { name: 'Words on the card' });
    expect(label).toHaveAccessibleDescription(expect.stringContaining('is not one this site uses'));
    await waitFor(() => expect(label).toHaveFocus());
    expect(
      screen.getByRole('button', {
        name: 'Receiver 3, cause 1, the words on the card: is not one this site uses',
      }),
    ).toBeInTheDocument();
  });
});

describe('the approvals a save cancels', () => {
  const count = (n: Partial<UnusedApprovals>) =>
    cancelledWords({ approved: 0, incidents: 0, waiting: 0, ...n });

  it('are counted in words: those not used yet, and the cases that wait', () => {
    expect(count({})).toEqual(['This save cancels no approvals: none is waiting to be used.']);
    expect(count({ approved: 1 })).toEqual(['This save cancels 1 approval not used yet: 1 case.']);
    expect(count({ approved: 2, incidents: 1 })).toEqual([
      'This save cancels 3 approvals not used yet: 2 cases and 1 incident.',
    ]);
    expect(count({ waiting: 1 })[1]).toBe(
      '1 case waits for an approval. After this save approve it on its page: an approval in the Workflow inbox would block the case instead.',
    );
    expect(count({ waiting: 4 })[1]).toMatch(
      /^4 cases wait for an approval\. After this save approve them on their page/,
    );
  });

  /** Serves the four lists' totals and says which were asked for. */
  function totals(of: Record<string, number>) {
    const asked: string[] = [];
    const answer = (list: string) =>
      http.get(`${BASE}/${list}`, ({ request }) => {
        const { searchParams } = new URL(request.url);
        const key = `${list} ${searchParams.get('state')}`;
        if (!(key in of) || searchParams.get('limit') !== '1') return;
        asked.push(key);
        return HttpResponse.json({ items: [], total: of[key] });
      });
    server.use(answer('cases'), answer('incidents'));
    return asked;
  }

  it('are read as the review opens, and read again the next time it does', async () => {
    const of = {
      'cases approved': 2,
      'cases awaiting_approval': 4,
      'incidents awaiting_approval': 1,
      'incidents releasing': 1,
    };
    const asked = totals(of);
    renderPage();
    await userEvent.click(await screen.findByRole('switch', { name: /Downstream Out accepts cancels/ }));
    expect(asked).toHaveLength(0);
    let dialog = await review();
    expect(
      await dialog.findByText('This save cancels 4 approvals not used yet: 2 cases and 2 incidents.'),
    ).toBeInTheDocument();
    expect(dialog.getByText(/^4 cases wait for an approval\./)).toBeInTheDocument();
    expect(asked.sort()).toEqual(Object.keys(of).sort());
    // One of them is sent while the review is closed
    of['cases approved'] = 1;
    await userEvent.click(dialog.getByRole('button', { name: 'Cancel' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    dialog = await review();
    expect(
      await dialog.findByText('This save cancels 3 approvals not used yet: 1 case and 2 incidents.'),
    ).toBeInTheDocument();
  });

  it('are said to be unknown when they can’t be read, and the save stays open', async () => {
    server.use(
      http.get(`${BASE}/incidents`, () => HttpResponse.json({ error: 'internal' }, { status: 500 })),
    );
    renderPage();
    await userEvent.click(await screen.findByRole('switch', { name: /Downstream Out accepts cancels/ }));
    const dialog = await review();
    expect(
      await dialog.findByText('How many approvals this save cancels could not be read.'),
    ).toBeInTheDocument();
    expect(dialog.getByRole('button', { name: 'Save version 8' })).toBeEnabled();
  });
});
