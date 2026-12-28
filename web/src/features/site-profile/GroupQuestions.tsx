import { Anchor, Button, Group, SimpleGrid, Stack, Text } from '@mantine/core';
import { IconArrowDown, IconArrowUp, IconPlus, IconTrash } from '@tabler/icons-react';
import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { newIdempotencyKey } from '@/api/client';
import type { AppAckSettings, CauseRule, RefusalCauses, SiteProfile, SiteReceiver } from '@/api/types';
import { Section } from '@/components/Section';
import { AnswerGroup, Checkbox, NativeSelect, NumberInput, Switch, TextInput } from './controls';
import {
  CAUSE_LABELS,
  CENSUS_WINDOW,
  EXPIRING_HOURS,
  MAX_RULES,
  MODE_LABELS,
  NOTICE_LABELS,
  answersMode,
  answersRefused,
  joinNames,
  noticeEvents,
  parseNames,
} from './groupSettings';
import { ListInput } from './ListInput';
import { fieldId } from './profile';
import { Question, QuestionDetails } from './Question';

type Problem = { path: string; message: string } | null;
type SetDraft = (fn: (d: SiteProfile) => void) => void;

interface Answers {
  draft: SiteProfile;
  setDraft: SetDraft;
  problem: Problem;
}

/** The refusal shown at one control: the server's words, or this page's check of the same rules. */
const errorAt = (problem: Problem, id: string) =>
  problem && fieldId(problem.path) === id ? problem.message : undefined;

/** Whether a refusal belongs to a control under this id, so what holds it opens although its switch is off. */
const errorUnder = (problem: Problem, stem: string) => !!problem && fieldId(problem.path).startsWith(stem);

const nameOf = (r: SiteReceiver, i: number) => r.name || `receiver ${i + 1}`;

/** Puts a text under a key, or takes the key away when the text is empty: the server refuses an empty one. */
function put<T extends object>(o: T, key: keyof T, value: string) {
  if (value) o[key] = value as T[keyof T];
  else delete o[key];
}

/**
 * Questions 17 to 20: the settings behind the Incidents page's groups (CONTRACTS 21.2), all off until the site turns one on.
 * A receiver's settings are changed key by key, so what the page doesn't know, and every other receiver, is sent back as read.
 */
export function GroupQuestions(answers: Answers) {
  return (
    <Section
      id="site-groups"
      title="Groups"
      wideNote
      note="Failures that share a problem, on one card of the Incidents page. Off until you turn it on, and nothing goes to a receiver."
    >
      <Causes {...answers} />
      <LaterAnswers {...answers} />
      <Census {...answers} />
      <Notices {...answers} />
    </Section>
  );
}

function Causes({ draft, setDraft, problem }: Answers) {
  return (
    <>
      <Question n={17} text="Should a receiver's refusals with the same cause share one card?" acts />
      {draft.receivers.map((r, i) => (
        <ReceiverCauses
          key={i}
          r={r}
          i={i}
          problem={problem}
          update={(fn) =>
            setDraft((d) => {
              const causes = { ...(d.receivers[i].refusal_causes ?? {}) };
              fn(causes);
              d.receivers[i].refusal_causes = causes;
            })
          }
        />
      ))}
      <QuestionDetails
        keys={draft.receivers.map((r, i) => [
          `receivers[${i}].refusal_causes`,
          r.refusal_causes,
          'each refusal stays a case of its own',
        ])}
        more="A cause is told by the receiver's code, by the words its refusal starts with, or by both, and then both must fit. They are compared with the answer's own fields. The first cause that fits is used, so put the narrow ones first; a refusal none fits goes on one card with the others like it. The card says whom to call and, for a patient the receiver does not have, what was seen of the patient's registration. Each case stays a case. Where a receiver refuses on a connection of its own, Shutter reads the codes only once question 18 is measured or waited for. Collect the causes and save them once: a save cancels approvals given and not used yet."
      />
    </>
  );
}

