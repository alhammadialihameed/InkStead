// SPDX-License-Identifier: GPL-3.0-or-later

import { Workspace, WorkspaceTab } from 'libinkstead_ohos.so';
import { Breakpoints } from '../common/Breakpoints';

// M9 tabs, split view and picture-in-picture: what the tab strip, the menus and the panes do to
// a workspace. Every function returns a new workspace and leaves its argument alone; the result
// goes through the core's setWorkspace, and the app keeps what that returns. `active`, `split`
// and `pip` are indices into `tabs`; one tab is never in two places.

/** Most tabs a workspace keeps; the same bound as the core. */
export const MAX_TABS = 24;
/** Narrowest share of the width either side of a split view gets. */
export const MIN_SPLIT_RATIO = 0.2;
/** The picture-in-picture window: its usual size, smallest size and distance from the edges (vp). */
export const PIP_WIDTH = 320;
export const PIP_HEIGHT = 420;
export const PIP_MIN_WIDTH = 240;
export const PIP_MIN_HEIGHT = 200;
export const PIP_MARGIN = 16;

/** Where a pane sits: the only pane, a side of a split view, or the floating window. */
export type PaneSlot = 'single' | 'leading' | 'trailing' | 'pip';

/**
 * The breakpoint the workspace passes the editor in a pane (HDS component-level breakpoints): '' for the only pane,
 * so the editor follows its window; each side of a split view by its own width (`areaW` less the divider, shared by
 * `ratio`, the saved one: the layout changes when the divider is let go); and always sm in the floating window
 * (320 x 420 vp, and when resized), so it gets the phone tray and title bar.
 */
export function paneBreakpoint(slot: PaneSlot, areaW: number, ratio: number, dividerW: number): string {
  if (slot === 'pip') {
    return Breakpoints.SM;
  }
  if (slot === 'single' || !(areaW > 0)) {
    return '';
  }
  const usable = Math.max(0, areaW - dividerW);
  const leading = usable * clampRatio(ratio);
  return Breakpoints.ofPane(slot === 'leading' ? leading : usable - leading);
}

export function emptyWorkspace(): Workspace {
  const w: Workspace = { tabs: [], active: 0, split: null, splitRatio: 0.5, pip: null };
  return w;
}

function tabOf(path: string, page: string | null): WorkspaceTab {
  const t: WorkspaceTab = { path: path, page: page };
  return t;
}

/** -1 for no index. */
function indexOf(v: number | null | undefined): number {
  return v === null || v === undefined || !Number.isFinite(Number(v)) ? -1 : Math.floor(Number(v));
}

function optIndex(i: number): number | null {
  return i < 0 ? null : i;
}

function make(tabs: WorkspaceTab[], active: number, split: number, ratio: number, pip: number): Workspace {
  const w: Workspace = {
    tabs: tabs,
    active: Math.max(0, active),
    split: optIndex(split),
    splitRatio: ratio,
    pip: optIndex(pip)
  };
  return w;
}

/** A plain copy with plain numbers (records from the native module are passed through this). */
export function copyWorkspace(w: Workspace): Workspace {
  const tabs: WorkspaceTab[] = w.tabs.map((t: WorkspaceTab): WorkspaceTab => {
    const page = t.page;
    return tabOf(t.path, page === undefined || page === null ? null : String(page));
  });
  const ratio = Number(w.splitRatio);
  return make(tabs, indexOf(w.active), indexOf(w.split), Number.isFinite(ratio) ? ratio : 0.5, indexOf(w.pip));
}

/** The same tabs without their pages, so they open on their first page ("Resume where you left off" off). */
export function withoutPages(w: Workspace): Workspace {
  const copy = copyWorkspace(w);
  return make(copy.tabs.map((t: WorkspaceTab): WorkspaceTab => tabOf(t.path, null)), indexOf(copy.active),
    indexOf(copy.split), Number(copy.splitRatio), indexOf(copy.pip));
}

export function splitIndex(w: Workspace): number {
  return indexOf(w.split);
}

export function pipIndex(w: Workspace): number {
  return indexOf(w.pip);
}

