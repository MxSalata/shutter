import { Box, Card, Group, Stack, Text, Title } from '@mantine/core';
import { useState, type ReactNode } from 'react';
import { useCan } from '@/api/hooks';
import { CodeChip } from '@/components/CodeChip';
import { KeyValueList } from '@/components/KeyValueList';
import { StatusBadge } from '@/components/StatusBadge';
import { Timestamp } from '@/components/Timestamp';
import { formatInt, plural } from '@/lib/format';
import { GroupAct } from './GroupAct';
import { GroupMessages } from './GroupMessages';
import {
  closeCasesWords,
  closedLine,
  closeWords,
  closingLine,
  cutCode,
  kindStatus,
  previousLine,
  said,
  totalOf,
} from './groupWords';
import type { Closing, MessageGroup } from './types';

/** The codes the card shows; the server gives at most 20, the most frequent first, and each message carries its own. */
const CODES_SHOWN = 6;

/**
 * One problem and the messages that share it (CONTRACTS 21.4), in the order a person on the integration desk needs: what
 * happened and to how many (the server's sentences), who to call, what to check, the codes, since when, how the last one
 * ended, then the messages and what may be done. Every name, label and code is drawn as text.
 */
export function GroupCard({ group: g }: { group: MessageGroup }) {
  const can = useCan();
  // What the last "close its cases" did: the answer says it once, and the list that is read next does not
  const [closing, setClosing] = useState<Closing | null>(null);
  const status = kindStatus(g);
  const previous = previousLine(g);
  const [first, ...rest] = g.words;
  const codes = g.codes.some((c) => c.code) ? g.codes : [];
  const acts = can.approve && g.state === 'open' ? g.acts : [];
  const canClose = acts.includes('close');
  const canCloseCases = acts.includes('close_cases');
  const rows: [string, ReactNode][] = [
    ['Call', said(g.words, g.call) ? null : g.call || 'Nobody is named in the site profile'],
    ['Check', said(g.words, g.runbook) ? null : g.runbook],
    ['Codes', codes.length ? <Codes codes={codes} total={totalOf(g)} /> : null],
    ['Since', g.firstAt ? <Since first={g.firstAt} last={g.lastAt} /> : null],
    ['Still open', g.openCount < g.listed ? `${formatInt(g.openCount)} of ${formatInt(g.listed)}` : null],
    ['Before', said(g.words, previous) ? null : previous],
  ];
  return (
    <Card
      padding="md"
      withBorder
      component="section"
      tabIndex={-1}
      id={`group-${g.id}`}
      data-testid="group"
      aria-label={`Group ${g.id}, ${g.receiver}`}
      // A link to the card lands below the app's fixed header
      style={{ scrollMarginTop: 'calc(var(--app-shell-header-height, 0px) + var(--mantine-spacing-md))' }}
    >
      <Stack gap="sm">
        <Group gap="xs" wrap="wrap" justify="space-between">
          <Title order={3} fz="md">
            {g.receiver}
          </Title>
          <StatusBadge tone={status.tone} label={status.label} />
        </Group>
        <Stack gap={4}>
          {first ? <Text fw={600}>{first}</Text> : null}
          {rest.map((w, i) => (
            <Text key={i} size="sm">
              {w}
            </Text>
          ))}
          {g.state === 'closed' ? <Text size="sm">{closedLine(g)}</Text> : null}
        </Stack>
        {/* The table's own cell padding would set the labels in from the sentences above them */}
        <Box mx="calc(var(--mantine-spacing-xs) * -1)">
          <KeyValueList rows={rows} labelWidth={110} />
        </Box>
        <GroupMessages group={g} />
        {closing ? (
          <Text size="sm" role="status">
            {closingLine(closing)}
          </Text>
        ) : null}
        {canClose || canCloseCases ? (
          <Group gap="xs" data-testid="group-acts">
            {canCloseCases ? (
              <GroupAct
                group={g}
                act="close_cases"
                words={closeCasesWords(g)}
                onDone={(answer) => setClosing(answer.closing ?? null)}
              />
            ) : null}
            {canClose ? <GroupAct group={g} act="close" words={closeWords(g)} /> : null}
          </Group>
        ) : null}
      </Stack>
    </Card>
  );
}

/** The receiver's codes, in fixed width, each with how many came with it; one code for them all needs no count. */
function Codes({ codes, total }: { codes: MessageGroup['codes']; total: number }) {
  const one = codes.length === 1 && codes[0].count >= total;
  return (
    <Group gap="sm" wrap="wrap">
      {codes.slice(0, CODES_SHOWN).map((c, i) => (
        <Group key={i} gap={6} wrap="wrap">
          {c.code ? <CodeChip>{cutCode(c.code)}</CodeChip> : <Text size="sm">no code</Text>}
          {one ? null : (
            <Text size="sm" c="dimmed">
              {plural(c.count, 'message')}
            </Text>
          )}
        </Group>
      ))}
      {codes.length > CODES_SHOWN ? (
        <Text size="sm" c="dimmed">
          and {codes.length - CODES_SHOWN} more, on the messages below
        </Text>
      ) : null}
    </Group>
  );
}

/** When the first of them was sent, and how long ago the last. */
function Since({ first, last }: { first: string; last?: string | null }) {
  return (
    <Text size="sm" component="div">
      <Timestamp iso={first} short />
      {last && last !== first ? (
        <>
          , the last <Timestamp iso={last} age />
        </>
      ) : null}
    </Text>
  );
}
