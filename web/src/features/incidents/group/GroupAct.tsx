import { Button, Group, Stack, Text, Textarea } from '@mantine/core';
import { notifications } from '@mantine/notifications';
import { useContext, useEffect, useRef, useState, type MouseEvent } from 'react';
import { newIdempotencyKey } from '@/api/client';
import { ConfirmModal } from '@/components/ConfirmModal';
import { StatusNotice } from '@/components/StatusBadge';
import { answerLost } from '@/lib/errors';
import { actRefusal, type ActWords } from './groupWords';
import { TellOutcome, useGroupAct, type GroupActBody, type Outcome } from './hooks';
import { giveBack, placesOf } from './keyboard';
import type { GroupActAnswer, MessageGroup } from './types';

const NOTE_MAX = 1000;

const refusalHeading = (e: unknown) => (answerLost(e) ? 'No answer came back' : 'Not taken');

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
  const tell = useContext(TellOutcome);
  const [opened, setOpened] = useState(false);
  const [told, setTold] = useState(false);
  const [text, setText] = useState('');
  const [key, setKey] = useState('');
  // The refusal this dialog shows. Its button goes when the message has ended or the group was closed meanwhile, and the
  // dialog with it: the section then says it in one of its own
  const refused = useRef<Outcome | null>(null);
  const places = useRef<HTMLElement[]>([]);
  const here = useRef(true);
  useEffect(() => {
    here.current = true;
    return () => {
      here.current = false;
      if (refused.current) tell(refused.current);
      else giveBack(places.current);
    };
  }, [tell]);
  const close = () => {
    refused.current = null;
    places.current = [];
    setOpened(false);
  };
  const open = (e: MouseEvent<HTMLElement>) => {
    places.current = placesOf(e.currentTarget);
    setTold(false);
    setText('');
    setKey(newIdempotencyKey());
    act.reset();
    setOpened(true);
  };
  const submit = async () => {
    const own = text.trim();
    refused.current = null;
    try {
      const answer = await act.mutateAsync({
        act: name,
        version: g.version,
        ...body,
        ...(name === 'handled_by_hand' ? { note: own } : { reason: own }),
        idempotencyKey: key,
      });
      const said = words.done?.(answer);
      // The section's dialog takes the keyboard, so this one doesn't give it back to its button
      setTold(!!said?.left);
      setOpened(false);
      if (said?.left) tell({ title: words.title, ...said.left, places: places.current });
      else if (said) notifications.show({ color: 'blue', title: said.title, message: said.message });
      onDone?.(answer);
    } catch (e) {
      // Another try is another act: the key of a refused one would only replay the refusal
      setKey(newIdempotencyKey());
      const said = {
        title: words.title,
        heading: refusalHeading(e),
        lines: [actRefusal(e)],
        places: places.current,
      };
      if (here.current) refused.current = said;
      else tell(said);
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
        onClose={() => (act.isPending ? undefined : close())}
        returnFocus={!told}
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
              title={refusalHeading(act.error)}
              role="alert"
            >
              <Text size="sm">{actRefusal(act.error)}</Text>
            </StatusNotice>
          ) : null}
          <Group justify="flex-end" gap="sm">
            <Button variant="default" onClick={close} disabled={act.isPending}>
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

/** How an act ended when something is left to read: open until it is closed, whatever became of the group meanwhile. */
export function ActOutcome({ outcome: o, onClose }: { outcome: Outcome; onClose: () => void }) {
  useEffect(() => () => giveBack(o.places), [o.places]);
  return (
    <ConfirmModal opened onClose={onClose} title={o.title}>
      <Stack gap="sm">
        <StatusNotice tone="attention" title={o.heading} role="alert">
          <Stack gap={4}>
            {o.lines.map((line, i) => (
              <Text size="sm" key={i}>
                {line}
              </Text>
            ))}
          </Stack>
        </StatusNotice>
        <Group justify="flex-end">
          <Button onClick={onClose} data-autofocus>
            Done
          </Button>
        </Group>
      </Stack>
    </ConfirmModal>
  );
}
