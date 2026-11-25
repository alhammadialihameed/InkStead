// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import inkstead, {
  GraphFeature,
  GraphPlot,
  GraphPoint,
  MathAbilities,
  MathAnswer,
  MathFailure,
  MathRecognition,
  MathSettings,
  MathSolution,
  MathText,
  MathWord
} from 'libinkstead_ohos.so';
import { jArr, jBool, jNum, jObj, Json, jStr, parseJson } from '../canvas/CanvasObjects';
import { AppSettings } from '../common/AppSettings';

// Formulas and graphs (AUD-18, AUD-19). The parser, solver and graph sampler are the core's; this
// file wraps its free functions, keeps the device's math settings, reads and writes the graph
// object's fields, and draws sampled graphs and formulas on a 2D context (the page and the
// graph sheet use the same drawing). Without the M5 core the math tools stay hidden.

/** True when the packaged library has the M5 math and graph functions. */
export function hasNativeMath(): boolean {
  return inkstead !== undefined && typeof inkstead.mathEvaluate === 'function' &&
    typeof inkstead.graphPlot === 'function' && typeof inkstead.mathFromWords === 'function';
}

/** Decimal places and angles on this device; the separator follows the app's language. */
export class MathPrefs {
  static decimals: number = 4;
  static degrees: boolean = false;
  private static store: preferences.Preferences | undefined = undefined;

  static load(context: common.Context): void {
    try {
      const store = preferences.getPreferencesSync(context, { name: 'math' });
      MathPrefs.store = store;
      MathPrefs.decimals = Math.max(0, Math.min(10, store.getSync('math.decimals', 4) as number));
      MathPrefs.degrees = store.getSync('math.degrees', false) as boolean;
    } catch (e) {
      // Defaults in memory.
    }
  }

  static save(decimals: number, degrees: boolean): void {
    MathPrefs.decimals = decimals;
    MathPrefs.degrees = degrees;
    const store = MathPrefs.store;
    if (store === undefined) {
      return;
    }
    try {
      store.putSync('math.decimals', decimals);
      store.putSync('math.degrees', degrees);
      store.flush();
    } catch (e) {
      // Kept for this session.
    }
  }

  /** Comma for Dutch, the Arabic decimal separator for Arabic, a period otherwise. */
  static separator(): string {
    const tag = AppSettings.languageTag();
    if (tag.startsWith('nl')) {
      return ',';
    }
    if (tag.startsWith('ar')) {
      return '٫';
    }
    return '.';
  }

  static settings(): MathSettings {
    const s: MathSettings = { decimals: MathPrefs.decimals, degrees: MathPrefs.degrees, separator: MathPrefs.separator() };
    return s;
  }
}

/** A failure with a stable code; the sheet turns it into words. */
export class MathError {
  code: string;
  detail: string;

  constructor(code: string, detail: string) {
    this.code = code;
    this.detail = detail;
  }
}

function failureOf(e: MathFailure | undefined | null): MathError | undefined {
  return e === undefined || e === null ? undefined : new MathError(e.code, e.detail);
}

/** What Evaluate or Solve gave. kind: answer, solutions or failed. */
export class MathOutcome {
  kind: string = 'answer';
  text: string = '';
  variable: string = '';
  texts: string[] = [];
  exact: boolean = true;
  error: MathError | undefined = undefined;
}

export function mathLatex(formula: string): string | MathError {
  const t: MathText = inkstead.mathLatex(formula, MathPrefs.settings());
  return failureOf(t.error) ?? t.text;
}

export function mathDisplay(formula: string): string {
  try {
    const t: MathText = inkstead.mathDisplayText(formula, MathPrefs.settings());
    return t.error === undefined || t.error === null ? t.text : formula;
  } catch (e) {
    return formula;
  }
}

export function mathAbilities(formula: string): MathAbilities {
  const none: MathAbilities = { evaluate: false, solve: false, graph: false, unknowns: [] };
  if (formula.trim().length === 0) {
    return none;
  }
  try {
    const a: MathAbilities = inkstead.mathAbilities(formula, MathPrefs.settings());
    return a.error === undefined || a.error === null ? a : none;
  } catch (e) {
    return none;
  }
}

export function mathEvaluate(formula: string): MathOutcome {
  const out = new MathOutcome();
  const a: MathAnswer = inkstead.mathEvaluate(formula, MathPrefs.settings());
  const err = failureOf(a.error);
  if (err !== undefined) {
    out.kind = 'failed';
    out.error = err;
    return out;
  }
  out.kind = 'answer';
  out.text = a.text;
  return out;
}

