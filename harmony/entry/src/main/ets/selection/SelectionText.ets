// SPDX-License-Identifier: GPL-3.0-or-later

import { SelectionTools } from 'libinkstead_ohos.so';

// Look up, Translate and Search the web from a selection (UI-28, f3-m12 "Text selection: translate"): the HarmonyOS
// side only. The rules (what a selection offers, Replace only for the person's own text, the text handed to the
// system, the search address) live in the core (`selection.rs`: InkLibrary.selectionTools, selectionSearchUrl), so
// the apps can't drift apart. Here: the lasso's menu before the handwriting is read, how our items join the system's
// text menu, and the short quote in the question. Pure, so the tests need no core and no ArkUI.

/** Where the selected text is (the core's SelectionKind names). */
export type SelectionKind = 'markdown' | 'text-box' | 'sticky-note' | 'pdf' | 'epub' | 'handwriting';

/** Longest text quoted in the question before a web search. */
export const MAX_QUOTED: number = 40;

/** Our items in the system's text menu (TextMenuItemId.of). */
export const LOOK_UP_ITEM: string = 'inkstead.selection.lookUp';
export const TRANSLATE_ITEM: string = 'inkstead.selection.translate';
export const SEARCH_WEB_ITEM: string = 'inkstead.selection.searchWeb';

/** The three tools, in the board's order. */
export type SelectionTool = 'lookUp' | 'translate' | 'searchWeb';
export const SELECTION_TOOLS: SelectionTool[] = ['lookUp', 'translate', 'searchWeb'];

/**
 * The lasso's More menu on handwriting: Look up, Translate and Search the web whenever strokes are selected. The
 * words are read on the device only when one is chosen, as "Ask" reads them; the core then says what they offer.
 */
export function lassoTools(selectedStrokes: number): SelectionTool[] {
  return selectedStrokes > 0 ? SELECTION_TOOLS.slice() : [];
}

/** Whether the core's `tools` offer `tool`. */
export function toolOffered(tools: SelectionTools, tool: SelectionTool): boolean {
  if (tool === 'lookUp') {
    return tools.lookUp;
  }
  return tool === 'translate' ? tools.translate : tools.searchWeb;
}

/** What Inkstead adds to the system's text menu (Markdown notes, text boxes). */
export class TextMenuPlan {
  lookUp: boolean = false;
  /** Ours only where the system has no Translate of its own (it comes with API 15, and not on every device). */
  translate: boolean = false;
  searchWeb: boolean = false;
  /** The system's own web search goes: it would not ask first. */
  dropSystemSearch: boolean = true;
}

/**
 * The text menu from the core's `tools` for the selection (undefined when the core has none), given whether the
 * system's menu has its own Translate.
 */
export function textMenuPlan(tools: SelectionTools | undefined, systemTranslates: boolean): TextMenuPlan {
  const plan = new TextMenuPlan();
  if (tools === undefined) {
    return plan;
  }
  plan.lookUp = tools.lookUp;
  plan.translate = tools.translate && !systemTranslates;
  plan.searchWeb = tools.searchWeb;
  return plan;
}

/** Where our Look up (and our Translate) go: before the system's Translate, else at the end. */
export function oursAt(systemTranslateAt: number, count: number): number {
  return systemTranslateAt >= 0 ? systemTranslateAt : count;
}

/**
 * `text` (one line already, from the core) short enough to quote in a question: at most `max` characters, cut at a
 * word when one ends past half way, with "…" when cut.
 */
export function quoted(text: string, max: number = MAX_QUOTED): string {
  const chars: string[] = [];
  for (const ch of text.trim()) {
    chars.push(ch);
  }
  if (chars.length <= max) {
    return chars.join('');
  }
  const cut = chars.slice(0, max - 1);
  const space = cut.lastIndexOf(' ');
  const kept = space > Math.floor(max / 2) ? cut.slice(0, space) : cut;
  return kept.join('').trim() + '…';
}
