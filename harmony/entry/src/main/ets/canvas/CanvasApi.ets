// SPDX-License-Identifier: GPL-3.0-or-later

import {
  EraseFilter,
  InkLibrary,
  InkNotebook,
  InkPage,
  PageChange,
  PageSummary,
  PenStyle,
  PenToolM4,
  Selection,
  SelectKinds,
  StrokeView
} from 'libinkstead_ohos.so';

// The M4 part of the core's API (pen and canvas), as the core exports it through napi-ohos:
// camelCase names and lowercase string enums, the same as the M4 block of index.d.ts. The
// in-memory stub (core/StubCore.ets) implements all of it.

// Types the core's M4 block of index.d.ts declares are used from there, so the app, the stub and the
// native core share one nominal type each (ArkTS has no structural typing). The aliases keep the names
// the canvas code was written with.
export {
  Anchor,
  ArtPath,
  ArtText,
  CanvasObject,
  CommitOptions,
  CommitResult,
  ConnectorEnd,
  DaySlot,
  EraseFilter,
  Hotspot,
  InkBlockInfo,
  LayerInfo,
  LineStyle,
  LinkTarget,
  Measurement,
  MirrorAxis,
  ObjectKind,
  OutlineItem,
  PenStyle,
  PlannerSpec,
  RulerPose,
  SelectKinds,
  Selection,
  ShapeFit,
  SnapResult,
  Sticker,
  StickerPack,
  TemplateArt
} from 'libinkstead_ohos.so';

/** PenTool plus the M4 pens. Older cores draw the new ones as ballpoint. */
export type CanvasTool = PenToolM4;
/** StrokeView with the M4 fields (layer, z, fill, pattern, mirror and group). */
export type StrokeViewM4 = StrokeView;
/** PageChange with the objects the core adds and removes. */
export type PageChangeM4 = PageChange;
/** PageSummary with kind, lock and planner date. */
export type PageSummaryM4 = PageSummary;

/**
 * The M4 methods of the core's classes. The M4 block of index.d.ts declares them on InkPage,
 * InkNotebook and InkLibrary (interface merging), so the editor calls them directly; the names
 * say which part of the API the code uses.
 */
export type CanvasPage = InkPage;
export type CanvasNotebook = InkNotebook;
export type CanvasLibrary = InkLibrary;
/** Everything that selectable content can be; the lasso default. */
export function allKinds(): SelectKinds {
  return { ink: true, highlights: true, shapes: true, tape: true, images: true, text: true, stickers: true };
}

export function emptySelection(): Selection {
  return { strokes: [], objects: [], lockedSkipped: 0 };
}

export function selectionSize(sel: Selection): number {
  return sel.strokes.length + sel.objects.length;
}

export function noFilter(): EraseFilter {
  return { ink: false, highlights: false, shapes: false, tape: false };
}

/** True when the filter limits the eraser at all (PEN-11 badge). */
export function filterActive(f: EraseFilter): boolean {
  return f.ink || f.highlights || f.shapes || f.tape || (f.color !== undefined && f.color !== null) ||
    (f.layer !== undefined && f.layer !== null);
}

/** A change with nothing in it. */
export function emptyChange(): PageChangeM4 {
  return { added: [], removed: [], addedObjects: [], removedObjects: [] };
}

/** Normalizes a change from any core: M1 cores leave out the object lists. */
export function changeM4(change: PageChange): PageChangeM4 {
  const c = change as PageChangeM4;
  return {
    added: c.added as StrokeViewM4[],
    removed: c.removed,
    addedObjects: c.addedObjects === undefined || c.addedObjects === null ? [] : c.addedObjects,
    removedObjects: c.removedObjects === undefined || c.removedObjects === null ? [] : c.removedObjects
  };
}

/** The pen as a full PenStyle, with the defaults of the M1 pens. */
export function penStyle(tool: CanvasTool, color: string, width: number): PenStyle {
  return {
    tool: tool,
    color: color,
    width: width,
    lineStyle: 'solid',
    opacity: 1,
    nibAngle: 30,
    ratio: 6,
    fill: null,
    heads: 'none',
    pattern: tool === 'tape' ? 'solid' : ''
  };
}
