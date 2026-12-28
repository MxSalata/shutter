import { Anchor, Box, Group, List, Pagination, Stack, Text } from '@mantine/core';
import { useId, useState } from 'react';
import { Link } from 'react-router';
import { useCan } from '@/api/hooks';
import { CodeChip } from '@/components/CodeChip';
import { ErrorAlert } from '@/components/ErrorAlert';
import { StatusBadge } from '@/components/StatusBadge';
import { TechDetail } from '@/components/TechDetail';
import { Timestamp } from '@/components/Timestamp';
import { formatInt } from '@/lib/format';
import { GroupAct } from './GroupAct';
import {
  controlOf,
  cutCode,
  eventWords,
  memberStatus,
  messagesLabel,
  seenLabel,
  seenWords,
  settledBy,
  sharedSeen,
  typedInWords,
} from './groupWords';
import { useGroup } from './hooks';
import type { GroupMessage, MessageGroup, MessageGroupDetail } from './types';

/** The newest things done with a group that its card lists. */
const EVENTS_SHOWN = 20;

/** The messages of a group, folded and read only when opened: 100 a page, the open ones first. */
export function GroupMessages({ group: g }: { group: MessageGroup }) {
  return (
    <TechDetail kind="explain" lazy label={messagesLabel(g)}>
      <Messages group={g} />
    </TechDetail>
  );
}

function Messages({ group: g }: { group: MessageGroup }) {
  const [page, setPage] = useState(1);
  const read = useGroup(g.id, page, g.version);
  const can = useCan();
  const rangeId = useId();
  if (read.isError)
    return (
      <ErrorAlert
        error={read.error}
        title="The group's messages could not be read"
        onRetry={() => void read.refetch()}
      />
    );
  if (!read.data)
    return (
      <Text size="sm" c="dimmed" role="status">
        Reading the messages…
      </Text>
    );
  const { members, events } = read.data;
  const from = (members.page - 1) * members.pageSize + 1;
  const range = `Messages ${formatInt(from)} to ${formatInt(from + members.items.length - 1)} of ${formatInt(members.total)}`;
  const pages = Math.ceil(members.total / members.pageSize);
  const shared = sharedSeen(members.items, g.receiver);
  return (
    <Stack gap="xs">
      <Text size="sm">
        {g.namespace
          ? `Header ids are in ${g.namespace}${g.item ? `, for the item ${g.item}` : ''}: open them in its Message Viewer.`
          : 'Open each header in the Message Viewer of its own namespace.'}
      </Text>
      {[...shared].map(([text, n]) => (
        <Text key={text} size="sm">
          {formatInt(n)} of these messages: {text}
        </Text>
      ))}
      {members.items.length ? (
        <>
          {pages > 1 ? (
            <Text size="sm" fw={600} id={rangeId}>
              {range}
            </Text>
          ) : null}
          <Box
            component="ul"
            // Safari forgets that a list with no bullets is one
            role="list"
            m={0}
            p={0}
            style={{ listStyle: 'none' }}
            aria-label={pages > 1 ? undefined : range}
            aria-labelledby={pages > 1 ? rangeId : undefined}
          >
            {members.items.map((m) => (
              <Message
                key={`${m.namespace}:${m.headerId}`}
                group={g}
                message={m}
                shared={shared}
                mayAct={can.approve}
              />
            ))}
          </Box>
        </>
      ) : (
        <Text size="sm" c="dimmed">
          No message is listed.
        </Text>
      )}
      {pages > 1 ? (
        <Pagination
          total={pages}
          value={page}
          onChange={setPage}
          size="sm"
          getControlProps={(control) => ({ 'aria-label': `${control} page` })}
          getItemProps={(n) => ({ 'aria-label': `Page ${n}` })}
        />
      ) : null}
      <Done events={events} />
    </Stack>
  );
}

/**
 * One message: what the Message Viewer needs, then its case, when it was sent and its code, how it ended once it is done,
 * and what was seen of the patient. An open one carries no badge: they come first, and each has its act.
 */
