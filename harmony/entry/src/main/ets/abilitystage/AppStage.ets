// SPDX-License-Identifier: GPL-3.0-or-later

import { AbilityStage, Want } from '@kit.AbilityKit';
import { WindowCenter } from '../workspace/WindowCenter';

/**
 * M9: picks the WindowAbility instance a want goes to (launch type "specified"): one per window
 * id, so asking for a window that is open brings it to the front.
 */
export default class AppStage extends AbilityStage {
  onAcceptWant(want: Want): string {
    const id = WindowCenter.idOf(want);
    return id.length > 0 ? `window-${id}` : `window-${WindowCenter.newId()}`;
  }
}
