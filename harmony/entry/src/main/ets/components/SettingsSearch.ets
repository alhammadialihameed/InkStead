// SPDX-License-Identifier: GPL-3.0-or-later

// Settings search (UI-03 item 3), the same list as on the iPad and Android: every row of the first
// page, the pages, and the main settings on them. Synonyms are translated, so "dark" finds Theme in
// English and "donker" in Dutch. The matching is plain string work, tested with hypium.

/**
 * Where a result leads: 'pen', 'notes' or 'audio' (a page of Settings), 'sync', 'location',
 * 'backup', 'encryption' or 'appLock' (a screen of its own), or a group of the first page by its
 * component id ('language', 'appearance', 'display', 'timerSettings', 'crash', 'about').
 */
export class SettingsEntry {
  title: Resource;
  place: Resource | undefined;
  synonyms: Resource | undefined;
  target: string;

  constructor(title: Resource, place: Resource | undefined, synonyms: Resource | undefined, target: string) {
    this.title = title;
    this.place = place;
    this.synonyms = synonyms;
    this.target = target;
  }
}

/** The targets that are pages inside Settings. */
export const SETTINGS_PAGES: string[] = ['pen', 'notes', 'audio'];
/** The targets that are screens of their own. */
export const SETTINGS_SCREENS: string[] = ['sync', 'location', 'backup', 'encryption', 'appLock'];

