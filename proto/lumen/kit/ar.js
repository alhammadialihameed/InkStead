// Arabic text helpers, shared by the build (kit/i18n.js localize) and every board at run time (I18N_LOGIC).
// 1. plural(): numbers and the noun after them agree (1 بطاقة, بطاقتان, 3 بطاقات, 23 بطاقة, 128 بطاقة).
// 2. compose(): lines the table does not hold as a whole, such as "Thesis · Yesterday" or "Wed 3 Dec · 42:18 · Thesis",
//    are translated segment by segment; dates, counts and relative days follow patterns; names stay as written,
//    isolated so their punctuation cannot jump (UI-08).
// The source is a plain string so boards can embed the same code; Node evaluates it once.
'use strict';

const SRC = String.raw`
var AR_L = /[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]/;
var DAYS = { Mon: 'الإثنين', Tue: 'الثلاثاء', Wed: 'الأربعاء', Thu: 'الخميس', Fri: 'الجمعة', Sat: 'السبت', Sun: 'الأحد',
  Monday: 'الإثنين', Tuesday: 'الثلاثاء', Wednesday: 'الأربعاء', Thursday: 'الخميس', Friday: 'الجمعة', Saturday: 'السبت', Sunday: 'الأحد' };
var MONTHS = { Jan: 'يناير', Feb: 'فبراير', Mar: 'مارس', Apr: 'أبريل', May: 'مايو', Jun: 'يونيو', Jul: 'يوليو', Aug: 'أغسطس', Sep: 'سبتمبر', Oct: 'أكتوبر', Nov: 'نوفمبر', Dec: 'ديسمبر',
  January: 'يناير', February: 'فبراير', March: 'مارس', April: 'أبريل', June: 'يونيو', July: 'يوليو', August: 'أغسطس', September: 'سبتمبر', October: 'أكتوبر', November: 'نوفمبر', December: 'ديسمبر' };
var REL = { Today: 'اليوم', today: 'اليوم', Yesterday: 'أمس', yesterday: 'أمس', Tomorrow: 'غدًا', tomorrow: 'غدًا', Now: 'الآن', now: 'الآن' };
// forms: one, two (nominative), two (after a preposition), 3 to 10, 11 to 99
var NOUNS = {
  card: ['بطاقة', 'بطاقتان', 'بطاقتين', 'بطاقات', 'بطاقة'], note: ['ملاحظة', 'ملاحظتان', 'ملاحظتين', 'ملاحظات', 'ملاحظة'],
  page: ['صفحة', 'صفحتان', 'صفحتين', 'صفحات', 'صفحة'], item: ['عنصر', 'عنصران', 'عنصرين', 'عناصر', 'عنصرًا'],
  folder: ['مجلد', 'مجلدان', 'مجلدين', 'مجلدات', 'مجلدًا'], day: ['يوم', 'يومان', 'يومين', 'أيام', 'يومًا'],
  minute: ['دقيقة', 'دقيقتان', 'دقيقتين', 'دقائق', 'دقيقة'], hour: ['ساعة', 'ساعتان', 'ساعتين', 'ساعات', 'ساعة'],
  device: ['جهاز', 'جهازان', 'جهازين', 'أجهزة', 'جهازًا'], word: ['كلمة', 'كلمتان', 'كلمتين', 'كلمات', 'كلمة'],
  change: ['تغيير', 'تغييران', 'تغييرين', 'تغييرات', 'تغييرًا'], result: ['نتيجة', 'نتيجتان', 'نتيجتين', 'نتائج', 'نتيجة'],
  answer: ['إجابة', 'إجابتان', 'إجابتين', 'إجابات', 'إجابة'], slide: ['شريحة', 'شريحتان', 'شريحتين', 'شرائح', 'شريحة'],
  deck: ['مجموعة', 'مجموعتان', 'مجموعتين', 'مجموعات', 'مجموعة'], person: ['شخص', 'شخصان', 'شخصين', 'أشخاص', 'شخصًا'],
  recording: ['تسجيل', 'تسجيلان', 'تسجيلين', 'تسجيلات', 'تسجيلًا'], task: ['مهمة', 'مهمتان', 'مهمتين', 'مهام', 'مهمة'],
  file: ['ملف', 'ملفان', 'ملفين', 'ملفات', 'ملفًا'], highlight: ['تمييز', 'تمييزان', 'تمييزين', 'تمييزات', 'تمييزًا'],
  request: ['طلب', 'طلبان', 'طلبين', 'طلبات', 'طلبًا'], week: ['أسبوع', 'أسبوعان', 'أسبوعين', 'أسابيع', 'أسبوعًا'],
  book: ['كتاب', 'كتابان', 'كتابين', 'كتب', 'كتابًا'], notebook: ['دفتر', 'دفتران', 'دفترين', 'دفاتر', 'دفترًا'],
  tab: ['علامة تبويب', 'علامتا تبويب', 'علامتي تبويب', 'علامات تبويب', 'علامة تبويب'], session: ['جلسة', 'جلستان', 'جلستين', 'جلسات', 'جلسة'],
  paper: ['ورقة', 'ورقتان', 'ورقتين', 'أوراق', 'ورقة'], question: ['سؤال', 'سؤالان', 'سؤالين', 'أسئلة', 'سؤالًا'],
  month: ['شهر', 'شهران', 'شهرين', 'أشهر', 'شهرًا'], reply: ['رد', 'ردان', 'ردين', 'ردود', 'ردًا']
};
var EN_N = { card: 'card', cards: 'card', note: 'note', notes: 'note', page: 'page', pages: 'page', item: 'item', items: 'item', folder: 'folder', folders: 'folder',
  day: 'day', days: 'day', device: 'device', devices: 'device', word: 'word', words: 'word', change: 'change', changes: 'change', result: 'result', results: 'result',
  answer: 'answer', answers: 'answer', slide: 'slide', slides: 'slide', deck: 'deck', decks: 'deck', person: 'person', people: 'person', recording: 'recording', recordings: 'recording',
  task: 'task', tasks: 'task', file: 'file', files: 'file', highlight: 'highlight', highlights: 'highlight', request: 'request', requests: 'request', week: 'week', weeks: 'week',
  book: 'book', books: 'book', notebook: 'notebook', notebooks: 'notebook', tab: 'tab', tabs: 'tab', session: 'session', sessions: 'session', paper: 'paper', papers: 'paper',
  question: 'question', questions: 'question', month: 'month', months: 'month', reply: 'reply', replies: 'reply' };
var PREP = /(?:^|\s)(?:قبل|منذ|بعد|في|من|خلال|لمدة|نحو|آخر|كل|إلى|حتى)\s*$/;
function arNum(n, key, before, shown) {
  var f = NOUNS[key]; var d = shown || String(n); if (!f) return d;
  if (n === 1) return d + '\u00a0' + f[0];
  if (n === 2) return PREP.test(before || '') ? f[2] : f[1];
  var m = n % 100;
  if (m >= 3 && m <= 10) return d + '\u00a0' + f[3];
  if (m >= 11 && m <= 99) return d + '\u00a0' + f[4];
  return d + '\u00a0' + f[0];
}
var FORM_KEY = null, FORM_RE = null;
function formIndex() {
  if (FORM_RE) return;
  FORM_KEY = {}; var all = [];
  Object.keys(NOUNS).forEach(function (k) { NOUNS[k].forEach(function (w) { if (!FORM_KEY[w]) { FORM_KEY[w] = k; all.push(w); } }); });
  all.sort(function (a, b) { return b.length - a.length; });
  FORM_RE = new RegExp('(^|[^\\d.,:/])(\\d[\\d,٬]*)(\\s+)(' + all.join('|') + ')(?![\\u0621-\\u064A])', 'g');
}
// numbers and their nouns agree; "91 %" loses its space
function plural(s) {
  if (typeof s !== 'string' || !/\d/.test(s) || !AR_L.test(s)) return s;
  formIndex();
  s = s.replace(FORM_RE, function (all, pre, num, sp, w, off, str) {
    var n = parseInt(num.replace(/[,٬]/g, ''), 10); if (!isFinite(n)) return all;
    return pre + arNum(n, FORM_KEY[w], str.slice(Math.max(0, off - 12), off + pre.length), num);
  });
  return s.replace(/(\d) %/g, '$1%');
}
function firstStrong(s) {
  var depth = 0;
  for (var i = 0; i < s.length; i++) { var c = s[i];
    if (c === '⁦' || c === '⁧' || c === '⁨') { depth++; continue; } if (c === '⁩') { if (depth) depth--; continue; } if (depth) continue;
    if (c === '‏' || AR_L.test(c)) return 'R'; if (/[A-Za-zÀ-ɏ]/.test(c)) return 'L'; }
  return null;
}
// right-to-left paragraph even when the line starts with a name
function rtl(s) { return firstStrong(s) === 'L' ? '‏' + s : s; }
function iso(s) { return /[A-Za-z]/.test(s) ? '⁨' + s + '⁩' : s; }
function quote(s) { var m = /^[“"](.*)[”"]$/.exec(s); return m ? '«' + iso(m[1]) + '»' : iso(s); }
var D = 'Mon|Tue|Wed|Thu|Fri|Sat|Sun|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday';
var M = 'January|February|March|April|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec';
var RX = [
  [new RegExp('^(?:(' + D + ') )?(\\d{1,2}) (' + M + ')(?: (\\d{4}))?$'), function (m) { return (m[1] ? DAYS[m[1]] + ' ' : '') + m[2] + ' ' + MONTHS[m[3]] + (m[4] ? ' ' + m[4] : ''); }],
  [new RegExp('^(' + D + ') (\\d{1,2}) (' + M + ')$'), function (m) { return DAYS[m[1]] + ' ' + m[2] + ' ' + MONTHS[m[3]]; }],
  [new RegExp('^(' + M + ') (\\d{4})$'), function (m) { return MONTHS[m[1]] + ' ' + m[2]; }],
  [new RegExp('^(' + D + '|Today|Yesterday|Tomorrow|today|yesterday) (\\d{1,2}[:.]\\d{2})$'), function (m) { return (DAYS[m[1]] || REL[m[1]]) + ' ' + m[2]; }],
  [new RegExp('^(' + D + ')$'), function (m) { return DAYS[m[1]]; }],
  [/^(Today|Yesterday|Tomorrow|today|yesterday|tomorrow|Now|now)$/, function (m) { return REL[m[1]]; }],
  [/^(\d[\d,]*) ([a-z]+)$/, function (m) { var k = EN_N[m[2]]; return k ? arNum(parseInt(m[1].replace(/,/g, ''), 10), k, '', m[1]) : null; }],
  [/^(\d+) min$/, function (m) { return m[1] + ' د'; }],
  [/^(\d+) min ago$/, function (m) { return 'قبل ' + m[1] + ' د'; }],
  [/^About (\d+) min left$/, function (m) { return 'بقي نحو ' + m[1] + ' د'; }],
  [/^(\d+) open$/, function (m) { return m[1] + ' مفتوحة'; }],
  [/^(\d+) of (\d+)$/, function (m) { return m[1] + ' من ' + m[2]; }],
  [/^(\d+) of (\d+) ([a-z]+)$/, function (m) { var k = EN_N[m[3]]; return k ? m[1] + ' من ' + arNum(+m[2], k, 'من') : null; }],
  [/^[Pp]age (\d+|[ivxlc]+)$/, function (m) { return 'الصفحة ' + m[1]; }],
  [/^[Pp]age (\d+) of (\d+)$/, function (m) { return 'الصفحة ' + m[1] + ' من ' + m[2]; }],
  [/^(\d+) highlights? since yesterday$/, function (m) { return arNum(+m[1], 'highlight', '') + ' منذ أمس'; }],
  [/^Now (\d+ ?%)$/, function (m) { return 'الآن ' + m[1].replace(' ', ''); }],
  [/^(\d+(?:\.\d+)?) mm$/, function (m) { return m[1] + ' مم'; }],
  [/^depth (\d+)$/, function (m) { return 'العمق ' + m[1]; }],
  [/^Block (\d+) of (\d+)$/, function (m) { return 'الجولة ' + m[1] + ' من ' + m[2]; }],
  [/^long break after (\d+)$/, function (m) { return 'استراحة طويلة بعد ' + m[1]; }],
  [/^Sending (\d+) changes?$/, function (m) { return 'جارٍ إرسال ' + arNum(+m[1], 'change', ''); }],
  [/^(\d+) changes? waiting$/, function (m) { return arNum(+m[1], 'change', '') + ' بالانتظار'; }],
  [/^Bookmark added on page (\d+)$/, function (m) { return 'أُضيفت علامة مرجعية في الصفحة ' + m[1]; }],
  [/^Copied with a link to page (\d+)$/, function (m) { return 'نُسخ مع رابط إلى الصفحة ' + m[1]; }],
  [/^Next: (.+)$/, function (m) { return 'التالي: ' + iso(m[1]); }],
  [/^Dictation: (.+)$/, function (m) { return 'الإملاء: ' + quote(m[1]); }],
  [/^Handwritten in (.+)$/, function (m) { return 'بخط اليد في ' + iso(m[1]); }],
  [/^read as (.+)$/, function (m) { return 'قُرئت ' + quote(m[1]); }],
  [/^(.+) said$/, function (m) { return 'قال ' + iso(m[1]); }],
  [/^in (.+)$/, function (m) { return 'في ' + iso(m[1]); }]
];
function seg(p, lookup) {
  var t = lookup(p); if (t != null) return t;
  var m = /^Due (.+)$/.exec(p); if (m) { var d = seg(m[1], lookup); return d == null ? null : 'التسليم ' + d; }
  m = /^Edited (.+)$/.exec(p); if (m) { var e = seg(m[1], lookup); return 'عُدّل ' + (e == null ? m[1] : e); }
  for (var i = 0; i < RX.length; i++) { if (!RX[i][1]) continue; var x = RX[i][0].exec(p); if (x) { var r = RX[i][1](x); if (r != null) return r; } }
  return null;
}
// Returns the Arabic line, or null when nothing in it is interface text.
function compose(s, lookup) {
  if (typeof s !== 'string' || !/[A-Za-z]{2}/.test(s) || AR_L.test(s) || s.length > 160 || /[<{]/.test(s)) return null;
  var parts = s.split(' · '); var hit = false;
  var out = parts.map(function (p) {
    var lead = /^\s*/.exec(p)[0], trail = /\s*$/.exec(p)[0], core = p.trim();
    if (!core) return p;
    var t = seg(core, lookup); if (t != null) { hit = true; return lead + t + trail; }
    if (/^[“"].*[”"]$/.test(core)) return lead + quote(core) + trail;
    return lead + iso(core) + trail;
  });
  if (!hit) return null;
  return rtl(plural(out.join(' · ')));
}
// Build-time variant: the segments, so markup can hold one hole per translated part.
function segments(s, lookup) {
  if (typeof s !== 'string' || !/[A-Za-z]{2}/.test(s) || AR_L.test(s) || s.length > 160) return null;
  var parts = s.split(' · '); var hit = false;
  var out = parts.map(function (p) { var core = p.trim(); if (!core) return { lit: p };
    var t = seg(core, lookup); if (t != null) { hit = true; return { en: core, ar: plural(t), lead: /^\s*/.exec(p)[0], trail: /\s*$/.exec(p)[0] }; }
    return /[A-Za-z]/.test(core) ? { lat: p } : { lit: p }; });
  return hit ? out : null;
}
`;

const lib = new Function(SRC + '; return { plural: plural, compose: compose, segments: segments, rtl: rtl, iso: iso, arNum: arNum, firstStrong: firstStrong };')();
module.exports = Object.assign({ SRC }, lib);
