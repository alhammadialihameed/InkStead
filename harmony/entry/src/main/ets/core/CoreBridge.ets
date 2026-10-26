// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import inkstead from 'libinkstead_ohos.so';

/** The core version, and whether it came from the native library. */
export interface CoreVersion {
  value: string;
  isNative: boolean;
}

/** Shown when the native core is not available. */
export const STUB_VERSION: string = '0.0.0';

/**
 * The one place the app talks to the Rust core (core/crates/inkstead-ohos, loaded from
 * entry/libs/<abi>/libinkstead_ohos.so). When the library is not packaged the import resolves
 * to undefined, and the bridge reports a stub version instead of failing.
 */
export function coreVersion(): CoreVersion {
  try {
    if (inkstead !== undefined && typeof inkstead.coreVersion === 'function') {
      return { value: inkstead.coreVersion(), isNative: true };
    }
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: coreVersion failed: %{public}s', JSON.stringify(e));
  }
  return { value: STUB_VERSION, isNative: false };
}
