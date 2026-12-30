import {
  Anchor,
  Badge,
  Button,
  Card,
  Group,
  NativeSelect,
  Pagination,
  SimpleGrid,
  Stack,
  Switch,
  Table,
  Text,
  Tooltip,
} from '@mantine/core';
import {
  IconCircleCheck,
  IconCircleMinus,
  IconCircleOff,
  IconListDetails,
  IconTargetOff,
  IconTool,
  type Icon as TablerIcon,
} from '@tabler/icons-react';
import { useId, useMemo, useRef, type ReactNode } from 'react';
import { Link } from 'react-router';
import { useListParams } from '@/lib/listParams';
import {
  FAILED_READ,
  useCan,
  useCases,
  useFailedCount,
  useHealth,
  useScenarios,
  useSiteProfile,
  type CaseFilters,
} from '@/api/hooks';
import type { CaseSummary, Scenario, SiteProfile } from '@/api/types';
import { ApiSource } from '@/components/ApiSource';
import { CodeChip } from '@/components/CodeChip';
import { EmptyState } from '@/components/EmptyState';
import { ErrorAlert } from '@/components/ErrorAlert';
import { IdentityBadge } from '@/components/IdentityBadge';
import { OutcomeBadge } from '@/components/OutcomeBadge';
import { PageHeader } from '@/components/PageHeader';
import { PageSkeleton } from '@/components/PageSkeleton';
import { StackTable } from '@/components/StackTable';
import { CASE_STATE_NAMES, DispositionBadge } from '@/components/StateBadge';
import { StatTile } from '@/components/StatTile';
import { StatusBadge } from '@/components/StatusBadge';
import { TechDetail } from '@/components/TechDetail';
import { Timestamp } from '@/components/Timestamp';
import { ToneLegend } from '@/components/ToneLegend';
import { humanize, plural } from '@/lib/format';
import { clampHeadline, cutEscalation } from '@/lib/headline';
import type { Hue } from '@/lib/hues';
import {
  caseOutcome,
  caseState,
  verification,
  wentOn,
  writes,
  type CaseOutcomeKey,
  type ExpectedScenario,
} from '@/lib/status';
import type { Tone } from '@/lib/tone';
import { TRIAL } from '@/env/mode';
import { useTechnical } from '@/stores/appearance';
import { forwardedFrom } from './case/derive';
import { CaseTechLine } from './case/TechFacts';
import { emptyGuidance } from './emptyCases';
import './cases-list.css';

const PAGE = 25;

/** How many of the newest cases the Closed tiles count over (the API filters by state only). */
const NEWEST = 100;

/** The states a case is in before anyone has made its plan. */
const BEFORE_PLAN = new Set(['detected', 'collecting', 'investigating', 'grouped']);

/**
 * What reached the receiver and what the verifier found, when the server sends them; a closed case with no write says
 * so. In Technical the receiver's item names its class, when the server sends it.
 */
function AtReceiver({ c }: { c: CaseSummary }) {
  const technical = useTechnical();
  // A case is one failed delivery to one receiver: with two receivers fed, the list says which
  const name = c.receiver ? (
    <Text size="xs" c="dimmed">
      {c.receiver}
      {technical && c.receiverClass ? (
        <>
          {' '}
          <CodeChip fz="xs" data-testid="case-receiver-class">
            {c.receiverClass}
          </CodeChip>
        </>
      ) : null}
    </Text>
  ) : null;
  if (c.writes === undefined) return name;
  return (
    <div className="at-receiver">
      {name}
      <StatusBadge {...writes(c.writes)} focusable={false} />
      {c.verification ? <StatusBadge {...verification(c.verification)} focusable={false} /> : null}
    </div>
  );
}

/**
 * Who investigated the case and made its plan: the board, the single investigator, rules alone, the site's policy
 * (the catalogue entry it matched), or nobody for a withheld operation, which a person decides. The plan's origin says
 * it exactly, and the server sends it only when the case has a plan. With none, a case on its way to a plan says so, a
 * withheld one says a person decides, and any other reads the mode, which in site-policy mode cannot tell the policy
 * from the board.
 */
