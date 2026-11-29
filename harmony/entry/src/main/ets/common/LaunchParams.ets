// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';
import { Want } from '@kit.AbilityKit';

/**
 * A launch parameter for tests and measurements (docs/perf/measuring.md): `aa start ... --pb demo.perf true`.
 * Debug builds only. EntryAbility is exported, so any app can start it with any parameter; in a release build this
 * is always undefined. Every test parameter is read through here: tools/design/check_harmony_launch_params.py
 * fails on one that is read another way. What other apps may send is read in capture/IntentRouter.ets.
 */
export function debugParam(want: Want, name: string): Object | undefined {
  if (!BuildProfile.DEBUG) {
    return undefined;
  }
  return want.parameters?.[name];
}
