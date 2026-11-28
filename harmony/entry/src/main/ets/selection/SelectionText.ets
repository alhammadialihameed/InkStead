// SPDX-License-Identifier: GPL-3.0-or-later

// Look up, Translate and Search the web from a selection (UI-28, f3-m12 "Text selection: translate"): the pure
// rules, so the tests need no core and no ArkUI. They follow the core's `selection.rs` (tools_for, clean_text,
// search_url), as the Apple app's SelectionToolCall does.
//
// - What a selection offers: Look up for a word or a short phrase, Translate and Search the web for any words, and
//   Replace on a translation only where the text is the person's own (Markdown, text boxes, sticky notes), never for
//   handwriting read on the device, a PDF or an ePub.
// - Search the web always asks first, whatever the note; only the selected text goes, one line, at most 300
//   characters.

/** Where the selected text is (the core's SelectionKind names). */
export type SelectionKind = 'markdown' | 'text-box' | 'sticky-note' | 'pdf' | 'epub' | 'handwriting';

/** Longest text handed to a search engine (the core's MAX_SEARCH). */
export const MAX_SEARCH: number = 300;
/** Longest text handed to a translator (the core's MAX_TRANSLATE). */
export const MAX_TRANSLATE: number = 5000;
/** Most words "Look up" takes: a word or a short phrase. */
export const MAX_LOOK_UP_WORDS: number = 4;
/** Longest text quoted in the question before a web search. */
export const MAX_QUOTED: number = 40;

/** The search engine when the browser opens with a search (as the readers do). */
export const DEFAULT_SEARCH: string = 'https://www.bing.com/search?q=%s';

/** Our items in the system's text menu (TextMenuItemId.of). */
export const LOOK_UP_ITEM: string = 'inkstead.selection.lookUp';
export const TRANSLATE_ITEM: string = 'inkstead.selection.translate';
export const SEARCH_WEB_ITEM: string = 'inkstead.selection.searchWeb';

/** The three tools, in the board's order. */
export type SelectionTool = 'lookUp' | 'translate' | 'searchWeb';
export const SELECTION_TOOLS: SelectionTool[] = ['lookUp', 'translate', 'searchWeb'];

function codePoints(text: string): string[] {
  const out: string[] = [];
  for (const ch of text) {
    out.push(ch);
  }
  return out;
}

/**
 * `text` as one line, white space collapsed, at most `max` characters, cut at a word when a space is past half way
 * (the core's clean_text).
 */
export function cleanSelection(text: string, max: number): string {
  const one = text.split(/\s+/).filter((w: string) => w.length > 0).join(' ');
  const chars = codePoints(one);
  if (chars.length <= max) {
    return one;
  }
  const cut = chars.slice(0, max);
  const space = cut.lastIndexOf(' ');
  if (space > Math.floor(max / 2)) {
    return cut.slice(0, space).join('');
  }
  return cut.join('');
}

/** Whether `text` has a letter or a digit: something to look up, translate or search. */
export function hasWords(text: string): boolean {
  return /[\p{L}\p{N}]/u.test(text);
}

/** The number of words in `text`. */
export function wordCount(text: string): number {
  return text.split(/\s+/).filter((w: string) => w.length > 0).length;
}

/** Translate's Replace: the text is the person's own. */
export function replaceable(kind: SelectionKind): boolean {
  return kind === 'markdown' || kind === 'text-box' || kind === 'sticky-note';
}

/** What a selection offers, and the text handed to the system. */
export class SelectionOffer {
  lookUp: boolean = false;
  translate: boolean = false;
  /** "Replace" after a translation: only the person's own text. */
  replace: boolean = false;
  searchWeb: boolean = false;
  /** Search the web asks first, always (stricter than the core's confirm_web, which asks in encrypted notes). */
  askFirst: boolean = true;
  /** One line, at most MAX_TRANSLATE characters. */
  text: string = '';
}

/** The tools for `text` selected in `kind` (the core's tools_for). */
export function offerFor(text: string, kind: SelectionKind): SelectionOffer {
  const offer = new SelectionOffer();
  offer.text = cleanSelection(text, MAX_TRANSLATE);
  const has = hasWords(offer.text);
  offer.lookUp = has && wordCount(offer.text) <= MAX_LOOK_UP_WORDS;
  offer.translate = has;
  offer.replace = has && replaceable(kind);
  offer.searchWeb = has;
  return offer;
}

/**
 * The lasso's More menu on handwriting: Look up, Translate and Search the web whenever strokes are selected. The
 * words are read on the device only when one is chosen, as "Ask" reads them.
 */
export function lassoTools(selectedStrokes: number): SelectionTool[] {
  return selectedStrokes > 0 ? SELECTION_TOOLS.slice() : [];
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

/** The text menu for `selected` in `kind`, given whether the system's menu has its own Translate. */
export function textMenuPlan(selected: string, kind: SelectionKind, systemTranslates: boolean): TextMenuPlan {
  const offer = offerFor(selected, kind);
  const plan = new TextMenuPlan();
  plan.lookUp = offer.lookUp;
  plan.translate = offer.translate && !systemTranslates;
  plan.searchWeb = offer.searchWeb;
  return plan;
}

/** The query handed to the browser: one line, at most MAX_SEARCH characters. */
export function searchQuery(text: string): string {
  return cleanSelection(text, MAX_SEARCH);
}

/**
 * `text` encoded for a query, as the core's search_url does: letters, digits and `-_.~` as they are, a space as `+`,
 * every other UTF-8 byte as %XX.
 */
export function encodeQuery(text: string): string {
  let safe = text;
  let enc = '';
  try {
    enc = encodeURIComponent(safe);
  } catch (e) {
    // A lone surrogate half can't be encoded; drop it.
    safe = safe.replace(/\p{Cs}/gu, '');
    enc = encodeURIComponent(safe);
  }
  return enc.replace(/%20/g, '+')
    .replace(/[!'()*]/g, (ch: string) => '%' + ch.charCodeAt(0).toString(16).toUpperCase());
}

/** The search address for `text`: `%s` in `template` replaced by the encoded query (the core's search_url). */
export function searchAddress(text: string, template: string = DEFAULT_SEARCH): string {
  return template.split('%s').join(encodeQuery(searchQuery(text)));
}

/** `text` short enough to quote in a question: one line, at most `max` characters, with "…" when cut. */
export function quoted(text: string, max: number = MAX_QUOTED): string {
  const one = cleanSelection(text, Number.MAX_SAFE_INTEGER);
  const chars = codePoints(one);
  if (chars.length <= max) {
    return one;
  }
  return cleanSelection(one, max - 1).trim() + '…';
}