export function clampRatio(r: number): number {
  if (!Number.isFinite(r)) {
    return 0.5;
  }
  return Math.min(1 - MIN_SPLIT_RATIO, Math.max(MIN_SPLIT_RATIO, r));
}

/**
 * The repairs the core makes in setWorkspace, so the stub and the screens agree with it: empty
 * and repeated paths dropped (the first kept), at most MAX_TABS tabs (the leftmost ones not on
 * screen close), indices pointing at tabs, one tab in one place only, the ratio clamped.
 */
export function normalizeWorkspace(w: Workspace): Workspace {
  let active = indexOf(w.active);
  let split = indexOf(w.split);
  let pip = indexOf(w.pip);
  const kept: WorkspaceTab[] = [];
  const remap: number[] = [];
  for (const t of w.tabs) {
    if (t.path.length === 0) {
      remap.push(-1);
      continue;
    }
    const at = kept.findIndex((k: WorkspaceTab) => k.path === t.path);
    if (at >= 0) {
      remap.push(at);
    } else {
      remap.push(kept.length);
      const page = t.page;
      kept.push(tabOf(t.path, page === undefined || page === null ? null : String(page)));
    }
  }
  const moved = (i: number): number => i < 0 || i >= remap.length ? -1 : remap[i];
  active = moved(active);
  split = moved(split);
  pip = moved(pip);

  while (kept.length > MAX_TABS) {
    let drop = -1;
    for (let i = 0; i < kept.length; i++) {
      if (i !== active && i !== split && i !== pip) {
        drop = i;
        break;
      }
    }
    if (drop < 0) {
      break;
    }
    kept.splice(drop, 1);
    const shift = (i: number): number => i > drop ? i - 1 : i;
    active = shift(active);
    split = shift(split);
    pip = shift(pip);
  }

  const n = kept.length;
  active = active >= 0 && active < n ? active : 0;
  split = split >= 0 && split < n && split !== active ? split : -1;
  pip = pip >= 0 && pip < n && pip !== active && pip !== split ? pip : -1;
  return make(kept, active, split, clampRatio(Number(w.splitRatio)), pip);
}

export function tabIndex(w: Workspace, path: string): number {
  return w.tabs.findIndex((t: WorkspaceTab) => t.path === path);
}

/** The tab that comes to the front when tab `i` closes: the one on its right, else on its left. */
export function neighbourOf(w: Workspace, i: number): number {
  if (i + 1 < w.tabs.length) {
    return i + 1;
  }
  return i - 1;
}

/**
 * Opens an item as a tab, right of the active one, or activates its existing tab. A page given
 * for an existing tab replaces the one it remembered.
 */
export function openTab(w: Workspace, path: string, page: string | null): Workspace {
  const at = tabIndex(w, path);
  if (at >= 0) {
    const next = copyWorkspace(w);
    if (page !== null) {
      next.tabs[at] = tabOf(path, page);
    }
    return activateTab(next, at);
  }
  const base = copyWorkspace(w);
  const insert = base.tabs.length === 0 ? 0 : Math.min(base.active + 1, base.tabs.length);
  base.tabs.splice(insert, 0, tabOf(path, page));
  const shift = (i: number): number => i >= insert ? i + 1 : i;
  const split = splitIndex(base);
  const pip = pipIndex(base);
  return normalizeWorkspace(make(base.tabs, insert, split < 0 ? -1 : shift(split), base.splitRatio,
    pip < 0 ? -1 : shift(pip)));
}

/**
 * Tapping a tab chip: the tab shows in the leading pane. Tapping the split tab swaps the sides;
 * the floating tab leaves its window for the leading pane.
 */
export function activateTab(w: Workspace, i: number): Workspace {
  const next = copyWorkspace(w);
  if (i < 0 || i >= next.tabs.length || i === next.active) {
    return next;
  }
  const split = splitIndex(next);
  const pip = pipIndex(next);
  if (i === split) {
    return make(next.tabs, i, next.active, next.splitRatio, pip);
  }
  return normalizeWorkspace(make(next.tabs, i, split, next.splitRatio, i === pip ? -1 : pip));
}

