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
}
