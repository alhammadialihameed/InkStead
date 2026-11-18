// SPDX-License-Identifier: GPL-3.0-or-later

// Flow 2 recheck: the logic behind the editor's context line, page groups, saved pen order and
// the Add page summary, kept apart from the UI so hypium can test it.

import { PageSummary, PenPreset } from 'libinkstead_ohos.so';
import { OutlineItem } from '../canvas/CanvasApi';

/** "School · Page 48 of 48": the notebook's folder, or '' at the top level. */
export function folderOf(notebookPath: string): string {
  const slash = notebookPath.lastIndexOf('/');
  if (slash <= 0) {
    return '';
  }
  const parent = notebookPath.substring(0, slash);
  return parent.substring(parent.lastIndexOf('/') + 1).trim();
}

/** A heading of the outline and the page it sits on. */
export interface PageHeading {
  index: number;
  title: string;
}

/** Pages under one heading (flow 2, Pages A1); [title] is '' for the pages before the first heading. */
export interface PageGroup {
  title: string;
  firstIndex: number;
  indices: number[];
}

/** Top-level, live headings in page order, then by their place on the page. */
export function pageHeadings(pages: PageSummary[], outline: OutlineItem[]): PageHeading[] {
  const found: PageHeading[] = [];
  const ys: number[] = [];
  outline.forEach((o: OutlineItem) => {
    if (o.parent.length > 0 || o.pageDeleted || o.title.trim().length === 0) {
      return;
    }
    const index = pages.findIndex((p: PageSummary) => p.id === o.pageId);
    if (index < 0) {
      return;
    }
    found.push({ index: index, title: o.title.trim() });
    ys.push(o.y);
  });
  const order: number[] = found.map((h: PageHeading, i: number) => i);
  order.sort((a: number, b: number) => found[a].index !== found[b].index ? found[a].index - found[b].index : ys[a] - ys[b]);
  return order.map((i: number) => found[i]);
}

/** The pages grouped under their headings; [] when the notebook has none (the plain grid). */
export function groupPages(pages: PageSummary[], outline: OutlineItem[]): PageGroup[] {
  const heads: PageHeading[] = [];
  pageHeadings(pages, outline).forEach((h: PageHeading) => {
    if (heads.length === 0 || heads[heads.length - 1].index !== h.index) {
      heads.push(h);
    }
  });
  if (heads.length === 0 || pages.length === 0) {
    return [];
  }
  const groups: PageGroup[] = [];
  const range = (from: number, to: number): number[] => {
    const out: number[] = [];
    for (let i = from; i < to; i++) {
      out.push(i);
    }
    return out;
  };
  if (heads[0].index > 0) {
    groups.push({ title: '', firstIndex: 0, indices: range(0, heads[0].index) });
  }
  heads.forEach((h: PageHeading, i: number) => {
    const end = i + 1 < heads.length ? heads[i + 1].index : pages.length;
    groups.push({ title: h.title, firstIndex: h.index, indices: range(h.index, end) });
  });
  return groups;
}

/** The heading a page sits under, or ''. */
export function headingOf(index: number, pages: PageSummary[], outline: OutlineItem[]): string {
  let title = '';
  pageHeadings(pages, outline).forEach((h: PageHeading) => {
    if (h.index <= index) {
      title = h.title;
    }
  });
  return title;
}

/** Saved pens after moving the one at [from] to [to] (flow 2, Pen settings A4). */
export function movePreset(presets: PenPreset[], from: number, to: number): PenPreset[] {
  if (from < 0 || from >= presets.length) {
    return presets;
  }
  const target = Math.max(0, Math.min(presets.length - 1, to));
  if (target === from) {
    return presets;
  }
  const list = presets.slice();
  const moved = list.splice(from, 1)[0];
  list.splice(target, 0, moved);
  return list;
}

/** A saved pen's new name: trimmed, at most 24 characters; '' keeps the old one. */
export function cleanPresetName(name: string): string {
  return name.trim().substring(0, 24);
}

/** "A4", "Letter", "A5" or '' for a page of [width] by [height] pt. */
export function paperSizeName(width: number, height: number): string {
  const short = Math.min(width, height);
  const long = Math.max(width, height);
  const names = ['A4', 'Letter', 'A5'];
  const shorts = [595.28, 612, 419.53];
  const longs = [841.89, 792, 595.28];
  for (let i = 0; i < names.length; i++) {
    if (Math.abs(shorts[i] - short) < 3 && Math.abs(longs[i] - long) < 3) {
      return names[i];
    }
  }
  return '';
}

/** The papers in the prototype's order (Blank, Lined, Grid, Dotted); others keep their place after them. */
export function orderTemplates(templates: string[]): string[] {
  const order = ['blank', 'lined', 'narrow', 'grid', 'dotted'];
  const rank = (t: string): number => order.indexOf(t) < 0 ? order.length : order.indexOf(t);
  return templates.map((t: string, i: number) => i)
    .sort((a: number, b: number) => rank(templates[a]) !== rank(templates[b]) ? rank(templates[a]) - rank(templates[b]) : a - b)
    .map((i: number) => templates[i]);
}

/** Ids of the chosen pages, in page order. */
export function chosenInOrder(pages: PageSummary[], chosen: string[]): string[] {
  return pages.filter((p: PageSummary) => chosen.indexOf(p.id) >= 0).map((p: PageSummary) => p.id);
}
