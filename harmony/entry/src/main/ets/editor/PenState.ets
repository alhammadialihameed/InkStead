// SPDX-License-Identifier: GPL-3.0-or-later

import { PenTool } from 'libinkstead_ohos.so';
import { IconPaths } from '../design/IconPaths';
import { Ink } from '../design/Tokens';
import { coreColor } from './InkGeometry';

/** Tools in the tray, in the order of design/app-frame.md. */
export const TRAY_TOOLS: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter', 'eraser', 'lasso'];
export const PEN_TOOLS: PenTool[] = ['ballpoint', 'fountain', 'pencil', 'highlighter'];

/** Width steps of the pen box in pt, with their labels in mm. The highlighter uses four times these. */
export const WIDTHS_PT: number[] = [1.4, 2.2, 3.4, 5, 7];
export const WIDTH_LABELS_MM: string[] = ['0.3', '0.5', '0.7', '1.0', '1.4'];
export const HIGHLIGHTER_FACTOR = 4;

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
  coreColor(Ink.inkBlack), coreColor(Ink.inkBlue), coreColor(Ink.inkGray), coreColor(Ink.hlYellow)
];
export const DEFAULT_PEN_WIDTHS: number[] = [2.2, 3.4, 2.6, 16];

export function isPenTool(tool: string): boolean {
  return PEN_TOOLS.indexOf(tool as PenTool) >= 0;
}

export function penIndex(tool: string): number {
  return Math.max(0, PEN_TOOLS.indexOf(tool as PenTool));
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
    default:
      return $r('app.string.tool_ballpoint');
  }
}

/** The width step closest to a pen's width, for the pen box. */
export function widthStep(tool: string, width: number): number {
  const base = tool === 'highlighter' ? width / HIGHLIGHTER_FACTOR : width;
  let best = 0;
  for (let i = 1; i < WIDTHS_PT.length; i++) {
    if (Math.abs(WIDTHS_PT[i] - base) < Math.abs(WIDTHS_PT[best] - base)) {
      best = i;
    }
  }
  return best;
}
