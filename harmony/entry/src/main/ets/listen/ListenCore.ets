// SPDX-License-Identifier: GPL-3.0-or-later

// AUD-26: the core's module-level Listen calls (aiPickVoice, aiConversationVoices, aiListenScriptOf). An installed
// core without them (or the stub) falls back to ListenText's own pick and script.

import inkstead, { AiVoice } from 'libinkstead_ohos.so';
import { isNativeLibrary } from '../core/CoreBridge';
import { ListenUtterance } from './NoteSpeaker';
import { fallbackConversationVoices, fallbackPickVoice, fallbackScriptOf, utterancesOf } from './ListenText';

/** The voice for `lang` among this device's: the chosen one, else the best; null when none is installed. */
export function pickVoice(lang: string, voices: AiVoice[], chosen: string | null, region: string): string | null {
  if (isNativeLibrary() && inkstead !== undefined && typeof inkstead.aiPickVoice === 'function') {
    try {
      return inkstead.aiPickVoice(lang, voices, chosen, region);
    } catch (e) {
      // The pick without the core.
    }
  }
  return fallbackPickVoice(lang, voices, chosen, region);
}

/** Two voices for a conversation (the same one twice when there is one); none when the language has no voice. */
export function conversationVoices(lang: string, voices: AiVoice[], region: string): string[] {
  if (isNativeLibrary() && inkstead !== undefined && typeof inkstead.aiConversationVoices === 'function') {
    try {
      return inkstead.aiConversationVoices(lang, voices, region);
    } catch (e) {
      // The pick without the core.
    }
  }
  return fallbackConversationVoices(lang, voices, region);
}

/** The script of a Markdown text (a note view): the core's, with formulas said in words. */
export function scriptOfMarkdown(markdown: string, noteLang: string): ListenUtterance[] {
  if (isNativeLibrary() && inkstead !== undefined && typeof inkstead.aiListenScriptOf === 'function') {
    try {
      return utterancesOf(inkstead.aiListenScriptOf(markdown, noteLang));
    } catch (e) {
      // Read without the core.
    }
  }
  return fallbackScriptOf(markdown);
}
