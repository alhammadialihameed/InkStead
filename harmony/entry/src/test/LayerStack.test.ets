// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CoverLoop } from '../main/ets/encryption/CoverLoop';
import { LayerHost, LayerStack } from '../main/ets/encryption/LayerStack';

/** The dialogs on screen, by number. Steps can fail, wait, or lose a layer. */
class FakeHost implements LayerHost<number> {
  onScreen: number[] = [];
  /** The most that were missing at once: false means that the app was never uncovered. */
  uncovered: boolean = false;
  failShow: number = 0;
  failHide: number = 0;
  /** As a window that is made, and then can't be filled or shown. */
  failAfterMade: number = 0;
  /** A hide that closes the layer, but says it failed. */
  failHideButClose: boolean = false;
  holdShow: boolean = false;
  watching: boolean = false;
  private next: number = 1;
  private lostEarly: Set<number> = new Set();
  private gones: Map<number, () => void> = new Map();
  private release: () => void = () => {
  };

  async show(gone: () => void, made: (layer: number) => void): Promise<number> {
    const layer = this.next++;
    this.gones.set(layer, gone);
    if (this.failAfterMade > 0) {
      this.failAfterMade--;
      made(layer);
      this.onScreen.push(layer);
      throw new Error('made, but not shown');
    }
    if (this.holdShow) {
      await new Promise<void>((resolve: () => void) => {
        this.release = () => resolve();
      });
    }
    if (this.failShow > 0) {
      this.failShow--;
      throw new Error('not shown');
    }
    if (!this.lostEarly.has(layer)) {
      this.onScreen.push(layer);
    }
    return layer;
  }

  async hide(layer: number): Promise<void> {
    if (this.failHide > 0) {
      this.failHide--;
      throw new Error('not hidden');
    }
    this.lose(layer);
    if (this.failHideButClose) {
      this.failHideButClose = false;
      throw new Error('hidden after all');
    }
  }

  finishShow(): void {
    this.holdShow = false;
    this.release();
  }

  /** It goes away, whoever closed it, also before show() ended. */
  lose(layer: number): void {
    this.lostEarly.add(layer);
    this.onScreen = this.onScreen.filter((l: number) => l !== layer);
    if (this.watching && this.onScreen.length === 0) {
      this.uncovered = true;
    }
    this.gones.get(layer)?.();
  }
}

async function later(): Promise<void> {
  await new Promise<void>((resolve: () => void) => {
    setTimeout(() => resolve(), 20);
  });
}

/** A window's layer with its loop, as LockCovers makes them. */
class Stack {
  host: FakeHost = new FakeHost();
  layers: LayerStack<number> = new LayerStack<number>(this.host);
  loop: CoverLoop = new CoverLoop(this.layers, 1);
  lost: number = 0;

  constructor() {
    this.layers.onLost = () => {
      this.lost++;
      this.loop.lost();
    };
  }
}

