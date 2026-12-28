import { useState } from 'react';
import type { ReceiverCategory, SiteEntryDetail } from '@/api/types';
import { CATEGORY_TEXT } from '@/lib/categories';
import type { Action } from './api';

/**
 * What changed at the site's receivers while an entry was suspended (CONTRACTS 21.11), as the core compares the site
 * profile in force at the suspension with today's: nobody was asked to read it when it was saved, so whoever proposes
 * that the entry applies again, and whoever approves it, reads it first. This page only shows the core's list and
 * sends the names of the receivers read; the core refuses a list that is not today's.
 */
export interface ResumeChange {
  /** The receiver's name, or empty in the one item that says what changed can't be told. */
  receiver: string;
  /** Its kind at the suspension; empty for a receiver added since. */
  from: string;
  /** Its kind now; empty for a receiver removed since. */
  to: string;
  /** What that does to the entry's pattern. */
  change: 'leaves' | 'enters' | 'none';
}

/** Whether the list is the one item that says what changed can't be told. */
export const cannotTell = (changes: readonly ResumeChange[]) => changes.some((c) => c.receiver === '');

const kindWords = (kind: string) => CATEGORY_TEXT[kind as ReceiverCategory]?.label ?? kind;

const EFFECT_WORDS: Record<ResumeChange['change'], string> = {
  leaves: "It leaves this entry's pattern: its cases are no longer stopped.",
  enters: "It comes into this entry's pattern: its cases are stopped too.",
  none: 'It changes nothing for this entry.',
};

/** One receiver's change in words: its old kind, its new one, and what that does to the entry. */
export function resumeChangeWords(c: ResumeChange): string {
  const what = !c.from
    ? `added since, as ${kindWords(c.to)}`
    : !c.to
      ? `removed since, was ${kindWords(c.from)}`
      : `was ${kindWords(c.from)}, is now ${kindWords(c.to)}`;
  return `${c.receiver}: ${what}. ${EFFECT_WORDS[c.change]}`;
}

/**
 * What a person reads before `action` is proposed or approved, and their tick. The tick stands for the list it was put
 * on: when the list changes, there is none. `names` is what is sent with it, and only when there was something to read.
 */
export function useResumeRead(entry: SiteEntryDetail, action: Action) {
  const [readFor, setReadFor] = useState<string | null>(null);
  const listed = (entry as SiteEntryDetail & { resumeChanges?: ResumeChange[] }).resumeChanges;
  const changes = action === 'resume' ? (listed ?? []) : [];
  const key = JSON.stringify(changes);
  const ticked = readFor === key;
  return {
    changes,
    ticked,
    tick: (on: boolean) => setReadFor(on ? key : null),
    /** Nothing is left to read. */
    done: changes.length === 0 || ticked,
    names: changes.length ? { resumeChangesRead: changes.map((c) => c.receiver) } : {},
  };
}
