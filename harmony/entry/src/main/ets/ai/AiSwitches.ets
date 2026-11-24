// SPDX-License-Identifier: GPL-3.0-or-later

// AUD-22: the AI features switch and one switch per feature, kept by the core in the synced
// settings (`ai.enabled`, `ai.feature.<name>`). Off by default; off means gone, so every entry
// point of a feature for which `aiShows` is false stays hidden. Recognition (handwriting, OCR,
// transcription, maths) is not behind these switches.
//
// Privacy: with AI on, models still run on this device unless the person picked an external
// engine and approved what is sent (AUD-20).

import { AiFeature, AiState, AiSwitch, AiSwitchValue } from 'libinkstead_ohos.so';

/** In the order Settings lists them. Writing Tools are iPad and iPhone only. */
export const AI_SWITCHES: AiSwitch[] = [
  'summaries', 'ask', 'noteViews', 'askSelection', 'askRecording', 'listen', 'generateCards', 'writingTools'
];

/** The state before the core answers: AI off, every feature's own switch on. */
export function aiStateOff(): AiState {
  return {
    enabled: false,
    managedOff: false,
    features: AI_SWITCHES.map((s: AiSwitch) => {
      const v: AiSwitchValue = { feature: s, on: true };
      return v;
    }),
    waitingForModel: false,
    showCard: true
  };
}

/** Whether `feature`'s entry points show. Writing Tools never show on HarmonyOS. */
export function aiShows(state: AiState, feature: AiSwitch): boolean {
  if (!state.enabled || feature === 'writingTools') {
    return false;
  }
  const value = state.features.find((v: AiSwitchValue) => v.feature === feature);
  return value === undefined ? true : value.on;
}

/**
 * Whether the system's own AI writing in text fields (the AI writer in the text menu, HarmonyOS's counterpart of
 * Writing Tools) may show: the same rule as Writing Tools on the iPad and iPhone: AI on and the synced Writing Tools switch
 * on (#470 on the iPad: it showed with AI off).
 */
export function aiWriterShows(state: AiState): boolean {
  if (!state.enabled) {
    return false;
  }
  const value = state.features.find((v: AiSwitchValue) => v.feature === 'writingTools');
  return value === undefined ? true : value.on;
}

/** The switch a feature needs; transcription is recognition and has none. */
export function switchOf(feature: AiFeature): AiSwitch | undefined {
  switch (feature) {
    case 'summarize':
      return 'summaries';
    case 'ask':
      return 'ask';
    case 'quiz':
      return 'generateCards';
    default:
      return undefined;
  }
}