/** Solve looks for solutions in this range when it cannot solve exactly. */
export const SOLVE_FROM = -100;
export const SOLVE_TO = 100;

export function mathSolve(formula: string): MathOutcome {
  const out = new MathOutcome();
  const s: MathSolution = inkstead.mathSolve(formula, MathPrefs.settings(), SOLVE_FROM, SOLVE_TO);
  const err = failureOf(s.error);
  if (err !== undefined) {
    out.kind = 'failed';
    out.error = err;
    return out;
  }
  out.kind = 'solutions';
  out.variable = s.variable;
  out.texts = s.texts;
  out.exact = s.exact;
  return out;
}

export function formatNumber(value: number): string {
  try {
    return inkstead.mathFormatNumber(value, MathPrefs.settings());
  } catch (e) {
    return `${value}`;
  }
}

export function newFormulaJson(latex: string, x: number, y: number, fromStrokes: string[]): string {
  return inkstead.mathObjectJson(latex, x, y, fromStrokes);
}

export function newGraphJson(exprs: string[], x: number, y: number): string {
  return inkstead.graphObjectJson(exprs, x, y, MathPrefs.settings());
}

/** Turns words the text recognizer read into LaTeX candidates (no math model yet). */
export function mathFromWords(words: MathWord[], engine: string): MathRecognition {
  return inkstead.mathFromWords(words, engine, MathPrefs.settings());
}

export function graphParameters(exprs: string[]): string[] {
  try {
    return inkstead.graphParameters(exprs.filter((e: string) => e.trim().length > 0), MathPrefs.settings());
  } catch (e) {
    return [];
  }
}

export function graphFeatures(objectJson: string): GraphFeature[] {
  try {
    return inkstead.graphFeatures(objectJson, MathPrefs.settings());
  } catch (e) {
    return [];
  }
}

export function graphTrace(objectJson: string, series: number, x: number, y: number): GraphPoint | null {
  try {
    return inkstead.graphTrace(objectJson, series, x, y, MathPrefs.settings());
  } catch (e) {
    return null;
  }
}

const plots: Map<string, GraphPlot> = new Map();
const plotOrder: string[] = [];

/** The core's samples for a box of w by h, cached by object and size. */
export function graphPlot(objectJson: string, w: number, h: number): GraphPlot | undefined {
  const pw = Math.max(1, Math.min(4096, Math.round(w)));
  const ph = Math.max(1, Math.min(4096, Math.round(h)));
  const key = `${pw}x${ph}|${MathPrefs.degrees}|${objectJson}`;
  const hit = plots.get(key);
  if (hit !== undefined) {
    return hit;
  }
  try {
    const p: GraphPlot = inkstead.graphPlot(objectJson, pw, ph, MathPrefs.settings());
    plots.set(key, p);
    plotOrder.push(key);
    if (plotOrder.length > 48) {
      const old = plotOrder.shift();
      if (old !== undefined) {
        plots.delete(old);
      }
    }
    return p;
  } catch (e) {
    return undefined;
  }
}

// The graph object's fields (AUD-19 data), as the graph sheet edits them.

export class GraphSeries {
  expr: string = '';
  color: string = '#1F6FEB'; // ink-content: a plotted graph's colors, drawn into the note as a picture
  style: string = 'solid';
}

export class GraphParam {
  name: string = '';
  value: number = 1;
  min: number = -5;
  max: number = 5;
}

/** Series colors, in the core's order. */
export const GRAPH_COLORS: string[] = ['#1F6FEB', '#D1453B', '#1E8E3E', '#8A3FFC', '#E37400', '#00687A']; // ink-content: a plotted graph's colors, drawn into the note as a picture

export class GraphFields {
  xmin: number = -10;
  xmax: number = 10;
  /** NaN is automatic. */
  ymin: number = NaN;
  ymax: number = NaN;
  grid: boolean = true;
  equal: boolean = false;
  series: GraphSeries[] = [];
  /** Sorted by name. */
  params: GraphParam[] = [];

