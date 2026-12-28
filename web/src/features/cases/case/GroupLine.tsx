import { Anchor, Group, Stack, Text } from '@mantine/core';
import { IconStack2 } from '@tabler/icons-react';
import { Link } from 'react-router';
import type { CaseGroup } from '@/api/types';
import { seenWords } from '@/features/incidents/group/groupWords';
import { groupLineWords, queuedMerge } from './groupLineWords';

/** The groups the case's message is in, each in one line with the way to its card on the Incidents page. */
export function GroupLine({ groups }: { groups: CaseGroup[] | undefined }) {
  if (!groups?.length) return null;
  return (
    <Stack gap={4} mb="sm" data-testid="case-groups">
      {groups.map((g) => (
        <Stack gap={2} key={g.id}>
          <Group gap={6} wrap="nowrap" align="baseline">
            <IconStack2 size={14} aria-hidden style={{ flex: 'none', alignSelf: 'center' }} />
            <Text size="sm">
              {groupLineWords(g)}{' '}
              <Anchor
                component={Link}
                to={`/incidents#group-${encodeURIComponent(g.id)}`}
                underline="always"
                fz="inherit"
              >
                See group {g.id}
              </Anchor>
            </Text>
          </Group>
          {[...seenWords(g.seen, g.receiver), ...queuedMerge(g)].map((text) => (
            <Text key={text} size="sm">
              {text}
            </Text>
          ))}
        </Stack>
      ))}
    </Stack>
  );
}
