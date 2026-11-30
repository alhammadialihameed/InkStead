// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { fileIo } from '@kit.CoreFileKit';
import { BaseRow, CalloutType, CodeSpan, InkBlockRef, MdBlock, MdColumn, MdSpan } from 'libinkstead_ohos.so';
import { libraryRootPath } from '../core/CoreBridge';
import { ThemeColors, TypeSize } from '../design/Tokens';
import { calloutIcon } from '../knowledge/KnowledgeIcons';
import { highlightCode, Knowledge, markdownBlocks } from '../knowledge/KnowledgeCore';
import { KnowledgeKeys, settingBool, settingJson } from '../knowledge/KnowledgeSettings';
import {
  blockKey,
  blockSource,
  calloutBody,
  confirmInkBlocks,
  Fold,
  inlineMathSource,
  OffsetMap,
  planFolds,
  topLevelBlocks
} from './BlockModel';
import { BlockPictureData, PictureColumn, PictureLine, pictureLines } from './BlockPictures';
import { plainPreview } from './BlocksHtml';
import { BUILTIN_CALLOUTS, parseCustomCallouts, resolveCallout } from './Callouts';
import { chipLineAt } from './PropertyLine';
import { mermaidTheme } from './RenderJobs';
import { RenderedPicture, RenderService } from './RenderService';

const PREVIEW_LINES = 12;
const MAX_HIGHLIGHT = 200000;
/** The fold that shows the note's property chips (flow 3). */
const CHIPS_KEY = 'chips';

/** One chip of the property line as the editor wants it drawn. */
export class LineChip {
  key: string;
  label: string;
  bg: string;
  fg: string;

  constructor(label: string, bg: string, fg: string, dark: boolean) {
    this.key = `chip|${label}|${bg}|${fg}|${dark}`;
    this.label = label;
    this.bg = bg;
    this.fg = fg;
  }
}

/** A block picture the editor still has to draw with componentSnapshot. */
export class PictureJob {
  key: string;
  data: BlockPictureData;

  constructor(key: string, data: BlockPictureData) {
    this.key = key;
    this.data = data;
  }
}

/**
 * The live view's rich blocks (MD-13 to MD-19) for one note: which blocks there are, their
 * pictures, and which stretches of text the editor currently shows as pictures (the OffsetMap the
 * editor translates every offset through). Pictures of formulas and diagrams come from the render
 * service; the other blocks are ArkUI builders the editor snapshots.
 */
export class LiveBlocks {
  enabled: boolean = true;
  dark: boolean = false;
  /** Drawing width of a block, vp. */
  width: number = 600;
  notePath: string = '';
  blocks: MdBlock[] = [];
  refs: InkBlockRef[] = [];
  map: OffsetMap = new OffsetMap([]);
  private text: string = '';
  private knowledge: Knowledge | undefined = undefined;
  private types: CalloutType[] = BUILTIN_CALLOUTS;
  private macros: string = '{}';
  private stack: boolean = false;
  private renderMath: boolean = true;
  private renderDiagrams: boolean = true;
  private pictures: Map<string, RenderedPicture> = new Map<string, RenderedPicture>();
  private queued: Set<string> = new Set<string>();
  private jobs: PictureJob[] = [];
  /** Flow 3: the note's property chips, drawn under its title (chipLineAt). */
  private chips: LineChip[] = [];
  /** A tap on chip i of the line. */
  onChip: (index: number) => void = () => {
  };

  attach(knowledge: Knowledge, notePath: string): void {
    this.knowledge = knowledge;
    this.notePath = notePath;
    RenderService.shared().use(knowledge);
    const lib = knowledge.library();
    this.enabled = settingBool(lib, KnowledgeKeys.MD_RENDER_BLOCKS, true);
    this.stack = settingBool(lib, KnowledgeKeys.MD_STACK_COLUMNS, false);
    this.renderMath = settingBool(lib, KnowledgeKeys.MD_RENDER_MATH, true);
    this.renderDiagrams = settingBool(lib, KnowledgeKeys.MD_RENDER_DIAGRAMS, true);
    const custom = parseCustomCallouts(settingJson(lib, KnowledgeKeys.MD_CALLOUTS));
    const fromCore = knowledge.calloutTypes();
    this.types = fromCore.length > 0 ? fromCore : custom.concat(BUILTIN_CALLOUTS);
    const m = knowledge.katexMacros();
    this.macros = m.length > 0 ? m : '{}';
    this.map = new OffsetMap([]);
    this.text = '';
  }

  /** The theme or width changed: every picture has to be drawn again. */
  reset(): void {
    this.pictures.clear();
    this.queued.clear();
    this.jobs = [];
    this.map = new OffsetMap([]);
  }

