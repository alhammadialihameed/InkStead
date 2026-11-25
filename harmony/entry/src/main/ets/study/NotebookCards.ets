// SPDX-License-Identifier: GPL-3.0-or-later

import {
  InkPoint,
  InkSelection,
  LibraryItem,
  InkSide,
  OcclusionMask,
  PageCardMark,
  Rect,
  StrokeView,
  WrittenStroke
} from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { Study } from './StudyCore';
import { INK_BLACK_CORE } from '../editor/InkGeometry';

// M7 in the notebook (flow 6 "Make" and "Tape"): a lasso becomes a flashcard (LRN-06) or an
// occlusion card (LRN-07), quick mode makes one card from every two lassos, tape on a page turns
// into occlusion cards, and pages show which of their strokes became cards. No UI, so it runs in
// the unit tests against the stub.

export const ANSWER_SELECT: string = 'select';
export const ANSWER_TYPE: string = 'type';
export const ANSWER_WRITE: string = 'write';

/** The core draws the picture of an occlusion card around the ink with this margin, pt. */
const OCCLUSION_MARGIN = 4;

/** A side picked with the lasso: what the core needs, and the SVG of its strokes for the panel. */
export class LassoSide {
  selection: InkSelection;
  svg: string;

  constructor(selection: InkSelection, svg: string) {
    this.selection = selection;
    this.svg = svg;
  }
}

/** A card quick mode saved, drawn in the "Made here" strip (flow 6, Make A2): its question over its answer. */
export class MadeHereCard {
  question: string;
  answer: string;

  constructor(question: string, answer: string) {
    this.question = question;
    this.answer = answer;
  }
}

/** The newest card first, as the strip shows them, keeping at most [keep]. Pure. */
export function addMadeHere(list: MadeHereCard[], card: MadeHereCard, keep: number = 30): MadeHereCard[] {
  return [card].concat(list).slice(0, keep);
}

/** The cards tape made (flow 6, Tape A3): the deck's file, the card block in it and how many. */
export class TapeMade {
  deckFile: string;
  block: string;
  count: number;

  constructor(deckFile: string, block: string, count: number) {
    this.deckFile = deckFile;
    this.block = block;
    this.count = count;
  }
}

/** The deck's name from its file, `Flashcards/The heart.md` as "The heart". Pure. */
export function deckNameOf(file: string): string {
  const name = file.substring(file.lastIndexOf('/') + 1);
  return name.endsWith('.md') ? name.substring(0, name.length - 3) : name;
}

/** The card being made in the panel. */
@Observed
export class CardDraft {
  question: LassoSide | undefined = undefined;
  answerMode: string = ANSWER_TYPE;
  answer: LassoSide | undefined = undefined;
  answerText: string = '';
  deckFile: string = '';
  bothWays: boolean = false;
  quick: boolean = false;
  /** The next lasso is the answer (Select on page, or quick mode). */
  waitingForAnswer: boolean = false;
  saving: boolean = false;

  ready(written: boolean): boolean {
    if (this.question === undefined) {
      return false;
    }
    if (this.answerMode === ANSWER_SELECT) {
      return this.answer !== undefined;
    }
    return this.answerMode === ANSWER_TYPE ? this.answerText.trim().length > 0 : written;
  }
}

/** The occlusion card being made over a lassoed picture. */
@Observed
export class OcclusionDraft {
  side: LassoSide;
  /** The picture's box in page points. */
  box: Rect;
  shapes: OcclusionMask[] = [];
  hideAll: boolean = true;
  deckFile: string = '';

  constructor(side: LassoSide, box: Rect) {
    this.side = side;
    this.box = box;
  }

  /** Masks numbered from 1, as the core asks them. */
  numbered(): OcclusionMask[] {
    return this.shapes.map((m: OcclusionMask, i: number): OcclusionMask => {
      return {
        id: i + 1,
        shape: m.shape,
        x: m.x,
        y: m.y,
        width: m.width,
        height: m.height,
        d: m.d,
        label: m.label
      };
    });
  }
}

/** What the notebook gives the cards: the open page and its strokes, and the lasso's. */
export interface CardsHost {
  notebookId(): string;
  pageId(): string;
  /** The strokes of the lasso now. */
  selectedStrokes(): StrokeView[];
  /** The page's strokes. */
  pageStrokes(): StrokeView[];
  clearSelection(): void;
}

