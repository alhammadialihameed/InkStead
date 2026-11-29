// SPDX-License-Identifier: GPL-3.0-or-later

// Listen to a note (AUD-26) with the device's own voices: the core makes the script (one utterance
// per paragraph, heading or list item, each with its language; maths as words), this service reads
// it with Core Speech Kit `textToSpeech`. The player and its controls are the Listen panel (ListenPanel).
//
// The engine is made per language and voice with `online: 1` as the samples do; which voices a
// device has comes from `listVoices`, and the core picks among them (ListenCore). "Save as
// recording" is SpokenSave.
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

/** The run a request id belongs to (`u-<run>-<piece>-<time>`); -1 for another id. Pure, for the tests. */
export function runOfRequest(requestId: string): number {
  const parts = requestId.split('-');
  const n = parts.length >= 2 && parts[0] === 'u' ? Number(parts[1]) : NaN;
  return Number.isInteger(n) ? n : -1;
}

export class NoteSpeaker {
  /** One engine per language and voice (`person`), so a conversation's two voices don't make an engine per line. */
  private engines: Map<string, textToSpeech.TextToSpeechEngine> = new Map();
  private queue: ListenUtterance[] = [];
  private index: number = 0;
  private speed: number = 1;
  /** Counts the runs: a piece that ends after Pause, Stop or a new speak() doesn't move on. */
  private run: number = 0;
  private language: (lang: string) => string = (lang: string) => lang;
  private person: (u: ListenUtterance) => number = (u: ListenUtterance) => 0;
  /** The piece `i` of the script given to speak() starts. */
  onUtterance: (i: number) => void = () => {};
  onFinish: () => void = () => {};
  /** No engine for the language (Core Speech Kit reads Chinese and English only): say so; there's no voice to add. */
  onNoVoice: (lang: string) => void = () => {};

  /**
   * Reads `script`; `language(lang)` gives the BCP 47 tag of each piece's language, `person(piece)` the engine's
   * voice for it (0, the language's default, when not given).
   */
  async speak(script: ListenUtterance[], speed: number, language: (lang: string) => string,
    person?: (u: ListenUtterance) => number): Promise<void> {
    this.stop();
    this.run += 1;
    this.queue = script;
    this.index = 0;
    this.speed = ttsSpeed(speed);
    this.language = language;
    this.person = person ?? ((u: ListenUtterance) => 0);
    await this.next(this.run);
  }

  private async next(run: number): Promise<void> {
    if (run !== this.run) {
      return;
    }
    if (this.index >= this.queue.length) {
      this.onFinish();
      return;
    }
    const at = this.index;
    const u = this.queue[at];
    const tag = this.language(u.lang);
    try {
      const engine = await this.engineFor(tag, this.person(u));
      if (run !== this.run) {
        return;
      }
      this.onUtterance(at);
      const params: textToSpeech.SpeakParams = {
        requestId: `u-${run}-${at}-${Date.now()}`,
        extraParams: { 'speed': this.speed, 'languageContext': tag }
      };
      engine.speak(u.text, params);
    } catch (e) {
      this.onNoVoice(u.lang);
    }
  }

  private async engineFor(tag: string, person: number): Promise<textToSpeech.TextToSpeechEngine> {
    const key = `${tag}|${person}`;
    const have = this.engines.get(key);
    if (have !== undefined) {
      return have;
    }
    const params: textToSpeech.CreateEngineParams = { language: tag, person: person, online: 1 };
    const engine = await textToSpeech.createEngine(params);
    engine.setListener({
      onStart: () => {},
      onComplete: (requestId: string) => {
        const run = runOfRequest(requestId);
        if (run === this.run) {
          this.index += 1;
          this.next(run);
        }
      },
      onStop: () => {},
      onError: (_id: string, code: number, message: string) => {
        console.error(`tts: ${code} ${message}`);
      }
    });
    this.engines.set(key, engine);
    return engine;
  }

  /** The voices this device has, as the engine of `tag` lists them; none when it can't say. */
  async voices(tag: string): Promise<textToSpeech.VoiceInfo[]> {
    try {
      const engine = await this.engineFor(tag, 0);
      const query: textToSpeech.VoiceQuery = { requestId: `v-${Date.now()}`, online: 1 };
      return await engine.listVoices(query);
    } catch (e) {
      return [];
    }
  }

  /** Stops reading; the panel keeps where it was, so Play goes on from the piece that was being read. */
  stop(): void {
    this.run += 1;
    this.queue = [];
    this.engines.forEach((engine: textToSpeech.TextToSpeechEngine) => {
      try {
        engine.stop();
      } catch (e) {
        console.error(`tts stop: ${(e as BusinessError).message}`);
      }
    });
  }

  shutdown(): void {
    this.stop();
    this.engines.forEach((engine: textToSpeech.TextToSpeechEngine) => {
      try {
        engine.shutdown();
      } catch (e) {
        // Already gone.
      }
    });
    this.engines.clear();
  }
}
