// SPDX-License-Identifier: GPL-3.0-or-later

import inkstead, { SpeechJobInput } from 'libinkstead_ohos.so';
import { PeaksLoader } from './AudioDecodeModel';

// Audio decoding through the native library, which drives the system codecs (AVSource, AVDemuxer
// and AudioCodec): PCM for transcription, waveform bars, and imports converted to AAC. ArkTS has
// no decoder of its own. With the stub core or an older native library none of it is there.

/** Whether the native library can decode audio. */
export function hasAudioDecoder(): boolean {
  return inkstead !== undefined && typeof inkstead.decodeAudio === 'function' &&
    typeof inkstead.audioPeaks === 'function' && typeof inkstead.convertAudioToAac === 'function';
}

/** Decodes a transcription job's audio into the PCM file the core names. */
export function decodeForSpeech(input: SpeechJobInput): Promise<number> {
  return inkstead.decodeAudio(input.audioFile, input.fromMs, input.sampleRate, input.pcmFile);
}

/** Converts a picked file to AAC in ADTS, which the core imports. */
export function convertToAac(input: string, output: string, bitrate: number): Promise<number> {
  return inkstead.convertAudioToAac(input, output, bitrate);
}

/** The waveform loader, or null without a decoder. */
export function peaksLoader(): PeaksLoader | null {
  if (!hasAudioDecoder()) {
    return null;
  }
  return (path: string, count: number) => inkstead.audioPeaks(path, count);
}
