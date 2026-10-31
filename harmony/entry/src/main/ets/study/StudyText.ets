// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { intl } from '@kit.LocalizationKit';
import { AppSettings } from '../common/AppSettings';
import { formatDateTime } from '../common/Format';
import { amount, intervalLabel, IntervalLabel } from './StudyFormat';

// The study screens' texts that are built in code: plurals, times until a card comes back and
// the day and time it does.

export function str(context: common.Context, r: Resource): string {
  try {
    return context.resourceManager.getStringSync(r.id);
  } catch (e) {
    return '';
  }
}

export function strArgs(context: common.Context, r: Resource, args: (string | number)[]): string {
  try {
    return context.resourceManager.getStringSync(r.id, ...args);
  } catch (e) {
    return '';
  }
}

export function plural(context: common.Context, r: Resource, n: number): string {
  try {
    return context.resourceManager.getPluralStringValueSync(r.id, n);
  } catch (e) {
    return `${n}`;
  }
}

/** "10 min", "2 d", "3 mo": how long until a card comes back. */
export function intervalText(context: common.Context, ms: number): string {
  const l: IntervalLabel = intervalLabel(ms);
  switch (l.unit) {
    case 'min':
      return strArgs(context, $r('app.string.study_min'), [l.value]);
    case 'h':
      return strArgs(context, $r('app.string.study_hours'), [l.value]);
    case 'd':
      return strArgs(context, $r('app.string.study_days_short'), [l.value]);
    case 'mo':
      return strArgs(context, $r('app.string.study_months_short'), [l.value]);
    default:
      return strArgs(context, $r('app.string.study_years_short'), [l.value.toFixed(1)]);
  }
}

/** A number for the statistics; "< 1" for a trace. */
export function amountText(context: common.Context, v: number): string {
  const s = amount(v);
  return s.length > 0 ? s : str(context, $r('app.string.study_less_than_one'));
}

function sameDay(a: Date, b: Date): boolean {
  return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
}

/** The locale for dates: the app's language, else the system's. */
export function studyLocale(): string {
  return AppSettings.localeTag();
}

/** The day and time a card comes back: "today at 14:00", "tomorrow at 9:00", or the date. */
export function whenDue(context: common.Context, ms: number): string {
  const at = new Date(ms);
  const now = new Date();
  const tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
  const locale = studyLocale();
  const options: intl.DateTimeOptions = { timeStyle: 'short' };
  const time = new intl.DateTimeFormat(locale, options).format(at);
  if (sameDay(at, now)) {
    return strArgs(context, $r('app.string.study_today_at'), [time]);
  }
  if (sameDay(at, tomorrow)) {
    return strArgs(context, $r('app.string.study_tomorrow_at'), [time]);
  }
  return formatDateTime(ms, locale);
}

/** "5 minutes ago", "yesterday": how long since a card was seen. */
export function agoText(ms: number): string {
  const minutes = Math.round((Date.now() - ms) / 60000);
  const options: intl.RelativeTimeFormatInputOptions = { numeric: 'auto' };
  const rtf = new intl.RelativeTimeFormat(studyLocale(), options);
  if (Math.abs(minutes) < 60) {
    return rtf.format(-Math.max(1, minutes), 'minute');
  }
  const hours = Math.round(minutes / 60);
  if (hours < 24) {
    return rtf.format(-hours, 'hour');
  }
  return rtf.format(-Math.round(hours / 24), 'day');
}