  /** Reads the blocks of the current text (cheap; called on every restyle). */
  update(text: string): void {
    if (text === this.text) {
      return;
    }
    this.text = text;
    let blocks = markdownBlocks(text);
    if (blocks.some((b: MdBlock) => b.kind === 'inkblock') && this.knowledge !== undefined) {
      const refs: InkBlockRef[] = (this.knowledge as Knowledge).inkBlockRefs(this.notePath, text);
      blocks = confirmInkBlocks(blocks, refs);
      this.refs = refs;
    }
    this.blocks = blocks;
  }

  keyOf(text: string, b: MdBlock): string {
    if (b.kind === 'math' || b.kind === 'mermaid') {
      return RenderService.key(b.kind, blockSource(text, b).trim(), true, this.dark);
    }
    return blockKey(b.kind, text.substring(b.start, b.end), this.width, this.dark);
  }

  inlineKeyOf(text: string, s: MdSpan): string {
    return RenderService.key('math', inlineMathSource(text.substring(s.start, s.end)), false, this.dark);
  }

  picture(key: string): RenderedPicture | undefined {
    const own = this.pictures.get(key);
    return own !== undefined ? own : RenderService.shared().picture(key);
  }

  store(key: string, pic: RenderedPicture): void {
    this.pictures.set(key, pic);
    this.queued.delete(key);
  }

  failed(key: string): void {
    this.queued.delete(key);
  }

  /** Flow 3: the chips of the note's property line. */
  setChips(chips: LineChip[]): void {
    this.chips = chips;
  }

  /** Whether the live view can draw the property line (its pictures are there). */
  chipsReady(): boolean {
    return this.enabled && this.chips.length > 0 && this.chips.every((c: LineChip) => this.picture(c.key) !== undefined);
  }

  /** Plans the folds for this caret and keeps the map; the editor applies them. */
  plan(text: string, spans: MdSpan[], caret: number): Fold[] {
    if (!this.enabled) {
      this.map = new OffsetMap([]);
      return [];
    }
    this.update(text);
    const folds = this.allFolds(text, spans, caret);
    this.map = new OffsetMap(folds);
    return folds;
  }

  /** A short signature of the folds a caret position gives, to see when a refold is due. */
  signature(text: string, spans: MdSpan[], caret: number): string {
    if (!this.enabled) {
      return '';
    }
    return this.allFolds(text, spans, caret).map((f: Fold) => `${f.start}-${f.end}-${f.len}`).join(',');
  }

  /** The current folds' signature. */
  currentSignature(): string {
    return this.map.folds.map((f: Fold) => `${f.start}-${f.end}-${f.len}`).join(',');
  }

  private allFolds(text: string, spans: MdSpan[], caret: number): Fold[] {
    const folds = planFolds(text, this.blocks, spans, caret, (key: string) => this.picture(key) !== undefined,
      (b: MdBlock) => this.keyOf(text, b), (s: MdSpan) => this.inlineKeyOf(text, s));
    const at = this.chips.length > 0 ? chipLineAt(text) : -1;
    if (at < 0 || at > text.length || !this.chipsReady()) {
      return folds;
    }
    // The YAML shows while the cursor is in it, and the chips go.
    const front = spans.find((s: MdSpan) => s.kind === 'frontmatter');
    if (front !== undefined && caret >= front.start && caret <= front.end) {
      return folds;
    }
    if (folds.some((f: Fold) => f.start < at && f.end > at) || folds.some((f: Fold) => f.start === at && f.end === at)) {
      return folds;
    }
    const out = folds.concat([new Fold(at, at, 1 + this.chips.length, CHIPS_KEY)]);
    out.sort((a: Fold, b: Fold) => a.start - b.start);
    return out;
  }

  /** The property line as text: a line break, then each chip's picture, a tap on it runs onChip. */
  private chipLine(): MutableStyledString {
    const out = new MutableStyledString('\n');
    this.chips.forEach((c: LineChip, i: number) => {
      const pic = this.picture(c.key) as RenderedPicture;
      out.appendStyledString(new StyledString(new ImageAttachment({
        value: pic.pixels,
        size: { width: pic.width, height: pic.height },
        verticalAlign: ImageSpanAlignment.CENTER,
        objectFit: ImageFit.Contain,
        layoutStyle: { margin: LengthMetrics.vp(3) }
      })));
      out.setStyle({
        start: i + 1,
        length: 1,
        styledKey: StyledStringKey.GESTURE,
        styledValue: new GestureStyle({
          onClick: () => this.onChip(i)
        })
      });
    });
    return out;
  }

