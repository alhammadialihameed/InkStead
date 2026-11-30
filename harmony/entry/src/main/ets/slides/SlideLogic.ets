// SPDX-License-Identifier: GPL-3.0-or-later

import { firstStrongIsRtl } from '../common/TextUtil';
import { stubMarkdownHtml } from '../core/StubMarkdown';
import { Slide, SlideDeck } from 'libinkstead_ohos.so';

// Slides from a note (MD-20, LRN-12): the stub's split (as Obsidian Slides: a `---` line with a
// blank line before and after, never inside code, front matter is no slide), speaker notes in
// the three forms, deck options from the front matter, and the presentation helpers: swipe
// direction, auto-fit and the documents the slide view and the PDF export load. Pure code.

export const ASPECTS: string[] = ['16:9', '4:3', '16:10'];
export const SLIDE_THEMES: string[] = ['default', 'dark', 'contrast'];

export function aspectRatio(aspect: string): number {
  const m = /^(\d+(?:\.\d+)?):(\d+(?:\.\d+)?)$/.exec(aspect.trim());
  if (m === null || Number(m[2]) === 0) {
    return 16 / 9;
  }
  return Number(m[1]) / Number(m[2]);
}

class SlidePart {
  start: number;
  end: number;

  constructor(start: number, end: number) {
    this.start = start;
    this.end = end;
  }
}

function frontMatterEnd(text: string): number {
  if (!text.startsWith('---\n') && !text.startsWith('---\r\n')) {
    return 0;
  }
  const re = /\n(---|\.\.\.)[ \t]*(\r?\n|$)/g;
  re.lastIndex = 3;
  const m = re.exec(text);
  return m === null ? 0 : m.index + m[0].length;
}

