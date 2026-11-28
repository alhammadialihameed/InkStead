// SPDX-License-Identifier: GPL-3.0-or-later

// HDS sizes (28 Nov): the phone's floating tray keeps 48 vp tools and moves what doesn't fit into
// More, instead of shrinking them or scrolling them out of sight.

/** What the tray shows; the rest goes into More (pens) and the pen box (colours). */
export class TrayFit {
  tools: string[] = [];
  ruler: boolean = true;
  colors: number = 0;
  /** Tools left out of the tray, for More. */
  hidden: string[] = [];
  /** The space between items: 8 vp, or 4 when the tray had to leave tools out (targets stay 48). */
  gap: number = 8;
}

/** The tools that stay longest: the everyday pen, the highlighter, the eraser and the lasso. */
const FIRST: string[] = ['ballpoint', 'highlighter', 'eraser', 'lasso'];
/** 48 vp items 8 vp apart, 12 vp padding each side and a 1 vp border each side. */
const ITEM: number = 48;
const EDGES: number = 2 * 12 + 2;
/** The divider before the colours, with its margins. */
const DIVIDER: number = 9;

/** The tray's width for k items, with or without the colour divider, at a gap. Pure. */
export function trayWidth(k: number, divider: boolean, gap: number = 8): number {
  return EDGES + k * ITEM + Math.max(0, k - 1) * gap + (divider ? DIVIDER + gap : 0);
}

/**
 * Fits the tray in room vp: Tools (More) and the colour wheel always stay; then the four everyday
 * tools, the current tool, the other tools in tray order, the ruler and the colours, while they
 * fit. room 0 means no limit (everything). Pure.
 */
export function trayFit(room: number, tools: string[], current: string, colorCount: number): TrayFit {
  const full = fitAt(room, tools, current, colorCount, 8);
  if (full.hidden.length === 0) {
    return full;
  }
  // Leaving tools out: a 4 vp gap keeps one more at 48 vp.
  return fitAt(room, tools, current, colorCount, 4);
}

function fitAt(room: number, tools: string[], current: string, colorCount: number, gap: number): TrayFit {
  const fit = new TrayFit();
  fit.gap = gap;
  if (room <= 0) {
    fit.tools = tools.slice();
    fit.colors = colorCount;
    return fit;
  }
  const order: string[] = FIRST.filter((t: string) => tools.indexOf(t) >= 0);
  if (tools.indexOf(current) >= 0 && order.indexOf(current) < 0) {
    order.push(current);
  }
  tools.forEach((t: string) => {
    if (order.indexOf(t) < 0) {
      order.push(t);
    }
  });
  let k = 2; // Tools and the colour wheel.
  const kept: string[] = [];
  for (const t of order) {
    if (trayWidth(k + 1, false, gap) > room) {
      break;
    }
    kept.push(t);
    k++;
  }
  fit.ruler = kept.length === order.length && trayWidth(k + 1, false, gap) <= room;
  if (fit.ruler) {
    k++;
  }
  let colors = 0;
  if (fit.ruler) {
    while (colors < colorCount && trayWidth(k + colors + 1, true, gap) <= room) {
      colors++;
    }
  }
  fit.colors = colors;
  // The tray keeps its own order.
  fit.tools = tools.filter((t: string) => kept.indexOf(t) >= 0);
  fit.hidden = tools.filter((t: string) => kept.indexOf(t) < 0);
  return fit;
}
