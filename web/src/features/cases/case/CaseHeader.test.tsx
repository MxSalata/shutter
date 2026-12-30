import { MantineProvider } from '@mantine/core';
import { render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import type { CaseDetail } from '@/api/types';
import fixtures from '@/mocks/fixtures.json';
import { renderUi } from '@/test/render';
import { theme } from '@/theme';
import { CaseHeader } from './CaseHeader';

// The IRIS row asks the settings whether this is the online demo, which isn't what these tests are about
vi.mock('@/api/hooks', async (original) => ({
  ...(await original<typeof import('@/api/hooks')>()),
  useSettings: () => ({ data: undefined }),
}));

/** An element's text as the reader sees it: a term's definition stays hidden until it is asked for. */
function shownText(el: HTMLElement): string {
  const copy = el.cloneNode(true) as HTMLElement;
  copy.querySelectorAll('[hidden]').forEach((n) => n.remove());
  return copy.textContent ?? '';
}

const base = { caseId: 'C-000123', state: 'resolved', event: 'transfer', ward: 'WARD-B' } as CaseDetail;

function renderHeader(c: CaseDetail) {
  return render(
    <MantineProvider theme={theme}>
      <MemoryRouter>
        <CaseHeader c={c} />
      </MemoryRouter>
    </MantineProvider>,
  );
}

describe('CaseHeader', () => {
  it('flags a case no catalogue entry fits', () => {
    renderHeader({ ...base, candidateEntry: true });
    expect(screen.getByText('New pattern')).toBeInTheDocument();
  });

  it('links a case to the incident that holds it, with its place in the chain', () => {
    renderHeader({
      ...base,
      incidentId: 'I-000001',
      incident: {
        incident_id: 'I-000001',
        incident_state: 'closed',
        chain_seq: 2,
        position: 1,
        chain_kind: 'ordered',
        item_state: 'resolved',
      },
    });
    expect(screen.getByRole('link', { name: 'I-000001' })).toHaveAttribute('href', '/incidents/I-000001');
    expect(screen.getByText('chain 2, item 1 · ordered · resolved')).toBeInTheDocument();
  });

  it('links a follower to the case whose board it follows, while it waits and after it took the decision', () => {
    const { unmount } = renderHeader({ ...base, followsCase: 'C-000007' });
    expect(screen.getByRole('link', { name: 'C-000007' })).toHaveAttribute('href', '/cases/C-000007');
    expect(screen.getByText('Follows the board of')).toBeInTheDocument();
    unmount();
    renderHeader({ ...base, planCreatedBy: 'lead:C-000007' });
    expect(screen.getByRole('link', { name: 'C-000007' })).toHaveAttribute('href', '/cases/C-000007');
    expect(screen.getByText(/^Took its decision/)).toBeInTheDocument();
  });

  it('names no board on a case that follows none', () => {
    renderHeader({ ...base, planCreatedBy: 'run:12' });
    expect(screen.queryByText('Follows the board of')).not.toBeInTheDocument();
  });

  it('labels the disposition as a proposal, and shows an escalated state once', () => {
    const { unmount } = renderHeader({ ...base, state: 'blocked', disposition: 'resend' });
    expect(screen.getByText('Blocked')).toBeInTheDocument();
    expect(screen.getByText('Proposed: Resend')).toBeInTheDocument();
    unmount();
    renderHeader({ ...base, state: 'escalated', disposition: 'escalate' });
    expect(screen.getByText('Escalated')).toBeInTheDocument();
    expect(screen.queryByText(/Escalate$/)).not.toBeInTheDocument();
  });

  it("names one of the site's own scenarios when the plan follows it, and no shipped entry", () => {
    const { unmount } = renderHeader({
      ...base,
      state: 'escalated',
      disposition: 'escalate',
      catalogueEntry: 'L1',
    });
    expect(screen.getByText('Our own scenario L1')).toBeInTheDocument();
    unmount();
    renderHeader({ ...base, catalogueEntry: 'E2' });
    expect(screen.queryByText(/Our own scenario/)).not.toBeInTheDocument();
  });

  it('says nothing about the catalogue when an entry fits', () => {
    renderHeader({ ...base, candidateEntry: false });
    expect(screen.queryByText('New pattern')).not.toBeInTheDocument();
  });

  it("names where a forwarded case's message lives, and Shutter's own copy of it", () => {
    renderHeader({
      ...base,
      sourceHeaderId: '13111',
      sourceNamespace: 'HOSPITAL',
      sourceProduction: 'Hospital.Production',
      sourceRoute: 'PAS In',
      originHeaderId: '4243',
    });
    expect(screen.getByText('Source')).toBeInTheDocument();
    expect(
      screen.getByText(
        "Forwarded from HOSPITAL / Hospital.Production, route PAS In, message header 4243; Shutter's copy is message 13111",
      ),
    ).toBeInTheDocument();
  });

  it("names no source for a case the feed in Shutter's own production opened", () => {
    renderHeader({ ...base, sourceHeaderId: '11961', sourceNamespace: '', sourceProduction: '' });
    expect(screen.queryByText('Source')).not.toBeInTheDocument();
    expect(screen.queryByText(/^Forwarded from/)).not.toBeInTheDocument();
  });
});

describe('the case header status and IRIS row', () => {
  const recorded = fixtures.cases['C-000021'].detail as unknown as CaseDetail;
  const s8 = fixtures.scenarios.find((x) => x.id === 'S8') as never;
  const verified = { ...recorded, writes: 1, verification: 'verified' };

  it('puts the outcome first and the state after it, smaller, as one verdict and two facts', () => {
    renderUi(<CaseHeader c={verified} />);
    const outcome = screen.getByText('Delivered, verified');
    const state = screen.getByText('Resolved');
    expect(outcome.compareDocumentPosition(state) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(state.closest('.mantine-Badge-root')).toHaveAttribute('data-size', 'xs');
    expect(state.closest('.mantine-Badge-root')).toHaveAttribute('data-variant', 'outline');
    expect(outcome.closest('[data-tone]')).toHaveAttribute('data-tone', 'positive');
  });

  it("reads rules alone's S8 write as not as expected, with its scenario", () => {
    renderUi(<CaseHeader c={verified} scenario={s8} />);
    expect(screen.getByText('Not as expected').closest('[data-tone]')).toHaveAttribute(
      'data-tone',
      'blocking',
    );
    // In Plain the expectation mark is left to the outcome's own words
    expect(screen.getAllByText('Not as expected')).toHaveLength(1);
  });

  it("shows the case's message trace, workflow trace and source message in IRIS, always, with the guide's marks", () => {
    const { container } = renderUi(<CaseHeader c={recorded} portalBase="/csp/shutter/" />);
    const row = container.querySelector('[data-tour="case-iris"]') as HTMLElement;
    expect(row).toHaveTextContent(
      new RegExp(`^In IRIS:\\s*Message trace \\(session ${recorded.ensSessionId}\\)`),
    );
    const trace = within(row).getByRole('link', { name: /^Message trace/ });
    expect(trace).toHaveAttribute('href', recorded.links!.visualTrace);
    expect(trace).toHaveAttribute('data-tour-action', 'open-trace');
    // This case's workflow ran in the message's own session, so it is one trace and one link
    expect(recorded.workflowSessionId).toBe(recorded.ensSessionId);
    expect(within(row).queryByRole('link', { name: /^Workflow trace/ })).not.toBeInTheDocument();
    expect(within(row).getByRole('link', { name: /^Source message/ })).toHaveAttribute(
      'href',
      `/csp/shutter/EnsPortal.MessageContents.zen?HeaderClass=Ens.MessageHeader&HeaderId=${recorded.sourceHeaderId}`,
    );
    expect(row).toHaveTextContent(recorded.sourceMessageId!);
    // The record's other facts stay behind Details
    expect(screen.getByRole('button', { name: 'Details' })).toHaveAttribute('aria-expanded', 'false');
  });

  it('shows the workflow trace too when the workflow ran in a session of its own', () => {
    const { container } = renderUi(<CaseHeader c={{ ...recorded, workflowSessionId: '99999' }} />);
    const row = container.querySelector('[data-tour="case-iris"]') as HTMLElement;
    expect(within(row).getByRole('link', { name: /^Workflow trace/ })).toBeInTheDocument();
  });

  it("adds the expectation and the failure's code in Technical", () => {
    renderUi(<CaseHeader c={verified} scenario={s8} />, { detail: 'technical' });
    expect(screen.getAllByText('Not as expected')).toHaveLength(2);
    expect(screen.getByText('Failure')).toBeInTheDocument();
    expect(
      screen.getByText(`${recorded.failureHttpStatus} ${recorded.failureReasonCode}`),
    ).toBeInTheDocument();
  });

  it('leaves the failure code out of Plain, where the sentence says it', () => {
    renderUi(<CaseHeader c={verified} scenario={s8} />);
    expect(screen.queryByText('Failure')).not.toBeInTheDocument();
  });
});

describe('the case header facts: the patient and the message', () => {
  const recorded = (id: keyof typeof fixtures.cases) => fixtures.cases[id].detail as unknown as CaseDetail;
  const snapshot = (id: keyof typeof fixtures.cases) => fixtures.cases[id].snapshot as never;

  it("names the patient by the hospital number the message carries, and the message's HL7 type as IRIS parsed it", () => {
    renderUi(<CaseHeader c={recorded('C-000002')} snapshot={snapshot('C-000002')} />);
    // The label is a term, its definition a click away and hidden until then
    const patient = screen.getByText('Patient').closest('.mantine-Stack-root') as HTMLElement;
    expect(shownText(patient)).toBe('PatientMRN1002');
    expect(screen.getByText('Message')).toBeInTheDocument();
    expect(screen.getByTestId('case-message-type')).toHaveTextContent(/^2\.5\.1:ADT_A02$/);
    // Never the patient's name, which the evidence holds
    expect(document.body).not.toHaveTextContent('SYNTH');
  });

  it("names a merge's event first and its structure as IRIS does: ADT^A40 parses as ADT_A39", () => {
    renderUi(<CaseHeader c={recorded('C-000012')} snapshot={snapshot('C-000012')} />);
    expect(screen.getByTestId('case-message-type')).toHaveTextContent('ADT^A40 (structure 2.5.1:ADT_A39)');
  });

  it('says a withheld merge was never sent, with no reason code after it as if it were an error', () => {
    renderUi(<CaseHeader c={recorded('C-000012')} snapshot={snapshot('C-000012')} />);
    expect(document.body).toHaveTextContent('merge was withheld, never sent.');
    expect(document.body).not.toHaveTextContent('never sent: merge');
  });

  it('adds, in Technical, the version a message declares when the route parsed it as another', () => {
    const { unmount } = renderUi(<CaseHeader c={recorded('C-000050')} snapshot={snapshot('C-000050')} />);
    expect(screen.getByTestId('case-message-type')).toHaveTextContent('2.5.1:ADT_A02');
    expect(screen.queryByText('The message says HL7 2.4')).not.toBeInTheDocument();
    unmount();
    renderUi(<CaseHeader c={recorded('C-000050')} snapshot={snapshot('C-000050')} />, {
      detail: 'technical',
    });
    expect(screen.getByText('The message says HL7 2.4')).toBeInTheDocument();
  });

  it('falls back to MSH-9 and its version when the evidence names no document type', () => {
    const s = {
      ...fixtures.cases['C-000002'].snapshot,
      summary: {},
      items: [
        {
          seq: 1,
          kind: 'message',
          source: 'message_store',
          observed_at: '',
          data: { message_type: 'ADT^A03', message_version: '2.4' },
        },
      ],
    };
    renderUi(<CaseHeader c={recorded('C-000002')} snapshot={s as never} />);
    expect(screen.getByTestId('case-message-type')).toHaveTextContent('ADT^A03, HL7 2.4');
  });

  it('leaves out what is not known: no message before the evidence is read, no patient without an identifier', () => {
    renderUi(<CaseHeader c={{ ...recorded('C-000002'), patientId: '' }} />);
    expect(screen.queryByText('Patient')).not.toBeInTheDocument();
    expect(screen.queryByText('Message')).not.toBeInTheDocument();
    expect(screen.getByText('Receiver')).toBeInTheDocument();
  });
});

describe('the case header for a busy reader (8 Nov)', () => {
  const recorded = (id: keyof typeof fixtures.cases) => fixtures.cases[id].detail as unknown as CaseDetail;
  const snapshot = (id: keyof typeof fixtures.cases) => fixtures.cases[id].snapshot as never;

  it('keeps the case id as the h1, a quiet label, and makes the sentence of what failed the largest text', () => {
    renderUi(<CaseHeader c={recorded('C-000008')} snapshot={snapshot('C-000008')} />);
    const title = screen.getByRole('heading', { level: 1, name: 'Case C-000008' });
    expect(title).toHaveClass('page-title-quiet');
    const pas = screen.getByText('PAS', { selector: '.term' });
    expect(pas.closest('p')).toHaveClass('page-lead-strong');
    expect(shownText(pas.closest('p')!)).toBe(
      'The PAS transfer to WARD-B was not delivered: HTTP 503, ward_unavailable.',
    );
  });

  it('defines PAS a click away in Plain and reads it as plain text in Technical', () => {
    const { unmount } = renderUi(<CaseHeader c={recorded('C-000002')} />);
    expect(screen.getByText('PAS', { selector: '.term' })).toHaveAccessibleDescription(
      'The patient administration system, where admissions and transfers start.',
    );
    expect(document.body).not.toHaveTextContent('(patient administration system)');
    unmount();
    renderUi(<CaseHeader c={recorded('C-000002')} />, { detail: 'technical' });
    expect(screen.queryByText('PAS', { selector: '.term' })).not.toBeInTheDocument();
  });

  it("says a withheld merge's sentence without repeating its event as a reason", () => {
    renderUi(<CaseHeader c={recorded('C-000012')} />);
    const pas = screen.getByText('PAS', { selector: '.term' });
    expect(shownText(pas.closest('p')!)).toBe('The PAS merge was withheld, never sent.');
  });

  it("says what an approval would release under the next step, in the plan's own sentence", () => {
    renderUi(
      <CaseHeader
        c={recorded('C-000002')}
        next={{
          action: 'Approve or reject the resend',
          role: 'Approver',
          tone: 'attention',
          proposal:
            'Resend the PAS transfer to WARD-B, once, only if the bed-management system is still at version 1.',
        }}
      />,
    );
    const next = screen.getByTestId('case-next');
    expect(next).toHaveTextContent(/^Next: Approve or reject the resend · Approver/);
    expect(screen.getByTestId('case-proposal')).toHaveTextContent(
      /^Proposed: Resend the PAS transfer to WARD-B, once, only if the bed-management system is still at version 1\.$/,
    );
    expect(next).toContainElement(screen.getByTestId('case-proposal'));
  });

  it("says a person's next step and who takes it before the facts, and nothing when none is given", () => {
    const { unmount } = renderUi(
      <CaseHeader
        c={recorded('C-000002')}
        next={{ action: 'Approve or reject the resend', role: 'Approver', tone: 'attention' }}
      />,
    );
    expect(screen.getByTestId('case-next')).toHaveTextContent(
      /^Next: Approve or reject the resend · Approver$/,
    );
    expect(screen.queryByTestId('case-proposal')).not.toBeInTheDocument();
    unmount();
    renderUi(
      <CaseHeader c={recorded('C-000002')} next={{ action: 'Not read yet', role: '', tone: 'attention' }} />,
    );
    expect(screen.queryByTestId('case-next')).not.toBeInTheDocument();
  });

  it('puts what Shutter wrote, the patient, the encounter, the bed and where the receiver had them first', () => {
    renderUi(
      <CaseHeader
        c={recorded('C-000008')}
        snapshot={snapshot('C-000008')}
        outcome={{ state: 'escalated', disposition: 'escalate', writes: 0 }}
      />,
    );
    expect(screen.getByTestId('case-written')).toHaveTextContent('Nothing');
    expect(shownText(screen.getByText('Encounter').closest('.mantine-Stack-root') as HTMLElement)).toBe(
      'EncounterENC-1008',
    );
    expect(screen.getByText('Bed asked for').parentElement).toHaveTextContent('BAY2-04');
    // S8: the PAS asked for WARD-B, but the bed manager had the patient on WARD-C
    expect(screen.getByTestId('case-receiver-holds')).toHaveTextContent(/^WARD-C, bed BAY1-07$/);
    // The receiver by what it is, with the production item that carries it
    const receiver = screen.getByText('Receiver').closest('.mantine-Stack-root') as HTMLElement;
    expect(shownText(receiver)).toBe('ReceiverBed-management systemDownstream Out');
    const order = ['case-written', 'case-receiver-holds', 'case-message-type'].map((id) =>
      screen.getByTestId(id),
    );
    expect(order[0].compareDocumentPosition(order[1]) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(order[1].compareDocumentPosition(order[2]) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it('leaves where the receiver had the patient out once Shutter wrote, since the write changed it', () => {
    renderUi(
      <CaseHeader
        c={recorded('C-000044')}
        snapshot={snapshot('C-000044')}
        outcome={{ state: 'resolved', disposition: 'resend', writes: 1, verification: 'verified' }}
      />,
    );
    expect(screen.getByTestId('case-written')).toHaveTextContent('1 write');
    expect(screen.queryByTestId('case-receiver-holds')).not.toBeInTheDocument();
  });

  it('keeps the scenario behind Details, with the record', async () => {
    renderUi(<CaseHeader c={recorded('C-000002')} />);
    expect(screen.queryByText('Scenario')).not.toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Details' }));
    expect(screen.getByText('Scenario').parentElement).toHaveTextContent('S2');
  });

  it('adds MSH-9 beside the document type in Technical', () => {
    renderUi(<CaseHeader c={recorded('C-000002')} snapshot={snapshot('C-000002')} />, {
      detail: 'technical',
    });
    expect(screen.getByTestId('case-tech-message')).toHaveTextContent(/^ADT\^A02/);
  });
});

describe("the case header's Technical facts", () => {
  const recorded = (id: keyof typeof fixtures.cases) => fixtures.cases[id].detail as unknown as CaseDetail;
  const snapshot = (id: keyof typeof fixtures.cases) => fixtures.cases[id].snapshot as never;
  const portalBase = '/csp/healthshare/shutter/';

  it('adds none of them in Plain, which keeps its own facts', () => {
    const { container } = renderUi(
      <CaseHeader c={recorded('C-000058')} snapshot={snapshot('C-000058')} portalBase={portalBase} />,
    );
    for (const id of [
      'case-tech-message',
      'case-receiver-class',
      'case-tech-source',
      'case-tech-failure',
      'case-tech-header',
      'case-tech-plan',
    ])
      expect(screen.queryByTestId(id)).not.toBeInTheDocument();
    for (const w of [
      'ADT^A02',
      'Shutter.Operation.Ward',
      'Shutter.Production',
      'f1171ecfa9a8',
      '14:34:44.605Z',
    ])
      expect(container).not.toHaveTextContent(w);
    expect(screen.getByTestId('case-message-type')).toHaveTextContent(/^2\.5\.1:ADT_A02$/);
    // The receiver by name and production item, as Plain names it, with no class
    const receiver = screen.getByText('Receiver').closest('.mantine-Stack-root') as HTMLElement;
    expect(shownText(receiver)).toMatch(/^Receiver.*Downstream Out$/);
  });

  it("shows the message's type and control id, the receiver's class, where it came in, the failure, the header and the plan", () => {
    renderUi(
      <CaseHeader c={recorded('C-000058')} snapshot={snapshot('C-000058')} portalBase={portalBase} />,
      {
        detail: 'technical',
      },
    );
    expect(screen.getByTestId('case-tech-message')).toHaveTextContent(/^ADT\^A02MSG02304$/);
    expect(screen.getByTestId('case-receiver-class')).toHaveTextContent(/^Shutter\.Operation\.Ward$/);
    expect(screen.getByTestId('case-tech-source')).toHaveTextContent(/^ADT InShutter\.Production$/);
    expect(screen.getByTestId('case-tech-failure')).toHaveTextContent(
      /^409 bed_occupiedrejected2026-11-02 14:34:44\.605Z$/,
    );
    expect(
      within(screen.getByTestId('case-tech-header')).getByRole('link', { name: /^9625/ }),
    ).toHaveAttribute(
      'href',
      '/csp/healthshare/shutter/EnsPortal.MessageContents.zen?HeaderClass=Ens.MessageHeader&HeaderId=9625',
    );
    expect(screen.getByTestId('case-tech-plan')).toHaveTextContent(/^v1f1171ecfa9a8catalogue E16$/);
    // The session's Visual Trace stays where it was, on the IRIS row
    const row = document.querySelector('[data-tour="case-iris"]') as HTMLElement;
    expect(within(row).getByRole('link', { name: /^Message trace/ })).toHaveAttribute(
      'href',
      '/csp/healthshare/shutter/EnsPortal.VisualTrace.zen?SESSIONID=9625',
    );
  });

  it('reads MSH-9 from the evidence when the server sent none, and leaves out a fact it does not have', () => {
    const c = {
      ...recorded('C-000058'),
      messageType: undefined,
      production: undefined,
      sourceItem: undefined,
      receiverClass: undefined,
      failedAt: undefined,
      planVersion: undefined,
      planDigest: undefined,
      catalogueEntry: undefined,
      planCreatedBy: 'rules',
    };
    renderUi(<CaseHeader c={c} snapshot={snapshot('C-000058')} portalBase={portalBase} />, {
      detail: 'technical',
    });
    expect(screen.getByTestId('case-tech-message')).toHaveTextContent(/^ADT\^A02MSG02304$/);
    expect(screen.getByTestId('case-tech-failure')).toHaveTextContent(/^409 bed_occupiedrejected$/);
    for (const id of ['case-receiver-class', 'case-tech-source', 'case-tech-plan'])
      expect(screen.queryByTestId(id)).not.toBeInTheDocument();
  });

  it("keeps a forwarded case's source in its own words, with no class guessed for another production's receiver", () => {
    renderUi(
      <CaseHeader c={recorded('C-000052')} snapshot={snapshot('C-000052')} portalBase={portalBase} />,
      {
        detail: 'technical',
      },
    );
    expect(screen.getByText('Source').parentElement!).toHaveTextContent(/Hospital\.Production/);
    expect(screen.queryByTestId('case-tech-source')).not.toBeInTheDocument();
    expect(screen.queryByTestId('case-receiver-class')).not.toBeInTheDocument();
    expect(screen.getByTestId('case-tech-plan')).toHaveTextContent(/^v148b744c990dbcatalogue E2$/);
  });

  it('adds nothing of the patient beyond the number Plain shows', () => {
    renderUi(
      <CaseHeader c={recorded('C-000058')} snapshot={snapshot('C-000058')} portalBase={portalBase} />,
      {
        detail: 'technical',
      },
    );
    expect(document.body).not.toHaveTextContent('SYNTH');
    for (const id of ['case-tech-message', 'case-tech-source', 'case-tech-failure', 'case-tech-plan'])
      expect(screen.getByTestId(id)).not.toHaveTextContent('MRN1232');
  });
  it('says in Details what the case cost, Unpriced when a model had no stored price', async () => {
    const cost = {
      usd: 0.015,
      unpriced: true,
      runs: 2,
      modelRuns: 2,
      replayedRuns: 0,
      mockRuns: 0,
      unpricedRuns: 1,
      questionRuns: 0,
      questionUsd: 0,
      models: ['claude-opus-5-5', 'new-model'],
      unpricedModels: ['new-model'],
    };
    renderHeader({ ...base, mode: 'board', cost });
    expect(screen.queryByTestId('case-cost')).not.toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Details' }));
    const shown = screen.getByTestId('case-cost');
    expect(within(shown).getByText('Unpriced')).toBeInTheDocument();
    expect(shown).toHaveTextContent('no price for new-model');
    expect(shown).not.toHaveTextContent('$0.00');
  });

  it('shows no cost for a build that sends none', async () => {
    renderHeader({ ...base, mode: 'board' });
    await userEvent.click(screen.getByRole('button', { name: 'Details' }));
    expect(screen.queryByTestId('case-cost')).not.toBeInTheDocument();
  });
});

describe('the header of a case whose message has gone since', () => {
  const RESENT = 'Resent by Shutter at 07:16 under approval R1-6 by approver; new header 215 Completed.';
  const ENGINE = 'Delivered by the engine at 07:19 (header 214); nothing was resent by Shutter.';

  it('starts with that sentence and proposes nothing, open and closed alike', () => {
    for (const state of ['resolved', 'blocked', 'escalated'] as const)
      for (const [headline, disposition] of [
        [RESENT, 'escalate'],
        [ENGINE, 'resend'],
      ]) {
        const { unmount } = renderHeader({
          ...base,
          state,
          disposition,
          headline,
          failureKind: 'delivery_failed',
        });
        expect(screen.getByText(headline)).toBeInTheDocument();
        expect(screen.queryByText(/^Proposed:/)).not.toBeInTheDocument();
        expect(screen.queryByText(/was not delivered/)).not.toBeInTheDocument();
        unmount();
      }
  });

  it('starts with what the person wrote on a case that a person closed', () => {
    const headline = 'Handled by the team. RIS holds it once: checked with the RIS desk';
    renderHeader({ ...base, disposition: 'handled_by_hand', headline, failureKind: 'uncertain_outcome' });
    expect(screen.getByText(headline)).toBeInTheDocument();
  });
});
