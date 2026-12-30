import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { renderUi } from '@/test/render';
import { ApiSource } from './ApiSource';
import { caseIrisLinks, IrisLinks } from './IrisLinks';
import { PortalLink } from './PortalLink';

/** Whether the page is the trial: set per test. */
const env = vi.hoisted(() => ({ trial: false, live: false }));
vi.mock('@/api/hooks', () => ({
  useSettings: () => ({ data: { live: { enabled: env.live } } }),
}));
vi.mock('@/env/mode', async (importOriginal) => {
  const mode = await importOriginal<typeof import('@/env/mode')>();
  return {
    ...mode,
    get TRIAL() {
      return env.trial;
    },
  };
});

beforeEach(() => {
  env.trial = false;
  env.live = false;
});

const CASE = {
  ensSessionId: '16603',
  workflowSessionId: '16610',
  sourceMessageId: 'MSG00802',
  sourceHeaderId: '16601',
  links: { visualTrace: '/csp/trace?session=16603', workflowTrace: '/csp/trace?session=16610' },
};

describe('IrisLinks', () => {
  it("gives a case's row in IRIS, its numbers as codes, with the guide's marks", () => {
    const { container } = renderUi(<IrisLinks links={caseIrisLinks(CASE, '/csp/healthshare/shutter/')} />);
    const row = container.querySelector('[data-tour="case-iris"]')!;
    expect(row).toHaveTextContent(
      'In IRIS:Message trace (session 16603)·Workflow trace (session 16610)·Source message (MSG00802)',
    );
    expect(screen.getByRole('link', { name: /Message trace/ })).toHaveAttribute(
      'data-tour-action',
      'open-trace',
    );
    expect(screen.getByRole('link', { name: /Source message/ })).toHaveAttribute(
      'href',
      '/csp/healthshare/shutter/EnsPortal.MessageContents.zen?HeaderClass=Ens.MessageHeader&HeaderId=16601',
    );
  });
});

describe('a message another production forwarded', () => {
  it("is called Shutter's copy, since the source's own is in the source's namespace", () => {
    const links = caseIrisLinks({ ...CASE, sourceNamespace: 'XVH' }, '/');
    expect(links.map((l) => l.label)).toEqual([
      'Trace in Shutter',
      'Workflow trace',
      "Shutter's copy of the message",
    ]);
    expect(links[2].what).toContain("the source's own is in XVH");
  });
});

describe('the sign-in the Management Portal asks for first', () => {
  it('is said on the online demo, whose portal sits behind it', () => {
    env.live = true;
    renderUi(<IrisLinks links={caseIrisLinks(CASE, '/')} />);
    expect(screen.getByTestId('iris-sign-in')).toHaveTextContent(
      "Opens IRIS's Management Portal in a new tab; it first asks for GitHub or an emailed code, then IRIS's read-only sign-in demo-trace (password in the README's sign-in table).",
    );
  });

  it('is not said anywhere else', () => {
    renderUi(<IrisLinks links={caseIrisLinks(CASE, '/')} />);
    expect(screen.queryByTestId('iris-sign-in')).not.toBeInTheDocument();
  });
});

describe('the workflow trace', () => {
  it("is left out when its session is the message's own", () => {
    const same = { ...CASE, workflowSessionId: CASE.ensSessionId };
    expect(caseIrisLinks(same, '/').map((l) => l.label)).not.toContain('Workflow trace');
    expect(caseIrisLinks(CASE, '/').map((l) => l.label)).toContain('Workflow trace');
  });
});

describe('needs a real install', () => {
  it('is said once in a row of links the trial cannot open', () => {
    env.trial = true;
    renderUi(<IrisLinks links={caseIrisLinks(CASE, '/')} />);
    expect(screen.getAllByText(/needs a real install/)).toHaveLength(1);
  });
});

describe('PortalLink', () => {
  it('says in the trial what the link would open, calling the page the trial, never the demo', async () => {
    env.trial = true;
    renderUi(
      <PortalLink href="/csp/trace?session=16603" what="the Visual Trace of session 16603">
        Message trace
      </PortalLink>,
    );
    expect(screen.queryByRole('link')).not.toBeInTheDocument();
    const note = screen.getByText('Message trace (needs a real install)');
    await userEvent.tab();
    expect(note).toHaveFocus();
    const tip = await screen.findByRole('tooltip');
    expect(tip).toHaveTextContent(
      'On an IRIS instance this opens the Visual Trace of session 16603 in the Management Portal. The trial runs in the browser, with no instance behind it.',
    );
    expect(tip).not.toHaveTextContent(/demo/);
  });
});

describe('ApiSource', () => {
  it('names the endpoint and offers the JSON, open in Technical', async () => {
    renderUi(<ApiSource endpoint="GET /api/shutter/cases?limit=100" data={{ items: [], total: 0 }} />, {
      detail: 'technical',
    });
    expect(screen.getByRole('button', { name: 'As the API sends it' })).toHaveAttribute(
      'aria-expanded',
      'true',
    );
    expect(screen.getByText('GET /api/shutter/cases?limit=100')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Copy as JSON' })).toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'As the API sends it' }));
    expect(screen.getByRole('button', { name: 'As the API sends it' })).toHaveAttribute(
      'aria-expanded',
      'false',
    );
  });
});
