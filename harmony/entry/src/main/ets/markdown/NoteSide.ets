// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * What a Markdown note shows beside its text (as Apple #871/#873 and Android #914/#915): Note info, Note views,
 * Listen and Make cards from this note share the one place beside the text on a wide pane, so opening one closes the
 * others; on a narrow pane (a phone, a side of a split view, the floating window) each is a sheet, one at a time. The
 * editor keeps a flag per panel and per sheet; these rules move them.
 */
export const SIDE_INFO: string = 'info';
export const SIDE_VIEWS: string = 'views';
export const SIDE_LISTEN: string = 'listen';
export const SIDE_CARDS: string = 'cards';

export class NoteSide {
  /** What sits beside the text ('' for nothing). */
  panel: string = '';
  /** The sheet that is up ('' for none). */
  sheet: string = '';

  static of(panel: string, sheet: string): NoteSide {
    const s = new NoteSide();
    s.panel = panel;
    s.sheet = sheet;
    return s;
  }
}

/** A title-bar toggle (Note info, Views): beside the text on a wide pane, closing what was there; a sheet otherwise. */
export function toggleSide(s: NoteSide, what: string, wide: boolean): NoteSide {
  if (!wide) {
    return NoteSide.of(s.panel, what);
  }
  return NoteSide.of(s.panel === what ? '' : what, s.sheet);
}

/** Opens `what` (Listen from More or from the Views panel), never closing it when it is already open. */
export function openSide(s: NoteSide, what: string, wide: boolean): NoteSide {
  return wide ? NoteSide.of(what, s.sheet) : NoteSide.of(s.panel, what);
}

/** Its own Close. */
export function closeSide(s: NoteSide, what: string): NoteSide {
  return NoteSide.of(s.panel === what ? '' : s.panel, s.sheet === what ? '' : s.sheet);
}

/**
 * HDS sizes: a fold, rotation or split divider that crosses the bound keeps what was open, in the other form. A sheet
 * over a panel (Listen from the Views panel) stays a sheet; when the pane narrows, it is the one kept.
 */
export function keepSide(s: NoteSide, wide: boolean): NoteSide {
  if (wide) {
    return s.sheet.length > 0 && s.panel.length === 0 ? NoteSide.of(s.sheet, '') : s;
  }
  if (s.panel.length === 0) {
    return s;
  }
  return NoteSide.of('', s.sheet.length > 0 ? s.sheet : s.panel);
}

/** Listen from the Views panel: a sheet over it on every pane, as on Apple and Android. */
export function sheetOver(s: NoteSide, what: string): NoteSide {
  return NoteSide.of(s.panel, what);
}

/** A sheet went: a swipe on a narrow pane closes it; when the pane grew, keepSide already moved it beside the text. */
export function sheetGone(s: NoteSide, what: string, wide: boolean): NoteSide {
  return !wide && s.sheet === what ? NoteSide.of(s.panel, '') : s;
}
