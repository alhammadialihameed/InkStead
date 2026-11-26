// SPDX-License-Identifier: GPL-3.0-or-later

// Per device: the app laid out in the window it runs in (phone, tablet, a foldable folded, unfolded
// and half open), as on Android (WindowLayoutTest). The layout the width asks for (the sidebar from
// 840 vp, the tab bar below), no control cut off by the window or covered by another, and none on a
// fold that separates the screen. Controls in lists, grids and scroll views are left out: their rows
// pass under the edges. The same suite runs on every device; run with tools/gate/run-harmony.sh.

import { afterAll, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Component, Driver, ON } from '@kit.TestKit';
import { Rect } from '@ohos.UiTest';
import { display } from '@kit.ArkUI';
import { closeEditor, newNotebook, shows, startApp } from './GateSupport';

/** The width from which the app keeps its sidebar (Breakpoints.LG, design/app-frame.md). */
const SIDEBAR_FROM_VP = 840;
/** Overlaps smaller than this many px are rounding at the edges, not one control over another. */
const OVERLAP_PX = 4;
const SCROLLERS: string[] = ['List', 'Grid', 'Scroll', 'WaterFlow'];

class Window {
  widthPx: number = 0;
  heightPx: number = 0;
  density: number = 1;

  widthVp(): number {
    return this.widthPx / this.density;
  }

  toString(): string {
    return `${Math.round(this.widthVp())}×${Math.round(this.heightPx / this.density)} vp`;
  }
}

async function windowOf(driver: Driver): Promise<Window> {
  const w = new Window();
  const size = await driver.getDisplaySize();
  w.widthPx = size.x;
  w.heightPx = size.y;
  w.density = display.getDefaultDisplaySync().densityPixels;
  return w;
}

class Control {
  name: string = '';
  bounds: Rect;

  constructor(name: string, bounds: Rect) {
    this.name = name;
    this.bounds = bounds;
  }
}

function same(a: Rect, b: Rect): boolean {
  return a.left === b.left && a.top === b.top && a.right === b.right && a.bottom === b.bottom;
}

function contains(outer: Rect, inner: Rect): boolean {
  return outer.left <= inner.left && outer.top <= inner.top && outer.right >= inner.right && outer.bottom >= inner.bottom;
}

function overlap(a: Rect, b: Rect): number {
  const w = Math.min(a.right, b.right) - Math.max(a.left, b.left);
  const h = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
  return w > 0 && h > 0 ? Math.min(w, h) : 0;
}

async function nameOf(c: Component): Promise<string> {
  const id = await c.getId();
  if (id.length > 0) {
    return id;
  }
  const description = await c.getDescription();
  return description.length > 0 ? description : await c.getText();
}

/** The controls a finger can press on screen now, without the ones inside scrolling containers. */
async function controls(driver: Driver): Promise<Control[]> {
  const scrolled: Rect[] = [];
  for (const type of SCROLLERS) {
    const inside = await driver.findComponents(ON.clickable(true).within(ON.type(type)));
    for (const c of inside ?? []) {
      scrolled.push(await c.getBounds());
    }
  }
  const out: Control[] = [];
  for (const c of (await driver.findComponents(ON.clickable(true))) ?? []) {
    const r = await c.getBounds();
    if (r.right - r.left <= 0 || r.bottom - r.top <= 0 || scrolled.some((s: Rect) => same(s, r))) {
      continue;
    }
    out.push(new Control(await nameOf(c), r));
  }
  return out;
}

/** What is wrong with the controls on screen in `w`, one line each. */
async function problems(driver: Driver, w: Window): Promise<string[]> {
  const found = await controls(driver);
  const out: string[] = [];
  for (const c of found) {
    const r = c.bounds;
    if (r.left < 0 || r.top < 0 || r.right > w.widthPx || r.bottom > w.heightPx) {
      out.push(`${c.name} is cut off by the window (${w})`);
    }
  }
  for (let i = 0; i < found.length; i++) {
    for (let j = i + 1; j < found.length; j++) {
      const a = found[i].bounds;
      const b = found[j].bounds;
      if (contains(a, b) || contains(b, a)) {
        continue;
      }
      if (overlap(a, b) > OVERLAP_PX) {
        out.push(`${found[i].name} and ${found[j].name} cover each other (${w})`);
      }
    }
  }
  // A half-open foldable: nothing on the crease that separates the two halves.
  if (display.isFoldable() && display.getFoldStatus() === display.FoldStatus.FOLD_STATUS_HALF_FOLDED) {
    const crease = display.getCurrentFoldCreaseRegion().creaseRects;
    for (const c of found) {
      for (const f of crease) {
        const fold: Rect = { left: f.left, top: f.top, right: f.left + f.width, bottom: f.top + f.height };
        // A crease can be a line (0 px wide): reaching over it counts, touching it does not.
        if (c.bounds.left < fold.right && c.bounds.right > fold.left && c.bounds.top < fold.bottom && c.bounds.bottom > fold.top) {
          out.push(`${c.name} is on the fold (${w})`);
        }
      }
    }
  }
  return out;
}

export default function windowLayoutTest() {
  describe('WindowLayout', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await startApp(driver);
    });
    afterAll(async () => {
      await closeEditor(driver);
    });

    it('theLibraryHasTheLayoutItsWindowAsksFor', 0, async () => {
      const w = await windowOf(driver);
      const sidebar = w.widthVp() >= SIDEBAR_FROM_VP;
      expect(await shows(driver, 'sidebar')).assertEqual(sidebar);
      expect(await shows(driver, 'tabBar')).assertEqual(!sidebar);
    });

    it('noLibraryControlIsCutOffCoveredOrOnTheFold', 0, async () => {
      const w = await windowOf(driver);
      expect((await problems(driver, w)).join('\n')).assertEqual('');
    });

    it('noEditorControlIsCutOffCoveredOrOnTheFold', 0, async () => {
      await newNotebook(driver);
      const w = await windowOf(driver);
      expect((await problems(driver, w)).join('\n')).assertEqual('');
      await closeEditor(driver);
    });
  });
}