function ReceiverCauses({
  r,
  i,
  problem,
  update,
}: {
  r: SiteReceiver;
  i: number;
  problem: Problem;
  update: (fn: (c: RefusalCauses) => void) => void;
}) {
  const stem = `site-receivers-${i}-refusal_causes`;
  const name = nameOf(r, i);
  const on = r.refusal_causes?.enabled === true;
  const rules = r.refusal_causes?.rules ?? [];
  const move = (from: number, to: number) =>
    update((c) => {
      const [rule] = c.rules!.splice(from, 1);
      c.rules!.splice(to, 0, rule);
    });
  return (
    <>
      <Switch
        id={`${stem}-enabled`}
        label={`Group ${name}'s refusals by cause`}
        checked={on}
        onChange={(e) => {
          const v = e.currentTarget.checked;
          update((c) => {
            c.enabled = v;
          });
        }}
        error={errorAt(problem, `${stem}-enabled`)}
      />
      {on || errorUnder(problem, `${stem}-rules`) || errorUnder(problem, `${stem}-adt_items`) ? (
        <Stack gap="sm">
          {rules.length === 0 ? (
            <Text size="sm">
              No cause is named yet, so all its refusals share a card, which lists the codes that came. Name a
              cause for each code you know.
            </Text>
          ) : null}
          {rules.map((rule, j) => (
            <Cause
              key={rule.id}
              rule={rule}
              n={j + 1}
              of={rules.length}
              receiver={name}
              stem={`${stem}-rules-${j}`}
              problem={problem}
              update={(fn) => update((c) => fn(c.rules![j]))}
              move={(by) => move(j, j + by)}
              remove={() =>
                update((c) => {
                  c.rules!.splice(j, 1);
                })
              }
            />
          ))}
          <Group>
            <Button
              variant="light"
              size="xs"
              leftSection={<IconPlus size={14} />}
              disabled={rules.length >= MAX_RULES}
              onClick={() =>
                update((c) => {
                  // The id joins a cause to its open group: made once and never used again, so a cause added after one was
                  // removed starts a group of its own
                  c.rules = [
                    ...(c.rules ?? []),
                    { id: `cause-${newIdempotencyKey().slice(0, 8)}`, cause: 'other' },
                  ];
                })
              }
            >
              Add a cause for {name}
            </Button>
          </Group>
          <ListInput
            id={`${stem}-adt_items`}
            label={`Items that send ADT to ${name}`}
            description="Names, separated by commas, where Shutter looks for the registration of a patient the receiver lacks. None: the item its messages go through."
            value={r.refusal_causes?.adt_items ?? []}
            parse={parseNames}
            onList={(list) =>
              update((c) => {
                if (list.length) c.adt_items = list;
                else delete c.adt_items;
              })
            }
            error={errorAt(problem, `${stem}-adt_items`)}
          />
        </Stack>
      ) : null}
    </>
  );
}

