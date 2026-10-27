// SPDX-License-Identifier: GPL-3.0-or-later

// The handwriting-block hook (MD-18, the M4/M6 contract in PARALLEL-RULES). The Markdown editor
// shows an ink block (an .svg embed with an .inkj next to it) through `editor` when one is
// registered, and as its read-only SVG otherwise. `create` makes a new block for a note and returns
// the embed line to insert; without it the "Handwriting block" action stays hidden. The app
// registers both at startup once the ink side is merged; nothing here knows the ink types.

export class InkBlockRequest {
  notePath: string;
  svgPath: string;
  inkjPath: string;
  /** Width in vp the block may take. */
  width: number;

  constructor(notePath: string, svgPath: string, inkjPath: string, width: number) {
    this.notePath = notePath;
    this.svgPath = svgPath;
    this.inkjPath = inkjPath;
    this.width = width;
  }
}

export class InkBlockHost {
  /** The full-width ink editor for one block. */
  static editor: WrappedBuilder<[InkBlockRequest]> | null = null;
  /** Creates a block for the note at `notePath`; returns the embed line. Throws on failure. */
  static create: ((notePath: string) => string) | null = null;

  static hasEditor(): boolean {
    return InkBlockHost.editor !== null;
  }

  static canCreate(): boolean {
    return InkBlockHost.create !== null;
  }
}