export function investigatedBy(c: CaseSummary): { who: string; entry?: string } {
  const by = c.planCreatedBy ?? '';
  if (by.startsWith('run:')) return { who: c.mode === 'single' ? 'Single investigator' : 'Board' };
  if (by.startsWith('policy:')) return { who: 'Site policy (no agents)', entry: by.slice('policy:'.length) };
  if (by.startsWith('lead:')) return { who: `Board of ${by.slice('lead:'.length)}` };
  if (by === 'rules') return { who: 'Rules only' };
  if (by === 'withheld') return { who: 'Withheld: a person decides' };
  if (by) return { who: '-' };
  if (BEFORE_PLAN.has(c.state)) return { who: 'Not yet' };
  if (c.failureKind === 'withheld') return { who: 'Withheld: a person decides' };
  const byMode: Record<string, string> = {
    board: 'Board',
    single: 'Single investigator',
    rules: 'Rules only',
    policy: 'Site policy or board',
  };
  return { who: byMode[c.mode] ?? '-' };
}

/** The identity hue of the ways a plan is made; any other answer (not yet, withheld, unknown) is plain text. */
const WHO_HUE: Record<string, Hue> = {
  Board: 'violet',
  'Site policy (no agents)': 'teal',
  'Single investigator': 'gray',
  'Rules only': 'gray',
};

/** A case another production forwarded (CONTRACTS 11); the tooltip says where its message came from. */
export function ForwardedBadge({ c }: { c: CaseSummary }) {
  const from = forwardedFrom({
    namespace: c.sourceNamespace,
    production: c.sourceProduction,
    route: c.sourceRoute,
    headerId: c.originHeaderId,
  });
  if (!from) return null;
  return (
    <Tooltip label={`Forwarded from ${from}`} multiline maw={320}>
      <Badge size="xs" variant="outline" color="gray" tabIndex={0} style={{ textTransform: 'none' }}>
        Forwarded
      </Badge>
    </Tooltip>
  );
}

/** The list's cell: who investigated, and the catalogue entry when the site's policy settled the case. */
export function InvestigatedBy({ c }: { c: CaseSummary }) {
  const technical = useTechnical();
  const { who, entry } = investigatedBy(c);
  const hue = WHO_HUE[who];
  return (
    <Stack gap={2} align="flex-start" className="case-who">
      {hue ? <IdentityBadge hue={hue}>{who}</IdentityBadge> : <Text size="sm">{who}</Text>}
      {entry ? (
        <Text size="xs" c="dimmed">
          entry {technical ? <CodeChip>{entry}</CodeChip> : entry}
        </Text>
      ) : null}
    </Stack>
  );
}

/** What the state means for the proposal beside it, where the two could read as a contradiction or a person is due. */
export function proposalNote(
  c: Pick<CaseSummary, 'state' | 'disposition'> & Partial<Pick<CaseSummary, 'headline'>>,
): string {
  if (!c.disposition) return '';
  if (c.state === 'blocked' && wentOn(c)) return 'A person decides';
  if (c.state === 'blocked') return 'Stopped: nothing more is sent';
  if (c.state === 'awaiting_approval') return 'Waiting for a person to release it';
  if (c.state === 'escalated') return 'A person decides';
  return '';
}

const wordCount = (s: string) => s.split(/\s+/).filter(Boolean).length;

/**
 * What happened, in sentences: the headline's first sentence in full (a sentence of under six words, such as "Valid
 * message." or "Escalated to a person.", takes the next one with it), and the rest for the "More about" disclosure.
 * Never cut with an ellipsis: an escalation the server cut stops at its catalogue entry's title, and the rest holds the
 * cut text. A case with no headline reads what the summary's own fields say. A case that waits for a person because its
 * receiver refused the message starts with what the receiver said: two causes are two different calls to make. A message
 * that has gone since reads that sentence whole, the "check there" at its end in sight with the rest.
 */
