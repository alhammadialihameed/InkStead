// SPDX-License-Identifier: GPL-3.0-or-later

// Crash reporting without tracking (PLT-14, M9): the rules the app keeps itself. The core keeps
// the reports, cleans every text in them and sends them (CrashCenter.ets). No Kit imports, so
// the rules are tested with hypium.

export const CRASH_SETTING_KEY: string = 'privacy.crashReports';
export const CRASH_ENDPOINT_KEY: string = 'privacy.crashReports.endpoint';
/** Bumped when the prompt on this launch is due. */
export const CRASH_PROMPT_KEY: string = 'inkstead.crashPrompt';
/** A crash this soon after launch counts towards safe mode. */
export const EARLY_MS: number = 10000;
export const MAX_FRAMES: number = 120;
export const PENDING_PREFIX: string = 'pending-';

/** `never`, `ask` (the default) or `always`. */
export type CrashSettingValue = 'never' | 'ask' | 'always';

export const CRASH_SETTINGS: CrashSettingValue[] = ['never', 'ask', 'always'];

/** Anything unknown is `ask`, so a damaged value never sends on its own. */
export function parseCrashSetting(value: string | null | undefined): CrashSettingValue {
  const v = (value ?? '').trim();
  if (v === 'never' || v === 'always') {
    return v;
  }
  return 'ask';
}

/** Where a report goes: `inkstead`, `email` or `custom` (a GlitchTip or Sentry DSN). */
export class CrashTarget {
  kind: string = 'inkstead';
  address: string = '';

  constructor(kind: string, address: string) {
    this.kind = kind;
    this.address = address;
  }
}

/** Stored as `inkstead`, `mailto:<address>` or the DSN, as in the core. */
export function parseTarget(value: string | null | undefined): CrashTarget {
  const v = (value ?? '').trim();
  if (v.startsWith('mailto:')) {
    return new CrashTarget('email', v.substring(7).trim());
  }
  if (v === 'email') {
    return new CrashTarget('email', '');
  }
  if (v.startsWith('https://') || v.startsWith('http://')) {
    return new CrashTarget('custom', v);
  }
  return new CrashTarget('inkstead', '');
}

export function targetValue(t: CrashTarget): string {
  const a = t.address.trim();
  if (t.kind === 'email') {
    return `mailto:${a}`;
  }
  if (t.kind === 'custom') {
    return a;
  }
  return 'inkstead';
}

const DSN: RegExp = new RegExp('^https?://[^@/\\s]+@[^/\\s]+(/[^\\s]*)?/[A-Za-z0-9]+/?$');

/** A DSN for a custom server; an address, or none, by email. */
export function targetValid(t: CrashTarget): boolean {
  const a = t.address.trim();
  if (t.kind === 'email') {
    return a.length === 0 || a.indexOf('@') > 0;
  }
  if (t.kind === 'custom') {
    return DSN.test(a);
  }
  return true;
}

export class PromptAnswer {
  setting: CrashSettingValue;
  send: boolean;

  constructor(setting: CrashSettingValue, send: boolean) {
    this.setting = setting;
    this.send = send;
  }
}

/** "Always send from now on" only counts with Send; Not now sends nothing and keeps the setting. */
export function promptAnswer(current: CrashSettingValue, send: boolean, alwaysTicked: boolean): PromptAnswer {
  return send && alwaysTicked ? new PromptAnswer('always', true) : new PromptAnswer(current, send);
}

/** A crash the app caught or found, before the core cleaned it. */
export class CaughtCrash {
  /** `arkts-error`, `app-crash`, `app-freeze`. */
  kind: string;
  type: string;
  message: string;
  frames: string[];
  createdMs: number;
  early: boolean;

  constructor(kind: string, type: string, message: string, frames: string[], createdMs: number, early: boolean) {
    this.kind = kind;
    this.type = type;
    this.message = message;
    this.frames = frames;
    this.createdMs = createdMs;
    this.early = early;
  }
}

function oneLine(s: string): string {
  return s.replace(new RegExp('[\\r\\n]', 'g'), ' ');
}

/**
 * A crash caught without the core, as a small file (`pending-<ms>.txt`) until a core can take
 * it. Lines: kind, type, message, created ms, early (`1`/`0`), then one frame per line.
 */
