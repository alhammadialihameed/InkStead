// SPDX-License-Identifier: GPL-3.0-or-later

// Counts, in debug builds only, how often parts of the editor take in what a page change could
// rebuild: the page list given to the page strip and the overview. The device tests
// (entry/src/ohosTest, PageChangeBuilds) read the counts from an invisible text in the editor,
// `editorBuilds`, and check that turning a page leaves them alone.

import BuildProfile from 'BuildProfile';

export const EDITOR_BUILDS_KEY = 'inkstead.debug.editorBuilds';

export class EditorBuilds {
  /** Only debug builds count. */
  static readonly on: boolean = BuildProfile.DEBUG;
  private static counts: Map<string, number> = new Map<string, number>();

  static count(what: string): void {
    if (!EditorBuilds.on) {
      return;
    }
    EditorBuilds.counts.set(what, (EditorBuilds.counts.get(what) ?? 0) + 1);
    const parts: string[] = [];
    EditorBuilds.counts.forEach((n: number, k: string) => {
      parts.push(`${k}=${n}`);
    });
    AppStorage.setOrCreate<string>(EDITOR_BUILDS_KEY, parts.sort().join(';'));
  }
}