/**
 * Closes tab `i`. When it was in front, its neighbour comes to the front (a neighbour that was
 * beside it or floating moves to the front). Closing the last tab leaves an empty workspace.
 */
export function closeTab(w: Workspace, i: number): Workspace {
  const base = copyWorkspace(w);
  if (i < 0 || i >= base.tabs.length) {
    return base;
  }
  if (base.tabs.length === 1) {
    const empty = emptyWorkspace();
    empty.splitRatio = base.splitRatio;
    return empty;
  }
  let active = base.active;
  let split = splitIndex(base);
  let pip = pipIndex(base);
  if (i === active) {
    active = neighbourOf(base, i);
    if (active === split) {
      split = -1;
    }
    if (active === pip) {
      pip = -1;
    }
  }
  if (i === split) {
    split = -1;
  }
  if (i === pip) {
    pip = -1;
  }
  base.tabs.splice(i, 1);
  const shift = (k: number): number => k > i ? k - 1 : k;
  return normalizeWorkspace(make(base.tabs, shift(active), split < 0 ? -1 : shift(split), base.splitRatio,
    pip < 0 ? -1 : shift(pip)));
}

/** "Close other tabs": only tab `i` stays, in front, without a split or a floating window. */
export function closeOtherTabs(w: Workspace, i: number): Workspace {
  const base = copyWorkspace(w);
  if (i < 0 || i >= base.tabs.length) {
    return base;
  }
  return make([base.tabs[i]], 0, -1, base.splitRatio, -1);
}

/** Closes every tab whose path matches, as if each were closed in turn. */
export function closeTabsWhere(w: Workspace, matches: (path: string) => boolean): Workspace {
  let next = copyWorkspace(w);
  for (let i = next.tabs.length - 1; i >= 0; i--) {
    if (matches(next.tabs[i].path)) {
      next = closeTab(next, i);
    }
  }
  return next;
}

/** "Open beside" and "Float" need a second tab for the leading pane. */
export function canArrange(w: Workspace): boolean {
  return w.tabs.length >= 2;
}

/** A tab other than `i` for the leading pane: its neighbour, preferring one that is not floating. */
function otherThan(w: Workspace, i: number): number {
  const pip = pipIndex(w);
  const first = neighbourOf(w, i);
  if (first !== pip) {
    return first;
  }
  for (let k = 0; k < w.tabs.length; k++) {
    if (k !== i && k !== pip) {
      return k;
    }
  }
  return first;
}

/** "Open beside": tab `i` goes to the trailing pane of a split view. */
export function openBeside(w: Workspace, i: number): Workspace {
  const next = copyWorkspace(w);
  if (i < 0 || i >= next.tabs.length || !canArrange(next) || i === splitIndex(next)) {
    return next;
  }
  let active = next.active;
  let pip = pipIndex(next);
  if (i === active) {
    active = otherThan(next, i);
  }
  if (active === pip || i === pip) {
    pip = -1;
  }
  return normalizeWorkspace(make(next.tabs, active, i, next.splitRatio, pip));
}

/** "Float": tab `i` goes to the picture-in-picture window; another tab takes its pane. */
export function floatTab(w: Workspace, i: number): Workspace {
  const next = copyWorkspace(w);
  if (i < 0 || i >= next.tabs.length || !canArrange(next) || i === pipIndex(next)) {
    return next;
  }
  let active = next.active;
  let split = splitIndex(next);
  if (i === active) {
    if (split >= 0) {
      active = split;
      split = -1;
    } else {
      active = otherThan(next, i);
    }
  } else if (i === split) {
    split = -1;
  }
  return normalizeWorkspace(make(next.tabs, active, split, next.splitRatio, i));
}

/** The window's close button: the tab stays, just not floating. */
export function unfloat(w: Workspace): Workspace {
  const next = copyWorkspace(w);
  next.pip = null;
  return next;
}

/** The window's "bring to front": its tab becomes the active tab in the leading pane. */
export function pipToFront(w: Workspace): Workspace {
  const pip = pipIndex(w);
  return pip < 0 ? copyWorkspace(w) : activateTab(w, pip);
}

