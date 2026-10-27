import {
  adjustShape as coreAdjustShape,
  fragmentSvg as coreFragmentSvg,
  InkPoint,
  panelShape as corePanelShape,
  Rect,
  recognizeShape as coreRecognizeShape,
  snapRulerAngle as coreSnapRulerAngle
} from 'libinkstead_ohos.so';
import { PenStyle, ShapeFit } from './CanvasApi';
import { stubAdjust, stubFragmentSvg, stubPanelShape, stubRecognize } from './StubShapes';
import { snapAngleLocal } from './ToolsMath';

// The M4 free functions of the core (shape recognition and the ruler snap), declared in the M4
// block of index.d.ts. When the packaged library is not the core (the stub build), or a call
// fails, the app-side versions in StubShapes and ToolsMath answer instead, so the shape tools keep
// working everywhere.

function native(): boolean {
  return typeof coreRecognizeShape === 'function';
}

/** True when the native core recognizes shapes itself. */
export function hasNativeShapes(): boolean {
  return native();
}

export function recognizeShape(style: PenStyle, points: InkPoint[], always: boolean): ShapeFit | undefined {
  if (native()) {
    try {
      const fit = coreRecognizeShape(style, points, always);
      return fit === null ? undefined : fit;
    } catch (e) {
      // fall through to the app-side recognizer
    }
  }
  return stubRecognize(style, points, always);
}

export function adjustShape(fit: ShapeFit, x: number, y: number): ShapeFit {
  if (typeof coreAdjustShape === 'function') {
    try {
      return coreAdjustShape(fit, x, y);
    } catch (e) {
      // fall through
    }
  }
  return stubAdjust(fit, x, y);
}

export function panelShape(kind: string, rect: Rect): ShapeFit {
  if (typeof corePanelShape === 'function') {
    try {
      return corePanelShape(kind, rect);
    } catch (e) {
      // fall through
    }
  }
  return stubPanelShape(kind, rect);
}

export function snapRulerAngle(deg: number): number {
  if (typeof coreSnapRulerAngle === 'function') {
    try {
      return coreSnapRulerAngle(deg);
    } catch (e) {
      // fall through
    }
  }
  return snapAngleLocal(deg);
}

/** The selection as SVG for the pasteboard ("Copy as SVG"). */
export function fragmentSvg(fragment: string): string {
  if (typeof coreFragmentSvg === 'function') {
    try {
      return coreFragmentSvg(fragment);
    } catch (e) {
      // fall through
    }
  }
  return stubFragmentSvg(fragment);
}