  /** Keeps the map in step with an edit the editor made (text offsets). */
  shift(start: number, removed: number, inserted: number): void {
    if (this.map.isEmpty()) {
      return;
    }
    const end = start + removed;
    const delta = inserted - removed;
    const kept: Fold[] = [];
    for (const f of this.map.folds) {
      if (f.end <= start && !(f.start === f.end && f.start === start && removed === 0)) {
        kept.push(f);
      } else if (f.start >= end) {
        kept.push(new Fold(f.start + delta, f.end + delta, f.len, f.key));
      }
      // A fold the edit touched is gone (its picture was deleted with its text).
    }
    this.map = new OffsetMap(kept);
  }

  /**
   * Starts drawing every picture the note needs that is not there yet. Formulas and diagrams go
   * to the render service (its listener tells the editor); the rest come back as jobs.
   */
  requestMissing(text: string, spans: MdSpan[], colors: ThemeColors): PictureJob[] {
    if (!this.enabled) {
      return [];
    }
    this.update(text);
    const service = RenderService.shared();
    const theme = mermaidTheme(colors.surface, colors.onSurface, colors.outline, colors.accentContainer,
      colors.surfaceSunken);
    const out: PictureJob[] = [];
    let baseIndex = 0;
    for (const b of topLevelBlocks(this.blocks)) {
      const key = this.keyOf(text, b);
      const isBase = b.kind === 'base';
      const index = baseIndex;
      if (isBase) {
        baseIndex++;
      }
      if (this.picture(key) !== undefined || this.queued.has(key)) {
        continue;
      }
      if (b.kind === 'math') {
        if (this.renderMath) {
          service.request('math', blockSource(text, b).trim(), true, this.dark, this.macros, theme, this.width, true);
        }
        continue;
      }
      if (b.kind === 'mermaid') {
        if (this.renderDiagrams) {
          service.request('mermaid', blockSource(text, b).trim(), true, this.dark, this.macros, theme, this.width,
            true);
        }
        continue;
      }
      if (b.kind === 'code') {
        continue;
      }
      const data = this.dataFor(text, b, colors, index);
      if (data !== undefined) {
        this.queued.add(key);
        out.push(new PictureJob(key, data));
      }
    }
    // Flow 3: the chips of the property line.
    for (const c of this.chips) {
      if (this.picture(c.key) !== undefined || this.queued.has(c.key)) {
        continue;
      }
      const d = new BlockPictureData(colors);
      d.kind = 'chip';
      d.title = c.label;
      d.chipBg = c.bg;
      d.chipFg = c.fg;
      d.width = this.width;
      this.queued.add(c.key);
      out.push(new PictureJob(c.key, d));
    }
    if (this.renderMath) {
      for (const s of spans) {
        if (s.kind === 'math') {
          service.request('math', inlineMathSource(text.substring(s.start, s.end)), false, this.dark, this.macros,
            theme, 0, true);
        }
      }
    }
    return out;
  }

  private dataFor(text: string, b: MdBlock, colors: ThemeColors, baseIndex: number): BlockPictureData | undefined {
    const d = new BlockPictureData(colors);
    d.kind = b.kind;
    d.width = this.width;
    switch (b.kind) {
      case 'callout': {
        const c = resolveCallout(b.info, this.types);
        d.title = b.title.trim().length > 0 ? b.title.trim() : c.defaultTitle;
        d.icon = calloutIcon(c.type.icon);
        d.color = c.color;
        d.fold = b.fold;
        d.lines = pictureLines(plainPreview(calloutBody(text, b), PREVIEW_LINES));
        return d;
      }
      case 'columns': {
        d.stack = this.stack && this.width < 480;
        d.columns = b.columns.map((c: MdColumn, i: number): PictureColumn => {
          const col = new PictureColumn();
          col.key = `c${i}`;
          col.weight = c.width > 0 ? c.width : 1;
          col.lines = pictureLines(plainPreview(text.substring(c.start, c.end), PREVIEW_LINES));
          return col;
        });
        return d;
      }
      case 'inkblock': {
        const ref = this.refs.find((r: InkBlockRef) => r.start <= b.start && r.end >= b.start);
        if (ref === undefined) {
          return undefined;
        }
        const root = libraryRootPath();
        const path = root.length > 0 ? `${root}/${ref.svgPath}` : ref.svgPath;
        d.image = `file://${path}`;
        d.imageHeight = svgHeightFor(path, this.width);
        return d;
      }
      case 'base': {
        d.title = 'base';
        const k = this.knowledge;
        if (k !== undefined) {
          try {
            const r = k.baseQuery(`${this.notePath}#${baseIndex}`, '', 0, 5);
            d.title = r.views.length > 0 ? r.views[0].name : 'base';
            d.caption = r.titles.join(' · ');
            d.rows = r.rows.map((row: BaseRow, i: number): PictureLine => new PictureLine(row.cells.join(' · '), `r${i}`));
          } catch (e) {
            d.rows = [];
          }
        }
        return d;
      }
      case 'dataview': {
        d.title = 'Dataview';
        d.rows = pictureLines(blockSource(text, b).split('\n').slice(0, 5));
        return d;
      }
      default: {
        d.caption = b.info.trim();
        d.lines = pictureLines(plainPreview(blockSource(text, b), PREVIEW_LINES));
        return d;
      }
    }
  }

