import inkstead, {
  InkPoint,
  PointShape,
  Rect,
  ShapeHandle,
  ShapeHandleDrag,
  ShapePanelGroup
} from 'libinkstead_ohos.so';
import { PenStyle, RulerPose, ShapeFit } from './CanvasApi';
import { isPointKindLocal, NEW_SHAPE_KINDS, SHAPE_GROUPS } from './ShapeCatalog';
import {
  canonicalKindLocal,
  stubDragShapeHandle,
  stubPointShape,
  stubPointTap,
  stubShapeHandleAt,
  stubShapeHandles
} from './StubMoreShapes';
import { stubAdjust, stubFragmentSvg, stubPanelShape, stubRecognize } from './StubShapes';
import { TILE_CELL_PT, tileLocal, WETNESS_STEPS } from './Watercolor';
import { alongRuler, rotateRuler, rulerCorners, snapAngleLocal } from './ToolsMath';

// The M4 free functions of the core (shape recognition and the ruler snap), declared in the M4
// block of index.d.ts. When the packaged library is not the core (the stub build), or a call
// fails, the app-side versions in StubShapes and ToolsMath answer instead, so the shape tools keep
// working everywhere.

// The default import, as in CoreBridge: undefined when the library is not packaged (and in the
// local unit tests), where named imports of the module functions would fail to link.
function core(): boolean {
  return inkstead !== undefined && inkstead !== null;
}

function native(): boolean {
  return core() && typeof inkstead.recognizeShape === 'function';
}

/** True when the native core recognizes shapes itself. */
export function hasNativeShapes(): boolean {
  return native();
}

export function recognizeShape(style: PenStyle, points: InkPoint[], always: boolean): ShapeFit | undefined {
  if (native()) {
    try {
      const fit = inkstead.recognizeShape(style, points, always);
      return fit === null ? undefined : fit;
    } catch (e) {
      // fall through to the app-side recognizer
    }
  }
  return stubRecognize(style, points, always);
}

export function adjustShape(fit: ShapeFit, x: number, y: number): ShapeFit {
  if (core() && typeof inkstead.adjustShape === 'function') {
    try {
      return inkstead.adjustShape(fit, x, y);
    } catch (e) {
      // fall through
    }
  }
  return stubAdjust(fit, x, y);
}

export function panelShape(kind: string, rect: Rect): ShapeFit {
  if (core() && typeof inkstead.panelShape === 'function') {
    try {
      return inkstead.panelShape(kind, rect);
    } catch (e) {
      // fall through
    }
  }
  return stubPanelShape(kind, rect);
}

export function snapRulerAngle(deg: number): number {
  if (core() && typeof inkstead.snapRulerAngle === 'function') {
    try {
      return inkstead.snapRulerAngle(deg);
    } catch (e) {
      // fall through
    }
  }
  return snapAngleLocal(deg);
}

/** The tool's body in page pt as x, y pairs: the edges a stroke snaps to (#168). */
export function rulerOutline(pose: RulerPose): number[] {
  if (core() && typeof inkstead.rulerOutline === 'function') {
    try {
      return inkstead.rulerOutline(pose);
    } catch (e) {
      // fall through
    }
  }
  return rulerCorners(pose);
}

/** The pose turned to `angleDeg` around the middle of the tool. */
export function rulerTurned(pose: RulerPose, angleDeg: number): RulerPose {
  if (core() && typeof inkstead.rulerTurned === 'function') {
    try {
      return inkstead.rulerTurned(pose, angleDeg);
    } catch (e) {
      // fall through
    }
  }
  return rotateRuler(pose, angleDeg);
}

/** What the stroke drawn so far becomes along the tool; empty when it is not along an edge. */
export function rulerStroke(points: InkPoint[], pose: RulerPose): InkPoint[] {
  if (points.length > 1 && core() && typeof inkstead.rulerStroke === 'function') {
    try {
      const flat: number[] = [];
      for (const p of points) {
        flat.push(p.x, p.y);
      }
      const line = inkstead.rulerStroke(flat, pose);
      const out: InkPoint[] = [];
      for (let i = 0; i + 1 < line.length; i += 2) {
        const src = points[Math.round(i / Math.max(1, line.length - 2) * (points.length - 1))];
        out.push({ x: line[i], y: line[i + 1], pressure: src.pressure, altitude: src.altitude, azimuth: src.azimuth,
          tMs: src.tMs });
      }
      return out;
    } catch (e) {
      // fall through
    }
  }
  return alongRuler(points, pose);
}

/** The selection as SVG for the pasteboard ("Copy as SVG"). */
export function fragmentSvg(fragment: string): string {
  if (core() && typeof inkstead.fragmentSvg === 'function') {
    try {
      return inkstead.fragmentSvg(fragment);
    } catch (e) {
      // fall through
    }
  }
  return stubFragmentSvg(fragment);
}

// More shapes (PEN-33): the panel's groups, point-by-point shapes and a shape's own handles. The
// stub's versions (StubMoreShapes) answer without the core.

