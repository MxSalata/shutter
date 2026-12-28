import { Button, Group, Stack, Text } from '@mantine/core';
import { useEffect, type RefObject } from 'react';
import { ConfirmModal } from '@/components/ConfirmModal';
import { asTyped, patientNumberWarning } from './patientNumber';
import { useAssistant } from './store';

/**
 * Asks about a question that may hold a patient's number, in the server's own words, over the panel it was typed in.
 * Change the question comes first and has focus, and closing the dialog in any way is the same answer: nothing goes, and
 * the text is still in its box. Send it as it is asks the same question again, as typed and under a key of its own, so
 * the next one is checked like the first. Either way focus is back in the box. While the dialog stands the panel leaves
 * Escape to it (the store's `asking`): the drawer, a dialog too, would close with it and take the text along.
 */
export function PatientNumberDialog<A extends object>({
  ask,
  box,
  send,
}: {
  /** The question as it was asked: the dialog stands while its answer is that warning. */
  ask: { error: unknown; variables: { ask: A } | undefined; reset: () => void };
  /** The box it was typed in. */
  box: RefObject<HTMLTextAreaElement | null>;
  /** Asks a question, as the panel does. */
  send: (ask: A) => void;
}) {
  const warning = patientNumberWarning(ask.error);
  const setAsking = useAssistant((s) => s.setAsking);
  const open = !!warning;
  useEffect(() => {
    if (!open) return;
    setAsking(true);
    return () => setAsking(false);
  }, [open, setAsking]);
  if (!open) return null;
  const change = () => {
    ask.reset();
    box.current?.focus();
  };
  const sendIt = () => {
    if (ask.variables) send(asTyped(ask.variables.ask));
    box.current?.focus();
  };
  return (
    <ConfirmModal title="Check your question" opened onClose={change} returnFocus={false}>
      <Stack gap="md">
        <Text size="sm">{warning}</Text>
        <Text size="sm">Nothing has gone to the model yet: you decide.</Text>
        <Group justify="flex-end" gap="sm">
          <Button onClick={change} data-autofocus>
            Change the question
          </Button>
          <Button variant="default" onClick={sendIt}>
            Send it as it is
          </Button>
        </Group>
      </Stack>
    </ConfirmModal>
  );
}
