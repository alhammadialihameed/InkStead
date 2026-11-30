// SPDX-License-Identifier: GPL-3.0-or-later

import { window } from '@kit.ArkUI';
import { Cover } from './CoverLoop';
import { LockFaults } from './LockFaults';

/** A window's privacy mode (the task view and screenshots show nothing of it), with CoverLoop's tries. */
export class PrivacyCover implements Cover {
  private win: window.Window;

  constructor(win: window.Window) {
    this.win = win;
  }

  async open(): Promise<void> {
    LockFaults.check('privacy');
    await this.win.setWindowPrivacyMode(true);
  }

  isClear(): boolean {
    return true;
  }

  async close(): Promise<void> {
    await this.win.setWindowPrivacyMode(false);
  }
}