  static of(json: string): GraphFields {
    const o = parseJson(json);
    const f = new GraphFields();
    const view = jObj(o, 'view');
    f.xmin = jNum(view, 'xmin', -10);
    f.xmax = jNum(view, 'xmax', 10);
    f.ymin = jNum(view, 'ymin', NaN);
    f.ymax = jNum(view, 'ymax', NaN);
    f.grid = jBool(view, 'grid', true);
    f.equal = jBool(view, 'equal', false);
    for (const s of jArr(o, 'series')) {
      if (typeof s !== 'object' || Array.isArray(s)) {
        continue;
      }
      const m = s as Json;
      const g = new GraphSeries();
      g.expr = jStr(m, 'expr', '');
      g.color = jStr(m, 'color', GRAPH_COLORS[0]);
      g.style = jStr(m, 'style', 'solid');
      f.series.push(g);
    }
    const params = jObj(o, 'params');
    const names = Object.keys(params).sort();
    for (const name of names) {
      const p = jObj(params, name);
      const g = new GraphParam();
      g.name = name;
      g.value = jNum(p, 'value', 1);
      g.min = jNum(p, 'min', -5);
      g.max = jNum(p, 'max', 5);
      f.params.push(g);
    }
    return f;
  }

  copy(): GraphFields {
    const f = new GraphFields();
    f.xmin = this.xmin;
    f.xmax = this.xmax;
    f.ymin = this.ymin;
    f.ymax = this.ymax;
    f.grid = this.grid;
    f.equal = this.equal;
    f.series = this.series.map((s: GraphSeries) => {
      const c = new GraphSeries();
      c.expr = s.expr;
      c.color = s.color;
      c.style = s.style;
      return c;
    });
    f.params = this.params.map((p: GraphParam) => {
      const c = new GraphParam();
      c.name = p.name;
      c.value = p.value;
      c.min = p.min;
      c.max = p.max;
      return c;
    });
    return f;
  }

  /** The view, series and params as JSON values. */
  private fields(): Json {
    const view: Json = {};
    view['xmin'] = this.xmin;
    view['xmax'] = this.xmax;
    view['ymin'] = Number.isFinite(this.ymin) ? this.ymin : 'auto';
    view['ymax'] = Number.isFinite(this.ymax) ? this.ymax : 'auto';
    view['grid'] = this.grid;
    if (this.equal) {
      view['equal'] = true;
    }
    const series: Json[] = this.series.map((s: GraphSeries) => {
      const m: Json = {};
      m['expr'] = s.expr;
      m['color'] = s.color;
      m['style'] = s.style;
      return m;
    });
    const params: Json = {};
    for (const p of this.params) {
      const m: Json = {};
      m['value'] = p.value;
      m['min'] = p.min;
      m['max'] = p.max;
      params[p.name] = m;
    }
    const out: Json = {};
    out['view'] = view;
    out['series'] = series;
    out['params'] = params;
    return out;
  }

  /** The `update_object` patch for these fields. */
  patch(): string {
    return JSON.stringify(this.fields());
  }

  /** The object's JSON with these fields, for sampling while the sheet is open. */
  json(base: Json): string {
    const out: Json = {};
    for (const k of Object.keys(base)) {
      out[k] = base[k];
    }
    const f = this.fields();
    for (const k of Object.keys(f)) {
      out[k] = f[k];
    }
    return JSON.stringify(out);
  }

  /** Sliders for [names], keeping the values of the ones that stay. */
  withParameters(names: string[]): GraphFields {
    const f = this.copy();
    f.params = names.slice().sort().map((name: string) => {
      const old = this.params.find((p: GraphParam) => p.name === name);
      const g = new GraphParam();
      g.name = name;
      if (old !== undefined) {
        g.value = old.value;
        g.min = old.min;
        g.max = old.max;
      }
      return g;
    });
    return f;
  }

  sameParams(other: GraphFields): boolean {
    if (other.params.length !== this.params.length) {
      return false;
    }
    for (let i = 0; i < this.params.length; i++) {
      if (other.params[i].name !== this.params[i].name) {
        return false;
      }
    }
    return true;
  }

  /** Panned by a fraction of the view; a positive dx moves the window right. */
  panned(dx: number, dy: number, shownYmin: number, shownYmax: number): GraphFields {
    const f = this.copy();
    const w = this.xmax - this.xmin;
    const y0 = Number.isFinite(this.ymin) ? this.ymin : shownYmin;
    const y1 = Number.isFinite(this.ymax) ? this.ymax : shownYmax;
    const h = y1 - y0;
    f.xmin = this.xmin + dx * w;
    f.xmax = this.xmax + dx * w;
    f.ymin = y0 + dy * h;
    f.ymax = y1 + dy * h;
    return f;
  }

