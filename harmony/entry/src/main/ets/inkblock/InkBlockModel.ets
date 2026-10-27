// SPDX-License-Identifier: GPL-3.0-or-later

import { Affine, InkLibrary, InkPage, InkPoint, PageChange, StrokeStyle, StrokeView } from 'libinkstead_ohos.so';
import { CanvasLibrary, canvasLibraryOf, changeM4, PageChangeM4 } from '../canvas/CanvasApi';
import { InkHost } from '../canvas/CanvasInput';
import { CanvasSession } from '../canvas/CanvasSession';

// A handwriting block in a Markdown note (MD-18, the M4 side of the contract in PARALLEL-RULES):
// one ink page in `_ink/<name>.inkj` whose save also rewrites the `.svg` the note embeds. This
// holds the page, saves 1 s after the last change and grows the block when ink comes near its
// bottom. No UI, so it runs in the Node tests against the stub.

/** MD-18: the SVG is written this long after the last stroke. */
export const BLOCK_SAVE_MS = 1000;
/** Ink within this distance of the bottom edge grows the block by GROW_STEP_PT. */
export const GROW_ZONE_PT = 48;
export const GROW_STEP_PT = 120;
export const MIN_BLOCK_H = 80;
export const MAX_BLOCK_H = 4000;

export class InkBlockModel implements InkHost {
  strokes: StrokeView[] = [];
  canvas: CanvasSession = new CanvasSession();
  page: InkPage | undefined = undefined;
  inkjPath: string = '';
  width: number = 600;
  height: number = 300;
  error: string = '';
  saveDelayMs: number = BLOCK_SAVE_MS;

  /** Strokes or the size changed: redraw. */
  onChanged: () => void = () => {
  };
  /** The SVG was written. */
  onSaved: () => void = () => {
  };

  private lib: CanvasLibrary | undefined = undefined;
  private saveTimer: number = -1;
  private dirty: boolean = false;

  constructor() {
    this.canvas.onChange = (change: PageChangeM4) => this.merged(change);
    this.canvas.onError = (what: string, e: Error) => {
      this.error = `${what}: ${e.message}`;
    };
  }

  open(library: InkLibrary, inkjPath: string): boolean {
    this.inkjPath = inkjPath;
    this.lib = canvasLibraryOf(library);
    const lib = this.lib;
    if (lib === undefined) {
      this.error = 'no ink blocks in this core';
      return false;
    }
    try {
      const page = lib.openInkBlock(inkjPath);
      this.page = page;
      const summary = page.summary();
      this.width = summary.width > 0 ? summary.width : this.width;
      this.height = summary.height > 0 ? summary.height : this.height;
      this.strokes = page.strokes();
      this.canvas.attachPage(page, summary);
      return true;
    } catch (e) {
      this.error = (e as Error).message;
      this.page = undefined;
      return false;
    }
  }

  close(): void {
    this.saveNow();
    this.canvas.detach();
    this.page = undefined;
  }

  get canUndo(): boolean {
    return this.page !== undefined && this.page.canUndo();
  }

  get canRedo(): boolean {
    return this.page !== undefined && this.page.canRedo();
  }

  // InkHost (the M1 calls, used when the core has no M4 canvas)

  addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView | undefined {
    const page = this.page;
    if (page === undefined || points.length === 0) {
      return undefined;
    }
    try {
      const v = page.addStroke(style, points);
      this.strokes.push(v);
      this.edited();
      return v;
    } catch (e) {
      this.error = (e as Error).message;
      return undefined;
    }
  }

  erase(path: InkPoint[], radius: number, partial: boolean): void {
    const page = this.page;
    if (page !== undefined && path.length > 0) {
      this.apply(partial ? page.erasePartial(path, radius) : page.eraseStrokesAt(path, radius));
    }
  }

  selectLasso(polygon: number[]): string[] {
    return this.page === undefined || polygon.length < 6 ? [] : this.page.selectLasso(polygon);
  }

  transform(ids: string[], m: Affine): string[] {
    if (this.page === undefined || ids.length === 0) {
      return ids;
    }
    const change = this.page.transform(ids, m);
    this.apply(change);
    return change.added.map((s: StrokeView) => s.id);
  }

  deleteStrokes(ids: string[]): void {
    if (this.page !== undefined && ids.length > 0) {
      this.apply(this.page.delete(ids));
    }
  }

  undo(): void {
    if (this.page !== undefined) {
      this.apply(this.page.undo());
    }
  }

  redo(): void {
    if (this.page !== undefined) {
      this.apply(this.page.redo());
    }
  }

  // Size

  /** Grows the block when ink ends near its bottom edge (MD-18). True when it grew. */
  growFor(bottomY: number): boolean {
    if (bottomY < this.height - GROW_ZONE_PT || this.height >= MAX_BLOCK_H) {
      return false;
    }
    this.resize(this.height + GROW_STEP_PT);
    return true;
  }

  /** Sets the height (the resize handle); never cuts off ink. */
  resize(height: number): void {
    let lowest = 0;
    for (const s of this.strokes) {
      lowest = Math.max(lowest, s.bbox.y + s.bbox.height);
    }
    for (const o of this.canvas.objects) {
      lowest = Math.max(lowest, o.y + Math.max(o.h, 24));
    }
    const h = Math.round(Math.max(MIN_BLOCK_H, lowest + 8, Math.min(MAX_BLOCK_H, height)));
    if (h === this.height) {
      return;
    }
    this.height = h;
    const lib = this.lib;
    if (lib !== undefined) {
      try {
        lib.setInkBlockSize(this.inkjPath, this.width, h);
      } catch (e) {
        this.error = (e as Error).message;
      }
    }
    this.edited();
  }

  /** The lowest point of the ink, for growing after a stroke. */
  inkBottom(): number {
    let lowest = 0;
    for (const s of this.strokes) {
      lowest = Math.max(lowest, s.bbox.y + s.bbox.height);
    }
    return lowest;
  }

  // Saving

  saveNow(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    if (!this.dirty || this.page === undefined) {
      return;
    }
    try {
      this.page.save();
      this.dirty = false;
      this.onSaved();
    } catch (e) {
      this.error = (e as Error).message;
    }
  }

  get unsaved(): boolean {
    return this.dirty;
  }

  private apply(change: PageChange): void {
    this.merged(changeM4(change));
  }

  private merged(change: PageChangeM4): void {
    if (this.page !== undefined) {
      this.strokes = this.page.strokes();
    }
    if (change.added.length > 0 || change.removed.length > 0 || change.addedObjects.length > 0 ||
      change.removedObjects.length > 0) {
      this.canvas.mergeObjects(change);
      this.edited();
    } else {
      this.onChanged();
    }
  }

  private edited(): void {
    this.dirty = true;
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.saveNow();
    }, this.saveDelayMs);
    this.onChanged();
  }
}
