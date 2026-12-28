import { http, HttpResponse } from 'msw';
import type {
  AnswersView,
  GroupMessage,
  GroupPart,
  MessageGroup,
  MessageGroupDetail,
} from '@/features/incidents/group/types';

/**
 * The group routes (CONTRACTS 21.4 and 21.6) for the tests, answered in the server's order: the caller, the group, its state,
 * the act, the version, the words. The trial never fills them: groups and answers are read off a live engine, so its routes
 * answer 501 `not_in_trial`, and its pages look as they do on a server with no such routes.
 */
const BASE = '/api/shutter';
const PAGE_SIZE = 100;
/** The cases one `close_cases` asks to close. */
const CASES_A_CALL = 200;
const MAX_BODY = 8192;

export interface GroupsMock {
  parts: GroupPart[];
  groups: MessageGroup[];
  /** Each group's messages by its id; a group that lists none here shows none. */
  members?: Record<string, GroupMessage[]>;
  events?: Record<string, MessageGroupDetail['events']>;
  answers?: AnswersView;
  /** Cases a person or the workflow still holds (waiting for an approval, moving): no act closes them. */
  heldCases?: string[];
  /** Cases asked to close: the workflow closes them a moment later, and their messages settle with them. */
  askedCases?: string[];
}

let state: GroupsMock | null = null;

/** For tests: the groups of a live system; null puts the trial's 501 back. */
export function mockGroups(next: GroupsMock | null) {
  state = next ? structuredClone(next) : null;
}

/**
 * For tests: the group moved on under the reader (another message, another person), so its version is one later; with
 * `message`, what became of the one it names by its header.
 */
export function moveGroupOn(
  id: string,
  changes: Partial<MessageGroup> = {},
  message?: Partial<GroupMessage> & { headerId: string },
) {
  const g = state?.groups.find((x) => x.id === id);
  if (g) Object.assign(g, changes, { version: g.version + 1 });
  const m = message && state?.members?.[id]?.find((x) => x.headerId === message.headerId);
  if (m) Object.assign(m, message);
}

const refuse = (status: number, code: string, detail: string, more: object = {}) =>
  HttpResponse.json({ error: code, detail, ...more }, { status });

const notInTrial = (what: string) => refuse(501, 'not_in_trial', `${what} from a live engine, not the trial`);

const stamp = () => new Date().toISOString().replace(/\.\d+Z$/, 'Z');

