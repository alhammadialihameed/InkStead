// SPDX-License-Identifier: GPL-3.0-or-later

// Line icons for the PDF and EPUB readers (M3), in the same 24-unit grid and one-space token
// format as IconPaths.ets. Stand-ins until design/icons has them; replace together with the
// IconPaths generator.
export class DocIcons {
  /** Text selection: an I-beam. */
  static readonly textSelect: string = 'M 9 4.5 L 15 4.5 M 9 19.5 L 15 19.5 M 12 4.5 L 12 19.5';
  /** Excerpt pen: scissors. */
  static readonly scissors: string = 'M 6.5 4.5 C 8.157 4.5 9.5 5.843 9.5 7.5 C 9.5 9.157 8.157 10.5 6.5 10.5 C 4.843 10.5 3.5 9.157 3.5 7.5 C 3.5 5.843 4.843 4.5 6.5 4.5 Z M 6.5 13.5 C 8.157 13.5 9.5 14.843 9.5 16.5 C 9.5 18.157 8.157 19.5 6.5 19.5 C 4.843 19.5 3.5 18.157 3.5 16.5 C 3.5 14.843 4.843 13.5 6.5 13.5 Z M 9 9 L 20.5 18 M 9 15 L 20.5 6';
  /** Export or share: a box with an arrow out. */
  static readonly share: string = 'M 12 3.5 L 12 14.5 M 8 7.5 L 12 3.5 L 16 7.5 M 6.5 11 L 4.5 11 L 4.5 20.5 L 19.5 20.5 L 19.5 11 L 17.5 11';
  /** Extra margin: a page with space on its right. */
  static readonly margin: string = 'M 4.5 4.5 L 13.5 4.5 L 13.5 19.5 L 4.5 19.5 Z M 16.5 4.5 L 19.5 4.5 M 16.5 9.5 L 19.5 9.5 M 16.5 14.5 L 19.5 14.5 M 16.5 19.5 L 19.5 19.5';
  /** Contents: lines of a table of contents. */
  static readonly contents: string = 'M 4.5 6.5 L 5.5 6.5 M 8.5 6.5 L 19.5 6.5 M 4.5 12 L 5.5 12 M 10.5 12 L 19.5 12 M 4.5 17.5 L 5.5 17.5 M 10.5 17.5 L 19.5 17.5';
  /** Text and display (EPUB): a small and a large A. */
  static readonly textSize: string = 'M 3.5 18.5 L 7 9.5 L 10.5 18.5 M 4.8 15.5 L 9.2 15.5 M 11 18.5 L 15.5 5.5 L 20 18.5 M 12.7 14 L 18.3 14';
  /** Form fields: a text box with a caret. */
  static readonly form: string = 'M 3.5 7.5 L 20.5 7.5 L 20.5 16.5 L 3.5 16.5 Z M 7.5 10 L 7.5 14';
  static readonly zoomIn: string = 'M 10.5 4.5 C 13.814 4.5 16.5 7.186 16.5 10.5 C 16.5 13.814 13.814 16.5 10.5 16.5 C 7.186 16.5 4.5 13.814 4.5 10.5 C 4.5 7.186 7.186 4.5 10.5 4.5 Z M 15 15 L 19.5 19.5 M 10.5 8 L 10.5 13 M 8 10.5 L 13 10.5';
  static readonly zoomOut: string = 'M 10.5 4.5 C 13.814 4.5 16.5 7.186 16.5 10.5 C 16.5 13.814 13.814 16.5 10.5 16.5 C 7.186 16.5 4.5 13.814 4.5 10.5 C 4.5 7.186 7.186 4.5 10.5 4.5 Z M 15 15 L 19.5 19.5 M 8 10.5 L 13 10.5';
  /** Web page: a globe. */
  static readonly web: string = 'M 12 3.5 C 16.694 3.5 20.5 7.306 20.5 12 C 20.5 16.694 16.694 20.5 12 20.5 C 7.306 20.5 3.5 16.694 3.5 12 C 3.5 7.306 7.306 3.5 12 3.5 Z M 3.5 12 L 20.5 12 M 12 3.5 C 14.5 6 14.5 18 12 20.5 M 12 3.5 C 9.5 6 9.5 18 12 20.5';
}
