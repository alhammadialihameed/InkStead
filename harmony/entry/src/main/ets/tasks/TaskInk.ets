// SPDX-License-Identifier: GPL-3.0-or-later

import { canvasColor } from '../editor/InkGeometry';
import { CanvasObject, InkLibrary, PageSummary, Rect, StrokeView, TaskItem } from 'libinkstead_ohos.so';

/*
 * A handwritten task as ink (flow 9), as on Android: the strokes written beside a notebook
 * checkbox, cut from its page, so the Tasks list shows the line as it was written with
 * "Read as “…”" under it.
 */

/** How far from the box the line may run, pt: as far as the core looks for the task's words. */
const REACH = 640;

/** The ink of one task: its strokes' outlines and colors, and the box around them in pt. */
export class TaskInkShape {
  outlines: number[][] = [];
  colors: string[] = [];
  bounds: Rect = { x: 0, y: 0, width: 0, height: 0 };
}

/**
 * The strokes on the line of [box]: their bounds overlap the box's band and they start to its
 * reading side, each within REACH of it.
 */
export function taskLineStrokes(box: Rect, strokes: Rect[], rtl: boolean): number[] {
  const mid = box.y + box.height / 2;
  const pad = Math.max(box.height * 0.5, 4);
  const out: number[] = [];
  for (let i = 0; i < strokes.length; i++) {
    const r = strokes[i];
    const onLine = r.y - pad <= mid && mid <= r.y + r.height + pad;
    const right = r.x + r.width;
    const boxRight = box.x + box.width;
    const beside = rtl ? (right <= box.x + 2 && right >= box.x - REACH) : (r.x >= boxRight - 2 && r.x <= boxRight + REACH);
    if (onLine && beside) {
      out.push(i);
    }
  }
  return out;
}

/** The union of [rects]. */
export function unionOf(rects: Rect[]): Rect {
  let x0 = Number.MAX_VALUE;
  let y0 = Number.MAX_VALUE;
  let x1 = -Number.MAX_VALUE;
  let y1 = -Number.MAX_VALUE;
  for (const r of rects) {
    x0 = Math.min(x0, r.x);
    y0 = Math.min(y0, r.y);
    x1 = Math.max(x1, r.x + r.width);
    y1 = Math.max(y1, r.y + r.height);
  }
  const u: Rect = rects.length === 0 ? { x: 0, y: 0, width: 0, height: 0 } : { x: x0, y: y0, width: x1 - x0, height: y1 - y0 };
  return u;
}

/** Where a handwritten task sits: its page's number (from 1, 0 unknown) and its line, the box and the ink beside it. */
export class TaskPlace {
  number: number = 0;
  line: Rect | undefined = undefined;
}

/** The page number and line of [task] (flow 9, Notify A4); undefined when it is no notebook checkbox. */
export function taskPlace(library: InkLibrary, task: TaskItem, rtl: boolean): TaskPlace | undefined {
  const pageId = task.pageId;
  if (task.source !== 'notebook' || pageId === undefined || pageId === null) {
    return undefined;
  }
  try {
    const notebookId = library.item(task.path).notebookId;
    if (notebookId === undefined || notebookId === null) {
      return undefined;
    }
    const notebook = library.openNotebook(notebookId);
    const place = new TaskPlace();
    place.number = notebook.pages().findIndex((p: PageSummary) => p.id === pageId) + 1;
    const page = notebook.openPage(pageId);
    const box = page.objects().find((o: CanvasObject) => o.id === task.objectId);
    if (box !== undefined) {
      const boxRect: Rect = { x: box.x, y: box.y, width: box.w, height: box.h };
      const rects = page.strokes().filter((s: StrokeView) => (s.style.tool as string) !== 'highlighter')
        .map((s: StrokeView) => s.bbox);
      let picked = taskLineStrokes(boxRect, rects, rtl);
      if (picked.length === 0) {
        picked = taskLineStrokes(boxRect, rects, !rtl);
      }
      place.line = unionOf([boxRect].concat(picked.map((i: number) => rects[i])));
    }
    return place;
  } catch (e) {
    return undefined;
  }
}

export class TaskInk {
  private static cache: Map<string, TaskInkShape | null> = new Map<string, TaskInkShape | null>();

  /** Forgets every cut, after the library changed. */
  static clear(): void {
    TaskInk.cache.clear();
  }

  /** The ink beside [task]'s checkbox, or null when only typed text (or nothing) sits there. */
  static of(library: InkLibrary, task: TaskItem, rtl: boolean): TaskInkShape | null {
    if (task.source !== 'notebook' || task.pageId === undefined || task.pageId === null ||
      task.objectId === undefined || task.objectId === null) {
      return null;
    }
    const key = `${task.id}/${task.text}/${rtl}`;
    if (TaskInk.cache.has(key)) {
      return TaskInk.cache.get(key) ?? null;
    }
    let made: TaskInkShape | null = null;
    try {
      made = TaskInk.make(library, task, rtl);
    } catch (e) {
      made = null;
    }
    TaskInk.cache.set(key, made);
    return made;
  }

  private static make(library: InkLibrary, task: TaskItem, rtl: boolean): TaskInkShape | null {
    const notebookId = library.item(task.path).notebookId;
    if (notebookId === undefined || notebookId === null) {
      return null;
    }
    const page = library.openNotebook(notebookId).openPage(task.pageId as string);
    const box = page.objects().find((o: CanvasObject) => o.id === task.objectId);
    if (box === undefined) {
      return null;
    }
    const boxRect: Rect = { x: box.x, y: box.y, width: box.w, height: box.h };
    const all: StrokeView[] = page.strokes().filter((s: StrokeView) => (s.style.tool as string) !== 'highlighter');
    const rects = all.map((s: StrokeView) => s.bbox);
    let picked = taskLineStrokes(boxRect, rects, rtl);
    if (picked.length === 0) {
      picked = taskLineStrokes(boxRect, rects, !rtl);
    }
    if (picked.length === 0) {
      return null;
    }
    const shape = new TaskInkShape();
    const strokes = picked.map((i: number) => all[i]);
    shape.outlines = strokes.map((s: StrokeView) => s.outline);
    shape.colors = strokes.map((s: StrokeView) => canvasColor(s.style.color, 1));
    shape.bounds = unionOf(strokes.map((s: StrokeView) => s.bbox));
    return shape;
  }
}
