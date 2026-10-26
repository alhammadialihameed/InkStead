// SPDX-License-Identifier: GPL-3.0-or-later

import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { i18n } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SortField, SortOrder } from 'libinkstead_ohos.so';
import { AppKeys } from './Breakpoints';

/** UI-07 `ui.theme`, without Paper until M9. */
export type ThemeChoice = 'system' | 'light' | 'dark';
/** `ui.theme.darkPages`. */
export type DarkPagesChoice = 'paper' | 'tinted';
/** The in-app language override; 'system' follows the device. */
export type LanguageChoice = 'system' | 'en' | 'nl' | 'ar';
/** MD-01 views. */
export type NoteView = 'live' | 'source' | 'reading';

/** View and sort of one folder (ORG-04). */
export class FolderView {
  grid: boolean = true;
  sort: SortOrder = { field: 'name', ascending: true, foldersFirst: true };

  static decode(value: string): FolderView {
    const view = new FolderView();
    const parts = value.split('|');
    if (parts.length === 4) {
      view.grid = parts[0] === 'grid';
      const field = parts[1];
      if (field === 'name' || field === 'modified' || field === 'created' || field === 'size' || field === 'kind') {
        view.sort = { field: field as SortField, ascending: parts[2] === '1', foldersFirst: parts[3] === '1' };
      }
    }
    return view;
  }

  encode(): string {
    return `${this.grid ? 'grid' : 'list'}|${this.sort.field}|${this.sort.ascending ? 1 : 0}|` +
      `${this.sort.foldersFirst ? 1 : 0}`;
  }
}

/**
 * Settings kept on this device in app preferences (UI rules: local app storage until the synced
 * settings document arrives with M2b). Applies the theme and the language as they change and
 * publishes what screens need in AppStorage.
 */
export class AppSettings {
  private static store: preferences.Preferences | undefined = undefined;
  private static appContext: common.ApplicationContext | undefined = undefined;
  private static themeChoice: ThemeChoice = 'system';
  private static darkPagesChoice: DarkPagesChoice = 'paper';
  private static languageChoice: LanguageChoice = 'system';
  private static noteView: NoteView = 'live';

