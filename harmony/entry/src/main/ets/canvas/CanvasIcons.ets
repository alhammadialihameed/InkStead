// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * Line icons of the M4 canvas tools, on the same 24-unit grid and in the same command format as
 * design/IconPaths (absolute M, L, C and Z, one space between every token), for InkIcon.
 */
export class CanvasIcons {
  /** A circle and a rounded square (flow 2 "Shapes"). */
  static readonly shapes: string = 'M 8 3.5 C 10.485 3.5 12.5 5.515 12.5 8 C 12.5 10.485 10.485 12.5 8 12.5 C 5.515 ' +
    '12.5 3.5 10.485 3.5 8 C 3.5 5.515 5.515 3.5 8 3.5 Z M 12.5 11 L 19 11 C 19.552 11 20 11.448 20 12 L 20 19 C 20 ' +
    '19.552 19.552 20 19 20 L 12 20 C 11.448 20 11 19.552 11 19 L 11 12.5';
  static readonly ruler: string = 'M 3.5 15.5 L 15.5 3.5 L 20.5 8.5 L 8.5 20.5 Z M 7 12 L 9 14 M 9.5 9.5 L 11 11 ' +
    'M 12 7 L 14 9 M 14.5 4.5 L 16 6';
  static readonly tools: string = 'M 4.5 4.5 L 10.5 4.5 L 10.5 10.5 L 4.5 10.5 Z M 18 5 C 19.105 5 20 5.895 20 7 ' +
    'C 20 8.105 19.105 9 18 9 C 16.895 9 16 8.105 16 7 C 16 5.895 16.895 5 18 5 Z M 7.5 14 L 11 19.5 L 4 19.5 Z ' +
    'M 14 14 L 20 20 M 20 14 L 14 20';
  static readonly tape: string = 'M 4 9 L 20 6 L 20 13 L 4 16 Z M 7 8.4 L 7 15.4 M 17 6.6 L 17 13.6';
  static readonly laser: string = 'M 12 9 C 13.657 9 15 10.343 15 12 C 15 13.657 13.657 15 12 15 C 10.343 15 9 ' +
    '13.657 9 12 C 9 10.343 10.343 9 12 9 Z M 12 3.5 L 12 5.5 M 12 18.5 L 12 20.5 M 3.5 12 L 5.5 12 M 18.5 12 ' +
    'L 20.5 12';
  static readonly connector: string = 'M 3.5 4.5 L 9.5 4.5 L 9.5 9.5 L 3.5 9.5 Z M 14.5 14.5 L 20.5 14.5 L 20.5 ' +
    '19.5 L 14.5 19.5 Z M 6.5 9.5 L 6.5 17 L 14.5 17';
  static readonly measure: string = 'M 4 17 L 20 17 M 4 14 L 4 20 M 20 14 L 20 20 M 8 17 L 8 15 M 12 17 L 12 14 ' +
    'M 16 17 L 16 15 M 7 8 L 17 8 M 9 6 L 7 8 L 9 10 M 15 6 L 17 8 L 15 10';
  static readonly space: string = 'M 4 6.5 L 20 6.5 M 4 17.5 L 20 17.5 M 12 9 L 12 15 M 9.5 11 L 12 8.5 L 14.5 11 ' +
    'M 9.5 13 L 12 15.5 L 14.5 13';
  static readonly mirror: string = 'M 12 3.5 L 12 20.5 M 9 7 L 4 17 L 9 17 Z M 15 7 L 20 17 L 15 17 Z';
  static readonly layers: string = 'M 12 4 L 20.5 8.5 L 12 13 L 3.5 8.5 Z M 3.5 12.5 L 12 17 L 20.5 12.5 ' +
    'M 3.5 16 L 12 20.5 L 20.5 16';
  static readonly lock: string = 'M 6.5 10.5 L 17.5 10.5 L 17.5 20 L 6.5 20 Z M 8.5 10.5 L 8.5 7.5 C 8.5 5.567 ' +
    '10.067 4 12 4 C 13.933 4 15.5 5.567 15.5 7.5 L 15.5 10.5';
  static readonly eye: string = 'M 2.5 12 C 5 7.5 8.5 5.5 12 5.5 C 15.5 5.5 19 7.5 21.5 12 C 19 16.5 15.5 18.5 12 ' +
    '18.5 C 8.5 18.5 5 16.5 2.5 12 Z M 12 9.5 C 13.381 9.5 14.5 10.619 14.5 12 C 14.5 13.381 13.381 14.5 12 14.5 ' +
    'C 10.619 14.5 9.5 13.381 9.5 12 C 9.5 10.619 10.619 9.5 12 9.5 Z';
  static readonly eyeOff: string = 'M 2.5 12 C 5 7.5 8.5 5.5 12 5.5 C 15.5 5.5 19 7.5 21.5 12 C 19 16.5 15.5 18.5 ' +
    '12 18.5 C 8.5 18.5 5 16.5 2.5 12 Z M 4 4 L 20 20';
  static readonly outline: string = 'M 4 5.5 L 5 5.5 M 8 5.5 L 20 5.5 M 7 10.5 L 8 10.5 M 11 10.5 L 20 10.5 M 7 ' +
    '15.5 L 8 15.5 M 11 15.5 L 20 15.5 M 4 20 L 5 20 M 8 20 L 20 20';
  static readonly table: string = 'M 4 5 L 20 5 L 20 19 L 4 19 Z M 4 9.5 L 20 9.5 M 4 14 L 20 14 M 10 5 L 10 19';
  static readonly checkbox: string = 'M 4.5 4.5 L 19.5 4.5 L 19.5 19.5 L 4.5 19.5 Z M 8 12 L 11 15 L 16 9';
  static readonly sticker: string = 'M 4.5 4.5 L 19.5 4.5 L 19.5 13 L 13 19.5 L 4.5 19.5 Z M 13 19.5 L 13 13 ' +
    'L 19.5 13';
  static readonly frame: string = 'M 4.5 7 L 19.5 7 L 19.5 19.5 L 4.5 19.5 Z M 4.5 3.5 L 11 3.5';
  /** Draw with finger: a finger and a stroke. */
  static readonly fingerDraw: string = 'M 10 20.5 L 10 10 C 10 9.172 10.672 8.5 11.5 8.5 C 12.328 8.5 13 9.172 13 10 ' +
    'L 13 14 L 16.5 14.5 C 17.6 14.7 18.3 15.7 18.1 16.8 L 17.5 20.5 M 3.5 6 C 5 3.5 7 8 8.5 5.5 C 10 3 12 6.5 ' +
    '13.5 4.5';
  static readonly read: string = 'M 3.5 5.5 C 6.5 5 9.5 5.5 12 7 C 14.5 5.5 17.5 5 20.5 5.5 L 20.5 18.5 C 17.5 18 ' +
    '14.5 18.5 12 20 C 9.5 18.5 6.5 18 3.5 18.5 Z M 12 7 L 12 20';
  static readonly zoom: string = 'M 10.5 4.5 C 13.814 4.5 16.5 7.186 16.5 10.5 C 16.5 13.814 13.814 16.5 10.5 16.5 ' +
    'C 7.186 16.5 4.5 13.814 4.5 10.5 C 4.5 7.186 7.186 4.5 10.5 4.5 Z M 15 15 L 20 20 M 8 10.5 L 13 10.5 ' +
    'M 10.5 8 L 10.5 13';
  static readonly calligraphy: string = 'M 5 19 L 15 5 L 19 9 Z M 15 5 L 17 3 L 21 7 L 19 9 M 4 21 L 8 21';
  static readonly softpaint: string = 'M 12 3.5 C 15 8 18 11 18 14.5 C 18 17.814 15.314 20.5 12 20.5 C 8.686 20.5 6 ' +
    '17.814 6 14.5 C 6 11 9 8 12 3.5 Z';
  /** The watercolor brush (PEN-34): a round brush with a drop of paint. */
  static readonly watercolor: string = 'M 15 4 L 20 9 L 13 16 L 8 11 Z M 8 11 C 6 13 6.5 15.5 8.5 17.5 L 13 16 ' +
    'M 5 15 C 3.5 17 3.5 19 5 20.5 C 6.5 19 6.5 17 5 15 Z';
  static readonly brush: string = 'M 14 4 L 20 10 L 12 18 L 6 12 Z M 6 12 C 3.5 14 3.5 17 4 20 C 7 20.5 10 20.5 ' +
    '12 18';
}