export function swapSides(w: Workspace): Workspace {
  const next = copyWorkspace(w);
  const split = splitIndex(next);
  if (split < 0) {
    return next;
  }
  return make(next.tabs, split, next.active, next.splitRatio, pipIndex(next));
}

export function closeSplit(w: Workspace): Workspace {
  const next = copyWorkspace(w);
  next.split = null;
  return next;
}

export function setSplitRatio(w: Workspace, ratio: number): Workspace {
  const next = copyWorkspace(w);
  next.splitRatio = clampRatio(ratio);
  return next;
}

/** Remembers the page a tab shows (a notebook page id, or a PDF page index as text). */
export function setTabPage(w: Workspace, path: string, page: string | null): Workspace {
  const next = copyWorkspace(w);
  const at = tabIndex(next, path);
  if (at >= 0) {
    next.tabs[at] = tabOf(path, page);
  }
  return next;
}

/** A renamed or moved item keeps its tab. */
export function renameTab(w: Workspace, from: string, to: string): Workspace {
  const next = copyWorkspace(w);
  const at = tabIndex(next, from);
  if (at >= 0 && from !== to) {
    next.tabs[at] = tabOf(to, next.tabs[at].page);
  }
  return normalizeWorkspace(next);
}

export function sameWorkspace(a: Workspace, b: Workspace): boolean {
  if (a.tabs.length !== b.tabs.length || indexOf(a.active) !== indexOf(b.active) ||
    splitIndex(a) !== splitIndex(b) || pipIndex(a) !== pipIndex(b) ||
    Math.abs(Number(a.splitRatio) - Number(b.splitRatio)) > 0.0001) {
    return false;
  }
  for (let i = 0; i < a.tabs.length; i++) {
    const pa = a.tabs[i].page;
    const pb = b.tabs[i].page;
    if (a.tabs[i].path !== b.tabs[i].path || (pa ?? null) !== (pb ?? null)) {
      return false;
    }
  }
  return true;
}

/** The name on a tab chip: the last part of the path without its extension. */
export function tabName(path: string): string {
  const slash = path.lastIndexOf('/');
  const file = slash < 0 ? path : path.substring(slash + 1);
  const dot = file.lastIndexOf('.');
  return dot > 0 ? file.substring(0, dot) : file;
}

/** Where the picture-in-picture window is, in vp from the top left of the workspace. */
export class PipFrame {
  x: number;
  y: number;
  width: number;
  height: number;

  constructor(x: number, y: number, width: number, height: number) {
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
  }
}

/** Keeps the window inside the area: at least its smallest size, at most the area less the margins. */
export function clampPipFrame(f: PipFrame, areaW: number, areaH: number): PipFrame {
  const maxW = Math.max(PIP_MIN_WIDTH, areaW - 2 * PIP_MARGIN);
  const maxH = Math.max(PIP_MIN_HEIGHT, areaH - 2 * PIP_MARGIN);
  const width = Math.min(maxW, Math.max(PIP_MIN_WIDTH, f.width));
  const height = Math.min(maxH, Math.max(PIP_MIN_HEIGHT, f.height));
  const x = Math.min(Math.max(PIP_MARGIN, areaW - width - PIP_MARGIN), Math.max(PIP_MARGIN, f.x));
  const y = Math.min(Math.max(PIP_MARGIN, areaH - height - PIP_MARGIN), Math.max(PIP_MARGIN, f.y));
  return new PipFrame(x, y, width, height);
}

/** The first place of the window: its usual size in the bottom trailing corner. */
export function defaultPipFrame(areaW: number, areaH: number, rtl: boolean): PipFrame {
  const x = rtl ? PIP_MARGIN : areaW - PIP_WIDTH - PIP_MARGIN;
  return clampPipFrame(new PipFrame(x, areaH - PIP_HEIGHT - PIP_MARGIN, PIP_WIDTH, PIP_HEIGHT), areaW, areaH);
}

/** The split ratio for a divider dragged to `x` in a workspace `width` wide (right to left mirrors). */
export function ratioAt(x: number, width: number, rtl: boolean): number {
  if (width <= 0) {
    return 0.5;
  }
  const share = x / width;
  return clampRatio(rtl ? 1 - share : share);
}
