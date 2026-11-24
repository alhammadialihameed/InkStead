// SPDX-License-Identifier: GPL-3.0-or-later

import { i18n } from '@kit.LocalizationKit';
import { EraseFilter, LineStyle, MirrorAxis, noFilter, RulerPose, SelectKinds, allKinds } from './CanvasApi';
import { MM_PT, TAPE_COLORS, TAPE_DEFAULT_WIDTH_MM } from './ToolsMath';

// The settings of the M4 tools while a notebook is open. The editor screen owns one instance and
// hands the same object to the canvas, so the canvas always sees the current choice. Defaults
// follow the spec; CanvasPrefs loads and stores the ones that are remembered.

/** Tools beyond the M1 pens, eraser and lasso. */
export const CANVAS_TOOLS: string[] = ['shape', 'connector', 'text', 'tape', 'laser', 'measure', 'space'];
/** All pens, M1 and M4. */
export const ALL_PENS: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter', 'calligraphy', 'softpaint', 'brush',
  'watercolor'];

export class ToolSettings {
  // Pens (PEN-28)
  nibAngle: number = 30;
  ratio: number = 6;
  lineStyle: LineStyle = 'solid';
  /** Watercolor (PEN-34): wetness, 0 Dry, 0.5 Medium, 1 Wet; and the paper texture. Kept on this device. */
  watercolorWetness: number = 0.5;
  watercolorTexture: boolean = true;

  // Shapes (PEN-18, PEN-19, PAG-21)
  /** A panel shape, or 'auto' for "Always shapes" (every stroke is recognized). */
  shapeKind: string = 'auto';
  shapeFill: string = '';
  heads: string = 'none';
  /** Hold to shape (PEN-18): 'off', 'short' (0.5 s) or 'long' (1 s); the core times it (#203). */
  holdToShape: string = 'short';
  snapAngles: boolean = true;
  diagramMode: boolean = false;
  connectorRoute: string = 'elbow';
  connectorHeads: string = 'end';

  // Eraser (PEN-11, PEN-12)
  eraseFilter: EraseFilter = noFilter();
  scribble: boolean = true;

  // Lasso (PEN-13)
  lassoRect: boolean = false;
  lassoKinds: SelectKinds = allKinds();
  scaleWidth: boolean = true;
  /** Circle to select (PEN-35): a held closed loop selects what it holds. On by default, this device. */
  circleToSelect: boolean = true;

  // Alignment (PEN-24)
  smartAlign: boolean = true;
  snapGrid: boolean = true;
  snapObjects: boolean = true;

  // Tape (PEN-22)
  tapeColor: string = TAPE_COLORS[0];
  tapePattern: string = 'solid';
  tapeWidthMm: number = TAPE_DEFAULT_WIDTH_MM;
  tapeFreehand: boolean = false;

  // Wet ink (#182)
  /**
   * Draw the stroke in progress from the core's WetStroke (each event adds only its new piece)
   * instead of the whole outline. Off until a HarmonyOS device measurement shows a gain: on the
   * Android emulator the whole outline was not the bottleneck. No control in the app; set the
   * `coreWetInk` canvas preference to measure it.
   */
  coreWetInk: boolean = false;

  // Laser (PEN-23)
  laserTrail: boolean = true;
  laserColor: string = 'red';
  laserFadeMs: number = 1500;

  // Ruler and measuring (PEN-21)
  ruler: RulerPose | undefined = undefined;
  rulerScale: number = 1;
  inches: boolean = inchesByDefault();
  easternDigits: boolean = false;

  // Mirror (PEN-29) and zoom window (PEN-26)
  mirror: MirrorAxis | undefined = undefined;
  zoomWindow: boolean = false;
  magnify: number = 3;
  autoAdvance: boolean = true;

  // Free canvas and links (PAG-14, PAG-12)
  typingStartsTextBox: boolean = true;
  /** 'read' (default) or 'always'. */
  penFollowsLinks: string = 'read';

  // Insert space (PEN-25)
  pushToNextPage: boolean = true;

  // Images (PAG-17)
  optimizeImages: boolean = true;
  stripLocation: boolean = true;

  /** Tape width in pt. */
  tapeWidthPt(): number {
    return this.tapeWidthMm * MM_PT;
  }
}

export function isM4Tool(tool: string): boolean {
  return CANVAS_TOOLS.indexOf(tool) >= 0;
}

/** Pens that write ink (the M4 pens included). */
export function isAnyPen(tool: string): boolean {
  return ALL_PENS.indexOf(tool) >= 0 || tool === 'tape';
}

/** Inches where the country measures in inches (the US), centimetres elsewhere, as on iPad (PEN-21). */
export function inchesByDefault(region?: string): boolean {
  let r: string = region ?? '';
  if (region === undefined) {
    try {
      r = i18n.System.getSystemRegion();
    } catch (e) {
      r = '';
    }
  }
  return r === 'US';
}
