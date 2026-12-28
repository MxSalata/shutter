import { MantineProvider } from '@mantine/core';
import { render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useEffect, useState } from 'react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it } from 'vitest';
import type { SiteProfile, SiteReceiver } from '@/api/types';
import { theme } from '@/theme';
import { GroupQuestions } from './GroupQuestions';
import { NOTICE_LABELS } from './groupSettings';

/*
 * Questions 17 to 20 alone, over a draft kept as the page keeps it: each edit clones the draft and changes the clone. The
 * page's own tests (SiteProfileGroups.test.tsx) save through the review.
 */

const lab = (changes: Partial<SiteReceiver> = {}): SiteReceiver => ({
  name: 'Lab',
  tier: 2,
  watch: { namespace: 'SITE', item: 'Lab Out' },
  ack_level: 'commit',
  ...changes,
});

const site = (changes: Partial<SiteProfile> = {}): SiteProfile => ({
  receivers: [lab()],
  policy: {},
  ...changes,
});

let draft: SiteProfile;

function Page({ from, problem }: { from: SiteProfile; problem?: string }) {
  const [now, setNow] = useState(from);
  // What the page would send, for the tests to read once an edit has been drawn
  useEffect(() => {
    draft = now;
  }, [now]);
  const at = problem?.indexOf(': ') ?? 0;
  return (
    <MantineProvider theme={theme}>
      <MemoryRouter>
        <GroupQuestions
          draft={now}
          setDraft={(fn) =>
            setNow((d) => {
              const next = structuredClone(d);
              fn(next);
              return next;
            })
          }
          problem={problem ? { path: problem.slice(0, at), message: problem.slice(at + 2) } : null}
        />
      </MemoryRouter>
    </MantineProvider>
  );
}

const show = (from: SiteProfile = site(), problem?: string) => render(<Page from={from} problem={problem} />);

/** Puts text into a field in one go, as a paste does: what is typed key by key is the fields' own tests' business. */
async function fill(field: HTMLElement, text: string) {
  await userEvent.clear(field);
  if (text) {
    await userEvent.click(field);
    await userEvent.paste(text);
  }
}
const box = (name: string | RegExp) => screen.getByRole('textbox', { name });

describe('nothing is on until the site turns it on', () => {
  it('asks four questions and shows no field of a setting that is off', () => {
    show();
    expect(
      [...document.querySelectorAll('[data-question]')].map((q) => q.getAttribute('data-question')),
    ).toEqual(['17', '18', '19', '20']);
    for (const s of screen.getAllByRole('switch')) expect(s).not.toBeChecked();
    expect(screen.getByRole('combobox', { name: "The answers of Lab's application" })).toHaveValue('off');
    expect(screen.queryByRole('textbox')).toBeNull();
    expect(screen.queryByRole('checkbox')).toBeNull();
    expect(screen.queryByRole('button', { name: /Add a cause/ })).toBeNull();
  });
});

