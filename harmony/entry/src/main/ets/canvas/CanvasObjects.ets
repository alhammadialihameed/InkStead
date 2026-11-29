// SPDX-License-Identifier: GPL-3.0-or-later

import { Rect } from 'libinkstead_ohos.so';
import { CanvasObject, LayerInfo, StrokeViewM4 } from './CanvasApi';
import { INK_BLACK_CORE } from '../editor/InkGeometry';

// Reading the objects of a page (PAG-19): their JSON as typed models for drawing, and the
// draw order of strokes and objects. Pure code without ArkUI, so it is tested in Node.

/** A parsed JSON object. Values are strings, numbers, booleans, arrays, objects or null. */
export type Json = Record<string, Object | null>;

export function parseJson(json: string): Json {
  try {
    const v: Object | null = JSON.parse(json) as Object | null;
    if (v !== null && typeof v === 'object' && !Array.isArray(v)) {
      return v as Json;
    }
  } catch (e) {
    // A broken object draws as an unknown one.
  }
  const empty: Json = {};
  return empty;
}

export function jStr(o: Json, key: string, fallback: string): string {
  const v = o[key];
  return typeof v === 'string' ? v as string : fallback;
}

export function jNum(o: Json, key: string, fallback: number): number {
  const v = o[key];
  return typeof v === 'number' && Number.isFinite(v as number) ? v as number : fallback;
}

export function jBool(o: Json, key: string, fallback: boolean): boolean {
  const v = o[key];
  return typeof v === 'boolean' ? v as boolean : fallback;
}

/** A nested object, or an empty one. */
export function jObj(o: Json, key: string): Json {
  const v = o[key];
  if (v !== undefined && v !== null && typeof v === 'object' && !Array.isArray(v)) {
    return v as Json;
  }
  const empty: Json = {};
  return empty;
}

export function jHas(o: Json, key: string): boolean {
  const v = o[key];
  return v !== undefined && v !== null;
}

export function jArr(o: Json, key: string): Object[] {
  const v = o[key];
  return v !== null && v !== undefined && Array.isArray(v) ? v as Object[] : [];
}

export function jNums(o: Json, key: string): number[] {
  return jArr(o, key).filter((v: Object) => typeof v === 'number').map((v: Object) => v as number);
}

export function jStrs(o: Json, key: string): string[] {
  return jArr(o, key).filter((v: Object) => typeof v === 'string').map((v: Object) => v as string);
}

/** Style of a text box (PAG-15). */
export class TextBoxStyle {
  font: string = 'system';
  size: number = 14;
  color: string = INK_BLACK_CORE;
  bg: string = '';
  border: string = '';
  /** start, center, end or justify */
  align: string = 'start';
  /** auto, ltr or rtl */
  dir: string = 'auto';
}

export function textStyleOf(o: Json): TextBoxStyle {
  const s = jObj(o, 'style');
  const style = new TextBoxStyle();
  style.font = jStr(s, 'font', style.font);
  style.size = Math.max(8, Math.min(96, jNum(s, 'size', style.size)));
  style.color = jStr(s, 'color', style.color);
  style.bg = jStr(s, 'bg', '');
  const border = s['border'];
  if (typeof border === 'string') {
    style.border = border as string;
  } else if (border !== undefined && border !== null && typeof border === 'object') {
    style.border = jStr(border as Json, 'color', '#6F8284FF'); // ink-content: a shape's default border, stored with the page
  }
  style.align = jStr(s, 'align', style.align);
  style.dir = jStr(s, 'dir', style.dir);
  return style;
}

export class TableCol {
  id: string;
  w: number;

  constructor(id: string, w: number) {
    this.id = id;
    this.w = w;
  }
}

export class TableRow {
  id: string;
  h: number;
  header: boolean;

  constructor(id: string, h: number, header: boolean) {
    this.id = id;
    this.h = h;
    this.header = header;
  }
}

/** A table (PAG-16): columns and rows in order, cells by "row:col". */
export class TableModel {
  cols: TableCol[] = [];
  rows: TableRow[] = [];
  cells: Map<string, string> = new Map();
  cellBg: Map<string, string> = new Map();
  /** all, horizontal or none */
  borders: string = 'all';
  alternate: boolean = false;
  rtl: boolean = false;

  cellKey(row: number, col: number): string {
    return `${this.rows[row].id}:${this.cols[col].id}`;
  }

  text(row: number, col: number): string {
    return this.cells.get(this.cellKey(row, col)) ?? '';
  }

  width(): number {
    let w = 0;
    for (const c of this.cols) {
      w += c.w;
    }
    return w;
  }

