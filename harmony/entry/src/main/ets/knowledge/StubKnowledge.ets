// SPDX-License-Identifier: GPL-3.0-or-later

import {
  AgendaItem,
  BaseResult,
  BaseRow,
  BaseView,
  CalendarDay,
  CalendarItem,
  CalloutType,
  InkBlockRef,
  InkLibrary,
  InkNote,
  LibraryItem,
  MdBlock,
  Reminder,
  SlideDeck,
  SortOrder,
  TaskFields,
  TaskFilter,
  TaskItem,
  TemplateContext,
  TemplateResult
} from 'libinkstead_ohos.so';
import { captureName, INBOX, uniqueCaptureName } from '../capture/CaptureLogic';
import { StubNode, StubNote } from '../core/StubTree';
import { BUILTIN_CALLOUTS, parseCustomCallouts } from '../markdown/Callouts';
import { hashText, stubInkBlockRefs, stubMarkdownBlocks } from '../markdown/BlockModel';
import { renderKey } from '../markdown/RenderJobs';
import { stubSlides } from '../slides/SlideLogic';
import {
  addCalendarItem,
  calendarDaysIn,
  sortMerge,
  yearLines
} from '../tasks/CalendarTxt';
import {
  parseTaskLine,
  reminderMs,
  reminderText,
  rewriteTaskLine,
  stripFields,
  toggleTaskLine
} from '../tasks/TaskLine';
import {
  appendTodoLine,
  archiveTodo,
  completeTodo,
  parseTodoLine,
  replaceTodoLine,
  todoLines,
  uncompleteTodo
} from '../tasks/TodoTxt';
import { addDays, isoOfMs, msOf } from './Dates';
import {
  KnowledgeDefaults,
  KnowledgeKeys,
  settingBool,
  folderTemplateIn,
  settingJson,
  settingString,
  setSettingJson
} from './KnowledgeSettings';
import { newBaseYaml } from './BasesLogic';
import { dailyNotePath, expandTemplateText, TemplateFormats } from './TemplateLogic';
import { checklistTemplate, setFrontmatterValue, toggleChecklistLine } from './TextEdits';

// The M6 library calls for the in-memory stub and for a native core that does not have them
// yet. Everything goes through the M2 library interface (folders, notes, settings), so the
// screens work the same way; text files the stub library cannot hold (todo.txt, calendar.txt,
// .base) live in this object. Pure code, unit tested.

const BY_NAME: SortOrder = { field: 'name', ascending: true, foldersFirst: true };

const SAMPLE_TODO = '(A) 2026-10-25 Finish biology report +School @home due:2026-10-31 rem:2026-10-30T19:00\n' +
  '(B) Buy groceries @store\n2026-10-20 Get the bike repaired +House t:2026-11-01\n' +
  'x 2026-10-24 2026-10-22 Call the dentist @phone pri:C\n';

function sampleCalendar(today: string): string {
  const lines: string[] = [
    calendarHeader(addDays(today, -1)),
    `${calendarHeader(today)} 09:00 Dentist @Downtown, 14:00-16:00 Seminar +Biology`,
    `${calendarHeader(addDays(today, 1))} #exam Biology Ch3`,
    calendarHeader(addDays(today, 2))
  ];
  return lines.join('\n') + '\n';
}

function calendarHeader(date: string): string {
  return yearLines(Number(date.substring(0, 4))).find((l: string) => l.startsWith(date)) ?? date;
}

