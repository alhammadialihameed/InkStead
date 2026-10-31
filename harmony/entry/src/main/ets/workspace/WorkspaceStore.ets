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
