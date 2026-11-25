// SPDX-License-Identifier: GPL-3.0-or-later

// Line icons on a 24 by 24 grid, drawn with a 1.75 stroke. Converted from design/icons
// (arcs turned into cubic curves) so that InkIcon can scale and tint them. Icons marked
// 'stand-in' are not in design/icons yet.

export class IconPaths {
  static readonly search: string = 'M 10.5 4.5 C 13.814 4.5 16.5 7.186 16.5 10.5 C 16.5 13.814 13.814 16.5 10.5 16.5 C 7.186 16.5 4.5 13.814 4.5 10.5 C 4.5 7.186 7.186 4.5 10.5 4.5 Z M 15 15 L 20 20';
  static readonly note: string = 'M 6.5 3.5 L 13.5 3.5 L 17.5 7.5 L 17.5 20.5 L 6.5 20.5 Z M 13.5 3.5 L 13.5 7.5 L 17.5 7.5 M 9 12 L 15 12 M 9 15 L 15 15 M 9 18 L 12 18';
  static readonly notebook: string = 'M 6 3.5 L 17.5 3.5 C 18.052 3.5 18.5 3.948 18.5 4.5 L 18.5 19.5 C 18.5 20.052 18.052 20.5 17.5 20.5 L 6 20.5 Z M 9 3.5 L 9 20.5 M 12 8 L 15.5 8';
  static readonly folder: string = 'M 3.5 6.5 C 3.5 5.948 3.948 5.5 4.5 5.5 L 9 5.5 L 11 7.5 L 19.5 7.5 C 20.052 7.5 20.5 7.948 20.5 8.5 L 20.5 17.5 C 20.5 18.052 20.052 18.5 19.5 18.5 L 4.5 18.5 C 3.948 18.5 3.5 18.052 3.5 17.5 Z';
  static readonly mic: string = 'M 12 3.5 C 13.381 3.5 14.5 4.619 14.5 6 L 14.5 11.5 C 14.5 12.881 13.381 14 12 14 C 10.619 14 9.5 12.881 9.5 11.5 L 9.5 6 C 9.5 4.619 10.619 3.5 12 3.5 Z M 6.5 11.5 C 6.5 14.538 8.962 17 12 17 C 15.038 17 17.5 14.538 17.5 11.5 M 12 17 L 12 20.5';
  static readonly synced: string = 'M 7 18.5 L 17 18.5 C 19.209 18.666 21.134 17.009 21.3 14.8 C 21.466 12.591 19.809 10.666 17.6 10.5 C 16.501 8.076 13.937 6.666 11.302 7.036 C 8.666 7.406 6.589 9.467 6.2 12.1 C 4.735 12.615 3.827 14.082 4.02 15.622 C 4.213 17.163 5.453 18.361 7 18.5 Z M 9.5 14.2 L 11.5 16.2 L 15 12.7';
  static readonly plus: string = 'M 12 5 L 12 19 M 5 12 L 19 12';
  static readonly check: string = 'M 5 12.5 L 9.5 17 L 19 7.5';
  static readonly sidebar: string = 'M 4 5 L 20 5 L 20 19 L 4 19 Z M 9.5 5 L 9.5 19';
  static readonly ballpoint: string = 'M 17.5 3.6 C 18.328 2.772 19.672 2.772 20.5 3.6 C 21.328 4.428 21.328 5.772 20.5 6.6 L 9 18.1 L 5 19.1 L 6 15.1 Z M 15.4 5.7 L 18.4 8.7';
  static readonly fountainPen: string = 'M 12 3 L 17 9 L 15 18 L 9 18 L 7 9 Z M 12 3 L 12 10.5 M 12 12.2 C 11.997 11.483 11.415 10.904 10.698 10.905 C 9.981 10.906 9.4 11.488 9.4 12.205 C 9.4 12.922 9.981 13.504 10.698 13.505 C 11.415 13.506 11.997 12.927 12 12.21 M 9 18 L 15 18 L 15 20.5 L 9 20.5 Z';
  static readonly pencil: string = 'M 4.5 19.5 L 5.6 14.9 L 15.6 4.9 C 16.378 4.138 17.622 4.138 18.4 4.9 L 19.1 5.6 C 19.862 6.378 19.862 7.622 19.1 8.4 L 9.1 18.4 Z M 14.2 6.3 L 17.7 9.8 M 5.6 14.9 L 9.1 18.4';
  static readonly highlighter: string = 'M 8.5 13.5 L 15.8 4.3 C 16.035 4.003 16.381 3.814 16.758 3.777 C 17.135 3.739 17.511 3.856 17.8 4.1 L 19.9 6.2 C 20.144 6.489 20.261 6.865 20.223 7.242 C 20.186 7.619 19.997 7.965 19.7 8.2 L 10.5 15.5 Z M 8.5 13.5 L 7.5 17 L 9 18.5 L 12.5 17.5 M 7.5 18.5 L 5 21 L 9 21';
  static readonly eraser: string = 'M 8.5 19.5 L 3.9 14.9 C 3.328 14.317 3.328 13.383 3.9 12.8 L 12.8 3.9 C 13.383 3.328 14.317 3.328 14.9 3.9 L 20.1 9.1 C 20.672 9.683 20.672 10.617 20.1 11.2 L 12 19.5 Z M 8.2 8.6 L 15.4 15.8 M 12 19.5 L 20 19.5';
  static readonly lasso: string = 'M 12 4.5 C 16.4 4.5 20 6.6 20 9.2 C 20 11.8 16.4 13.8 12 13.8 C 7.6 13.8 4 11.8 4 9.2 C 4 6.6 7.6 4.5 12 4.5 Z M 7.4 13.1 C 6.4 13.7 5.9 14.6 6.2 15.5 C 6.7 17.1 8.8 17.4 9.4 19 C 9.7 19.7 9.5 20.4 9 21';
  /** Settings › Privacy › See what others see (flow 8); stand-in, the eye of Android's ic_eye. */
  static readonly eye: string = 'M 2.5 12 C 2.5 12 6 5.5 12 5.5 C 18 5.5 21.5 12 21.5 12 C 21.5 12 18 18.5 12 18.5 C 6 18.5 2.5 12 2.5 12 Z M 12 9.25 C 13.519 9.25 14.75 10.481 14.75 12 C 14.75 13.519 13.519 14.75 12 14.75 C 10.481 14.75 9.25 13.519 9.25 12 C 9.25 10.481 10.481 9.25 12 9.25 Z';
  static readonly undo: string = 'M 9 6.5 L 4.5 11 L 9 15.5 M 5 11 L 14.5 11 C 17.261 11 19.5 13.239 19.5 16 C 19.5 18.761 17.261 21 14.5 21 L 12 21';
  static readonly redo: string = 'M 15 6.5 L 19.5 11 L 15 15.5 M 19 11 L 9.5 11 C 6.739 11 4.5 13.239 4.5 16 C 4.5 18.761 6.739 21 9.5 21 L 12 21';
  static readonly chevronDown: string = 'M 6 9.5 L 12 15.5 L 18 9.5';
  /** Hide the player: chevron down turned over. */
  static readonly chevronUp: string = 'M 6 14.5 L 12 8.5 L 18 14.5';
  // The SVG draws dots with a 2.5 stroke; short dashes give the same look at 1.75.
  static readonly more: string = 'M 5.5 12 L 6.5 12 M 11.5 12 L 12.5 12 M 17.5 12 L 18.5 12';
  static readonly close: string = 'M 6 6 L 18 18 M 18 6 L 6 18';
  // stand-in
  static readonly recent: string = 'M 12 3.5 C 16.694 3.5 20.5 7.306 20.5 12 C 20.5 16.694 16.694 20.5 12 20.5 C 7.306 20.5 3.5 16.694 3.5 12 C 3.5 7.306 7.306 3.5 12 3.5 Z M 12 7.5 L 12 12 L 15 14';
  // stand-in
  static readonly pin: string = 'M 9 3.5 L 15 3.5 M 10 3.5 L 10 8.5 L 7 12.5 L 17 12.5 L 14 8.5 L 14 3.5 M 12 12.5 L 12 20.5';
  // stand-in
  static readonly tag: string = 'M 3.5 12.5 L 3.5 4.5 C 3.5 3.948 3.948 3.5 4.5 3.5 L 12.5 3.5 L 20.5 11.5 L 11.5 20.5 Z M 8.5 8.5 L 8.51 8.5';
  // stand-in
  static readonly study: string = 'M 7.5 6.5 L 19.5 6.5 L 19.5 17.5 L 7.5 17.5 Z M 4.5 9.5 L 4.5 20.5 L 16.5 20.5';
  // stand-in
  static readonly tasks: string = 'M 4.5 4.5 L 19.5 4.5 L 19.5 19.5 L 4.5 19.5 Z M 8 12 L 11 15 L 16 9';
  // stand-in
  static readonly trash: string = 'M 4.5 7 L 19.5 7 M 9.5 7 L 9.5 4.5 L 14.5 4.5 L 14.5 7 M 6.5 7 L 7.5 20 L 16.5 20 L 17.5 7 M 10 11 L 10 16.5 M 14 11 L 14 16.5';
  // stand-in
  static readonly settings: string = 'M 4 7 L 13 7 M 17 7 L 20 7 M 15 5 L 15 9 M 4 17 L 7 17 M 11 17 L 20 17 M 9 15 L 9 19';
  // stand-in
  static readonly today: string = 'M 4.5 5.5 L 19.5 5.5 L 19.5 19.5 L 4.5 19.5 Z M 4.5 9.5 L 19.5 9.5 M 8.5 3.5 L 8.5 7.5 M 15.5 3.5 L 15.5 7.5';
  // stand-in
  static readonly back: string = 'M 15 5 L 8 12 L 15 19';
  // stand-in
  static readonly chevronRight: string = 'M 9.5 5.5 L 16 12 L 9.5 18.5';
  // stand-in
  static readonly bookmark: string = 'M 7 3.5 L 17 3.5 L 17 20.5 L 12 16.5 L 7 20.5 Z';
  /** The flashcard star (flow 6, Review A1); filled with InkIcon's fillColor when on. */
  static readonly star: string = 'M 12 3.6 L 14.6 8.9 L 20.4 9.75 L 16.2 13.85 L 17.2 19.65 L 12 16.9 L 6.8 19.65 L 7.8 13.85 L 3.6 9.75 L 9.4 8.9 Z';
  /** Underline in the selection menu (flow 4, Mark A1). */
  static readonly underline: string = 'M 7 4.5 L 7 11 C 7 17.6 17 17.6 17 11 L 17 4.5 M 5.5 20 L 18.5 20';
  /** Strikethrough in the selection menu (flow 4, Mark A1). */
  static readonly strikethrough: string = 'M 16.5 6.5 C 15.7 5.2 14.1 4.5 12 4.5 C 9.4 4.5 7.6 5.8 7.6 7.7 C 7.6 9.3 8.8 10.1 11 10.8 M 4.5 12 L 19.5 12 M 14.8 14.3 C 15.7 14.9 16.2 15.6 16.2 16.6 C 16.2 18.5 14.4 19.8 11.9 19.8 C 9.6 19.8 7.9 19 7.1 17.6';
  // stand-in
  static readonly pages: string = 'M 4.5 4.5 L 10.5 4.5 L 10.5 10.5 L 4.5 10.5 Z M 13.5 4.5 L 19.5 4.5 L 19.5 10.5 L 13.5 10.5 Z M 4.5 13.5 L 10.5 13.5 L 10.5 19.5 L 4.5 19.5 Z M 13.5 13.5 L 19.5 13.5 L 19.5 19.5 L 13.5 19.5 Z';
  // stand-in
  static readonly duplicate: string = 'M 8.5 8.5 L 19.5 8.5 L 19.5 19.5 L 8.5 19.5 Z M 15.5 8.5 L 15.5 4.5 L 4.5 4.5 L 4.5 15.5 L 8.5 15.5';
  // stand-in
  static readonly arrowUp: string = 'M 12 19.5 L 12 4.5 M 6 10.5 L 12 4.5 L 18 10.5';
  // stand-in
  static readonly arrowDown: string = 'M 12 4.5 L 12 19.5 M 6 13.5 L 12 19.5 L 18 13.5';
  static readonly image: string = 'M 4 5 L 20 5 L 20 19 L 4 19 Z M 4 16 L 9 11 L 13 15 L 15 13 L 20 18 M 15.5 7.2 C 16.218 7.2 16.8 7.782 16.8 8.5 C 16.8 9.218 16.218 9.8 15.5 9.8 C 14.782 9.8 14.2 9.218 14.2 8.5 C 14.2 7.782 14.782 7.2 15.5 7.2 Z';
  static readonly text: string = 'M 5 6.5 L 5 4.5 L 19 4.5 L 19 6.5 M 12 4.5 L 12 19.5 M 9 19.5 L 15 19.5';
  // stand-in
  static readonly grid: string = 'M 4.5 4.5 L 10.5 4.5 L 10.5 10.5 L 4.5 10.5 Z M 13.5 4.5 L 19.5 4.5 L 19.5 10.5 L 13.5 10.5 Z M 4.5 13.5 L 10.5 13.5 L 10.5 19.5 L 4.5 19.5 Z M 13.5 13.5 L 19.5 13.5 L 19.5 19.5 L 13.5 19.5 Z';
  // stand-in
  static readonly listView: string = 'M 8.5 6.5 L 20 6.5 M 8.5 12 L 20 12 M 8.5 17.5 L 20 17.5 M 4 6.5 L 5 6.5 M 4 12 L 5 12 M 4 17.5 L 5 17.5';
  // stand-in
  static readonly sort: string = 'M 7.5 4.5 L 7.5 19.5 M 4 16 L 7.5 19.5 L 11 16 M 16.5 19.5 L 16.5 4.5 M 13 8 L 16.5 4.5 L 20 8';
  // stand-in
  static readonly importFile: string = 'M 12 3.5 L 12 14 M 7.5 9.5 L 12 14 L 16.5 9.5 M 4.5 16 L 4.5 18.5 C 4.5 19.605 5.395 20.5 6.5 20.5 L 17.5 20.5 C 18.605 20.5 19.5 19.605 19.5 18.5 L 19.5 16';
  // stand-in
  static readonly info: string = 'M 12 3.5 C 16.694 3.5 20.5 7.306 20.5 12 C 20.5 16.694 16.694 20.5 12 20.5 C 7.306 20.5 3.5 16.694 3.5 12 C 3.5 7.306 7.306 3.5 12 3.5 Z M 12 11 L 12 16.5 M 12 7.5 L 12 7.6';
  // stand-in
  static readonly reading: string = 'M 3.5 5.5 C 6.5 5 9.5 5.5 12 7 C 14.5 5.5 17.5 5 20.5 5.5 L 20.5 18.5 C 17.5 18 14.5 18.5 12 20 C 9.5 18.5 6.5 18 3.5 18.5 Z M 12 7 L 12 20';
  // stand-in
  static readonly source: string = 'M 8.5 7 L 3.5 12 L 8.5 17 M 15.5 7 L 20.5 12 L 15.5 17 M 13.5 5 L 10.5 19';
  // stand-in
  static readonly link: string = 'M 10 14 C 11.1 15.1 12.9 15.1 14 14 L 17.5 10.5 C 18.6 9.4 18.6 7.6 17.5 6.5 C 16.4 5.4 14.6 5.4 13.5 6.5 L 12.5 7.5 M 14 10 C 12.9 8.9 11.1 8.9 10 10 L 6.5 13.5 C 5.4 14.6 5.4 16.4 6.5 17.5 C 7.6 18.6 9.4 18.6 10.5 17.5 L 11.5 16.5';
  // stand-in
  static readonly restore: string = 'M 4.5 12 C 4.5 7.858 7.858 4.5 12 4.5 C 16.142 4.5 19.5 7.858 19.5 12 C 19.5 16.142 16.142 19.5 12 19.5 C 9.6 19.5 7.5 18.4 6.1 16.6 M 4.5 7 L 4.5 12 L 9.5 12';
  // stand-in
  static readonly folderPlus: string = 'M 3.5 6.5 C 3.5 5.948 3.948 5.5 4.5 5.5 L 9 5.5 L 11 7.5 L 19.5 7.5 C 20.052 7.5 20.5 7.948 20.5 8.5 L 20.5 17.5 C 20.5 18.052 20.052 18.5 19.5 18.5 L 4.5 18.5 C 3.948 18.5 3.5 18.052 3.5 17.5 Z M 12 10.5 L 12 15.5 M 9.5 13 L 14.5 13';
  // stand-in
  static readonly move: string = 'M 3.5 6.5 C 3.5 5.948 3.948 5.5 4.5 5.5 L 9 5.5 L 11 7.5 L 19.5 7.5 C 20.052 7.5 20.5 7.948 20.5 8.5 L 20.5 17.5 C 20.5 18.052 20.052 18.5 19.5 18.5 L 4.5 18.5 C 3.948 18.5 3.5 18.052 3.5 17.5 Z M 9 13 L 15 13 M 12.5 10.5 L 15 13 L 12.5 15.5';
  // stand-in
  static readonly rename: string = 'M 4.5 19.5 L 5.6 14.9 L 15.6 4.9 C 16.378 4.138 17.622 4.138 18.4 4.9 L 19.1 5.6 C 19.862 6.378 19.862 7.622 19.1 8.4 L 9.1 18.4 Z M 13 19.5 L 19.5 19.5';
  // stand-in
  static readonly cloudSync: string = 'M 7 18.5 L 17 18.5 C 19.209 18.666 21.134 17.009 21.3 14.8 C 21.466 12.591 19.809 10.666 17.6 10.5 C 16.501 8.076 13.937 6.666 11.302 7.036 C 8.666 7.406 6.589 9.467 6.2 12.1 C 4.735 12.615 3.827 14.082 4.02 15.622 C 4.213 17.163 5.453 18.361 7 18.5 Z M 10 12.5 L 14.5 12.5 M 13 11 L 14.5 12.5 L 13 14 M 14.5 15.5 L 10 15.5 M 11.5 14 L 10 15.5 L 11.5 17';
  // stand-in
  static readonly cloudOff: string = 'M 7 18.5 L 17 18.5 C 19.209 18.666 21.134 17.009 21.3 14.8 C 21.466 12.591 19.809 10.666 17.6 10.5 C 16.501 8.076 13.937 6.666 11.302 7.036 C 8.666 7.406 6.589 9.467 6.2 12.1 C 4.735 12.615 3.827 14.082 4.02 15.622 C 4.213 17.163 5.453 18.361 7 18.5 Z M 4 4 L 20 20';
  // stand-in
  static readonly cloudAlert: string = 'M 7 18.5 L 17 18.5 C 19.209 18.666 21.134 17.009 21.3 14.8 C 21.466 12.591 19.809 10.666 17.6 10.5 C 16.501 8.076 13.937 6.666 11.302 7.036 C 8.666 7.406 6.589 9.467 6.2 12.1 C 4.735 12.615 3.827 14.082 4.02 15.622 C 4.213 17.163 5.453 18.361 7 18.5 Z M 12.6 10.5 L 12.6 14 M 12.6 16.2 L 12.6 16.3';
  // stand-in
  static readonly device: string = 'M 5.5 3.5 L 18.5 3.5 C 19.052 3.5 19.5 3.948 19.5 4.5 L 19.5 19.5 C 19.5 20.052 19.052 20.5 18.5 20.5 L 5.5 20.5 C 4.948 20.5 4.5 20.052 4.5 19.5 L 4.5 4.5 C 4.5 3.948 4.948 3.5 5.5 3.5 Z M 11 17.5 L 13 17.5';
  // stand-in
  static readonly scan: string = 'M 4 8 L 4 4 L 8 4 M 16 4 L 20 4 L 20 8 M 20 16 L 20 20 L 16 20 M 8 20 L 4 20 L 4 16 M 7 12 L 17 12';
  // stand-in
  static readonly qr: string = 'M 4 4 L 10 4 L 10 10 L 4 10 Z M 14 4 L 20 4 L 20 10 L 14 10 Z M 4 14 L 10 14 L 10 20 L 4 20 Z M 14 14 L 16 14 M 18 14 L 20 14 L 20 16 M 14 17 L 14 20 L 17 20 M 19.5 19.5 L 20 19.5';
  // stand-in
  static readonly key: string = 'M 8 15.5 C 9.933 15.5 11.5 13.933 11.5 12 C 11.5 10.067 9.933 8.5 8 8.5 C 6.067 8.5 4.5 10.067 4.5 12 C 4.5 13.933 6.067 15.5 8 15.5 Z M 11.5 12 L 20 12 L 20 15 M 17 12 L 17 14.5';
  // stand-in
  static readonly wifi: string = 'M 3 9 C 8.1 4.4 15.9 4.4 21 9 M 6 12.5 C 9.4 9.6 14.6 9.6 18 12.5 M 9 16 C 10.7 14.7 13.3 14.7 15 16 M 12 19 L 12 19.1';
  // stand-in
  static readonly cloud: string = 'M 7 18.5 L 17 18.5 C 19.209 18.666 21.134 17.009 21.3 14.8 C 21.466 12.591 19.809 10.666 17.6 10.5 C 16.501 8.076 13.937 6.666 11.302 7.036 C 8.666 7.406 6.589 9.467 6.2 12.1 C 4.735 12.615 3.827 14.082 4.02 15.622 C 4.213 17.163 5.453 18.361 7 18.5 Z';
  // stand-in
  static readonly server: string = 'M 4.5 4.5 L 19.5 4.5 L 19.5 10.5 L 4.5 10.5 Z M 4.5 13.5 L 19.5 13.5 L 19.5 19.5 L 4.5 19.5 Z M 7.5 7.5 L 7.6 7.5 M 7.5 16.5 L 7.6 16.5';
  // stand-in
  static readonly sparkle: string = 'M 12 3.5 L 13.6 10.4 L 20.5 12 L 13.6 13.6 L 12 20.5 L 10.4 13.6 L 3.5 12 L 10.4 10.4 Z';
  // stand-in
  // The inbox (flow 5, voice notes conversations): a tray.
  static readonly inbox: string = 'M 3.5 13.5 L 6 5.5 L 18 5.5 L 20.5 13.5 L 20.5 19.5 L 3.5 19.5 Z M 3.5 13.5 L 8.5 13.5 L 9.5 16 L 14.5 16 L 15.5 13.5 L 20.5 13.5';
  // The transcript (flow 5): a page with lines.
  static readonly transcript: string = 'M 6.5 3.5 L 17.5 3.5 C 18.881 3.5 20 4.619 20 6 L 20 18 C 20 19.381 18.881 20.5 17.5 20.5 L 6.5 20.5 C 5.119 20.5 4 19.381 4 18 L 4 6 C 4 4.619 5.119 3.5 6.5 3.5 Z M 8 8 L 16 8 M 8 12 L 16 12 M 8 16 L 13 16';
  static readonly waveform: string = 'M 4 12 L 7 12 L 9 6.5 L 12 17.5 L 15 9.5 L 17 14.5 L 20 12';
  // design/icons/play.svg
  static readonly play: string = 'M 7.5 4.8 L 7.5 19.2 A 0.8 0.8 0 0 0 8.7 19.9 L 20.1 12.7 A 0.8 0.8 0 0 0 20.1 11.3 L 8.7 4.1 A 0.8 0.8 0 0 0 7.5 4.8 Z';
  // design/icons/pause.svg
  static readonly pause: string = 'M 8.5 5 L 8.5 19 M 15.5 5 L 15.5 19';
  // design/icons/stop.svg
  static readonly stop: string = 'M 7.5 6 L 16.5 6 A 1.5 1.5 0 0 1 18 7.5 L 18 16.5 A 1.5 1.5 0 0 1 16.5 18 L 7.5 18 A 1.5 1.5 0 0 1 6 16.5 L 6 7.5 A 1.5 1.5 0 0 1 7.5 6 Z';
  // stand-in
  static readonly flag: string = 'M 6 20.5 L 6 3.5 M 6 4 L 16 4 L 14 8 L 16 12 L 6 12';
  // stand-in
  static readonly skipForward: string = 'M 20 12 C 20 7.582 16.418 4 12 4 C 7.582 4 4 7.582 4 12 C 4 16.418 7.582 20 12 20 M 20 4 L 20 9 M 20 8 L 15 8';
  // design/icons/skip-back.svg (the 15 s skip; other skip times keep skipForward and restore)
  static readonly skipBack15: string = 'M 4.5 12 A 7.5 7.5 0 1 0 6.7 6.7 M 4.5 3.5 L 4.5 7.2 L 8.2 7.2 M 10 10 L 10 15 M 13 10 L 15.5 10 M 13 10 L 13 12.2 L 14.2 12.2 A 1.4 1.4 0 0 1 14.2 15 L 13 15';
  // design/icons/skip-forward.svg
  static readonly skipForward15: string = 'M 19.5 12 A 7.5 7.5 0 1 1 17.3 6.7 M 19.5 3.5 L 19.5 7.2 L 15.8 7.2 M 9.5 10 L 9.5 15 M 12.5 10 L 15 10 M 12.5 10 L 12.5 12.2 L 13.7 12.2 A 1.4 1.4 0 0 1 13.7 15 L 12.5 15';
  // design/icons/tablet.svg
  static readonly tablet: string = 'M 6.5 3.5 L 17.5 3.5 A 1 1 0 0 1 18.5 4.5 L 18.5 19.5 A 1 1 0 0 1 17.5 20.5 L 6.5 20.5 A 1 1 0 0 1 5.5 19.5 L 5.5 4.5 A 1 1 0 0 1 6.5 3.5 Z M 11 17.5 L 13 17.5';
  // design/icons/phone.svg
  static readonly phone: string = 'M 8.5 3.5 L 15.5 3.5 A 1 1 0 0 1 16.5 4.5 L 16.5 19.5 A 1 1 0 0 1 15.5 20.5 L 8.5 20.5 A 1 1 0 0 1 7.5 19.5 L 7.5 4.5 A 1 1 0 0 1 8.5 3.5 Z M 11 17.5 L 13 17.5';
  // design/icons/laptop.svg
  static readonly laptop: string = 'M 5.5 6 L 18.5 6 A 1 1 0 0 1 19.5 7 L 19.5 16 L 4.5 16 L 4.5 7 A 1 1 0 0 1 5.5 6 Z M 2.5 18.5 L 21.5 18.5';
  // design/icons/lock-shield.svg: a locked notebook (PAG-25)
  static readonly lockShield: string = 'M 12 3.25 L 19 6 L 19 11.5 C 19 15.7 16.1 19.1 12 20.75 C 7.9 19.1 5 15.7 5 11.5 L 5 6 Z M 9.5 12 L 14.5 12 L 14.5 16 L 9.5 16 Z M 10.5 12 L 10.5 10.75 C 10.5 9.92 11.17 9.25 12 9.25 C 12.83 9.25 13.5 9.92 13.5 10.75 L 13.5 12';
  static readonly lock: string = 'M 6.5 10.5 L 17.5 10.5 L 17.5 19.5 L 6.5 19.5 Z M 8.5 10.5 L 8.5 8 C 8.5 6.067 10.067 4.5 12 4.5 C 13.933 4.5 15.5 6.067 15.5 8 L 15.5 10.5';
  // stand-in: design/icons/lock.svg with the shackle open
  static readonly lockOpen: string = 'M 6.5 10.5 L 17.5 10.5 L 17.5 19.5 L 6.5 19.5 Z M 8.5 10.5 L 8.5 6.5 C 8.5 4.567 10.067 3 12 3 C 13.933 3 15.5 4.567 15.5 6.5 L 15.5 7';
  // stand-in
  static readonly fingerprint: string = 'M 7 9.5 C 7.9 6.9 10.1 5.5 12 5.5 C 15 5.5 17 7.8 17 11 L 17 13 M 9.5 19 C 10.2 17.4 10.5 15.6 10.5 13.5 L 10.5 11.5 C 10.5 10.7 11.2 10 12 10 C 12.8 10 13.5 10.7 13.5 11.5 L 13.5 13.5 C 13.5 15.8 13 17.8 12.2 19.5 M 7 12.5 L 7 13.5 C 7 15 6.7 16.4 6.2 17.6 M 16.6 16 C 16.4 17 16.1 18 15.7 18.9';
  // stand-in
  static readonly archive: string = 'M 3.5 4.5 L 20.5 4.5 L 20.5 8.5 L 3.5 8.5 Z M 5 8.5 L 5 19.5 L 19 19.5 L 19 8.5 M 10 12 L 14 12';
  // stand-in: three linked nodes (MD-22)
  static readonly graph: string = 'M 12 2.5 C 13.381 2.5 14.5 3.619 14.5 5 C 14.5 6.381 13.381 7.5 12 7.5 C 10.619 7.5 9.5 6.381 9.5 5 C 9.5 3.619 10.619 2.5 12 2.5 Z M 5.5 16.5 C 6.881 16.5 8 17.619 8 19 C 8 20.381 6.881 21.5 5.5 21.5 C 4.119 21.5 3 20.381 3 19 C 3 17.619 4.119 16.5 5.5 16.5 Z M 18.5 16.5 C 19.881 16.5 21 17.619 21 19 C 21 20.381 19.881 21.5 18.5 21.5 C 17.119 21.5 16 20.381 16 19 C 16 17.619 17.119 16.5 18.5 16.5 Z M 10.8 7.2 L 6.8 16.8 M 13.2 7.2 L 17.2 16.8 M 8 19 L 16 19';
  // stand-in
  static readonly filter: string = 'M 4 6 L 20 6 M 7 12 L 17 12 M 10 18 L 14 18';
  // stand-in
  static readonly fit: string = 'M 4 9 L 4 4 L 9 4 M 15 4 L 20 4 L 20 9 M 20 15 L 20 20 L 15 20 M 9 20 L 4 20 L 4 15';
  // stand-in
  static readonly expand: string = 'M 14 4 L 20 4 L 20 10 M 20 4 L 13 11 M 10 20 L 4 20 L 4 14 M 4 20 L 11 13';
  // Stand-ins for the selection bar (flow 2, Lasso A3), as on Android.
  static readonly scissors: string = 'M 8.5 7 C 8.5 8.381 7.381 9.5 6 9.5 C 4.619 9.5 3.5 8.381 3.5 7 C 3.5 5.619 4.619 4.5 6 4.5 C 7.381 4.5 8.5 5.619 8.5 7 Z M 8.5 17 C 8.5 18.381 7.381 19.5 6 19.5 C 4.619 19.5 3.5 18.381 3.5 17 C 3.5 15.619 4.619 14.5 6 14.5 C 7.381 14.5 8.5 15.619 8.5 17 Z M 8 8.5 L 19.5 17.5 M 8 15.5 L 19.5 6.5';
  static readonly copy: string = 'M 8.5 8.5 L 19.5 8.5 L 19.5 19.5 L 8.5 19.5 Z M 15.5 8.5 L 15.5 4.5 L 4.5 4.5 L 4.5 15.5 L 8.5 15.5';
  static readonly palette: string = 'M 12 3.5 C 7.3 3.5 3.5 7.3 3.5 12 C 3.5 16.7 7.3 20.5 12 20.5 C 13 20.5 13.5 19.8 13.5 19 C 13.5 18 12.8 17.6 12.8 16.8 C 12.8 15.9 13.5 15.3 14.4 15.3 L 16.5 15.3 C 18.7 15.3 20.5 13.5 20.5 11.3 C 20.5 7 16.7 3.5 12 3.5 Z M 8 11.5 L 8.1 11.5 M 10.5 7.8 L 10.6 7.8 M 14.5 7.8 L 14.6 7.8 M 17 11.2 L 17.1 11.2';
}
