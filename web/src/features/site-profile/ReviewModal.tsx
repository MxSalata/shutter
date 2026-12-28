import { Accordion, Alert, Button, Checkbox, Group, List, Stack, Text } from '@mantine/core';
import { useId, useState } from 'react';
import { useUnusedApprovals } from '@/api/hooks';
import type { SiteProfile, SiteProfileView } from '@/api/types';
import { ConfirmModal } from '@/components/ConfirmModal';
import { JsonBlock } from '@/components/JsonBlock';
import { LockedNote, LockedSaveButton } from '@/components/LockedSave';
import { byEnv } from '@/env/copy';
import { TRIAL } from '@/env/mode';
import { kindChangeWords, type KindChange } from './kindChanges';
import { cancelledWords, type Change } from './profile';
import type { DraftedAnswer } from './setup/setupStore';

export type SaveProblem =
  { kind: 'stale'; currentVersion: number | null } | { kind: 'error'; message: string } | null;

/**
 * What a save changes, in words, before anything is sent: the changes, what takes a person out of a release, what
 * happens to approvals made under the version in force, and the exact body.
 */
export function ReviewModal({
  opened,
  view,
  changes,
  body,
  saving,
  locked = null,
  drafted = [],
  kindChanges = [],
  problem,
  onCancel,
  onSave,
  onLoadTheirs,
}: {
  opened: boolean;
  view: SiteProfileView;
  changes: Change[];
  body: SiteProfile & { expectedVersion: number; kindChangesRead?: string[] };
  saving: boolean;
  /**
   * Why this reader cannot save (`saveLocked`): the review reads as an approver's, and its Save is locked with this
   * note beside it.
   */
  locked?: string | null;
  /**
   * The answers of this draft that Ask Shutter drafted from a person's words in Set up the site and nobody has changed
   * since: each is listed with its value, the quoted words and what it does, and the Save waits for the tick below them.
   */
  drafted?: DraftedAnswer[];
  /**
   * What the save does to the site's own active entries that read a receiver's kind (CONTRACTS 6.8, R19): each is listed,
   * and the Save waits for the tick below them. The tick is for the list as shown: a list that changes asks again.
   */
  kindChanges?: KindChange[];
  problem: SaveProblem;
  onCancel: () => void;
  onSave: () => void;
  onLoadTheirs: () => void;
}) {
  const next = view.version + 1;
  const tier3 = changes.filter((c) => c.tier3Automatic);
  const lessOversight = changes.filter((c) => c.lessOversight);
  const [acknowledged, setAcknowledged] = useState(false);
  // Clear on every opening: the dialog is unmounted when it closes
  const [read, setRead] = useState(false);
  const kindsKey = kindChanges.map((k) => `${k.entry}/${k.receiver}/${k.change}`).join('|');
  const [kindsReadFor, setKindsReadFor] = useState<string | null>(null);
  const kindsRead = kindsReadFor === kindsKey;
  const confirmOnly = changes.length === 0;
  const lockedId = useId();
  return (
    <ConfirmModal
      opened={opened}
      onClose={() => (saving ? undefined : onCancel())}
      title={
        confirmOnly ? `Confirm the answers as version ${next}` : `Save version ${next} of the site profile`
      }
      chip
      size="lg"
    >
      <Stack gap="sm">
        <Text size="md" fw={600}>
          {byEnv({
            live: 'This changes what Shutter does at this hospital from the next case.',
            trial: "In the trial, saving changes only this browser's copy, until you reload or leave.",
          })}
        </Text>
        {drafted.length ? (
          <Stack
            gap="xs"
            component="section"
            aria-labelledby={`${lockedId}-drafted`}
            className="review-drafted"
          >
            <Text size="sm" fw={600} id={`${lockedId}-drafted`}>
              Drafted by Ask Shutter ({drafted.length})
            </Text>
            <List size="sm" spacing={6} aria-labelledby={`${lockedId}-drafted`}>
              {drafted.map((d) => (
                <List.Item key={`${d.receiver}/${d.key}`}>
                  <Text size="sm" style={{ overflowWrap: 'anywhere' }}>
                    {d.receiver}, {d.label.toLowerCase()}: <b>{d.value}</b>. Read from the words &ldquo;
                    {d.quote}
                    &rdquo;. {d.consequence}
                  </Text>
                </List.Item>
              ))}
            </List>
            <Checkbox
              checked={read}
              onChange={(e) => setRead(e.currentTarget.checked)}
              label="I have read the answers Ask Shutter drafted."
            />
          </Stack>
        ) : null}
        {kindChanges.length ? (
          <Stack gap="xs" component="section" aria-labelledby={`${lockedId}-kinds`} className="review-kinds">
            <Text size="sm" fw={600} id={`${lockedId}-kinds`}>
              The site's own entries that read a receiver's kind ({kindChanges.length})
            </Text>
            <Text size="sm">
              These entries stop cases by the receiver's kind (receiver_category), so a kind changed here
              changes which cases they stop.
            </Text>
            <List size="sm" spacing={6} aria-labelledby={`${lockedId}-kinds`}>
              {kindChanges.map((k, i) => (
                <List.Item key={`${k.entry}/${k.receiver}/${i}`}>
                  <Text size="sm" style={{ overflowWrap: 'anywhere' }}>
                    {kindChangeWords(k)}.
                  </Text>
                </List.Item>
              ))}
            </List>
            <Checkbox
              checked={kindsRead}
              onChange={(e) => setKindsReadFor(e.currentTarget.checked ? kindsKey : null)}
              label="I have read what this save does to the site's own entries."
            />
          </Stack>
        ) : null}
        {confirmOnly ? (
          <Text size="sm">
            The answers stay as they are, and are recorded as answered by you: the shipped answers stop being
            the ones in force.
          </Text>
        ) : (
          <>
            <Text size="sm">What changes:</Text>
            <List size="sm" spacing={2}>
              {changes.map((c, i) => (
                <List.Item key={i}>
                  {c.text}
                  {c.lessOversight ? ' (less oversight: no person approves these releases)' : ''}
                </List.Item>
              ))}
            </List>
          </>
        )}
        {lessOversight.length ? (
          <Alert color="yellow" variant="light" title="Fewer releases wait for a person">
            {lessOversight.length === 1 ? 'This change takes' : 'These changes take'} a person's approval out
            of releases that needed one. They are still gated, rehearsed and verified, and a chain still stops
            at the first surprise.
          </Alert>
        ) : null}
        {tier3.length ? (
          <Checkbox
            checked={acknowledged}
            onChange={(e) => setAcknowledged(e.currentTarget.checked)}
            label={`I mean it: some releases at clinical-safety tier 3 (${tier3.map((c) => c.text.replace(/:.*/, '')).join('; ')}) will go with no person's approval`}
          />
        ) : null}
        <Alert color="blue" variant="light">
          <Stack gap="xs">
            {TRIAL ? null : <ApprovalsCancelled />}
            <Text size="sm">
              Open cases that have not reached their approval use it too. Approvals and incident plans made
              under version {view.version} are refused at release and come back to a person. Cases and
              incidents opened from now on use version {next}.
            </Text>
          </Stack>
        </Alert>
        <Accordion variant="contained" chevronPosition="left">
          <Accordion.Item value="body">
            <Accordion.Control aria-label="What is sent">
              <Text size="sm">What is sent</Text>
            </Accordion.Control>
            <Accordion.Panel>
              <JsonBlock value={body} label="the profile that is sent" />
            </Accordion.Panel>
          </Accordion.Item>
        </Accordion>
        {problem?.kind === 'stale' ? (
          <Alert color="red" variant="light" role="alert" title="Nothing was saved">
            <Stack gap="xs">
              <Text size="sm">
                Version {problem.currentVersion ?? 'a newer one'} was saved by someone else while you were
                editing. Your changes are kept: close this and review them against version{' '}
                {problem.currentVersion ?? 'the newer one'} before saving, or load their answers instead of
                yours.
              </Text>
              <Group gap="sm">
                <Button size="xs" variant="light" onClick={onLoadTheirs}>
                  Load their answers
                </Button>
                <Button size="xs" variant="default" onClick={onCancel}>
                  Keep editing
                </Button>
              </Group>
            </Stack>
          </Alert>
        ) : null}
        {problem?.kind === 'error' ? (
          <Alert color="red" variant="light" role="alert" title="Nothing was saved">
            {problem.message}
          </Alert>
        ) : null}
        {locked ? (
          <Group justify="flex-end">
            <LockedNote id={lockedId}>{locked}</LockedNote>
          </Group>
        ) : null}
        <Group justify="flex-end" gap="sm">
          <Button variant="default" onClick={onCancel} disabled={saving}>
            Cancel
          </Button>
          {locked ? (
            <LockedSaveButton
              label={confirmOnly ? `Confirm as version ${next}` : `Save version ${next}`}
              noteId={lockedId}
            />
          ) : (
            <Button
              loading={saving}
              disabled={
                (tier3.length > 0 && !acknowledged) ||
                (drafted.length > 0 && !read) ||
                (kindChanges.length > 0 && !kindsRead) ||
                problem?.kind === 'stale'
              }
              onClick={onSave}
            >
              {confirmOnly ? `Confirm as version ${next}` : `Save version ${next}`}
            </Button>
          )}
        </Group>
      </Stack>
    </ConfirmModal>
  );
}

/** How many approvals the save cancels now: read as the review opens, on the live system only, where a save cancels any. */
function ApprovalsCancelled() {
  const now = useUnusedApprovals(true);
  const [first, ...rest] = now.data
    ? cancelledWords(now.data)
    : [
        now.isError
          ? 'How many approvals this save cancels could not be read.'
          : 'Counting the approvals this save cancels…',
      ];
  return (
    <div role="status" data-testid="approvals-cancelled">
      <Text size="sm" fw={600}>
        {first}
      </Text>
      {rest.map((t) => (
        <Text size="sm" key={t}>
          {t}
        </Text>
      ))}
    </div>
  );
}
