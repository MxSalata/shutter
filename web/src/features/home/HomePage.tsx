import {
  Anchor,
  Badge,
  Button,
  Card,
  Group,
  SimpleGrid,
  Stack,
  Text,
  Title,
  VisuallyHidden,
} from '@mantine/core';
import { IconExternalLink, IconHome2 } from '@tabler/icons-react';
import type { CSSProperties } from 'react';
import { Link } from 'react-router';
import { scenariosHidden } from '@/api/can';
import { useCan, useCasesOnce, useHealth } from '@/api/hooks';
import { PageHeader } from '@/components/PageHeader';
import { Term } from '@/components/Term';
import { TRIAL, trialHref } from '@/env/mode';
import { PORTAL_SIGN_IN } from '@/lib/hospital';
import { useTechnical } from '@/stores/appearance';
import { hueVar } from '@/lib/hues';
import {
  PORTAL_PAGE,
  useGroupsOpen,
  useNeedAPerson,
  usePortalPage,
  useSections,
  type SectionItem,
} from '@/features/shell/sections';

/**
 * Where the app opens: what Shutter does, where to start, what needs a person now, and what each section is for. It only
 * points: every fact here is a section's own, and the sections come from the list the navigation is drawn from. The lead is
 * Scenarios' sentence, because its fold starts closed and this is the first thing anyone reads; it is one short line
 * from a laptop up, so it takes the page's width and not the measure a long lead needs.
 */
export default function HomePage() {
  const hidden = scenariosHidden(useCan());
  // The same list as the navigation's, so the engineer's group appears in both under Technical, or in neither
  const sections = useSections();
  return (
    <Stack gap="lg">
      <PageHeader
        title="Home"
        icon={IconHome2}
        hue="cyan"
        leadMaw="none"
        lead={
          <>
            Shutter resends a failed <Term term="hl7">HL7 delivery</Term> only when its checks pass. Otherwise
            it stops and names the patient.
          </>
        }
      />
      <FirstStep />
      <PortalCard />
      {sections.map(({ group, about, aboutLookOnly, items }) => (
        <Stack key={group} gap="xs" component="section" aria-labelledby={`home-${group}`}>
          <Group gap="xs" align="baseline" wrap="wrap">
            <Title order={2} id={`home-${group}`}>
              {group}
            </Title>
            <Text c="dimmed" size="sm">
              {(hidden && aboutLookOnly) || about}
            </Text>
          </Group>
          {/* Three across only when they fill the row, so four sections make two rows of two and none stands alone */}
          <SimpleGrid cols={{ base: 1, sm: 2, lg: items.length === 3 ? 3 : 2 }} spacing="sm">
            {items.map((item) => (
              <SectionCard key={item.to} item={item} />
            ))}
          </SimpleGrid>
        </Stack>
      ))}
    </Stack>
  );
}

/** Where the short route starts: the Scenarios page in Board mode, on S2's card, its Run focused and not pressed. */
export const START_S2 = '/scenarios?mode=board&start=S2';

/**
 * The way in for someone new. A role that cannot run scenarios (the public demo's before 1.4.4, whose hospital plays
 * them by itself) starts from the cases already there; everyone else has one start, S2 in Board mode, which shows the
 * whole path, then S3 and S8 on the same cards. The start only opens the Scenarios page at S2's card: Run there is the
 * second choice, and nothing runs before it. The whole list stays a link away. What a plain resend writes in S8 is left
 * to S8's own card and case, where the exemption that lets it through is said beside it: the page's word budget has no
 * room for both here. Plain says what the gate is in passing (rule-based safety checks, in the guided tour's words),
 * and the gate and the board are each one press from their definitions, one word longer than Technical's sentence
 * (the page's word budget allows no more); Technical keeps the sentence in its terms.
 */
function FirstStep() {
  const can = useCan();
  // A site install plays no scenarios for anyone (the Scenarios page says so): its way in is its own cases
  const playerOff = useHealth().data?.demo === false;
  const hidden = scenariosHidden(can) || playerOff;
  // Plain names the gate and the board in words, the gate one press from its definition; Technical keeps the terms
  const technical = useTechnical();
  return (
    <Card padding="md" component="section" aria-labelledby="home-first-step" data-tour="home-first-step">
      <Stack gap="xs" align="flex-start">
        <Title order={2} id="home-first-step">
          New here?
        </Title>
        <Text maw="68ch">
          {playerOff ? (
            'A failed delivery your productions forward becomes a case. Open one to see the evidence, the plan and who decided.'
          ) : hidden ? (
            "This hospital's failures are already in Cases. Open one to see the evidence, the plan and who decided."
          ) : technical ? (
            'Scenarios replay known failures: AI Hub agents propose a plan, and a deterministic gate decides whether it may write. Start with S2 in Board mode, then S3, then S8, where the board stops for a person.'
          ) : (
            <>
              Scenarios replay failures: AI Hub agents propose a plan; rule-based safety checks (the{' '}
              <Term term="gate">gate</Term>) decide if it may be sent. Start with S2 in Board mode, then S3,
              then S8, where the <Term term="board">board</Term> stops for a person.
            </>
          )}
        </Text>
        <Group gap="sm" align="center">
          <Button component={Link} to={hidden ? '/cases' : START_S2} mih={44}>
            {hidden ? 'Open the cases' : 'Start with S2'}
          </Button>
          {hidden ? null : (
            <Anchor component={Link} to="/scenarios" size="sm">
              Open the scenarios
            </Anchor>
          )}
          {TRIAL ? (
            <Anchor href={trialHref('#/scenarios', { tour: true })} size="sm">
              Take the guided tour
            </Anchor>
          ) : null}
        </Group>
        {hidden && !playerOff ? <CasesToOpen /> : null}
      </Stack>
    </Card>
  );
}