/** The shape panel's groups (T9); the app's copy of the core's list without the core. */
export function shapePanelGroups(): ShapePanelGroup[] {
  if (core() && typeof inkstead.shapePanelGroups === 'function') {
    try {
      const groups = inkstead.shapePanelGroups();
      if (groups.length > 0) {
        return groups;
      }
    } catch (e) {
      // fall through
    }
  }
  return SHAPE_GROUPS;
}

/** The shapes the panel rings as new. */
export function shapeNewKinds(): string[] {
  if (core() && typeof inkstead.shapeNewKinds === 'function') {
    try {
      return inkstead.shapeNewKinds();
    } catch (e) {
      // fall through
    }
  }
  return NEW_SHAPE_KINDS;
}

/** True for polyline, closed polyline and curve, which are made tap by tap (T10). */
export function isPointShapeKind(kind: string): boolean {
  if (core() && typeof inkstead.shapeIsPointKind === 'function') {
    try {
      return inkstead.shapeIsPointKind(kind);
    } catch (e) {
      // fall through
    }
  }
  return isPointKindLocal(canonicalKindLocal(kind));
}

/** A polyline, closed polyline or curve through flat points; undefined for fewer than two. */
export function pointShape(kind: string, points: number[], closed: boolean): PointShape | undefined {
  if (core() && typeof inkstead.pointShape === 'function') {
    try {
      const s = inkstead.pointShape(kind, points, closed);
      return s === null ? undefined : s;
    } catch (e) {
      // fall through
    }
  }
  return stubPointShape(kind, points, closed);
}

/** What a tap does while a point-by-point shape is made: 'add', 'close' or 'finish'. */
export function pointShapeTap(points: number[], x: number, y: number, doubleTap: boolean): string {
  if (core() && typeof inkstead.pointShapeTap === 'function') {
    try {
      return inkstead.pointShapeTap(points, x, y, doubleTap);
    } catch (e) {
      // fall through
    }
  }
  return stubPointTap(points, x, y, doubleTap);
}

/** A shape's own handles (T11, T12), in the shape's coordinates. */
export function shapeHandles(paramsJson: string): ShapeHandle[] {
  if (core() && typeof inkstead.shapeHandles === 'function') {
    try {
      return inkstead.shapeHandles(paramsJson);
    } catch (e) {
      // fall through
    }
  }
  return stubShapeHandles(paramsJson);
}

/** The handle within `radius` pt of a point (shape coordinates), nearest first. */
export function shapeHandleAt(paramsJson: string, x: number, y: number, radius: number): string | undefined {
  if (core() && typeof inkstead.shapeHandleAt === 'function') {
    try {
      const id = inkstead.shapeHandleAt(paramsJson, x, y, radius);
      return id === null ? undefined : id;
    } catch (e) {
      // fall through
    }
  }
  return stubShapeHandleAt(paramsJson, x, y, radius);
}

/** The shape with handle `id` at (x, y); `all`: a held finger gives every corner the radius. */
export function dragShapeHandle(paramsJson: string, id: string, x: number, y: number,
  all: boolean): ShapeHandleDrag | undefined {
  if (core() && typeof inkstead.dragShapeHandle === 'function') {
    try {
      const d = inkstead.dragShapeHandle(paramsJson, id, x, y, all);
      return d === null ? undefined : d;
    } catch (e) {
      // fall through
    }
  }
  return stubDragShapeHandle(paramsJson, id, x, y);
}

// The watercolor brush (PEN-34): the paper tile and the wetness steps, from the core, or the app's
// port of them (Watercolor.ets) without it.

let tileCache: number[] | undefined = undefined;

/** The paper tile, 64 × 64 values 0 to 255, row by row; asked for once. */
export function watercolorTile(): number[] {
  const hit = tileCache;
  if (hit !== undefined) {
    return hit;
  }
  let tile: number[] = [];
  if (core() && typeof inkstead.watercolorTile === 'function') {
    try {
      tile = inkstead.watercolorTile();
    } catch (e) {
      tile = [];
    }
  }
  if (tile.length === 0) {
    tile = tileLocal();
  }
  tileCache = tile;
  return tile;
}

/** One tile cell on the paper, in pt. */
export function watercolorTileCellPt(): number {
  if (core() && typeof inkstead.watercolorTileCellPt === 'function') {
    try {
      return inkstead.watercolorTileCellPt();
    } catch (e) {
      // fall through
    }
  }
  return TILE_CELL_PT;
}

/** The pen panel's wetness steps: Dry, Medium, Wet. */
export function watercolorWetnessSteps(): number[] {
  if (core() && typeof inkstead.watercolorWetnessSteps === 'function') {
    try {
      const steps = inkstead.watercolorWetnessSteps();
      if (steps.length > 0) {
        return steps;
      }
    } catch (e) {
      // fall through
    }
  }
  return WETNESS_STEPS;
}
