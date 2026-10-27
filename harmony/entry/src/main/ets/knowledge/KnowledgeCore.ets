// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import inkstead, {
  AgendaItem,
  BaseResult,
  BaseRow,
  BaseView,
  CalendarDay,
  CalendarItem,
  CalloutType,
  CodeSpan,
  InkBlockRef,
  InkLibrary,
  InkNote,
  LibraryItem,
  MdBlock,
  MdBlockKind,
  MdColumn,
  NaturalDate,
  Reminder,
  Slide,
  SlideDeck,
  TaskFields,
  TaskFilter,
  TaskItem,
  TemplateContext,
  TemplateResult,
  TxtSpan
} from 'libinkstead_ohos.so';
import { appLibrary, isNativeLibrary, itemKindOf, normalizeKind } from '../core/CoreBridge';
import { stubMarkdownBlocks } from '../markdown/BlockModel';
import { STUB_LANGUAGES, stubHighlight } from '../markdown/CodeStyle';
import { stubCalendarSpans } from '../tasks/CalendarTxt';
import { stubParseNaturalDate } from '../tasks/TaskLine';
import { stubTodoSpans } from '../tasks/TodoTxt';
import { formatMoment } from './Dates';
import { folderTemplateIn, KnowledgeKeys, settingJson } from './KnowledgeSettings';
import { StubKnowledge } from './StubKnowledge';

// The one place the M6 screens talk to the core. Each call goes to the native library when it
// has the call (M6 core; declared in the M6 block of index.d.ts, with the InkLibrary methods
// merged into the class), else to StubKnowledge, which builds the same answers from the M2
// library calls. Records are copied into plain objects with lowercase kinds and plain numbers,
// as LibraryApi does for the M2 records.

const TAG = 'Inkstead';

function opt(v: string | null | undefined): string | null {
  return v === undefined || v === null ? null : v;
}

/** True when the packaged library is the core (not the stub). */
function nativeModule(): boolean {
  return isNativeLibrary() && inkstead !== undefined;
}

const BLOCK_KINDS: string[] = ['math', 'mermaid', 'code', 'callout', 'columns', 'div', 'base', 'dataview', 'inkblock'];

function blockKind(k: string): MdBlockKind {
  const n = normalizeKind(k);
  return (BLOCK_KINDS.indexOf(n) >= 0 ? n : 'div') as MdBlockKind;
}

function normBlock(b: MdBlock): MdBlock {
  return {
    start: Number(b.start),
    end: Number(b.end),
    contentStart: Number(b.contentStart),
    contentEnd: Number(b.contentEnd),
    kind: blockKind(b.kind),
    info: b.info ?? '',
    title: b.title ?? '',
    fold: Number(b.fold),
    color: opt(b.color),
    depth: Number(b.depth),
    columns: (b.columns ?? []).map((c: MdColumn): MdColumn => {
      return { start: Number(c.start), end: Number(c.end), width: Number(c.width) };
    })
  };
}

