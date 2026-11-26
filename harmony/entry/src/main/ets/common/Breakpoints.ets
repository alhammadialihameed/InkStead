// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * Width breakpoints, the same bounds as Android's window size classes. The ability writes
 * the current one to AppStorage under AppKeys.BREAKPOINT.
 */
export class Breakpoints {
  static readonly SM: string = 'sm';
  static readonly MD: string = 'md';
  static readonly LG: string = 'lg';

  static fromWidth(widthVp: number): string {
    if (widthVp >= 840) {
      return Breakpoints.LG;
    }
    if (widthVp >= 600) {
      return Breakpoints.MD;
    }
    return Breakpoints.SM;
  }

  /** The permanent sidebar needs the full tablet width; narrower windows get tabs. */
  static usesSidebar(breakpoint: string): boolean {
    return breakpoint === Breakpoints.LG;
  }

  /** A phone (M9, design/phone.md): one pane, panels as sheets, the floating tray. */
  static isPhone(breakpoint: string): boolean {
    return breakpoint === Breakpoints.SM;
  }

  /** How many tools a phone's tray shows; the tools button (More tools) is always there. */
  static readonly PHONE_TRAY_TOOLS: number = 7;

  /** Where the toolbar goes: a phone has no room beside the page, so it floats. */
  static toolbarPosition(breakpoint: string, chosen: string): string {
    return Breakpoints.isPhone(breakpoint) ? 'floating' : chosen;
  }

  /** The tray's tools from this device's toolbar, without "more"; a phone keeps the first seven. */
  static trayTools(tools: string[], compact: boolean): string[] {
    const own = tools.filter((t: string) => t !== 'more');
    return compact ? own.slice(0, Breakpoints.PHONE_TRAY_TOOLS) : own;
  }

  /** Columns of the library grid. */
  static gridColumns(breakpoint: string): number {
    if (breakpoint === Breakpoints.LG) {
      return 4;
    }
    return breakpoint === Breakpoints.MD ? 3 : 2;
  }
}

/** AppStorage keys. Decorators need literals, so @StorageProp repeats these strings. */
export class AppKeys {
  static readonly BREAKPOINT: string = 'inkstead.breakpoint';
  /** The creases that split the window, as FoldState JSON (docs/design-system/folds.md). */
  static readonly FOLDS: string = 'inkstead.folds';
  static readonly COLOR_MODE: string = 'inkstead.colorMode';
  /** Time the app last went to the background; the editor saves when it changes. */
  static readonly BACKGROUND_AT: string = 'inkstead.backgroundAt';
  /** Time the app last came to the foreground; the library reindexes when it changes. */
  static readonly FOREGROUND_AT: string = 'inkstead.foregroundAt';
  /** The device's own color mode, kept so "System" can be restored after Light or Dark. */
  static readonly SYSTEM_COLOR_MODE: string = 'inkstead.systemColorMode';
  /** True when pages turn dark gray in the dark theme (PAG-23 "Tinted"). */
  static readonly TINTED_PAGES: string = 'inkstead.tintedPages';
  /** True when the app language is written right to left. */
  static readonly RTL: string = 'inkstead.rtl';
  /** Bumped when the app language changes, so the page rebuilds with the new strings. */
  static readonly LANGUAGE_EPOCH: string = 'inkstead.languageEpoch';
  /** Bumped after any change to the library tree, so every list reloads. */
  static readonly LIBRARY_VERSION: string = 'inkstead.libraryVersion';
}

/** Tells every list that the library changed. */
export function bumpLibrary(): void {
  AppStorage.setOrCreate<number>(AppKeys.LIBRARY_VERSION, (AppStorage.get<number>(AppKeys.LIBRARY_VERSION) ?? 0) + 1);
}
