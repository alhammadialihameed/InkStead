// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * Whether the tray draws its tools standing in it (flow 2, Writing A2; drawn flat by InkTrayPen, the
 * owner's choice of 2026-11-24), on tablets and on
 * phones (`e2-phone-write`, #175): along the bottom, so not on a side, and not in e-ink mode, where
 * the line icons read better.
 */
export function drawsTrayObjects(vertical: boolean, eink: boolean): boolean {
  return !vertical && !eink;
}

/** The tools the tray can draw as objects; the others keep their line icon. */
export function hasTrayObject(tool: string): boolean {
  return ['ballpoint', 'fountain', 'pencil', 'highlighter', 'eraser', 'lasso', 'calligraphy', 'brush',
    'softpaint', 'watercolor', 'tape', 'shape', 'text', 'laser', 'measure', 'space', 'ruler'].indexOf(tool) >= 0;
}
