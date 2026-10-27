// SPDX-License-Identifier: GPL-3.0-or-later

import { pad2, pad4 } from '../knowledge/Dates';

// Quick capture (ORG-14): the name of a captured note, and how the service card, the app
// shortcuts and deep links ask for one. Pure code, unit tested.

export const INBOX: string = 'Inbox';

/** "2026-10-25 14.32", the name a quick note gets (local time). */
export function captureName(ms: number): string {
  const d = new Date(ms);
  return `${pad4(d.getFullYear())}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())} ${pad2(d.getHours())}.` +
    pad2(d.getMinutes());
}

/** A free name in the Inbox: "2026-10-25 14.32", then "2026-10-25 14.32 (2)". */
export function uniqueCaptureName(base: string, taken: string[]): string {
  if (taken.indexOf(base) < 0) {
    return base;
  }
  let n = 2;
  while (taken.indexOf(`${base} (${n})`) >= 0) {
    n++;
  }
  return `${base} (${n})`;
}

/** What a launch asks for: a quick note, today's daily note, or nothing special. */
export class CaptureRequest {
  /** 'note' (type), 'notebook' (write), 'daily', 'tasks' or '' for a normal start. */
  kind: string;
  /** widget, lockscreen, shortcut or stylus (the manifest's capturedVia). */
  via: string;

  constructor(kind: string, via: string) {
    this.kind = kind;
    this.via = via;
  }
}

function param(url: string, name: string): string {
  const q = url.indexOf('?');
  if (q < 0) {
    return '';
  }
  for (const pair of url.substring(q + 1).split('&')) {
    const eq = pair.indexOf('=');
    if ((eq < 0 ? pair : pair.substring(0, eq)) === name) {
      return decodeURIComponent(eq < 0 ? '' : pair.substring(eq + 1));
    }
  }
  return '';
}

/**
 * Reads inkstead://capture?kind=note|notebook[&via=..], inkstead://daily and inkstead://tasks.
 * "write" and "type" are accepted as kinds too (the card's button names).
 */
export function parseCaptureUri(uri: string): CaptureRequest {
  const u = uri.trim();
  const lower = u.toLowerCase();
  if (lower.startsWith('inkstead://daily')) {
    return new CaptureRequest('daily', param(u, 'via').length > 0 ? param(u, 'via') : 'shortcut');
  }
  if (lower.startsWith('inkstead://tasks')) {
    return new CaptureRequest('tasks', 'shortcut');
  }
  if (lower.startsWith('inkstead://capture')) {
    return new CaptureRequest(normalizeKind(param(u, 'kind')), normalizeVia(param(u, 'via')));
  }
  return new CaptureRequest('', '');
}

/** 'write' -> 'notebook', 'type' -> 'note'; anything else is a typed note. */
export function normalizeKind(kind: string): string {
  const k = kind.trim().toLowerCase();
  if (k === 'notebook' || k === 'write' || k === 'pen' || k === 'ink') {
    return 'notebook';
  }
  if (k === 'daily' || k === 'today') {
    return 'daily';
  }
  return 'note';
}

export function normalizeVia(via: string): string {
  const v = via.trim().toLowerCase();
  return v === 'widget' || v === 'lockscreen' || v === 'stylus' ? v : 'shortcut';
}

/**
 * The request in a launch's parameters: the service card and the shortcuts put `capture`
 * ("note", "notebook", "daily") and `via` in want.parameters; a deep link puts its uri there.
 */
export function captureFromParams(capture: string, via: string, uri: string): CaptureRequest {
  if (capture.length > 0) {
    return new CaptureRequest(normalizeKind(capture), normalizeVia(via.length > 0 ? via : 'shortcut'));
  }
  if (uri.length > 0) {
    return parseCaptureUri(uri);
  }
  return new CaptureRequest('', '');
}

/** Default kind on this device: a notebook on tablets, a typed note on phones (ORG-14 settings). */
export function defaultCaptureKind(isTablet: boolean, setting: string): string {
  if (setting === 'note' || setting === 'notebook') {
    return setting;
  }
  return isTablet ? 'notebook' : 'note';
}
