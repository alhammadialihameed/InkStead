// SPDX-License-Identifier: GPL-3.0-or-later

// AUD-26 "Save as recording" on HarmonyOS: the PCM Core Speech Kit gives in `onData` is written
// as one WAV file (with a pause after each piece), which convertAudioToAac turns into AAC for the
// core. Pure, so the local tests run it.

/** The PCM format of the speech engine, from `onStart`. */
export interface PcmFormat {
  sampleRate: number;
  sampleBit: number;
  channels: number;
}

/** The 44-byte header of a PCM WAV holding `dataBytes`. */
export function wavHeader(f: PcmFormat, dataBytes: number): ArrayBuffer {
  const buf = new ArrayBuffer(44);
  const v = new DataView(buf);
  const ascii = (at: number, s: string) => {
    for (let i = 0; i < s.length; i++) {
      v.setUint8(at + i, s.charCodeAt(i));
    }
  };
  const blockAlign = f.channels * (f.sampleBit / 8);
  ascii(0, 'RIFF');
  v.setUint32(4, 36 + dataBytes, true);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  v.setUint32(16, 16, true);
  v.setUint16(20, 1, true);
  v.setUint16(22, f.channels, true);
  v.setUint32(24, f.sampleRate, true);
  v.setUint32(28, f.sampleRate * blockAlign, true);
  v.setUint16(32, blockAlign, true);
  v.setUint16(34, f.sampleBit, true);
  ascii(36, 'data');
  v.setUint32(40, dataBytes, true);
  return buf;
}

/** Silence of `ms` in format `f`. */
export function silence(f: PcmFormat, ms: number): ArrayBuffer {
  const frames = Math.round(f.sampleRate * ms / 1000);
  return new ArrayBuffer(frames * f.channels * (f.sampleBit / 8));
}

/** One WAV file of the chunks, in order. */
export function wavOf(f: PcmFormat, chunks: ArrayBuffer[]): ArrayBuffer {
  let size = 0;
  chunks.forEach((c: ArrayBuffer) => {
    size += c.byteLength;
  });
  const out = new Uint8Array(44 + size);
  out.set(new Uint8Array(wavHeader(f, size)), 0);
  let at = 44;
  chunks.forEach((c: ArrayBuffer) => {
    out.set(new Uint8Array(c), at);
    at += c.byteLength;
  });
  return out.buffer;
}