/** Front matter values for the deck: `slides: { aspect, theme }`, or `aspect:` and `theme:`. */
export function deckOptions(text: string): string[] {
  const end = frontMatterEnd(text);
  const fm = text.substring(0, end);
  let aspect = '16:9';
  let theme = 'default';
  const a = /(?:^|[\s{,])aspect\s*:\s*["']?(\d+(?:\.\d+)?:\d+(?:\.\d+)?)["']?/m.exec(fm);
  if (a !== null) {
    aspect = a[1];
  }
  const t = /(?:^|[\s{,])theme\s*:\s*["']?([A-Za-z-]+)["']?/m.exec(fm);
  if (t !== null && SLIDE_THEMES.indexOf(t[1].toLowerCase()) >= 0) {
    theme = t[1].toLowerCase();
  }
  return [aspect, theme];
}

/** Ranges of the slides: split on `---` with blank lines around it, outside fenced code. */
export function slideRanges(text: string): SlidePart[] {
  const out: SlidePart[] = [];
  const begin = frontMatterEnd(text);
  let start = begin;
  let fence = '';
  let pos = begin;
  let prevBlank = true;
  while (pos <= text.length) {
    let nl = text.indexOf('\n', pos);
    if (nl < 0) {
      nl = text.length;
    }
    const line = text.substring(pos, nl).replace(/\r$/, '');
    const f = /^\s{0,3}(`{3,}|~{3,})/.exec(line);
    if (f !== null) {
      if (fence.length === 0) {
        fence = f[1];
      } else if (f[1].charAt(0) === fence.charAt(0) && f[1].length >= fence.length && line.trim() === f[1]) {
        fence = '';
      }
    } else if (fence.length === 0 && line.trim() === '---' && prevBlank) {
      const after = nl + 1;
      let nextEnd = text.indexOf('\n', after);
      if (nextEnd < 0) {
        nextEnd = text.length;
      }
      const nextLine = after <= text.length ? text.substring(after, nextEnd).replace(/\r$/, '') : '';
      if (after >= text.length || nextLine.trim().length === 0) {
        out.push(new SlidePart(start, pos));
        start = Math.min(text.length, nl + 1);
      }
    }
    prevBlank = line.trim().length === 0;
    if (nl >= text.length) {
      break;
    }
    pos = nl + 1;
  }
  out.push(new SlidePart(start, text.length));
  const kept = out.filter((p: SlidePart) => text.substring(p.start, p.end).trim().length > 0);
  return kept.length > 0 ? kept : [new SlidePart(begin, text.length)];
}

/** Splits a slide's text into what is shown and the speaker notes (all three forms of MD-20). */
export function splitNotes(slideText: string): string[] {
  const notes: string[] = [];
  let body = slideText;
  body = body.replace(/%%([\s\S]*?)%%/g, (_m: string, inner: string): string => {
    notes.push(inner.trim());
    return '';
  });
  body = body.replace(/<!--([\s\S]*?)-->/g, (_m: string, inner: string): string => {
    const n = inner.trim();
    // Marp directives are not notes.
    if (!/^_?[a-z]+\s*:/.test(n)) {
      notes.push(n);
    }
    return '';
  });
  const note = /(^|\n)note:[ \t]*/i.exec(body);
  if (note !== null) {
    notes.push(body.substring(note.index + note[0].length).trim());
    body = body.substring(0, note.index);
  }
  return [body.trim(), notes.filter((n: string) => n.length > 0).join('\n\n')];
}

/** The stub's version of slides(): the deck with simple HTML per slide. */
export function stubSlides(text: string): SlideDeck {
  const opts = deckOptions(text);
  const slides: Slide[] = [];
  for (const r of slideRanges(text)) {
    const parts = splitNotes(text.substring(r.start, r.end));
    slides.push({ start: r.start, end: r.end, html: stubMarkdownHtml(parts[0]), notes: parts[1] });
  }
  const first = text.substring(frontMatterEnd(text));
  return { aspect: opts[0], theme: opts[1], rtl: firstStrongIsRtl(first), slides: slides };
}

/**
 * The slide after a horizontal swipe (LRN-12): in a right-to-left deck a swipe to the right goes
 * forward. `dx` is the finger's movement in px, positive to the right.
 */
export function slideAfterSwipe(index: number, count: number, dx: number, rtl: boolean): number {
  if (Math.abs(dx) < 40) {
    return index;
  }
  const forward = rtl ? dx > 0 : dx < 0;
  return Math.max(0, Math.min(count - 1, index + (forward ? 1 : -1)));
}

/**
 * Keys that turn slides (clickers send Page Up and Page Down; arrows stay the same in RTL:
 * right is next). Returns +1, -1 or 0.
 */
export function stepForKey(key: string): number {
  switch (key) {
    case 'PageDown':
    case 'ArrowRight':
    case 'ArrowDown':
    case 'Space':
    case 'Enter':
    case 'N':
      return 1;
    case 'PageUp':
    case 'ArrowLeft':
    case 'ArrowUp':
    case 'Backspace':
    case 'P':
      return -1;
    default:
      return 0;
  }
}

/** The fitted size of a slide in a box. */
export class SlideFrame {
  width: number;
  height: number;

  constructor(width: number, height: number) {
    this.width = width;
    this.height = height;
  }
}

export function fitSlide(boxWidth: number, boxHeight: number, aspect: string): SlideFrame {
  const r = aspectRatio(aspect);
  if (boxWidth <= 0 || boxHeight <= 0) {
    return new SlideFrame(0, 0);
  }
  if (boxWidth / boxHeight > r) {
    return new SlideFrame(boxHeight * r, boxHeight);
  }
  return new SlideFrame(boxWidth, boxWidth / r);
}

/**
 * Scrolls a slide that is longer than its frame by `dy` CSS px and gives how far down it is, 0 to 1; 0 for a slide that
 * fits. The second display follows with scrollToScript.
 */
export function scrollByScript(dy: number): string {
  return '(function(){var s=document.querySelector(".slide.scroll");if(!s)return 0;' +
    `s.scrollTop+=${Number.isFinite(dy) ? Math.round(dy) : 0};` +
    'return s.scrollTop/Math.max(1,s.scrollHeight-s.clientHeight);})()';
}

export function scrollToScript(at: number): string {
  const to = Number.isFinite(at) ? Math.max(0, Math.min(1, at)) : 0;
  return '(function(){var s=document.querySelector(".slide.scroll");' +
    `if(s)s.scrollTop=${to}*(s.scrollHeight-s.clientHeight);})()`;
}

/** Minutes and seconds since the start, for the presenter's timer. */
export function elapsedText(ms: number): string {
  const total = Math.max(0, Math.floor(ms / 1000));
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = total % 60;
  const mm = m < 10 && h > 0 ? `0${m}` : `${m}`;
  return `${h > 0 ? h + ':' : ''}${mm}:${s < 10 ? '0' + s : s}`;
}

/** Colors of a slide theme: [background, text, accent, muted]. */
export function themeColors(theme: string, appDark: boolean): string[] {
  if (theme === 'dark' || (theme === 'default' && appDark)) {
    return ['#14191A', '#ECEFEF', '#7CC4C9', '#9AA5A7']; // ink-content: a slide theme's colors, the deck's own look
  }
  if (theme === 'contrast') {
    return ['#000000', '#FFFFFF', '#FFD400', '#FFFFFF']; // ink-content: a slide theme's colors, the deck's own look
  }
  return ['#FBFAF7', '#1B1F20', '#0F6E75', '#5F6B6D']; // ink-content: a slide theme's colors, the deck's own look
}

/**
 * The page that shows one slide (or all of them for the PDF export, one per page). The script
 * shrinks the text down to 50 % when it does not fit (MD-20 step 3), then lets it scroll. The
 * PDF page is 16:9 or 4:3 at 1280 px wide. `scrolls` is a whole note as one slide (MD-20): its text keeps its size
 * and scrolls, and its PDF page breaks run on over as many pages as it needs.
 */
export function slidesDocument(slides: Slide[], theme: string, aspect: string, rtl: boolean, lang: string,
  extraCss: string, forPrint: boolean, scrolls: boolean = false): string {
  const c = themeColors(theme, theme === 'dark');
  const r = aspectRatio(aspect);
  const w = 1280;
  const h = Math.round(w / r);
  const css = `${extraCss}
html, body { margin: 0; padding: 0; background: ${c[0]}; color: ${c[1]}; }
body { font-family: "Inkstead Text", serif; }
.slide { box-sizing: border-box; width: 100vw; height: 100vh; padding: 5vh 6vw; overflow: hidden;
  display: flex; flex-direction: column; justify-content: center; }
.slide .fit { transform-origin: top left; font-size: 3.2vh; line-height: 1.35; }
.slide h1 { font-size: 2.2em; margin: 0 0 0.4em; } .slide h2 { font-size: 1.7em; margin: 0 0 0.4em; }
.slide h3 { font-size: 1.3em; }
.slide a { color: ${c[2]}; } .slide img { max-width: 100%; max-height: 80vh; }
.slide.scroll { overflow-y: auto; justify-content: flex-start; }
.slide.whole .fit { margin: auto 0; }
p, li, h1, h2, h3, blockquote { unicode-bidi: plaintext; text-align: start; }
code, pre, .math, .katex { direction: ltr; unicode-bidi: isolate; }
${forPrint ? `@page { size: ${w}px ${h}px; margin: 0; } .slide { width: ${w}px; height: ${h}px; ` +
    'page-break-after: always; break-after: page; } .slide .fit { font-size: ' + Math.round(h * 0.032) + 'px; }' : ''}
${forPrint && scrolls ? '.slide.whole { display: block; height: auto; overflow: visible; }' : ''}
`;
  const script = forPrint || scrolls ? '' : '<script>(function(){var s=document.querySelector(".slide");' +
    'var f=document.querySelector(".fit");if(!s||!f)return;var k=1;' +
    'while(k>0.5&&(f.scrollHeight*k>s.clientHeight*0.92||f.scrollWidth*k>s.clientWidth*0.95)){k-=0.05;}' +
    'f.style.transform="scale("+k+")";f.style.width=(100/k)+"%";' +
    'if(f.scrollHeight*k>s.clientHeight){s.classList.add("scroll");}})();</script>';
  const body = slides.map((s: Slide) => `<section class="slide${scrolls ? ' scroll whole' : ''}"><div class="fit">` +
    `${s.html}</div></section>`).join('');
  return `<!doctype html><html lang="${lang}" dir="${rtl ? 'rtl' : 'ltr'}"><head><meta charset="utf-8">` +
    '<meta name="viewport" content="width=device-width, initial-scale=1">' +
    `<style>${css}</style></head><body>${body}${script}</body></html>`;
}
