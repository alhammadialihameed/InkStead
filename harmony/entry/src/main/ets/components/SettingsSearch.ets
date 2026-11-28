// SPDX-License-Identifier: GPL-3.0-or-later

// Settings search (UI-03 item 3), the same list as on the iPad and Android: the groups of flow 8
// and the main settings in them. Synonyms are translated, so "dark" finds Theme in
// English and "donker" in Dutch. The matching is plain string work, tested with hypium.

/**
 * Where a result leads: a group of Settings by its id (flow 8), optionally with the component id
 * of the part to scroll to and mark, as 'appearance/theme'.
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

/** The group of a target: the part before the slash. */
export function targetGroup(target: string): string {
  const at = target.indexOf('/');
  return at < 0 ? target : target.substring(0, at);
}

/** The part of a group a target marks, or '' for the whole group. */
export function targetPart(target: string): string {
  const at = target.indexOf('/');
  return at < 0 ? '' : target.substring(at + 1);
}

export function settingsIndex(): SettingsEntry[] {
  const general = $r('app.string.settings_general');
  const appearance = $r('app.string.settings_appearance');
  const pen = $r('app.string.settings_group_pen');
  const toolbar = $r('app.string.display_toolbar');
  const notes = $r('app.string.settings_group_markdown');
  const gestures = $r('app.string.settings_group_gestures');
  const documents = $r('app.string.settings_group_documents');
  const audio = $r('app.string.settings_group_audio');
  const study = $r('app.string.settings_group_study');
  const sync = $r('app.string.settings_sync_and_devices');
  const backup = $r('app.string.settings_group_backup');
  const privacy = $r('app.string.settings_privacy');
  const access = $r('app.string.settings_group_accessibility');
  const about = $r('app.string.settings_group_about');
  return [
    new SettingsEntry($r('app.string.language'), general, $r('app.string.syn_language'), 'general/language'),
    new SettingsEntry($r('app.string.settings_open_at_startup'), general, $r('app.string.syn_startup'), 'general/startup'),
    new SettingsEntry($r('app.string.settings_resume'), general, $r('app.string.syn_resume'), 'general/startup'),
    new SettingsEntry($r('app.string.loc_title'), general, $r('app.string.syn_location'), 'general/location'),
    new SettingsEntry($r('app.string.settings_welcome_tour'), general, $r('app.string.syn_welcome'), 'general/welcome'),
    new SettingsEntry($r('app.string.settings_welcome_notebook'), general, $r('app.string.syn_welcome_notebook'), 'general/welcomeNotebook'),
    new SettingsEntry($r('app.string.settings_show_tips'), general, $r('app.string.syn_tips'), 'general/tips'),
    new SettingsEntry($r('app.string.tips_seen_title'), general, $r('app.string.syn_tips'), 'general/tipsSeen'),
    new SettingsEntry($r('app.string.settings_text_size'), appearance, $r('app.string.syn_text_size'), 'appearance/textSize'),
    new SettingsEntry($r('app.string.settings_tap_timeout'), gestures, $r('app.string.syn_tap_timeout'), 'gestures/tapTimeout'),
    new SettingsEntry($r('app.string.study_reminder_setting'), study, $r('app.string.syn_reminder'), 'study/studyDaily'),
    new SettingsEntry($r('app.string.settings_show_streak'), study, $r('app.string.syn_streak'), 'study/studyDaily'),
    new SettingsEntry($r('app.string.settings_reset_tips'), general, $r('app.string.syn_tips'), 'general/tips'),
    new SettingsEntry($r('app.string.theme'), appearance, $r('app.string.syn_theme'), 'appearance/theme'),
    new SettingsEntry($r('app.string.pages_in_dark_theme'), appearance, $r('app.string.syn_theme'), 'appearance/darkPages'),
    new SettingsEntry($r('app.string.display_eye_comfort'), appearance, $r('app.string.syn_eye'), 'appearance/display'),
    new SettingsEntry($r('app.string.display_eink'), appearance, $r('app.string.syn_eink'), 'appearance/display'),
    new SettingsEntry($r('app.string.fonts_in_library'), appearance, $r('app.string.syn_fonts'), 'appearance/fonts'),
    new SettingsEntry($r('app.string.fonts_mobile_data'), appearance, $r('app.string.syn_fonts'), 'appearance/fonts'),
    new SettingsEntry($r('app.string.settings_writing_hand'), pen, $r('app.string.syn_hand'), 'pen/writingHand'),
    new SettingsEntry($r('app.string.settings_pressure_curve'), pen, $r('app.string.syn_pressure'), 'pen/pressure'),
    new SettingsEntry($r('app.string.settings_draw_finger'), pen, $r('app.string.syn_finger'), 'pen/penTouch'),
    new SettingsEntry($r('app.string.settings_check_pen'), pen, $r('app.string.syn_pen_test'), 'pen/penTest'),
    new SettingsEntry(pen, pen, $r('app.string.syn_pen'), 'pen'),
    new SettingsEntry($r('app.string.settings_finger_held'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.settings_finger_master'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_hold_for_shape'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_scribble'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_lasso_rect'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_ruler_unit'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_laser_trail'), pen, undefined, 'pen'),
    new SettingsEntry($r('app.string.pen_set_typing_text_box'), pen, undefined, 'pen'),
    new SettingsEntry(toolbar, toolbar, $r('app.string.syn_toolbar'), 'toolbar'),
    new SettingsEntry($r('app.string.gestures_two_finger'), gestures, $r('app.string.syn_finger_tap'), 'gestures/taps'),
    new SettingsEntry($r('app.string.gestures_three_finger'), gestures, $r('app.string.syn_finger_tap'), 'gestures/taps'),
    new SettingsEntry($r('app.string.settings_keyboard_shortcuts'), gestures, $r('app.string.syn_shortcuts'), 'gestures/shortcuts'),
    new SettingsEntry($r('app.string.open_notes_in'), notes, $r('app.string.syn_notes'), 'markdown'),
    new SettingsEntry($r('app.string.kn_set_markdown_blocks'), notes, undefined, 'markdown'),
    new SettingsEntry($r('app.string.kn_set_templates'), notes, undefined, 'markdown'),
    new SettingsEntry($r('app.string.kn_set_daily'), notes, undefined, 'markdown'),
    new SettingsEntry($r('app.string.kn_set_tasks'), notes, undefined, 'markdown'),
    new SettingsEntry($r('app.string.kn_todo'), notes, undefined, 'markdown'),
    new SettingsEntry($r('app.string.kn_set_slides'), notes, undefined, 'markdown'),
    new SettingsEntry($r('app.string.kn_set_capture'), notes, undefined, 'markdown'),
    new SettingsEntry(documents, documents, $r('app.string.syn_documents'), 'documents'),
    new SettingsEntry($r('app.string.aud_set_quality'), audio, $r('app.string.syn_audio'), 'audio'),
    new SettingsEntry($r('app.string.aud_set_lead_in'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.aud_set_speed'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.speech_settings_voice'), audio, undefined, 'audio'),
    new SettingsEntry($r('app.string.speech_settings_transcription'), audio, undefined, 'audio'),
    // #177: "speech" finds the models and scrolls to them, on the page that has them.
    new SettingsEntry($r('app.string.speech_settings_models'), audio, undefined, 'audio/speechModels'),
    new SettingsEntry($r('app.string.ai_speech_and_ai'), audio, undefined, 'audio/speechAi'),
    new SettingsEntry($r('app.string.timer_settings'), study, $r('app.string.syn_timer'), 'study'),
    new SettingsEntry(sync, sync, $r('app.string.syn_sync'), 'sync'),
    new SettingsEntry($r('app.string.sync_your_devices'), sync, $r('app.string.syn_devices'), 'sync/devices'),
    new SettingsEntry($r('app.string.backup_title'), backup, $r('app.string.syn_backup'), 'backup'),
    new SettingsEntry($r('app.string.applock_toggle'), privacy, $r('app.string.syn_applock'), 'privacy/appLock'),
    new SettingsEntry($r('app.string.enc_lock_after'), privacy, $r('app.string.syn_lock_after'), 'privacy/lockAfter'),
    new SettingsEntry($r('app.string.privacy_see_what'), privacy, $r('app.string.syn_lock_preview'), 'privacy/preview'),
    new SettingsEntry($r('app.string.privacy_usage'), privacy, $r('app.string.syn_usage'), 'privacy/collects'),
    new SettingsEntry($r('app.string.enc_settings_title'), privacy, $r('app.string.syn_encryption'), 'privacy/encryption'),
    new SettingsEntry($r('app.string.crash_settings'), privacy, $r('app.string.syn_crash'), 'privacy/crash'),
    new SettingsEntry($r('app.string.a11y_text_size'), access, $r('app.string.syn_text_size'), 'accessibility'),
    new SettingsEntry($r('app.string.a11y_reduce_motion'), access, $r('app.string.syn_motion'), 'accessibility/motion'),
    new SettingsEntry($r('app.string.a11y_announce_tool'), access, $r('app.string.syn_announce_tool'),
      'accessibility/announceTool'),
    new SettingsEntry($r('app.string.a11y_announce_remote'), access, $r('app.string.syn_announce_remote'),
      'accessibility/announceRemote'),
    new SettingsEntry($r('app.string.about_app_version'), about, $r('app.string.syn_about'), 'about'),
    new SettingsEntry($r('app.string.about_license'), about, $r('app.string.syn_about'), 'about'),
    new SettingsEntry($r('app.string.about_licenses'), about, $r('app.string.syn_licenses'), 'about/licenses')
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
