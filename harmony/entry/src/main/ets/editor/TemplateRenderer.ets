// SPDX-License-Identifier: GPL-3.0-or-later

// Paper templates (PAG-03). The core only stores the template name; each platform draws the
// pattern from the name and the template-line token. Values are in pt, from the table in
// docs/spec/02-pages-and-canvas.md (1 mm = 2.8346 pt).

const MM = 2.8346;

/** Name shown in the UI for a template id from the core. */
export function templateLabel(id: string): string {
  switch (id) {
    case 'blank':
      return 'Blank';
    case 'lined':
      return 'Lined';
    case 'lined-narrow':
      return 'Narrow lined';
    case 'lined-wide':
      return 'Wide lined';
    case 'dotted':
      return 'Dotted';
    case 'grid':
      return 'Grid';
    case 'graph':
      return 'Graph paper';
    case 'cornell':
      return 'Cornell';
    default: {
      const words = id.split(new RegExp('[-_]')).join(' ');
      return words.length > 0 ? words.charAt(0).toUpperCase() + words.substring(1) : id;
    }
  }
}

function lineSpacing(id: string): number {
  if (id.includes('narrow')) {
    return 6 * MM;
  }
  if (id.includes('wide')) {
    return 8.7 * MM;
  }
  return 7.1 * MM;
}

function hLines(ctx: CanvasRenderingContext2D, x0: number, x1: number, y0: number, y1: number, step: number): void {
  ctx.beginPath();
  for (let y = y0; y <= y1; y += step) {
    ctx.moveTo(x0, y);
    ctx.lineTo(x1, y);
  }
  ctx.stroke();
}

function vLines(ctx: CanvasRenderingContext2D, x0: number, x1: number, y0: number, y1: number, step: number): void {
  ctx.beginPath();
  for (let x = x0; x <= x1; x += step) {
    ctx.moveTo(x, y0);
    ctx.lineTo(x, y1);
  }
  ctx.stroke();
}

/**
 * Draws the template for a page of w by h pt. The context must already map page pt to the
 * canvas; `hairline` is the line width in pt that comes out at about one device pixel.
 */
export function drawTemplate(ctx: CanvasRenderingContext2D, id: string, w: number, h: number, color: string,
  hairline: number, rtl: boolean = false): void {
  ctx.save();
  ctx.strokeStyle = color;
  ctx.fillStyle = color;
  ctx.lineWidth = Math.max(hairline, 0.5);
  if (id.startsWith('lined') || id === 'cornell') {
    const step = id === 'cornell' ? 7.1 * MM : lineSpacing(id);
    const top = 25 * MM;
    hLines(ctx, 0, w, top, h - (id === 'cornell' ? 50 * MM : step), step);
    // The margin sits on the side the notebook is read from (PAG-03, Notebook settings).
    const margin = rtl ? w - (id === 'cornell' ? 64 * MM : 25 * MM) : (id === 'cornell' ? 64 * MM : 25 * MM);
    ctx.beginPath();
    ctx.moveTo(margin, id === 'cornell' ? top - step : 0);
    ctx.lineTo(margin, id === 'cornell' ? h - 50 * MM : h);
    if (id === 'cornell') {
      ctx.moveTo(0, h - 50 * MM);
      ctx.lineTo(w, h - 50 * MM);
    }
    ctx.stroke();
  } else if (id === 'grid') {
    const step = 5 * MM;
    hLines(ctx, 0, w, step, h, step);
    vLines(ctx, step, w, 0, h, step);
  } else if (id === 'graph') {
    const fine = 1 * MM;
    ctx.globalAlpha = 0.5;
    hLines(ctx, 0, w, fine, h, fine);
    vLines(ctx, fine, w, 0, h, fine);
    ctx.globalAlpha = 1;
    ctx.lineWidth = Math.max(hairline * 1.5, 0.75);
    hLines(ctx, 0, w, 5 * MM, h, 5 * MM);
    vLines(ctx, 5 * MM, w, 0, h, 5 * MM);
  } else if (id === 'dotted' || id === 'dots') {
    const step = 5 * MM;
    const r = Math.max(hairline, 0.7);
    for (let y = step; y < h; y += step) {
      ctx.beginPath();
      for (let x = step; x < w; x += step) {
        ctx.moveTo(x + r, y);
        ctx.arc(x, y, r, 0, Math.PI * 2);
      }
      ctx.fill();
    }
  }
  ctx.restore();
}
