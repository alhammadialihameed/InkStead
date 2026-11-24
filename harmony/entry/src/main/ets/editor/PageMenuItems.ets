// SPDX-License-Identifier: GPL-3.0-or-later

// The page menu (flow 2 `e2-page-menu`, flow 12 `f12-toggle`, docs/spec/tools/note-menu.md T2): what holding a page
// in the Pages panel, the strip or the overview offers, in order, Delete page last. The rows are the same as a menu
// beside the page (tablets) and as a bottom sheet (phones, T7).

/** What the menu needs to know about the held page and the notebook. */
export class PageMenuState {
  index: number = 0;
  pageCount: number = 1;
  currentIndex: number = 0;
  bookmarked: boolean = false;
  /** The canvas tools are there (the native core): Lock page, Linked from, Read mode, tape. */
  canvasTools: boolean = false;
  hasLiveMath: boolean = false;
  liveMathMode: string = 'off';
  pageLocked: boolean = false;
}

/** One row: its key (what it does), whether it shows a check, and whether it is the red Delete page. */
export class PageMenuEntry {
  key: string;
  selected: boolean;
  danger: boolean;
  /** Rows under a heading ('liveMath'), or '' for none. */
  group: string;

  constructor(key: string, selected: boolean, danger: boolean, group: string) {
    this.key = key;
    this.selected = selected;
    this.danger = danger;
    this.group = group;
  }
}

/** The rows for the held page, in order. */
export function pageMenuEntries(s: PageMenuState): PageMenuEntry[] {
  const out: PageMenuEntry[] = [];
  const row = (key: string, selected: boolean = false, group: string = ''): void => {
    out.push(new PageMenuEntry(key, selected, false, group));
  };
  row('duplicate');
  row('paper');
  if (s.index > 0) {
    row('earlier');
  }
  if (s.index < s.pageCount - 1) {
    row('later');
  }
  row(s.bookmarked ? 'unbookmark' : 'bookmark');
  if (s.canvasTools) {
    // These act on the open page, so a held page opens first; checks show only for the open page.
    const open = s.index === s.currentIndex;
    row('lock', open && s.pageLocked);
    row('linkedFrom');
    row('read');
    row('tapeShow');
    row('tapeHide');
    if (s.hasLiveMath) {
      for (const mode of ['off', 'page', 'notebook']) {
        row(`liveMath:${mode}`, open && s.liveMathMode === mode, 'liveMath');
      }
    }
  }
  out.push(new PageMenuEntry('delete', false, true, ''));
  return out;
}

/** What the rows do; the editor fills it in. */
export class PageMenuActions {
  duplicate: (pageId: string) => void = () => {
  };
  changePaper: (pageId: string) => void = () => {
  };
  move: (from: number, to: number) => void = () => {
  };
  bookmark: (pageId: string, on: boolean) => void = () => {
  };
  /** Settings of the open page ('lock', 'linkedFrom', 'read', 'tapeShow', 'tapeHide', 'liveMath:<mode>'). */
  setting: (index: number, what: string) => void = () => {
  };
  remove: (pageId: string) => void = () => {
  };
}

/** Does what row `key` says for page `pageId` at `index`. */
export function runPageMenu(key: string, pageId: string, index: number, actions: PageMenuActions): void {
  switch (key) {
    case 'duplicate':
      actions.duplicate(pageId);
      break;
    case 'paper':
      actions.changePaper(pageId);
      break;
    case 'earlier':
      actions.move(index, index - 1);
      break;
    case 'later':
      actions.move(index, index + 1);
      break;
    case 'bookmark':
    case 'unbookmark':
      actions.bookmark(pageId, key === 'bookmark');
      break;
    case 'delete':
      actions.remove(pageId);
      break;
    default:
      actions.setting(index, key);
      break;
  }
}

/** Rows under one heading ('liveMath'), or loose rows (''), in menu order. */
export class PageMenuSection {
  group: string;
  entries: PageMenuEntry[];

  constructor(group: string, entries: PageMenuEntry[]) {
    this.group = group;
    this.entries = entries;
  }
}

/** The rows as sections: each run of rows with the same heading is one. */
export function pageMenuSections(entries: PageMenuEntry[]): PageMenuSection[] {
  const out: PageMenuSection[] = [];
  for (const e of entries) {
    const last = out.length > 0 ? out[out.length - 1] : undefined;
    if (last !== undefined && last.group === e.group) {
      last.entries.push(e);
    } else {
      out.push(new PageMenuSection(e.group, [e]));
    }
  }
  return out;
}
