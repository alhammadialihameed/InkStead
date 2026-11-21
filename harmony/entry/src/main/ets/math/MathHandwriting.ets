// SPDX-License-Identifier: GPL-3.0-or-later

import { ThemeColors } from '../design/Tokens';

// The handwriting a formula is read from, as the math sheet shows it (Formula T1 and T3, #171): the
// strokes' outlines filled in the theme's ink on the sheet's own color, drawn as paths on a canvas
// at the screen's density, so they are sharp at every scale. The same as the iPad and Android sheet.

/** The tallest the preview gets, in vp. */
export const HANDWRITING_MAX_HEIGHT = 96;
/** The margin around the strokes, in vp. */
export const HANDWRITING_MARGIN = 4;

/** The bounds x, y, width, height of closed outlines (x0, y0, x1, y1, ... in pt); [] for none. */
export function handwritingBounds(outlines: number[][]): number[] {
  let x0 = Number.MAX_VALUE;
  let y0 = Number.MAX_VALUE;
  let x1 = -Number.MAX_VALUE;
  let y1 = -Number.MAX_VALUE;
  for (const o of outlines) {
    for (let i = 0; i + 1 < o.length; i += 2) {
      x0 = Math.min(x0, o[i]);
      y0 = Math.min(y0, o[i + 1]);
      x1 = Math.max(x1, o[i]);
      y1 = Math.max(y1, o[i + 1]);
    }
  }
  return x1 > x0 && y1 > y0 ? [x0, y0, x1 - x0, y1 - y0] : [];
}

/**
 * The preview's size [width, height] in vp for strokes within `bounds`, at most `maxWidth` wide and
 * 96 tall, keeping their proportions, with the margin; [] for no strokes. Small writing grows at
 * most 1.5 times.
 */
export function handwritingSize(bounds: number[], maxWidth: number): number[] {
  if (bounds.length < 4 || bounds[2] <= 0 || bounds[3] <= 0) {
    return [];
  }
  const m = HANDWRITING_MARGIN * 2;
  const fit = Math.min((maxWidth - m) / bounds[2], (HANDWRITING_MAX_HEIGHT - m) / bounds[3], 1.5);
  return [Math.ceil(bounds[2] * fit + m), Math.ceil(bounds[3] * fit + m)];
}

/**
 * How page pt map into a `w` by `h` vp preview less the margin, centred: [scale, dx, dy], so that
 * a point is at (x * scale + dx, y * scale + dy).
 */
export function handwritingTransform(bounds: number[], w: number, h: number): number[] {
  if (bounds.length < 4) {
    return [1, 0, 0];
  }
  const m = HANDWRITING_MARGIN;
  const fit = Math.min((w - 2 * m) / Math.max(1, bounds[2]), (h - 2 * m) / Math.max(1, bounds[3]));
  return [fit, (w - bounds[2] * fit) / 2 - bounds[0] * fit, (h - bounds[3] * fit) / 2 - bounds[1] * fit];
}

/** The ink of the preview: the theme's text color, never a fixed white or black (T3). */
export function handwritingInk(colors: ThemeColors): string {
  return colors.onSurface;
}

/** The preview itself: the outlines filled in `ink` on a clear canvas, so the sheet shows around them. */
@Component
export struct HandwritingPreview {
  @Prop @Watch('draw') outlines: number[][] = [];
  @Prop @Watch('draw') ink: string = '';
  @Prop maxWidth: number = 320;
  label: Resource = $r('app.string.math_handwriting');
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private ready: boolean = false;

  private previewSize(): number[] {
    const s = handwritingSize(handwritingBounds(this.outlines), this.maxWidth);
    return s.length === 2 ? s : [0, 0];
  }

  build() {
    Canvas(this.ctx)
      .width(this.previewSize()[0])
      .height(this.previewSize()[1])
      .accessibilityText(this.label)
      .onReady(() => {
        this.ready = true;
        this.draw();
      })
      .id('mathHandwriting')
  }

  draw(): void {
    if (!this.ready) {
      return;
    }
    const ctx = this.ctx;
    const size = this.previewSize();
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    const bounds = handwritingBounds(this.outlines);
    if (bounds.length < 4 || size[0] <= 0) {
      return;
    }
    // Paths in vp at the screen's density: sharp at every scale (T3).
    const t = handwritingTransform(bounds, size[0], size[1]);
    ctx.setTransform(t[0], 0, 0, t[0], t[1], t[2]);
    ctx.fillStyle = this.ink;
    for (const o of this.outlines) {
      if (o.length < 6) {
        continue;
      }
      ctx.beginPath();
      ctx.moveTo(o[0], o[1]);
      for (let k = 2; k + 1 < o.length; k += 2) {
        ctx.lineTo(o[k], o[k + 1]);
      }
      ctx.closePath();
      ctx.fill();
    }
  }
}
