// SPDX-License-Identifier: GPL-3.0-or-later

import { connection } from '@kit.NetworkKit';
import { UIContext } from '@kit.ArkUI';
import { CatalogFont, InkLibrary, KeptFont } from 'libinkstead_ohos.so';
import { CatalogFonts } from '../canvas/CatalogFonts';
import { downloadBlock, isMobileOnly } from './FontChoices';

// More fonts (UI-27): the library's font calls, guarded, because an installed core may not have them yet (the
// catalog came first, then per-font note counts, removing one font and the mobile data setting), and the
// connection the downloads go over.
//
// Privacy: the catalog and the font files come from Inkstead's own mirror, signed (the core checks them);
// picking a font sends nothing to a font service.

export class FontLibrary {
  private lib: InkLibrary | undefined;

  constructor(lib: InkLibrary | undefined) {
    this.lib = lib;
  }

  /** The core has the catalog. */
  hasCatalog(): boolean {
    const lib = this.lib;
    return lib !== undefined && lib.fontCatalog !== undefined;
  }

  /** The core's search: the families matching `query` in `group` (all when ''); empty without a catalog. */
  catalog(query: string = '', group: string = ''): CatalogFont[] {
    const lib = this.lib;
    try {
      if (lib !== undefined && lib.fontCatalog !== undefined) {
        return lib.fontCatalog(query, group);
      }
    } catch (e) {
      // No catalog yet: the list is empty.
    }
    return [];
  }

  /** "Fonts in this library". */
  kept(): KeptFont[] {
    const lib = this.lib;
    try {
      if (lib !== undefined && lib.keptFonts !== undefined) {
        return lib.keptFonts();
      }
    } catch (e) {
      // None kept.
    }
    return [];
  }

  /** Registers the kept families for this run, so names and text draw in them; returns the kept list. */
  register(ui: UIContext): KeptFont[] {
    const kept = this.kept();
    try {
      CatalogFonts.register(ui, kept);
    } catch (e) {
      // A family that can't be registered draws in the system font.
    }
    return kept;
  }

  /** "Download over mobile data", synced per library; off by default (and with a core that lacks it). */
  overMobileData(): boolean {
    const lib = this.lib;
    try {
      if (lib !== undefined && lib.fontsOverMobileData !== undefined) {
        return lib.fontsOverMobileData();
      }
    } catch (e) {
      // Off.
    }
    return false;
  }

  canSetOverMobileData(): boolean {
    const lib = this.lib;
    return lib !== undefined && lib.setFontsOverMobileData !== undefined;
  }

  /** Throws when the library can't keep it. */
  setOverMobileData(on: boolean): void {
    const lib = this.lib;
    if (lib !== undefined && lib.setFontsOverMobileData !== undefined) {
      lib.setFontsOverMobileData(on);
    }
  }

  canRemoveOne(): boolean {
    const lib = this.lib;
    return lib !== undefined && lib.removeFont !== undefined;
  }

  /** Removes one kept family ("Remove"); throws for a family a note uses. */
  remove(id: string): void {
    const lib = this.lib;
    if (lib !== undefined && lib.removeFont !== undefined) {
      lib.removeFont(id);
    }
  }

  /** Fetches the signed list from the mirror; the one kept on the device works offline. */
  async refresh(): Promise<void> {
    const lib = this.lib;
    if (lib === undefined || lib.refreshFontManifest === undefined) {
      return;
    }
    try {
      await lib.refreshFontManifest();
    } catch (e) {
      // The list kept on the device stays.
    }
  }

  /** Downloads a family once into the library (`.inkstead/fonts/`); resolves to its size. Throws on failure. */
  async download(id: string): Promise<number> {
    const lib = this.lib;
    if (lib === undefined || lib.downloadFont === undefined) {
      throw new Error('fonts');
    }
    return await lib.downloadFont(id);
  }
}

/** The connection now, as the catalog needs it. */
export class FontsNetwork {
  online: boolean = true;
  /** Mobile data, not Wi-Fi or a cable. */
  mobileOnly: boolean = false;

  static now(): FontsNetwork {
    const net = new FontsNetwork();
    try {
      if (!connection.hasDefaultNetSync()) {
        net.online = false;
        return net;
      }
      const caps = connection.getNetCapabilitiesSync(connection.getDefaultNetSync());
      const bearers = caps.bearerTypes;
      net.mobileOnly = isMobileOnly(bearers.indexOf(connection.NetBearType.BEARER_CELLULAR) >= 0,
        bearers.indexOf(connection.NetBearType.BEARER_WIFI) >= 0,
        bearers.indexOf(connection.NetBearType.BEARER_ETHERNET) >= 0);
    } catch (e) {
      // Unknown: let the download try; the core reports a failure.
    }
    return net;
  }

  /** '' when a font may download now, else 'offline' or 'wifi' (FontChoices.downloadBlock). */
  block(overMobileData: boolean): string {
    return downloadBlock(this.online, this.mobileOnly, overMobileData);
  }
}