/**
 * For the role that can't run scenarios, the two cases that show most, each only while it exists: S8, whose agents
 * disagreed, and a plan waiting for approval, S2's by preference since it is the plainest.
 */
function CasesToOpen() {
  const can = useCan();
  const s8 = useCasesOnce({ scenario: 'S8', limit: 100 }).data?.items.find((c) => c.scenario === 'S8');
  const heldS2 = useCasesOnce({ state: 'awaiting_approval', scenario: 'S2', limit: 1 }, can.approve).data;
  const heldAny = useCasesOnce(
    { state: 'awaiting_approval', limit: 1 },
    can.approve && heldS2?.items.length === 0,
  ).data;
  const waiting = heldS2?.items[0] ?? heldAny?.items[0];
  if (!s8 && !waiting) return null;
  return (
    <Stack gap={4} data-testid="home-cases-to-open">
      {s8 ? (
        <Anchor component={Link} to={`/cases/${encodeURIComponent(s8.caseId)}`} size="sm">
          See the agents disagree: {s8.caseId}
        </Anchor>
      ) : null}
      {waiting ? (
        <Anchor component={Link} to={`/cases/${encodeURIComponent(waiting.caseId)}`} size="sm">
          Approve a fix yourself: {waiting.caseId}
        </Anchor>
      ) : null}
    </Stack>
  );
}

/** The demo's page inside IRIS, on an instance that has it, and the one place that says what the online demo asks first. */
function PortalCard() {
  const shown = usePortalPage();
  if (!shown) return null;
  const I = PORTAL_PAGE.icon;
  return (
    <Card
      component="a"
      href={PORTAL_PAGE.href}
      target="_blank"
      rel="noreferrer"
      padding="md"
      className="home-card"
      data-testid="home-portal-card"
      style={{ '--mark-hue': hueVar(PORTAL_PAGE.hue) } as CSSProperties}
    >
      <Group gap="sm" wrap="nowrap" align="flex-start">
        <span className="identity-mark page-icon home-card-mark" aria-hidden>
          <I size={20} stroke={1.8} />
        </span>
        <Stack gap={4} style={{ minWidth: 0 }}>
          <Title order={2} size="h4">
            {PORTAL_PAGE.label} <IconExternalLink size={14} aria-hidden style={{ verticalAlign: 'middle' }} />
            <VisuallyHidden>(opens in a new tab)</VisuallyHidden>
          </Title>
          <Text size="sm">{PORTAL_PAGE.about}</Text>
          <Text size="sm" c="dimmed">
            Online demo: Cloudflare sign-in first ({PORTAL_SIGN_IN}).
          </Text>
        </Stack>
      </Group>
    </Card>
  );
}

/** One section: a link to it, what it is for, and for two of them the one fact worth knowing before opening it. */
function SectionCard({ item }: { item: SectionItem }) {
  const I = item.icon;
  return (
    <Card
      component={Link}
      to={item.to}
      padding="md"
      className="home-card"
      style={{ '--mark-hue': hueVar(item.hue) } as CSSProperties}
    >
      <Group gap="sm" wrap="nowrap" align="flex-start">
        <span className="identity-mark page-icon home-card-mark" aria-hidden>
          <I size={20} stroke={1.8} />
        </span>
        <Stack gap={4} style={{ minWidth: 0 }}>
          <Group gap="xs" wrap="wrap">
            <Title order={3} size="h4">
              {item.label}
            </Title>
            {item.count === 'cases' ? <NeedAPerson /> : null}
            {item.count === 'groups' ? <GroupsOpen /> : null}
            {item.to === '/health' ? <ProductionState /> : null}
          </Group>
          <Text size="sm">{item.about}</Text>
        </Stack>
      </Group>
    </Card>
  );
}

/** Nothing at 0 or while it loads, and "at most" where the failed part is an upper bound, as the navigation's own count. */
function NeedAPerson() {
  const need = useNeedAPerson();
  if (!need?.count) return null;
  const { count: n, atMost } = need;
  return (
    <Badge size="sm" color="yellow" variant="light">
      {`${atMost ? 'At most ' : ''}${n} ${n === 1 ? 'needs' : 'need'} a person`}
    </Badge>
  );
}

/** The open groups, whose messages may have no case: nothing at 0 or while it isn't known. */
function GroupsOpen() {
  const open = useGroupsOpen();
  if (!open) return null;
  return (
    <Badge size="sm" color="yellow" variant="light">
      {open.words}
    </Badge>
  );
}

/** Whether the production runs, once the instance has said; the trial's is a recording's, so it says so. The Health page has the rest. */
function ProductionState() {
  const state = useHealth().data?.production_state;
  if (typeof state !== 'string') return null;
  const running = state === 'running';
  if (TRIAL)
    return (
      <Badge size="sm" color="gray" variant="light">
        {running ? 'Running when recorded' : 'Not running when recorded'}
      </Badge>
    );
  return (
    <Badge size="sm" color={running ? 'green' : 'yellow'} variant="light">
      {running ? 'Production running' : 'Production not running'}
    </Badge>
  );
}