/** No lock layer stays behind, and none goes missing unnoticed (UI-26). */
export default function layerStackTest() {
  describe('LayerStack', () => {
    it('goingToTheTopNeverUncoversAndLeavesOne', 0, async () => {
      const s = new Stack();
      await s.loop.want(true);
      s.host.watching = true;
      await Promise.all([s.layers.raise(), s.layers.raise()]);
      await s.layers.raise();
      expect(s.host.onScreen.length).assertEqual(1);
      expect(s.host.uncovered).assertFalse();
      expect(s.lost).assertEqual(0);
      s.host.watching = false;
      await s.loop.want(false);
      expect(s.host.onScreen.length).assertEqual(0);
      expect(s.lost).assertEqual(0);
    });

    it('anOldLayerThatCouldNotCloseGoesWithTheUnlock', 0, async () => {
      const s = new Stack();
      await s.loop.want(true);
      s.host.failHide = 1;
      await s.layers.raise();
      expect(s.host.onScreen.length).assertEqual(2);
      await s.loop.want(false);
      expect(s.host.onScreen.length).assertEqual(0);
      expect(s.loop.isOpen()).assertFalse();
    });

    it('theLayerIsOpenUntilEachOneHasReallyClosed', 0, async () => {
      const s = new Stack();
      await s.loop.want(true);
      s.host.failHide = 1;
      await s.layers.raise();
      // Each try to close fails, for all layers.
      s.host.failHide = 100;
      await s.loop.want(false);
      expect(s.loop.isOpen()).assertTrue();
      expect(s.layers.count()).assertEqual(2);
      // It locks again, and unlocks: none stays.
      await s.loop.want(true);
      s.host.failHide = 0;
      await s.loop.want(false);
      expect(s.host.onScreen.length).assertEqual(0);
      expect(s.layers.count()).assertEqual(0);
    });

    it('lockingAgainWhileItGoesToTheTopKeepsItCovered', 0, async () => {
      const s = new Stack();
      await s.loop.want(true);
      s.host.holdShow = true;
      const raising = s.layers.raise();
      await later();
      // Unlocked and locked again while the new one is still opening.
      s.loop.want(false);
      const last = s.loop.want(true);
      s.host.finishShow();
      await raising;
      await last;
      await later();
      expect(s.loop.isOpen()).assertTrue();
      expect(s.host.onScreen.length).assertEqual(1);
      await s.loop.want(false);
      expect(s.host.onScreen.length).assertEqual(0);
    });

    it('aLayerThatGoesAwayByItselfComesBackWhileLocked', 0, async () => {
      const s = new Stack();
      await s.loop.want(true);
      s.host.lose(s.host.onScreen[0]);
      expect(s.lost).assertEqual(1);
      expect(s.loop.isOpen()).assertFalse();
      await later();
      expect(s.loop.isOpen()).assertTrue();
      expect(s.host.onScreen.length).assertEqual(1);
      // After the unlock, an old layer's event opens nothing.
      const old = s.host.onScreen[0];
      await s.loop.want(false);
      s.host.lose(old);
      await later();
      expect(s.host.onScreen.length).assertEqual(0);
      expect(s.lost).assertEqual(1);
    });

    it('aLayerThatGoesAwayWhileItOpensIsTriedAgain', 0, async () => {
      const s = new Stack();
      s.host.holdShow = true;
      const opening = s.loop.want(true);
      await later();
      s.host.lose(1);
      s.host.finishShow();
      await opening;
      expect(s.loop.isOpen()).assertTrue();
      expect(s.layers.count()).assertEqual(1);
    });

    it('theOldLayerStaysWhenTheNewOneGoesAwayOrFails', 0, async () => {
      for (const fails of [true, false]) {
        const s = new Stack();
        await s.loop.want(true);
        s.host.watching = true;
        if (fails) {
          s.host.failShow = 1;
          await s.layers.raise();
        } else {
          s.host.holdShow = true;
          const raising = s.layers.raise();
          await later();
          s.host.lose(2);
          s.host.finishShow();
          await raising;
        }
        await later();
        // Told, because something can be above it, and tried again.
        expect(s.lost >= 1).assertTrue();
        expect(s.host.uncovered).assertFalse();
        expect(s.loop.isOpen()).assertTrue();
        s.host.watching = false;
        await s.loop.want(false);
      }
    });

    it('oneThatWasMadeButNotShownIsClosedAgainAndNeverStays', 0, async () => {
      const s = new Stack();
      // It can't be closed right away either.
      s.host.failAfterMade = 1;
      s.host.failHide = 1;
      await s.loop.want(true);
      expect(s.loop.isOpen()).assertTrue();
      expect(s.host.onScreen.length).assertEqual(1);
      expect(s.layers.count()).assertEqual(1);
      // Only such ones: they don't count as a cover, and go with the unlock.
      const broken = new Stack();
      broken.host.failAfterMade = 5;
      broken.host.failHide = 5;
      await broken.loop.want(true);
      expect(broken.loop.isOpen()).assertFalse();
      expect(broken.layers.count()).assertEqual(5);
      await broken.layers.raise();
      expect(broken.lost).assertEqual(0);
      expect(broken.layers.count()).assertEqual(5);
      await broken.loop.want(false);
      expect(broken.host.onScreen.length).assertEqual(0);
      expect(broken.loop.isDone(false)).assertTrue();
      expect(s.lost).assertEqual(0);
    });

    it('aLayerThatClosedAllTheSameIsNotKept', 0, async () => {
      const s = new Stack();
      await s.loop.want(true);
      s.host.failHideButClose = true;
      await s.loop.want(false);
      expect(s.loop.isOpen()).assertFalse();
      expect(s.layers.count()).assertEqual(0);
      expect(s.lost).assertEqual(0);
    });
  });
}