export function whatHappened(
  c: Pick<CaseSummary, 'headline' | 'event' | 'ward' | 'encounterId'> &
    Partial<Pick<CaseSummary, 'state' | 'receiver' | 'receiverWords'>>,
): {
  first: string;
  rest: string;
} {
  const text = clampHeadline(c.headline).trim();
  // It has gone since: that comes before what the receiver had answered
  const gone = wentOn({ state: c.state ?? '', headline: c.headline });
  if (gone) return { first: gone.words, rest: '' };
  if (c.receiverWords && (c.state === 'blocked' || c.state === 'escalated'))
    return { first: `${c.receiver || 'The receiver'} refused it: "${c.receiverWords}".`, rest: text };
  if (!text)
    return {
      first: `${humanize(c.event)}${c.ward ? ` to ${c.ward}` : ''} for ${c.encounterId}`,
      rest: '',
    };
  const entry = cutEscalation(text);
  if (entry) return entry;
  const sentences = text.split(/(?<=[.!?])\s+(?=[A-Z0-9(])/);
  let first = sentences[0];
  let used = 1;
  // A sentence inside a bracket ends nothing: "(C-000033: Escalated to a person. ...)" is read whole
  const inBracket = (s: string) => s.split('(').length > s.split(')').length;
  while ((wordCount(first) < 6 || inBracket(first)) && used < sentences.length)
    first += ` ${sentences[used++]}`;
  return { first, rest: sentences.slice(used).join(' ') };
}

/**
 * The cell of what happened: the first sentence, in Technical the message, where it came in, its trace and its plan
 * (CaseTechLine), and the rest behind its own button.
 */
function WhatHappened({ c }: { c: CaseSummary }) {
  const technical = useTechnical();
  const { first, rest } = whatHappened(c);
  return (
    <Stack gap={4} align="flex-start">
      <Text size="sm">{first}</Text>
      {technical ? <CaseTechLine c={c} /> : null}
      {rest ? (
        <TechDetail label={`More about ${c.caseId}`} kind="explain">
          <Text size="sm">{rest}</Text>
        </TechDetail>
      ) : null}
      {c.incidentId ? (
        <Text size="xs" c="dimmed">
          In incident{' '}
          <Anchor
            component={Link}
            to={`/incidents/${encodeURIComponent(c.incidentId)}`}
            size="xs"
            underline="always"
          >
            {c.incidentId}
          </Anchor>
        </Text>
      ) : null}
    </Stack>
  );
}

/**
 * The list's cases; on a phone each case is a compact card: its id and outcome, what happened, then one line of facts.
 * `scenarios` are the cases' scenarios, for the outcome that compares a case with what its scenario expects.
 */
/**
 * The receivers whose site profile entry carries a fhir object, as the server reads a receiver's kind
 * (SiteProfile.ReceiverKind): a case summary carries no kind, so the list takes it from the profile the app already
 * reads. None while the profile is not read.
 */
export function fhirReceiversOf(profile: SiteProfile | undefined): ReadonlySet<string> {
  return new Set((profile?.receivers ?? []).filter((r) => r.fhir).map((r) => r.name));
}

export function CasesTable({
  items,
  scenarios = [],
  fhirReceivers,
}: {
  items: CaseSummary[];
  scenarios?: ExpectedScenario[];
  /** The receivers whose cases are FHIR cases (fhirReceiversOf); without them every case reads as it always has. */
  fhirReceivers?: ReadonlySet<string>;
}) {
  const byId = new Map(scenarios.map((s) => [s.id, s]));
  return (
    <Table.ScrollContainer minWidth={760} className="stack-scroll">
      <StackTable className="stack-table stack-cards cases-table" horizontalSpacing={7}>
        <StackTable.Thead>
          <StackTable.Tr>
            <StackTable.Th>Case</StackTable.Th>
            <StackTable.Th>Outcome</StackTable.Th>
            <StackTable.Th>Proposed action</StackTable.Th>
            <StackTable.Th>At the receiver</StackTable.Th>
            <StackTable.Th>What happened</StackTable.Th>
            <StackTable.Th>Scenario</StackTable.Th>
            <StackTable.Th>Investigated by</StackTable.Th>
          </StackTable.Tr>
        </StackTable.Thead>
        <StackTable.Tbody>
          {items.map((c) => {
            const scenario = byId.get(c.scenario);
            const outcome = caseOutcome(c, scenario);
            const gone = wentOn(c);
            return (
              <StackTable.Tr key={c.caseId} data-tone={outcome.tone} className="case-row">
                <StackTable.Td>
                  <Group gap={6} wrap="nowrap">
                    <Anchor
                      component={Link}
                      to={`/cases/${encodeURIComponent(c.caseId)}`}
                      fw={600}
                      size="sm"
                      className="case-open"
                      style={{ whiteSpace: 'nowrap' }}
                    >
                      {c.caseId}
                    </Anchor>
                    <ForwardedBadge c={c} />
                  </Group>
                  {/* No tab stop on a row's time, its badges or its action: the case link is the row's one stop */}
                  <Timestamp iso={c.openedAt} age size="xs" focusable={false} />
                </StackTable.Td>
                <StackTable.Td data-label="Outcome">
                  <OutcomeBadge c={c} scenario={scenario} focusable={false} />
                </StackTable.Td>
                <StackTable.Td data-label="Proposed action" data-label-hidden className="case-last">
                  {gone ? (
                    <Text size="sm">{gone.nothingProposed}</Text>
                  ) : (
                    <DispositionBadge
                      disposition={c.disposition}
                      focusable={false}
                      kind={c.receiver && fhirReceivers?.has(c.receiver) ? 'fhir_r4' : undefined}
                    />
                  )}
                  {proposalNote(c) ? (
                    <Text size="xs" c="dimmed" mt={2}>
                      {proposalNote(c)}
                    </Text>
                  ) : null}
                </StackTable.Td>
                <StackTable.Td data-label="At the receiver" data-label-hidden className="case-meta">
                  <AtReceiver c={c} />
                </StackTable.Td>
                <StackTable.Td
                  data-label="What happened"
                  data-label-hidden
                  maw={420}
                  className="stack-line case-line"
                >
                  <WhatHappened c={c} />
                </StackTable.Td>
                <StackTable.Td data-label="Scenario" data-label-hidden className="case-meta">
                  <Text size="sm">{c.scenario || 'none'}</Text>
                  <Text size="xs" c="dimmed" className="case-mode">
                    {humanize(c.mode)}
                  </Text>
                </StackTable.Td>
                <StackTable.Td data-label="Investigated by" data-label-hidden className="case-meta">
                  <InvestigatedBy c={c} />
                </StackTable.Td>
              </StackTable.Tr>
            );
          })}
        </StackTable.Tbody>
      </StackTable>
    </Table.ScrollContainer>
  );
}

/** The states that need a person, first: each a tile that filters the list, with its count from the API. */
const ATTENTION = ['awaiting_approval', 'escalated', 'blocked'] as const;

/** A tile's accessible name: its figure, its words and what pressing does, so "15 Escalated Show these". */
const tileName = (n: number | string | undefined, label: string, caption: string) =>
  `${n === undefined ? '' : `${n} `}${label} ${caption}`;

/** What a tile says (one word, to keep the page's words few) and what its accessible name adds. */
const SHOW = { seen: 'Show', name: 'Show these' };
const SHOWING = { seen: 'Showing; press to clear', name: 'Showing these; press to clear' };

/**
 * A failed case needs a person too; its tile shows only when there is one, or a tile of nought would say nothing. With
 * more failed cases than the count read (`atMost`), ones a person gave up may still be in it, so it reads "at most".
 */
function FailedTile({
  n,
  atMost,
  chosen,
  onChoose,
}: {
  n: number | undefined;
  atMost: boolean;
  chosen: boolean;
  onChoose: () => void;
}) {
  const o = caseOutcome({ state: 'failed', disposition: '' });
  const caption = chosen ? SHOWING : SHOW;
  return (
    <StatTile
      label={atMost ? `${o.short}, at most` : o.short}
      figure={n === undefined ? '…' : n}
      caption={caption.seen}
      tone={o.tone}
      icon={o.icon as TablerIcon | undefined}
      onClick={onChoose}
      pressed={chosen}
      aria-label={`${atMost ? 'At most ' : ''}${tileName(n, o.short, caption.name)}`}
    />
  );
}

export function AttentionTile({
  state,
  chosen,
  onChoose,
}: {
  state: (typeof ATTENTION)[number];
  chosen: boolean;
  onChoose: () => void;
}) {
  const count = useCases({ state, limit: 1 });
  const o = caseOutcome({ state, disposition: '' });
  const n = count.data?.total;
  const caption = chosen ? SHOWING : SHOW;
  return (
    <StatTile
      label={o.short}
      figure={n === undefined ? '…' : n}
      caption={caption.seen}
      tone={o.tone}
      icon={o.icon as TablerIcon | undefined}
      onClick={onChoose}
      pressed={chosen}
      aria-label={tileName(n, o.short, caption.name)}
    />
  );
}

/**
 * The closed outcomes the tiles count: a case that ended otherwise than its scenario expects (shown only when there is
 * one, as a tile of nought would say nothing), a delivery the verifier confirmed, one the engine got through by itself
 * and one Shutter sent again under an outage's approval (each likewise only when there is one), a case with nothing to
 * send (verified or not, since both say the receiver needed nothing), and a case a person handled or gave up.
 */
export const CLOSED_GROUPS: {
  id: 'unexpected' | 'delivered' | 'engine' | 'resent' | 'nothing' | 'by-hand' | 'reset';
  label: string;
  tone: Tone;
  icon: TablerIcon;
  keys: CaseOutcomeKey[];
}[] = [
  {
    id: 'unexpected',
    label: 'Not as expected',
    tone: 'blocking',
    icon: IconTargetOff,
    keys: ['not-as-expected'],
  },
  {
    id: 'delivered',
    label: 'Delivered, verified',
    tone: 'positive',
    icon: IconCircleCheck,
    keys: ['delivered'],
  },
  {
    id: 'engine',
    label: 'Delivered by the engine',
    tone: 'neutral',
    icon: IconCircleCheck,
    keys: ['delivered-by-engine'],
  },
  {
    id: 'resent',
    label: 'Sent again, approved',
    tone: 'neutral',
    icon: IconCircleCheck,
    keys: ['resent-by-shutter'],
  },
  {
    id: 'nothing',
    label: 'Nothing to send',
    tone: 'neutral',
    icon: IconCircleMinus,
    keys: ['nothing-to-send-verified', 'nothing-to-send', 'already-delivered'],
  },
  {
    id: 'by-hand',
    label: 'By hand',
    tone: 'neutral',
    icon: IconTool,
    keys: ['handled-by-hand', 'abandoned'],
  },
  {
    id: 'reset',
    label: 'Closed by a reset',
    tone: 'neutral',
    icon: IconCircleOff,
    keys: ['closed-by-reset'],
  },
];

export type ClosedGroupId = (typeof CLOSED_GROUPS)[number]['id'];

/** The cases of a closed outcome group, among those given, each judged against its own scenario's expectation. */
export function casesOfGroup(
  items: CaseSummary[],
  group: ClosedGroupId,
  scenarioOf: (c: CaseSummary) => ExpectedScenario | undefined,
): CaseSummary[] {
  const keys = CLOSED_GROUPS.find((g) => g.id === group)?.keys ?? [];
  return items.filter((c) => keys.includes(caseOutcome(c, scenarioOf(c)).key));
}

/** How many of the given cases are in each closed outcome group. */
export function closedCounts(
  items: CaseSummary[],
  scenarioOf: (c: CaseSummary) => ExpectedScenario | undefined,
): Record<ClosedGroupId, number> {
  return {
    unexpected: casesOfGroup(items, 'unexpected', scenarioOf).length,
    delivered: casesOfGroup(items, 'delivered', scenarioOf).length,
    engine: casesOfGroup(items, 'engine', scenarioOf).length,
    resent: casesOfGroup(items, 'resent', scenarioOf).length,
    nothing: casesOfGroup(items, 'nothing', scenarioOf).length,
    'by-hand': casesOfGroup(items, 'by-hand', scenarioOf).length,
    reset: casesOfGroup(items, 'reset', scenarioOf).length,
  };
}

/** A closed outcome's tile: how many of the newest cases ended that way; pressed, it filters the list to them. */
export function ClosedTile({
  group,
  count,
  chosen,
  onChoose,
}: {
  group: (typeof CLOSED_GROUPS)[number];
  count: number | undefined;
  chosen: boolean;
  onChoose: () => void;
}) {
  const caption = chosen ? SHOWING : SHOW;
  return (
    <StatTile
      label={group.label}
      figure={count === undefined ? '…' : count}
      caption={caption.seen}
      tone={group.tone}
      icon={group.icon}
      onClick={onChoose}
      pressed={chosen}
      aria-label={tileName(count, group.label, caption.name)}
    />
  );
}

/** A labelled group of tiles; more than four stand in one row where the page is wide (`wide`, their number). */
function TileGroup({
  title,
  four,
  wide = 4,
  children,
}: {
  title: string;
  four?: boolean;
  wide?: number;
  children: ReactNode;
}) {
  const id = useId();
  return (
    <section aria-labelledby={id}>
      <Text id={id} className="overline" mb={6}>
        {title}
      </Text>
      <SimpleGrid
        cols={four ? { base: 2, md: 4, lg: Math.max(4, wide) } : 3}
        spacing="xs"
        className="cases-tiles"
      >
        {children}
      </SimpleGrid>
    </section>
  );
}

/**
 * The empty list with no filter on: what it says depends on the install (emptyCases.ts), read from the health report
 * only here, where the list is empty, so a list with cases asks for nothing more. Until the report has answered (or
 * failed), the loader stays, so a live install never shows the words for an unknown one first.
 */
function NoCasesYet() {
  const health = useHealth();
  const can = useCan();
  const { kind, words, link } = emptyGuidance({ trial: TRIAL, health: health.data, can });
  if (!TRIAL && health.isPending) return <PageSkeleton label="Loading the cases…" />;
  return (
    <div data-testid="no-cases" data-install={kind}>
      <EmptyState
        icon={IconListDetails}
        hue="indigo"
        action={
          <Anchor component={Link} to={link.to} size="sm">
            {link.label}
          </Anchor>
        }
      >
        {words}
      </EmptyState>
    </div>
  );
}

/** The request the list's page reads, as an engineer would type it. */
function requestOf(filters: CaseFilters): string {
  const params = new URLSearchParams();
  for (const [k, v] of Object.entries(filters)) if (v !== undefined && v !== '') params.set(k, String(v));
  return `GET /api/shutter/cases?${params.toString()}`;
}

export default function CasesPage() {
  // The filter and the page live in the address, so Back from a case returns to this list and not the first page of all
  const [params, change] = useListParams();
  const asked = params.get('state');
  const state = asked && (CASE_STATE_NAMES as readonly string[]).includes(asked) ? asked : null;
  // A closed outcome chosen from the Closed tiles: the list then shows those cases among the newest 100
  const outcome = CLOSED_GROUPS.find((g) => g.id === params.get('outcome'))?.id ?? null;
  // A link from the Scenarios page names its scenario (S22: one case per receiver)
  const scenario = params.get('scenario');
  const page = Math.max(1, Math.floor(Number(params.get('page'))) || 1);
  // Hide resolved, kept as resolved=0 like the rest; an address from 1.4.5, whose switch kept open=1, turns it on
  // too. The resolved state or a closed outcome in the same address wins: the list never shows nothing for a choice
  // the person made. A blocked, escalated or failed case still needs a person, so those states stay beside it
  const hideAsked = params.get('resolved') === '0' || params.get('open') === '1';
  const hideResolved = hideAsked && state !== 'resolved' && outcome === null;
  // One write for all of them. 1.4.5's open=1 becomes resolved=0 at the first, whatever it changes (a page, a
  // scenario), so the switch stays as it reads and the address says what the list shows
  const setList = (patch: {
    state?: string | null;
    outcome?: string | null;
    scenario?: string | null;
    resolved?: string | null;
    page?: number;
  }) => {
    change((next) => {
      if (next.get('open') === '1' && !next.has('resolved')) next.set('resolved', '0');
      next.delete('open');
      for (const [k, v] of Object.entries(patch)) {
        if (v && !(k === 'page' && v === 1)) next.set(k, String(v));
        else next.delete(k);
      }
    });
  };
  const filters: CaseFilters = {
    state: state ?? undefined,
    scenario: scenario ?? undefined,
    resolved: hideResolved ? 0 : undefined,
    limit: PAGE,
    offset: (page - 1) * PAGE,
  };
  const paged = useCases(filters, outcome === null);
  const newest = useCases({ limit: NEWEST });
  const failedCount = useFailedCount();
  const failed = failedCount?.count;
  const failedAtMost = failedCount?.atMost ?? false;
  // A chosen tile stays, or the filter on show could not be turned off where it was turned on
  const failedShown = (failed ?? 0) > 0 || state === 'failed';
  const scenarios = useScenarios();
  const scenarioList: Scenario[] = useMemo(() => scenarios.data?.scenarios ?? [], [scenarios.data]);
  const byId = useMemo(() => new Map(scenarioList.map((s) => [s.id, s])), [scenarioList]);
  const siteProfile = useSiteProfile().data?.profile;
  const fhirReceivers = useMemo(() => fhirReceiversOf(siteProfile), [siteProfile]);
  const scenarioOf = (c: CaseSummary) => byId.get(c.scenario);

  const newestItems = newest.data?.items;
  const counts = useMemo(
    () =>
      newestItems && !scenarios.isPending ? closedCounts(newestItems, (c) => byId.get(c.scenario)) : null,
    [newestItems, scenarios.isPending, byId],
  );
  // A chosen tile stays, or the filter on show could not be turned off where it was turned on
  // Not as expected, delivered by the engine, sent again and closed by a reset show only when they have cases
  const closedShown = CLOSED_GROUPS.filter(
    (g) =>
      !['unexpected', 'engine', 'resent', 'reset'].includes(g.id) ||
      outcome === g.id ||
      (counts?.[g.id] ?? 0) > 0,
  );
  // More cases than the read holds: the Closed tiles count the newest ones only, and say so
  const overBase = (newest.data?.total ?? 0) > NEWEST;

  // The list on show: the server's page, or (a closed outcome chosen) that outcome's cases among the newest 100
  const chosenOutcome = outcome ? newestItems && casesOfGroup(newestItems, outcome, scenarioOf) : undefined;
  const matching = chosenOutcome?.filter((c) => !scenario || c.scenario === scenario);
  const read = outcome ? newest : paged;
  const items = outcome ? matching?.slice((page - 1) * PAGE, page * PAGE) : paged.data?.items;
  const total = outcome ? (matching?.length ?? 0) : (paged.data?.total ?? 0);
  // A page past the end, from an old address, offers the way back as a filter does
  const filtered = state !== null || outcome !== null || scenario !== null || hideResolved || page > 1;
  // A closed outcome is looked for among the newest cases only: with more cases than that, the list says so
  const bounded = outcome !== null && overBase;

  // A Closed tile or the resolved state is the newer choice, so it turns Hide resolved off; any other state (blocked,
  // escalated and failed among them) leaves it as it is
  const choose = (next: { state?: string | null; outcome?: ClosedGroupId | null }) =>
    setList({
      state: next.state ?? null,
      outcome: next.outcome ?? null,
      resolved: hideResolved && !next.outcome && next.state !== 'resolved' ? '0' : null,
      page: 1,
    });
  // Turned on over a Closed tile or the resolved state, the switch is the newer choice, and that one gives way
  const setHideResolved = (on: boolean) =>
    setList({
      resolved: on ? '0' : null,
      ...(on ? { outcome: null, ...(state === 'resolved' ? { state: null } : {}) } : {}),
      page: 1,
    });
  const emptyWords = bounded
    ? `No matches in the ${NEWEST} most recent cases. Older cases have not been searched.`
    : hideResolved && total === 0
      ? `No cases ${state !== null || scenario !== null ? 'match these filters' : 'to show'}. Resolved cases are hidden.`
      : 'No cases match these filters.';
  const scenarioIds = scenarioList.map((s) => s.id);
  if (scenario && !scenarioIds.includes(scenario)) scenarioIds.push(scenario);
  // "Show every case" and "Try again" go from the page as they are pressed: the focus goes to the first filter, above
  // the list, and the count beside the filters says what the list now holds
  const firstFilter = useRef<HTMLSelectElement>(null);

  return (
    <>
      <PageHeader
        title="Cases"
        icon={IconListDetails}
        hue="indigo"
        lead="Every failed delivery, newest first. Tiles show which need a person."
      />
      <Stack gap="md">
        <div className="cases-tile-groups" data-closed={closedShown.length} data-need={failedShown ? 4 : 3}>
          <TileGroup title="Needs a person" four={failedShown}>
            {ATTENTION.map((a) => (
              <AttentionTile
                key={a}
                state={a}
                chosen={state === a && outcome === null}
                onChoose={() => choose({ state: state === a ? null : a })}
              />
            ))}
            {failedShown ? (
              <FailedTile
                n={failed}
                atMost={failedAtMost}
                chosen={state === 'failed' && outcome === null}
                onChoose={() => choose({ state: state === 'failed' ? null : 'failed' })}
              />
            ) : null}
          </TileGroup>
          <TileGroup
            title={overBase ? 'Closed, in the newest 100' : 'Closed'}
            four={closedShown.length > 3}
            wide={closedShown.length}
          >
            {closedShown.map((g) => (
              <ClosedTile
                key={g.id}
                group={g}
                count={counts?.[g.id]}
                chosen={outcome === g.id}
                onChoose={() => choose({ outcome: outcome === g.id ? null : g.id })}
              />
            ))}
          </TileGroup>
        </div>
        <Stack gap={6} className="cases-legend">
          <ToneLegend />
          <TechDetail label="How to read this list" kind="explain">
            <Text size="sm" maw="68ch">
              Outcome is where the case stands, and what came of it. Proposed action is what its plan
              proposed, which the gate can still stop: Blocked beside Resend is a resend that was proposed and
              blocked. At the receiver is what was written and what the verifier found there. Investigated by
              is who made the plan.
              {failedAtMost
                ? ` Failed is at most its figure: cases a person gave up are taken off among the ${FAILED_READ} newest failed cases only.`
                : null}
            </Text>
          </TechDetail>
        </Stack>
        <Card padding="md" data-tour="cases-list">
          <Group gap="sm" mb="sm" wrap="wrap" align="flex-end">
            <NativeSelect
              ref={firstFilter}
              label="State"
              value={state ?? ''}
              onChange={(e) => choose({ state: e.currentTarget.value || null })}
              data={[
                { value: '', label: 'Any state' },
                ...CASE_STATE_NAMES.map((s) => ({ value: s, label: caseState(s).label })),
              ]}
              w={200}
            />
            <NativeSelect
              label="Scenario"
              value={scenario ?? ''}
              onChange={(e) => setList({ scenario: e.currentTarget.value || null, page: 1 })}
              data={[{ value: '', label: 'Any scenario' }, ...scenarioIds]}
              w={170}
            />
            <Switch
              label="Hide resolved"
              checked={hideResolved}
              onChange={(e) => setHideResolved(e.currentTarget.checked)}
              className="cases-hide-resolved"
            />
            {/* Always on the page, empty while the list is read: a region put on the page with its words is not
                announced, so a list that filters down to none, or arrives after Try again, would say nothing */}
            <Text size="sm" c="dimmed" pb={6} ml="auto" aria-live="polite" data-testid="cases-count">
              {read.data && !bounded ? `${plural(total, 'case')}${hideResolved ? ' not resolved' : ''}` : ''}
            </Text>
          </Group>
          {bounded && read.data && total > 0 ? (
            <Text size="sm" mb="sm" aria-live="polite">
              {plural(total, 'match')} among the {NEWEST} most recent cases. Older cases have not been
              searched.
            </Text>
          ) : null}
          {read.isPending || (scenarios.isPending && !read.isError) ? (
            <PageSkeleton label="Loading the cases…" />
          ) : null}
          {read.isError ? (
            <ErrorAlert
              error={read.error}
              title="The cases could not be read"
              onRetry={() => {
                firstFilter.current?.focus();
                void read.refetch();
              }}
            />
          ) : null}
          {read.data && !scenarios.isPending && items && items.length === 0 ? (
            filtered ? (
              <EmptyState
                icon={IconListDetails}
                hue="indigo"
                action={
                  <Button
                    size="xs"
                    variant="default"
                    onClick={() => {
                      firstFilter.current?.focus();
                      setList({ state: null, outcome: null, scenario: null, resolved: null, page: 1 });
                    }}
                  >
                    Show every case
                  </Button>
                }
              >
                {emptyWords}
              </EmptyState>
            ) : (
              <NoCasesYet />
            )
          ) : null}
          {read.data && !scenarios.isPending && items && items.length > 0 ? (
            <CasesTable items={items} scenarios={scenarioList} fhirReceivers={fhirReceivers} />
          ) : null}
          {total > PAGE ? (
            <Group justify="flex-end" mt="sm">
              <Pagination
                total={Math.ceil(total / PAGE)}
                value={page}
                onChange={(n) => setList({ page: n })}
                size="sm"
                getControlProps={(control) => ({ 'aria-label': `${control} page` })}
                getItemProps={(n) => ({ 'aria-label': `Page ${n}` })}
              />
            </Group>
          ) : null}
          {read.data ? (
            <ApiSource
              endpoint={requestOf(outcome ? { limit: NEWEST } : filters)}
              data={outcome ? newest.data : paged.data}
            />
          ) : null}
        </Card>
      </Stack>
    </>
  );
}