export function settingsIndex(): SettingsEntry[] {
  const general = $r('app.string.settings_general');
  const appearance = $r('app.string.settings_appearance');
  const device = $r('app.string.display_this_device');
  const pen = $r('app.string.settings_page_pen');
  const notes = $r('app.string.settings_page_notes');
  const audio = $r('app.string.settings_page_audio');
  const sync = $r('app.string.settings_sync_and_devices');
  const privacy = $r('app.string.settings_privacy');
  const about = $r('app.string.settings_about');
  return [
    new SettingsEntry($r('app.string.language'), general, $r('app.string.syn_language'), 'language'),
    new SettingsEntry($r('app.string.onb_show_again'), general, $r('app.string.syn_welcome'), 'language'),
    new SettingsEntry($r('app.string.theme'), appearance, $r('app.string.syn_theme'), 'appearance'),
    new SettingsEntry($r('app.string.pages_in_dark_theme'), appearance, $r('app.string.syn_theme'), 'appearance'),
    new SettingsEntry($r('app.string.display_eye_comfort'), appearance, $r('app.string.syn_eye'), 'display'),
    new SettingsEntry($r('app.string.display_toolbar'), device, $r('app.string.syn_toolbar'), 'display'),
    new SettingsEntry($r('app.string.display_eink'), device, $r('app.string.syn_eink'), 'display'),
    new SettingsEntry(pen, undefined, $r('app.string.syn_pen'), 'pen'),
    new SettingsEntry($r('app.string.pen_set_hold_for_shape'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_scribble'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_lasso_rect'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_ruler_unit'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_laser_trail'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_typing_text_box'), pen, undefined, 'pen'),
    new SettingsEntry(notes, undefined, $r('app.string.syn_notes'), 'notes'),
    new SettingsEntry($r('app.string.open_notes_in'), notes, undefined, 'notes'),
    new SettingsEntry($r('app.string.kn_set_markdown_blocks'), notes, undefined, 'notes'),
    new SettingsEntry($r('app.string.kn_set_templates'), notes, undefined, 'notes'),
    new SettingsEntry($r('app.string.kn_set_daily'), notes, undefined, 'notes'),
    new SettingsEntry($r('app.string.kn_set_tasks'), notes, undefined, 'notes'),
    new SettingsEntry($r('app.string.kn_todo'), notes, undefined, 'notes'),
    new SettingsEntry($r('app.string.kn_set_slides'), notes, undefined, 'notes'),
    new SettingsEntry($r('app.string.kn_set_capture'), notes, undefined, 'notes'),
    new SettingsEntry(audio, undefined, $r('app.string.syn_audio'), 'audio'),
    new SettingsEntry($r('app.string.aud_set_quality'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.aud_set_lead_in'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.aud_set_speed'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.speech_settings_voice'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.speech_settings_transcription'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.speech_settings_models'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.ai_speech_and_ai'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.timer_settings'), undefined, $r('app.string.syn_timer'), 'timerSettings'),
    new SettingsEntry(sync, undefined, $r('app.string.syn_sync'), 'sync'),
    new SettingsEntry($r('app.string.loc_title'), sync, $r('app.string.syn_location'), 'location'),
    new SettingsEntry($r('app.string.backup_title'), sync, $r('app.string.syn_backup'), 'backup'),
    new SettingsEntry($r('app.string.enc_settings_title'), privacy, $r('app.string.syn_encryption'), 'encryption'),
    new SettingsEntry($r('app.string.applock_title'), privacy, $r('app.string.syn_applock'), 'appLock'),
    new SettingsEntry($r('app.string.crash_settings'), privacy, $r('app.string.syn_crash'), 'crash'),
    new SettingsEntry($r('app.string.about_app_version'), about, $r('app.string.syn_about'), 'about'),
    new SettingsEntry($r('app.string.about_license'), about, $r('app.string.syn_about'), 'about')
  ];
}

/** Lowercase, without accents or Arabic vowel marks. */
export function normalizeSearch(text: string): string {
  return text.toLowerCase().normalize('NFD').replace(/[̀-ًͯ-ٰٟ]/g, '');
}

/** True when every word of `query` is somewhere in `text` (the name, the place and the synonyms). */
export function settingsMatch(query: string, text: string): boolean {
  const words = normalizeSearch(query).split(/\s+/).filter((w: string) => w.length > 0);
  if (words.length === 0) {
    return false;
  }
  const hay = normalizeSearch(text);
  return words.every((w: string) => hay.indexOf(w) >= 0);
}

/** The most results the list shows, as in the design (flow 8). */
export const MAX_SETTINGS_HITS = 8;

/**
 * One result with its strings looked up: where the query matched in the name (`markStart` to
 * `markEnd`, -1 when it did not), or else the other word it was found by.
 */
export class SettingsHit {
  title: string;
  place: string;
  target: string;
  markStart: number = -1;
  markEnd: number = -1;
  synonym: string = '';

  constructor(title: string, place: string, target: string) {
    this.title = title;
    this.place = place;
    this.target = target;
  }
}

/** Where `word` is in `title` as [start, end), without case or accents; [] when it is not there. */
export function markIn(word: string, title: string): number[] {
  const needle = normalizeSearch(word);
  if (needle.length === 0) {
    return [];
  }
  // Fold the title one character at a time, so a place in it maps back to the original.
  let folded = '';
  const from: number[] = [];
  for (let i = 0; i < title.length; i++) {
    const f = normalizeSearch(title.charAt(i));
    for (let j = 0; j < f.length; j++) {
      folded += f.charAt(j);
      from.push(i);
    }
  }
  const at = folded.indexOf(needle);
  if (at < 0) {
    return [];
  }
  return [from[at], from[at + needle.length - 1] + 1];
}

/**
 * The other word a result was found by, in lowercase as the prototype shows it: the first word in
 * `text` that starts with a word of the query, or else holds one.
 */
export function synonymWord(words: string[], text: string): string {
  const candidates = text.toLowerCase().split(/[\s,،.()]+/).filter((c: string) => c.length > 0);
  const query = words.map((w: string) => normalizeSearch(w));
  for (const c of candidates) {
    if (query.some((q: string) => normalizeSearch(c).startsWith(q))) {
      return c;
    }
  }
  for (const c of candidates) {
    if (query.some((q: string) => normalizeSearch(c).indexOf(q) >= 0)) {
      return c;
    }
  }
  return '';
}

/**
 * The hits for `query` among `entries` as the design shows them (flow 8): names that start with
 * it first, then names that hold it, then the ones found through another word, each name once and
 * at most MAX_SETTINGS_HITS. `text` looks a resource up in the app's language.
 */
export function searchSettings(query: string, entries: SettingsEntry[], text: (r: Resource) => string): SettingsHit[] {
  const trimmed = query.trim();
  const words = trimmed.split(/\s+/).filter((w: string) => w.length > 0);
  const ranked: SettingsHit[][] = [[], [], []];
  const seen: string[] = [];
  entries.forEach((e: SettingsEntry) => {
    const title = text(e.title);
    const place = e.place !== undefined ? text(e.place) : '';
    const synonyms = e.synonyms !== undefined ? text(e.synonyms) : '';
    if (seen.indexOf(title) >= 0 || !settingsMatch(query, `${title} ${place} ${synonyms}`)) {
      return;
    }
    seen.push(title);
    const hit = new SettingsHit(title, place, e.target);
    let mark = markIn(trimmed, title);
    for (let i = 0; mark.length === 0 && i < words.length; i++) {
      mark = markIn(words[i], title);
    }
    if (mark.length === 2) {
      hit.markStart = mark[0];
      hit.markEnd = mark[1];
      ranked[mark[0] === 0 ? 0 : 1].push(hit);
    } else {
      hit.synonym = synonymWord(words, `${synonyms}, ${place}`);
      ranked[2].push(hit);
    }
  });
  return ranked[0].concat(ranked[1], ranked[2]).slice(0, MAX_SETTINGS_HITS);
}