  height(): number {
    let h = 0;
    for (const r of this.rows) {
      h += r.h;
    }
    return h;
  }

  /** Left edge of each column and the right edge at the end; first column on the right in RTL. */
  colEdges(): number[] {
    const out: number[] = [0];
    let x = 0;
    for (const c of this.cols) {
      x += c.w;
      out.push(x);
    }
    return out;
  }

  /** The x offset of column `col` inside the table, mirrored for RTL tables. */
  colX(col: number): number {
    const edges = this.colEdges();
    return this.rtl ? this.width() - edges[col + 1] : edges[col];
  }

  rowY(row: number): number {
    let y = 0;
    for (let i = 0; i < row; i++) {
      y += this.rows[i].h;
    }
    return y;
  }

  /** The cell under a point relative to the table's top left, or undefined. */
  cellAt(x: number, y: number): number[] | undefined {
    if (x < 0 || y < 0 || x > this.width() || y > this.height()) {
      return undefined;
    }
    let row = -1;
    let acc = 0;
    for (let i = 0; i < this.rows.length; i++) {
      acc += this.rows[i].h;
      if (y <= acc) {
        row = i;
        break;
      }
    }
    for (let c = 0; c < this.cols.length; c++) {
      const cx = this.colX(c);
      if (x >= cx && x <= cx + this.cols[c].w && row >= 0) {
        return [row, c];
      }
    }
    return undefined;
  }
}

/**
 * The key of the table cell under a page point, for a tap that opens the table (#173): the cell
 * tapped, or the nearest cell for a tap on a line or just outside the table (Ali's iPad beta notes
 * 2026-11-27, as on Apple); '' for a table without cells.
 */
export function tableCellAt(o: CanvasObject, x: number, y: number): string {
  const t = tableOf(parseJson(o.json));
  if (t.rows.length === 0 || t.cols.length === 0) {
    return '';
  }
  const at = t.cellAt(Math.max(0, Math.min(x - o.x, t.width())), Math.max(0, Math.min(y - o.y, t.height())));
  return at === undefined ? t.cellKey(0, 0) : t.cellKey(at[0], at[1]);
}

/**
 * The cell editing goes on in after a row or column action from the table bar (#173), as on
 * iPad and Android: the new row or column, otherwise the same place, kept inside the table.
 * `op` is the core's table edit, `rows` and `cols` the table's size after it.
 */
export function cellAfterTableOp(op: string, row: number, col: number, rows: number, cols: number): number[] {
  let r = row;
  let c = col;
  if (op === 'insertRow') {
    r = row + 1;
  } else if (op === 'insertCol') {
    c = col + 1;
  }
  return [Math.max(0, Math.min(r, rows - 1)), Math.max(0, Math.min(c, cols - 1))];
}

export function tableOf(o: Json): TableModel {
  const t = new TableModel();
  for (const c of jArr(o, 'cols')) {
    if (c !== null && typeof c === 'object') {
      const col = c as Json;
      t.cols.push(new TableCol(jStr(col, 'id', `c${t.cols.length + 1}`), Math.max(8, jNum(col, 'w', 120))));
    }
  }
  for (const r of jArr(o, 'rows')) {
    if (r !== null && typeof r === 'object') {
      const row = r as Json;
      t.rows.push(new TableRow(jStr(row, 'id', `r${t.rows.length + 1}`), Math.max(8, jNum(row, 'h', 28)),
        jBool(row, 'header', false)));
    }
  }
  const cells = jObj(o, 'cells');
  for (const key of Object.keys(cells)) {
    const cell = cells[key];
    if (typeof cell === 'string') {
      t.cells.set(key, cell as string);
    } else if (cell !== null && typeof cell === 'object') {
      t.cells.set(key, jStr(cell as Json, 'md', ''));
      const bg = jStr(cell as Json, 'bg', '');
      if (bg.length > 0) {
        t.cellBg.set(key, bg);
      }
    }
  }
  const style = jObj(o, 'style');
  t.borders = jStr(style, 'borders', 'all');
  t.alternate = jBool(style, 'alternate', false);
  t.rtl = jStr(style, 'dir', jStr(o, 'dir', 'ltr')) === 'rtl';
  return t;
}

/** An image or sticker (PAG-17, PAG-18). */
export class PictureModel {
  src: string = '';
  /** x, y, w, h as fractions of the image (0 to 1); empty when not cropped. */
  crop: number[] = [];
  flip: boolean = false;
  flipV: boolean = false;
  opacity: number = 1;
  radius: number = 0;
  border: string = '';
  alt: string = '';
}

