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

/** Widths are kept in pt; the pen box speaks millimeters (as Android's PenDefaults.mm). */
export const PT_PER_MM: number = 72 / 25.4;

export function mmToPt(mm: number): number {
  return mm * PT_PER_MM;
}

/**
 * The pen box's three widths per pen in mm, thin, default and thick, the default in the middle
 * (docs/spec/tools/width-steps.md; the owner chose three steps on 2026-11-24). Any other width comes
 * from the Width slider. The watercolor brush is broad (PEN-34): 14 mm by default.
 */
export function widthOptionsMm(tool: string): number[] {
  switch (tool) {
    case 'fountain':
      return [0.5, 0.7, 1.4];
    case 'pencil':
      return [0.3, 0.6, 1.2];
    case 'highlighter':
      return [3, 5, 8];
    case 'calligraphy':
      return [1, 2, 4];
    case 'softpaint':
      return [2, 4, 8];
    case 'brush':
      return [0.8, 1.5, 3];
    case 'tape':
      return [5, 8, 12];
    case 'watercolor':
      return [8, 14, 20];
    default:
      return [0.3, 0.5, 1.0];
  }
}

/** The Width slider's range for a pen in mm: pens 0.1 to 20, the highlighter 1 to 30, tape 3 to 30. */
export function widthRangeMm(tool: string): number[] {
  if (tool === 'highlighter') {
    return [1, 30];
  }
  return tool === 'tape' ? [3, 30] : [0.1, 20];
}

/** The three widths in pt. */
export function widthOptions(tool: string): number[] {
  return widthOptionsMm(tool).map((mm: number) => mmToPt(mm));
}

/** Quick colors in the tray, and the full row in the pen box (flow 2 prototype). */
export const TRAY_COLORS: string[] = [Ink.inkBlack, Ink.inkBlue, Ink.inkRed];
export const PANEL_COLORS: string[] = [
  Ink.inkBlack, Ink.inkGray, Ink.inkBlue, Ink.inkLightBlue, Ink.inkRed, Ink.inkPink, Ink.inkGreen,
  Ink.inkOrange, Ink.inkPurple, Ink.hlYellow, Ink.hlGreen, Ink.hlPink
];

/** The eraser's own three sizes across in mm (PEN-10, docs/spec/tools/width-steps.md), as Android's eraserSizes. */
export const ERASER_SIZES_MM: number[] = [2, 5, 12];
/** The same sizes as the radius in pt the eraser works with. */
export const ERASER_RADII: number[] = ERASER_SIZES_MM.map((mm: number) => mmToPt(mm) / 2);

/** Starting color and width per pen, as in the prototype. Index follows PEN_TOOLS. */
export const DEFAULT_PEN_COLORS: string[] = [
  coreColor(Ink.inkBlack), coreColor(Ink.inkBlue), coreColor(Ink.inkGray), coreColor(Ink.hlYellow),
  coreColor(Ink.inkBlack), coreColor(Ink.inkBlue), coreColor(Ink.inkRed), coreColor(Ink.inkBlue)
];
/** Each pen's default width: the middle of its three steps. */
export const DEFAULT_PEN_WIDTHS: number[] = PEN_TOOLS.map((t: string) => widthOptions(t)[1]);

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

/** Which of the pen's three steps a width is; -1 for any other width (one from the Width slider). */
export function widthStep(tool: string, width: number): number {
  const options = widthOptions(tool);
  for (let i = 0; i < options.length; i++) {
    if (Math.abs(options[i] - width) < 0.05) {
      return i;
    }
  }
  return -1;
}
