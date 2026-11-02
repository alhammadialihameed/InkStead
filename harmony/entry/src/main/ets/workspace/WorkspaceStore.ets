// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, Workspace } from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import { copyWorkspace, emptyWorkspace, normalizeWorkspace } from './WorkspaceModel';

/** Whether this library object keeps the tabs (M9); the stub does. */
export function libraryHasWorkspace(lib: InkLibrary): boolean {
  return typeof lib.workspace === 'function' && typeof lib.setWorkspace === 'function';
}

/** This device's tabs as last saved; empty with a core that cannot keep them. */
export function loadWorkspace(lib: InkLibrary): Workspace {
  if (!libraryHasWorkspace(lib)) {
    return emptyWorkspace();
  }
  try {
    return copyWorkspace(lib.workspace());
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'workspace failed: %{public}s', errorText(e));
    return emptyWorkspace();
  }
}

/**
 * Saves the tabs through the core and returns what it kept (repeats merged, indices repaired).
 * Without the core call the tabs are only repaired the same way, so they last until the app closes.
 */
export function saveWorkspace(lib: InkLibrary, w: Workspace): Workspace {
  if (libraryHasWorkspace(lib)) {
    try {
      return copyWorkspace(lib.setWorkspace(normalizeWorkspace(w)));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'setWorkspace failed: %{public}s', errorText(e));
    }
  }
  return normalizeWorkspace(w);
}

/** M9: whether this library object keeps the tabs of more than one window. */
export function libraryHasWindows(lib: InkLibrary): boolean {
  return typeof lib.windowWorkspace === 'function' && typeof lib.setWindowWorkspace === 'function' &&
    typeof lib.workspaceWindows === 'function' && typeof lib.closeWorkspaceWindow === 'function';
}

/** The tabs of one window ('' is the main window, the same as loadWorkspace). */
export function loadWindowWorkspace(lib: InkLibrary, window: string): Workspace {
  if (window.length === 0) {
    return loadWorkspace(lib);
  }
  if (!libraryHasWindows(lib)) {
    return emptyWorkspace();
  }
  try {
    return copyWorkspace(lib.windowWorkspace(window));
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'windowWorkspace failed: %{public}s', errorText(e));
    return emptyWorkspace();
  }
}

/** Saves the tabs of one window through the core and returns what it kept. */
export function saveWindowWorkspace(lib: InkLibrary, window: string, w: Workspace): Workspace {
  if (window.length === 0) {
    return saveWorkspace(lib, w);
  }
  if (libraryHasWindows(lib)) {
    try {
      return copyWorkspace(lib.setWindowWorkspace(window, normalizeWorkspace(w)));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'setWindowWorkspace failed: %{public}s', errorText(e));
    }
  }
  return normalizeWorkspace(w);
}

/** The windows besides the main one with saved tabs, oldest first. */
export function savedWindows(lib: InkLibrary): string[] {
  if (!libraryHasWindows(lib)) {
    return [];
  }
  try {
    return lib.workspaceWindows();
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'workspaceWindows failed: %{public}s', errorText(e));
    return [];
  }
}

/** Forgets a window the person closed. */
export function forgetWindow(lib: InkLibrary, window: string): void {
  if (window.length === 0 || !libraryHasWindows(lib)) {
    return;
  }
  try {
    lib.closeWorkspaceWindow(window);
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'closeWorkspaceWindow failed: %{public}s', errorText(e));
  }
}