export function pictureOf(o: Json): PictureModel {
  const p = new PictureModel();
  p.src = jStr(o, 'src', '');
  const crop = jNums(o, 'crop');
  p.crop = crop.length === 4 ? crop : [];
  const flip = o['flip'];
  if (typeof flip === 'boolean') {
    p.flip = flip as boolean;
  } else if (typeof flip === 'string') {
    p.flip = flip === 'h' || flip === 'both';
    p.flipV = flip === 'v' || flip === 'both';
  }
  // The apps write flipH and flipV; the core's flip (a mirror transform) also
  // flips horizontally, so flip and flipH together cancel out.
  if (o['flipH'] === true) {
    p.flip = !p.flip;
  }
  if (o['flipV'] === true) {
    p.flipV = true;
  }
  p.opacity = Math.max(0, Math.min(1, jNum(o, 'opacity', 1)));
  p.radius = Math.max(0, jNum(o, 'radius', 0));
  p.alt = jStr(o, 'alt', '');
  const border = o['border'];
  if (typeof border === 'string') {
    p.border = border as string;
  } else if (border !== undefined && border !== null && typeof border === 'object') {
    p.border = jStr(border as Json, 'color', '#6F8284FF'); // ink-content: a shape's default border, stored with the page
  }
  return p;
}

/** A connector (PAG-21): the routed path comes from the core in CanvasObject.path. */
export class ConnectorModel {
  route: string = 'elbow';
  heads: string = 'end';
  label: string = '';
  color: string = INK_BLACK_CORE;
  width: number = 1.42;
  fromObject: string = '';
  toObject: string = '';
}

export function connectorOf(o: Json): ConnectorModel {
  const c = new ConnectorModel();
  c.route = jStr(o, 'route', c.route);
  c.heads = jStr(o, 'heads', c.heads);
  c.label = jStr(o, 'label', '');
  const style = jObj(o, 'style');
  c.color = jStr(style, 'color', c.color);
  c.width = jNum(style, 'width', c.width);
  c.fromObject = jStr(jObj(o, 'from'), 'object', '');
  c.toObject = jStr(jObj(o, 'to'), 'object', '');
  return c;
}

/** A checkbox (LRN-01 step 10); the shape M6 reads back from the file. */
export class CheckboxModel {
  checked: boolean = false;
  label: string[] = [];
  due: string = '';
}

export function checkboxOf(o: Json): CheckboxModel {
  const c = new CheckboxModel();
  c.checked = jBool(o, 'checked', false);
  c.label = jStrs(o, 'label');
  c.due = jStr(jObj(o, 'task'), 'due', '');
  return c;
}

/** A frame (whiteboards, PAG-13) or a link area (PAG-12): a name or a target. */
export function frameName(o: Json): string {
  return jStr(o, 'name', '');
}

export function linkTargetOf(obj: CanvasObject, o: Json): string {
  const own = jStr(o, 'target', '');
  if (own.length > 0) {
    return own;
  }
  return obj.link === undefined || obj.link === null ? '' : obj.link;
}

/** A link card (PAG-14): a web address with a title; nothing is fetched. */
export class LinkCardModel {
  url: string = '';
  title: string = '';
}

export function linkCardOf(o: Json): LinkCardModel {
  const m = new LinkCardModel();
  m.url = jStr(o, 'url', '');
  m.title = jStr(o, 'title', '');
  return m;
}

/** The bounding box of an object; a growing height counts as one line until laid out. */
export function objectRect(o: CanvasObject): Rect {
  return { x: o.x, y: o.y, width: Math.max(0, o.w), height: o.h < 0 ? 24 : o.h };
}

/** Rotated corners of an object x0, y0, ... (rotation in degrees about the center). */
export function objectCorners(o: CanvasObject): number[] {
  const r = objectRect(o);
  const cx = r.x + r.width / 2;
  const cy = r.y + r.height / 2;
  const a = o.rot * Math.PI / 180;
  const cos = Math.cos(a);
  const sin = Math.sin(a);
  const pts: number[] = [r.x, r.y, r.x + r.width, r.y, r.x + r.width, r.y + r.height, r.x, r.y + r.height];
  const out: number[] = [];
  for (let i = 0; i < pts.length; i += 2) {
    const dx = pts[i] - cx;
    const dy = pts[i + 1] - cy;
    out.push(cx + dx * cos - dy * sin, cy + dx * sin + dy * cos);
  }
  return out;
}

/** One thing to draw in order: a stroke or an object. */
export class DrawItem {
  stroke: StrokeViewM4 | undefined;
  object: CanvasObject | undefined;
  layer: string;
  z: string;
  /** 0 highlights, 1 ink and shapes, 2 objects, 3 tape (PEN-15 step 8). */
  band: number;

