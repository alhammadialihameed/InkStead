// SPDX-License-Identifier: GPL-3.0-or-later

// Calendar arithmetic and Moment-style formatting for the knowledge screens. Pure functions on
// local dates ("YYYY-MM-DD"), so they run in the unit tests as well. The core formats dates
// for templates and daily notes with format_date; formatMoment below is the same token set for
// the stub and for labels the app draws itself. Month and day names in English, Dutch and
// Arabic; files always keep ISO dates.

const MONTHS_EN: string[] = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September',
  'October', 'November', 'December'];
const MONTHS_NL: string[] = ['januari', 'februari', 'maart', 'april', 'mei', 'juni', 'juli', 'augustus', 'september',
  'oktober', 'november', 'december'];
const MONTHS_AR: string[] = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر',
  'أكتوبر', 'نوفمبر', 'ديسمبر'];
const MONTHS_SHORT_EN: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const MONTHS_SHORT_NL: string[] = ['jan.', 'feb.', 'mrt.', 'apr.', 'mei', 'jun.', 'jul.', 'aug.', 'sep.', 'okt.', 'nov.',
  'dec.'];

const DAYS_EN: string[] = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const DAYS_NL: string[] = ['zondag', 'maandag', 'dinsdag', 'woensdag', 'donderdag', 'vrijdag', 'zaterdag'];
const DAYS_AR: string[] = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
const DAYS_SHORT_EN: string[] = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const DAYS_SHORT_NL: string[] = ['zo.', 'ma.', 'di.', 'wo.', 'do.', 'vr.', 'za.'];
const DAYS_MIN_EN: string[] = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
const DAYS_MIN_NL: string[] = ['zo', 'ma', 'di', 'wo', 'do', 'vr', 'za'];
const DAYS_MIN_AR: string[] = ['ح', 'ن', 'ث', 'ر', 'خ', 'ج', 'س'];

/** The English three-letter day names calendar.txt uses in the file, whatever the app language. */
export const FILE_DAY_NAMES: string[] = DAYS_SHORT_EN;

/** 'nl-NL' -> 'nl'; anything not Dutch or Arabic is English. */
export function langOf(tag: string): string {
  const t = tag.toLowerCase();
  if (t.startsWith('nl')) {
    return 'nl';
  }
  if (t.startsWith('ar')) {
    return 'ar';
  }
  return 'en';
}

export function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

export function pad4(n: number): string {
  const s = `${Math.abs(n)}`;
  return (n < 0 ? '-' : '') + '0000'.substring(s.length) + s;
}

/** Local date of a Date as "YYYY-MM-DD". */
export function isoOf(d: Date): string {
  return `${pad4(d.getFullYear())}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}

/** Local date of a time in ms. */
export function isoOfMs(ms: number): string {
  return isoOf(new Date(ms));
}

/** "HH:MM" of a time in ms, local. */
export function timeOfMs(ms: number): string {
  const d = new Date(ms);
  return `${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

const ISO_RE = /^(\d{4})-(\d{2})-(\d{2})$/;

export function isIsoDate(s: string): boolean {
  const m = ISO_RE.exec(s);
  if (m === null) {
    return false;
  }
  const d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
  return d.getMonth() === Number(m[2]) - 1 && d.getDate() === Number(m[3]);
}

/** Local midnight of "YYYY-MM-DD", or undefined. */
export function parseIso(s: string): Date | undefined {
  const m = ISO_RE.exec(s.trim());
  if (m === null) {
    return undefined;
  }
  const d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]));
  if (d.getMonth() !== Number(m[2]) - 1) {
    return undefined;
  }
  return d;
}

/** Local time in ms of a date and an optional "HH:MM"; NaN when the date is invalid. */
export function msOf(date: string, time: string): number {
  const d = parseIso(date);
  if (d === undefined) {
    return NaN;
  }
  const t = /^(\d{1,2}):(\d{2})$/.exec(time.trim());
  if (t !== null) {
    d.setHours(Number(t[1]), Number(t[2]), 0, 0);
  }
  return d.getTime();
}

