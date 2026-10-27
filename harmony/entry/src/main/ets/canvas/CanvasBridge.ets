// SPDX-License-Identifier: GPL-3.0-or-later

import inkstead, { InkPoint, Rect } from 'libinkstead_ohos.so';
import { CanvasFunctions, PenStyle, ShapeFit } from './CanvasApi';
import { stubAdjust, stubFragmentSvg, stubPanelShape, stubRecognize } from './StubShapes';
import { snapAngleLocal } from './ToolsMath';

// The M4 free functions of the core (shape recognition and the ruler snap). When the packaged
// library predates M4, or a call fails, the app-side versions in StubShapes and ToolsMath answer
// instead, so the shape tools keep working on the stub and on an older core.

function native(): CanvasFunctions | undefined {
  if (inkstead === undefined || inkstead === null) {
    return undefined;
  }
  const fns = inkstead as Object as CanvasFunctions;
  return typeof fns.recognizeShape === 'function' ? fns : undefined;
}

/** True when the native core recognizes shapes itself. */
export function hasNativeShapes(): boolean {
  return native() !== undefined;
}

export function recognizeShape(style: PenStyle, points: InkPoint[], always: boolean): ShapeFit | undefined {
  const fns = native();
  if (fns !== undefined) {
    try {
      const fit = fns.recognizeShape(style, points, always);
      return fit === null ? undefined : fit;
    } catch (e) {
      // fall through to the app-side recognizer
    }
  }
  return stubRecognize(style, points, always);
}

export function adjustShape(fit: ShapeFit, x: number, y: number): ShapeFit {
  const fns = native();
  if (fns !== undefined && typeof fns.adjustShape === 'function') {
    try {
      return fns.adjustShape(fit, x, y);
    } catch (e) {
      // fall through
    }
  }
  return stubAdjust(fit, x, y);
}

export function panelShape(kind: string, rect: Rect): ShapeFit {
  const fns = native();
  if (fns !== undefined && typeof fns.panelShape === 'function') {
    try {
      return fns.panelShape(kind, rect);
    } catch (e) {
      // fall through
    }
  }
  return stubPanelShape(kind, rect);
}

export function snapRulerAngle(deg: number): number {
  const fns = native();
  if (fns !== undefined && typeof fns.snapRulerAngle === 'function') {
    try {
      return fns.snapRulerAngle(deg);
    } catch (e) {
      // fall through
    }
  }
  return snapAngleLocal(deg);
}

/** The selection as SVG for the pasteboard ("Copy as SVG"). */
export function fragmentSvg(fragment: string): string {
  const fns = native();
  if (fns !== undefined && typeof fns.fragmentSvg === 'function') {
    try {
      return fns.fragmentSvg(fragment);
    } catch (e) {
      // fall through
    }
  }
  return stubFragmentSvg(fragment);
}
