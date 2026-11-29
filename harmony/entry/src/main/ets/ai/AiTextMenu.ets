// SPDX-License-Identifier: GPL-3.0-or-later

import { deviceInfo } from '@kit.BasicServicesKit';
import { aiWriterAllowed } from './AiDevice';

// AUD-22, #470 on the iPad: the system's AI writing (the AI writer in the text menu, since API 13) follows the AI
// switch and Writing Tools in every text field, as Writing Tools do on the iPad and iPhone. The menu is made when it
// opens, so a switch turned meanwhile counts at once.

/** `items` without the system's AI writer while AI or Writing Tools are off. */
export function withoutAiWriter(items: Array<TextMenuItem>): Array<TextMenuItem> {
  if (aiWriterAllowed()) {
    return items;
  }
  // The AI writer is in the text menu from API 13 on.
  if (deviceInfo.sdkApiVersion >= 13) {
    const writer: TextMenuItemId = TextMenuItemId.AI_WRITER;
    return items.filter((i: TextMenuItem) => !i.id.equals(writer));
  }
  return items;
}

const AI_TEXT_MENU: EditMenuOptions = {
  onCreateMenu: (items: Array<TextMenuItem>) => withoutAiWriter(items),
  onMenuItemClick: () => false
};

/** The text menu of every text field: the system's, without its AI writer while AI or Writing Tools are off. */
export function aiTextMenu(): EditMenuOptions {
  return AI_TEXT_MENU;
}
