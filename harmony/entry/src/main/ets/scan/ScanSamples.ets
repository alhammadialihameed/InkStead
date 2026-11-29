// SPDX-License-Identifier: GPL-3.0-or-later

// Pictures the device tests scan instead of the camera, as Android's ScanSamples (flow 10, ohosTest ScanFlow): a folder
// of pictures named with `--pb scan.samples <folder>` (EntryAbility), in debug builds only. The next scan view takes
// them as if the system scanner had returned them, and opens on Review.

import BuildProfile from 'BuildProfile';
import { fileIo as fs } from '@kit.CoreFileKit';

export class ScanSamples {
  private static folder: string = '';

  /** Whether a test may feed pictures: debug builds only. */
  static readonly on: boolean = BuildProfile.DEBUG;

  static set(folder: string): void {
    if (ScanSamples.on) {
      ScanSamples.folder = folder;
    }
  }

  /** The waiting pictures' paths, in name order, once; [] when none wait. */
  static take(): string[] {
    const folder = ScanSamples.folder;
    ScanSamples.folder = '';
    if (!ScanSamples.on || folder.length === 0) {
      return [];
    }
    try {
      return fs.listFileSync(folder).sort().map((name: string) => `${folder}/${name}`);
    } catch (e) {
      return [];
    }
  }
}