/** One cause: what it is, what tells it, what the card then says and whom it names. */
function Cause({
  rule,
  n,
  of,
  receiver,
  stem,
  problem,
  update,
  move,
  remove,
}: {
  rule: CauseRule;
  n: number;
  of: number;
  receiver: string;
  stem: string;
  problem: Problem;
  update: (fn: (rule: CauseRule) => void) => void;
  move: (by: 1 | -1) => void;
  remove: () => void;
}) {
  const text = (key: 'label' | 'code' | 'phrase' | 'call', label: string, description?: string) => (
    <TextInput
      id={`${stem}-${key}`}
      label={label}
      description={description}
      value={rule[key] ?? ''}
      onChange={(e) => {
        const v = e.currentTarget.value;
        update((x) => put(x, key, v));
      }}
      error={errorAt(problem, `${stem}-${key}`)}
    />
  );
  const act = (label: string, icon: ReactNode, onClick: () => void, color?: string) => (
    <Button
      variant="subtle"
      size="xs"
      color={color}
      leftSection={icon}
      onClick={onClick}
      aria-label={`${label}: cause ${n} of ${receiver}`}
    >
      {label}
    </Button>
  );
  return (
    <AnswerGroup legend={`${receiver}, cause ${n}: ${rule.label || 'not named yet'}`}>
      <Stack gap="sm">
        <SimpleGrid cols={{ base: 1, sm: 2 }} spacing="sm">
          {text('label', 'Words on the card', "Such as: Test code not in the lab's table")}
          <NativeSelect
            id={`${stem}-cause`}
            label="What it is"
            description="Some have more to say on the card, such as a patient's registration"
            value={rule.cause}
            data={Object.entries(CAUSE_LABELS).map(([value, label]) => ({ value, label }))}
            onChange={(e) => {
              const v = e.currentTarget.value;
              update((x) => {
                x.cause = v;
              });
            }}
            error={errorAt(problem, `${stem}-cause`)}
          />
          {text('code', "The receiver's code", 'As its answer has it, such as 103')}
          {text(
            'phrase',
            'Words the refusal starts with',
            '6 to 200 characters. With a code too, both must fit',
          )}
        </SimpleGrid>
        {text('call', 'Who to call')}
        <Group gap="xs">
          {n > 1 ? act('Move up', <IconArrowUp size={14} />, () => move(-1)) : null}
          {n < of ? act('Move down', <IconArrowDown size={14} />, () => move(1)) : null}
          {act('Remove', <IconTrash size={14} />, remove, 'red')}
        </Group>
      </Stack>
    </AnswerGroup>
  );
}

function LaterAnswers({ draft, setDraft, problem }: Answers) {
  const receivers = draft.receivers.map((r, i) => ({ r, i, refused: answersRefused(r) }));
  // One that has the setting on is always shown, so it can be turned off
  const offered = receivers.filter(({ r, refused }) => !refused || answersMode(r) !== 'off');
  const without = (why: 'connection' | 'watch') =>
    receivers.filter((x) => x.refused === why && !offered.includes(x)).map(({ r, i }) => nameOf(r, i));
  const connection = without('connection');
  const watch = without('watch');
  return (
    <>
      <Question n={18} text="Does a receiver's application answer later, on a connection of its own?" acts />
      {offered.map(({ r, i }) => (
        <ReceiverAnswers
          key={i}
          r={r}
          i={i}
          problem={problem}
          update={(fn) =>
            setDraft((d) => {
              const a = { ...(d.receivers[i].app_ack ?? {}) };
              fn(a);
              d.receivers[i].app_ack = a;
            })
          }
        />
      ))}
      {connection.length ? (
        <Text size="sm">
          Not asked for {joinNames(connection)}: the connection itself brings the application&apos;s answer.
        </Text>
      ) : null}
      {watch.length ? (
        <Text size="sm">
          Not offered for {joinNames(watch)}: no watch block says which item the messages go through.
        </Text>
      ) : null}
      <QuestionDetails
        keys={draft.receivers.map((r, i) => [`receivers[${i}].app_ack`, r.app_ack, 'off'])}
        more="Measure first. The Incidents page then shows for seven days how many messages were answered and how long it took, and suggests a time. Shutter waits only for the types named here, since many receivers answer some types and never others. When you turn waiting on, what was measured in the last eight days is judged too. Where several receivers answer on one feed, each needs at least Measure: the answers of one that is off fit no message, and with too many of those nothing is judged. A receiver that only takes delivery of a message, and never answers from its application, stays unseen: Shutter can't tell whether it filed it."
      />
    </>
  );
}