  /** The picture as text: an image attachment of its drawn size. */
  attachment(pic: RenderedPicture, inline: boolean): StyledString {
    const w = Math.min(pic.width, this.width);
    const h = pic.width > 0 ? pic.height * (w / pic.width) : pic.height;
    return new StyledString(new ImageAttachment({
      value: pic.pixels,
      size: { width: w, height: h },
      verticalAlign: inline ? ImageSpanAlignment.CENTER : ImageSpanAlignment.BOTTOM,
      objectFit: ImageFit.Contain
    }));
  }

  /** Puts the planned pictures into the styled text (offsets in the note's text). */
  applyFolds(ms: MutableStyledString): void {
    const folds = this.map.folds;
    for (let i = folds.length - 1; i >= 0; i--) {
      const f = folds[i];
      if (f.key === CHIPS_KEY) {
        ms.insertStyledString(f.start, this.chipLine());
        continue;
      }
      const pic = this.picture(f.key);
      if (pic === undefined) {
        continue;
      }
      // Inline formulas sit in the line; blocks take their own line.
      const inline = f.key.startsWith('math-');
      if (f.start === f.end) {
        ms.insertStyledString(f.start, this.attachment(pic, false));
      } else {
        ms.replaceStyledString(f.start, f.end - f.start, this.attachment(pic, inline));
      }
    }
  }

  /** Font styles that color code blocks (MD-15), as offsets in the note's text. */
  codeStyles(text: string, dark: boolean, lineHeight: number): StyleOptions[] {
    const out: StyleOptions[] = [];
    if (text.length > MAX_HIGHLIGHT) {
      return out;
    }
    this.update(text);
    for (const b of topLevelBlocks(this.blocks)) {
      if (b.kind !== 'code' || b.contentEnd <= b.contentStart) {
        continue;
      }
      const lang = b.info.trim().split(/\s+/)[0];
      if (lang.length === 0) {
        continue;
      }
      const code = text.substring(b.contentStart, b.contentEnd);
      const spans: CodeSpan[] = highlightCode(lang, code, dark, 0, -1);
      for (const s of spans) {
        if (s.end <= s.start) {
          continue;
        }
        out.push({
          start: b.contentStart + s.start,
          length: s.end - s.start,
          styledKey: StyledStringKey.FONT,
          styledValue: new TextStyle({
            fontColor: s.color,
            fontSize: LengthMetrics.fp(TypeSize.code),
            fontWeight: s.bold ? FontWeight.Bold : FontWeight.Normal,
            fontStyle: s.italic ? FontStyle.Italic : FontStyle.Normal,
            fontFamily: 'monospace'
          })
        });
      }
    }
    return out;
  }

  /** The code block or Dataview query around a text offset, if any (Copy code, Block options). */
  codeAt(text: string, offset: number): MdBlock | undefined {
    this.update(text);
    return topLevelBlocks(this.blocks).find((b: MdBlock) => (b.kind === 'code' || b.kind === 'dataview') &&
      offset >= b.start && offset <= b.end);
  }

  /** The ink block whose picture is at a text offset, if any. */
  inkBlockAt(offset: number): InkBlockRef | undefined {
    return this.refs.find((r: InkBlockRef) => offset >= r.start && offset <= r.end);
  }
}

/** Height of an SVG drawn `width` wide, from its viewBox or size; 200 when unknown. */
function svgHeightFor(path: string, width: number): number {
  try {
    const head = fileIo.readTextSync(path, { offset: 0, length: 2048 });
    const vb = /viewBox="\s*[-\d.]+[\s,]+[-\d.]+[\s,]+([\d.]+)[\s,]+([\d.]+)\s*"/.exec(head);
    if (vb !== null && Number(vb[1]) > 0) {
      return Math.round(width * Number(vb[2]) / Number(vb[1]));
    }
    const w = /\swidth="([\d.]+)/.exec(head);
    const h = /\sheight="([\d.]+)/.exec(head);
    if (w !== null && h !== null && Number(w[1]) > 0) {
      return Math.round(width * Number(h[1]) / Number(w[1]));
    }
  } catch (e) {
    return 200;
  }
  return 200;
}
