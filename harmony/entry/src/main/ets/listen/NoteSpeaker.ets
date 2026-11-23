// SPDX-License-Identifier: GPL-3.0-or-later

// Listen to a note (AUD-26) with the device's own voices: the core makes the script (one utterance
// per paragraph, heading or list item, each with its language; maths as words), this service reads
// it with Core Speech Kit `textToSpeech`. The player and its controls are AUD-05's (Phase 4).
//
// The engine is made per language with `online: 1` as the samples do; which languages a device
// can speak comes from `listVoices`. "Save as recording" (PCM from `onData`, encoded to AAC) is
// not built yet on HarmonyOS.
//
// Privacy: the system's voices on the device; nothing is sent by Inkstead.

import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';

/** One piece the voice reads, as the core's `listenScript` gives it. */
export interface ListenUtterance {
  text: string;
  /** 'ar', 'nl', 'en', or empty for the note's language. */
  lang: string;
  speaker: number;
  heading: boolean;
}

/** The speed for Core Speech Kit (0.5 to 2), from a player speed (1 is normal). */
export function ttsSpeed(speed: number): number {
  return Math.min(2, Math.max(0.5, speed));
}

/** A BCP 47 tag for a language of the script: Core Speech Kit wants a region. */
export function ttsLanguage(lang: string, region: string): string {
  if (lang.length === 0) {
    return '';
  }
  return region.length > 0 ? `${lang}-${region.toUpperCase()}` : lang;
}

export class NoteSpeaker {
  private engine: textToSpeech.TextToSpeechEngine | undefined = undefined;
  private engineLang: string = '';
  private queue: ListenUtterance[] = [];
  private index: number = 0;
  private speed: number = 1;
  private language: string = '';
  onUtterance: (i: number) => void = () => {};
  onFinish: () => void = () => {};
  /** No engine for the language: say so and point to the system's voice settings. */
  onNoVoice: (lang: string) => void = () => {};

  /** Reads `script`; `language(lang)` gives the BCP 47 tag of each piece's language. */
  async speak(script: ListenUtterance[], speed: number, language: (lang: string) => string): Promise<void> {
    this.stop();
    this.queue = script;
    this.index = 0;
    this.speed = ttsSpeed(speed);
    this.language = '';
    await this.next(language);
  }

  private async next(language: (lang: string) => string): Promise<void> {
    if (this.index >= this.queue.length) {
      this.onFinish();
      return;
    }
    const u = this.queue[this.index];
    const tag = language(u.lang);
    try {
      const engine = await this.engineFor(tag, language);
      this.onUtterance(this.index);
      const params: textToSpeech.SpeakParams = {
        requestId: `u-${this.index}-${Date.now()}`,
        extraParams: { 'speed': this.speed, 'languageContext': tag }
      };
      engine.speak(u.text, params);
    } catch (e) {
      this.onNoVoice(u.lang);
    }
  }

  private async engineFor(tag: string, language: (lang: string) => string): Promise<textToSpeech.TextToSpeechEngine> {
    if (this.engine !== undefined && this.engineLang === tag) {
      return this.engine;
    }
    this.engine?.shutdown();
    const params: textToSpeech.CreateEngineParams = { language: tag, person: 0, online: 1 };
    const engine = await textToSpeech.createEngine(params);
    engine.setListener({
      onStart: () => {},
      onComplete: () => {
        this.index += 1;
        this.next(language);
      },
      onStop: () => {},
      onError: (_id: string, code: number, message: string) => {
        console.error(`tts: ${code} ${message}`);
      }
    });
    this.engine = engine;
    this.engineLang = tag;
    return engine;
  }

  stop(): void {
    this.queue = [];
    try {
      this.engine?.stop();
    } catch (e) {
      console.error(`tts stop: ${(e as BusinessError).message}`);
    }
  }

  shutdown(): void {
    this.stop();
    this.engine?.shutdown();
    this.engine = undefined;
  }
}