export function addDays(iso: string, n: number): string {
  const d = parseIso(iso);
  if (d === undefined) {
    return iso;
  }
  d.setDate(d.getDate() + n);
  return isoOf(d);
}

/** Adds months, keeping the day where it exists (Jan 31 + 1 month = Feb 28 or 29). */
export function addMonths(iso: string, n: number): string {
  const d = parseIso(iso);
  if (d === undefined) {
    return iso;
  }
  const day = d.getDate();
  d.setDate(1);
  d.setMonth(d.getMonth() + n);
  const last = daysInMonth(d.getFullYear(), d.getMonth() + 1);
  d.setDate(Math.min(day, last));
  return isoOf(d);
}

/** Whole days from a to b (b - a), both "YYYY-MM-DD". */
export function daysBetween(a: string, b: string): number {
  const da = parseIso(a);
  const db = parseIso(b);
  if (da === undefined || db === undefined) {
    return NaN;
  }
  const ua = Date.UTC(da.getFullYear(), da.getMonth(), da.getDate());
  const ub = Date.UTC(db.getFullYear(), db.getMonth(), db.getDate());
  return Math.round((ub - ua) / 86400000);
}

export function daysInMonth(year: number, month: number): number {
  return new Date(year, month, 0).getDate();
}

/** 0 Sunday .. 6 Saturday. */
export function weekdayOf(iso: string): number {
  const d = parseIso(iso);
  return d === undefined ? 0 : d.getDay();
}

/** ISO 8601 week number and its year. */
export class IsoWeek {
  year: number;
  week: number;

  constructor(year: number, week: number) {
    this.year = year;
    this.week = week;
  }
}

export function isoWeekOf(iso: string): IsoWeek {
  const d = parseIso(iso);
  if (d === undefined) {
    return new IsoWeek(0, 0);
  }
  const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
  const day = t.getUTCDay() === 0 ? 7 : t.getUTCDay();
  t.setUTCDate(t.getUTCDate() + 4 - day);
  const yearStart = Date.UTC(t.getUTCFullYear(), 0, 1);
  const week = Math.ceil(((t.getTime() - yearStart) / 86400000 + 1) / 7);
  return new IsoWeek(t.getUTCFullYear(), week);
}

/** "YYYY-MM" of a date. */
export function monthOf(iso: string): string {
  return iso.substring(0, 7);
}

export function addMonthToMonth(month: string, n: number): string {
  return monthOf(addMonths(`${month}-01`, n));
}

/**
 * The days of a month view: whole weeks starting on `firstDay` (0 Sunday, 1 Monday, 6 Saturday).
 * Days outside the month are ''. Right-to-left layouts mirror the grid themselves (the Grid
 * follows the layout direction), so the order here is always the reading order of the week.
 */
export function monthCells(month: string, firstDay: number): string[] {
  const m = /^(\d{4})-(\d{2})$/.exec(month);
  if (m === null) {
    return [];
  }
  const year = Number(m[1]);
  const mon = Number(m[2]);
  const first = new Date(year, mon - 1, 1).getDay();
  const lead = (first - firstDay + 7) % 7;
  const count = daysInMonth(year, mon);
  const cells: string[] = [];
  for (let i = 0; i < lead; i++) {
    cells.push('');
  }
  for (let d = 1; d <= count; d++) {
    cells.push(`${month}-${pad2(d)}`);
  }
  while (cells.length % 7 !== 0) {
    cells.push('');
  }
  return cells;
}

/** The seven weekday indexes (0 Sunday) in display order from `firstDay`. */
export function weekOrder(firstDay: number): number[] {
  const out: number[] = [];
  for (let i = 0; i < 7; i++) {
    out.push((firstDay + i) % 7);
  }
  return out;
}

