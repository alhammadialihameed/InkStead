// SPDX-License-Identifier: GPL-3.0-or-later

// Gate: every control the gate lists has a label a screen reader reads out.

import { afterEach, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { closeEditor, find, newNotebook, startApp } from './GateSupport';

/** The ids, without a label, among `ids`. */
async function unlabelled(driver: Driver, ids: string[]): Promise<string[]> {
  const out: string[] = [];
  for (const id of ids) {
    const c = await find(driver, id);
    const label = await c.getDescription();
    if (label.trim().length === 0) {
      out.push(id);
    }
  }
  return out;
}

export default function screenReaderLabelsTest() {
  describe('ScreenReaderLabels', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterEach(async () => {
      await closeEditor(driver);
    });

    it('theLibraryAndTheEditorControlsAreLabelled', 0, async () => {
      expect((await unlabelled(driver, ['newButton', 'openSettings'])).join(', ')).assertEqual('');
      await newNotebook(driver);
      expect((await unlabelled(driver, ['editorBack', 'togglePages', 'undo', 'redo'])).join(', ')).assertEqual('');
    });
  });
}
