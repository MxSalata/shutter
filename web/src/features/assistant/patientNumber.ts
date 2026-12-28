import { isApiError } from '@/lib/errors';

/**
 * What the server says of a question a person typed that may hold a patient's number (CONTRACTS 21.10): the sentence of
 * its 409 `patient_number_seen`, which never repeats the number, or "" for any other answer. Nothing was sent to a
 * model, stored or charged, and the person decides: change the question, or send it as it is.
 */
export const patientNumberWarning = (error: unknown): string =>
  isApiError(error) && error.code === 'patient_number_seen'
    ? error.detail || "Your question may hold a patient's number."
    : '';

/** The same question as the person's answer to that: send it as it is. */
export const asTyped = <T extends object>(ask: T): T & { sendAsTyped: true } => ({
  ...ask,
  sendAsTyped: true,
});

/** The line by the box for a question of one's own: what the check does, and what it can't see. */
export const PATIENT_NUMBER_NOTE =
  "Don't type a patient's details: Shutter asks you first when it sees what may be a patient's number, but it can't see a name, a date of birth or a number of a shape it doesn't know.";