/** Rich blocks of a note (MD-13 to MD-19), sorted by start. */
export function markdownBlocks(text: string): MdBlock[] {
  if (nativeModule() && typeof inkstead.markdownBlocks === 'function') {
    try {
      return inkstead.markdownBlocks(text).map((b: MdBlock) => normBlock(b));
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: markdownBlocks failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubMarkdownBlocks(text);
}

/** Highlighted ranges of a code block (MD-15). */
export function highlightCode(lang: string, code: string, dark: boolean, firstLine: number,
  lastLine: number): CodeSpan[] {
  if (nativeModule() && typeof inkstead.highlightCode === 'function') {
    try {
      return inkstead.highlightCode(lang, code, dark, firstLine, lastLine).map((s: CodeSpan): CodeSpan => {
        return { start: Number(s.start), end: Number(s.end), color: s.color, bold: s.bold === true,
          italic: s.italic === true };
      });
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: highlightCode failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubHighlight(lang, code, dark, firstLine, lastLine);
}

export function codeLanguages(): string[] {
  if (nativeModule() && typeof inkstead.codeLanguages === 'function') {
    try {
      return inkstead.codeLanguages();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: codeLanguages failed: %{public}s', JSON.stringify(e));
    }
  }
  return STUB_LANGUAGES;
}

/** A PNG of an SVG at `scale` (resvg in the core, MD-14); undefined without the core. */
export function svgToPng(svg: string, scale: number): ArrayBuffer | undefined {
  if (nativeModule() && typeof inkstead.svgToPng === 'function') {
    try {
      const bytes: Uint8Array = inkstead.svgToPng(svg, scale);
      return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: svgToPng failed: %{public}s', JSON.stringify(e));
    }
  }
  return undefined;
}

/** Moment-style date formatting with en/nl/ar names (MD-11). */
export function formatDate(pattern: string, ms: number, lang: string): string {
  if (nativeModule() && typeof inkstead.formatDate === 'function') {
    try {
      return inkstead.formatDate(pattern, ms, lang);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: formatDate failed: %{public}s', JSON.stringify(e));
    }
  }
  return formatMoment(pattern, ms, lang);
}

/** A date phrase in typed text (LRN-02 step 3), or undefined. */
export function parseNaturalDate(text: string, lang: string, nowMs: number): NaturalDate | undefined {
  if (nativeModule() && typeof inkstead.parseNaturalDate === 'function') {
    try {
      const d = inkstead.parseNaturalDate(text, lang, nowMs);
      if (d === undefined || d === null) {
        return undefined;
      }
      return { start: Number(d.start), end: Number(d.end), date: d.date, time: opt(d.time),
        recurrence: opt(d.recurrence) };
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: parseNaturalDate failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubParseNaturalDate(text, lang, nowMs);
}

function normSpans(spans: TxtSpan[]): TxtSpan[] {
  return spans.map((s: TxtSpan): TxtSpan => {
    return { start: Number(s.start), end: Number(s.end), kind: normalizeKind(s.kind), level: Number(s.level) };
  });
}

export function todoSpans(text: string, today: string): TxtSpan[] {
  if (nativeModule() && typeof inkstead.todoSpans === 'function') {
    try {
      return normSpans(inkstead.todoSpans(text, today));
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: todoSpans failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubTodoSpans(text, today);
}

export function calendarSpans(text: string, today: string): TxtSpan[] {
  if (nativeModule() && typeof inkstead.calendarSpans === 'function') {
    try {
      return normSpans(inkstead.calendarSpans(text, today));
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: calendarSpans failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubCalendarSpans(text, today);
}

function normItem(i: LibraryItem): LibraryItem {
  const id = i.notebookId;
  return {
    path: i.path,
    name: i.name,
    kind: itemKindOf(i.kind),
    parent: i.parent,
    modifiedMs: Number(i.modifiedMs),
    createdMs: Number(i.createdMs),
    size: Number(i.size),
    childCount: Number(i.childCount),
    notebookId: id === undefined || id === null ? undefined : id
  };
}

function normTask(t: TaskItem): TaskItem {
  return {
    id: t.id,
    path: t.path,
    source: normalizeKind(t.source),
    line: Number(t.line),
    pageId: opt(t.pageId),
    text: t.text,
    done: t.done === true,
    due: opt(t.due),
    scheduled: opt(t.scheduled),
    start: opt(t.start),
    doneDate: opt(t.doneDate),
    recurrence: opt(t.recurrence),
    reminder: opt(t.reminder),
    priority: Number(t.priority),
    tags: t.tags ?? [],
    projects: t.projects ?? [],
    contexts: t.contexts ?? [],
    objectId: opt(t.objectId)
  };
}

function normDay(d: CalendarDay): CalendarDay {
  return {
    date: d.date,
    week: d.week,
    weekday: d.weekday,
    line: Number(d.line),
    items: (d.items ?? []).map((i: CalendarItem): CalendarItem => {
      return { text: i.text, start: opt(i.start), end: opt(i.end), place: opt(i.place), projects: i.projects ?? [],
        tags: i.tags ?? [] };
    }),
    hijri: opt(d.hijri)
  };
}

const stubs: Map<InkLibrary, StubKnowledge> = new Map<InkLibrary, StubKnowledge>();

function stubFor(lib: InkLibrary): StubKnowledge {
  const found = stubs.get(lib);
  if (found !== undefined) {
    return found;
  }
  const s = new StubKnowledge(lib, () => Date.now());
  stubs.set(lib, s);
  return s;
}

/**
 * The M6 library calls on one library. `native()` tells whether the packaged core has them; the
 * stub answers otherwise. Calls that change files throw the core's error for the caller to show.
 */
export class Knowledge {
  private lib: InkLibrary;
  private isNative: boolean;
  private stubbed: StubKnowledge;

  constructor(lib: InkLibrary) {
    this.lib = lib;
    this.isNative = isNativeLibrary() && typeof lib.tasks === 'function' && typeof lib.slides === 'function';
    this.stubbed = stubFor(lib);
  }

  static of(context: common.Context): Knowledge {
    return new Knowledge(appLibrary(context));
  }

  native(): boolean {
    return this.isNative;
  }

  library(): InkLibrary {
    return this.lib;
  }

  stub(): StubKnowledge {
    return this.stubbed;
  }

  /** A note for a text item: .md notes, and with M6 also .txt and .base (MD-04 text CRDT). */
  openText(path: string): InkNote {
    if (this.isNative) {
      return this.lib.openNote(path);
    }
    return this.stubbed.openText(path);
  }

  renderCacheGet(key: string): string {
    try {
      const v = this.isNative && typeof this.lib.renderCacheGet === 'function' ? this.lib.renderCacheGet(key) :
        this.stubbed.renderCacheGet(key);
      return v === undefined || v === null ? '' : v;
    } catch (e) {
      return '';
    }
  }

  renderCachePut(key: string, value: string): void {
    try {
      if (this.isNative && typeof this.lib.renderCachePut === 'function') {
        this.lib.renderCachePut(key, value);
      } else {
        this.stubbed.renderCachePut(key, value);
      }
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: renderCachePut failed: %{public}s', JSON.stringify(e));
    }
  }

  /**
   * The core's render cache key (kind 'inline', 'display' or 'mermaid'), the one the reading
   * view's data-key uses; '' without the core.
   */
  renderKey(kind: string, source: string, theme: string): string {
    if (!this.isNative || typeof this.lib.renderKey !== 'function') {
      return '';
    }
    try {
      return this.lib.renderKey(kind, source, theme);
    } catch (e) {
      return '';
    }
  }

  calloutTypes(): CalloutType[] {
    if (this.isNative && typeof this.lib.calloutTypes === 'function') {
      try {
        return this.lib.calloutTypes().map((c: CalloutType): CalloutType => {
          return { name: c.name, aliases: c.aliases ?? [], icon: c.icon, color: c.color };
        });
      } catch (e) {
        hilog.warn(0x0000, TAG, 'core: calloutTypes failed: %{public}s', JSON.stringify(e));
      }
    }
    return this.stubbed.calloutTypes();
  }

  setCustomCallouts(json: string): void {
    if (this.isNative) {
      this.lib.setCustomCallouts(json);
    } else {
      this.stubbed.setCustomCallouts(json);
    }
  }

  katexMacros(): string {
    try {
      return this.isNative ? this.lib.katexMacros() : this.stubbed.katexMacros();
    } catch (e) {
      return '{}';
    }
  }

  setKatexMacros(json: string): void {
    if (this.isNative) {
      this.lib.setKatexMacros(json);
    } else {
      this.stubbed.setKatexMacros(json);
    }
  }

  // Templates and daily notes

  templates(): LibraryItem[] {
    const list = this.isNative ? this.lib.templates() : this.stubbed.templates();
    return list.map((i: LibraryItem) => normItem(i));
  }

  templatesFolder(): string {
    return this.stubbed.templatesFolder();
  }

  /** The default template of a folder or the nearest folder above (MD-11 step 7); '' for none. */
  folderTemplate(folder: string): string {
    return folderTemplateIn(settingJson(this.lib, KnowledgeKeys.TEMPLATES_FOLDER_DEFAULTS), folder);
  }

  /**
   * A new note in `parent` started from the folder's default template (MD-11 step 7). Undefined
   * when the folder has none, or the template asks questions (then the caller makes a plain note).
   */
  createNoteWithFolderDefault(parent: string, title: string, lang: string): LibraryItem | undefined {
    if (this.folderTemplate(parent).length === 0) {
      return undefined;
    }
    const answers: Record<string, string> = {};
    const ctx: TemplateContext = {
      title: title,
      folder: parent,
      nowMs: Date.now(),
      lang: lang,
      clipboard: '',
      answers: answers
    };
    try {
      const r = this.expandTemplate(this.folderTemplate(parent), ctx);
      if (r.prompts.length > 0) {
        return undefined;
      }
      return this.createNoteFromTemplate(parent, title, '', ctx);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'folder template not used: %{public}s', String(e));
      return undefined;
    }
  }

  /** Sets (or with '' clears) the default template of new notes in `folder`. */
  setFolderTemplate(folder: string, templatePath: string): void {
    if (this.isNative && typeof this.lib.setFolderTemplate === 'function') {
      this.lib.setFolderTemplate(folder, templatePath);
    } else {
      this.stubbed.setFolderTemplate(folder, templatePath);
    }
  }

  expandTemplate(templatePath: string, ctx: TemplateContext): TemplateResult {
    const r = this.isNative ? this.lib.expandTemplate(templatePath, ctx) :
      this.stubbed.expandTemplate(templatePath, ctx);
    return normResult(r);
  }

  createNoteFromTemplate(parent: string, title: string, templatePath: string, ctx: TemplateContext): LibraryItem {
    return normItem(this.isNative ? this.lib.createNoteFromTemplate(parent, title, templatePath, ctx) :
      this.stubbed.createNoteFromTemplate(parent, title, templatePath, ctx));
  }

  insertTemplate(notePath: string, at: number, templatePath: string, ctx: TemplateContext): TemplateResult {
    return normResult(this.isNative ? this.lib.insertTemplate(notePath, at, templatePath, ctx) :
      this.stubbed.insertTemplate(notePath, at, templatePath, ctx));
  }

  dailyNote(date: string): LibraryItem {
    return normItem(this.isNative ? this.lib.dailyNote(date) : this.stubbed.dailyNote(date));
  }

  dailyNoteDates(month: string): string[] {
    try {
      return this.isNative ? this.lib.dailyNoteDates(month) : this.stubbed.dailyNoteDates(month);
    } catch (e) {
      return [];
    }
  }

  adjacentDaily(path: string, step: number): LibraryItem | undefined {
    try {
      const i = this.isNative ? this.lib.adjacentDaily(path, step) : this.stubbed.adjacentDaily(path, step);
      return i === undefined || i === null ? undefined : normItem(i);
    } catch (e) {
      return undefined;
    }
  }

  // Bases

  baseQuery(source: string, view: string, offset: number, limit: number): BaseResult {
    const r = this.isNative ? this.lib.baseQuery(source, view, offset, limit) :
      this.stubbed.baseQuery(source, view, offset, limit);
    return {
      views: (r.views ?? []).map((v: BaseView): BaseView => {
        return { name: v.name, kind: normalizeKind(v.kind), groupBy: opt(v.groupBy) };
      }),
      columns: r.columns ?? [],
      titles: r.titles ?? [],
      rows: (r.rows ?? []).map((row: BaseRow): BaseRow => {
        return { path: row.path, cells: row.cells ?? [], group: row.group ?? '', cover: opt(row.cover) };
      }),
      groups: r.groups ?? [],
      unsupported: opt(r.unsupported),
      readOnly: r.readOnly === true
    };
  }

  setNoteProperty(path: string, key: string, value: string): void {
    if (this.isNative) {
      this.lib.setNoteProperty(path, key, value);
    } else {
      this.stubbed.setNoteProperty(path, key, value);
    }
  }

  createNoteInGroup(source: string, view: string, group: string, title: string): LibraryItem {
    return normItem(this.isNative ? this.lib.createNoteInGroup(source, view, group, title) :
      this.stubbed.createNoteInGroup(source, view, group, title));
  }

  newBase(parent: string, name: string, scope: string): LibraryItem {
    return normItem(this.isNative ? this.lib.newBase(parent, name, scope) : this.stubbed.newBase(parent, name, scope));
  }

  // Tasks and reminders

  tasks(filter: TaskFilter): TaskItem[] {
    const list = this.isNative ? this.lib.tasks(filter) : this.stubbed.tasks(filter);
    return list.map((t: TaskItem) => normTask(t));
  }

  setTaskDone(id: string, done: boolean): TaskItem | undefined {
    const t = this.isNative ? this.lib.setTaskDone(id, done) : this.stubbed.setTaskDone(id, done);
    return t === undefined || t === null ? undefined : normTask(t);
  }

  /**
   * Ticks or clears a task. A notebook task is a checkbox on its page: the core finds it but does
   * not change it, so it is toggled on the page the way a tap on the canvas would.
   */
  setDone(task: TaskItem, done: boolean): TaskItem | undefined {
    if (task.source !== 'notebook') {
      return this.setTaskDone(task.id, done);
    }
    if (task.done === done) {
      return undefined;
    }
    const objectId = task.objectId;
    const pageId = task.pageId;
    const notebookId = this.lib.item(task.path).notebookId;
    if (objectId === undefined || objectId === null || pageId === undefined || pageId === null ||
      notebookId === undefined || notebookId === null) {
      throw new Error(`The checkbox of this task was not found: ${task.path}`);
    }
    const page = this.lib.openNotebook(notebookId).openPage(pageId);
    page.toggleCheckbox(objectId);
    page.save();
    return undefined;
  }

  setTaskFields(id: string, fields: TaskFields): void {
    if (this.isNative) {
      this.lib.setTaskFields(id, fields);
    } else {
      this.stubbed.setTaskFields(id, fields);
    }
  }

  snoozeTask(id: string, untilMs: number): void {
    if (this.isNative) {
      this.lib.snoozeTask(id, untilMs);
    } else {
      this.stubbed.snoozeTask(id, untilMs);
    }
  }

  reminders(fromMs: number, limit: number): Reminder[] {
    try {
      const list = this.isNative ? this.lib.reminders(fromMs, limit) : this.stubbed.reminders(fromMs, limit);
      return list.map((r: Reminder): Reminder => {
        return { id: r.id, taskId: r.taskId, title: r.title, body: r.body, path: r.path, line: Number(r.line),
          fireAtMs: Number(r.fireAtMs) };
      });
    } catch (e) {
      hilog.warn(0x0000, TAG, 'core: reminders failed: %{public}s', JSON.stringify(e));
      return [];
    }
  }

  // todo.txt and calendar.txt

  todoAdd(path: string, text: string): void {
    if (this.isNative) {
      this.lib.todoAdd(path, text);
    } else {
      this.stubbed.todoAdd(path, text);
    }
  }

  todoComplete(path: string, line: number): void {
    if (this.isNative) {
      this.lib.todoComplete(path, line);
    } else {
      this.stubbed.todoComplete(path, line);
    }
  }

  todoArchive(path: string, donePath: string): number {
    return Number(this.isNative ? this.lib.todoArchive(path, donePath) : this.stubbed.todoArchive(path, donePath));
  }

  calendarDays(path: string, from: string, to: string): CalendarDay[] {
    const list = this.isNative ? this.lib.calendarDays(path, from, to) : this.stubbed.calendarDays(path, from, to);
    return list.map((d: CalendarDay) => normDay(d));
  }

  calendarAdd(path: string, date: string, text: string): void {
    if (this.isNative) {
      this.lib.calendarAdd(path, date, text);
    } else {
      this.stubbed.calendarAdd(path, date, text);
    }
  }

  calendarGenerateYear(path: string, year: number): void {
    if (this.isNative) {
      this.lib.calendarGenerateYear(path, year);
    } else {
      this.stubbed.calendarGenerateYear(path, year);
    }
  }

  calendarSortMerge(path: string): void {
    if (this.isNative) {
      this.lib.calendarSortMerge(path);
    } else {
      this.stubbed.calendarSortMerge(path);
    }
  }

  agenda(from: string, to: string): AgendaItem[] {
    try {
      const list = this.isNative ? this.lib.agenda(from, to) : this.stubbed.agenda(from, to);
      return list.map((a: AgendaItem): AgendaItem => {
        return { date: a.date, start: opt(a.start), end: opt(a.end), title: a.title, source: normalizeKind(a.source),
          path: a.path, line: Number(a.line) };
      });
    } catch (e) {
      return [];
    }
  }

  // Checklists, slides, capture, ink blocks

  newChecklist(parent: string, title: string): LibraryItem {
    return normItem(this.isNative ? this.lib.newChecklist(parent, title) : this.stubbed.newChecklist(parent, title));
  }

  checklistToggle(path: string, line: number): void {
    if (this.isNative) {
      this.lib.checklistToggle(path, line);
    } else {
      this.stubbed.checklistToggle(path, line);
    }
  }

  slides(notePath: string, text: string): SlideDeck {
    const d = this.isNative ? this.lib.slides(notePath, text) : this.stubbed.slides(notePath, text);
    return {
      aspect: d.aspect,
      theme: normalizeKind(d.theme),
      rtl: d.rtl === true,
      slides: (d.slides ?? []).map((s: Slide): Slide => {
        return { start: Number(s.start), end: Number(s.end), html: s.html, notes: s.notes ?? '' };
      })
    };
  }

  quickCapture(kind: string, via: string): LibraryItem {
    return normItem(this.isNative ? this.lib.quickCapture(kind, via) : this.stubbed.quickCapture(kind, via));
  }

  inkBlockRefs(notePath: string, text: string): InkBlockRef[] {
    try {
      const list = this.isNative && typeof this.lib.inkBlockRefs === 'function' ?
        this.lib.inkBlockRefs(notePath, text) :
        this.stubbed.inkBlockRefs(notePath, text);
      return list.map((r: InkBlockRef): InkBlockRef => {
        return { start: Number(r.start), end: Number(r.end), svgPath: r.svgPath, inkjPath: r.inkjPath,
          editable: r.editable === true };
      });
    } catch (e) {
      return [];
    }
  }
}

function normResult(r: TemplateResult): TemplateResult {
  const c = r.cursor;
  return {
    text: r.text,
    cursor: c === undefined || c === null ? null : Number(c),
    prompts: r.prompts ?? [],
    warning: opt(r.warning)
  };
}