export function groupHandlers({
  csrf,
  guard,
  signedIn,
  who,
}: {
  csrf: (request: Request) => Response | null;
  guard: (need: 'approver') => Response | null;
  signedIn: () => Response | null;
  who: () => string;
}) {
  const membersOf = (id: string) => state?.members?.[id] ?? [];
  const note = (id: string, kind: string, detail: string) => {
    if (!state) return;
    state.events = { ...(state.events ?? {}) };
    state.events[id] = [...(state.events[id] ?? []), { at: stamp(), kind, detail, by: who() }];
  };
  return [
    http.get(`${BASE}/groups`, ({ request }) => {
      if (!state) return notInTrial('Groups are made');
      const denied = signedIn();
      if (denied) return denied;
      const all = new URL(request.url).searchParams.get('state') === 'all';
      return HttpResponse.json({
        items: state.groups.filter((g) => all || g.state === 'open'),
        parts: state.parts,
      });
    }),
    http.get(`${BASE}/groups/:id`, ({ request, params }) => {
      if (!state) return notInTrial('Groups are made');
      const denied = signedIn();
      if (denied) return denied;
      const g = state.groups.find((x) => x.id === String(params.id));
      if (!g) return refuse(404, 'not_found', `No group ${String(params.id)}`);
      const page = Number(new URL(request.url).searchParams.get('page') ?? 1);
      const items = [...membersOf(g.id)].sort(
        (a, b) => Number(b.state === 'open') - Number(a.state === 'open'),
      );
      return HttpResponse.json({
        ...g,
        members: {
          page,
          pageSize: PAGE_SIZE,
          total: g.listed,
          items: items.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE),
        },
        events: state.events?.[g.id] ?? [],
      });
    }),
    http.post(`${BASE}/groups/:id/acts`, async ({ request, params }) => {
      if (!state) return notInTrial('Groups are made');
      const denied = csrf(request) ?? guard('approver');
      if (denied) return denied;
      const text = await request.text();
      if (text.length > MAX_BODY) return refuse(413, 'too_large', 'The body is longer than 8192 characters');
      const body = JSON.parse(text) as Record<string, unknown>;
      const g = state.groups.find((x) => x.id === String(params.id));
      if (!g) return refuse(404, 'not_found', `No group ${String(params.id)}`);
      if (g.state !== 'open') return refuse(409, 'wrong_state', `Group ${g.id} is closed`);
      const members = membersOf(g.id);
      const known = [...g.acts, ...members.flatMap((m) => m.acts)];
      if (!known.includes(String(body.act)))
        return refuse(400, 'bad_request', `act must be one of ${JSON.stringify(g.acts)}`);
      if (typeof body.version !== 'number')
        return refuse(400, 'bad_request', 'version is needed: the version of the group you read');
      if (body.version !== g.version)
        return refuse(409, 'version_changed', 'The group has moved on: read it again', {
          currentVersion: g.version,
        });
      const words = String((body.act === 'handled_by_hand' ? body.note : body.reason) ?? '').trim();
      if (!words || words.length > 1000)
        return refuse(400, 'bad_request', 'A reason or a note of 1 to 1000 characters is needed');
      if (body.act === 'close') {
        Object.assign(g, { state: 'closed', closedBy: who(), closedAt: stamp(), reason: words, acts: [] });
        g.version += 1;
        note(g.id, 'closed', words);
        return HttpResponse.json(g);
      }
      if (body.act === 'close_cases') {
        // The cases of the messages that are open or were typed in, less those asked before; nothing is written about a message
        const linked = members
          .filter((m) => m.caseId && ['open', 'handled_by_hand'].includes(m.state))
          .map((m) => m.caseId!)
          .filter((id) => !state!.askedCases?.includes(id));
        const asked = linked.filter((id) => !state!.heldCases?.includes(id)).slice(0, CASES_A_CALL);
        const left = linked.length - asked.length;
        state.askedCases = [...(state.askedCases ?? []), ...asked];
        const cases = `${asked.length} case${asked.length === 1 ? '' : 's'}`;
        if (asked.length) note(g.id, 'close_cases', `${cases} asked to close, ${left} left: ${words}`);
        return HttpResponse.json({ ...g, closing: { asked: asked.length, left } });
      }
      const m = members.find((x) => x.namespace === body.namespace && x.headerId === body.headerId);
      if (!m) return refuse(400, 'bad_request', 'namespace and headerId must name a message of this group');
      if (m.state === 'handled_by_hand') {
        const [day, time] = (m.stateAt ?? stamp()).split('T');
        const when = `${day} at ${time.slice(0, 5)} UTC`;
        return refuse(409, 'wrong_state', `Already recorded by ${m.by} on ${when}`);
      }
      if (m.state !== 'open') {
        const ended = `This message has ended in the group already: ${m.state.replace(/_/g, ' ')}`;
        return refuse(409, 'wrong_state', ended);
      }
      Object.assign(m, { state: 'handled_by_hand', by: who(), stateAt: stamp(), acts: [] });
      g.openCount -= 1;
      g.version += 1;
      const control = m.controlId ? `, control id ${m.controlId}` : '';
      note(g.id, 'handled_by_hand', `header ${m.headerId}${control}: ${words}`);
      // The record stands; a case that waits for an approval stays open, and the answer says so
      const held = m.caseId && state.heldCases?.includes(m.caseId);
      return HttpResponse.json({
        ...g,
        notDone: held
          ? [
              `Case ${m.caseId} is not closed: it is waiting for an approval, so its plan has to be decided first.`,
            ]
          : [],
      });
    }),
    http.get(`${BASE}/answers`, () => {
      if (!state) return notInTrial('Answers are read');
      return signedIn() ?? HttpResponse.json(state.answers ?? { receivers: [] });
    }),
  ];
}
