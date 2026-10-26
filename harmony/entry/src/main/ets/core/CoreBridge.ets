// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import inkstead, { InkLibrary, InkPoint, StrokeStyle } from 'libinkstead_ohos.so';
import { StubLibrary, stubOutline } from './StubCore';

/** The core version, and whether it came from the native library. */
export interface CoreVersion {
  value: string;
  isNative: boolean;
}

/** Shown when the native core is not available. */
export const STUB_VERSION: string = '0.0.0';

/** Templates the stub offers; the core reports its own list. */
const STUB_TEMPLATES: string[] = ['blank', 'lined', 'dotted', 'grid'];

/**
 * The one place the app talks to the Rust core (core/crates/inkstead-ohos, loaded from
 * entry/libs/<abi>/libinkstead_ohos.so). When the library is not packaged the import resolves
 * to undefined, and the bridge falls back to the in-memory stub in StubCore.ets instead of failing.
 */
export function isNativeCore(): boolean {
  return inkstead !== undefined && typeof inkstead.coreVersion === 'function';
}

export function coreVersion(): CoreVersion {
  try {
    if (isNativeCore()) {
      return { value: inkstead.coreVersion(), isNative: true };
    }
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: coreVersion failed: %{public}s', JSON.stringify(e));
  }
  return { value: STUB_VERSION, isNative: false };
}

/** True when the packaged library has the M1 notebook API, not only the M0 functions. */
export function hasNativeInk(): boolean {
  return isNativeCore() && typeof inkstead.openLibrary === 'function' &&
    typeof inkstead.strokeOutline === 'function';
}

let library: InkLibrary | undefined = undefined;

/**
 * The library for this app, opened once. The native core keeps it in `path` (created when
 * missing); the stub keeps it in memory. If the native library fails to open, the stub is used so
 * the app stays usable, and the failure is logged. An older native build without the notebook
 * API also gets the stub.
 */
export function openInkLibrary(path: string): InkLibrary {
  if (library !== undefined) {
    return library;
  }
  if (hasNativeInk()) {
    try {
      library = inkstead.openLibrary(path);
      return library;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'core: openLibrary failed: %{public}s', JSON.stringify(e));
    }
  }
  library = new StubLibrary();
  return library;
}

/** The library in the app's files folder (filesDir/library). */
export function appLibrary(context: common.Context): InkLibrary {
  return openInkLibrary(`${context.filesDir}/library`);
}

/** Outline polygon of the stroke so far, for the live (wet) stroke. */
export function strokeOutline(style: StrokeStyle, points: InkPoint[]): number[] {
  if (hasNativeInk()) {
    try {
      return inkstead.strokeOutline(style, points);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: strokeOutline failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubOutline(style, points);
}

export function builtinTemplates(): string[] {
  if (hasNativeInk() && typeof inkstead.builtinTemplates === 'function') {
    try {
      return inkstead.builtinTemplates();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: builtinTemplates failed: %{public}s', JSON.stringify(e));
    }
  }
  return STUB_TEMPLATES;
}