export function encodePending(c: CaughtCrash): string {
  const lines: string[] = [oneLine(c.kind), oneLine(c.type), oneLine(c.message.substring(0, 2000)), `${c.createdMs}`,
    c.early ? '1' : '0'];
  for (const f of c.frames.slice(0, MAX_FRAMES)) {
    lines.push(oneLine(f.substring(0, 500)));
  }
  return lines.join('\n') + '\n';
}

export function decodePending(text: string): CaughtCrash | undefined {
  const lines = text.split('\n');
  if (lines.length < 5) {
    return undefined;
  }
  const created = Number(lines[3]);
  if (lines[3].length === 0 || isNaN(created)) {
    return undefined;
  }
  const frames = lines.slice(5).filter((l: string) => l.trim().length > 0);
  return new CaughtCrash(lines[0], lines[1], lines[2], frames, created, lines[4] === '1');
}

/**
 * The kind prefix for a crash the system reported, from its process: '' for the app itself
 * (`org.inkstead.app`), `widgets:` for the service card's process (`org.inkstead.app:form`),
 * and `<name>:` for any other extension process. The core tags the report with it.
 */
export function processPrefix(processName: string | undefined, bundleName: string): string {
  if (processName === undefined || processName.length === 0 || processName === bundleName ||
    !processName.startsWith(`${bundleName}:`)) {
    return '';
  }
  const name = processName.substring(bundleName.length + 1).replace(new RegExp('[^A-Za-z0-9_-]', 'g'), '');
  if (name.length === 0) {
    return '';
  }
  return name === 'form' ? 'widgets:' : `${name}:`;
}

/**
 * Whether a crash the system reported is one errorManager kept already: an ArkTS error
 * (`JsError`) in the app's own process. The card's process has no errorManager.
 */
export function keptByErrorManager(crashType: string | undefined, prefix: string): boolean {
  return crashType === 'JsError' && prefix.length === 0;
}

/** An ArkTS stack (`Error.stack`) as frames, newest first. */
export function stackFrames(stack: string | undefined): string[] {
  if (stack === undefined) {
    return [];
  }
  return stack.split('\n')
    .map((l: string) => l.trim())
    .filter((l: string) => l.length > 0)
    .slice(0, MAX_FRAMES);
}

/** One native frame of a hiAppEvent crash: `{ pc, symbol, file, offset, buildId }`. */
export interface NativeFrame {
  pc?: string;
  symbol?: string;
  file?: string;
  offset?: number;
  buildId?: string;
}

/** Native frames as text: the library's base name, never its path. */
export function nativeFrames(frames: NativeFrame[]): string[] {
  const out: string[] = [];
  for (const f of frames.slice(0, MAX_FRAMES)) {
    const file = (f.file ?? '?').split('/').pop() ?? '?';
    const symbol = f.symbol !== undefined && f.symbol.length > 0 ? ` ${f.symbol}+${f.offset ?? 0}` : '';
    out.push(`#${out.length} pc ${f.pc ?? '?'} ${file}${symbol}`);
  }
  return out;
}

/**
 * The libraries of native frames as image lines for the core (debug_meta, crash/images.rs):
 * name and GNU build id, each once. The frames' addresses are relative to them, so the server
 * finds the kept library by its id. A frame without a build id gives no line.
 */
export function nativeImages(frames: NativeFrame[]): string[] {
  const out: string[] = [];
  for (const f of frames.slice(0, MAX_FRAMES)) {
    const file = (f.file ?? '').split('/').pop() ?? '';
    const id = (f.buildId ?? '').toLowerCase();
    if (file.length === 0 || !/^[0-9a-f]{8,80}$/.test(id)) {
      continue;
    }
    const line = `image type=elf code_id=${id} file=${file}`;
    if (out.indexOf(line) < 0) {
      out.push(line);
    }
  }
  return out;
}

/**
 * The image line of a release's ArkTS source maps: the core turns the release into the id that
 * scripts/collect-symbols.sh keeps hvigor's sourceMaps.map under (tools/symbols/debug_id.py).
 */
export function sourcemapImage(versionName: string, versionCode: number): string {
  return `image type=sourcemap release=${versionName}+${versionCode} file=entry`;
}

/**
 * Safe mode (PLT-14): after two launches in a row that didn't live 10 seconds. Set once at
 * launch, before the library opens; read by tab restore, the AI and sync.
 */
export class SafeMode {
  static active: boolean = false;
}
