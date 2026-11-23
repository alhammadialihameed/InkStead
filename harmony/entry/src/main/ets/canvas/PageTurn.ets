// SPDX-License-Identifier: GPL-3.0-or-later

// Rotating pages (PAG-28): how a turned page is shown, the core's `turn::PageTurn`. A page keeps its
// own coordinates; the editor draws it through toView and sends every touch through toPage before the
// core sees it.

/** An affine transform: x' = a x + c y + tx, y' = b x + d y + ty. */
export interface TurnMatrix {
  a: number;
  b: number;
  c: number;
  d: number;
  tx: number;
  ty: number;
}

export interface TurnPoint {
  x: number;
  y: number;
}

const IDENTITY: TurnMatrix = { a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0 };

/** 0, 90, 180 or 270 for any number of degrees. */
export function normalizeRotation(degrees: number): number {
  if (!Number.isFinite(degrees)) {
    return 0;
  }
  const quarters = Math.round(degrees / 90);
  return (((quarters % 4) + 4) % 4) * 90;
}

/** The rotation after `quarters` quarter turns, clockwise when positive. */
export function turnedRotation(rotation: number, quarters: number): number {
  return normalizeRotation(rotation + quarters * 90);
}

export class PageTurn {
  readonly rotation: number;
  readonly pageWidth: number;
  readonly pageHeight: number;

  constructor(rotation: number, pageWidth: number, pageHeight: number) {
    this.rotation = normalizeRotation(rotation);
    this.pageWidth = pageWidth;
    this.pageHeight = pageHeight;
  }

  isTurned(): boolean {
    return this.rotation !== 0;
  }

  /** The outline as shown: width and height swap at 90 and 270. */
  width(): number {
    return this.rotation % 180 === 0 ? this.pageWidth : this.pageHeight;
  }

  height(): number {
    return this.rotation % 180 === 0 ? this.pageHeight : this.pageWidth;
  }

  /** From page coordinates to the turned page as shown, origin top left. */
  toView(): TurnMatrix {
    const w = this.pageWidth;
    const h = this.pageHeight;
    switch (this.rotation) {
      case 90:
        return { a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0 };
      case 180:
        return { a: -1, b: 0, c: 0, d: -1, tx: w, ty: h };
      case 270:
        return { a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w };
      default:
        return IDENTITY;
    }
  }

  /** From the turned page as shown back to page coordinates: where a touch lands. */
  toPage(): TurnMatrix {
    const w = this.pageWidth;
    const h = this.pageHeight;
    switch (this.rotation) {
      case 90:
        return { a: 0, b: -1, c: 1, d: 0, tx: 0, ty: h };
      case 180:
        return { a: -1, b: 0, c: 0, d: -1, tx: w, ty: h };
      case 270:
        return { a: 0, b: 1, c: -1, d: 0, tx: w, ty: 0 };
      default:
        return IDENTITY;
    }
  }

  viewPoint(x: number, y: number): TurnPoint {
    return applyTurn(this.toView(), x, y);
  }

  pagePoint(x: number, y: number): TurnPoint {
    return applyTurn(this.toPage(), x, y);
  }
}

export function applyTurn(m: TurnMatrix, x: number, y: number): TurnPoint {
  return { x: m.a * x + m.c * y + m.tx, y: m.b * x + m.d * y + m.ty };
}

/** Icons for Rotate left and Rotate right, in the 24 vp grid of IconPaths. */
export class TurnIcons {
  static readonly left: string = 'M 4 11 A 8 8 0 1 1 6.3 16.7 M 4 5 L 4 11 L 10 11';
  static readonly right: string = 'M 20 11 A 8 8 0 1 0 17.7 16.7 M 20 5 L 20 11 L 14 11';
}
