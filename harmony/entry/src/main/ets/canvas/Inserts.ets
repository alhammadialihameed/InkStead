// SPDX-License-Identifier: GPL-3.0-or-later

import { Rect } from 'libinkstead_ohos.so';

// The JSON of new objects from the Insert menu (PAG-14 to PAG-18, LRN-01 step 10, PAG-13). The
// core fills in id, layer, z and rot; these only carry what the person chose. Pure code.

/** Default column width and row height of a new table, in pt. */
export const TABLE_COL_W = 96;
export const TABLE_ROW_H = 28;
/** The table size picker goes up to 8 by 10. */
export const TABLE_MAX_COLS = 8;
export const TABLE_MAX_ROWS = 10;
/** New images take at most this share of the page width. */
export const IMAGE_MAX_SHARE = 0.6;

function q(s: string): string {
  return JSON.stringify(s);
}

function n(v: number): string {
  return `${Math.round(v * 100) / 100}`;
}

/** A rows by cols table at a point, the first row a header row. */
export function newTable(rows: number, cols: number, x: number, y: number, rtl: boolean): string {
  const r = Math.max(1, Math.min(TABLE_MAX_ROWS, Math.round(rows)));
  const c = Math.max(1, Math.min(TABLE_MAX_COLS, Math.round(cols)));
  const colList: string[] = [];
  for (let i = 0; i < c; i++) {
    colList.push(`{"id":"c${i + 1}","w":${TABLE_COL_W}}`);
  }
  const rowList: string[] = [];
  for (let i = 0; i < r; i++) {
    rowList.push(`{"id":"r${i + 1}","h":${TABLE_ROW_H}${i === 0 ? ',"header":true' : ''}}`);
  }
  return `{"type":"table","x":${n(x)},"y":${n(y)},"w":${c * TABLE_COL_W},"h":${r * TABLE_ROW_H},` +
    `"cols":[${colList.join(',')}],"rows":[${rowList.join(',')}],"cells":{},` +
    `"style":{"borders":"all","alternate":false,"dir":"${rtl ? 'rtl' : 'ltr'}"}}`;
}

/** The size of an image placed on a page: its own size in pt, shrunk to fit the page share. */
export function imageSize(pxW: number, pxH: number, pageW: number): number[] {
  const w = Math.max(1, pxW) * 0.75;
  const h = Math.max(1, pxH) * 0.75;
  const max = Math.max(24, pageW * IMAGE_MAX_SHARE);
  const k = w > max ? max / w : 1;
  return [w * k, h * k];
}

export function newImage(src: string, x: number, y: number, w: number, h: number, alt: string): string {
  return `{"type":"image","x":${n(x)},"y":${n(y)},"w":${n(w)},"h":${n(h)},"src":${q(src)},"alt":${q(alt)},` +
    `"opacity":1}`;
}

export function newSticker(src: string, packId: string, stickerId: string, x: number, y: number,
  size: number): string {
  return `{"type":"sticker","x":${n(x)},"y":${n(y)},"w":${n(size)},"h":${n(size)},"src":${q(src)},` +
    `"pack":${q(packId)},"sticker":${q(stickerId)}}`;
}

/**
 * A checkbox (the shape the spec fixes): the label is a list of stroke ids (empty for a new box)
 * and the task has no due date yet.
 */
export function newCheckbox(x: number, y: number, size: number): string {
  return `{"type":"checkbox","x":${n(x)},"y":${n(y)},"w":${n(size)},"h":${n(size)},"checked":false,` +
    `"label":[],"task":{"due":null}}`;
}

export function newFrame(r: Rect, name: string): string {
  return `{"type":"frame","x":${n(r.x)},"y":${n(r.y)},"w":${n(r.width)},"h":${n(r.height)},"name":${q(name)}}`;
}

export function newLinkCard(url: string, title: string, x: number, y: number): string {
  return `{"type":"linkcard","x":${n(x)},"y":${n(y)},"w":240,"h":64,"url":${q(url)},"title":${q(title)}}`;
}

/** A link area over a part of the page (PAG-12): tapping it follows `target`. */
export function newLinkArea(r: Rect, target: string): string {
  return `{"type":"link","x":${n(r.x)},"y":${n(r.y)},"w":${n(r.width)},"h":${n(r.height)},"target":${q(target)}}`;
}

/** A text box with Markdown already in it ("Put on page" from the planner calendar). */
export function newTextWith(x: number, y: number, w: number, md: string): string {
  return `{"type":"text","x":${n(x)},"y":${n(y)},"w":${n(w)},"h":-1,"md":${q(md)},"style":{"font":"system","size":14}}`;
}

/** Where a new object goes: the middle of the visible part of the page, kept on the page. */
export function placeAt(visible: Rect, pageW: number, pageH: number, w: number, h: number, board: boolean): number[] {
  let x = visible.x + (visible.width - w) / 2;
  let y = visible.y + (visible.height - h) / 2;
  if (!board) {
    x = Math.max(0, Math.min(pageW - w, x));
    y = Math.max(0, Math.min(pageH - h, y));
  }
  return [x, y];
}

/** A web address as typed: adds https:// when there is no scheme. Empty when it is not one. */
export function normalizeUrl(text: string): string {
  const t = text.trim();
  if (t.length === 0 || /\s/.test(t)) {
    return '';
  }
  if (/^[a-z][a-z0-9+.-]*:/i.test(t)) {
    return t;
  }
  return t.indexOf('.') > 0 ? `https://${t}` : '';
}

/**
 * What a typed link becomes (PAG-12): a web address stays a plain URL, anything else is a library
 * link in the `[[Path/Name.ink#p-id]]` form. Library names win when the text ends in a known suffix.
 */
export function typedLinkTarget(text: string): string {
  const t = text.trim();
  if (t.length === 0) {
    return '';
  }
  if (t.startsWith('[[') && t.endsWith(']]')) {
    return t;
  }
  const file = t.indexOf('#') >= 0 ? t.substring(0, t.indexOf('#')) : t;
  if (!/\.(ink|md|markdown|pdf|epub|txt)$/i.test(file)) {
    const url = normalizeUrl(t);
    if (url.length > 0) {
      return url;
    }
  }
  return `[[${t}]]`;
}

/** File extension for an image MIME type or file name; HEIC and HEIF become jpg (re-encoded). */
export function imageExt(nameOrMime: string, hasAlpha: boolean): string {
  const s = nameOrMime.toLowerCase();
  if (s.endsWith('.png') || s.indexOf('image/png') >= 0 || s.endsWith('.webp') || s.indexOf('webp') >= 0) {
    return hasAlpha ? 'png' : 'jpg';
  }
  if (s.endsWith('.gif') || s.indexOf('image/gif') >= 0) {
    return 'png';
  }
  return 'jpg';
}
