// SPDX-License-Identifier: GPL-3.0-or-later

// Sticky notes (PAG-26, docs/spec/tools/sticky-notes.md). The canvas API hands notes over as objects of
// an unknown kind with their JSON; the core keeps their box (the open note grown with its text, or the
// 20 mm square of a folded one), their text and their ink, which is page ink anchored to the note and
// hidden by the core while it is folded.

import { InkStickyPaper } from 'inkdesign';
import { CanvasObject } from 'libinkstead_ohos.so';
import { canvasColor } from '../editor/InkGeometry';
import { jArr, jBool, Json, jStr, parseJson } from './CanvasObjects';

/** 60 mm and 20 mm, in pt; the room around a note's text and its size (the core's). */
export const STICKY_SIDE: number = 60 * 72 / 25.4;
export const STICKY_FOLDED: number = 20 * 72 / 25.4;
export const STICKY_PADDING: number = 8;
export const STICKY_TEXT_SIZE: number = 14;

export class StickyNote {
  id: string = '';
  color: string = InkStickyPaper.colors[0];
  folded: boolean = false;
  text: string = '';

  static of(o: CanvasObject): StickyNote | undefined {
    const json = parseJson(o.json);
    if (jStr(json, 'type', '') !== 'sticky') {
      return undefined;
    }
    const note = new StickyNote();
    note.id = o.id;
    const color = jStr(json, 'color', '');
    note.color = InkStickyPaper.colors.indexOf(color) >= 0 || (color.length === 9 && color.startsWith('#')) ?
      color : InkStickyPaper.colors[0];
    note.folded = jBool(json, 'folded', false);
    // The core keeps the text in a text child; the stub in `md`.
    note.text = jStr(json, 'md', '');
    for (const child of jArr(json, 'children')) {
      const c = child as Json;
      if (jStr(c, 'type', '') === 'text') {
        note.text = jStr(c, 'md', '');
        break;
      }
    }
    return note;
  }

  /** The first line without Markdown markers: what a folded note shows and the screen reader reads. */
  firstLine(): string {
    for (const line of this.text.split('\n')) {
      let t = line.trim();
      while (t.startsWith('#')) {
        t = t.substring(1);
      }
      t = t.trim();
      for (const marker of ['- [ ] ', '- [x] ', '- ', '* ']) {
        if (t.startsWith(marker)) {
          t = t.substring(marker.length);
        }
      }
      t = t.split('**').join('').split('`').join('').trim();
      if (t.length > 0) {
        return t;
      }
    }
    return '';
  }

  /** The JSON of a new note with its top left corner at (x, y); the core fills in the rest. */
  static newJson(x: number, y: number, color: string, folded: boolean, md: string = ''): string {
    const children: Object[] = [];
    if (md.length > 0) {
      // A note with text (Put on page from the Ask card): a text child, in the note's own coordinates.
      const text: Record<string, Object> = {
        'type': 'text', 'x': STICKY_PADDING, 'y': STICKY_PADDING, 'w': STICKY_SIDE - 2 * STICKY_PADDING, 'md': md
      };
      children.push(text);
    }
    const body: Record<string, Object> = {
      'type': 'sticky', 'x': x, 'y': y, 'w': STICKY_SIDE, 'h': STICKY_SIDE, 'rot': 0, 'folded': folded,
      'children': children
    };
    if (md.length > 0) {
      // The stub keeps a note's text in `md`.
      body['md'] = md;
    }
    if (InkStickyPaper.colors.indexOf(color) >= 0) {
      body['color'] = color;
    }
    return JSON.stringify(body);
  }
}

/** The box a note shows: the 20 mm square at its top left corner when folded, or the open note. */
export function stickyShownRect(o: CanvasObject, note: StickyNote): number[] {
  return note.folded ? [o.x, o.y, STICKY_FOLDED, STICKY_FOLDED] : [o.x, o.y, o.w, Math.max(o.h, 1)];
}

/**
 * Draws a sticky note (flow 2 `Sticky note: open`, `Sticky notes: folded`): paper in its color with a
 * soft shadow, its text, and folded the first line and a turned-down corner. False for other objects.
 * Its ink is drawn with the rest of the ink. `editing` is the object being typed in.
 */
export function drawStickyNote(ctx: CanvasRenderingContext2D, o: CanvasObject, hair: number, editing: string,
  fontFamily: string): boolean {
  const note = StickyNote.of(o);
  if (note === undefined) {
    return false;
  }
  const r = stickyShownRect(o, note);
  ctx.save();
  ctx.shadowColor = canvasColor(InkStickyPaper.shadow, 1);
  ctx.shadowBlur = 4 * hair;
  ctx.shadowOffsetY = 1.5 * hair;
  ctx.fillStyle = canvasColor(note.color, 1);
  ctx.fillRect(r[0], r[1], r[2], r[3]);
  ctx.restore();
  ctx.fillStyle = canvasColor(InkStickyPaper.ink, 1);
  if (note.folded) {
    const corner = r[2] * 0.28;
    ctx.save();
    ctx.fillStyle = canvasColor(InkStickyPaper.fold, 1);
    ctx.beginPath();
    ctx.moveTo(r[0] + r[2] - corner, r[1] + r[3]);
    ctx.lineTo(r[0] + r[2], r[1] + r[3] - corner);
    ctx.lineTo(r[0] + r[2] - corner, r[1] + r[3] - corner);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
    drawStickyLines(ctx, note.firstLine(), r[0] + 4, r[1] + 4, r[2] - 8, r[3] - 8, 9, 3, fontFamily);
    return true;
  }
  if (o.id !== editing && note.text.length > 0) {
    drawStickyLines(ctx, note.text, r[0] + STICKY_PADDING, r[1] + STICKY_PADDING, r[2] - 2 * STICKY_PADDING,
      r[3] - 2 * STICKY_PADDING, STICKY_TEXT_SIZE, 0, fontFamily);
  }
  return true;
}

/** Wraps `text` into `w` by words; at most `lines` lines (0: as many as fit in `h`). */
function drawStickyLines(ctx: CanvasRenderingContext2D, text: string, x: number, y: number, w: number, h: number,
  size: number, lines: number, fontFamily: string): void {
  ctx.save();
  ctx.beginPath();
  ctx.rect(x, y, w, h);
  ctx.clip();
  ctx.font = `${size}px ${fontFamily}`;
  ctx.textBaseline = 'top';
  const lineHeight = size * 1.3;
  let row = 0;
  const maxRows = lines > 0 ? lines : Math.max(1, Math.floor(h / lineHeight));
  for (const paragraph of text.split('\n')) {
    let line = '';
    for (const word of paragraph.split(' ')) {
      const next = line.length === 0 ? word : `${line} ${word}`;
      if (line.length > 0 && ctx.measureText(next).width > w) {
        ctx.fillText(line, x, y + row * lineHeight);
        row++;
        line = word;
        if (row >= maxRows) {
          ctx.restore();
          return;
        }
      } else {
        line = next;
      }
    }
    ctx.fillText(line, x, y + row * lineHeight);
    row++;
    if (row >= maxRows) {
      break;
    }
  }
  ctx.restore();
}
