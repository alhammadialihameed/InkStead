// SPDX-License-Identifier: GPL-3.0-or-later

// The decisions around audio decoding, which the native library does with the system codecs
// (AudioDecoder.ets): which imports are kept as they are, where a job's PCM comes from, and
// waveform bars that load once per voice note. Nothing here needs a kit, so the local unit tests
// run all of it.

/** Imported files the core keeps as they are (AAC-LC in MP4 or ADTS); the rest is converted. */
export const KEPT_IMPORT_TYPES: string[] = ['m4a', 'aac', 'mp4', 'm4b'];

/** Bars in a voice note's waveform. */
export const VOICE_BARS = 28;

/** Whether the core takes a picked file as it is, from its name. */
export function keptAsIs(name: string): boolean {
  const dot = name.lastIndexOf('.');
  return dot > 0 && KEPT_IMPORT_TYPES.includes(name.substring(dot + 1).toLowerCase());
}

/** The file a picked recording is converted into, next to the copy. */
export function convertedPath(copy: string): string {
  return `${copy}.aac`;
}

/** Where a transcription job's PCM comes from: what the recorder kept, the decoder, or nowhere. */
export type PcmSource = 'kept' | 'decode' | 'none';

export function pcmSource(keptPcm: string, canDecode: boolean): PcmSource {
  if (keptPcm.length > 0) {
    return 'kept';
  }
  return canDecode ? 'decode' : 'none';
}

/** Bar heights from an id while the audio is read, or when it cannot be: the same each time. */
export function placeholderBars(id: string, count: number): number[] {
  const out: number[] = [];
  let seed = 0;
  for (let i = 0; i < id.length; i++) {
    seed = (seed * 31 + id.charCodeAt(i)) % 100003;
  }
  for (let i = 0; i < count; i++) {
    seed = (seed * 1103 + 12345) % 100003;
    out.push(0.25 + (seed % 1000) / 1333);
  }
  return out;
}

/** Reads `count` bar heights from an audio file. */
export type PeaksLoader = (path: string, count: number) => Promise<number[]>;

/**
 * Waveform bars by id: read once with the loader, placeholders until then and when reading
 * fails. `onLoaded` runs after each read so the screen draws again.
 */
export class WaveformCache {
  private bars: Map<string, number[]> = new Map<string, number[]>();
  private loading: Set<string> = new Set<string>();
  private loader: PeaksLoader | null;
  private count: number;
  onLoaded: (id: string) => void = () => {
  };

  constructor(loader: PeaksLoader | null, count: number) {
    this.loader = loader;
    this.count = count;
  }

  /** The bars for `id`; starts reading `path` the first time. */
  get(id: string, path: string): number[] {
    const found = this.bars.get(id);
    if (found !== undefined) {
      return found;
    }
    const loader = this.loader;
    if (loader !== null && path.length > 0 && !this.loading.has(id)) {
      this.loading.add(id);
      loader(path, this.count).then((read: number[]) => {
        this.bars.set(id, read.length === this.count ? read : placeholderBars(id, this.count));
      }).catch(() => {
        this.bars.set(id, placeholderBars(id, this.count));
      }).finally(() => {
        this.loading.delete(id);
        this.onLoaded(id);
      });
    }
    return placeholderBars(id, this.count);
  }

  /** Whether the bars for `id` came from the loader or its fallback. */
  has(id: string): boolean {
    return this.bars.has(id);
  }
}