/** First day of the week for a locale: Sunday for en-US, Saturday for most Arabic regions, else Monday. */
export function firstDayFor(locale: string): number {
  const l = locale.toLowerCase();
  if (l === 'en' || l.startsWith('en-us') || l.startsWith('en-ca') || l.endsWith('-us')) {
    return 0;
  }
  if (l.startsWith('ar')) {
    return l.indexOf('-ma') >= 0 || l.indexOf('-tn') >= 0 ? 1 : 6;
  }
  return 1;
}

/** The Monday (or `firstDay`) that starts the week of a date. */
export function startOfWeek(iso: string, firstDay: number): string {
  const wd = weekdayOf(iso);
  return addDays(iso, -((wd - firstDay + 7) % 7));
}

export function monthName(lang: string, month: number, short: boolean): string {
  const i = Math.max(0, Math.min(11, month - 1));
  switch (langOf(lang)) {
    case 'nl':
      return short ? MONTHS_SHORT_NL[i] : MONTHS_NL[i];
    case 'ar':
      return MONTHS_AR[i];
    default:
      return short ? MONTHS_SHORT_EN[i] : MONTHS_EN[i];
  }
}

/** style: 'full', 'short' or 'min'. */
export function dayName(lang: string, weekday: number, style: string): string {
  const i = ((weekday % 7) + 7) % 7;
  const l = langOf(lang);
  if (style === 'min') {
    return l === 'nl' ? DAYS_MIN_NL[i] : l === 'ar' ? DAYS_MIN_AR[i] : DAYS_MIN_EN[i];
  }
  if (style === 'short') {
    return l === 'nl' ? DAYS_SHORT_NL[i] : l === 'ar' ? DAYS_AR[i] : DAYS_SHORT_EN[i];
  }
  return l === 'nl' ? DAYS_NL[i] : l === 'ar' ? DAYS_AR[i] : DAYS_EN[i];
}

const EASTERN_DIGITS: string[] = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

/** Western digits to Eastern Arabic ones (setting "Digits in Arabic"). */
export function easternDigits(s: string): string {
  return s.replace(/[0-9]/g, (c: string) => EASTERN_DIGITS[Number(c)]);
}

function ordinal(n: number, lang: string): string {
  const l = langOf(lang);
  if (l === 'nl') {
    return `${n}e`;
  }
  if (l === 'ar') {
    return `${n}`;
  }
  const rem100 = n % 100;
  if (rem100 >= 11 && rem100 <= 13) {
    return `${n}th`;
  }
  switch (n % 10) {
    case 1:
      return `${n}st`;
    case 2:
      return `${n}nd`;
    case 3:
      return `${n}rd`;
    default:
      return `${n}th`;
  }
}

function meridiem(hour: number, lang: string, upper: boolean): string {
  if (langOf(lang) === 'ar') {
    return hour < 12 ? 'ص' : 'م';
  }
  const s = hour < 12 ? 'am' : 'pm';
  return upper ? s.toUpperCase() : s;
}

// Longest tokens first, so MMMM wins over MM and M.
const TOKENS: string[] = ['YYYY', 'gggg', 'GGGG', 'MMMM', 'MMM', 'dddd', 'ddd', 'YY', 'MM', 'DD', 'Do', 'dd', 'HH',
  'hh', 'mm', 'ss', 'WW', 'M', 'D', 'd', 'H', 'h', 'm', 's', 'A', 'a', 'W', 'Q', 'X'];