function folderOf(path: string): string {
  const i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

function nameOf(path: string): string {
  return path.substring(path.lastIndexOf('/') + 1);
}

function fileItem(path: string, size: number): LibraryItem {
  const now = Date.now();
  return {
    path: path,
    name: nameOf(path),
    kind: 'file',
    parent: folderOf(path),
    modifiedMs: now,
    createdMs: now,
    size: size,
    childCount: 0,
    notebookId: null
  };
}

/** A task found by the stub, with where it lives. */
class FoundTask {
  item: TaskItem;
  raw: string;

  constructor(item: TaskItem, raw: string) {
    this.item = item;
    this.raw = raw;
  }
}

export class StubKnowledge {
  private lib: InkLibrary;
  private files: Map<string, StubNode> = new Map<string, StubNode>();
  private cache: Map<string, string> = new Map<string, string>();
  private nowMs: () => number;

  constructor(lib: InkLibrary, nowMs: () => number) {
    this.lib = lib;
    this.nowMs = nowMs;
    const today = isoOfMs(nowMs());
    this.putFile('todo.txt', SAMPLE_TODO);
    this.putFile('calendar.txt', sampleCalendar(today));
    this.putFile('Reading list.base', 'views:\n  - type: table\n    name: Table\n  - type: kanban\n    name: Board\n' +
      '    groupBy: status\n  - type: cards\n    name: Cards\n');
  }

  private putFile(path: string, text: string): StubNode {
    const node = new StubNode(path, 'note');
    node.text = text;
    this.files.set(path, node);
    return node;
  }

  private today(): string {
    return isoOfMs(this.nowMs());
  }

  /** Whether a path is one of the stub's own text files. */
  hasFile(path: string): boolean {
    return this.files.has(path);
  }

  /** The stub's text files, for the library list of the knowledge screens. */
  fileItems(): LibraryItem[] {
    const out: LibraryItem[] = [];
    this.files.forEach((n: StubNode, p: string) => {
      out.push(fileItem(p, n.text.length));
    });
    return out;
  }

  /** A note for any text path: the stub's files, else the library's own notes. */
  openText(path: string): InkNote {
    const own = this.files.get(path);
    if (own !== undefined) {
      return new StubNote(own);
    }
    if (/\.(txt|base)$/i.test(path)) {
      return new StubNote(this.putFile(path, ''));
    }
    return this.lib.openNote(path);
  }

  private textOf(path: string): string {
    try {
      return this.openText(path).text();
    } catch (e) {
      return '';
    }
  }

  private writeText(path: string, text: string): void {
    const note = this.openText(path);
    note.setText(text);
    note.save();
  }

  private exists(path: string): boolean {
    if (this.files.has(path)) {
      return true;
    }
    try {
      this.lib.item(path);
      return true;
    } catch (e) {
      return false;
    }
  }

  // Render cache and settings-backed lists

  renderCacheGet(key: string): string | null {
    return this.cache.get(key) ?? null;
  }

  renderCachePut(key: string, value: string): void {
    this.cache.set(key, value);
  }

  calloutTypes(): CalloutType[] {
    return parseCustomCallouts(settingJson(this.lib, KnowledgeKeys.MD_CALLOUTS)).concat(BUILTIN_CALLOUTS);
  }

  setCustomCallouts(json: string): void {
    setSettingJson(this.lib, KnowledgeKeys.MD_CALLOUTS, json);
  }

  katexMacros(): string {
    const v = settingJson(this.lib, KnowledgeKeys.MD_MACROS);
    return v.length > 0 ? v : '{}';
  }

  setKatexMacros(json: string): void {
    setSettingJson(this.lib, KnowledgeKeys.MD_MACROS, json);
  }

  /** Built-in callout types only, like the module function. */
  markdownBlocks(text: string): MdBlock[] {
    return stubMarkdownBlocks(text);
  }

  /** The app's own key; the stub has no core keys. */
  renderKey(kind: string, source: string, theme: string): string {
    return renderKey(kind === 'mermaid' ? 'mermaid' : 'math', source.trim(), kind === 'display',
      theme.length > 0 ? theme : 'light');
  }

  /** The stub's reading view has no themed diagrams. */
  markdownHtmlThemed(text: string, notePath: string, theme: string): string {
    return this.lib.markdownHtml(text, notePath);
  }

  /** templates.folderDefaults, as the core keeps it; '' clears the folder's default. */
  setFolderTemplate(folder: string, templatePath: string): void {
    const key = 'templates.folderDefaults';
    const name = folder.replace(/^\/+|\/+$/g, '');
    let old: Record<string, string> = {};
    try {
      const raw = settingJson(this.lib, key);
      if (raw.length > 0) {
        old = JSON.parse(raw) as Record<string, string>;
      }
    } catch (e) {
      old = {};
    }
    const next: Record<string, string> = {};
    Object.keys(old).forEach((k: string) => {
      if (k !== name) {
        next[k] = old[k];
      }
    });
    if (templatePath.length > 0) {
      next[name] = templatePath;
    }
    setSettingJson(this.lib, key, JSON.stringify(next));
  }

  // Templates and daily notes (MD-11, MD-12)

  private allItems(path: string, depth: number, out: LibraryItem[]): void {
    if (depth > 20) {
      return;
    }
    let items: LibraryItem[] = [];
    try {
      items = this.lib.listFolder(path, BY_NAME);
    } catch (e) {
      return;
    }
    for (const i of items) {
      if (i.kind === 'folder') {
        this.allItems(i.path, depth + 1, out);
      } else {
        out.push(i);
      }
    }
  }

  private notes(): LibraryItem[] {
    const out: LibraryItem[] = [];
    this.allItems('', 0, out);
    return out.filter((i: LibraryItem) => i.kind === 'note');
  }

  private formats(): TemplateFormats {
    const f = new TemplateFormats();
    f.dateFormat = settingString(this.lib, KnowledgeKeys.TEMPLATES_DATE, KnowledgeDefaults.DATE_FORMAT);
    f.timeFormat = settingString(this.lib, KnowledgeKeys.TEMPLATES_TIME, KnowledgeDefaults.TIME_FORMAT);
    return f;
  }

  templatesFolder(): string {
    return settingString(this.lib, KnowledgeKeys.TEMPLATES_FOLDER, KnowledgeDefaults.TEMPLATES_FOLDER);
  }

  templates(): LibraryItem[] {
    const out: LibraryItem[] = [];
    const folder = this.templatesFolder();
    if (!this.exists(folder)) {
      return out;
    }
    this.allItems(folder, 0, out);
    return out.filter((i: LibraryItem) => i.kind === 'note');
  }

  expandTemplate(templatePath: string, ctx: TemplateContext): TemplateResult {
    return expandTemplateText(this.textOf(templatePath), ctx, this.formats());
  }

  createNoteFromTemplate(parent: string, title: string, templatePath: string, ctx: TemplateContext): LibraryItem {
    // '' is the folder's default, as in the core; with none the note starts with its title.
    const chosen = templatePath.length > 0 ? templatePath :
      folderTemplateIn(settingJson(this.lib, 'templates.folderDefaults'), parent);
    if (chosen.length === 0) {
      const plain = this.lib.createNote(parent, title);
      const n = this.lib.openNote(plain.path);
      n.setText(`# ${title.trim()}\n`);
      n.save();
      return this.lib.item(plain.path);
    }
    const result = this.expandTemplate(chosen, ctx);
    const item = this.lib.createNote(parent, title);
    const note = this.lib.openNote(item.path);
    note.setText(result.text);
    note.save();
    return this.lib.item(item.path);
  }

  /** Like the core: the note's whole new text with the template at `at`; nothing is written. */
  insertTemplate(notePath: string, at: number, templatePath: string, ctx: TemplateContext): TemplateResult {
    const text = this.lib.openNote(notePath).text();
    const pos = Math.max(0, Math.min(text.length, at));
    const result = this.expandTemplate(templatePath, ctx);
    if (result.prompts.length > 0) {
      return { text: text, cursor: pos, prompts: result.prompts, warning: result.warning };
    }
    const cursor = result.cursor;
    return {
      text: text.substring(0, pos) + result.text + text.substring(pos),
      cursor: pos + (cursor === undefined || cursor === null ? result.text.length : cursor),
      prompts: [],
      warning: result.warning
    };
  }

  private ensureFolder(path: string): void {
    if (path.length === 0 || this.exists(path)) {
      return;
    }
    const parent = folderOf(path);
    this.ensureFolder(parent);
    this.lib.createFolder(parent, nameOf(path));
  }

  private dailyPath(date: string): string {
    const folder = settingString(this.lib, KnowledgeKeys.DAILY_FOLDER, KnowledgeDefaults.DAILY_FOLDER);
    const format = settingString(this.lib, KnowledgeKeys.DAILY_FORMAT, KnowledgeDefaults.DAILY_FORMAT);
    return dailyNotePath(folder, format, date.length > 0 ? date : this.today(), 'en');
  }

  dailyNote(date: string): LibraryItem {
    const day = date.length > 0 ? date : this.today();
    const path = this.dailyPath(day);
    if (this.exists(path)) {
      return this.lib.item(path);
    }
    const parent = folderOf(path);
    this.ensureFolder(parent);
    const item = this.lib.createNote(parent, nameOf(path).replace(/\.md$/, ''));
    const template = settingString(this.lib, KnowledgeKeys.DAILY_TEMPLATE, '');
    if (template.length > 0 && this.exists(template)) {
      // Only date variables, at the start of the day (MD-12 step 5).
      const r = this.expandTemplate(template, {
        title: nameOf(path).replace(/\.md$/, ''),
        folder: parent,
        nowMs: msOf(day, '00:00'),
        lang: 'en',
        clipboard: '',
        answers: {}
      });
      const note = this.lib.openNote(item.path);
      note.setText(r.text);
      note.save();
    }
    return this.lib.item(item.path);
  }

  private dailyItems(): LibraryItem[] {
    const folder = settingString(this.lib, KnowledgeKeys.DAILY_FOLDER, KnowledgeDefaults.DAILY_FOLDER);
    const out: LibraryItem[] = [];
    if (this.exists(folder)) {
      this.allItems(folder, 0, out);
    }
    return out.filter((i: LibraryItem) => /\d{4}-\d{2}-\d{2}/.test(i.name)).sort((a: LibraryItem, b: LibraryItem) =>
      a.path < b.path ? -1 : a.path > b.path ? 1 : 0);
  }

  dailyNoteDates(month: string): string[] {
    const out: string[] = [];
    for (const i of this.dailyItems()) {
      const m = /(\d{4}-\d{2}-\d{2})/.exec(i.name);
      if (m !== null && m[1].startsWith(month)) {
        out.push(m[1]);
      }
    }
    return out;
  }

  adjacentDaily(path: string, step: number): LibraryItem | null {
    const items = this.dailyItems();
    const at = items.findIndex((i: LibraryItem) => i.path === path);
    if (at < 0) {
      const m = /(\d{4}-\d{2}-\d{2})/.exec(nameOf(path));
      if (m === null) {
        return null;
      }
      const later = items.filter((i: LibraryItem) => step > 0 ? i.name > m[1] : i.name < m[1]);
      return later.length === 0 ? null : (step > 0 ? later[0] : later[later.length - 1]);
    }
    const j = at + (step > 0 ? 1 : -1);
    return j >= 0 && j < items.length ? items[j] : null;
  }

  // Bases (MD-19): one fake base over the library's notes.

  baseQuery(source: string, view: string, offset: number, limit: number): BaseResult {
    const views: StubView[] = [stubView('Table', 'table', null), stubView('Board', 'kanban', 'status'),
      stubView('List', 'list', null), stubView('Cards', 'cards', null)];
    const chosen = views.find((v: StubView) => v.name === view) ?? views[0];
    const rows: BaseRow[] = [];
    for (const n of this.notes()) {
      const text = this.textOf(n.path);
      const status = /(?:^|\n)status:\s*["']?([^"'\n]+)/.exec(text);
      const tags = /(?:^|\n)tags:\s*\[?([^\]\n]*)/.exec(text);
      const group = status !== null ? status[1].trim() : '';
      rows.push({
        path: n.path,
        cells: [n.name.replace(/\.md$/, ''), isoOfMs(n.modifiedMs), tags !== null ? tags[1].trim() : '', group],
        group: chosen.kind === 'kanban' ? group : '',
        cover: null
      });
    }
    return {
      views: views.map((v: StubView): BaseView => {
        return { name: v.name, kind: v.kind, groupBy: v.groupBy };
      }),
      columns: ['file.name', 'file.mtime', 'note.tags', 'note.status'],
      titles: ['Name', 'Modified', 'Tags', 'Status'],
      rows: rows.slice(offset, offset + limit),
      groups: chosen.kind === 'kanban' ? ['To read', 'Reading', 'Read'] : [],
      unsupported: null,
      readOnly: false
    };
  }

  setNoteProperty(path: string, key: string, value: string): void {
    const note = this.lib.openNote(path);
    note.setText(setFrontmatterValue(note.text(), key, value));
    note.save();
  }

  createNoteInGroup(source: string, view: string, group: string, title: string): LibraryItem {
    const item = this.lib.createNote(folderOf(source), title);
    if (group.length > 0) {
      this.setNoteProperty(item.path, 'status', group);
    }
    return this.lib.item(item.path);
  }

  newBase(parent: string, name: string, scope: string): LibraryItem {
    const path = `${parent.length > 0 ? parent + '/' : ''}${name.replace(/\.base$/i, '')}.base`;
    const node = this.putFile(path, newBaseYaml(scope, 'table'));
    return fileItem(path, node.text.length);
  }

  // Tasks (LRN-02, LRN-13)

  private todoPath(): string {
    return settingString(this.lib, KnowledgeKeys.TODO_PATH, KnowledgeDefaults.TODO_PATH);
  }

  private calendarPath(): string {
    return settingString(this.lib, KnowledgeKeys.CALENDAR_PATH, KnowledgeDefaults.CALENDAR_PATH);
  }

  private dataview(): boolean {
    return settingString(this.lib, KnowledgeKeys.TASKS_SYNTAX, 'emoji') === 'dataview';
  }

  private findTasks(): FoundTask[] {
    const out: FoundTask[] = [];
    for (const n of this.notes()) {
      const lines = this.textOf(n.path).split('\n');
      for (let i = 0; i < lines.length; i++) {
        const t = parseTaskLine(lines[i]);
        if (t === undefined) {
          continue;
        }
        const tags: string[] = [];
        const re = /(?:^|\s)#([\w/-]+)/g;
        let m = re.exec(t.text);
        while (m !== null) {
          tags.push(m[1]);
          m = re.exec(t.text);
        }
        out.push(new FoundTask({
          id: `md|${n.path}|${i}|${hashText(stripFields(lines[i]))}`,
          path: n.path,
          source: 'markdown',
          line: i,
          pageId: null,
          text: t.text,
          done: t.mark !== ' ',
          due: t.fields.due,
          scheduled: t.fields.scheduled,
          start: t.fields.start,
          doneDate: t.doneDate.length > 0 ? t.doneDate : null,
          recurrence: t.fields.recurrence,
          reminder: t.fields.reminder,
          priority: t.fields.priority,
          tags: tags,
          projects: [],
          contexts: []
        }, lines[i]));
      }
    }
    const todo = this.todoPath();
    const lines = todoLines(this.textOf(todo));
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].trim().length === 0) {
        continue;
      }
      const t = parseTodoLine(lines[i], i);
      const pri = t.priority.length > 0 ? Math.min(5, t.priority.charCodeAt(0) - 64) : 0;
      const rem = t.keys.get('rem');
      out.push(new FoundTask({
        id: `todo|${todo}|${i}|${hashText(lines[i])}`,
        path: todo,
        source: 'todotxt',
        line: i,
        pageId: null,
        text: t.text.replace(/\s+\S+:\S+/g, '').trim(),
        done: t.done,
        due: t.due().length > 0 ? t.due() : null,
        scheduled: null,
        start: t.threshold().length > 0 ? t.threshold() : null,
        doneDate: t.completed.length > 0 ? t.completed : null,
        recurrence: t.keys.get('rec') ?? null,
        reminder: rem !== undefined ? rem.replace('T', ' ') : null,
        priority: pri,
        tags: [],
        projects: t.projects,
        contexts: t.contexts
      }, lines[i]));
    }
    // A notebook checkbox, read only (LRN-01 step 10; the real ones come from the .inkj files).
    out.push(new FoundTask({
      id: 'nb|Physics lectures.ink|0|stub',
      path: 'Physics lectures.ink',
      source: 'notebook',
      line: 0,
      pageId: 'stub-page',
      text: 'Plot T² against L',
      done: false,
      due: addDays(this.today(), 2),
      scheduled: null,
      start: null,
      doneDate: null,
      recurrence: null,
      reminder: null,
      priority: 0,
      tags: [],
      projects: [],
      contexts: []
    }, ''));
    return out;
  }

  tasks(filter: TaskFilter): TaskItem[] {
    const q = filter.query.trim().toLowerCase();
    return this.findTasks().map((f: FoundTask) => f.item).filter((t: TaskItem) => {
      if (!filter.includeDone && t.done) {
        return false;
      }
      if (filter.folders.length > 0 && !filter.folders.some((f: string) => t.path.startsWith(f.length > 0 ? f + '/' :
        ''))) {
        return false;
      }
      if (filter.tags.length > 0 && !filter.tags.some((g: string) => t.tags.indexOf(g) >= 0)) {
        return false;
      }
      if (filter.projects.length > 0 && !filter.projects.some((g: string) => t.projects.indexOf(g) >= 0)) {
        return false;
      }
      if (filter.contexts.length > 0 && !filter.contexts.some((g: string) => t.contexts.indexOf(g) >= 0)) {
        return false;
      }
      if (filter.priorities.length > 0 && filter.priorities.indexOf(t.priority) < 0) {
        return false;
      }
      return q.length === 0 || t.text.toLowerCase().indexOf(q) >= 0;
    });
  }

  private find(id: string): FoundTask | undefined {
    return this.findTasks().find((f: FoundTask) => f.item.id === id);
  }

  private replaceLine(path: string, line: number, replacement: string[]): void {
    if (path === this.todoPath() || this.files.has(path)) {
      this.writeText(path, replaceTodoLine(this.textOf(path), line, replacement));
      return;
    }
    const note = this.lib.openNote(path);
    const lines = note.text().split('\n');
    if (line < 0 || line >= lines.length) {
      return;
    }
    const out = lines.slice(0, line).concat(replacement).concat(lines.slice(line + 1));
    note.setText(out.join('\n'));
    note.save();
  }

  setTaskDone(id: string, done: boolean): TaskItem | null {
    const f = this.find(id);
    if (f === undefined || f.item.source === 'notebook' || f.item.done === done) {
      return f === undefined ? null : f.item;
    }
    const today = this.today();
    if (f.item.source === 'todotxt') {
      const lines = done ? completeTodo(f.raw, today, true) : [uncompleteTodo(f.raw)];
      this.replaceLine(f.item.path, f.item.line, [lines[0]]);
      if (lines.length > 1) {
        this.writeText(f.item.path, appendTodoLine(this.textOf(f.item.path), lines[1]));
      }
    } else {
      this.replaceLine(f.item.path, f.item.line, toggleTaskLine(f.raw, today, this.dataview()));
    }
    const again = this.findTasks().find((x: FoundTask) => x.item.path === f.item.path && x.item.text === f.item.text &&
      x.item.done === done);
    return again === undefined ? null : again.item;
  }

  setTaskFields(id: string, fields: TaskFields): void {
    const f = this.find(id);
    if (f === undefined || f.item.source === 'notebook') {
      return;
    }
    if (f.item.source === 'todotxt') {
      let line = f.raw;
      const set = (key: string, value: string | null | undefined): void => {
        const re = new RegExp(`(^|\\s)${key}:\\S+`);
        line = line.replace(re, '');
        if (value !== undefined && value !== null && value.length > 0) {
          line = `${line.trimEnd()} ${key}:${value}`;
        }
      };
      set('due', fields.due);
      set('t', fields.start);
      set('rem', fields.reminder !== undefined && fields.reminder !== null ? fields.reminder.replace(' ', 'T') : null);
      const p = Math.max(0, Math.min(5, fields.priority));
      line = line.replace(/^\([A-Z]\)\s+/, '');
      if (p > 0 && !line.startsWith('x ')) {
        line = `(${String.fromCharCode(64 + p)}) ${line}`;
      }
      this.replaceLine(f.item.path, f.item.line, [line.replace(/\s{2,}/g, ' ').trim()]);
      return;
    }
    this.replaceLine(f.item.path, f.item.line, [rewriteTaskLine(f.raw, fields, this.dataview())]);
  }

  snoozeTask(id: string, untilMs: number): void {
    const f = this.find(id);
    if (f === undefined) {
      return;
    }
    this.setTaskFields(id, {
      due: f.item.due,
      scheduled: f.item.scheduled,
      start: f.item.start,
      recurrence: f.item.recurrence,
      reminder: reminderText(untilMs),
      priority: f.item.priority
    });
  }

  reminders(fromMs: number, limit: number): Reminder[] {
    const out: Reminder[] = [];
    const morning = settingString(this.lib, KnowledgeKeys.TASKS_REMINDER_TIME, KnowledgeDefaults.REMINDER_TIME);
    const onDue = settingBool(this.lib, KnowledgeKeys.TODO_DUE_REMINDER, false);
    for (const f of this.findTasks()) {
      const t = f.item;
      if (t.done) {
        continue;
      }
      let at = NaN;
      if (t.reminder !== undefined && t.reminder !== null && t.reminder.length > 0) {
        at = reminderMs(t.reminder);
      } else if (onDue && t.source === 'todotxt' && t.due !== undefined && t.due !== null) {
        at = msOf(t.due, morning);
      }
      if (Number.isNaN(at) || at < fromMs) {
        continue;
      }
      out.push({
        id: `r${hashText(`${t.path}\n${t.text}\n${at}`)}`,
        taskId: t.id,
        title: t.text,
        body: t.path,
        path: t.path,
        line: t.line,
        fireAtMs: at
      });
    }
    out.sort((a: Reminder, b: Reminder) => a.fireAtMs - b.fireAtMs);
    return out.slice(0, limit);
  }

  // todo.txt and calendar.txt (LRN-13, LRN-14)

  todoAdd(path: string, text: string): void {
    this.writeText(path, appendTodoLine(this.textOf(path), text));
  }

  todoComplete(path: string, line: number): void {
    const lines = todoLines(this.textOf(path));
    if (line < 0 || line >= lines.length) {
      return;
    }
    const created = settingBool(this.lib, KnowledgeKeys.TODO_CREATED, true);
    const result = lines[line].startsWith('x ') ? [uncompleteTodo(lines[line])] :
      completeTodo(lines[line], this.today(), created);
    this.writeText(path, replaceTodoLine(this.textOf(path), line, [result[0]]));
    if (result.length > 1) {
      this.writeText(path, appendTodoLine(this.textOf(path), result[1]));
    }
  }

  todoArchive(path: string, donePath: string): number {
    const parts = archiveTodo(this.textOf(path));
    if (parts[1].length === 0) {
      return 0;
    }
    this.writeText(path, parts[0]);
    let done = this.textOf(donePath);
    for (const l of parts[1].split(/\r?\n/)) {
      done = appendTodoLine(done, l);
    }
    this.writeText(donePath, done);
    return parts[1].split(/\r?\n/).length;
  }

  calendarDays(path: string, from: string, to: string): CalendarDay[] {
    return calendarDaysIn(this.textOf(path), from, to);
  }

  calendarAdd(path: string, date: string, text: string): void {
    this.writeText(path, addCalendarItem(this.textOf(path), date, text));
  }

  calendarGenerateYear(path: string, year: number): void {
    let text = this.textOf(path);
    const have = new Set<string>(calendarDaysIn(text, `${year}-01-01`, `${year}-12-31`)
      .map((d: CalendarDay) => d.date));
    const add = yearLines(year).filter((l: string) => !have.has(l.substring(0, 10)));
    if (add.length === 0) {
      return;
    }
    const eol = text.indexOf('\r\n') >= 0 ? '\r\n' : '\n';
    text = text.length === 0 || text.endsWith('\n') ? text : text + eol;
    this.writeText(path, sortMerge(text + add.join(eol) + eol));
  }

  calendarSortMerge(path: string): void {
    this.writeText(path, sortMerge(this.textOf(path)));
  }

  agenda(from: string, to: string): AgendaItem[] {
    const out: AgendaItem[] = [];
    const cal = this.calendarPath();
    for (const d of calendarDaysIn(this.textOf(cal), from, to)) {
      for (const i of d.items) {
        out.push({ date: d.date, start: i.start, end: i.end, title: i.text, source: 'calendar', path: cal,
          line: d.line });
      }
    }
    for (const f of this.findTasks()) {
      const t = f.item;
      const date = t.due ?? t.scheduled ?? null;
      if (t.done || date === undefined || date === null || date < from || date > to) {
        continue;
      }
      const rem = t.reminder ?? '';
      out.push({ date: date, start: rem.length >= 16 ? rem.substring(11, 16) : null, end: null, title: t.text,
        source: t.source, path: t.path, line: t.line });
    }
    out.sort((a: AgendaItem, b: AgendaItem) => a.date !== b.date ? (a.date < b.date ? -1 : 1) :
      ((a.start ?? '99') < (b.start ?? '99') ? -1 : 1));
    return out;
  }

  // Checklists (LRN-01)

  newChecklist(parent: string, title: string): LibraryItem {
    const item = this.lib.createNote(parent, title);
    const note = this.lib.openNote(item.path);
    note.setText(checklistTemplate(title));
    note.save();
    return this.lib.item(item.path);
  }

  checklistToggle(path: string, line: number): void {
    const note = this.lib.openNote(path);
    const move = settingBool(this.lib, KnowledgeKeys.CHECKLIST_MOVE, true);
    note.setText(toggleChecklistLine(note.text(), line, move));
    note.save();
  }

  // Slides, capture, ink blocks

  slides(notePath: string, text: string): SlideDeck {
    return stubSlides(text);
  }

  quickCapture(kind: string, via: string): LibraryItem {
    const folder = settingString(this.lib, KnowledgeKeys.CAPTURE_FOLDER, KnowledgeDefaults.CAPTURE_FOLDER);
    const inbox = folder.length > 0 ? folder : INBOX;
    // A deleted Inbox is made again (ORG-14 edge case).
    this.ensureFolder(inbox);
    const taken: string[] = [];
    try {
      for (const i of this.lib.listFolder(inbox, BY_NAME)) {
        taken.push(i.name.replace(/\.(md|ink)$/, ''));
      }
    } catch (e) {
      // An empty list is fine.
    }
    const name = uniqueCaptureName(captureName(this.nowMs()), taken);
    return kind === 'notebook' ? this.lib.createNotebookIn(inbox, name) : this.lib.createNote(inbox, name);
  }

  inkBlockRefs(notePath: string, text: string): InkBlockRef[] {
    return stubInkBlockRefs(notePath, text, (p: string) => this.exists(p), (p: string) => true);
  }
}

class StubView {
  name: string = '';
  kind: string = '';
  groupBy: string | null = null;
}

function stubView(name: string, kind: string, groupBy: string | null): StubView {
  const v = new StubView();
  v.name = name;
  v.kind = kind;
  v.groupBy = groupBy;
  return v;
}

/** Items of a calendar day as agenda lines, for the Tasks screen's Calendar group. */
export function calendarAgenda(day: CalendarDay, path: string): AgendaItem[] {
  return day.items.map((i: CalendarItem): AgendaItem => {
    return { date: day.date, start: i.start, end: i.end, title: i.text, source: 'calendar', path: path, line: day.line };
  });
}
