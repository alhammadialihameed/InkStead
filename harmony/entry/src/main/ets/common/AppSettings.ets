// SPDX-License-Identifier: GPL-3.0-or-later

import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { i18n } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SortField, SortOrder } from 'libinkstead_ohos.so';
import { jsonString } from '../core/SyncModel';
import { EINK_COLOR_MODE, PAPER_COLOR_MODE, withContrast } from '../design/Theme';
import { InkMotion } from '../design/Motion';
import { DisplayRemote, DisplaySettings } from './DisplaySettings';
import { AppKeys } from './Breakpoints';
import { PenPressure } from './PenPressure';
import {
  cleanTapTimeout, cleanTextScale, DEFAULT_TAP_TIMEOUT, DEFAULT_TEXT_SCALE, isStartupChoice, parseReminderTime,
  StartupChoice, syncedBool, TapAction
} from './SettingsChoices';
import { DeviceSettings } from './DeviceSettings';
import { CanvasPrefs } from '../canvas/CanvasPrefs';
import { EditorModeStore } from '../markdown/EditorMode';

/** AppStorage: highlight colors carry shapes (document/HighlightShapes.ets COLOR_BLIND_KEY, the same key). */
const COLOR_BLIND_STORAGE: string = 'inkstead.colorBlindMarks';

/** UI-07 `ui.theme`; Paper is the warm light theme (flow 8), as on the iPad. */
export type ThemeChoice = 'system' | 'light' | 'paper' | 'dark';
/** `ui.theme.darkPages`. */
export type DarkPagesChoice = 'paper' | 'tinted';
/** The in-app language override; 'system' follows the device. */
export type LanguageChoice = 'system' | 'en' | 'nl' | 'ar';
/** MD-01 views. */
export type NoteView = 'live' | 'source' | 'reading';

/**
 * View and sort of one folder (ORG-04). A folder without a view of its own is a grid, last edited
 * first (flow 1); a folder whose view was changed keeps what was stored for it.
 */
export class FolderView {
  grid: boolean = true;
  sort: SortOrder = { field: 'modified', ascending: false, foldersFirst: true };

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

/** Synced settings (SYN-10) as AppSettings sees them: JSON strings by key. */
export interface SettingsRemote extends DisplayRemote {
}

/** Keys in the synced settings document, shared with the iPad and Android apps. */
export class SyncedKeys {
  static readonly THEME: string = 'theme';
  static readonly LANGUAGE: string = 'language';
  static readonly DARK_PAGES: string = 'darkPages';
  static readonly NOTE_VIEW: string = 'editor.mode';
  /**
   * Flow 8, as on the iPad and Android: Open at startup ("lastNotebook", "library", "newNote"),
   * Resume where you left off and the finger taps (JSON true or false; false does nothing).
   */
  static readonly STARTUP: string = 'ui.startup';
  static readonly RESUME: string = 'ui.resumeLastNote';
  static readonly TWO_FINGER_TAP: string = 'gestures.twoFingerTap';
  static readonly THREE_FINGER_TAP: string = 'gestures.threeFingerTap';
  /** Flow 8, as on Android: text size in percent (`md.fontScale`), the tap timeout in ms
   * (`ui.gestures.tapTimeout`), Reduce motion and Show streak (JSON booleans, as on the iPad) and
   * the daily study reminder ("19:00" or "off"). */
  static readonly TEXT_SCALE: string = 'md.fontScale';
  static readonly TAP_TIMEOUT: string = 'ui.gestures.tapTimeout';
  static readonly REDUCE_MOTION: string = 'a11y.reduceMotion';
  /** Flow 8 (Apple's, 27 Nov): Reduce motion "Off" overrides the system. */
  static readonly REDUCE_MOTION_OFF: string = 'a11y.reduceMotionOff';
  static readonly SHOW_STREAK: string = 'study.showStreak';
  /** UI-20, JSON booleans as on the iPad and Android: say the tool, and "New content from …". */
  static readonly ANNOUNCE_TOOL: string = 'a11y.announceToolChanges';
  static readonly ANNOUNCE_REMOTE: string = 'a11y.announceRemoteChanges';
  static readonly STUDY_REMINDER: string = 'study.dailyReminder';
}

function isTheme(v: string): boolean {
  return v === 'system' || v === 'light' || v === 'paper' || v === 'dark';
}

function themeOf(v: string): string {
  return v;
}

function isLanguage(v: string): boolean {
  return v === 'system' || v === 'en' || v === 'nl' || v === 'ar';
}

function isDarkPages(v: string): boolean {
  return v === 'paper' || v === 'tinted';
}

function isNoteView(v: string): boolean {
  return v === 'live' || v === 'source' || v === 'reading';
}

/**
 * Settings kept on this device in app preferences, and, once the library syncs, in the synced
 * settings (SYN-10) as well. The local copy is the fallback: it is what the app starts with and
 * what it keeps when sync is off. Applies the theme and the language as they change and
 * publishes what screens need in AppStorage.
 */
export class AppSettings {
  private static remote: SettingsRemote | undefined = undefined;
  private static store: preferences.Preferences | undefined = undefined;
  private static appContext: common.ApplicationContext | undefined = undefined;
  private static themeChoice: ThemeChoice = 'system';
  private static darkPagesChoice: DarkPagesChoice = 'paper';
  private static languageChoice: LanguageChoice = 'system';
  private static noteView: NoteView = 'live';
  private static startupChoice: StartupChoice = 'lastNotebook';
  private static resumeOn: boolean = true;
  private static twoTap: TapAction = 'undo';
  private static threeTap: TapAction = 'redo';
  private static textScalePercent: number = DEFAULT_TEXT_SCALE;
  private static tapTimeoutMs: number = DEFAULT_TAP_TIMEOUT;
  private static reduceMotionOn: boolean = false;
  private static motionOffOn: boolean = false;
  /** 'system', 'on' or 'off': Settings › Accessibility › Increase contrast, this device only. */
  private static contrastChoice: string = 'system';
  /** Settings › Accessibility › Read recognized handwriting aloud (UI-20), this device only. */
  private static readHandwritingOn: boolean = true;
  /** Settings › Accessibility › Colors for color blindness (UI-22), this device only. */
  private static colorBlindOn: boolean = false;
  private static showStreakOn: boolean = true;
  private static announceToolOn: boolean = true;
  private static announceRemoteOn: boolean = true;
  /** "19:00", or '' for off. */
  private static reminderTime: string = '';
  /** The system's font size scale when the app started, for Text size on top of it. */
  private static systemFontScale: number = 1;

