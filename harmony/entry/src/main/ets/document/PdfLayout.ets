// SPDX-License-Identifier: GPL-3.0-or-later

import { DocRect, DocSize } from 'libinkstead_ohos.so';
import { clampZoom } from './DocModel';

// Geometry of the continuous PDF view (DOC-01 step 6, DOC-14): pages stacked top to bottom in
// "layout points", each page centered, its extra margin (DOC-05) on its right. The view shows
// the layout at `scale` vp per point, scrolled by (scrollX, scrollY) layout points. One viewport
// canvas draws whatever is visible, so memory does not grow with zoom or page count. Pure.

/** Gap between pages and padding around them, in vp at any zoom. */
export const PAGE_GAP_VP = 12;
export const SIDE_PAD_VP = 12;

export class PageBox {
  page: number;
  /** Left of the page itself (the margin follows on its right), layout points. */
  x: number;
  y: number;
  width: number;
  height: number;
  margin: number;

  constructor(page: number, x: number, y: number, width: number, height: number, margin: number) {
    this.page = page;
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
    this.margin = margin;
  }
}

export class PagePoint {
  page: number;
  /** Page points, origin top left of the page; x beyond the width is in the margin. */
  x: number;
  y: number;

  constructor(page: number, x: number, y: number) {
    this.page = page;
    this.x = x;
    this.y = y;
  }
}

export class PdfLayout {
  boxes: PageBox[] = [];
  /** Widest page plus margin. */
  width: number = 595.28;
  height: number = 0;
  // View
  viewW: number = 0;
  viewH: number = 0;
  zoom: number = 1;
  private sizes: DocSize[] = [];
  private margins: number[] = [];
  scrollX: number = 0;
  scrollY: number = 0;

  /** Lays the pages out again (on open, and when a margin changes). Keeps the top page in view. */
  setPages(sizes: DocSize[], margins: number[]): void {
    this.sizes = sizes;
    this.margins = margins;
    const anchor = this.topVisiblePage();
    const anchorBox = anchor >= 0 && anchor < this.boxes.length ? this.boxes[anchor] : undefined;
    const into = anchorBox === undefined ? 0 : this.scrollY - anchorBox.y;
    let widest = 0;
    for (let i = 0; i < sizes.length; i++) {
      widest = Math.max(widest, sizes[i].width + Math.max(0, i < margins.length ? margins[i] : 0));
    }
    this.width = widest > 0 ? widest : 595.28;
    this.boxes = [];
    const gap = this.gapPt();
    let y = gap;
    for (let i = 0; i < sizes.length; i++) {
      const m = Math.max(0, i < margins.length ? margins[i] : 0);
      const total = sizes[i].width + m;
      this.boxes.push(new PageBox(i, (this.width - total) / 2, y, sizes[i].width, sizes[i].height, m));
      y += sizes[i].height + gap;
    }
    this.height = y;
    if (anchorBox !== undefined && anchor < this.boxes.length) {
      this.scrollY = this.boxes[anchor].y + into;
    }
    this.clamp();
  }

  setView(w: number, h: number): void {
    const widthChanged = w !== this.viewW;
    this.viewW = w;
    this.viewH = h;
    if (widthChanged && this.sizes.length > 0) {
      // The gaps between pages are fixed in vp, so they change in points with the width.
      this.setPages(this.sizes, this.margins);
      return;
    }
    this.clamp();
  }

  /** vp per layout point when the width fits the view. */
  fitScale(): number {
    const usable = Math.max(1, this.viewW - 2 * SIDE_PAD_VP);
    return usable / Math.max(1, this.width);
  }

  scale(): number {
    return this.fitScale() * this.zoom;
  }

  gapPt(): number {
    return PAGE_GAP_VP / Math.max(0.01, this.fitScale());
  }

  /** Layout point to view vp. */
  toViewX(x: number): number {
    return (x - this.scrollX) * this.scale() + this.originX();
  }

  toViewY(y: number): number {
    return (y - this.scrollY) * this.scale();
  }

  /** Left padding: centers the layout while it is narrower than the view. */
  originX(): number {
    const w = this.width * this.scale();
    return w < this.viewW ? (this.viewW - w) / 2 : 0;
  }

