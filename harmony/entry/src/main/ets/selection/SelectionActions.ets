// SPDX-License-Identifier: GPL-3.0-or-later

// Look up, translate and search the web from a selection (UI-28) on HarmonyOS. SelectionText has
// the rules (what the menu offers, the search address, as the core's selection.rs); this is the
// system side: the browser through a view-data want, and the person's own translation app through
// a send-data want (the device has no translation API the app can call).
//
// Privacy: Inkstead sends nothing; search goes to the person's browser after asking, and text for
// translation goes to the app the person picks.

import { Want } from '@kit.AbilityKit';
import { DEFAULT_SEARCH, searchAddress } from './SelectionText';

/** The browser with a search for `text`: one line, at most 300 characters. */
export function searchWant(text: string, template: string = DEFAULT_SEARCH): Want {
  return {
    action: 'ohos.want.action.viewData',
    entities: ['entity.system.browsable'],
    uri: searchAddress(text, template)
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
