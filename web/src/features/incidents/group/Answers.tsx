import { Anchor, Button, Card, CopyButton, Group, Stack, Table, Text, Title } from '@mantine/core';
import { IconCheck, IconCopy } from '@tabler/icons-react';
import { Link } from 'react-router';
import { CodeChip } from '@/components/CodeChip';
import { ErrorAlert } from '@/components/ErrorAlert';
import { StackTable } from '@/components/StackTable';
import { StatusBadge, StatusNotice } from '@/components/StatusBadge';
import { TechDetail } from '@/components/TechDetail';
import {
  answersLine,
  answersStatus,
  answerTimes,
  countOf,
  limitWords,
  looseAnswers,
  secondAnswersLine,
} from './groupWords';
import type { useAnswers } from './hooks';
import type { AnswerType, ReceiverAnswers } from './types';

/**
 * A receiver whose answers can no longer be judged: a watch gone blind, told as loudly as a part that fails and in the same
 * notice, since a quiet page would read as a quiet day.
 */
export function CantJudge({ receivers }: { receivers: ReceiverAnswers[] }) {
  return receivers
    .filter((a) => a.state === 'cant_judge')
    .map((a) => (
      <StatusNotice
        key={a.receiver}
        tone="attention"
        role="status"
        title={`Shutter can't judge whether ${a.receiver} answers`}
      >
        <Text size="sm">{a.why ? `${a.why}. ` : ''}A message its application lost would not show here.</Text>
      </StatusNotice>
    ));
}

/**
 * What the receivers' applications answered over the last seven days (CONTRACTS 21.6), one card each: what Shutter does with
 * the answers, the figures by message type, and the limit they suggest. Only for a receiver whose answers the site reads.
 */
export function Answers({ read }: { read: ReturnType<typeof useAnswers> }) {
  if (read.isError)
    return (
      <ErrorAlert
        error={read.error}
        title="The receivers' answers could not be read"
        onRetry={() => void read.refetch()}
      />
    );
  return (read.data?.receivers ?? []).map((a) => <ReceiverCard key={a.receiver} answers={a} />);
}

function ReceiverCard({ answers: a }: { answers: ReceiverAnswers }) {
  const status = answersStatus(a);
  const name = `Answers from ${a.receiver}`;
  const loose = looseAnswers(a);
  const second = secondAnswersLine(a);
  return (
    <Card padding="md" withBorder component="section" aria-label={name}>
      <Stack gap="sm">
        <Group gap="xs" wrap="wrap" justify="space-between">
          <Title order={3} fz="md">
            {name}
          </Title>
          <StatusBadge tone={status.tone} label={status.label} />
        </Group>
        <Text size="sm">{answersLine(a)}</Text>
        {a.types.length ? <Types types={a.types} waiting={a.mode === 'on'} /> : null}
        {loose ? <Text size="sm">{loose}</Text> : null}
        {a.unmatchedHeaders.length ? (
          <TechDetail kind="explain" label={`Answers that named no message (${a.unmatchedHeaders.length})`}>
            <Group gap="xs" wrap="wrap">
              <Text size="sm">Their header ids{a.namespace ? ` in ${a.namespace}` : ''}:</Text>
              {a.unmatchedHeaders.map((id) => (
                <CodeChip key={id}>{id}</CodeChip>
              ))}
            </Group>
          </TechDetail>
        ) : null}
        <Suggestion answers={a} />
        {second ? <Text size="sm">{second}</Text> : null}
      </Stack>
    </Card>
  );
}

const COLUMNS = [
  'Message type',
  'Sent',
  'Answered',
  'Of them refused',
  'No answer yet',
  'How long answers took',
];

function Types({ types, waiting }: { types: AnswerType[]; waiting: boolean }) {
  return (
    <Table.ScrollContainer minWidth={640} className="stack-scroll">
      <StackTable className="stack-table" aria-label="The last 7 days, by message type" verticalSpacing={6}>
        <StackTable.Thead>
          <StackTable.Tr>
            {COLUMNS.map((c) => (
              <StackTable.Th key={c}>{c}</StackTable.Th>
            ))}
          </StackTable.Tr>
        </StackTable.Thead>
        <StackTable.Tbody>
          {types.map((t) => (
            <StackTable.Tr key={t.type}>
              <StackTable.Th className="stack-row-head">
                <Text size="sm" fw={600} span>
                  {t.type}
                </Text>
                {t.note || (waiting && !t.listed) ? (
                  <Text size="xs" c="dimmed">
                    {t.note || 'not waited for'}
                  </Text>
                ) : null}
              </StackTable.Th>
              <StackTable.Td data-label="Sent">{countOf(t.sent)}</StackTable.Td>
              <StackTable.Td data-label="Answered">{countOf(t.answered)}</StackTable.Td>
              <StackTable.Td data-label="Of them refused">{countOf(t.refused)}</StackTable.Td>
              <StackTable.Td data-label="No answer yet">{countOf(t.unanswered)}</StackTable.Td>
              <StackTable.Td data-label="How long answers took">{answerTimes(t)}</StackTable.Td>
            </StackTable.Tr>
          ))}
        </StackTable.Tbody>
      </StackTable>
    </Table.ScrollContainer>
  );
}

/** The limit the week's figures suggest, for a person to copy into the site profile: Shutter never sets it (design 4.6). */
function Suggestion({ answers: a }: { answers: ReceiverAnswers }) {
  const minutes = a.suggestedLimitMinutes;
  if (typeof minutes !== 'number')
    return (
      <Text size="sm" c="dimmed">
        No limit can be suggested yet: that takes 7 days and 100 answers.
      </Text>
    );
  return (
    <Stack gap={2}>
      <Group gap="xs" wrap="wrap">
        <Text size="sm" fw={600}>
          Suggested limit: {limitWords(minutes)}
        </Text>
        <CopyButton value={String(minutes)} timeout={1500}>
          {({ copied, copy }) => (
            <Button
              size="compact-xs"
              variant="default"
              leftSection={copied ? <IconCheck size={14} aria-hidden /> : <IconCopy size={14} aria-hidden />}
              onClick={copy}
            >
              {copied ? 'Copied' : `Copy ${minutes}`}
            </Button>
          )}
        </CopyButton>
      </Group>
      <Text size="sm">
        Twice the time in which 99% of its answers came, and at least 30 minutes.{' '}
        {a.mode === 'on' && a.limitMinutes
          ? `The limit in force is ${limitWords(a.limitMinutes)}.`
          : 'No limit is in force.'}{' '}
        Shutter never sets it: enter it in the{' '}
        <Anchor component={Link} to="/site-profile" fz="inherit" underline="always">
          site profile
        </Anchor>
        .
      </Text>
    </Stack>
  );
}
