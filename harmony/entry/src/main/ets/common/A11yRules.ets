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

/**
 * The tool is said when it changes (UI-20 item 11), also from a pen's button or a shortcut, but not
 * when the editor opens: `previous` is undefined until the editor has opened.
 */
export function announcesTool(previous: string | undefined, next: string): boolean {
  return previous !== undefined && previous !== next;
}

/** "New content from …" at most this often while a page is on screen (UI-20, live changes). */
export const REMOTE_INTERVAL_MS: number = 30000;

export function announcesRemote(lastMs: number | undefined, nowMs: number): boolean {
  return lastMs === undefined || nowMs - lastMs >= REMOTE_INTERVAL_MS;
}

/**
 * Toolbar buttons stop growing at this font scale (UI-21 item 3); past it a long press shows the
 * button's name large, as a tooltip.
 */
export const TOOLBAR_MAX_FONT_SCALE: number = 1.5;

export function showsLargeToolbarLabel(fontScale: number): boolean {
  return fontScale > TOOLBAR_MAX_FONT_SCALE;
}

const NAMED_COLORS: [number, string][] = [
  [0x1A1A1A, 'a11y_color_black'], [0x6B6B6B, 'a11y_color_gray'], [0x1F5FBF, 'a11y_color_blue'],
  [0x3FA7E0, 'a11y_color_light_blue'], [0xD62828, 'a11y_color_red'], [0xE0559B, 'a11y_color_pink'],
  [0x2A9D4B, 'a11y_color_green'], [0x7A8B2E, 'a11y_color_olive'], [0xF07F1A, 'a11y_color_orange'],
  [0x8A5A2B, 'a11y_color_brown'], [0x7B3FB8, 'a11y_color_purple'], [0xFFFFFF, 'a11y_color_white'],
  [0xFFE14D, 'a11y_color_yellow'], [0x9BE67A, 'a11y_color_light_green'], [0xFF9CCB, 'a11y_color_light_pink'],
  [0x8CCBFF, 'a11y_color_light_blue']
];

function colorDistance(a: number, b: number): number {
  const dr = ((a >> 16) & 0xFF) - ((b >> 16) & 0xFF);
  const dg = ((a >> 8) & 0xFF) - ((b >> 8) & 0xFF);
  const db = (a & 0xFF) - (b & 0xFF);
  // Weighted for the eye: green counts most, blue least.
  return 2 * dr * dr + 4 * dg * dg + 3 * db * db;
}

/**
 * The string resource name for a pen color (UI-20 item 12): a palette color's own name, any other
 * color the closest one. `hex` is #RRGGBB or #RRGGBBAA.
 */
export function colorNameKey(hex: string): string {
  const rgb = parseInt(hex.replace('#', '').substring(0, 6), 16);
  if (Number.isNaN(rgb)) {
    return 'a11y_color_black';
  }
  let best = NAMED_COLORS[0];
  for (const entry of NAMED_COLORS) {
    if (colorDistance(entry[0], rgb) < colorDistance(best[0], rgb)) {
      best = entry;
    }
  }
  return best[1];
}

/** A text box or an image on an ink page as its own element (UI-20 item 8). */
export interface PageObjectText {
  isImage: boolean;
  text: string;
}

/**
 * Text boxes read their text, images their alt text; other objects stay part of the page and an
 * empty text box is left out.
 */
export function pageObjectText(kind: string, md: string | undefined, alt: string | undefined): PageObjectText | undefined {
  if (kind === 'text') {
    const text = spokenText((md ?? '').replace(/[*_`]|^#+\s*|^>\s*/gm, ''));
    return text.length === 0 ? undefined : { isImage: false, text: text };
  }
  if (kind === 'image' || kind === 'sticker') {
    return { isImage: true, text: (alt ?? '').trim() };
  }
  return undefined;
}

export interface A11yRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

/**
 * A screen reader element over `r` that a finger can reach: at least `min` vp wide and tall around the same middle
 * (48 vp, the HDS and Material touch target; 44 pt on the iPad).
 */
export function reachable(r: A11yRect, min: number): A11yRect {
  const w = Math.max(r.width, min);
  const h = Math.max(r.height, min);
  return { x: r.x - (w - r.width) / 2, y: r.y - (h - r.height) / 2, width: w, height: h };
}

/**
 * Indexes of `rects` in reading order: by line from the top, then from the leading side. A rect
 * whose top is above the middle of the line's first rect joins that line.
 */
export function readingOrder(rects: A11yRect[], rightToLeft: boolean): number[] {
  const byTop = rects.map((_: A11yRect, i: number) => i).sort((a: number, b: number) => rects[a].y - rects[b].y);
  const lines: number[][] = [];
  let lineEnd = Number.NEGATIVE_INFINITY;
  for (const i of byTop) {
    if (rects[i].y < lineEnd && lines.length > 0) {
      lines[lines.length - 1].push(i);
    } else {
      lines.push([i]);
      lineEnd = rects[i].y + rects[i].height / 2;
    }
  }
  const out: number[] = [];
  for (const line of lines) {
    line.sort((a: number, b: number) => rightToLeft ? (rects[b].x + rects[b].width) - (rects[a].x + rects[a].width) :
      rects[a].x - rects[b].x);
    out.push(...line);
  }
  return out;
}

/** The smallest touch target: 48 vp (HarmonyOS Design, design/accessibility.md). */
export const MIN_TOUCH: number = 48;

/**
 * A touch area of at least 48 vp around a control of width by height vp, centered on it, for
 * `.responseRegion` where the control looks smaller.
 */
export function touchArea(width: number, height: number): Rectangle {
  const w = Math.max(width, MIN_TOUCH);
  const h = Math.max(height, MIN_TOUCH);
  return { x: (width - w) / 2, y: (height - h) / 2, width: w, height: h };
}

/**
 * A screen that stays built under another, for the way back (Settings under Sync, Backup,
 * Encryption, App lock and Location): while it is covered the screen reader must not reach it.
 * An opaque cover does not take it out of the accessibility tree, so it says so itself.
 */
export function coveredScreenLevel(covered: boolean): string {
  return covered ? 'no-hide-descendants' : 'auto';
}

/** Whether Settings is covered by one of the screens opened from it. */
export function settingsCovered(sync: boolean, encryption: boolean, appLock: boolean, location: boolean,
  backup: boolean): boolean {
  return sync || encryption || appLock || location || backup;
}
