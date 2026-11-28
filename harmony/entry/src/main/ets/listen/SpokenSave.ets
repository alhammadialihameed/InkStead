// SPDX-License-Identifier: GPL-3.0-or-later

// AUD-26 "Save as recording" on HarmonyOS: each piece of the script is synthesized by Core Speech
// Kit without playing it (`playType` 0), its PCM collected from `onData`, joined into one WAV
// with the pauses, converted to AAC with the system codecs (convertAudioToAac) and handed to the
// core, which keeps an M4A: a recording with `spoken: true` in a notebook, or `<Note> (spoken).m4a`
// embedded at the end of a Markdown note.
//
// Privacy: the system voices on the device; nothing is sent by Inkstead.

import { textToSpeech } from '@kit.CoreSpeechKit';
import { fileIo } from '@kit.CoreFileKit';
import { InkLibrary } from 'libinkstead_ohos.so';
import { convertToAac, hasAudioDecoder } from '../audio/AudioDecoder';
import { ListenUtterance, ttsSpeed } from './NoteSpeaker';
import { PcmFormat, silence, wavOf } from './WavWriter';

/** Where the spoken version goes. */
export interface SpokenTarget {
  /** A notebook's id, or empty for a Markdown note. */
  notebookId: string;
  title: string;
  /** The Markdown note, when `notebookId` is empty. */
  notePath: string;
}

class Piece {
  format: PcmFormat | undefined = undefined;
  chunks: ArrayBuffer[] = [];
}

/** Synthesizes one piece to PCM without playing it. */
function synthesize(tag: string, person: number, text: string, speed: number): Promise<Piece> {
  return new Promise<Piece>((resolve, reject) => {
    const params: textToSpeech.CreateEngineParams = { language: tag, person: person, online: 1 };
    textToSpeech.createEngine(params).then((engine: textToSpeech.TextToSpeechEngine) => {
      const piece = new Piece();
      engine.setListener({
        onStart: (_id: string, response: textToSpeech.StartResponse) => {
          const f: PcmFormat = {
            sampleRate: response.sampleRate,
            sampleBit: response.sampleBit,
            channels: response.audioChannel
          };
          piece.format = f;
        },
        onData: (_id: string, audio: ArrayBuffer, _response: textToSpeech.SynthesisResponse) => {
          piece.chunks.push(audio.slice(0));
        },
        onComplete: () => {
          engine.shutdown();
          resolve(piece);
        },
        onStop: () => {
          engine.shutdown();
          resolve(piece);
        },
        onError: (_id: string, code: number, message: string) => {
          engine.shutdown();
          reject(new Error(`tts ${code}: ${message}`));
        }
      });
      const speak: textToSpeech.SpeakParams = {
        requestId: `w-${Date.now()}`,
        extraParams: { 'speed': ttsSpeed(speed), 'languageContext': tag, 'audioType': 'pcm', 'playType': 0 }
      };
      engine.speak(text, speak);
    }).catch((e: Error) => reject(e));
  });
}

/**
 * Writes the spoken version of `script` and hands it to the core. Returns the recording's id or the file's path.
 * `person(piece)` is the engine's voice for a piece (a conversation's two voices); 0, the default, when not given.
 */
export async function saveSpoken(lib: InkLibrary, script: ListenUtterance[], speed: number,
  language: (lang: string) => string, target: SpokenTarget, cacheDir: string,
  person?: (u: ListenUtterance) => number): Promise<string> {
  if (!hasAudioDecoder()) {
    throw new Error('This build cannot encode audio.');
  }
  let format: PcmFormat | undefined = undefined;
  const chunks: ArrayBuffer[] = [];
  for (const u of script) {
    const piece = await synthesize(language(u.lang), person !== undefined ? person(u) : 0, u.text, speed);
    if (piece.format === undefined) {
      continue;
    }
    if (format === undefined) {
      format = piece.format;
    } else if (piece.format.sampleRate !== format.sampleRate || piece.format.sampleBit !== format.sampleBit ||
      piece.format.channels !== format.channels) {
      // Voices of other formats can't be joined without resampling; they are left out.
      continue;
    }
    piece.chunks.forEach((c: ArrayBuffer) => chunks.push(c));
    chunks.push(silence(format, u.heading ? 600 : 250));
  }
  if (format === undefined || chunks.length === 0) {
    throw new Error('There is nothing to save.');
  }
  const stamp = Date.now();
  const wav = `${cacheDir}/spoken-${stamp}.wav`;
  const aac = `${cacheDir}/spoken-${stamp}.aac`;
  try {
    const file = fileIo.openSync(wav, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, wavOf(format, chunks));
    } finally {
      fileIo.closeSync(file);
    }
    await convertToAac(wav, aac, 64000);
    if (target.notebookId.length > 0) {
      return lib.importSpokenRecording(target.notebookId, aac, target.title).id;
    }
    return lib.saveSpokenForNote(target.notePath, aac);
  } finally {
    // Both files hold the note's text as audio, outside any encryption: each is removed, whatever
    // happened to the other, also when writing failed halfway.
    removeAll([wav, aac], (p: string) => fileIo.unlinkSync(p));
  }
}

/** Removes each of `paths` with `unlink`; one that is gone or fails doesn't keep the others. */
export function removeAll(paths: string[], unlink: (path: string) => void): void {
  for (const p of paths) {
    try {
      unlink(p);
    } catch (e) {
      // Already gone.
    }
  }
}