function tokenValue(token: string, d: Date, lang: string): string {
  const iso = isoOf(d);
  switch (token) {
    case 'YYYY':
      return pad4(d.getFullYear());
    case 'YY':
      return pad2(d.getFullYear() % 100);
    case 'gggg':
    case 'GGGG':
      return pad4(isoWeekOf(iso).year);
    case 'MMMM':
      return monthName(lang, d.getMonth() + 1, false);
    case 'MMM':
      return monthName(lang, d.getMonth() + 1, true);
    case 'MM':
      return pad2(d.getMonth() + 1);
    case 'M':
      return `${d.getMonth() + 1}`;
    case 'DD':
      return pad2(d.getDate());
    case 'D':
      return `${d.getDate()}`;
    case 'Do':
      return ordinal(d.getDate(), lang);
    case 'dddd':
      return dayName(lang, d.getDay(), 'full');
    case 'ddd':
      return dayName(lang, d.getDay(), 'short');
    case 'dd':
      return dayName(lang, d.getDay(), 'min');
    case 'd':
      return `${d.getDay()}`;
    case 'HH':
      return pad2(d.getHours());
    case 'H':
      return `${d.getHours()}`;
    case 'hh':
      return pad2(d.getHours() % 12 === 0 ? 12 : d.getHours() % 12);
    case 'h':
      return `${d.getHours() % 12 === 0 ? 12 : d.getHours() % 12}`;
    case 'mm':
      return pad2(d.getMinutes());
    case 'm':
      return `${d.getMinutes()}`;
    case 'ss':
      return pad2(d.getSeconds());
    case 's':
      return `${d.getSeconds()}`;
    case 'A':
      return meridiem(d.getHours(), lang, true);
    case 'a':
      return meridiem(d.getHours(), lang, false);
    case 'WW':
      return pad2(isoWeekOf(iso).week);
    case 'W':
      return `${isoWeekOf(iso).week}`;
    case 'Q':
      return `${Math.floor(d.getMonth() / 3) + 1}`;
    default: // 'X'
      return `${Math.floor(d.getTime() / 1000)}`;
  }
}

/**
 * Moment.js-style formatting with the tokens of MD-11 (YYYY, MMMM, Do, dddd, HH, A, W, Q, X,
 * literal text in [brackets], ...). Unknown letters are copied as they are.
 */
export function formatMoment(pattern: string, ms: number, lang: string): string {
  const d = new Date(ms);
  let out = '';
  let i = 0;
  while (i < pattern.length) {
    const c = pattern.charAt(i);
    if (c === '[') {
      const close = pattern.indexOf(']', i + 1);
      if (close > i) {
        out += pattern.substring(i + 1, close);
        i = close + 1;
        continue;
      }
    }
    let matched = '';
    for (const t of TOKENS) {
      if (pattern.startsWith(t, i)) {
        matched = t;
        break;
      }
    }
    if (matched.length > 0) {
      out += tokenValue(matched, d, lang);
      i += matched.length;
    } else {
      out += c;
      i += 1;
    }
  }
  return out;
}

/** "Monday, October 26" style heading for a date, in the app language. */
export function longDateLabel(iso: string, lang: string): string {
  const d = parseIso(iso);
  if (d === undefined) {
    return iso;
  }
  const l = langOf(lang);
  if (l === 'nl') {
    return formatMoment('dddd D MMMM', d.getTime(), 'nl');
  }
  if (l === 'ar') {
    return formatMoment('dddd D MMMM', d.getTime(), 'ar');
  }
  return formatMoment('dddd, MMMM D', d.getTime(), 'en');
}

/** "Oct 26" or "26 okt." or "26 أكتوبر". */
export function shortDateLabel(iso: string, lang: string): string {
  const d = parseIso(iso);
  if (d === undefined) {
    return iso;
  }
  return langOf(lang) === 'en' ? formatMoment('MMM D', d.getTime(), 'en') :
    formatMoment('D MMM', d.getTime(), lang);
}

/** "October 2026" for a "YYYY-MM". */
export function monthLabel(month: string, lang: string): string {
  const d = parseIso(`${month}-01`);
  if (d === undefined) {
    return month;
  }
  return formatMoment('MMMM YYYY', d.getTime(), lang);
}
