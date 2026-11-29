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
  /** Read mode is on: nothing on the page changes (Ali's beta notes 2026-11-27). */
  readMode: boolean = false;
}

/** Add page is dimmed in read mode (note-menu T5: dim, don't hide). Pure. */
export function canAddPage(readMode: boolean): boolean {
  return !readMode;
}

/** Change paper… is dimmed in read mode and on a locked page. Pure. */
export function canChangePage(readMode: boolean, locked: boolean): boolean {
  return !(readMode || locked);
}

/** Delete page is dimmed in read mode, on a locked page and on the only page. Pure. */
export function canDeletePage(pageCount: number, readMode: boolean, locked: boolean): boolean {
  return pageCount > 1 && canChangePage(readMode, locked);
}

/** One row: its key (what it does), whether it shows a check, and whether it is the red Delete page. */
export class PageMenuEntry {
  key: string;
  selected: boolean;
  danger: boolean;
  /** Rows under a heading ('liveMath'), or '' for none. */
  group: string;
  /** False for a Move the page can't make (the first or last page): the row shows dimmed. */
  enabled: boolean;
  /** A row that is on or off (Lock page, the live math choices): read out as checked or not. */
  checkable: boolean;

  constructor(key: string, selected: boolean, danger: boolean, group: string, enabled: boolean = true,
    checkable: boolean = false) {
    this.key = key;
    this.selected = selected;
    this.danger = danger;
    this.group = group;
    this.enabled = enabled;
    this.checkable = checkable;
  }
}

/** The rows for the held page, in order. */
export function pageMenuEntries(s: PageMenuState): PageMenuEntry[] {
  const out: PageMenuEntry[] = [];
  const row = (key: string, selected: boolean = false, group: string = '', enabled: boolean = true,
    checkable: boolean = false): void => {
    out.push(new PageMenuEntry(key, selected, false, group, enabled, checkable));
  };
  // Lock page acts on the open page, so only its lock dims a held page's Change paper and Delete page.
  const lockedHere = s.index === s.currentIndex && s.pageLocked;
  row('duplicate');
  row('paper', false, '', canChangePage(s.readMode, lockedHere));
  // Both moves stay in place; the one the page can't make is dimmed (#536 review), as on Android and iPad.
  row('earlier', false, '', s.index > 0);
  row('later', false, '', s.index < s.pageCount - 1);
  row(s.bookmarked ? 'unbookmark' : 'bookmark');
  if (s.canvasTools) {
    // These act on the open page, so a held page opens first; checks show only for the open page.
    const open = s.index === s.currentIndex;
    row('lock', open && s.pageLocked, '', true, true);
    row('linkedFrom');
    row('read');
    row('tapeShow');
    row('tapeHide');
    if (s.hasLiveMath) {
      for (const mode of ['off', 'page', 'notebook']) {
        row(`liveMath:${mode}`, open && s.liveMathMode === mode, 'liveMath', true, true);
      }
    }
  }
  out.push(new PageMenuEntry('delete', false, true, '', canDeletePage(s.pageCount, s.readMode, lockedHere)));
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

/**
 * A page that is held and then let go: on a phone the tap that comes with letting go must not also open the page
 * under the menu's sheet (#536 review). A touch starts afresh, so a tap after a hold without its own tap still opens.
 */
export class HoldTap {
  private held: boolean = false;

  /** A finger touched the page. */
  down(): void {
    this.held = false;
  }

  /** The touch became a hold: the menu opens. */
  hold(): void {
    this.held = true;
  }

  /** The menu's sheet closed: whatever comes next is a tap again (a screen reader's activation has no touch). */
  reset(): void {
    this.held = false;
  }

  /** A tap came: true when it opens the page, false when it ends a hold. */
  tap(): boolean {
    const opens = !this.held;
    this.held = false;
    return opens;
  }
}

/** The page menu's sheet shows on a phone only: a window that grows to tablet width closes it (#536 review). */
export function menuSheetShown(shown: boolean, phone: boolean): boolean {
  return shown && phone;
}
