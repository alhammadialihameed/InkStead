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
  static readonly lock: string = 'M 6.5 10.5 L 17.5 10.5 L 17.5 19.5 L 6.5 19.5 Z M 8.5 10.5 L 8.5 8 C 8.5 6.067 10.067 4.5 12 4.5 C 13.933 4.5 15.5 6.067 15.5 8 L 15.5 10.5';
  static readonly unlock: string = 'M 6.5 10.5 L 17.5 10.5 L 17.5 19.5 L 6.5 19.5 Z M 8.5 10.5 L 8.5 8 C 8.5 6.067 10.067 4.5 12 4.5 C 13.4 4.5 14.6 5.3 15.2 6.5';
  static readonly eye: string = 'M 2.5 12 C 2.5 12 6 5.5 12 5.5 C 18 5.5 21.5 12 21.5 12 C 21.5 12 18 18.5 12 18.5 C 6 18.5 2.5 12 2.5 12 Z M 12 9.25 A 2.75 2.75 0 1 1 12 14.75 A 2.75 2.75 0 1 1 12 9.25';
  static readonly eyeOff: string = 'M 2.5 12 C 2.5 12 6 5.5 12 5.5 C 18 5.5 21.5 12 21.5 12 C 21.5 12 18 18.5 12 18.5 C 6 18.5 2.5 12 2.5 12 Z M 4 4 L 20 20';
  static readonly plus: string = 'M 12 5 L 12 19 M 5 12 L 19 12';
  static readonly chevron: string = 'M 9.5 5.5 L 16 12 L 9.5 18.5';
  static readonly grip: string = 'M 9 6 L 9 6.5 M 15 6 L 15 6.5 M 9 12 L 9 12.5 M 15 12 L 15 12.5 M 9 18 L 9 18.5 M 15 18 L 15 18.5';
  static readonly more: string = 'M 6 12 L 6 12.5 M 12 12 L 12 12.5 M 18 12 L 18 12.5';
  static readonly trash: string = 'M 4 7 L 20 7 M 9 7 L 9 4.5 L 15 4.5 L 15 7 M 6.5 7 L 7.5 20 L 16.5 20 L 17.5 7';
  static readonly back: string = 'M 15 5 L 8 12 L 15 19';
  static readonly newLine: string = 'M 19 5 L 19 13 L 6 13 M 10 9 L 6 13 L 10 17';
  static readonly eyedropper: string = 'M 14 4 L 20 10 M 17 7 L 7 17 L 4.5 19.5 M 7 17 L 5 17 L 5 19';
  // From design/icons.
  static readonly play: string = 'M 7.5 4.8 L 7.5 19.2 A 0.8 0.8 0 0 0 8.7 19.9 L 20.1 12.7 A 0.8 0.8 0 0 0 20.1 11.3 L 8.7 4.1 A 0.8 0.8 0 0 0 7.5 4.8 Z';
  static readonly pause: string = 'M 8.5 5 L 8.5 19 M 15.5 5 L 15.5 19';
  static readonly stop: string = 'M 7.5 6 L 16.5 6 A 1.5 1.5 0 0 1 18 7.5 L 18 16.5 A 1.5 1.5 0 0 1 16.5 18 L 7.5 18 A 1.5 1.5 0 0 1 6 16.5 L 6 7.5 A 1.5 1.5 0 0 1 7.5 6 Z';
  static readonly send: string = 'M 12 19.5 L 12 4.5 M 5.5 11 L 12 4.5 L 18.5 11';
  static readonly skipBack15: string = 'M 4.5 12 A 7.5 7.5 0 1 0 6.7 6.7 M 4.5 3.5 L 4.5 7.2 L 8.2 7.2 M 10 10 L 10 15 M 13 10 L 15.5 10 M 13 10 L 13 12.2 L 14.2 12.2 A 1.4 1.4 0 0 1 14.2 15 L 13 15';
  static readonly skipForward15: string = 'M 19.5 12 A 7.5 7.5 0 1 1 17.3 6.7 M 19.5 3.5 L 19.5 7.2 L 15.8 7.2 M 9.5 10 L 9.5 15 M 12.5 10 L 15 10 M 12.5 10 L 12.5 12.2 L 13.7 12.2 A 1.4 1.4 0 0 1 13.7 15 L 12.5 15';
  /** The skip arrows without a number (design/icons/skip-*-plain.svg): the player writes the seconds on them. */
  static readonly skipBackPlain: string = 'M 4.5 12 A 7.5 7.5 0 1 0 6.7 6.7 M 4.5 3.5 L 4.5 7.2 L 8.2 7.2';
  static readonly skipForwardPlain: string = 'M 19.5 12 A 7.5 7.5 0 1 1 17.3 6.7 M 19.5 3.5 L 19.5 7.2 L 15.8 7.2';
  static readonly tablet: string = 'M 6.5 3.5 L 17.5 3.5 A 1 1 0 0 1 18.5 4.5 L 18.5 19.5 A 1 1 0 0 1 17.5 20.5 L 6.5 20.5 A 1 1 0 0 1 5.5 19.5 L 5.5 4.5 A 1 1 0 0 1 6.5 3.5 Z M 11 17.5 L 13 17.5';
  static readonly phone: string = 'M 8.5 3.5 L 15.5 3.5 A 1 1 0 0 1 16.5 4.5 L 16.5 19.5 A 1 1 0 0 1 15.5 20.5 L 8.5 20.5 A 1 1 0 0 1 7.5 19.5 L 7.5 4.5 A 1 1 0 0 1 8.5 3.5 Z M 11 17.5 L 13 17.5';
  static readonly laptop: string = 'M 5.5 6 L 18.5 6 A 1 1 0 0 1 19.5 7 L 19.5 16 L 4.5 16 L 4.5 7 A 1 1 0 0 1 5.5 6 Z M 2.5 18.5 L 21.5 18.5';
}
