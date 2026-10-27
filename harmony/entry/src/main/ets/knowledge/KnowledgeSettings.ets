// SPDX-License-Identifier: GPL-3.0-or-later

import { InkLibrary } from 'libinkstead_ohos.so';

// The M6 settings in the synced settings document (SYN-10). Values are JSON; the keys are shared
// with the iPad and Android apps and read by the core (templates.*, daily.*, tasks.*, todo.*,
// calendar.*, slides.*, quickCapture.*, markdown.*). Pure code over the library interface.

export class KnowledgeKeys {
  static readonly TEMPLATES_FOLDER: string = 'templates.folder';
  static readonly TEMPLATES_DATE: string = 'templates.dateFormat';
  static readonly TEMPLATES_TIME: string = 'templates.timeFormat';
  static readonly TEMPLATES_DIGITS: string = 'templates.arabicDigits';
  static readonly TEMPLATES_FOLDER_DEFAULTS: string = 'templates.folderDefaults';
  static readonly DAILY_FOLDER: string = 'daily.folder';
  static readonly DAILY_FORMAT: string = 'daily.format';
  static readonly DAILY_TEMPLATE: string = 'daily.template';
  static readonly DAILY_DAY_START: string = 'daily.dayStartsAt';
  static readonly DAILY_ON_LAUNCH: string = 'daily.openOnLaunch';
  static readonly DAILY_INK_BLOCK: string = 'daily.inkBlockAtTop';
  static readonly TASKS_SYNTAX: string = 'tasks.syntax';
  static readonly TASKS_REMINDER_TIME: string = 'tasks.defaultReminderTime';
  static readonly TASKS_NATURAL: string = 'tasks.naturalLanguage';
  static readonly TASKS_REMIND_ALL: string = 'tasks.remindOnAllDevices';
  static readonly TASKS_VIEWS: string = 'tasks.views';
  static readonly CHECKLIST_MOVE: string = 'tasks.checklistMoveChecked';
  static readonly TODO_PATH: string = 'todo.path';
  static readonly TODO_DONE_PATH: string = 'todo.donePath';
  static readonly TODO_VIEW: string = 'todo.defaultView';
  static readonly TODO_CREATED: string = 'todo.addCreationDate';
  static readonly TODO_HIDE_FUTURE: string = 'todo.hideFuture';
  static readonly TODO_DUE_REMINDER: string = 'todo.remindOnDue';
  static readonly TODO_FILTERS: string = 'todo.savedFilters';
  static readonly CALENDAR_PATH: string = 'calendar.path';
  static readonly CALENDAR_VIEW: string = 'calendar.defaultView';
  static readonly CALENDAR_REMINDERS: string = 'calendar.reminders';
  static readonly CALENDAR_LEAD: string = 'calendar.leadMinutes';
  static readonly CALENDAR_HIJRI: string = 'calendar.hijri';
  static readonly SLIDES_ASPECT: string = 'slides.aspect';
  static readonly SLIDES_THEME: string = 'slides.theme';
  static readonly SLIDES_KEEP_INK: string = 'slides.keepAnnotations';
  static readonly SLIDES_FADE: string = 'slides.inkFadeSeconds';
  static readonly CAPTURE_FOLDER: string = 'quickCapture.folder';
  static readonly CAPTURE_KIND: string = 'quickCapture.defaultKind';
  static readonly MD_LINE_NUMBERS: string = 'markdown.code.lineNumbers';
  static readonly MD_WRAP: string = 'markdown.code.wrap';
  static readonly MD_TAB_WIDTH: string = 'markdown.code.tabWidth';
  static readonly MD_RENDER_MATH: string = 'markdown.renderMath';
  static readonly MD_RENDER_DIAGRAMS: string = 'markdown.renderDiagrams';
  static readonly MD_RENDER_BLOCKS: string = 'markdown.liveBlocks';
  static readonly MD_STACK_COLUMNS: string = 'markdown.stackColumns';
  static readonly MD_CALLOUTS: string = 'markdown.callouts';
  static readonly MD_MACROS: string = 'markdown.katexMacros';
}

