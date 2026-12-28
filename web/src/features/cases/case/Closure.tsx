import { Button, Checkbox, Group, List, Stack, Text, Textarea } from '@mantine/core';
import { notifications } from '@mantine/notifications';
import { useState } from 'react';
import { newIdempotencyKey } from '@/api/client';
import { useCan, useClosure, useMe, useReinvestigate } from '@/api/hooks';
import type { CaseDetail } from '@/api/types';
import { TRIAL } from '@/env/mode';
import { NOT_IN_TRIAL } from '@/env/copy';
import { describeError } from '@/lib/errors';
import { KeyValueList } from '@/components/KeyValueList';
import { Timestamp } from '@/components/Timestamp';
import { asArray } from '@/lib/json';
import { humanize } from '@/lib/format';
import { ConfirmModal } from '@/components/ConfirmModal';
import { fullStop, STILL_RESENDABLE } from '@/features/incidents/group/groupWords';
import { NotCheckedWords } from './NotCheckedWords';
import { AT_THE_RECEIVER, type NotChecked } from './receiver';
import { Section } from './Section';

const text = (x: unknown) => (typeof x === 'string' ? x : JSON.stringify(x));

/**
 * Reopens a case that stopped (blocked, escalated or failed) once its cause may have changed: the case collects fresh
 * evidence and gets a new plan version, and the earlier plan and approval stay as history. For operators. The trial
 * shows it disabled with its reason: a new investigation needs a real model, which the trial never calls.
 */
export function Reinvestigate({ c }: { c: CaseDetail }) {
  const me = useMe().data;
  const reopen = useReinvestigate(c.caseId);
  const [opened, setOpened] = useState(false);
  const [reason, setReason] = useState('');
  const [key, setKey] = useState('');
  if (TRIAL)
    return (
      <Group gap="sm" wrap="wrap">
        <Button variant="default" disabled aria-describedby="reinvestigate-reason">
          Reinvestigate
        </Button>
        <Text size="xs" c="dimmed" id="reinvestigate-reason">
          {NOT_IN_TRIAL.model}
        </Text>
      </Group>
    );
  if (!me?.operator) return null;
  const open = () => {
    setReason('');
    setKey(newIdempotencyKey());
    reopen.reset();
    setOpened(true);
  };
  const submit = () =>
    reopen.mutate(
      { reason: reason.trim(), idempotencyKey: key },
      {
        onSuccess: () => {
          setOpened(false);
          notifications.show({
            color: 'blue',
            title: 'Reopened',
            message: 'Fresh evidence is being collected and the case is investigated again.',
          });
        },
      },
    );
  return (
    <>
      {/* What it does is said in its confirm, with the history it keeps */}
      <Group gap="sm" wrap="wrap">
        <Button variant="default" onClick={open}>
          Reinvestigate
        </Button>
      </Group>
      <ConfirmModal opened={opened} onClose={() => setOpened(false)} title={`Reinvestigate ${c.caseId}`}>
        <Stack gap="sm">
          <Text size="sm">
            The case collects fresh evidence and is investigated again, with a new plan version; the earlier
            plan and approval stay as history. This can plan another resend, which this site&apos;s policy may
            release with no person. If the team has already corrected the receiver, mark the case as handled
            instead.
          </Text>
          <Textarea
            label="Why look again"
            description="Recorded on the case with your name"
            value={reason}
            onChange={(e) => setReason(e.currentTarget.value)}
            autosize
            minRows={2}
            data-autofocus
          />
          {reopen.error ? (
            <Text size="sm" c="red">
              {describeError(reopen.error)}
            </Text>
          ) : null}
          <Group justify="flex-end">
            <Button variant="default" onClick={() => setOpened(false)}>
              Cancel
            </Button>
            <Button onClick={submit} loading={reopen.isPending} disabled={!reason.trim()}>
              Reopen the case
            </Button>
          </Group>
        </Stack>
      </ConfirmModal>
    </>
  );
}

/**
 * The tick on a hand close that the data was typed in at the receiving system (CONTRACTS 21.9): Shutter then never offers the
 * message in an outage's resend. Only for a holder of the approver role, as the server checks; where the server does not offer
 * it (the case names no delivery, or one is recorded already), its reason stands in the tick's place.
 */
export function TypedInTick({
  offer,
  checked,
  onChange,
}: {
  offer: CaseDetail['handEntry'];
  checked: boolean;
  onChange: (checked: boolean) => void;
}) {
  const can = useCan();
  if (!can.approve || !offer) return null;
  if (!offer.offered)
    return offer.why ? (
      <Text size="sm" c="dimmed">
        This close can&apos;t record that the data was typed in at the receiving system. {fullStop(offer.why)}
      </Text>
    ) : null;
  return (
    <Stack gap={4}>
      <Checkbox
        label="The data was typed in at the receiving system"
        checked={checked}
        onChange={(e) => onChange(e.currentTarget.checked)}
      />
      {checked ? <Text size="sm">{STILL_RESENDABLE}</Text> : null}
    </Stack>
  );
}

/**
 * The closing record: how the case closed, who and what took part, and what was and was not verified at the receiver.
 * The reason a stopped case waits, and what comes next, are at the top of the page. A case with no receipt reads that
 * nobody checked the receiver, with what its level allows; the record's Outcome row has the sentence.
 */
export function ClosureRecord({ c, notChecked = null }: { c: CaseDetail; notChecked?: NotChecked | null }) {
  const closed = ['resolved', 'blocked', 'escalated', 'failed'].includes(c.state);
  const closure = useClosure(c.caseId, closed);
  const cl = closure.data;
  if (!closed || !cl) return null;
  return (
    <Section id="closure" title="The closing record">
      <Stack gap="xs">
        <KeyValueList
          rows={[
            ['What Shutter decided', humanize(cl.disposition)],
            ['Outcome', cl.outcome],
            ['Gate policy version', cl.policyVersion],
            ['Closed', <Timestamp key="c" iso={cl.closedAt} />],
            ['People and systems', asArray(cl.actors).map(text).join(', ')],
          ]}
        />
        {notChecked ? (
          <>
            <Text size="xs" fw={600} c="dimmed">
              {AT_THE_RECEIVER}
            </Text>
            <NotCheckedWords accepted={notChecked.accepted} />
          </>
        ) : (
          <>
            <Text size="xs" fw={600} c="dimmed">
              Verified at the receiver
            </Text>
            {asArray(cl.verifiedEffects).length ? (
              <List size="sm" spacing={2}>
                {asArray(cl.verifiedEffects).map((x, i) => (
                  <List.Item key={i}>{text(x)}</List.Item>
                ))}
              </List>
            ) : (
              <Text size="sm" c="dimmed">
                Nothing.
              </Text>
            )}
            <Text size="xs" fw={600} c="dimmed">
              Not verified
            </Text>
            {asArray(cl.unverified).length ? (
              <List size="sm" spacing={2}>
                {asArray(cl.unverified).map((x, i) => (
                  <List.Item key={i}>{text(x)}</List.Item>
                ))}
              </List>
            ) : (
              <Text size="sm" c="dimmed">
                Nothing left unverified.
              </Text>
            )}
          </>
        )}
      </Stack>
    </Section>
  );
}
