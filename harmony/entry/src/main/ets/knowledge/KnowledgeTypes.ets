// SPDX-License-Identifier: GPL-3.0-or-later

import { TaskFilter } from 'libinkstead_ohos.so';

// The M6 records of the core, as the app uses them: the declarations in the M6 block of
// cpp/types/libinkstead_ohos/index.d.ts (camelCase names, lowercase one-word string enums such as
// 'inkblock', plain numbers). The InkLibrary methods and the module functions are declared there
// too (the interface merges into the class); KnowledgeCore.ets calls them, or StubKnowledge when
// the packaged library has no core. Units: UTF-16 offsets, Unix milliseconds, dates as
// "YYYY-MM-DD", times as "HH:MM". MdBlock.depth counts from 1.

export {
  AgendaItem,
  BaseResult,
  BaseRow,
  BaseView,
  CalendarDay,
  CalendarItem,
  CalloutType,
  CodeSpan,
  InkBlockRef,
  MdBlock,
  MdBlockKind,
  MdColumn,
  MdSpanKindM6,
  NaturalDate,
  Reminder,
  Slide,
  SlideDeck,
  TaskFields,
  TaskFilter,
  TaskItem,
  TemplateContext,
  TemplatePrompt,
  TemplateResult,
  TxtSpan
} from 'libinkstead_ohos.so';

/** An empty filter: every open task. */
export function emptyTaskFilter(): TaskFilter {
  return {
    folders: [],
    tags: [],
    projects: [],
    contexts: [],
    priorities: [],
    includeDone: false,
    query: ''
  };
}
