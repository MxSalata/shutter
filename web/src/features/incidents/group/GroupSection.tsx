import { Card, Group, Stack, Text, Title } from '@mantine/core';
import { ErrorAlert } from '@/components/ErrorAlert';
import { StatusBadge } from '@/components/StatusBadge';
import { useGroups } from './hooks';
import type { GroupPart, MessageGroup } from './types';

const KIND_LABEL: Record<string, string> = {
  cause: 'One cause',
  no_answer: 'Not answered',
  no_case: 'No case',
};

/** What each part of Group Watch does, for the lines about it. */
const PART_LABEL: Record<string, string> = {
  notices: 'Notices',
  causes: 'Grouping refusals by cause',
  settle: 'Closing settled groups',
  answers: "Waiting for the application's answer",
  census: 'The scheduled failure count',
};

const partLabel = (p: GroupPart) => PART_LABEL[p.name] ?? p.name;

/**
 * The groups under the outages (CONTRACTS 21): messages that share a problem. Nothing shows while there is no group and the
 * site profile turns no part on, so an upgraded site sees the page it had.
 */
export function GroupSection() {
  const groups = useGroups();
  if (groups.isError)
    return (
      <ErrorAlert
        error={groups.error}
        title="The groups could not be read"
        onRetry={() => void groups.refetch()}
      />
    );
  const data = groups.data;
  // settle always runs, so it says nothing about what the site turned on
  const on = data?.parts.filter((p) => p.on && p.name !== 'settle') ?? [];
  if (!data || (data.items.length === 0 && on.length === 0)) return null;
  const failing = data.parts.filter((p) => p.on && p.error);
  const idle = on.filter((p) => !p.inBuild);
  return (
    <Stack gap="sm" mb="md" data-testid="groups">
      <Title order={2} fz="lg">
        Groups
      </Title>
      {failing.map((p) => (
        <Group key={p.name} gap="xs" wrap="wrap" role="status">
          <StatusBadge tone="attention" label="Not working" />
          <Text size="sm">
            {partLabel(p)}: {p.error}
          </Text>
        </Group>
      ))}
      {idle.length > 0 ? (
        <Text size="sm">
          Turned on in the site profile, but this release does nothing with it yet:{' '}
          {idle.map(partLabel).join(', ')}.
        </Text>
      ) : null}
      {data.items.length === 0 ? <Text size="sm">No groups are open.</Text> : null}
      {data.items.map((g) => (
        <GroupCard key={g.id} group={g} />
      ))}
    </Stack>
  );
}

function GroupCard({ group }: { group: MessageGroup }) {
  return (
    <Card padding="md" id={`group-${group.id}`} data-testid="group">
      <Group gap="xs" mb="xs" wrap="wrap">
        <Title order={3} fz="md">
          {group.receiver}
        </Title>
        <StatusBadge tone="attention" label={KIND_LABEL[group.kind] ?? group.kind} />
      </Group>
      <Stack gap={4}>
        {group.words.map((w, i) => (
          <Text key={i} size="sm">
            {w}
          </Text>
        ))}
      </Stack>
    </Card>
  );
}