function raw(lib: InkLibrary, key: string): string {
  try {
    if (typeof lib.setting !== 'function') {
      return '';
    }
    const v = lib.setting(key);
    return v === undefined || v === null ? '' : v;
  } catch (e) {
    return '';
  }
}

/** A string setting, or the fallback when it is missing or not a string. */
export function settingString(lib: InkLibrary, key: string, fallback: string): string {
  const v = raw(lib, key);
  if (v.length === 0) {
    return fallback;
  }
  try {
    const parsed: Object | null = JSON.parse(v) as Object | null;
    return typeof parsed === 'string' ? parsed as string : fallback;
  } catch (e) {
    return fallback;
  }
}

export function settingBool(lib: InkLibrary, key: string, fallback: boolean): boolean {
  const v = raw(lib, key).trim();
  return v === 'true' ? true : v === 'false' ? false : fallback;
}

export function settingNumber(lib: InkLibrary, key: string, fallback: number): number {
  const v = Number(raw(lib, key).trim());
  return raw(lib, key).trim().length === 0 || Number.isNaN(v) ? fallback : v;
}

/**
 * The default template of a folder in `templates.folderDefaults` (folder path to template path,
 * MD-11 step 7): the folder's own, else the nearest folder above, as the core reads it; '' for none.
 */
export function folderTemplateIn(json: string, folder: string): string {
  let map: Record<string, Object> = {};
  try {
    const parsed: Object | null = json.length > 0 ? JSON.parse(json) as Object | null : null;
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return '';
    }
    map = parsed as Record<string, Object>;
  } catch (e) {
    return '';
  }
  let f = folder.replace(/^\/+|\/+$/g, '');
  while (true) {
    const t: Object | undefined = map[f];
    if (typeof t === 'string' && (t as string).length > 0) {
      return t as string;
    }
    if (f.length === 0) {
      return '';
    }
    const cut = f.lastIndexOf('/');
    f = cut < 0 ? '' : f.substring(0, cut);
  }
}

/** A setting whose value is itself JSON (an array or object), as text; '' when missing. */
export function settingJson(lib: InkLibrary, key: string): string {
  return raw(lib, key);
}

function write(lib: InkLibrary, key: string, json: string): void {
  try {
    if (typeof lib.setSetting === 'function') {
      lib.setSetting(key, json);
    }
  } catch (e) {
    // Settings are a convenience; the screen keeps its own state.
  }
}

export function setSettingString(lib: InkLibrary, key: string, value: string): void {
  write(lib, key, JSON.stringify(value));
}

export function setSettingBool(lib: InkLibrary, key: string, value: boolean): void {
  write(lib, key, value ? 'true' : 'false');
}

export function setSettingNumber(lib: InkLibrary, key: string, value: number): void {
  write(lib, key, `${value}`);
}

export function setSettingJson(lib: InkLibrary, key: string, json: string): void {
  write(lib, key, json);
}

/** The defaults of MD-11, MD-12, LRN-13, LRN-14 and ORG-14. */
export class KnowledgeDefaults {
  static readonly TEMPLATES_FOLDER: string = 'Templates';
  static readonly DATE_FORMAT: string = 'YYYY-MM-DD';
  static readonly TIME_FORMAT: string = 'HH:mm';
  static readonly DAILY_FOLDER: string = 'Daily notes';
  static readonly DAILY_FORMAT: string = 'YYYY-MM-DD';
  static readonly REMINDER_TIME: string = '09:00';
  static readonly TODO_PATH: string = 'todo.txt';
  static readonly DONE_PATH: string = 'done.txt';
  static readonly CALENDAR_PATH: string = 'calendar.txt';
  static readonly CAPTURE_FOLDER: string = 'Inbox';
}
