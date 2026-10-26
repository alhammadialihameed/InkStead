// SPDX-License-Identifier: GPL-3.0-or-later

import { intl } from '@kit.LocalizationKit';
import { LengthMetrics } from '@kit.ArkUI';

export { firstStrongIsRtl, folderOf, isolate, lastSegment, naturalCompare, SnippetRun, snippetRuns } from './TextUtil';

/** A date in the app's language, for example "Oct 25, 2026". */
export function formatDate(ms: number, locale: string): string {
  try {
    const options: intl.DateTimeOptions = { dateStyle: 'medium' };
    return new intl.DateTimeFormat(locale, options).format(new Date(ms));
  } catch (e) {
    return new Date(ms).toLocaleDateString();
  }
}

/** A date and time in the app's language. */
export function formatDateTime(ms: number, locale: string): string {
  try {
    const options: intl.DateTimeOptions = { dateStyle: 'medium', timeStyle: 'short' };
    return new intl.DateTimeFormat(locale, options).format(new Date(ms));
  } catch (e) {
    return new Date(ms).toLocaleString();
  }
}

/** Bytes as "820 B", "14 KB", "3.2 MB" with the locale's digits and separators. */
export function formatSize(bytes: number, locale: string): string {
  const units: string[] = ['B', 'KB', 'MB', 'GB'];
  let value = bytes;
  let unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  const digits = unit === 0 || value >= 10 ? 0 : 1;
  try {
    const options: intl.NumberOptions = { maximumFractionDigits: digits, minimumFractionDigits: digits };
    return `${new intl.NumberFormat(locale, options).format(value)} ${units[unit]}`;
  } catch (e) {
    return `${value.toFixed(digits)} ${units[unit]}`;
  }
}

/** Padding or margin by start and end, so it mirrors in right-to-left layouts. */
export function edges(start: number, end: number, top: number, bottom: number): LocalizedPadding {
  return {
    start: LengthMetrics.vp(start),
    end: LengthMetrics.vp(end),
    top: LengthMetrics.vp(top),
    bottom: LengthMetrics.vp(bottom)
  };
}
