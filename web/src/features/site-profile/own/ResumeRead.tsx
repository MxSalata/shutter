import { Checkbox, List, Stack, Text } from '@mantine/core';
import { useId } from 'react';
import { cannotTell, resumeChangeWords, type ResumeChange } from './resume';

/**
 * The receivers whose kind changed while the entry was suspended, each with what it does to the entry, and the tick the
 * dialog's button waits for. A reader who cannot send or approve here reads the list and is offered no tick.
 */
export function ResumeRead({
  changes,
  ticked,
  onTick,
  offerTick,
}: {
  changes: readonly ResumeChange[];
  ticked: boolean;
  onTick: (on: boolean) => void;
  offerTick: boolean;
}) {
  const id = useId();
  if (!changes.length) return null;
  const unknown = cannotTell(changes);
  return (
    <Stack gap="xs" component="section" aria-labelledby={id} data-testid="own-resume-changes">
      <Text size="sm" fw={600} id={id}>
        {unknown
          ? "What changed since it was suspended can't be told"
          : `Receivers whose kind changed since it was suspended (${changes.length})`}
      </Text>
      <Text size="sm">
        {unknown
          ? "The site profile in force when it was suspended can't be found or read. Check each receiver's kind in the site profile before this entry applies again."
          : 'Nobody was asked about these when they were saved, because the entry was suspended. Read what each does before it applies again.'}
      </Text>
      {unknown ? null : (
        <List size="sm" spacing={6} aria-labelledby={id}>
          {changes.map((c) => (
            <List.Item key={c.receiver}>
              <Text size="sm" style={{ overflowWrap: 'anywhere' }}>
                {resumeChangeWords(c)}
              </Text>
            </List.Item>
          ))}
        </List>
      )}
      {offerTick ? (
        <Checkbox
          checked={ticked}
          onChange={(e) => onTick(e.currentTarget.checked)}
          label={unknown ? "I have read that it can't be told." : 'I have read what changed.'}
        />
      ) : null}
    </Stack>
  );
}
