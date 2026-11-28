// SPDX-License-Identifier: GPL-3.0-or-later

import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AiAssistant, AiEngineConfig, AiFeature, AiLocalStatus, InkLibrary } from 'libinkstead_ohos.so';
import { SafeMode } from '../crash/CrashModel';
import { aiShows, aiWriterShows } from './AiSwitches';
import { StartupGate } from '../perf/StartupGate';

// The AI side of the core for this device (AUD-15, AUD-20): the assistant of the open library and
// the API keys in the Asset Store. Keys never sync and are never written by the core; each call
// hands the key over and the core forgets it.

let cachedLibrary: InkLibrary | undefined = undefined;
let cachedAssistant: AiAssistant | undefined = undefined;

/** The library's assistant, or undefined when this build of the core has no AI. */
export function aiOf(lib: InkLibrary | undefined): AiAssistant | undefined {
  // M9: safe mode (PLT-14) loads no AI after crashes at launch.
  if (lib === undefined || SafeMode.active) {
    return undefined;
  }
  if (cachedLibrary === lib) {
    return cachedAssistant;
  }
  cachedLibrary = lib;
  cachedAssistant = undefined;
  if (typeof lib.aiAssistant === 'function') {
    try {
      cachedAssistant = lib.aiAssistant();
      // The downloaded local models load in the background once the library is on screen
      // (#258), and with an embedding model the question index gets its vectors.
      if (typeof cachedAssistant.loadLocalModels === 'function') {
        const ai = cachedAssistant;
        StartupGate.later('launch: ai models', () => loadModels(ai));
      }
    } catch (e) {
      hilog.info(0x0000, 'Inkstead', 'ai: not available: %{public}s', (e as Error).message);
    }
  }
  return cachedAssistant;
}

/**
 * Whether the system's AI writer may show in a text field's menu (AUD-22): AI and Writing Tools on. Without a core
 * with AI, before the library opened and in safe mode, it stays hidden.
 */
export function aiWriterAllowed(): boolean {
  const ai = cachedAssistant;
  if (ai === undefined || SafeMode.active) {
    return false;
  }
  try {
    return aiWriterShows(ai.aiState());
  } catch (e) {
    return false;
  }
}

function loadModels(ai: AiAssistant): void {
  ai.loadLocalModels(0).then((s: AiLocalStatus) => {
    if (s.embed !== undefined && s.embed !== null) {
      ai.updateIndex().catch(() => {
        // Tried again on the next start.
      });
    }
  }).catch(() => {
    // Nothing loaded: questions use keywords.
  });
}

/**
 * Whether summaries or questions show (AUD-22): AI features on, the feature's switch on, and an
 * engine chosen ("Off" hides every AI entry point).
 */
export function aiIsOn(ai: AiAssistant | undefined): boolean {
  if (ai === undefined) {
    return false;
  }
  try {
    const state = ai.aiState();
    return (aiShows(state, 'summaries') && ai.engineConfig('summarize').engine !== 'off') ||
      (aiShows(state, 'ask') && ai.engineConfig('ask').engine !== 'off');
  } catch (e) {
    return false;
  }
}

/** Whether Ask shows in the lasso bar (flow 14 S2): AI on, "Ask about a selection" on, and an engine for Ask. */
export function askSelectionShows(ai: AiAssistant | undefined): boolean {
  if (ai === undefined) {
    return false;
  }
  try {
    return aiShows(ai.aiState(), 'askSelection') && ai.engineConfig('ask').engine !== 'off';
  } catch (e) {
    return false;
  }
}

/** Whether Ask shows in the recording card (AUD-25): AI on, "Ask during a recording" on, and an engine. */
export function askRecordingShows(ai: AiAssistant | undefined): boolean {
  if (ai === undefined) {
    return false;
  }
  try {
    return aiShows(ai.aiState(), 'askRecording') && ai.engineConfig('ask').engine !== 'off';
  } catch (e) {
    return false;
  }
}

/** Whether the Views button shows (flow 14 S6): AI on, Note views on, and an engine. */
export function noteViewsShow(ai: AiAssistant | undefined): boolean {
  if (ai === undefined) {
    return false;
  }
  try {
    return aiShows(ai.aiState(), 'noteViews') && ai.engineConfig('summarize').engine !== 'off';
  } catch (e) {
    return false;
  }
}

/**
 * Whether Study's Make cards offers "Make cards from a note" (LRN-16): AI on, "Cards and quiz questions" on, an engine
 * for cards, and a core that makes them. Otherwise Make cards is the plain button (the lasso).
 */
export function cardsFromNoteShows(ai: AiAssistant | undefined): boolean {
  if (ai === undefined || typeof ai.prepareCards !== 'function') {
    return false;
  }
  try {
    return aiShows(ai.aiState(), 'generateCards') && ai.engineConfig('quiz').engine !== 'off';
  } catch (e) {
    return false;
  }
}

export function engineOf(ai: AiAssistant, feature: AiFeature | null): AiEngineConfig {
  return ai.engineConfig(feature);
}

function bytes(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function text(data: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(data);
}

/**
 * API keys in the Asset Store under the core's alias (ai-key-…): readable after the first unlock,
 * on this device only.
 */
export class AiKeys {
  static key(alias: string): string | null {
    if (alias.length === 0) {
      return null;
    }
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, bytes(alias));
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const found: asset.AssetMap[] = asset.querySync(query);
      if (found.length === 0) {
        return null;
      }
      const secret = found[0].get(asset.Tag.SECRET) as Uint8Array;
      return secret === undefined ? null : text(secret);
    } catch (e) {
      // Not found, or the store is locked.
      return null;
    }
  }

  static hasKey(alias: string): boolean {
    const k = AiKeys.key(alias);
    return k !== null && k.length > 0;
  }

  static setKey(alias: string, key: string): boolean {
    AiKeys.removeKey(alias);
    if (key.length === 0) {
      return true;
    }
    try {
      const attrs: asset.AssetMap = new Map();
      attrs.set(asset.Tag.ALIAS, bytes(alias));
      attrs.set(asset.Tag.SECRET, bytes(key));
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attrs.set(asset.Tag.SYNC_TYPE, asset.SyncType.THIS_DEVICE);
      asset.addSync(attrs);
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'ai: saving the key failed: %{public}s', (e as Error).message);
      return false;
    }
  }

  static removeKey(alias: string): void {
    if (alias.length === 0) {
      return;
    }
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, bytes(alias));
      asset.removeSync(query);
    } catch (e) {
      // Nothing to remove.
    }
  }

  /** The key of the engine a feature uses, or null for one without a key. */
  static keyFor(ai: AiAssistant, feature: AiFeature | null): string | null {
    try {
      return AiKeys.key(ai.keyId(ai.engineConfig(feature)));
    } catch (e) {
      return null;
    }
  }
}
