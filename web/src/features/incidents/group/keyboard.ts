/** The groups' heading, where the keyboard goes when a card has left the page. */
export const GROUPS_TITLE_ID = 'groups-title';

/** Where the keyboard was: the message's row and the card that held the button, then the heading and the page. */
export function placesOf(button: HTMLElement): HTMLElement[] {
  const places = [
    button.closest<HTMLElement>('li'),
    button.closest<HTMLElement>('section'),
    document.getElementById(GROUPS_TITLE_ID),
    document.querySelector<HTMLElement>('main'),
  ];
  return places.filter((e) => e !== null);
}

/**
 * Gives the keyboard the first of these still on the page. An act takes its own button away, and a dialog can only give the
 * keyboard back to a button that is there, so a person going down the messages would start from the top after each. Nothing
 * moves while the keyboard is on something, or while another dialog is there to take it.
 */
export function giveBack(places: HTMLElement[]) {
  const on = document.activeElement;
  if ((on && on !== document.body) || document.querySelector('[role="dialog"]')) return;
  places.find((e) => e.isConnected)?.focus({ preventScroll: true });
}
