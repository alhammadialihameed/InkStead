// SPDX-License-Identifier: GPL-3.0-or-later

import { formatMoment, isoOfMs, langOf, msOf, addDays, addMonths, parseIso } from './Dates';
import { TemplateContext, TemplatePrompt, TemplateResult } from 'libinkstead_ohos.so';

// Template variables (MD-11) for the stub and for checks the app does before calling the core:
// {{title}}, {{date}}, {{time}}, {{date:FORMAT}}, {{date+7d:FORMAT}}, {{folder}}, {{cursor}},
// {{prompt:Question}}, {{select:Question|a,b}}, {{clipboard}}, {{uuid}}. Unknown variables and
// Templater code stay as they are. Pure code, unit tested.

export class TemplateFormats {
  dateFormat: string = 'YYYY-MM-DD';
  timeFormat: string = 'HH:mm';
}

const VARIABLE = /(\\?)\{\{\s*([^{}]*?)\s*\}\}/g;

function newUuid(seed: number): string {
  // A version 4 shaped id; the stub has no secure random source and does not need one.
  let s = '';
  let x = seed > 0 ? seed : Date.now();
  for (let i = 0; i < 32; i++) {
    x = (x * 1103515245 + 12345 + i) % 2147483648;
    s += (x % 16).toString(16);
  }
  return `${s.substring(0, 8)}-${s.substring(8, 12)}-4${s.substring(13, 16)}-a${s.substring(17, 20)}-` +
    s.substring(20, 32);
}

/** "date+7d", "date-1w", "time" -> the shifted time in ms, or NaN when it is no date variable. */
export function shiftedTime(name: string, nowMs: number): number {
  const m = /^(date|time)(?:([+-])(\d+)([dwMy]))?$/.exec(name);
  if (m === null) {
    return NaN;
  }
  if (m[2] === undefined || m[2] === null || m[2].length === 0) {
    return nowMs;
  }
  const n = Number(m[3]) * (m[2] === '-' ? -1 : 1);
  const d = new Date(nowMs);
  const iso = isoOfMs(nowMs);
  let shifted = iso;
  switch (m[4]) {
    case 'd':
      shifted = addDays(iso, n);
      break;
    case 'w':
      shifted = addDays(iso, n * 7);
      break;
    case 'M':
      shifted = addMonths(iso, n);
      break;
    default:
      shifted = addMonths(iso, n * 12);
  }
  const base = parseIso(shifted);
  if (base === undefined) {
    return nowMs;
  }
  base.setHours(d.getHours(), d.getMinutes(), d.getSeconds(), d.getMilliseconds());
  return base.getTime();
}

/** The prompts a template asks, in order of appearance, without duplicates. */
export function templatePrompts(template: string): TemplatePrompt[] {
  const out: TemplatePrompt[] = [];
  const re = new RegExp(VARIABLE.source, 'g');
  let m = re.exec(template);
  while (m !== null) {
    if (m[1].length === 0) {
      const p = promptOf(m[2]);
      if (p !== undefined && !out.some((q: TemplatePrompt) => q.key === p.key)) {
        out.push(p);
      }
    }
    m = re.exec(template);
  }
  return out;
}

function promptOf(name: string): TemplatePrompt | undefined {
  if (name.startsWith('prompt:')) {
    const q = name.substring(7).trim();
    return { key: `prompt:${q}`, question: q, options: [] };
  }
  if (name.startsWith('select:')) {
    const rest = name.substring(7);
    const bar = rest.indexOf('|');
    const q = (bar < 0 ? rest : rest.substring(0, bar)).trim();
    const options = bar < 0 ? [] : rest.substring(bar + 1).split(',').map((o: string) => o.trim())
      .filter((o: string) => o.length > 0);
    return { key: `select:${q}`, question: q, options: options };
  }
  return undefined;
}

/**
 * Expands a template. When it asks questions that `ctx.answers` (keyed by "prompt:Question" or
 * "select:Question") does not answer yet, the result lists them in `prompts` and its text keeps
 * those variables; ask, then call again with the answers.
 */
