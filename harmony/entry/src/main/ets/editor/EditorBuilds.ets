// SPDX-License-Identifier: GPL-3.0-or-later

// Counts, in debug builds only, how often parts of the editor take in what a page change could
// rebuild: the page list given to the page strip and the overview. The device tests
// (entry/src/ohosTest, PageChangeBuilds) read the counts from an invisible text in the editor,
// `editorBuilds`, and check that turning a page leaves them alone. The text also carries the open
// page's stroke count, for the flow 2 walk (EditorFlow).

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
    EditorBuilds.publish();
  }

  /** A value rather than a count: the open page's strokes (`pageStrokes`), which the flow 2 walk reads when the notebook opens again. */
  static set(what: string, value: number): void {
    if (!EditorBuilds.on || EditorBuilds.counts.get(what) === value) {
      return;
    }
    EditorBuilds.counts.set(what, value);
    EditorBuilds.publish();
  }

  private static publish(): void {
    const parts: string[] = [];
    EditorBuilds.counts.forEach((n: number, k: string) => {
      parts.push(`${k}=${n}`);
    });
    AppStorage.setOrCreate<string>(EDITOR_BUILDS_KEY, parts.sort().join(';'));
  }
}