describe('question 17, the causes of a receiver’s refusals', () => {
  const on = (rules: object[] = []) =>
    site({ receivers: [lab({ refusal_causes: { enabled: true, rules: rules as never } })] });
  const code = { id: 'lab-code', cause: 'unknown_code', label: 'Not in the table', code: '103' };
  const nobody = {
    id: 'no-patient',
    cause: 'patient_not_found',
    label: 'No such patient',
    phrase: 'Patient not',
  };

  it('names a cause by its code, with what the card says and who to call', async () => {
    show();
    await userEvent.click(screen.getByRole('switch', { name: "Group Lab's refusals by cause" }));
    expect(screen.getByText(/No cause is named yet, so all its refusals share a card/)).toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Add a cause for Lab' }));
    await fill(box('Words on the card'), "Test code not in the lab's table");
    const cause = within(
      screen.getByRole('group', { name: "Lab, cause 1: Test code not in the lab's table" }),
    );
    await userEvent.selectOptions(cause.getByRole('combobox', { name: 'What it is' }), 'unknown_code');
    await fill(cause.getByRole('textbox', { name: "The receiver's code" }), '103');
    await fill(cause.getByRole('textbox', { name: 'Who to call' }), 'Lab systems, ext. 1234');
    expect(draft.receivers[0].refusal_causes).toEqual({
      enabled: true,
      rules: [
        {
          id: expect.stringMatching(/^cause-[0-9a-f]{8}$/),
          cause: 'unknown_code',
          label: "Test code not in the lab's table",
          code: '103',
          call: 'Lab systems, ext. 1234',
        },
      ],
    });
  });

  it('gives each cause an id of its own, and a field cleared again leaves no empty setting behind', async () => {
    show(on([code]));
    await userEvent.click(screen.getByRole('button', { name: 'Add a cause for Lab' }));
    await userEvent.click(screen.getByRole('button', { name: 'Add a cause for Lab' }));
    const ids = draft.receivers[0].refusal_causes!.rules!.map((r) => r.id);
    expect(new Set(ids).size).toBe(3);
    expect(ids[0]).toBe('lab-code');
    const first = within(screen.getByRole('group', { name: /Lab, cause 1/ }));
    await fill(first.getByRole('textbox', { name: "The receiver's code" }), '');
    expect(draft.receivers[0].refusal_causes!.rules![0]).toEqual({
      id: 'lab-code',
      cause: 'unknown_code',
      label: 'Not in the table',
    });
  });

  it('moves a cause before another, since the first that fits is used, and removes one', async () => {
    show(on([code, nobody]));
    expect(screen.queryByRole('button', { name: 'Move up: cause 1 of Lab' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Move down: cause 2 of Lab' })).toBeNull();
    await userEvent.click(screen.getByRole('button', { name: 'Move up: cause 2 of Lab' }));
    expect(draft.receivers[0].refusal_causes!.rules!.map((r) => r.id)).toEqual(['no-patient', 'lab-code']);
    await userEvent.click(screen.getByRole('button', { name: 'Remove: cause 1 of Lab' }));
    expect(draft.receivers[0].refusal_causes!.rules).toEqual([code]);
    // With one left there is nothing to order
    expect(screen.queryByRole('button', { name: /^Move/ })).toBeNull();
  });

  it('keeps the spaces of the items that send ADT', async () => {
    show(on());
    await fill(box('Items that send ADT to Lab'), 'ADT to Lab, Merges to Lab');
    expect(draft.receivers[0].refusal_causes!.adt_items).toEqual(['ADT to Lab', 'Merges to Lab']);
    await fill(box('Items that send ADT to Lab'), '');
    expect(draft.receivers[0].refusal_causes).not.toHaveProperty('adt_items');
  });

  it('keeps the causes when it is switched off', async () => {
    show(on([code]));
    await userEvent.click(screen.getByRole('switch', { name: "Group Lab's refusals by cause" }));
    expect(draft.receivers[0].refusal_causes).toEqual({ enabled: false, rules: [code] });
    expect(screen.queryByRole('group', { name: /Lab, cause 1/ })).toBeNull();
  });

  it('draws a stored label as text', () => {
    show(on([{ ...code, label: '<img src=x>Not in the table' }]));
    expect(
      screen.getByRole('group', { name: 'Lab, cause 1: <img src=x>Not in the table' }),
    ).toBeInTheDocument();
    expect(document.querySelector('img')).toBeNull();
  });
});

describe('question 18, answers that come later', () => {
  it('asks for the item to measure, and for the types and the minutes before it waits', async () => {
    show();
    const mode = screen.getByRole('combobox', { name: "The answers of Lab's application" });
    await userEvent.selectOptions(mode, 'measure');
    await fill(box("Item Lab's answers come in by"), 'Lab Answers');
    expect(screen.queryByRole('textbox', { name: 'Message types Lab answers' })).toBeNull();
    expect(draft.receivers[0].app_ack).toEqual({ mode: 'measure', feed: 'Lab Answers' });
    await userEvent.selectOptions(mode, 'on');
    await fill(box('Message types Lab answers'), 'ORM^O01, OML^O21');
    await fill(box('Minutes Lab has to answer'), '240');
    expect(draft.receivers[0].app_ack).toEqual({
      mode: 'on',
      feed: 'Lab Answers',
      types: ['ORM^O01', 'OML^O21'],
      limit_minutes: 240,
    });
    // Back to measuring keeps what was filled in
    await userEvent.selectOptions(mode, 'measure');
    expect(draft.receivers[0].app_ack).toMatchObject({ mode: 'measure', limit_minutes: 240 });
  });

  it('says why a receiver is not asked, and shows one that has it on all the same', () => {
    show(
      site({
        receivers: [
          lab({ name: 'Imaging', ack_level: 'application' }),
          lab({ name: 'Pharmacy', watch: undefined }),
          lab({ name: 'Ward board', watch: undefined }),
          lab({ name: 'Old lab', watch: undefined, app_ack: { mode: 'measure', feed: 'Lab Answers' } }),
        ],
      }),
    );
    expect(
      screen.getByText("Not asked for Imaging: the connection itself brings the application's answer."),
    ).toBeInTheDocument();
    expect(
      screen.getByText(
        'Not offered for Pharmacy and Ward board: no watch block says which item the messages go through.',
      ),
    ).toBeInTheDocument();
    expect(screen.getAllByRole('combobox', { name: /^The answers of/ })).toHaveLength(1);
    expect(screen.getByRole('combobox', { name: "The answers of Old lab's application" })).toHaveValue(
      'measure',
    );
  });
});

describe('question 19, the count of failures with no case', () => {
  it('runs by itself every so many hours, and takes in the routers', async () => {
    show(site({ failure_census: { enabled: false, max_window_hours: 12, retention_days: 60 } }));
    await userEvent.click(screen.getByRole('switch', { name: /^Count failures with no case/ }));
    const hours = box('Hours between automatic runs');
    expect(hours).toHaveValue('0');
    expect(hours).toHaveAccessibleDescription('0: only when a person runs it. At most 12');
    await fill(hours, '6');
    await userEvent.click(screen.getByRole('switch', { name: /^Count what a router refuses too/ }));
    // What no question asks for is kept
    expect(draft.failure_census).toEqual({
      enabled: true,
      max_window_hours: 12,
      retention_days: 60,
      schedule_hours: 6,
      routers: true,
    });
  });
});

describe('question 20, the notices', () => {
  it('are about all six until one is taken out', async () => {
    show();
    await userEvent.click(screen.getByRole('switch', { name: /^Send notices to the site's alert process/ }));
    const about = within(screen.getByRole('group', { name: 'Notices are about' }));
    for (const c of about.getAllByRole('checkbox')) expect(c).toBeChecked();
    expect(about.getAllByRole('checkbox')).toHaveLength(6);
    expect(draft.notices).toEqual({ enabled: true });
    await userEvent.click(about.getByRole('checkbox', { name: NOTICE_LABELS.no_answer }));
    await fill(box('Hours before an approval expires'), '6');
    expect(draft.notices).toEqual({
      enabled: true,
      events: ['approval_waiting', 'approval_expiring', 'no_case', 'cause', 'cant_judge'],
      approval_expiring_hours: 6,
    });
  });

  it('say what the watched production needs before one reaches its alerts, once they are on', async () => {
    show();
    expect(screen.queryByRole('link', { name: 'Watched namespaces' })).toBeNull();
    await userEvent.click(screen.getByRole('switch', { name: /^Send notices to the site's alert process/ }));
    const link = screen.getByRole('link', { name: 'Watched namespaces' });
    expect(link).toHaveAttribute('href', '/settings/namespaces');
    expect(link.parentElement).toHaveTextContent(
      'Once this is saved, plan and apply each namespace again under Watched namespaces. That adds the item that raises them, Shutter Notices; without it they go by email.',
    );
  });

  it('say so when nothing is ticked: no one is told of anything', async () => {
    show(site({ notices: { enabled: true, events: ['cause'] } }));
    await userEvent.click(screen.getByRole('checkbox', { name: NOTICE_LABELS.cause }));
    expect(draft.notices!.events).toEqual([]);
    expect(screen.getByText('Nothing is ticked, so nobody is told of anything.')).toBeInTheDocument();
  });
});

describe('a refusal', () => {
  it.each([
    ['receivers[0].app_ack.feed: needed when mode is measure', "Item Lab's answers come in by"],
    ['receivers[0].app_ack.types[0]: must be a message type', 'Message types Lab answers'],
    ['receivers[0].app_ack.limit_minutes: must be a whole number', 'Minutes Lab has to answer'],
    ['receivers[0].refusal_causes.adt_items[1]: must be an item’s name', 'Items that send ADT to Lab'],
    ['receivers[0].refusal_causes.rules[0]: needs a code, a phrase or both', "The receiver's code"],
    ['receivers[0].refusal_causes.rules[0].phrase: must be 6', 'Words the refusal starts with'],
    ['receivers[0].refusal_causes.rules[0].id: must be unique', 'Words on the card'],
    ['failure_census.schedule_hours: must be no more', 'Hours between automatic runs'],
    ['notices.approval_expiring_hours: must be a whole number', 'Hours before an approval expires'],
  ])('%s: stands at its field, though the switch above it is off', (problem, field) => {
    show(
      site({
        receivers: [lab({ refusal_causes: { enabled: false, rules: [{ id: 'a', cause: 'other' }] } })],
      }),
      problem,
    );
    expect(box(field)).toHaveAccessibleDescription(
      expect.stringContaining(problem.split(': ').slice(1).join(': ')),
    );
    expect(box(field)).toBeInvalid();
  });

  it('of a whole block stands at its switch or its choice', () => {
    show(site(), 'receivers[0].app_ack: needs watch, which names the item the messages go to');
    expect(
      screen.getByRole('combobox', { name: "The answers of Lab's application" }),
    ).toHaveAccessibleDescription('needs watch, which names the item the messages go to');
  });
});
