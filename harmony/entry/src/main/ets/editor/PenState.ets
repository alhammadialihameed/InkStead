// SPDX-License-Identifier: GPL-3.0-or-later

import { CanvasIcons } from '../canvas/CanvasIcons';
import { IconPaths } from '../design/IconPaths';
import { Ink } from '../design/Tokens';
import { coreColor } from './InkGeometry';

/**
 * Tools in the tray, in the order of design/app-frame.md, then the flow 2 ruler. 'art' is the slot of
 * the last used art pen (calligraphy, SoftPaint or brush, PEN-28); 'tools' opens the other tools.
 */
export const TRAY_TOOLS: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter', 'art', 'eraser', 'lasso'];
/** Every pen, M1 and M4 (PEN-28). Colors and widths are kept per pen in this order. */
export const PEN_TOOLS: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter', 'calligraphy', 'softpaint',
  'brush', 'watercolor'];
/** The pens of the pen box's type row: the classic ones and the art pens. */
export const CLASSIC_PENS: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter'];
export const ART_PENS: string[] = ['calligraphy', 'softpaint', 'brush', 'watercolor'];
/** Tools that are not pens, shown in the tools popover (PEN-19 to PEN-25, PAG-21). */
export const MORE_TOOLS: string[] = ['tape', 'laser', 'connector', 'measure', 'space'];

/** Width steps of the pen box in pt, with their labels in mm. The highlighter uses four times these. */
export const WIDTHS_PT: number[] = [1.4, 2.2, 3.4, 5, 7];
export const WIDTH_LABELS_MM: string[] = ['0.3', '0.5', '0.7', '1.0', '1.4'];
export const HIGHLIGHTER_FACTOR = 4;
/** The watercolor brush is broad (PEN-34): eight times the steps, 4 to 20 mm, 14 mm by default. */
export const WATERCOLOR_FACTOR = 8;

/** Quick colors in the tray, and the full row in the pen box (flow 2 prototype). */
export const TRAY_COLORS: string[] = [Ink.inkBlack, Ink.inkBlue, Ink.inkRed];
export const PANEL_COLORS: string[] = [
  Ink.inkBlack, Ink.inkGray, Ink.inkBlue, Ink.inkLightBlue, Ink.inkRed, Ink.inkPink, Ink.inkGreen,
  Ink.inkOrange, Ink.inkPurple, Ink.hlYellow, Ink.hlGreen, Ink.hlPink
];

/** Eraser sizes in pt (radius). */
export const ERASER_RADII: number[] = [4, 8, 16];

/** Starting color and width per pen, as in the prototype. Index follows PEN_TOOLS. */
export const DEFAULT_PEN_COLORS: string[] = [
  coreColor(Ink.inkBlack), coreColor(Ink.inkBlue), coreColor(Ink.inkGray), coreColor(Ink.hlYellow),
  coreColor(Ink.inkBlack), coreColor(Ink.inkBlue), coreColor(Ink.inkRed), coreColor(Ink.inkBlue)
];
export const DEFAULT_PEN_WIDTHS: number[] = [2.2, 3.4, 2.6, 16, 3.4, 7, 5, 5 * WATERCOLOR_FACTOR];

export function isPenTool(tool: string): boolean {
  return PEN_TOOLS.indexOf(tool) >= 0;
}

export function isArtPen(tool: string): boolean {
  return ART_PENS.indexOf(tool) >= 0;
}

export function penIndex(tool: string): number {
  return Math.max(0, PEN_TOOLS.indexOf(tool));
}

export function toolIcon(tool: string): string {
  switch (tool) {
    case 'fountain':
      return IconPaths.fountainPen;
    case 'pencil':
      return IconPaths.pencil;
    case 'highlighter':
      return IconPaths.highlighter;
    case 'eraser':
      return IconPaths.eraser;
    case 'lasso':
      return IconPaths.lasso;
    case 'calligraphy':
      return CanvasIcons.calligraphy;
    case 'softpaint':
      return CanvasIcons.softpaint;
    case 'brush':
      return CanvasIcons.brush;
    case 'watercolor':
      return CanvasIcons.watercolor;
    case 'ruler':
      return CanvasIcons.ruler;
    case 'tools':
      return CanvasIcons.tools;
    case 'tape':
      return CanvasIcons.tape;
    case 'laser':
      return CanvasIcons.laser;
    case 'connector':
      return CanvasIcons.connector;
    case 'measure':
      return CanvasIcons.measure;
    case 'space':
      return CanvasIcons.space;
    case 'text':
      return IconPaths.text;
    case 'shape':
      return CanvasIcons.shapes;
    default:
      return IconPaths.ballpoint;
  }
}

export function toolLabel(tool: string): Resource {
  switch (tool) {
    case 'fountain':
      return $r('app.string.tool_fountain');
    case 'pencil':
      return $r('app.string.tool_pencil');
    case 'highlighter':
      return $r('app.string.tool_highlighter');
    case 'eraser':
      return $r('app.string.tool_eraser');
    case 'lasso':
      return $r('app.string.tool_lasso');
    case 'calligraphy':
      return $r('app.string.tool_calligraphy');
    case 'softpaint':
      return $r('app.string.tool_softpaint');
    case 'brush':
      return $r('app.string.tool_brush');
    case 'watercolor':
      return $r('app.string.tool_watercolor');
    case 'ruler':
      return $r('app.string.tool_ruler');
    case 'tools':
      return $r('app.string.tool_more_tools');
    case 'tape':
      return $r('app.string.tool_tape');
    case 'laser':
      return $r('app.string.tool_laser');
    case 'connector':
      return $r('app.string.tool_connector');
    case 'measure':
      return $r('app.string.tool_measure');
    case 'space':
      return $r('app.string.tool_space');
    case 'text':
      return $r('app.string.tool_text');
    case 'shape':
      return $r('app.string.tool_shapes');
    default:
      return $r('app.string.tool_ballpoint');
  }
}

/** How much broader than the pen box's steps a pen's widths are: the highlighter 4, watercolor 8. */
export function widthFactor(tool: string): number {
  if (tool === 'highlighter') {
    return HIGHLIGHTER_FACTOR;
  }
  return tool === 'watercolor' ? WATERCOLOR_FACTOR : 1;
}

/** The width step closest to a pen's width, for the pen box. */
export function widthStep(tool: string, width: number): number {
  const base = width / widthFactor(tool);
  let best = 0;
  for (let i = 1; i < WIDTHS_PT.length; i++) {
    if (Math.abs(WIDTHS_PT[i] - base) < Math.abs(WIDTHS_PT[best] - base)) {
      best = i;
    }
  }
  return best;
}
