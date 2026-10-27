// SPDX-License-Identifier: GPL-3.0-or-later

import { LayerInfo } from './CanvasApi';

// What the layers panel (PEN-20) shows: live layers top to bottom, the eye's three states, the
// "Deleted layers" list for 30 days, and which actions apply. Pure code, tested in Node.

/** PEN-20 / Q-PEN-6. */
export const MAX_LAYERS = 64;
/** Deleted layers can be restored this long. */
export const LAYER_RETENTION_DAYS = 30;
const DAY_MS = 24 * 60 * 60 * 1000;

export type EyeState = 'open' | 'half' | 'closed';

export function isDeleted(l: LayerInfo): boolean {
  return l.deletedAtMs !== undefined && l.deletedAtMs !== null;
}

function byOrderDesc(a: LayerInfo, b: LayerInfo): number {
  if (a.order !== b.order) {
    return a.order > b.order ? -1 : 1;
  }
  return a.id < b.id ? -1 : 1;
}

/** Live layers, top first (the highest order key is on top). */
export function liveLayers(layers: LayerInfo[]): LayerInfo[] {
  return layers.filter((l: LayerInfo) => !isDeleted(l)).sort(byOrderDesc);
}

/** Deleted layers that can still be restored, most recent first. */
export function deletedLayers(layers: LayerInfo[], nowMs: number): LayerInfo[] {
  return layers.filter((l: LayerInfo) => isDeleted(l) &&
    nowMs - (l.deletedAtMs as number) < LAYER_RETENTION_DAYS * DAY_MS)
    .sort((a: LayerInfo, b: LayerInfo) => (b.deletedAtMs as number) - (a.deletedAtMs as number));
}

/** Days left before a deleted layer goes for good, at least 0. */
export function daysLeft(l: LayerInfo, nowMs: number): number {
  if (!isDeleted(l)) {
    return LAYER_RETENTION_DAYS;
  }
  const left = LAYER_RETENTION_DAYS * DAY_MS - (nowMs - (l.deletedAtMs as number));
  return Math.max(0, Math.ceil(left / DAY_MS));
}

/** Closed when hidden everywhere, half-open when hidden on this page only (PEN-20 step 9). */
export function eyeState(l: LayerInfo): EyeState {
  if (!l.visible) {
    return 'closed';
  }
  return l.hiddenOnPage ? 'half' : 'open';
}

export function canAddLayer(layers: LayerInfo[]): boolean {
  return liveLayers(layers).length < MAX_LAYERS;
}

/** Merge down needs a live layer below. */
export function canMergeDown(layers: LayerInfo[], id: string): boolean {
  const live = liveLayers(layers);
  const at = live.findIndex((l: LayerInfo) => l.id === id);
  return at >= 0 && at + 1 < live.length;
}

/** The last live layer cannot be deleted: a notebook always has one. */
export function canDelete(layers: LayerInfo[]): boolean {
  return liveLayers(layers).length > 1;
}

/** The layer new ink goes into: the active one if it is still live, else the top one. */
export function activeLayerOf(layers: LayerInfo[], wanted: string): string {
  const live = liveLayers(layers);
  if (live.find((l: LayerInfo) => l.id === wanted) !== undefined) {
    return wanted;
  }
  return live.length > 0 ? live[0].id : '';
}

/**
 * The top visible layer, for "write somewhere visible" when the active layer is hidden (PEN-20
 * edge case). '' when every layer is hidden or locked.
 */
export function topWritableLayer(layers: LayerInfo[]): string {
  const live = liveLayers(layers);
  const found = live.find((l: LayerInfo) => l.visible && !l.hiddenOnPage && !l.locked);
  return found === undefined ? '' : found.id;
}

/** "Show only this layer" (long press on the eye): every other layer hidden. */
export function soloLayers(layers: LayerInfo[], id: string): LayerInfo[] {
  return liveLayers(layers).map((l: LayerInfo): LayerInfo => {
    return {
      id: l.id,
      name: l.name,
      order: l.order,
      visible: l.id === id,
      locked: l.locked,
      opacity: l.opacity,
      hiddenOnPage: l.hiddenOnPage,
      deletedAtMs: l.deletedAtMs
    };
  }).filter((l: LayerInfo, i: number) => l.visible !== liveLayers(layers)[i].visible);
}

/** A copy of a layer with some fields changed, for updateLayer. */
export function withLayer(l: LayerInfo, name: string, visible: boolean, locked: boolean, opacity: number): LayerInfo {
  return {
    id: l.id,
    name: name,
    order: l.order,
    visible: visible,
    locked: locked,
    opacity: Math.max(0, Math.min(1, opacity)),
    hiddenOnPage: l.hiddenOnPage,
    deletedAtMs: l.deletedAtMs
  };
}

/** "Layer N" with the first N not taken, in the person's language through `format`. */
export function nextLayerName(layers: LayerInfo[], format: (n: number) => string): string {
  const names = new Set<string>(liveLayers(layers).map((l: LayerInfo) => l.name));
  let n = liveLayers(layers).length + 1;
  while (names.has(format(n))) {
    n++;
  }
  return format(n);
}
