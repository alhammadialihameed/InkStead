// SPDX-License-Identifier: GPL-3.0-or-later

import { HitSource, ItemKind, Rect, SourceHit } from 'libinkstead_ohos.so';
import { mmss } from '../audio/AudioModel';

// Search everywhere (AUD-14, ORG-09 in M5) without ArkUI: the source tabs of design flow 5,
// grouping per item, where a hit is and where it opens. The core searches (searchAll).

/** A source tab and the sources it shows. */
export class SearchTab {
  id: string;
  sources: HitSource[];

  constructor(id: string, sources: HitSource[]) {
    this.id = id;
    this.sources = sources;
  }

  count(hits: SourceHit[]): number {
    return this.filter(hits).length;
  }

  filter(hits: SourceHit[]): SourceHit[] {
    if (this.id === 'all') {
      return hits;
    }
    return hits.filter((h: SourceHit) => this.sources.indexOf(h.source) >= 0);
  }
}

export const SEARCH_TABS: SearchTab[] = [
  new SearchTab('all', ['title', 'text', 'handwriting', 'scan', 'pdf', 'transcript']),
  new SearchTab('handwriting', ['handwriting']),
  new SearchTab('audio', ['transcript']),
  new SearchTab('pdf', ['pdf']),
  new SearchTab('typed', ['text', 'title']),
  new SearchTab('scans', ['scan'])
];

export function tabById(id: string): SearchTab {
  return SEARCH_TABS.find((t: SearchTab) => t.id === id) ?? SEARCH_TABS[0];
}

/** Hits shown per item before "N more". */
export const GROUP_SHOWN = 3;

/** The hits of one item, in the core's order. */
export class SearchGroup {
  path: string;
  title: string;
  kind: ItemKind;
  hits: SourceHit[] = [];

  constructor(first: SourceHit) {
    this.path = first.path;
    this.title = first.title;
    this.kind = first.kind;
  }
}

export function groupHits(hits: SourceHit[]): SearchGroup[] {
  const groups: SearchGroup[] = [];
  const byPath = new Map<string, SearchGroup>();
  for (const h of hits) {
    let g = byPath.get(h.path);
    if (g === undefined) {
      g = new SearchGroup(h);
      byPath.set(h.path, g);
      groups.push(g);
    }
    g.hits.push(h);
  }
  return groups;
}

/**
 * Where a hit is, for "Handwriting, p. 3", "Audio, 16:44", "Scan, photo", "PDF, p. 113" and
 * "Text, line 14". kind is the label's key; num a page or line counted from 1, or -1; time the
 * clock for audio.
 */
export class HitPlace {
  kind: string = 'title';
  num: number = -1;
  time: string = '';
}

export function placeOf(hit: SourceHit): HitPlace {
  const p = new HitPlace();
  const page = hit.page;
  const pageNum = page === undefined || page === null ? -1 : page + 1;
  switch (hit.source) {
    case 'handwriting':
      p.kind = 'handwriting';
      p.num = pageNum;
      break;
    case 'scan':
      p.kind = 'scan';
      p.num = pageNum;
      break;
    case 'pdf':
      p.kind = 'pdf';
      p.num = pageNum;
      break;
    case 'transcript':
      p.kind = 'audio';
      p.time = mmss(hit.atMs ?? 0);
      break;
    case 'text':
      p.kind = 'text';
      p.num = hit.line + 1;
      break;
    default:
      p.kind = 'title';
      break;
  }
  return p;
}

/** Audio starts this long before the word, so the sentence is heard. */
export const LEAD_MS = 2000;

/**
 * What the notebook does when it opens from a search hit: go to a page and mark the words, or
 * play a recording from a moment.
 */
export class SearchJump {
  notebookPath: string = '';
  pageId: string = '';
  boxes: Rect[] = [];
  rec: string = '';
  atMs: number = -1;
}

/** Where a hit opens: the item at a line (note) or page (PDF, from 0), plus a jump for notebooks. */
export class HitTarget {
  path: string = '';
  line: number = -1;
  jump: SearchJump | undefined = undefined;
}

export function targetOf(hit: SourceHit): HitTarget {
  const t = new HitTarget();
  t.path = hit.path;
  const page = hit.page;
  const pageId = hit.pageId;
  const target = hit.target;
  if (hit.kind === 'notebook') {
    const j = new SearchJump();
    j.notebookPath = hit.path;
    if (hit.source === 'transcript' && target !== undefined && target !== null && target.startsWith('r_')) {
      j.rec = target;
      j.atMs = Math.max(0, (hit.atMs ?? 0) - LEAD_MS);
      t.jump = j;
    } else if (pageId !== undefined && pageId !== null && pageId.length > 0) {
      j.pageId = pageId;
      // A scan hit has a page once its picture was found on one (NotebookPictures.placeHits),
      // its boxes then on the page.
      j.boxes = hit.source === 'handwriting' || hit.source === 'scan' ? hit.boxes : [];
      t.jump = j;
    }
    return t;
  }
  if (hit.kind === 'note' && hit.source === 'text') {
    t.line = hit.line;
  } else if ((hit.source === 'pdf' || hit.source === 'scan') && page !== undefined && page !== null) {
    t.line = page;
  }
  return t;
}

// The jump waits here between the search screen and the notebook it opens.

let pending: SearchJump | undefined = undefined;
let markedPage: string = '';
let markedBoxes: Rect[] = [];

export function setSearchJump(jump: SearchJump | undefined): void {
  pending = jump;
}

/** The jump for the notebook at [path], once; its marks stay on its page until the next jump. */
export function takeSearchJump(path: string): SearchJump | undefined {
  const j = pending;
  if (j === undefined || j.notebookPath !== path) {
    return undefined;
  }
  pending = undefined;
  markedPage = j.pageId;
  markedBoxes = j.boxes;
  return j;
}

/** The matched words of the last handwriting hit, when [pageId] is its page. */
export function searchMarksOn(pageId: string): Rect[] {
  return pageId.length > 0 && pageId === markedPage ? markedBoxes : [];
}

export function clearSearchMarks(): void {
  markedPage = '';
  markedBoxes = [];
}

/** Draws the marks in page pt: yellow boxes with a darker edge, as on the other platforms. */
export function drawSearchMarks(ctx: CanvasRenderingContext2D, pageId: string, hair: number): void {
  const boxes = searchMarksOn(pageId);
  if (boxes.length === 0) {
    return;
  }
  ctx.save();
  ctx.fillStyle = 'rgba(255, 214, 10, 0.35)';
  ctx.strokeStyle = 'rgba(224, 184, 0, 0.8)';
  ctx.lineWidth = hair * 1.5;
  for (const b of boxes) {
    ctx.fillRect(b.x - 2, b.y - 2, b.width + 4, b.height + 4);
    ctx.strokeRect(b.x - 2, b.y - 2, b.width + 4, b.height + 4);
  }
  ctx.restore();
}
