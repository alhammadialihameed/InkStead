// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * What a Markdown note shows beside its text (AUD-23, as Apple #871 and Android #914): Note info or Note views share
 * the one place beside the text on a wide pane, and opening one closes the other; on a narrow pane (a phone, a side
 * of a split view, the floating window) each is a sheet. The editor keeps the four flags; these rules move them.
 */
export class NoteSide {
  infoOpen: boolean = false;
  infoSheet: boolean = false;
  viewsOpen: boolean = false;
  viewsSheet: boolean = false;

  static of(infoOpen: boolean, infoSheet: boolean, viewsOpen: boolean, viewsSheet: boolean): NoteSide {
    const s = new NoteSide();
    s.infoOpen = infoOpen;
    s.infoSheet = infoSheet;
    s.viewsOpen = viewsOpen;
    s.viewsSheet = viewsSheet;
    return s;
  }
}

export const SIDE_INFO: string = 'info';
export const SIDE_VIEWS: string = 'views';

/** The Note info or Views button: beside the text on a wide pane (closing the other), a sheet otherwise. */
export function toggleSide(s: NoteSide, what: string, wide: boolean): NoteSide {
  if (!wide) {
    return NoteSide.of(s.infoOpen, s.infoSheet || what === SIDE_INFO, s.viewsOpen, s.viewsSheet || what === SIDE_VIEWS);
  }
  if (what === SIDE_VIEWS) {
    const open = !s.viewsOpen;
    return NoteSide.of(open ? false : s.infoOpen, s.infoSheet, open, s.viewsSheet);
  }
  const open = !s.infoOpen;
  return NoteSide.of(open, s.infoSheet, open ? false : s.viewsOpen, s.viewsSheet);
}

/**
 * HDS sizes: a fold, rotation or split divider that crosses the bound keeps what was open, in the other form. Two
 * sheets can't sit beside the text together; Views wins, as the one opened from the bar most recently is not known.
 */
export function keepSide(s: NoteSide, wide: boolean): NoteSide {
  if (wide) {
    const views = s.viewsOpen || s.viewsSheet;
    return NoteSide.of(!views && (s.infoOpen || s.infoSheet), false, views, false);
  }
  return NoteSide.of(false, s.infoSheet || s.infoOpen, false, s.viewsSheet || s.viewsOpen);
}

/** A sheet went (swiped away, or replaced by the panel when the pane grew). */
export function sheetGone(s: NoteSide, what: string, wide: boolean): NoteSide {
  // Growing past the bound turns the sheet into the panel (keepSide); only a narrow pane's swipe closes it.
  if (wide) {
    return s;
  }
  return NoteSide.of(s.infoOpen, what === SIDE_INFO ? false : s.infoSheet, s.viewsOpen,
    what === SIDE_VIEWS ? false : s.viewsSheet);
}
