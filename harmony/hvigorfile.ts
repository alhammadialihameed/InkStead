// SPDX-License-Identifier: GPL-3.0-or-later

import * as fs from 'fs';
import { appTasks } from '@ohos/hvigor-ohos-plugin';

// Release signing stays out of the repository: INKSTEAD_HARMONY_SIGNING names a JSON file with the
// signing config DevEco Studio wrote (passwords encrypted with the `material` folder next to the
// keystore). INKSTEAD_HARMONY_VERSION_CODE sets the version code of a store upload. Both unset:
// the build uses build-profile.json5 as it is. See README.md, "Release".
const overrides: Record<string, object> = {};
const signingFile = process.env.INKSTEAD_HARMONY_SIGNING;
if (signingFile) {
  // The override takes only `type` and `material`; DevEco's config also carries a `name`.
  const config = JSON.parse(fs.readFileSync(signingFile, 'utf-8'));
  overrides.signingConfig = { type: config.type, material: config.material };
}
const versionCode = process.env.INKSTEAD_HARMONY_VERSION_CODE;
if (versionCode) {
  overrides.appOpt = { vendor: 'inkstead', versionCode: Number(versionCode) };
}

export default {
  system: appTasks,
  plugins: [],
  config: Object.keys(overrides).length > 0 ? { ohos: { overrides } } : {}
}