  constructor(stroke: StrokeViewM4 | undefined, object: CanvasObject | undefined, layer: string, z: string,
    band: number) {
    this.stroke = stroke;
    this.object = object;
    this.layer = layer;
    this.z = z;
    this.band = band;
  }
}

/** Fractional indexes compare as plain strings (base-62 digits in ASCII order). */
export function compareZ(a: string, b: string): number {
  return a < b ? -1 : (a > b ? 1 : 0);
}

function strokeBand(s: StrokeViewM4): number {
  const tool = s.style.tool as string;
  if (tool === 'tape') {
    return 3;
  }
  return tool === 'highlighter' ? 0 : 1;
}

/**
 * Strokes and objects in draw order (PEN-15 step 8): layers bottom to top as `layers` lists them
 * (top first, as the panel shows them), within a layer highlights, then ink and shapes, then
 * objects, each by z; tape goes on top of everything. Items on hidden, deleted or hidden-on-this-
 * page layers are left out. With no layer list (an M1 core), everything is one layer in the
 * order given, which keeps the old stroke order.
 */
export function drawOrder(strokes: StrokeViewM4[], objects: CanvasObject[], layers: LayerInfo[]): DrawItem[] {
  const rank = new Map<string, number>();
  const live = layers.filter((l: LayerInfo) => l.deletedAtMs === undefined || l.deletedAtMs === null);
  for (let i = 0; i < live.length; i++) {
    rank.set(live[i].id, live.length - 1 - i);
  }
  const shown = (layer: string): boolean => {
    if (live.length === 0) {
      return true;
    }
    const info = live.find((l: LayerInfo) => l.id === layer);
    if (info === undefined) {
      // Content without a known layer goes into the default (bottom) layer.
      return true;
    }
    return info.visible && !info.hiddenOnPage;
  };
  const items: DrawItem[] = [];
  for (const s of strokes) {
    const layer = s.layer === undefined ? '' : s.layer;
    if (shown(layer)) {
      items.push(new DrawItem(s, undefined, layer, s.z === undefined ? '' : s.z, strokeBand(s)));
    }
  }
  for (const o of objects) {
    if (shown(o.layer)) {
      items.push(new DrawItem(undefined, o, o.layer, o.z, 2));
    }
  }
  const order = new Map<DrawItem, number>();
  items.forEach((item: DrawItem, i: number) => order.set(item, i));
  items.sort((a: DrawItem, b: DrawItem) => {
    const ta = a.band === 3 ? 1 : 0;
    const tb = b.band === 3 ? 1 : 0;
    if (ta !== tb) {
      return ta - tb;
    }
    const la = rank.get(a.layer) ?? -1;
    const lb = rank.get(b.layer) ?? -1;
    if (la !== lb) {
      return la - lb;
    }
    if (a.band !== b.band) {
      return a.band - b.band;
    }
    const z = compareZ(a.z, b.z);
    return z !== 0 ? z : (order.get(a) ?? 0) - (order.get(b) ?? 0);
  });
  return items;
}

/**
 * Where the tape starts in `drawOrder`'s list (tape sorts last), or the list's length when there is
 * none. What is drawn between the two parts (live math answers) lies under the tape. Pure.
 */
export function tapeStart(items: DrawItem[]): number {
  const i = items.findIndex((item: DrawItem) => item.band === 3);
  return i < 0 ? items.length : i;
}

/** Opacity of a layer for drawing, 1 when unknown. */
export function layerOpacity(layers: LayerInfo[], layer: string): number {
  const info = layers.find((l: LayerInfo) => l.id === layer);
  return info === undefined ? 1 : Math.max(0, Math.min(1, info.opacity));
}

/** True when nothing on the layer may be edited: locked, hidden or gone. */
export function layerReadOnly(layers: LayerInfo[], layer: string): boolean {
  const info = layers.find((l: LayerInfo) => l.id === layer);
  if (info === undefined) {
    return false;
  }
  return info.locked || !info.visible || info.hiddenOnPage ||
    (info.deletedAtMs !== undefined && info.deletedAtMs !== null);
}

/** An RFC 7386 merge patch with one field. Strings, numbers, booleans and null. */
export function patchOf(key: string, value: string | number | boolean | null): string {
  const o: Record<string, string | number | boolean | null> = {};
  o[key] = value;
  return JSON.stringify(o);
}

/** A merge patch for a nested field, such as style.color. */
export function nestedPatch(outer: string, key: string, value: string | number | boolean | null): string {
  const inner: Record<string, string | number | boolean | null> = {};
  inner[key] = value;
  const o: Record<string, Record<string, string | number | boolean | null>> = {};
  o[outer] = inner;
  return JSON.stringify(o);
}
