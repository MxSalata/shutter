import { Button, Group, Stack, Text, Textarea } from '@mantine/core';
import { notifications } from '@mantine/notifications';
import { useEffect, useRef, useState } from 'react';
import { newIdempotencyKey } from '@/api/client';
import { ConfirmModal } from '@/components/ConfirmModal';
import { StatusNotice } from '@/components/StatusBadge';
import { answerLost } from '@/lib/errors';
import { actRefusal, type ActWords } from './groupWords';
import { useGroupAct, useIsListed, type GroupActBody } from './hooks';
import type { GroupActAnswer, MessageGroup } from './types';

const NOTE_MAX = 1000;

/**
 * One act on a group or on one of its messages (CONTRACTS 21.4): its button, and the dialog that says what it does, asks for
 * the person's words and shows how it ended. The caller renders it only where the server lists the act and the person holds
 * the approver role. No act here sends a message.
 */
export function GroupAct({
  group: g,
  act: name,
  words,
  body,
  buttonName,
  compact = false,
  onDone,
}: {
  group: MessageGroup;
  act: GroupActBody['act'];
  words: ActWords;
  /** What the act names beside its words: the message, for one typed in by hand. */
  body?: Pick<GroupActBody, 'namespace' | 'headerId'>;
  /** The button's accessible name, where several on the card read alike. */
  buttonName?: string;
  compact?: boolean;
  onDone?: (answer: GroupActAnswer) => void;
}) {
  const act = useGroupAct(g.id);
  const isListed = useIsListed(g.id);
  const [opened, setOpened] = useState(false);
  const [text, setText] = useState('');
  const [key, setKey] = useState('');
  const here = useRef(true);
  useEffect(() => {
    here.current = true;
    return () => {
      here.current = false;
    };
  }, []);
  const open = () => {
    setText('');
    setKey(newIdempotencyKey());
    act.reset();
    setOpened(true);
  };
  const submit = async () => {
    const own = text.trim();
    try {
      const answer = await act.mutateAsync({
        act: name,
        version: g.version,
        ...body,
        ...(name === 'handled_by_hand' ? { note: own } : { reason: own }),
        idempotencyKey: key,
      });
      setOpened(false);
      if (words.done) notifications.show({ color: 'blue', ...words.done });
      onDone?.(answer);
    } catch (e) {
      // Another try is another act: the key of a refused one would only replay the refusal
      setKey(newIdempotencyKey());
      // The group left the page while it was asked (somebody closed it), and the dialog goes with it: say it all the same
      if (!here.current || !isListed())
        notifications.show({ color: 'yellow', title: `${words.title}: not taken`, message: actRefusal(e) });
    }
  };
  const lost = answerLost(act.error);
  return (
    <>
      <Button size={compact ? 'compact-xs' : 'xs'} variant="default" onClick={open} aria-label={buttonName}>
        {words.button}…
      </Button>
      <ConfirmModal
        opened={opened}
        onClose={() => (act.isPending ? undefined : setOpened(false))}
        title={words.title}
      >
        <Stack gap="sm">
          <Text size="sm" fw={600} data-testid="confirm-consequence">
            {words.consequence}
          </Text>
          <Text size="sm">{words.more}</Text>
          <Textarea
            label={words.field}
            description={words.hint}
            value={text}
            onChange={(e) => setText(e.currentTarget.value)}
            maxLength={NOTE_MAX}
            autosize
            minRows={2}
            data-autofocus
          />
          {act.isError ? (
            <StatusNotice
              tone={lost ? 'attention' : 'blocking'}
              title={lost ? 'No answer came back' : 'Not taken'}
              role="alert"
            >
              <Text size="sm">{actRefusal(act.error)}</Text>
            </StatusNotice>
          ) : null}
          <Group justify="flex-end" gap="sm">
            <Button variant="default" onClick={() => setOpened(false)} disabled={act.isPending}>
              Cancel
            </Button>
            {/* After an answer that never came the act may be recorded: the words say to look first, so no second press */}
            <Button onClick={() => void submit()} loading={act.isPending} disabled={!text.trim() || lost}>
              {words.go}
            </Button>
          </Group>
        </Stack>
      </ConfirmModal>
    </>
  );
}
