// SPDX-License-Identifier: GPL-3.0-or-later

// Sticky note paper (PAG-26): the five paper colors (yellow, pink, blue, green, orange) and the ink of
// a note's text. Notes are paper, like the page: the same in light and dark. The same values as the
// core's objects::sticky::COLORS, which every new note gets from the core.
export class InkStickyPaper {
  static readonly colors: string[] = ['#FFE9A8FF', '#FFD3DCFF', '#CFE6FFFF', '#D3F1D0FF', '#FFDDB8FF'];
  static readonly ink: string = '#1A1A1AFF';
  static readonly shadow: string = '#33000000';
  static readonly fold: string = '#1F000000';
}
