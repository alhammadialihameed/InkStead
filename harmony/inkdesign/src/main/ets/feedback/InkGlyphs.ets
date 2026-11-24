// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * The few line icons the library's own elements draw (24-unit grid, the same strokes as the app's
 * IconPaths): a screen may pass its own path instead.
 */
export class InkGlyphs {
  static readonly check: string = 'M 5 12 L 10 17 L 19 7';
  static readonly close: string = 'M 6 6 L 18 18 M 18 6 L 6 18';
  static readonly info: string = 'M 12 3 A 9 9 0 1 1 12 21 A 9 9 0 1 1 12 3 M 12 11 L 12 16 M 12 8 L 12 8.5';
  static readonly warning: string = 'M 12 4 L 21 20 L 3 20 Z M 12 10 L 12 14 M 12 17 L 12 17.5';
  static readonly danger: string = 'M 12 3 A 9 9 0 1 1 12 21 A 9 9 0 1 1 12 3 M 12 7 L 12 13 M 12 16 L 12 16.5';
  static readonly bell: string = 'M 6 16 L 6 11 A 6 6 0 0 1 18 11 L 18 16 L 20 18 L 4 18 Z M 10 20 A 2 2 0 0 0 14 20';
  static readonly sync: string = 'M 4 12 A 8 8 0 0 1 18 7 L 20 5 L 20 10 L 15 10 M 20 12 A 8 8 0 0 1 6 17 L 4 19 L 4 14 L 9 14';
  static readonly cloudOff: string = 'M 3 3 L 21 21 M 7 18 L 17 18 A 4 4 0 0 0 18 10 A 6 6 0 0 0 8 8';
  static readonly lightbulb: string = 'M 9 18 L 15 18 M 10 21 L 14 21 M 12 3 A 6 6 0 0 1 15 14 L 15 16 L 9 16 L 9 14 A 6 6 0 0 1 12 3';
}