  /** Zoomed by factor (above 1 zooms in) around the middle of the view. */
  zoomed(factor: number, shownYmin: number, shownYmax: number): GraphFields {
    if (!(factor > 0)) {
      return this;
    }
    const y0 = Number.isFinite(this.ymin) ? this.ymin : shownYmin;
    const y1 = Number.isFinite(this.ymax) ? this.ymax : shownYmax;
    const cx = (this.xmin + this.xmax) / 2;
    const cy = (y0 + y1) / 2;
    const hx = (this.xmax - this.xmin) / 2 / factor;
    const hy = (y1 - y0) / 2 / factor;
    if (!(hx > 1e-9 && hx < 1e9 && hy > 1e-9 && hy < 1e9)) {
      return this;
    }
    const f = this.copy();
    f.xmin = cx - hx;
    f.xmax = cx + hx;
    f.ymin = cy - hy;
    f.ymax = cy + hy;
    return f;
  }
}

/** The object's fields without view, series and params, kept while the sheet edits those. */
export function graphBase(objectJson: string): Json {
  const o = parseJson(objectJson);
  const out: Json = {};
  for (const k of Object.keys(o)) {
    if (k !== 'view' && k !== 'series' && k !== 'params') {
      out[k] = o[k];
    }
  }
  return out;
}

// Drawing. Coordinates: the box starts at x, y and is w by h, in the context's units.

export function viewX(p: GraphPlot, x: number, w: number): number {
  return (x - p.xmin) / Math.max(p.xmax - p.xmin, 1e-12) * w;
}

export function viewY(p: GraphPlot, y: number, h: number): number {
  return (p.ymax - y) / Math.max(p.ymax - p.ymin, 1e-12) * h;
}

export function graphX(p: GraphPlot, vx: number, w: number): number {
  return p.xmin + (w > 0 ? vx / w : 0) * (p.xmax - p.xmin);
}

export function graphY(p: GraphPlot, vy: number, h: number): number {
  return p.ymax - (h > 0 ? vy / h : 0) * (p.ymax - p.ymin);
}

/** A tick label: no trailing zeros, the formula separator, a real minus sign. */
export function tickText(value: number, separator: string): string {
  let text = `${Number(value.toPrecision(6))}`;
  if (separator !== '.') {
    text = text.replace('.', separator);
  }
  return text.replace('-', '−');
}

export class GraphLook {
  background: string = '';
  // ink-content-begin: a plotted graph's colors, drawn into the note as a picture
  grid: string = '#E0E0E0';
  axis: string = '#737373';
  label: string = '#666666';
  // ink-content-end
  showGrid: boolean = true;
  lineWidth: number = 2;
  fontSize: number = 9;
  hair: number = 0.5;
  fontFamily: string = 'sans-serif';
}