function Message({
  group: g,
  message: m,
  shared,
  mayAct,
}: {
  group: MessageGroup;
  message: GroupMessage;
  shared: Map<string, number>;
  mayAct: boolean;
}) {
  const status = memberStatus(m);
  const seen = seenWords(m.seen, g.receiver);
  const by = settledBy(m);
  return (
    <Box
      component="li"
      // Takes the keyboard once its act is done and the button has gone (keyboard.ts)
      tabIndex={-1}
      py="xs"
      style={{
        borderTop: 'calc(0.0625rem * var(--mantine-scale)) solid var(--mantine-color-default-border)',
      }}
    >
      <Group gap="xs" justify="space-between" wrap="wrap">
        <Group gap={6} wrap="wrap">
          <Text size="sm" span>
            Control id {m.controlId || 'not read'} (header {m.headerId}
            {m.namespace !== g.namespace ? ` in ${m.namespace}` : ''})
          </Text>
          {m.state !== 'open' ? <StatusBadge tone={status.tone} label={status.label} /> : null}
          {m.state !== 'open' && (by || m.stateAt) ? (
            <Text size="xs" c="dimmed" component="div">
              {by}
              {by && m.stateAt ? ', ' : null}
              {m.stateAt ? <Time iso={m.stateAt} /> : null}
            </Text>
          ) : null}
        </Group>
        {mayAct && g.state === 'open' && m.acts.includes('handled_by_hand') ? (
          <GroupAct
            group={g}
            act="handled_by_hand"
            words={typedInWords(m)}
            body={{ namespace: m.namespace, headerId: m.headerId }}
            buttonName={`Typed in by hand: ${controlOf(m)}`}
            compact
          />
        ) : null}
      </Group>
      <Text size="xs" c="dimmed" component="div">
        {m.caseId ? (
          <>
            Case{' '}
            <Anchor
              component={Link}
              to={`/cases/${encodeURIComponent(m.caseId)}`}
              fz="inherit"
              underline="always"
            >
              {m.caseId}
            </Anchor>
          </>
        ) : (
          'No case'
        )}
        {m.at ? (
          <>
            , sent <Time iso={m.at} />
          </>
        ) : null}
        {seen.some((text) => shared.has(text)) ? `, ${seenLabel(m.seen)}` : null}
        {m.code ? (
          <>
            , code <CodeChip fz="inherit">{cutCode(m.code)}</CodeChip>
          </>
        ) : null}
      </Text>
      {seen
        .filter((text) => !shared.has(text))
        .map((text) => (
          <Text key={text} size="sm" mt={4}>
            {text}
          </Text>
        ))}
    </Box>
  );
}

/** A time inside a row's line: the card names the zone once, in Since. */
const Time = ({ iso }: { iso: string }) => (
  <Timestamp iso={iso} span size="xs" c="dimmed" zone={false} focusable={false} />
);

/** What people did with the group, the newest first: when it opened stands on the card already. */
function Done({ events }: { events: MessageGroupDetail['events'] }) {
  const titleId = useId();
  const done = events.filter((e) => e.kind !== 'opened').reverse();
  if (!done.length) return null;
  return (
    <Stack gap={2}>
      <Text size="sm" fw={600} id={titleId}>
        What was done
      </Text>
      <List size="sm" spacing={2} aria-labelledby={titleId}>
        {done.slice(0, EVENTS_SHOWN).map((e, i) => (
          <List.Item key={i}>
            <Timestamp iso={e.at} zone={false} focusable={false} />
            {e.by ? `, ${e.by}` : ''}: {eventWords(e)}
          </List.Item>
        ))}
      </List>
      {done.length > EVENTS_SHOWN ? (
        <Text size="xs" c="dimmed">
          The newest {EVENTS_SHOWN} of {formatInt(done.length)}.
        </Text>
      ) : null}
    </Stack>
  );
}