  /** Reads the settings and applies theme and language. Call before the first page loads. */
  static init(context: common.UIAbilityContext): void {
    AppSettings.appContext = context.getApplicationContext();
    try {
      const store = preferences.getPreferencesSync(context, { name: 'app' });
      AppSettings.store = store;
      const theme = store.getSync('ui.theme', 'system') as string;
      AppSettings.themeChoice = theme === 'light' || theme === 'paper' || theme === 'dark' ? theme as ThemeChoice : 'system';
      const pages = store.getSync('ui.theme.darkPages', 'paper') as string;
      AppSettings.darkPagesChoice = pages === 'tinted' ? 'tinted' : 'paper';
      const lang = store.getSync('ui.language', 'system') as string;
      AppSettings.languageChoice = lang === 'en' || lang === 'nl' || lang === 'ar' ? lang as LanguageChoice : 'system';
      const view = store.getSync('md.defaultView', 'live') as string;
      AppSettings.noteView = view === 'source' || view === 'reading' ? view as NoteView : 'live';
      const startup = store.getSync('general.openAtStartup', 'lastNotebook') as string;
      AppSettings.startupChoice = isStartupChoice(startup) ? startup as StartupChoice : 'lastNotebook';
      AppSettings.resumeOn = store.getSync('general.resume', true) as boolean;
      const two = store.getSync('gestures.twoFingerTap', 'undo') as string;
      AppSettings.twoTap = two === 'none' ? 'none' : 'undo';
      const three = store.getSync('gestures.threeFingerTap', 'redo') as string;
      AppSettings.threeTap = three === 'none' ? 'none' : 'redo';
      AppSettings.textScalePercent = cleanTextScale(store.getSync('ui.textScale', DEFAULT_TEXT_SCALE) as number);
      AppSettings.tapTimeoutMs = cleanTapTimeout(store.getSync('gestures.tapTimeout', DEFAULT_TAP_TIMEOUT) as number);
      AppSettings.reduceMotionOn = store.getSync('a11y.reduceMotion', false) as boolean;
      AppSettings.motionOffOn = store.getSync('a11y.reduceMotionOff', false) as boolean;
      AppSettings.contrastChoice = store.getSync('a11y.increaseContrast', 'system') as string;
      AppSettings.readHandwritingOn = store.getSync('a11y.readHandwriting', true) as boolean;
      AppSettings.colorBlindOn = store.getSync('a11y.colorBlindMarks', false) as boolean;
      AppStorage.setOrCreate<boolean>(COLOR_BLIND_STORAGE, AppSettings.colorBlindOn);
      AppSettings.showStreakOn = store.getSync('study.showStreak', true) as boolean;
      AppSettings.announceToolOn = store.getSync(SyncedKeys.ANNOUNCE_TOOL, true) as boolean;
      AppSettings.announceRemoteOn = store.getSync(SyncedKeys.ANNOUNCE_REMOTE, true) as boolean;
      AppSettings.reminderTime = parseReminderTime(store.getSync('study.dailyReminder', '') as string);
      AppSettings.systemFontScale = context.config.fontSizeScale ?? 1;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'app preferences unavailable: %{public}s', JSON.stringify(e));
    }
    AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, AppSettings.darkPagesChoice === 'tinted');
    // M9: e-ink mode has its own black and white theme over the choice.
    DisplaySettings.onEinkChanged = () => AppSettings.applyTheme();
    AppSettings.applyTheme();
    AppSettings.applyLanguage();
    AppSettings.applyMore();
  }

  /** Publishes the settings of this round of flow 8 to the screens and applies them. */
  private static applyMore(): void {
    InkMotion.reduce = AppSettings.reduceMotionOn;
    InkMotion.forceOn = !AppSettings.reduceMotionOn && AppSettings.motionOffOn;
    AppStorage.setOrCreate<boolean>('inkstead.showStreak', AppSettings.showStreakOn);
    AppStorage.setOrCreate<number>('inkstead.tapTimeout', AppSettings.tapTimeoutMs);
    AppSettings.applyTextScale();
  }

  // Text size (flow 8): the app's percent on top of the system's font size.

  static textScale(): number {
    return AppSettings.textScalePercent;
  }

  /** The font scale the app's text has: the system's size times Text size. */
  static fontScale(): number {
    return AppSettings.systemFontScale * AppSettings.textScalePercent / 100;
  }

  static setTextScale(percent: number): void {
    AppSettings.textScalePercent = cleanTextScale(percent);
    AppSettings.write('ui.textScale', AppSettings.textScalePercent);
    AppSettings.pushRaw(SyncedKeys.TEXT_SCALE, `${AppSettings.textScalePercent}`);
    AppSettings.applyTextScale();
  }

  private static applyTextScale(): void {
    const ctx = AppSettings.appContext;
    if (ctx === undefined) {
      return;
    }
    try {
      // ApplicationContext.setFontSizeScale: API 13 and later; on 12 the app keeps the system's size.
      ctx.setFontSizeScale(AppSettings.systemFontScale * AppSettings.textScalePercent / 100);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'setFontSizeScale failed: %{public}s', JSON.stringify(e));
    }
  }

  // Tap timeout (flow 8): how long a two- or three-finger tap may take.

  static tapTimeout(): number {
    return AppSettings.tapTimeoutMs;
  }

  static setTapTimeout(ms: number): void {
    AppSettings.tapTimeoutMs = cleanTapTimeout(ms);
    AppSettings.write('gestures.tapTimeout', AppSettings.tapTimeoutMs);
    AppSettings.pushRaw(SyncedKeys.TAP_TIMEOUT, `${AppSettings.tapTimeoutMs}`);
    AppStorage.setOrCreate<number>('inkstead.tapTimeout', AppSettings.tapTimeoutMs);
  }

  // Reduce motion (flow 8): on top of the system's animation setting.

  static reduceMotion(): boolean {
    return AppSettings.reduceMotionOn;
  }

  static setReduceMotion(on: boolean): void {
    AppSettings.setMotionChoice(on ? 'on' : 'system');
  }

  /**
   * Increase contrast (flow 8): 'system', 'on' or 'off'. HarmonyOS tells apps nothing of its high-contrast text, which
   * it draws itself, so System and Off keep the theme's own colors; On draws the high-contrast theme.
   */
  static contrast(): string {
    return AppSettings.contrastChoice;
  }

  static setContrast(choice: string): void {
    AppSettings.contrastChoice = choice === 'on' || choice === 'off' ? choice : 'system';
    AppSettings.write('a11y.increaseContrast', AppSettings.contrastChoice);
    AppSettings.applyTheme();
  }

  /** Whether the screen reader hears a page's recognized handwriting with the page (UI-20). */
  static readHandwriting(): boolean {
    return AppSettings.readHandwritingOn;
  }

  static setReadHandwriting(on: boolean): void {
    AppSettings.readHandwritingOn = on;
    AppSettings.write('a11y.readHandwriting', on);
  }

  /** Whether highlight colors also carry a shape (HighlightShapes). */
  static colorBlindMarks(): boolean {
    return AppSettings.colorBlindOn;
  }

  static setColorBlindMarks(on: boolean): void {
    AppSettings.colorBlindOn = on;
    AppSettings.write('a11y.colorBlindMarks', on);
    AppStorage.setOrCreate<boolean>(COLOR_BLIND_STORAGE, on);
  }

  static increaseContrast(): boolean {
    return AppSettings.contrastChoice === 'on';
  }

  /** 'system', 'on' or 'off' (flow 8): the choice from a11y.reduceMotion and a11y.reduceMotionOff. */
  static motionChoice(): string {
    return AppSettings.reduceMotionOn ? 'on' : AppSettings.motionOffOn ? 'off' : 'system';
  }

  static setMotionChoice(choice: string): void {
    const on = choice === 'on';
    const off = choice === 'off';
    AppSettings.reduceMotionOn = on;
    AppSettings.motionOffOn = off;
    AppSettings.write('a11y.reduceMotion', on);
    AppSettings.write('a11y.reduceMotionOff', off);
    AppSettings.pushRaw(SyncedKeys.REDUCE_MOTION, on ? 'true' : 'false');
    AppSettings.pushRaw(SyncedKeys.REDUCE_MOTION_OFF, off ? 'true' : 'false');
    InkMotion.reduce = on;
    InkMotion.forceOn = off;
  }

  // Screen reader (UI-20): saying the tool, and "New content from …".

  static announceToolChanges(): boolean {
    return AppSettings.announceToolOn;
  }

  static setAnnounceToolChanges(on: boolean): void {
    AppSettings.announceToolOn = on;
    AppSettings.write(SyncedKeys.ANNOUNCE_TOOL, on);
    AppSettings.pushRaw(SyncedKeys.ANNOUNCE_TOOL, on ? 'true' : 'false');
  }

  static announceRemoteChanges(): boolean {
    return AppSettings.announceRemoteOn;
  }

  static setAnnounceRemoteChanges(on: boolean): void {
    AppSettings.announceRemoteOn = on;
    AppSettings.write(SyncedKeys.ANNOUNCE_REMOTE, on);
    AppSettings.pushRaw(SyncedKeys.ANNOUNCE_REMOTE, on ? 'true' : 'false');
  }

  // Study (flow 8): Show streak and the daily reminder.

  static showStreak(): boolean {
    return AppSettings.showStreakOn;
  }

  static setShowStreak(on: boolean): void {
    AppSettings.showStreakOn = on;
    AppSettings.write('study.showStreak', on);
    AppSettings.pushRaw(SyncedKeys.SHOW_STREAK, on ? 'true' : 'false');
    AppStorage.setOrCreate<boolean>('inkstead.showStreak', on);
  }

  /** "19:00", or '' for off. */
  static studyReminder(): string {
    return AppSettings.reminderTime;
  }

  /** Stores the time; StudyReminder publishes or cancels the system's reminder. */
  static setStudyReminder(time: string): void {
    AppSettings.reminderTime = parseReminderTime(time);
    AppSettings.write('study.dailyReminder', AppSettings.reminderTime);
    AppSettings.push(SyncedKeys.STUDY_REMINDER, AppSettings.reminderTime.length > 0 ? AppSettings.reminderTime : 'off');
    AppStorage.setOrCreate<string>('inkstead.studyReminder', AppSettings.reminderTime);
  }

  // Theme

  static theme(): ThemeChoice {
    return AppSettings.themeChoice;
  }

  static setTheme(choice: ThemeChoice): void {
    AppSettings.themeChoice = choice;
    AppSettings.write('ui.theme', choice);
    AppSettings.push(SyncedKeys.THEME, choice);
    AppSettings.applyTheme();
  }

  /** The color mode the app shows: the forced one, or the system's. */
  static effectiveColorMode(systemMode: number): number {
    return withContrast(AppSettings.themeColorMode(systemMode), AppSettings.increaseContrast());
  }

  private static themeColorMode(systemMode: number): number {
    if (DisplaySettings.eink()) {
      return EINK_COLOR_MODE;
    }
    switch (AppSettings.themeChoice) {
      case 'light':
        return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      case 'paper':
        return PAPER_COLOR_MODE;
      case 'dark':
        return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      default:
        return systemMode;
    }
  }

  private static applyTheme(): void {
    const ctx = AppSettings.appContext;
    let mode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (AppSettings.themeChoice === 'light' || AppSettings.themeChoice === 'paper' || DisplaySettings.eink()) {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else if (AppSettings.themeChoice === 'dark') {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    try {
      ctx?.setColorMode(mode);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'setColorMode failed: %{public}s', JSON.stringify(e));
    }
    const contrast = AppSettings.increaseContrast();
    if (DisplaySettings.eink()) {
      AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, EINK_COLOR_MODE);
    } else if (AppSettings.themeChoice === 'paper') {
      AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, withContrast(PAPER_COLOR_MODE, contrast));
    } else if (mode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, withContrast(mode, contrast));
    } else {
      const system = AppStorage.get<number>(AppKeys.SYSTEM_COLOR_MODE);
      if (system !== undefined) {
        AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, withContrast(system, contrast));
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
    AppSettings.push(SyncedKeys.DARK_PAGES, choice);
    AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, choice === 'tinted');
  }

  // Language (UI-08)

  static language(): LanguageChoice {
    return AppSettings.languageChoice;
  }

  static setLanguage(choice: LanguageChoice): void {
    AppSettings.languageChoice = choice;
    AppSettings.write('ui.language', choice);
    AppSettings.push(SyncedKeys.LANGUAGE, choice);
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
    AppSettings.push(SyncedKeys.NOTE_VIEW, view);
  }

  /** The view last used for a note, else the default (MD-01). */
  static viewFor(path: string): NoteView {
    const v = AppSettings.read(`md.view.${path}`, '');
    return v === 'live' || v === 'source' || v === 'reading' ? v as NoteView : AppSettings.noteView;
  }

  static setViewFor(path: string, view: NoteView): void {
    AppSettings.write(`md.view.${path}`, view);
  }

  /** Simple or Advanced in the Markdown editor, per note and for this device (#184). */
  static editorModes(): EditorModeStore {
    return new EditorModeStore((key: string): string => AppSettings.read(key, ''), (key: string, value: string) => {
      if (value.length === 0) {
        AppSettings.remove(key);
      } else {
        AppSettings.write(key, value);
      }
    });
  }

  // Open at startup and Resume where you left off (flow 8); both follow you.

  static startup(): StartupChoice {
    return AppSettings.startupChoice;
  }

  static setStartup(choice: StartupChoice): void {
    AppSettings.startupChoice = choice;
    AppSettings.write('general.openAtStartup', choice);
    AppSettings.push(SyncedKeys.STARTUP, choice);
  }

  static resume(): boolean {
    return AppSettings.resumeOn;
  }

  static setResume(on: boolean): void {
    AppSettings.resumeOn = on;
    AppSettings.write('general.resume', on);
    AppSettings.pushRaw(SyncedKeys.RESUME, on ? 'true' : 'false');
  }

  // Two- and three-finger taps on the page (flow 8); both follow you.

  static twoFingerTap(): TapAction {
    return AppSettings.twoTap;
  }

  static setTwoFingerTap(action: TapAction): void {
    AppSettings.twoTap = action;
    AppSettings.write('gestures.twoFingerTap', action);
    AppSettings.pushRaw(SyncedKeys.TWO_FINGER_TAP, action === 'none' ? 'false' : 'true');
  }

  static threeFingerTap(): TapAction {
    return AppSettings.threeTap;
  }

  static setThreeFingerTap(action: TapAction): void {
    AppSettings.threeTap = action;
    AppSettings.write('gestures.threeFingerTap', action);
    AppSettings.pushRaw(SyncedKeys.THREE_FINGER_TAP, action === 'none' ? 'false' : 'true');
  }

  /**
   * "Restore <group> defaults" (flow 8): puts the settings of one group that the app keeps back
   * to their defaults. False for a group without such settings.
   */
  static restoreDefaults(group: string): boolean {
    switch (group) {
      case 'general':
        AppSettings.setStartup('lastNotebook');
        AppSettings.setResume(true);
        DeviceSettings.tips.setOn(true);
        return true;
      case 'appearance':
        AppSettings.setTheme('system');
        AppSettings.setDarkPages('paper');
        AppSettings.setTextScale(DEFAULT_TEXT_SCALE);
        DisplaySettings.setEyeComfort(DisplaySettings.parseComfort(''), AppSettings.remote);
        if (DisplaySettings.eink()) {
          DisplaySettings.setEink(false);
        }
        return true;
      case 'pen':
        DeviceSettings.setFingerDrawing('auto');
        DeviceSettings.setWritingHand('');
        PenPressure.set('default');
        CanvasPrefs.clear();
        return true;
      case 'gestures':
        AppSettings.setTwoFingerTap('undo');
        AppSettings.setThreeFingerTap('redo');
        AppSettings.setTapTimeout(DEFAULT_TAP_TIMEOUT);
        return true;
      case 'toolbar':
        DisplaySettings.resetToolbar();
        return true;
      case 'sync':
        DeviceSettings.setSyncStopAlert(true);
        return true;
      case 'accessibility':
        AppSettings.setReduceMotion(false);
        AppSettings.setAnnounceToolChanges(true);
        AppSettings.setAnnounceRemoteChanges(true);
        return true;
      default:
        return false;
    }
  }

  // Folder views (ORG-04): remembered per folder path in app-local settings for now.

  static folderView(path: string): FolderView {
    const v = AppSettings.read(`folders.${path}.view`, '');
    return v.length > 0 ? FolderView.decode(v) : new FolderView();
  }

  static setFolderView(path: string, view: FolderView): void {
    AppSettings.write(`folders.${path}.view`, view.encode());
  }

  // Synced settings

  /** Set by SyncCenter when the library syncs; undefined keeps everything local. */
  static setRemote(remote: SettingsRemote | undefined): void {
    AppSettings.remote = remote;
  }

  /**
   * Takes over the synced values that differ from the local ones and applies them. Unknown or
   * malformed values are ignored, so a newer app on another device cannot break this one.
   */
  static applyRemote(): void {
    const theme = themeOf(AppSettings.remoteValue(SyncedKeys.THEME));
    if (isTheme(theme) && theme !== AppSettings.themeChoice) {
      AppSettings.themeChoice = theme as ThemeChoice;
      AppSettings.write('ui.theme', theme);
      AppSettings.applyTheme();
    }
    const pages = AppSettings.remoteValue(SyncedKeys.DARK_PAGES);
    if (isDarkPages(pages) && pages !== AppSettings.darkPagesChoice) {
      AppSettings.darkPagesChoice = pages as DarkPagesChoice;
      AppSettings.write('ui.theme.darkPages', pages);
      AppStorage.setOrCreate<boolean>(AppKeys.TINTED_PAGES, pages === 'tinted');
    }
    const view = AppSettings.remoteValue(SyncedKeys.NOTE_VIEW);
    if (isNoteView(view) && view !== AppSettings.noteView) {
      AppSettings.noteView = view as NoteView;
      AppSettings.write('md.defaultView', view);
    }
    const lang = AppSettings.remoteValue(SyncedKeys.LANGUAGE);
    if (isLanguage(lang) && lang !== AppSettings.languageChoice) {
      AppSettings.languageChoice = lang as LanguageChoice;
      AppSettings.write('ui.language', lang);
      AppSettings.applyLanguage();
      AppStorage.setOrCreate<number>(AppKeys.LANGUAGE_EPOCH, (AppStorage.get<number>(AppKeys.LANGUAGE_EPOCH) ?? 0) + 1);
    }
    const startup = AppSettings.remoteValue(SyncedKeys.STARTUP);
    if (isStartupChoice(startup) && startup !== AppSettings.startupChoice) {
      AppSettings.startupChoice = startup as StartupChoice;
      AppSettings.write('general.openAtStartup', startup);
    }
    const resume = syncedBool(AppSettings.remoteRaw(SyncedKeys.RESUME));
    if (resume !== undefined && resume !== AppSettings.resumeOn) {
      AppSettings.resumeOn = resume;
      AppSettings.write('general.resume', resume);
    }
    const two = syncedBool(AppSettings.remoteRaw(SyncedKeys.TWO_FINGER_TAP));
    if (two !== undefined) {
      AppSettings.twoTap = two ? 'undo' : 'none';
      AppSettings.write('gestures.twoFingerTap', AppSettings.twoTap);
    }
    const three = syncedBool(AppSettings.remoteRaw(SyncedKeys.THREE_FINGER_TAP));
    if (three !== undefined) {
      AppSettings.threeTap = three ? 'redo' : 'none';
      AppSettings.write('gestures.threeFingerTap', AppSettings.threeTap);
    }
    AppSettings.applyRemoteMore();
    if (AppSettings.remote !== undefined) {
      DisplaySettings.applyRemote(AppSettings.remote);
    }
  }

  /** The synced settings of this round of flow 8; malformed values are ignored. */
  private static applyRemoteMore(): void {
    const scale = AppSettings.remoteRaw(SyncedKeys.TEXT_SCALE).trim();
    if (scale.length > 0 && !Number.isNaN(Number(scale))) {
      AppSettings.textScalePercent = cleanTextScale(Number(scale));
      AppSettings.write('ui.textScale', AppSettings.textScalePercent);
    }
    const tap = AppSettings.remoteRaw(SyncedKeys.TAP_TIMEOUT).trim();
    if (tap.length > 0 && !Number.isNaN(Number(tap))) {
      AppSettings.tapTimeoutMs = cleanTapTimeout(Number(tap));
      AppSettings.write('gestures.tapTimeout', AppSettings.tapTimeoutMs);
    }
    const motion = syncedBool(AppSettings.remoteRaw(SyncedKeys.REDUCE_MOTION));
    if (motion !== undefined) {
      AppSettings.reduceMotionOn = motion;
      AppSettings.write('a11y.reduceMotion', motion);
    }
    const motionOff = syncedBool(AppSettings.remoteRaw(SyncedKeys.REDUCE_MOTION_OFF));
    if (motionOff !== undefined) {
      AppSettings.motionOffOn = motionOff;
      AppSettings.write('a11y.reduceMotionOff', motionOff);
    }
    const streak = syncedBool(AppSettings.remoteRaw(SyncedKeys.SHOW_STREAK));
    if (streak !== undefined) {
      AppSettings.showStreakOn = streak;
      AppSettings.write('study.showStreak', streak);
    }
    const tool = syncedBool(AppSettings.remoteRaw(SyncedKeys.ANNOUNCE_TOOL));
    if (tool !== undefined) {
      AppSettings.announceToolOn = tool;
      AppSettings.write(SyncedKeys.ANNOUNCE_TOOL, tool);
    }
    const remote = syncedBool(AppSettings.remoteRaw(SyncedKeys.ANNOUNCE_REMOTE));
    if (remote !== undefined) {
      AppSettings.announceRemoteOn = remote;
      AppSettings.write(SyncedKeys.ANNOUNCE_REMOTE, remote);
    }
    const reminder = AppSettings.remoteValue(SyncedKeys.STUDY_REMINDER);
    if (reminder.length > 0) {
      AppSettings.reminderTime = parseReminderTime(reminder);
      AppSettings.write('study.dailyReminder', AppSettings.reminderTime);
      AppStorage.setOrCreate<string>('inkstead.studyReminder', AppSettings.reminderTime);
    }
    AppSettings.applyMore();
  }

  /** The synced settings while the library syncs, for eye comfort (M9). */
  static syncedRemote(): SettingsRemote | undefined {
    return AppSettings.remote;
  }

  /** Writes every local value to the synced settings that has none there yet (first device). */
  static pushAll(): void {
    AppSettings.pushIfMissing(SyncedKeys.THEME, AppSettings.themeChoice);
    AppSettings.pushIfMissing(SyncedKeys.DARK_PAGES, AppSettings.darkPagesChoice);
    AppSettings.pushIfMissing(SyncedKeys.NOTE_VIEW, AppSettings.noteView);
    AppSettings.pushIfMissing(SyncedKeys.LANGUAGE, AppSettings.languageChoice);
    AppSettings.pushIfMissing(SyncedKeys.STARTUP, AppSettings.startupChoice);
    if (AppSettings.remote !== undefined) {
      if (AppSettings.remoteRaw(SyncedKeys.RESUME).length === 0) {
        AppSettings.pushRaw(SyncedKeys.RESUME, AppSettings.resumeOn ? 'true' : 'false');
      }
      if (AppSettings.remoteRaw(SyncedKeys.TWO_FINGER_TAP).length === 0) {
        AppSettings.pushRaw(SyncedKeys.TWO_FINGER_TAP, AppSettings.twoTap === 'none' ? 'false' : 'true');
      }
      if (AppSettings.remoteRaw(SyncedKeys.THREE_FINGER_TAP).length === 0) {
        AppSettings.pushRaw(SyncedKeys.THREE_FINGER_TAP, AppSettings.threeTap === 'none' ? 'false' : 'true');
      }
      if (AppSettings.remoteRaw(SyncedKeys.TEXT_SCALE).length === 0) {
        AppSettings.pushRaw(SyncedKeys.TEXT_SCALE, `${AppSettings.textScalePercent}`);
      }
      if (AppSettings.remoteRaw(SyncedKeys.TAP_TIMEOUT).length === 0) {
        AppSettings.pushRaw(SyncedKeys.TAP_TIMEOUT, `${AppSettings.tapTimeoutMs}`);
      }
      if (AppSettings.remoteRaw(SyncedKeys.REDUCE_MOTION).length === 0) {
        AppSettings.pushRaw(SyncedKeys.REDUCE_MOTION, AppSettings.reduceMotionOn ? 'true' : 'false');
      }
      if (AppSettings.remoteRaw(SyncedKeys.REDUCE_MOTION_OFF).length === 0) {
        AppSettings.pushRaw(SyncedKeys.REDUCE_MOTION_OFF, AppSettings.motionOffOn ? 'true' : 'false');
      }
      if (AppSettings.remoteRaw(SyncedKeys.SHOW_STREAK).length === 0) {
        AppSettings.pushRaw(SyncedKeys.SHOW_STREAK, AppSettings.showStreakOn ? 'true' : 'false');
      }
      if (AppSettings.remoteRaw(SyncedKeys.ANNOUNCE_TOOL).length === 0) {
        AppSettings.pushRaw(SyncedKeys.ANNOUNCE_TOOL, AppSettings.announceToolOn ? 'true' : 'false');
      }
      if (AppSettings.remoteRaw(SyncedKeys.ANNOUNCE_REMOTE).length === 0) {
        AppSettings.pushRaw(SyncedKeys.ANNOUNCE_REMOTE, AppSettings.announceRemoteOn ? 'true' : 'false');
      }
      AppSettings.pushIfMissing(SyncedKeys.STUDY_REMINDER, AppSettings.reminderTime.length > 0 ? AppSettings.reminderTime : 'off');
    }
    if (AppSettings.remote !== undefined) {
      DisplaySettings.applyRemote(AppSettings.remote);
    }
  }

  private static remoteValue(key: string): string {
    const remote = AppSettings.remote;
    if (remote === undefined) {
      return '';
    }
    try {
      return jsonString(remote.get(key));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'synced setting %{public}s unreadable: %{public}s', key, JSON.stringify(e));
      return '';
    }
  }

  /** The synced JSON as it is, '' when unset; for values that are not strings. */
  private static remoteRaw(key: string): string {
    const remote = AppSettings.remote;
    if (remote === undefined) {
      return '';
    }
    try {
      return remote.get(key) ?? '';
    } catch (e) {
      return '';
    }
  }

  /** Writes `json` as it is (a JSON boolean or number). */
  private static pushRaw(key: string, json: string): void {
    const remote = AppSettings.remote;
    if (remote === undefined) {
      return;
    }
    try {
      remote.set(key, json);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'synced setting %{public}s not written: %{public}s', key, JSON.stringify(e));
    }
  }

  private static push(key: string, value: string): void {
    const remote = AppSettings.remote;
    if (remote === undefined) {
      return;
    }
    try {
      remote.set(key, JSON.stringify(value));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'synced setting %{public}s not written: %{public}s', key, JSON.stringify(e));
    }
  }

  private static pushIfMissing(key: string, value: string): void {
    if (AppSettings.remote !== undefined && AppSettings.remoteValue(key).length === 0) {
      AppSettings.push(key, value);
    }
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

  private static remove(key: string): void {
    const store = AppSettings.store;
    if (store === undefined) {
      return;
    }
    try {
      store.deleteSync(key);
      store.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'preferences delete failed: %{public}s', JSON.stringify(e));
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
