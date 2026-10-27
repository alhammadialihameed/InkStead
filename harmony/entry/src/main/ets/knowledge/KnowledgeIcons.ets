// SPDX-License-Identifier: GPL-3.0-or-later

// Line icons for the knowledge screens, callouts and blocks, in the IconPaths format (24 grid,
// commands and numbers separated by single spaces) so InkIcon can draw and tint them. Drawn in
// the style of design/icons; stand-ins until the design folder has its own versions.

const CIRCLE: string = 'M 12 3.5 C 16.694 3.5 20.5 7.306 20.5 12 C 20.5 16.694 16.694 20.5 12 20.5 ' +
  'C 7.306 20.5 3.5 16.694 3.5 12 C 3.5 7.306 7.306 3.5 12 3.5 Z';

export class KIcons {
  static readonly pencil: string = 'M 4 20 L 8 19 L 19 8 L 16 5 L 5 16 Z M 14 7 L 17 10';
  static readonly clipboard: string = 'M 8 4.5 L 16 4.5 L 16 7 L 8 7 Z M 8 5.5 L 6 5.5 L 6 20.5 L 18 20.5 L 18 5.5 ' +
    'L 16 5.5 M 9 11 L 15 11 M 9 14.5 L 15 14.5 M 9 18 L 13 18';
  static readonly info: string = `${CIRCLE} M 12 11 L 12 16.5 M 12 7.5 L 12 8`;
  static readonly checkCircle: string = `${CIRCLE} M 8.5 12 L 11 14.5 L 15.5 9.5`;
  static readonly flame: string = 'M 12 3.5 C 12 7 16.5 9 16.5 14 C 16.5 17.5 14.5 20.5 12 20.5 C 9.5 20.5 7.5 17.5 ' +
    '7.5 14.5 C 7.5 12 9 10.5 10 9.5 C 10 11.5 11 12.5 12 12.5 C 12 9.5 10.5 6.5 12 3.5 Z';
  static readonly check: string = 'M 5 12.5 L 10 17.5 L 19 7';
  static readonly help: string = `${CIRCLE} M 9.5 9.5 C 9.5 8 10.6 7 12 7 C 13.4 7 14.5 8 14.5 9.3 C 14.5 11.3 12 ` +
    '11.5 12 13.5 M 12 16.5 L 12 17';
  static readonly alert: string = 'M 12 4 L 21 19.5 L 3 19.5 Z M 12 10 L 12 14 M 12 16.5 L 12 17';
  static readonly cross: string = 'M 6 6 L 18 18 M 18 6 L 6 18';
  static readonly zap: string = 'M 13 3 L 5 13.5 L 11.5 13.5 L 10.5 21 L 19 10 L 12.5 10 Z';
  static readonly bug: string = 'M 12 7 C 14.761 7 16.5 9.5 16.5 13 C 16.5 16.5 14.5 20 12 20 C 9.5 20 7.5 16.5 7.5 ' +
    '13 C 7.5 9.5 9.239 7 12 7 Z M 9.5 7.5 L 8 5 M 14.5 7.5 L 16 5 M 7.5 12 L 4 11 M 16.5 12 L 20 11 M 7.5 16 L 4.5 ' +
    '17.5 M 16.5 16 L 19.5 17.5 M 12 10 L 12 20';
  static readonly list: string = 'M 9 6.5 L 20 6.5 M 9 12 L 20 12 M 9 17.5 L 20 17.5 M 4.5 6.5 L 5 6.5 M 4.5 12 L 5 ' +
    '12 M 4.5 17.5 L 5 17.5';
  static readonly quote: string = 'M 5 11 L 10 11 L 10 16 L 5 16 Z M 5 11 C 5 8 6.5 6.5 9 6 M 14 11 L 19 11 L 19 16 ' +
    'L 14 16 Z M 14 11 C 14 8 15.5 6.5 18 6';
  static readonly calendar: string = 'M 4.5 6 L 19.5 6 L 19.5 20 L 4.5 20 Z M 4.5 10 L 19.5 10 M 8.5 3.5 L 8.5 7.5 ' +
    'M 15.5 3.5 L 15.5 7.5';
  static readonly bell: string = 'M 6 17 L 18 17 C 16.5 15.5 16.5 13.5 16.5 11 C 16.5 8 14.5 5.5 12 5.5 C 9.5 5.5 ' +
    '7.5 8 7.5 11 C 7.5 13.5 7.5 15.5 6 17 Z M 10 19.5 C 10.5 20.3 11.2 20.7 12 20.7 C 12.8 20.7 13.5 20.3 14 19.5 ' +
    'M 12 3.5 L 12 5.5';
  static readonly repeat: string = 'M 5 11 C 5 8 7 6.5 10 6.5 L 18 6.5 M 15.5 4 L 18 6.5 L 15.5 9 M 19 13 C 19 16 17 ' +
    '17.5 14 17.5 L 6 17.5 M 8.5 15 L 6 17.5 L 8.5 20';
  static readonly flag: string = 'M 6 21 L 6 4 M 6 4.5 L 17.5 4.5 L 15 8.5 L 17.5 12.5 L 6 12.5';
  static readonly table: string = 'M 4 5 L 20 5 L 20 19 L 4 19 Z M 4 9.5 L 20 9.5 M 4 14.25 L 20 14.25 M 10 5 L 10 19';
  static readonly kanban: string = 'M 4 5 L 9 5 L 9 19 L 4 19 Z M 10.5 5 L 15.5 5 L 15.5 14 L 10.5 14 Z M 17 5 ' +
    'L 20.5 5 L 20.5 11 L 17 11 Z';
  static readonly cards: string = 'M 4 5 L 11 5 L 11 11 L 4 11 Z M 13 5 L 20 5 L 20 11 L 13 11 Z M 4 13 L 11 13 ' +
    'L 11 19 L 4 19 Z M 13 13 L 20 13 L 20 19 L 13 19 Z';
  static readonly present: string = 'M 3.5 5 L 20.5 5 L 20.5 16 L 3.5 16 Z M 12 16 L 12 19.5 M 8.5 20 L 15.5 20 ' +
    'M 10 8.5 L 14.5 10.5 L 10 12.5 Z';
  static readonly copy: string = 'M 8 8 L 19 8 L 19 20 L 8 20 Z M 5 16 L 5 4 L 16 4';
  static readonly template: string = 'M 5 4 L 19 4 L 19 20 L 5 20 Z M 8 8 L 16 8 M 8 12 L 12 12 M 14 12 L 16 12 ' +
    'M 8 16 L 16 16';
  static readonly archive: string = 'M 4 5 L 20 5 L 20 9 L 4 9 Z M 5.5 9 L 5.5 19.5 L 18.5 19.5 L 18.5 9 M 10 13 ' +
    'L 14 13';
  static readonly columns: string = 'M 4 5 L 20 5 L 20 19 L 4 19 Z M 12 5 L 12 19';
  static readonly math: string = 'M 5 7 L 19 7 M 9 7 L 8 18 M 15 7 L 15 16 C 15 17.5 16 18 17 17.5';
  static readonly diagram: string = 'M 9 4 L 15 4 L 15 8 L 9 8 Z M 4 16 L 10 16 L 10 20 L 4 20 Z M 14 16 L 20 16 ' +
    'L 20 20 L 14 20 Z M 12 8 L 12 12 M 7 16 L 7 12 L 17 12 L 17 16';
  static readonly code: string = 'M 8.5 7 L 3.5 12 L 8.5 17 M 15.5 7 L 20.5 12 L 15.5 17';
  static readonly checklist: string = 'M 4 6 L 6 8 L 9 4.5 M 11.5 6.5 L 20 6.5 M 4 12.5 L 6 14.5 L 9 11 M 11.5 13 ' +
    'L 20 13 M 5 18 L 8 18 L 8 21 L 5 21 Z M 11.5 19.5 L 20 19.5';
  static readonly box: string = 'M 5 5 L 19 5 L 19 19 L 5 19 Z';
  static readonly boxChecked: string = 'M 5 5 L 19 5 L 19 19 L 5 19 Z M 8 12 L 11 15 L 16 9';
  static readonly grip: string = 'M 9 6 L 9.5 6 M 14.5 6 L 15 6 M 9 12 L 9.5 12 M 14.5 12 L 15 12 M 9 18 L 9.5 18 ' +
    'M 14.5 18 L 15 18';
  static readonly clock: string = `${CIRCLE} M 12 7.5 L 12 12 L 15 14`;
  static readonly inbox: string = 'M 4 13 L 4 19 L 20 19 L 20 13 L 16.5 5 L 7.5 5 Z M 4 13 L 9 13 C 9 14.7 10.3 ' +
    '16 12 16 C 13.7 16 15 14.7 15 13 L 20 13';
  static readonly today: string = 'M 4.5 6 L 19.5 6 L 19.5 20 L 4.5 20 Z M 4.5 10 L 19.5 10 M 8.5 3.5 L 8.5 7.5 ' +
    'M 15.5 3.5 L 15.5 7.5 M 10.5 14 L 13.5 14 L 13.5 17 L 10.5 17 Z';
  static readonly next: string = 'M 9 5 L 16 12 L 9 19';
  static readonly prev: string = 'M 15 5 L 8 12 L 15 19';
  static readonly ink: string = 'M 4 17 C 6 13 8 11 9.5 13 C 11 15 12.5 15 14 12 C 15.5 9 17 8 20 9 M 4 20.5 L 20 20.5';
  static readonly expand: string = 'M 4 9 L 4 4 L 9 4 M 15 4 L 20 4 L 20 9 M 20 15 L 20 20 L 15 20 M 9 20 L 4 20 L 4 15';
  static readonly timer: string = `${CIRCLE} M 12 12 L 12 8 M 10 2.5 L 14 2.5`;
}

/** The icon of a callout by the shared icon name (CalloutType.icon). */
export function calloutIcon(name: string): string {
  switch (name) {
    case 'clipboard':
      return KIcons.clipboard;
    case 'info':
      return KIcons.info;
    case 'checkCircle':
      return KIcons.checkCircle;
    case 'flame':
      return KIcons.flame;
    case 'check':
      return KIcons.check;
    case 'help':
      return KIcons.help;
    case 'alert':
      return KIcons.alert;
    case 'cross':
      return KIcons.cross;
    case 'zap':
      return KIcons.zap;
    case 'bug':
      return KIcons.bug;
    case 'list':
      return KIcons.list;
    case 'quote':
      return KIcons.quote;
    default:
      return KIcons.pencil;
  }
}
