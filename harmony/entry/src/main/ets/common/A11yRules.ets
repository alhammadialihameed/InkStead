// SPDX-License-Identifier: GPL-3.0-or-later

// The rules behind the screen reader's page description and announcements (UI-20), without kits,
// so the unit tests run them. Accessibility.ets says them; design/accessibility.md has the rules.

/** Lines become sentences; very long text is cut at a word, so the page doesn't read on for minutes. */
export function spokenText(text: string, limit: number = 600): string {
  let joined = text.split('\n').map((l: string) => l.trim()).filter((l: string) => l.length > 0).join('. ');
  if (joined.length > limit) {
    const cut = joined.substring(0, limit);
    const space = cut.lastIndexOf(' ');
    joined = (space > 0 ? cut.substring(0, space) : cut) + '…';
  }
  return joined;
}

/** "Saved" at most this often: autosave runs after every pause. */
export const SAVED_INTERVAL_MS: number = 60000;

export function announcesSaved(lastMs: number | undefined, nowMs: number): boolean {
  return lastMs === undefined || nowMs - lastMs >= SAVED_INTERVAL_MS;
}

/**
 * What the sync status says out loud, given the last one said; kinds are statusKind's
 * ('upToDate', 'syncing', 'offline', 'attention', 'local'). Only trouble and its end are news:
 * the Syncing that every edit starts is not. Returns 'upToDate', 'offline', 'attention' or ''.
 */
export function syncNews(lastSpoken: string | undefined, now: string): string {
  const troubled = lastSpoken === 'offline' || lastSpoken === 'attention';
  switch (now) {
    case 'upToDate':
      return troubled ? 'upToDate' : '';
    case 'offline':
    case 'attention':
      return lastSpoken === now ? '' : now;
    default:
      return '';
  }
}