function union(boxes: Rect[]): Rect {
  let x0 = Number.POSITIVE_INFINITY;
  let y0 = Number.POSITIVE_INFINITY;
  let x1 = Number.NEGATIVE_INFINITY;
  let y1 = Number.NEGATIVE_INFINITY;
  for (const b of boxes) {
    x0 = Math.min(x0, b.x);
    y0 = Math.min(y0, b.y);
    x1 = Math.max(x1, b.x + b.width);
    y1 = Math.max(y1, b.y + b.height);
  }
  return { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
}

/** Strokes drawn on white as an SVG, with a margin in pt, for the panel's previews. */
export function strokesSvg(strokes: StrokeView[], m: number = 6): string {
  if (strokes.length === 0) {
    return '';
  }
  const b = union(strokes.map((s: StrokeView) => s.bbox));
  const paths: string[] = [];
  for (const s of strokes) {
    const o = s.outline;
    if (o.length < 6) {
      continue;
    }
    const pts: string[] = [];
    for (let i = 0; i + 1 < o.length; i += 2) {
      pts.push(`${i === 0 ? 'M' : 'L'}${o[i].toFixed(1)} ${o[i + 1].toFixed(1)}`);
    }
    const hex = s.style.color.startsWith('#') ? s.style.color.substring(1) : s.style.color;
    const rgb = hex.length >= 6 ? hex.substring(0, 6) : '1A1A1A';
    const alpha = (hex.length === 8 ? parseInt(hex.substring(6, 8), 16) / 255 : 1) * s.opacity *
      (s.style.tool === 'highlighter' ? 0.4 : 1);
    paths.push(`<path d="${pts.join(' ')} Z" fill="#${rgb}" fill-opacity="${alpha.toFixed(2)}"/>`);
  }
  const vb = `${(b.x - m).toFixed(1)} ${(b.y - m).toFixed(1)} ${(b.width + 2 * m).toFixed(1)} ${(b.height + 2 * m)
    .toFixed(1)}`;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${vb}" width="${(b.width + 2 * m).toFixed(0)}" ` +
    `height="${(b.height + 2 * m).toFixed(0)}"><rect x="${(b.x - m).toFixed(1)}" y="${(b.y - m).toFixed(1)}" ` +
    `width="${(b.width + 2 * m).toFixed(1)}" height="${(b.height + 2 * m).toFixed(1)}" fill="#FFFFFF"/>` + // ink-content: the card picture's white paper (an SVG for the core)
    `${paths.join('')}</svg>`;
}

function isTape(s: StrokeView): boolean {
  return (s.style.tool as string) === 'tape';
}

/** Points written in the panel's pad (vp) as strokes for the core, in pt. */
export function writtenInk(strokes: number[][]): WrittenStroke[] {
  return strokes.filter((s: number[]) => s.length >= 2).map((s: number[]): WrittenStroke => {
    const points: InkPoint[] = [];
    for (let i = 0; i + 1 < s.length; i += 2) {
      points.push({ x: s[i], y: s[i + 1], pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: (i / 2) * 8 });
    }
    return { style: { tool: 'ballpoint', color: INK_BLACK_CORE, width: 1.5 }, points: points };
  });
}

function selectionSide(s: LassoSide): InkSide {
  return { kind: 'selection', selection: s.selection, text: null, strokes: null };
}

/** The cards of one open notebook: the panel's draft, the occlusion editor and the page marks. */
@Observed
export class NotebookCards {
  draft: CardDraft | undefined = undefined;
  occlusion: OcclusionDraft | undefined = undefined;
  quickMade: number = 0;
  /** The cards quick mode made here, newest first (flow 6, Make A2). */
  madeHere: MadeHereCard[] = [];
  /** What the tape last turned into, until its card is closed (Tape A3). */
  tapeMade: TapeMade | undefined = undefined;
  pageMarks: PageCardMark[] = [];
  /**
   * "Lasso picks cards" (flow 6 "Make" A1): while on, each lasso goes straight to the card panel,
   * the question first, then the answer when the panel asks for one.
   */
  picking: boolean = false;
  private study: Study;
  private host: CardsHost;

  constructor(study: Study, host: CardsHost) {
    this.study = study;
    this.host = host;
  }

  /** The tape strips on the page now open. */
  tapeStrips(): number {
    return this.host.pageStrokes().filter((s: StrokeView) => isTape(s)).length;
  }

  /** The current lasso as a side of a card, or undefined when it holds no ink. */
  lassoSide(): LassoSide | undefined {
    const ink = this.host.selectedStrokes().filter((s: StrokeView) => !isTape(s));
    if (ink.length === 0) {
      return undefined;
    }
    const b = union(ink.map((s: StrokeView) => s.bbox));
    const sel: InkSelection = {
      notebook: this.host.notebookId(),
      page: this.host.pageId(),
      strokes: ink.map((s: StrokeView) => s.id),
      bbox: [b.x, b.y, b.x + b.width, b.y + b.height]
    };
    return new LassoSide(sel, strokesSvg(ink));
  }

  private defaultDeck(): string {
    try {
      return this.study.defaultDeckFile(this.host.notebookId());
    } catch (e) {
      return '';
    }
  }

  /** "Make flashcard": the lasso is the question and the panel opens. False when nothing is lassoed. */
  startFlashcard(): boolean {
    const side = this.lassoSide();
    if (side === undefined) {
      return false;
    }
    let d = this.draft;
    if (d === undefined) {
      d = new CardDraft();
      d.deckFile = this.defaultDeck();
    }
    d.question = side;
    d.answer = undefined;
    d.waitingForAnswer = d.quick || d.answerMode === ANSWER_SELECT;
    if (d.waitingForAnswer) {
      d.answerMode = ANSWER_SELECT;
    }
    this.draft = d;
    this.host.clearSelection();
    return true;
  }

  /** A lasso just made: hands it to the panel. True when it was taken. */
  lassoMade(): boolean {
    if (this.draft !== undefined) {
      this.lassoForCard();
      return true;
    }
    return this.picking ? this.startFlashcard() : false;
  }

  /** Quick mode from the panel: every two lassos make a card. */
  setQuick(on: boolean): void {
    const d = this.draft;
    if (d === undefined) {
      return;
    }
    d.quick = on;
    if (on) {
      d.answerMode = ANSWER_SELECT;
      d.waitingForAnswer = d.question === undefined || d.answer === undefined;
    }
  }

  setAnswerMode(mode: string): void {
    const d = this.draft;
    if (d === undefined) {
      return;
    }
    d.answerMode = mode;
    d.waitingForAnswer = mode === ANSWER_SELECT && d.answer === undefined;
  }

  /**
   * A lasso made while the panel waits: the answer, or in quick mode the next question. True when
   * quick mode now has a whole card to save.
   */
  lassoForCard(): boolean {
    const d = this.draft;
    if (d === undefined || (d.question !== undefined && !d.waitingForAnswer)) {
      return false;
    }
    const side = this.lassoSide();
    if (side === undefined) {
      return false;
    }
    if (d.question === undefined) {
      d.question = side;
      d.waitingForAnswer = true;
      d.answerMode = ANSWER_SELECT;
    } else {
      d.answer = side;
      d.waitingForAnswer = false;
    }
    this.host.clearSelection();
    return d.quick && d.answer !== undefined;
  }

  /** Saves the card; '' or the error's message. */
  save(written: WrittenStroke[]): string {
    const d = this.draft;
    if (d === undefined || d.question === undefined) {
      return '';
    }
    let answer: InkSide;
    if (d.answerMode === ANSWER_SELECT) {
      if (d.answer === undefined) {
        return '';
      }
      answer = selectionSide(d.answer);
    } else if (d.answerMode === ANSWER_TYPE) {
      answer = { kind: 'text', selection: null, text: d.answerText.trim(), strokes: null };
    } else {
      answer = { kind: 'written', selection: null, text: null, strokes: written };
    }
    d.saving = true;
    try {
      this.study.makeInkCard({
        question: selectionSide(d.question),
        answer: answer,
        deckFile: d.deckFile,
        bothWays: d.bothWays,
        includeBackground: false
      }, null, null);
    } catch (e) {
      d.saving = false;
      return errorText(e);
    }
    this.quickMade++;
    if (d.quick) {
      this.madeHere = addMadeHere(this.madeHere, new MadeHereCard(d.question.svg, d.answer !== undefined ? d.answer.svg : ''));
      const next = new CardDraft();
      next.answerMode = ANSWER_SELECT;
      next.deckFile = d.deckFile;
      next.bothWays = d.bothWays;
      next.quick = true;
      next.waitingForAnswer = true;
      this.draft = next;
    } else {
      this.draft = undefined;
    }
    this.refreshMarks();
    return '';
  }

  /** Closes the panel; returns how many cards quick mode made. */
  end(): number {
    const made = this.draft !== undefined && this.draft.quick ? this.quickMade : 0;
    this.draft = undefined;
    this.quickMade = 0;
    this.madeHere = [];
    return made;
  }

  /** "Occlusion card": the lassoed ink is the picture, tape in the lasso the first shapes. */
  startOcclusion(): boolean {
    const all = this.host.selectedStrokes();
    const ink = all.filter((s: StrokeView) => !isTape(s));
    const tape = all.filter((s: StrokeView) => isTape(s));
    const strokes = ink.length > 0 ? ink : tape;
    if (strokes.length === 0) {
      return false;
    }
    const b = union(all.map((s: StrokeView) => s.bbox));
    const sel: InkSelection = {
      notebook: this.host.notebookId(),
      page: this.host.pageId(),
      strokes: ink.map((s: StrokeView) => s.id),
      bbox: [b.x, b.y, b.x + b.width, b.y + b.height]
    };
    const i = union(strokes.map((s: StrokeView) => s.bbox));
    const box: Rect = {
      x: i.x - OCCLUSION_MARGIN,
      y: i.y - OCCLUSION_MARGIN,
      width: i.width + 2 * OCCLUSION_MARGIN,
      height: i.height + 2 * OCCLUSION_MARGIN
    };
    const draft = new OcclusionDraft(new LassoSide(sel, strokesSvg(strokes, OCCLUSION_MARGIN)), box);
    draft.deckFile = this.defaultDeck();
    if (tape.length > 0) {
      try {
        draft.shapes = this.study.pageTapeMasks(sel.notebook, sel.page,
          [box.x, box.y, box.x + box.width, box.y + box.height])
          .filter((m: OcclusionMask) => m.width > 0 && m.height > 0);
      } catch (e) {
        draft.shapes = [];
      }
    }
    this.occlusion = draft;
    this.host.clearSelection();
    return true;
  }

  /** Saves the occlusion card; '' or the error's message. */
  saveOcclusion(): string {
    const d = this.occlusion;
    if (d === undefined || d.shapes.length === 0) {
      return '';
    }
    try {
      this.study.makeOcclusionCard({
        selection: d.side.selection,
        path: null,
        masks: d.numbered(),
        mode: d.hideAll ? 'hide-all-guess-one' : 'hide-one-guess-one',
        deckFile: d.deckFile,
        notebook: this.host.notebookId()
      }, null);
    } catch (e) {
      return errorText(e);
    }
    this.occlusion = undefined;
    this.refreshMarks();
    return '';
  }

  /** "Make occlusion cards from tape" for the page now open; '' or the error. */
  occlusionFromTape(): string {
    const count = this.tapeStrips();
    try {
      const made = this.study.occlusionFromTape(this.host.notebookId(), this.host.pageId(), '');
      this.tapeMade = new TapeMade(made.deckFile, made.block, count);
    } catch (e) {
      return errorText(e);
    }
    this.refreshMarks();
    return '';
  }

  /** The card marks of the page now open. */
  refreshMarks(): void {
    try {
      this.pageMarks = this.study.pageCardMarks(this.host.notebookId(), this.host.pageId());
    } catch (e) {
      this.pageMarks = [];
    }
  }

  /** The boxes of the page's card strokes, for the page's marks. */
  markBoxes(): Rect[] {
    return this.pageMarks.filter((m: PageCardMark) => m.bbox.length === 4).map((m: PageCardMark): Rect => {
      return { x: m.bbox[0], y: m.bbox[1], width: m.bbox[2] - m.bbox[0], height: m.bbox[3] - m.bbox[1] };
    });
  }

  /** The cards made from this page: one block may mark a question and an answer. */
  pageCards(): number {
    const blocks: string[] = [];
    for (const m of this.pageMarks) {
      if (blocks.indexOf(m.block) < 0) {
        blocks.push(m.block);
      }
    }
    return blocks.length;
  }
}

/** "Make cards" on the Study overview: the next notebook that opens starts with the lasso picking cards. */
export class CardPicking {
  static pendingPath: string | undefined = undefined;

  /** True once, when [path] is the notebook "Make cards" opened. */
  static take(path: string): boolean {
    if (CardPicking.pendingPath !== path) {
      return false;
    }
    CardPicking.pendingPath = undefined;
    return true;
  }
}

/**
 * The notebook "Make cards" opens: the last one opened, else the first one found in the library
 * (folders a few levels deep), else undefined.
 */
export function notebookForCards(api: LibraryApi): LibraryItem | undefined {
  try {
    const recent = api.recent(20).find((i: LibraryItem) => i.kind === 'notebook');
    if (recent !== undefined) {
      return recent;
    }
  } catch (e) {
    // Fall back to the folders.
  }
  const folders: string[] = [''];
  const depths: number[] = [0];
  let seen = 0;
  while (folders.length > 0 && seen < 500) {
    const folder = folders.shift() as string;
    const depth = depths.shift() as number;
    let items: LibraryItem[] = [];
    try {
      items = api.list(folder, { field: 'name', ascending: true, foldersFirst: true });
    } catch (e) {
      items = [];
    }
    seen += items.length;
    const nb = items.find((i: LibraryItem) => i.kind === 'notebook');
    if (nb !== undefined) {
      return nb;
    }
    if (depth < 3) {
      for (const i of items) {
        if (i.kind === 'folder' && !i.name.startsWith('.')) {
          folders.push(i.path);
          depths.push(depth + 1);
        }
      }
    }
  }
  return undefined;
}
