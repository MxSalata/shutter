import { Stack, Text, Title } from '@mantine/core';
import { useEffect, useState } from 'react';
import { useLocation } from 'react-router';
import { ErrorAlert } from '@/components/ErrorAlert';
import { StatusNotice } from '@/components/StatusBadge';
import { Answers, CantJudge } from './Answers';
import { ActOutcome } from './GroupAct';
import { GroupCard } from './GroupCard';
import { GROUPS_TITLE_ID } from './keyboard';
import { TellOutcome, useAnswers, useGroups, useLinkedGroup, type Outcome } from './hooks';
import type { GroupPart } from './types';

/** What each part of Group Watch does, for the lines about it. */
const PART_LABEL: Record<string, string> = {
  notices: 'Notices',
  causes: 'Grouping refusals by cause',
  settle: 'Closing settled groups',
  answers: "Waiting for the application's answer",
  census: 'The scheduled failure count',
};

const partLabel = (p: GroupPart) => PART_LABEL[p.name] ?? p.name;

/** Lands a link to one group on its card, once the card is there. A later read of the list does not scroll again. */
function useLanding(id: string, ready: boolean) {
  useEffect(() => {
    if (ready && id) document.getElementById(`group-${id}`)?.scrollIntoView({ block: 'start' });
  }, [id, ready]);
}

/**
 * The groups under the outages (CONTRACTS 21): messages that share a problem, and what the receivers' applications answered.
 * Nothing shows while there is no group and the site profile turns no part on, so an upgraded site sees the page it had. A
 * link to one group (`#group-7`, from a case) lands on its card, and shows it when it is closed by now.
 */
export function GroupSection() {
  const [outcome, setOutcome] = useState<Outcome | null>(null);
  return (
    <TellOutcome.Provider value={setOutcome}>
      <Groups />
      {outcome ? <ActOutcome outcome={outcome} onClose={() => setOutcome(null)} /> : null}
    </TellOutcome.Provider>
  );
}

function Groups() {
  const groups = useGroups();
  const data = groups.data;
  const answers = useAnswers(!!data?.parts.some((p) => p.name === 'answers' && p.on));
  const linked = /^#group-(\d+)$/.exec(useLocation().hash)?.[1] ?? '';
  const open = !!data?.items.some((g) => g.id === linked);
  useLanding(linked, open);
  if (groups.isError)
    return (
      <ErrorAlert
        error={groups.error}
        title="The groups could not be read"
        onRetry={() => void groups.refetch()}
      />
    );
  // settle always runs, so it says nothing about what the site turned on
  const on = data?.parts.filter((p) => p.on && p.name !== 'settle') ?? [];
  if (!data || (data.items.length === 0 && on.length === 0 && !linked)) return null;
  const failing = data.parts.filter((p) => p.on && p.error);
  const idle = on.filter((p) => !p.inBuild);
  return (
    <Stack gap="sm" mb="md" data-testid="groups">
      <Title order={2} fz="lg" id={GROUPS_TITLE_ID} tabIndex={-1}>
        Groups
      </Title>
      {failing.map((p) => (
        <StatusNotice key={p.name} tone="attention" role="status" title="Not working">
          <Text size="sm">
            {partLabel(p)}: {p.error}
          </Text>
        </StatusNotice>
      ))}
      <CantJudge receivers={answers.data?.receivers ?? []} />
      {idle.length > 0 ? (
        <Text size="sm">
          Turned on in the site profile, but this release does nothing with it yet:{' '}
          {idle.map(partLabel).join(', ')}.
        </Text>
      ) : null}
      {linked && !open ? <LinkedGroup key={linked} id={linked} /> : null}
      {data.items.length === 0 ? <Text size="sm">No groups are open.</Text> : null}
      {data.items.map((g) => (
        <GroupCard key={g.id} group={g} />
      ))}
      <Answers read={answers} />
    </Stack>
  );
}

/** The group a link names that is not among the open ones: closed by now, or no longer kept. */
function LinkedGroup({ id }: { id: string }) {
  const read = useLinkedGroup(id);
  useLanding(id, !!read.data);
  if (read.isPending) return null;
  if (read.isError)
    return (
      <ErrorAlert
        error={read.error}
        title={`Group ${id} could not be read`}
        onRetry={() => void read.refetch()}
      />
    );
  if (!read.data)
    return (
      <Text size="sm">Group {id} is no longer kept: closed groups are removed after the retention days.</Text>
    );
  return <GroupCard group={read.data} />;
}
