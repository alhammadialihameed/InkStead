// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import inkstead, {
  IndexStatus,
  InkLibrary,
  InkPoint,
  ItemKind,
  MdSpan,
  NoteProperty,
  StrokeStyle
} from 'libinkstead_ohos.so';
import { StubLibrary, stubOutline } from './StubCore';
import { stubMarkdownHtml, stubMarkdownSpans, stubNoteProperties } from './StubMarkdown';

/** The core version, and whether it came from the native library. */
export interface CoreVersion {
  value: string;
  isNative: boolean;
}

/** Shown when the native core is not available. */
export const STUB_VERSION: string = '0.0.0';

/** Templates the stub offers; the core reports its own list. */
const STUB_TEMPLATES: string[] = ['blank', 'lined', 'dotted', 'grid'];

/**
 * The one place the app talks to the Rust core (core/crates/inkstead-ohos, loaded from
 * entry/libs/<abi>/libinkstead_ohos.so). When the library is not packaged the import resolves
 * to undefined, and the bridge falls back to the in-memory stub in StubCore.ets instead of failing.
 */
export function isNativeCore(): boolean {
  return inkstead !== undefined && typeof inkstead.coreVersion === 'function';
}

export function coreVersion(): CoreVersion {
  try {
    if (isNativeCore()) {
      return { value: inkstead.coreVersion(), isNative: true };
    }
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: coreVersion failed: %{public}s', JSON.stringify(e));
  }
  return { value: STUB_VERSION, isNative: false };
}

/** True when the packaged library has the M1 notebook API, not only the M0 functions. */
export function hasNativeInk(): boolean {
  return isNativeCore() && typeof inkstead.openLibrary === 'function' &&
    typeof inkstead.strokeOutline === 'function';
}

/** True when the packaged library has the M2 library, Markdown and search API. */
export function hasNativeLibrary(): boolean {
  return hasNativeInk() && typeof inkstead.markdownSpans === 'function' &&
    typeof inkstead.markdownHtml === 'function';
}

/** Days an item stays in the trash (ORG-05). */
export const TRASH_RETENTION_DAYS: number = 30;

let library: InkLibrary | undefined = undefined;
let nativeLibrary: boolean = false;
let rootPath: string = '';

/**
 * The library for this app, opened once. The native core keeps it in `path` (created when
 * missing) and its search index in `indexDir` (app-private, never inside the library); the stub
 * keeps everything in memory and starts with a few sample notes. If the native library fails to
 * open, the stub is used so the app stays usable, and the failure is logged. A native build
 * without the M2 API also gets the stub.
 */
export function openInkLibrary(path: string, indexDir: string): InkLibrary {
  if (library !== undefined) {
    return library;
  }
  if (hasNativeLibrary()) {
    try {
      const lib = inkstead.openLibrary(path);
      library = lib;
      nativeLibrary = true;
      rootPath = path;
      try {
        if (!fs.accessSync(indexDir)) {
          fs.mkdirSync(indexDir, true);
        }
        lib.attachIndex(indexDir);
      } catch (e) {
        hilog.error(0x0000, 'Inkstead', 'core: attachIndex failed: %{public}s', JSON.stringify(e));
      }
      try {
        lib.purgeTrash(TRASH_RETENTION_DAYS);
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'core: purgeTrash failed: %{public}s', JSON.stringify(e));
      }
      return lib;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'core: openLibrary failed: %{public}s', JSON.stringify(e));
    }
  }
  library = StubLibrary.withSamples();
  return library;
}

/** The library in the app's files folder (filesDir/library), index in filesDir/index. */
export function appLibrary(context: common.Context): InkLibrary {
  return openInkLibrary(`${context.filesDir}/library`, `${context.filesDir}/index`);
}

/** Whether the library is the native one (files on disk) or the in-memory stub. */
export function isNativeLibrary(): boolean {
  return nativeLibrary;
}

/** Folder of the open library on disk, '' for the stub. */
export function libraryRootPath(): string {
  return rootPath;
}

/** Brings the index up to date (on open and on return to the app). Never throws. */
export function refreshIndex(lib: InkLibrary): IndexStatus {
  try {
    return lib.reindex();
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'core: reindex failed: %{public}s', JSON.stringify(e));
    return { indexed: 0, total: 0, ready: false };
  }
}

/** 'InlineCode', 'inline_code' and 'inlinecode' all become 'inlinecode'. */
export function normalizeKind(kind: string): string {
  return kind.replace(/[_\-\s]/g, '').toLowerCase();
}

/** Item kind as the app compares it, whatever case the native enum uses. */
export function itemKindOf(kind: string): ItemKind {
  const k = normalizeKind(kind);
  if (k === 'folder' || k === 'notebook' || k === 'note') {
    return k as ItemKind;
  }
  return 'file';
}

/** Spans for source and live styling, kinds normalized (see normalizeKind). */
export function markdownSpans(text: string): MdSpan[] {
  if (nativeLibrary) {
    try {
      return inkstead.markdownSpans(text).map((s: MdSpan): MdSpan => {
        return { start: s.start, end: s.end, kind: normalizeKind(s.kind), level: s.level };
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: markdownSpans failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubMarkdownSpans(text);
}

/** The reading view body for a note. */
export function markdownHtml(text: string, notePath: string): string {
  if (nativeLibrary) {
    try {
      return inkstead.markdownHtml(text, notePath);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: markdownHtml failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubMarkdownHtml(text);
}

export function noteProperties(text: string): NoteProperty[] {
  if (nativeLibrary) {
    try {
      return inkstead.noteProperties(text);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: noteProperties failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubNoteProperties(text);
}

/** The message of an error thrown by the core or the stub, for logs and toasts. */
export function errorText(e: Object): string {
  if (e instanceof Error) {
    return e.message;
  }
  return JSON.stringify(e);
}

/** Outline polygon of the stroke so far, for the live (wet) stroke. */
export function strokeOutline(style: StrokeStyle, points: InkPoint[]): number[] {
  if (hasNativeInk()) {
    try {
      return inkstead.strokeOutline(style, points);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: strokeOutline failed: %{public}s', JSON.stringify(e));
    }
  }
  return stubOutline(style, points);
}

export function builtinTemplates(): string[] {
  if (hasNativeInk() && typeof inkstead.builtinTemplates === 'function') {
    try {
      return inkstead.builtinTemplates();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'core: builtinTemplates failed: %{public}s', JSON.stringify(e));
    }
  }
  return STUB_TEMPLATES;
}