  toLayoutX(vx: number): number {
    return (vx - this.originX()) / this.scale() + this.scrollX;
  }

  toLayoutY(vy: number): number {
    return vy / this.scale() + this.scrollY;
  }

  /** The page (with its margin) under a view point, or undefined in the gaps. */
  hit(vx: number, vy: number, slopVp: number): PagePoint | undefined {
    const x = this.toLayoutX(vx);
    const y = this.toLayoutY(vy);
    const slop = slopVp / this.scale();
    for (const b of this.boxes) {
      if (y >= b.y - slop && y <= b.y + b.height + slop && x >= b.x - slop && x <= b.x + b.width + b.margin + slop) {
        return new PagePoint(b.page, x - b.x, y - b.y);
      }
    }
    return undefined;
  }

  /** A view point in the coordinates of a given page (for strokes that leave their page). */
  onPage(page: number, vx: number, vy: number): PagePoint {
    const b = this.boxes[page];
    return new PagePoint(page, this.toLayoutX(vx) - b.x, this.toLayoutY(vy) - b.y);
  }

  /** Pages that intersect the view, top to bottom. */
  visiblePages(): number[] {
    const top = this.scrollY;
    const bottom = this.scrollY + this.viewH / this.scale();
    const out: number[] = [];
    // Binary search for the first page that ends below the top.
    let lo = 0;
    let hi = this.boxes.length - 1;
    while (lo < hi) {
      const mid = Math.floor((lo + hi) / 2);
      if (this.boxes[mid].y + this.boxes[mid].height < top) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    for (let i = lo; i < this.boxes.length && this.boxes[i].y <= bottom; i++) {
      out.push(i);
    }
    return out;
  }

  topVisiblePage(): number {
    const v = this.visiblePages();
    return v.length > 0 ? v[0] : -1;
  }

  /** The page under the middle of the view, for the page number in the title bar. */
  currentPage(): number {
    if (this.boxes.length === 0) {
      return 0;
    }
    const mid = this.scrollY + this.viewH / 2 / this.scale();
    for (const b of this.boxes) {
      if (mid <= b.y + b.height + this.gapPt() / 2) {
        return b.page;
      }
    }
    return this.boxes.length - 1;
  }

  /** The part of a page that is in view, in page points (for tiles). */
  visibleRect(page: number): DocRect | undefined {
    const b = this.boxes[page];
    if (b === undefined) {
      return undefined;
    }
    const x0 = Math.max(0, this.toLayoutX(0) - b.x);
    const y0 = Math.max(0, this.scrollY - b.y);
    const x1 = Math.min(b.width, this.toLayoutX(this.viewW) - b.x);
    const y1 = Math.min(b.height, this.scrollY + this.viewH / this.scale() - b.y);
    if (x1 <= x0 || y1 <= y0) {
      return undefined;
    }
    return { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
  }

  scrollBy(dxVp: number, dyVp: number): void {
    this.scrollX += dxVp / this.scale();
    this.scrollY += dyVp / this.scale();
    this.clamp();
  }

  /** Zoom around a view point, which stays where it is. */
  zoomAround(newZoom: number, vx: number, vy: number): void {
    const lx = this.toLayoutX(vx);
    const ly = this.toLayoutY(vy);
    this.zoom = clampZoom(newZoom);
    this.scrollX = lx - (vx - this.originX()) / this.scale();
    this.scrollY = ly - vy / this.scale();
    this.clamp();
  }

  /** Puts the top of a page (or a point on it) at the top of the view. */
  scrollToPage(page: number, yOnPage: number): void {
    const b = this.boxes[Math.max(0, Math.min(this.boxes.length - 1, page))];
    if (b === undefined) {
      return;
    }
    this.scrollY = b.y + Math.max(0, yOnPage) - this.gapPt();
    this.clamp();
  }

  clamp(): void {
    const s = this.scale();
    const visibleW = this.viewW / s;
    const visibleH = this.viewH / s;
    const maxX = Math.max(0, this.width - visibleW);
    this.scrollX = this.width * s <= this.viewW ? 0 : Math.max(0, Math.min(maxX, this.scrollX));
    const maxY = Math.max(0, this.height - visibleH);
    this.scrollY = Math.max(0, Math.min(maxY, this.scrollY));
  }
}