/** Grid, axes, tick labels, curves and points of a sampled graph, left to right always. */
export function drawGraph(ctx: CanvasRenderingContext2D, p: GraphPlot, x: number, y: number, w: number, h: number,
  look: GraphLook, separator: string): void {
  if (w <= 2 || h <= 2) {
    return;
  }
  ctx.save();
  ctx.beginPath();
  ctx.rect(x, y, w, h);
  ctx.clip();
  if (look.background.length > 0) {
    ctx.fillStyle = look.background;
    ctx.fillRect(x, y, w, h);
  }
  const ax = x + Math.min(Math.max(viewX(p, 0, w), 0), w);
  const ay = y + Math.min(Math.max(viewY(p, 0, h), 0), h);
  ctx.setLineDash([]);
  if (look.showGrid) {
    ctx.strokeStyle = look.grid;
    ctx.lineWidth = look.hair;
    ctx.beginPath();
    for (const t of p.xTicks) {
      const vx = x + viewX(p, t, w);
      ctx.moveTo(vx, y);
      ctx.lineTo(vx, y + h);
    }
    for (const t of p.yTicks) {
      const vy = y + viewY(p, t, h);
      ctx.moveTo(x, vy);
      ctx.lineTo(x + w, vy);
    }
    ctx.stroke();
  }
  ctx.strokeStyle = look.axis;
  ctx.lineWidth = look.hair * 2;
  ctx.beginPath();
  ctx.moveTo(x, ay);
  ctx.lineTo(x + w, ay);
  ctx.moveTo(ax, y);
  ctx.lineTo(ax, y + h);
  ctx.stroke();

  ctx.fillStyle = look.label;
  ctx.font = `${look.fontSize}px ${look.fontFamily}`;
  ctx.direction = 'ltr';
  ctx.textBaseline = 'top';
  for (const t of p.xTicks) {
    if (Math.abs(t) < 1e-12) {
      continue;
    }
    const label = tickText(t, separator);
    const tw = ctx.measureText(label).width;
    const below = ay + 2 + look.fontSize <= y + h;
    ctx.fillText(label, x + viewX(p, t, w) - tw / 2, below ? ay + 2 : ay - 2 - look.fontSize);
  }
  ctx.textBaseline = 'middle';
  for (const t of p.yTicks) {
    if (Math.abs(t) < 1e-12) {
      continue;
    }
    const label = tickText(t, separator);
    const tw = ctx.measureText(label).width;
    const right = ax + 3 + tw <= x + w;
    ctx.fillText(label, right ? ax + 3 : ax - 3 - tw, y + viewY(p, t, h));
  }

  ctx.lineWidth = look.lineWidth;
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  for (const c of p.curves) {
    ctx.strokeStyle = c.color;
    ctx.fillStyle = c.color;
    if (c.style === 'dashed') {
      ctx.setLineDash([6, 4]);
    } else if (c.style === 'dotted') {
      ctx.setLineDash([1, 4]);
    } else {
      ctx.setLineDash([]);
    }
    for (const seg of c.segments) {
      if (seg.length < 4) {
        continue;
      }
      ctx.beginPath();
      ctx.moveTo(x + viewX(p, seg[0], w), y + viewY(p, seg[1], h));
      for (let i = 2; i + 1 < seg.length; i += 2) {
        ctx.lineTo(x + viewX(p, seg[i], w), y + viewY(p, seg[i + 1], h));
      }
      ctx.stroke();
    }
    ctx.setLineDash([]);
    for (let i = 0; i + 1 < c.points.length; i += 2) {
      ctx.beginPath();
      ctx.arc(x + viewX(p, c.points[i], w), y + viewY(p, c.points[i + 1], h), 3, 0, Math.PI * 2);
      ctx.fill();
    }
  }
  ctx.restore();
}

const displays: Map<string, string> = new Map();

/** A formula object: the core's display text, left to right, sized to its box. */
export function drawFormula(ctx: CanvasRenderingContext2D, latex: string, x: number, y: number, w: number, h: number,
  color: string): void {
  let text = displays.get(latex);
  if (text === undefined) {
    text = mathDisplay(latex);
    if (displays.size > 256) {
      displays.clear();
    }
    displays.set(latex, text);
  }
  const bw = w > 0 ? w : 160;
  const bh = h > 0 ? h : 40;
  const size = Math.max(12, Math.min(bh * 0.6, 32));
  ctx.save();
  ctx.fillStyle = color;
  ctx.font = `${size}px serif`;
  ctx.direction = 'ltr';
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillText(text.length > 0 ? text : latex, x, y + bh / 2, bw);
  ctx.restore();
}

/**
 * Draws a formula or graph object (they come from the canvas API as unknown kinds); false for
 * other unknown objects.
 */
export function drawMathObject(ctx: CanvasRenderingContext2D, o: Json, x: number, y: number, w: number, h: number,
  ink: string, hair: number): boolean {
  if (!hasNativeMath()) {
    return false;
  }
  const type = jStr(o, 'type', '');
  if (type === 'math') {
    drawFormula(ctx, jStr(o, 'latex', ''), x, y, w, h, ink);
    return true;
  }
  if (type === 'graph') {
    if (w <= 4 || h <= 4) {
      return true;
    }
    const p = graphPlot(JSON.stringify(o), w, h);
    if (p === undefined) {
      return false;
    }
    const look = new GraphLook();
    look.background = 'rgba(255, 255, 255, 0.9)';
    look.showGrid = jBool(jObj(o, 'view'), 'grid', true);
    look.hair = hair;
    drawGraph(ctx, p, x, y, w, h, look, MathPrefs.separator());
    ctx.save();
    ctx.strokeStyle = '#CCCCCC'; // ink-content: a plotted graph's colors, drawn into the note as a picture
    ctx.lineWidth = hair;
    ctx.strokeRect(x, y, w, h);
    ctx.restore();
    return true;
  }
  return false;
}
