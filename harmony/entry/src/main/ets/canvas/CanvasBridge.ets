import inkstead, { InkPoint, Rect } from 'libinkstead_ohos.so';
import { PenStyle, RulerPose, ShapeFit } from './CanvasApi';
import { stubAdjust, stubFragmentSvg, stubPanelShape, stubRecognize } from './StubShapes';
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
