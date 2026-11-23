// SPDX-License-Identifier: GPL-3.0-or-later

// Where the pen may start a stroke. On a phone the editor shows grey below the page, on a tablet
// beside it; the page alone takes ink and canvas objects (as on iPad and Android, #387).

/** Tools that may start off the page: they act on what is there, and write nothing. */
const OFF_PAGE_TOOLS: string[] = ['lasso', 'eraser', 'laser'];

/**
 * Whether a stroke with [tool] may start at page point ([x], [y]) on a page [pageW] × [pageH] pt.
 * A whiteboard has no edge.
 */
export function strokeStartsAt(x: number, y: number, pageW: number, pageH: number, tool: string, whiteboard: boolean): boolean {
  if (whiteboard || OFF_PAGE_TOOLS.indexOf(tool) >= 0) {
    return true;
  }
  return x >= 0 && y >= 0 && x <= pageW && y <= pageH;
}
