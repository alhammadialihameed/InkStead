// SPDX-License-Identifier: GPL-3.0-or-later

/** Widths are in pt on the page; the zoom window keeps its frame there too. */
const PT_PER_MM: number = 72 / 25.4;

/** The reach of the frame's corner handle on the page view, in vp (a 48 vp target around it). */
export const ZOOM_HANDLE_VP: number = 24;

/**
 * What a finger at page (x, y) does to the frame [x, y, width, height]: 'resize' on its corner
 * handle (within `reach` pt), 'move' inside it, '' elsewhere or when there is no frame.
 */
export function zoomFrameHit(frame: number[], x: number, y: number, reach: number): string {
  if (frame.length !== 4) {
    return '';
  }
  if (Math.hypot(x - (frame[0] + frame[2]), y - (frame[1] + frame[3])) <= reach) {
    return 'resize';
  }
  return x >= frame[0] && x <= frame[0] + frame[2] && y >= frame[1] && y <= frame[1] + frame[3] ? 'move' : '';
}

/** The zoom window's frame on the page, in page pt. */
export class ZoomFrame {
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;

  constructor(x: number, y: number, width: number, height: number) {
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
  }

  get right(): number {
    return this.x + this.width;
  }

  get bottom(): number {
    return this.y + this.height;
  }
}

/** The page-to-area transform of the writing area: area = page × scale + offset. */
export class ZoomTransform {
  scale: number = 1;
  dx: number = 0;
  dy: number = 0;

  constructor(scale: number, dx: number, dy: number) {
    this.scale = scale;
    this.dx = dx;
    this.dy = dy;
  }

  /** A point in the writing area (px) on the page (pt). */
  toPageX(areaX: number): number {
    return (areaX - this.dx) / this.scale;
  }

  toPageY(areaY: number): number {
    return (areaY - this.dy) / this.scale;
  }
}

/**
 * The zoom window of PEN-26, as Android's ZoomWindow: a `frame` on the page, shown magnified in a
 * writing area at the bottom of the screen. Strokes in the area land in the frame at page scale,
 * because the area is just a second view of the page with a fixed transform. When the pen nears the
 * end of the area the frame moves on, and at the end of a line it goes to the start of the next
 * one; in right-to-left writing it runs the other way. Pure, for the tests.
 */
export class ZoomWindow {
  frame: ZoomFrame = new ZoomFrame(0, 0, 0, 0);
  pageWidth: number = 0;
  pageHeight: number = 0;
  rtl: boolean = false;
  margin: number = 15 * PT_PER_MM;

  constructor(frame: ZoomFrame, pageWidth: number, pageHeight: number, rtl: boolean = false,
    margin: number = 15 * PT_PER_MM) {
    this.frame = frame;
    this.pageWidth = pageWidth;
    this.pageHeight = pageHeight;
    this.rtl = rtl;
    this.margin = margin;
  }

  /**
   * A frame for an area of `areaW` by `areaH` px at `magnification` times the page view scale
   * `viewScale`, starting at the top margin (at the trailing side in right-to-left writing).
   */
  static start(pageWidth: number, pageHeight: number, areaW: number, areaH: number, viewScale: number,
    magnification: number, rtl: boolean): ZoomWindow {
    const scale = Math.max(0.01, viewScale * magnification);
    const w = Math.min(areaW / scale, pageWidth);
    const h = Math.min(areaH / scale, pageHeight);
    const margin = 15 * PT_PER_MM;
    const x = rtl ? pageWidth - margin - w : margin;
    return new ZoomWindow(new ZoomFrame(Math.max(0, x), margin, w, h), pageWidth, pageHeight, rtl, margin);
  }

  /** The page-to-area transform for an area of `areaW` by `areaH` px. */
  transform(areaW: number, areaH: number): ZoomTransform {
    const scale = Math.min(areaW / Math.max(1, this.frame.width), areaH / Math.max(1, this.frame.height));
    return new ZoomTransform(scale, -this.frame.x * scale, -this.frame.y * scale);
  }

  /** True when a pen at page x `penX` reached the trailing quarter of the frame, so it should advance. */
  nearEnd(penX: number): boolean {
    return this.rtl ? penX < this.frame.x + this.frame.width * 0.25 :
      penX > this.frame.x + this.frame.width * 0.75;
  }

  /** Moves on by half a frame; at the page edge it goes to the next line. */
  advance(): ZoomWindow {
    const step = this.frame.width * 0.5;
    if (this.rtl) {
      if (this.frame.x - step < this.margin) {
        return this.newLine();
      }
      return this.withFrame(new ZoomFrame(this.frame.x - step, this.frame.y, this.frame.width, this.frame.height));
    }
    if (this.frame.right + step > this.pageWidth - this.margin) {
      return this.newLine();
    }
    return this.withFrame(new ZoomFrame(this.frame.x + step, this.frame.y, this.frame.width, this.frame.height));
  }

  /** The start of the next line, one frame height down; it stays on the last line at the bottom. */
  newLine(): ZoomWindow {
    const x = this.rtl ? this.pageWidth - this.margin - this.frame.width : this.margin;
    const y = Math.min(this.frame.y + this.frame.height, this.pageHeight - this.frame.height);
    return this.withFrame(new ZoomFrame(Math.max(0, x), Math.max(0, y), this.frame.width, this.frame.height));
  }

  /** Back by half a frame (Move back); off at the start of the page. */
  back(): ZoomWindow {
    const step = this.frame.width * 0.5;
    const x = this.rtl ? Math.min(this.pageWidth - this.margin - this.frame.width, this.frame.x + step) :
      Math.max(this.margin, this.frame.x - step);
    return this.withFrame(new ZoomFrame(x, this.frame.y, this.frame.width, this.frame.height));
  }

  /** Whether Move back can go anywhere: not at the start of the first line. */
  canGoBack(): boolean {
    const atLineStart = this.rtl ? this.frame.x >= this.pageWidth - this.margin - this.frame.width - 0.5 :
      this.frame.x <= this.margin + 0.5;
    return !atLineStart || this.frame.y > this.margin + 0.5;
  }

  /** True when the frame sits on the last line of the page (the app then offers a new page). */
  onLastLine(): boolean {
    return this.frame.bottom >= this.pageHeight - 0.5;
  }

  /** Moves the frame with a finger, kept on the page. */
  moveTo(x: number, y: number): ZoomWindow {
    return this.withFrame(new ZoomFrame(Math.min(Math.max(0, x), this.pageWidth - this.frame.width),
      Math.min(Math.max(0, y), this.pageHeight - this.frame.height), this.frame.width, this.frame.height));
  }

  /** Resizes from the corner, keeping the area's aspect ratio (width over height), at least 20 mm wide. */
  resize(width: number, aspect: number): ZoomWindow {
    const w = Math.min(Math.max(20 * PT_PER_MM, width), this.pageWidth);
    return this.withFrame(new ZoomFrame(this.frame.x, this.frame.y, w, w / Math.max(0.01, aspect)));
  }

  private withFrame(frame: ZoomFrame): ZoomWindow {
    return new ZoomWindow(frame, this.pageWidth, this.pageHeight, this.rtl, this.margin);
  }
}