export function expandTemplateText(template: string, ctx: TemplateContext, formats: TemplateFormats): TemplateResult {
  const lang = langOf(ctx.lang);
  const missing: TemplatePrompt[] = [];
  let cursor = -1;
  let out = '';
  let last = 0;
  let uuidSeed = ctx.nowMs;
  const re = new RegExp(VARIABLE.source, 'g');
  let m = re.exec(template);
  while (m !== null) {
    out += template.substring(last, m.index);
    last = m.index + m[0].length;
    if (m[1].length > 0) {
      // \{{ is a literal {{.
      out += m[0].substring(1);
      m = re.exec(template);
      continue;
    }
    const name = m[2];
    const colon = name.indexOf(':');
    const head = colon < 0 ? name : name.substring(0, colon);
    const format = colon < 0 ? '' : name.substring(colon + 1);
    let value: string | undefined = undefined;
    if (name === 'title') {
      value = ctx.title;
    } else if (name === 'folder') {
      value = ctx.folder.substring(ctx.folder.lastIndexOf('/') + 1);
    } else if (name === 'clipboard') {
      value = ctx.clipboard;
    } else if (name === 'uuid') {
      uuidSeed += 7919;
      value = newUuid(uuidSeed);
    } else if (name === 'cursor') {
      if (cursor < 0) {
        cursor = out.length;
      }
      value = '';
    } else if (head === 'prompt' || head === 'select') {
      const p = promptOf(name);
      if (p !== undefined) {
        const answer = ctx.answers[p.key];
        if (answer === undefined || answer === null) {
          if (!missing.some((q: TemplatePrompt) => q.key === p.key)) {
            missing.push(p);
          }
          value = m[0];
        } else {
          value = answer;
        }
      }
    } else {
      const t = shiftedTime(head, ctx.nowMs);
      if (!Number.isNaN(t)) {
        const fmt = format.length > 0 ? format : (head.startsWith('time') ? formats.timeFormat : formats.dateFormat);
        value = formatMoment(fmt, t, lang);
      }
    }
    out += value === undefined ? m[0] : value;
    m = re.exec(template);
  }
  out += template.substring(last);
  const warning = template.indexOf('<%') >= 0 && template.indexOf('%>') >= 0 ?
    'This template contains Templater code that Inkstead doesn\'t run.' : null;
  return {
    text: out,
    cursor: cursor >= 0 ? cursor : null,
    prompts: missing,
    warning: warning
  };
}

/** True when a daily note template uses {{time}}, which a daily note fills with 00:00 (MD-12). */
export function usesTime(template: string): boolean {
  return /\{\{\s*time(?:[+-]\d+[dwMy])?(?::[^}]*)?\s*\}\}/.test(template);
}

/**
 * The library path of a daily note: folder + the file name format (which may contain subfolders,
 * "YYYY/MM/YYYY-MM-DD") + ".md".
 */
export function dailyNotePath(folder: string, format: string, date: string, lang: string): string {
  const ms = msOf(date, '00:00');
  const name = formatMoment(format.length > 0 ? format : 'YYYY-MM-DD', Number.isNaN(ms) ? 0 : ms, lang);
  const f = folder.replace(/^\/+|\/+$/g, '');
  return `${f.length > 0 ? f + '/' : ''}${name}.md`;
}

/** Why a daily note file name format cannot be used, or '' when it is fine (MD-12 edge case). */
export function dailyFormatProblem(format: string): string {
  if (format.trim().length === 0) {
    return 'empty';
  }
  const outside = format.replace(/\[[^\]]*\]/g, '');
  if (/[:*?"<>|\\]/.test(outside)) {
    return 'characters';
  }
  if (outside.startsWith('/') || outside.endsWith('/') || outside.indexOf('//') >= 0) {
    return 'slashes';
  }
  return '';
}

/** A note title that is safe as a file name: no slashes or reserved characters. */
export function safeTitle(title: string): string {
  return title.replace(/[\\/:*?"<>|]/g, '-').replace(/\s+/g, ' ').trim();
}
