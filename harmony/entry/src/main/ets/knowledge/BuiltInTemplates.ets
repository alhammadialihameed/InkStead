// SPDX-License-Identifier: GPL-3.0-or-later

// The template gallery's built-ins (flow 3 `3:md-gallery`, owner-kept row; as Apple #977 and Android #976): Daily note,
// Lab report, Lecture notes, Meeting, Book notes, Weekly review and Project, in the app's language. Each shows as a
// card until the templates folder has a template of that name. Using one writes it there, so it is a plain Markdown
// file that can be changed like any other template.

import { LibraryItem } from 'libinkstead_ohos.so';
import { LibraryApi } from '../core/LibraryApi';
import { saveAsTemplate } from './SaveAsTemplate';

/** The built-ins' categories: the folder each is written to, whatever the language (the chip is translated). */
export const BUILT_IN_CATEGORIES: string[] = ['Study', 'Work', 'Personal'];

export class BuiltInTemplate {
  /** 'daily', 'lab', …: for the card's id. */
  id: string;
  category: string;
  name: string;
  /** The card's line. */
  line: string;
  text: string;

  constructor(id: string, category: string, name: string, line: string, text: string) {
    this.id = id;
    this.category = category;
    this.name = name;
    this.line = line;
    this.text = text;
  }
}

/** Reads a string resource; the tests pass their own. */
export type ReadString = (res: Resource) => string;

/** The seven, in the gallery's order. */
export function builtInTemplates(read: ReadString): BuiltInTemplate[] {
  return [
    new BuiltInTemplate('daily', 'Personal', read($r('app.string.okr3_tpl_daily')),
      read($r('app.string.okr3_tpl_daily_line')), read($r('app.string.okr3_tpl_daily_body'))),
    new BuiltInTemplate('lab', 'Study', read($r('app.string.okr3_tpl_lab')),
      read($r('app.string.okr3_tpl_lab_line')), read($r('app.string.okr3_tpl_lab_body'))),
    new BuiltInTemplate('lecture', 'Study', read($r('app.string.okr3_tpl_lecture')),
      read($r('app.string.okr3_tpl_lecture_line')), read($r('app.string.okr3_tpl_lecture_body'))),
    new BuiltInTemplate('meeting', 'Work', read($r('app.string.okr3_tpl_meeting')),
      read($r('app.string.okr3_tpl_meeting_line')), read($r('app.string.okr3_tpl_meeting_body'))),
    new BuiltInTemplate('book', 'Study', read($r('app.string.okr3_tpl_book')),
      read($r('app.string.okr3_tpl_book_line')), read($r('app.string.okr3_tpl_book_body'))),
    new BuiltInTemplate('weekly', 'Personal', read($r('app.string.okr3_tpl_weekly')),
      read($r('app.string.okr3_tpl_weekly_line')), read($r('app.string.okr3_tpl_weekly_body'))),
    new BuiltInTemplate('project', 'Work', read($r('app.string.okr3_tpl_project')),
      read($r('app.string.okr3_tpl_project_line')), read($r('app.string.okr3_tpl_project_body')))
  ];
}

/** The folder a built-in is written to: its category in the templates folder. */
export function builtInFolder(t: BuiltInTemplate, templatesFolder: string): string {
  const base = templatesFolder.replace(/^\/+|\/+$/g, '');
  return base.length > 0 ? `${base}/${t.category}` : t.category;
}

/** The path a built-in gets when it is used: also its card's key, so its category is read as any template's. */
export function builtInPath(t: BuiltInTemplate, templatesFolder: string): string {
  return `${builtInFolder(t, templatesFolder)}/${t.name}.md`;
}

/** The built-ins no template has the name of. */
export function missingBuiltIns(all: BuiltInTemplate[], templateNames: string[]): BuiltInTemplate[] {
  const taken = new Set<string>(templateNames.map((n: string) => n.trim().toLowerCase()));
  return all.filter((t: BuiltInTemplate) => !taken.has(t.name.trim().toLowerCase()));
}

/** Writes a built-in to the templates folder, its folders made when they aren't there, and returns its item. */
export function writeBuiltIn(api: LibraryApi, t: BuiltInTemplate, templatesFolder: string): LibraryItem {
  return saveAsTemplate(api, builtInFolder(t, templatesFolder), t.name, t.text);
}
