// SPDX-License-Identifier: GPL-3.0-or-later

// Look up, translate and search the web from a selection (UI-28) on HarmonyOS. The core decides
// what the menu offers (`selectionTools`) and builds the search address; this is the system side:
// the browser through a view-data want, and the person's own translation app through a send-data
// want (the device has no translation API the app can call yet).
//
// Privacy: Inkstead sends nothing; search goes to the person's browser after asking, and text for
// translation goes to the app the person picks.

import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, SelectionTools } from 'libinkstead_ohos.so';
import { selectionSearchUrl } from '../core/CoreBridge';
import { SelectionKind } from './SelectionText';

/** The search engine when the person has not chosen one (device setting). */
export const DEFAULT_SEARCH = 'https://www.bing.com/search?q=%s';

/** The browser with a search for `text`. */
export function searchWant(text: string, template: string = DEFAULT_SEARCH): Want {
  return {
    action: 'ohos.want.action.viewData',
    entities: ['entity.system.browsable'],
    uri: selectionSearchUrl(template, text)
  };
}

/** `text` for another app (a translator or a dictionary), picked by the person. */
export function shareTextWant(text: string): Want {
  return {
    action: 'ohos.want.action.sendData',
    type: 'text/plain',
    parameters: { 'ability.params.text': text }
  };
}

/**
 * What the core offers for `text` selected in `kind` in the item at `path`, or undefined when this build of the
 * core has no selection tools.
 */
export function selectionToolsOf(lib: InkLibrary | undefined, path: string, text: string,
  kind: SelectionKind): SelectionTools | undefined {
  if (lib === undefined || typeof lib.selectionTools !== 'function') {
    return undefined;
  }
  try {
    return lib.selectionTools(path, text, kind);
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: selectionTools failed: %{public}s', (e as Error).message);
    return undefined;
  }
}