function ReceiverAnswers({
  r,
  i,
  problem,
  update,
}: {
  r: SiteReceiver;
  i: number;
  problem: Problem;
  update: (fn: (a: AppAckSettings) => void) => void;
}) {
  const stem = `site-receivers-${i}-app_ack`;
  const name = nameOf(r, i);
  const mode = answersMode(r);
  const a = r.app_ack ?? {};
  const shown = (key: string, needed: boolean) => needed || !!errorAt(problem, `${stem}-${key}`);
  return (
    <>
      <NativeSelect
        id={`${stem}-mode`}
        label={`The answers of ${name}'s application`}
        value={mode}
        data={Object.entries(MODE_LABELS).map(([value, label]) => ({ value, label }))}
        onChange={(e) => {
          const v = e.currentTarget.value;
          update((x) => {
            x.mode = v;
          });
        }}
        error={errorAt(problem, `${stem}-mode`)}
      />
      {shown('feed', mode !== 'off') ? (
        <TextInput
          id={`${stem}-feed`}
          label={`Item ${name}'s answers come in by`}
          description="Its name in the production"
          value={a.feed ?? ''}
          onChange={(e) => {
            const v = e.currentTarget.value;
            update((x) => put(x, 'feed', v));
          }}
          error={errorAt(problem, `${stem}-feed`)}
        />
      ) : null}
      {shown('types', mode === 'on') || shown('limit_minutes', mode === 'on') ? (
        <SimpleGrid cols={{ base: 1, sm: 2 }} spacing="sm">
          <ListInput
            id={`${stem}-types`}
            label={`Message types ${name} answers`}
            description="Such as ORM^O01, separated by commas"
            value={a.types ?? []}
            onList={(list) =>
              update((x) => {
                if (list.length) x.types = list;
                else delete x.types;
              })
            }
            error={errorAt(problem, `${stem}-types`)}
          />
          <NumberInput
            id={`${stem}-limit_minutes`}
            label={`Minutes ${name} has to answer`}
            description="5 to 10,080. The Incidents page suggests one"
            allowDecimal={false}
            clampBehavior="none"
            value={a.limit_minutes ?? ''}
            onChange={(v) =>
              update((x) => {
                if (v === '') delete x.limit_minutes;
                else x.limit_minutes = Number(v);
              })
            }
            error={errorAt(problem, `${stem}-limit_minutes`)}
          />
        </SimpleGrid>
      ) : null}
    </>
  );
}

function Census({ draft, setDraft, problem }: Answers) {
  const c = draft.failure_census;
  const on = c?.enabled === true;
  const set = (fn: (x: NonNullable<SiteProfile['failure_census']>) => void) =>
    setDraft((d) => {
      d.failure_census = { ...(d.failure_census ?? {}) };
      fn(d.failure_census);
    });
  const shown =
    on ||
    errorUnder(problem, 'site-failure_census-schedule') ||
    errorUnder(problem, 'site-failure_census-routers');
  return (
    <>
      <Question n={19} text="Should Shutter count the failures that have no case?" acts />
      <Switch
        id="site-failure_census-enabled"
        label="Count failures with no case"
        description={
          <>
            A person can then run the count on the page{' '}
            <Anchor component={Link} to="/coverage" fz="inherit" underline="always">
              Source failure coverage
            </Anchor>
          </>
        }
        checked={on}
        onChange={(e) => {
          const v = e.currentTarget.checked;
          set((x) => {
            x.enabled = v;
          });
        }}
        error={errorAt(problem, 'site-failure_census-enabled')}
      />
      {shown ? (
        <>
          <NumberInput
            id="site-failure_census-schedule_hours"
            label="Hours between automatic runs"
            description={`0: only when a person runs it. At most ${Math.min(24, c?.max_window_hours ?? CENSUS_WINDOW)}`}
            allowDecimal={false}
            clampBehavior="none"
            maw={320}
            value={c?.schedule_hours ?? 0}
            onChange={(v) =>
              set((x) => {
                if (v === '') delete x.schedule_hours;
                else x.schedule_hours = Number(v);
              })
            }
            error={errorAt(problem, 'site-failure_census-schedule_hours')}
          />
          <Switch
            id="site-failure_census-routers"
            label="Count what a router refuses too"
            description="A message a router finds not valid reaches no receiver, so no delivery fails"
            checked={c?.routers === true}
            onChange={(e) => {
              const v = e.currentTarget.checked;
              set((x) => {
                x.routers = v;
              });
            }}
            error={errorAt(problem, 'site-failure_census-routers')}
          />
        </>
      ) : null}
      <QuestionDetails
        keys={[
          ['failure_census.enabled', c?.enabled, 'false'],
          ['failure_census.schedule_hours', c?.schedule_hours, '0'],
          ['failure_census.routers', c?.routers, 'false'],
        ]}
        more="The count compares the failures the engine shows with Shutter's cases. Run by itself, it puts what has no case on one card for each receiver, with the header ids to look up: nobody has been told of those by Shutter. It opens no case and sends nothing. After a stop it catches up, at most seven days back."
      />
    </>
  );
}