  /** Reads the settings and applies theme and language. Call before the first page loads. */
  static init(context: common.UIAbilityContext): void {
    AppSettings.appContext = context.getApplicationContext();
    try {
      const store = preferences.getPreferencesSync(context, { name: 'app' });
      AppSettings.store = store;
      const theme = store.getSync('ui.theme', 'system') as string;
      AppSettings.themeChoice = theme === 'light' || theme === 'dark' ? theme as ThemeChoice : 'system';
      const pages = store.getSync('ui.theme.darkPages', 'paper') as string;
      AppSettings.darkPagesChoice = pages === 'tinted' ? 'tinted' : 'paper';
      const lang = store.getSync('ui.language', 'system') as string;
      AppSettings.languageChoice = lang === 'en' || lang === 'nl' || lang === 'ar' ? lang as LanguageChoice : 'system';
      const view = store.getSync('md.defaultView', 'live') as string;
      AppSettings.noteView = view === 'source' || view === 'reading' ? view as NoteView : 'live';
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app preferences unavailable: %{public}s', JSON.stringify(e));
    }
    AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, AppSettings.darkPagesChoice === 'tinted');
    AppSettings.applyTheme();
    AppSettings.applyLanguage();
  }

  // Theme

  static theme(): ThemeChoice {
    return AppSettings.themeChoice;
  }

  static setTheme(choice: ThemeChoice): void {
    AppSettings.themeChoice = choice;
    AppSettings.write('ui.theme', choice);
    AppSettings.applyTheme();
  }

  /** The color mode the app shows: the forced one, or the system's. */
  static effectiveColorMode(systemMode: number): number {
    switch (AppSettings.themeChoice) {
      case 'light':
        return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      case 'dark':
        return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      default:
        return systemMode;
    }
  }

  private static applyTheme(): void {
    const ctx = AppSettings.appContext;
    let mode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (AppSettings.themeChoice === 'light') {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (AppSettings.themeChoice === 'dark') {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      ctx?.setColorMode(mode);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'setColorMode failed: %{public}s', JSON.stringify(e));
    }
    if (mode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, mode);
    } else {
      const system = AppStorage.get<number>(AppKeys.SYSTEM_COLOR_MODE);
      if (system !== undefined) {
        AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, system);
      }
    }
  }

  // Pages in dark theme (PAG-23)

  static darkPages(): DarkPagesChoice {
    return AppSettings.darkPagesChoice;
  }

  static setDarkPages(choice: DarkPagesChoice): void {
    AppSettings.darkPagesChoice = choice;
    AppSettings.write('ui.theme.darkPages', choice);
    AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, choice === 'tinted');
  }

  // Language (UI-08)

  static language(): LanguageChoice {
    return AppSettings.languageChoice;
  }

  static setLanguage(choice: LanguageChoice): void {
    AppSettings.languageChoice = choice;
    AppSettings.write('ui.language', choice);
    AppSettings.applyLanguage();
    // Index rebuilds its tree when this changes, so every $r() string is looked up again.
    AppStorage.setOrCreate<number>(AppKeys.LANGUAGE_EPOCH, (AppStorage.get<number>(AppKeys.LANGUAGE_EPOCH) ?? 0) + 1);
  }

  /** The language tag the app shows, for example "ar" or "nl-NL". */
  static languageTag(): string {
    if (AppSettings.languageChoice !== 'system') {
      return AppSettings.languageChoice;
    }
    try {
      return i18n.System.getSystemLanguage();
    } catch (e) {
      return 'en';
    }
  }

  /** Locale for dates and numbers: the system locale unless the app language is overridden. */
  static localeTag(): string {
    if (AppSettings.languageChoice !== 'system') {
      return AppSettings.languageChoice;
    }
    try {
      return i18n.System.getSystemLocale();
    } catch (e) {
      return 'en';
    }
  }

  static isRtl(): boolean {
    try {
      return i18n.isRTL(AppSettings.languageTag());
    } catch (e) {
      return AppSettings.languageTag().startsWith('ar');
    }
  }

  private static applyLanguage(): void {
    let tag = AppSettings.languageChoice as string;
    if (AppSettings.languageChoice === 'system') {
      try {
        tag = i18n.System.getSystemLanguage();
      } catch (e) {
        tag = 'en';
      }
    }
    try {
      i18n.System.setAppPreferredLanguage(tag);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'setAppPreferredLanguage failed: %{public}s', JSON.stringify(e));
    }
    AppStorage.setOrCreate<boolean>(AppKeys.RTL, AppSettings.isRtl());
  }

  // Markdown

  static defaultNoteView(): NoteView {
    return AppSettings.noteView;
  }

  static setDefaultNoteView(view: NoteView): void {
    AppSettings.noteView = view;
    AppSettings.write('md.defaultView', view);
  }

  /** The view last used for a note, else the default (MD-01). */
  static viewFor(path: string): NoteView {
    const v = AppSettings.read(`md.view.${path}`, '');
    return v === 'live' || v === 'source' || v === 'reading' ? v as NoteView : AppSettings.noteView;
  }

  static setViewFor(path: string, view: NoteView): void {
    AppSettings.write(`md.view.${path}`, view);
  }

  // Folder views (ORG-04): remembered per folder path in app-local settings for now.

  static folderView(path: string): FolderView {
    const v = AppSettings.read(`folders.${path}.view`, '');
    return v.length > 0 ? FolderView.decode(v) : new FolderView();
  }

  static setFolderView(path: string, view: FolderView): void {
    AppSettings.write(`folders.${path}.view`, view.encode());
  }

  private static read(key: string, fallback: string): string {
    const store = AppSettings.store;
    if (store === undefined) {
      return fallback;
    }
    try {
      return store.getSync(key, fallback) as string;
    } catch (e) {
      return fallback;
    }
  }

  private static write(key: string, value: preferences.ValueType): void {
    const store = AppSettings.store;
    if (store === undefined) {
      return;
    }
    try {
      store.putSync(key, value);
      store.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'preferences write failed: %{public}s', JSON.stringify(e));
    }
  }
}
