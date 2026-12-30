import type { Health } from '@/api/types';
import { failureCadence } from './hospital';

/**
 * The live sign-in page's line on what stands behind it, under its heading, or null where it says nothing. The page is
 * never the trial's, so "Live" is always true of it; each further claim waits for the signal that makes it true:
 *
 * - a hospital's own install (`demo` false or not said) gets no line: its sign-in page is for its own staff;
 * - a demo install says only that it is a real IRIS for Health instance, which every Shutter instance is;
 * - an instance whose health answer says its live hospital is on (`live.enabled`, the banner's signal too) adds the
 *   made-up patients and the player's cadence (`live.every_minutes`). Whether it has AI Hub, the answer doesn't say.
 */
export function instanceLine(health: Health | undefined): string | null {
  if (health?.demo !== true) return null;
  if (health.live?.enabled !== true) return 'Live on a real IRIS for Health instance.';
  return `Live on a real IRIS for Health instance: an Interoperability production with made-up patients, ${failureCadence(health.live.every_minutes)}.`;
}
