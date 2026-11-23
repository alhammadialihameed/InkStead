// SPDX-License-Identifier: GPL-3.0-or-later

// More fonts (UI-27): the library's kept fonts, registered for this app run. Text boxes, sticky notes and
// Markdown notes name a kept font by its catalog id in their `font` style; the id is registered as the
// family name, so the renderer can use it as it is.

import { UIContext } from '@kit.ArkUI';
import { KeptFont, KeptFontFile } from 'libinkstead_ohos.so';

export class CatalogFonts {
  private static registered: Set<string> = new Set();

  /** The file to register for a family: its regular style, else its first. */
  static fileOf(family: KeptFont): string {
    const regular = family.files.find((f: KeptFontFile) => f.style === 'regular');
    return (regular ?? family.files[0]).path;
  }

  /** Registers every kept family once; returns the ids registered now. */
  static register(ui: UIContext, kept: KeptFont[]): string[] {
    const added: string[] = [];
    const font = ui.getFont();
    for (const family of kept) {
      if (family.files.length === 0 || CatalogFonts.registered.has(family.id)) {
        continue;
      }
      font.registerFont({ familyName: family.id, familySrc: 'file://' + CatalogFonts.fileOf(family) });
      CatalogFonts.registered.add(family.id);
      added.push(family.id);
    }
    return added;
  }

  static isRegistered(id: string): boolean {
    return CatalogFonts.registered.has(id);
  }

  /** For tests: forget what was registered. */
  static reset(): void {
    CatalogFonts.registered.clear();
  }
}
