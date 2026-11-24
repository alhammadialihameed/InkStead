// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { PageSummary } from 'libinkstead_ohos.so';
import { PageTurn, turnedRotation } from '../main/ets/canvas/PageTurn';
import { StubLibrary } from '../main/ets/core/StubCore';
import { EditorController } from '../main/ets/editor/EditorController';

/**
 * Rotating pages on HarmonyOS (docs/spec/tools/rotate-pages.md): Rotate right turns every selected page
 * (T1), a turned portrait page shows as landscape (T2), a touch lands in page coordinates (T3), and
 * turning back undoes it (T4).
 */
export default function pageRotateTest() {
  describe('PageRotate', () => {
    const near = (a: number, b: number): boolean => Math.abs(a - b) < 0.01;

    it('rotateRightTurnsEverySelectedPage', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('Lab').id)).assertTrue();
      controller.addPage(1, 'grid');
      const ids = controller.pages.map((p: PageSummary) => p.id);
      controller.rotatePages([ids[1]], 1);
      expect(controller.rotatePages(ids, 1).length).assertEqual(2);
      expect(controller.pages[0].rotation ?? 0).assertEqual(90);
      expect(controller.pages[1].rotation ?? 0).assertEqual(180);
      // A whole turn changes nothing.
      expect(controller.rotatePages(ids, 4).length).assertEqual(0);
    });

    it('aTurnedPortraitPageShowsAsLandscape', 0, () => {
      const t = new PageTurn(90, 595.28, 841.89);
      expect(near(t.width(), 841.89)).assertTrue();
      expect(near(t.height(), 595.28)).assertTrue();
      expect(new PageTurn(-90, 1, 1).rotation).assertEqual(270);
      expect(turnedRotation(270, 1)).assertEqual(0);
    });

    it('aTouchLandsInPageCoordinates', 0, () => {
      for (const r of [0, 90, 180, 270]) {
        const t = new PageTurn(r, 595.28, 841.89);
        for (const p of [[0, 0], [100, 200], [595.28, 841.89]]) {
          const v = t.viewPoint(p[0], p[1]);
          const back = t.pagePoint(v.x, v.y);
          expect(near(back.x, p[0]) && near(back.y, p[1])).assertTrue();
        }
      }
      // Turned right, the page's top left corner shows at the top right.
      const right = new PageTurn(90, 595.28, 841.89).viewPoint(0, 0);
      expect(near(right.x, 841.89) && near(right.y, 0)).assertTrue();
    });

    it('aTurnedPageGetsANewThumbnail', 0, () => {
      // A turn does not change a page's modification time: its thumbnail is made again anyway (#393).
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('Lab').id)).assertTrue();
      const id = controller.pages[0].id;
      const before = controller.thumbnailVersion(id);
      controller.rotatePages([id], 1);
      expect(controller.thumbnailVersion(id) > before).assertTrue();
    });

    it('undoTurnsThePagesBack', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('Lab').id)).assertTrue();
      const id = controller.pages[0].id;
      const turned = controller.rotatePages([id], -1);
      expect(controller.pages[0].rotation ?? 0).assertEqual(270);
      controller.rotatePages(turned, 1);
      expect(controller.pages[0].rotation ?? 0).assertEqual(0);
    });
  });
}