function Notices({ draft, setDraft, problem }: Answers) {
  const n = draft.notices;
  const on = n?.enabled === true;
  const events = noticeEvents(draft);
  const set = (fn: (x: NonNullable<SiteProfile['notices']>) => void) =>
    setDraft((d) => {
      d.notices = { ...(d.notices ?? {}) };
      fn(d.notices);
    });
  const shown =
    on || errorUnder(problem, 'site-notices-events') || errorUnder(problem, 'site-notices-approval');
  return (
    <>
      <Question n={20} text="Should your own alert process be told when something needs a person?" acts />
      <Switch
        id="site-notices-enabled"
        label="Send notices to the site's alert process"
        description="Case ids, counts and times: never a patient's identifier, nor what a message or a receiver said"
        checked={on}
        onChange={(e) => {
          const v = e.currentTarget.checked;
          set((x) => {
            x.enabled = v;
          });
        }}
        error={errorAt(problem, 'site-notices-enabled')}
      />
      {shown ? (
        <>
          <Checkbox.Group
            id="site-notices-events"
            label="Notices are about"
            value={events}
            onChange={(v) =>
              set((x) => {
                x.events = Object.keys(NOTICE_LABELS).filter((e) => v.includes(e));
              })
            }
            error={errorAt(problem, 'site-notices-events')}
          >
            <SimpleGrid cols={{ base: 1, sm: 2 }} spacing={6} mt={4}>
              {Object.entries(NOTICE_LABELS).map(([e, label]) => (
                <Checkbox key={e} value={e} label={label} />
              ))}
            </SimpleGrid>
          </Checkbox.Group>
          {events.length === 0 ? (
            <Text size="sm">Nothing is ticked, so nobody is told of anything.</Text>
          ) : (
            <Text size="sm">
              Once this is saved, plan and apply each namespace again under{' '}
              <Anchor component={Link} to="/settings/namespaces" fz="inherit" underline="always">
                Watched namespaces
              </Anchor>
              . That adds the item that raises them, Shutter Notices; without it they go by email.
            </Text>
          )}
          <NumberInput
            id="site-notices-approval_expiring_hours"
            label="Hours before an approval expires"
            description="1 to 168"
            allowDecimal={false}
            clampBehavior="none"
            maw={320}
            value={n?.approval_expiring_hours ?? EXPIRING_HOURS}
            onChange={(v) =>
              set((x) => {
                if (v === '') delete x.approval_expiring_hours;
                else x.approval_expiring_hours = Number(v);
              })
            }
            error={errorAt(problem, 'site-notices-approval_expiring_hours')}
          />
        </>
      ) : null}
      <QuestionDetails
        keys={[
          ['notices.enabled', n?.enabled, 'false'],
          ['notices.events', n?.events, 'all six'],
          ['notices.approval_expiring_hours', n?.approval_expiring_hours, String(EXPIRING_HOURS)],
        ]}
        more="A notice is raised as an alert of the production Shutter watches, so it reaches the people today's alerts reach. Where nothing there raises it or passes it on, it goes by email to the receiver's addresses. At most one for each receiver and subject in ten minutes; a card that is still open and has grown is told again after a day. In shadow mode none goes, unless notifications.shadow_delivery says enabled. An approval that waits less than twice the hours above is told of halfway. Reminders stay as they are: with both on, one approval can bring two messages."
      />
    </>
  );
}
