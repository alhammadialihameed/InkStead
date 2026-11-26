// SPDX-License-Identifier: GPL-3.0-or-later

import { CodeSpan } from 'libinkstead_ohos.so';

// A small highlighter that stands in for the core's syntect one (MD-15) when the native library
// is missing: comments, strings, numbers and keywords for the common languages, in the two
// themes the core uses ("InspiredGitHub" light, "base16-ocean.dark" dark). Pure code, tested.

export class CodePalette {
  plain: string;
  keyword: string;
  str: string;
  comment: string;
  num: string;
  background: string;
  gutter: string;

  constructor(plain: string, keyword: string, str: string, comment: string, num: string, background: string,
    gutter: string) {
    this.plain = plain;
    this.keyword = keyword;
    this.str = str;
    this.comment = comment;
    this.num = num;
    this.background = background;
    this.gutter = gutter;
  }
}

// ink-content-begin: code highlighting themes (GitHub light, Ocean dark) for code in notes
export const LIGHT_CODE: CodePalette = new CodePalette('#323232', '#A71D5D', '#183691', '#969896', '#0086B3',
  '#F6F8FA', '#A0A4A8');
export const DARK_CODE: CodePalette = new CodePalette('#C0C5CE', '#B48EAD', '#A3BE8C', '#65737E', '#D08770',
  '#2B303B', '#65737E');
// ink-content-end

/** The languages the stub knows; the core reports its own (60 or more) with codeLanguages(). */
export const STUB_LANGUAGES: string[] = ['bash', 'c', 'cpp', 'csharp', 'css', 'dart', 'go', 'html', 'java',
  'javascript', 'json', 'kotlin', 'lua', 'php', 'python', 'r', 'ruby', 'rust', 'sql', 'swift', 'typescript',
  'yaml'];

const ALIASES: Map<string, string> = new Map<string, string>([
  ['js', 'javascript'], ['ts', 'typescript'], ['py', 'python'], ['sh', 'bash'], ['shell', 'bash'], ['zsh', 'bash'],
  ['c++', 'cpp'], ['cs', 'csharp'], ['c#', 'csharp'], ['kt', 'kotlin'], ['rb', 'ruby'], ['rs', 'rust'],
  ['yml', 'yaml'], ['htm', 'html'], ['xml', 'html'], ['arkts', 'typescript'], ['ets', 'typescript']
]);

export function canonicalLanguage(lang: string): string {
  const l = lang.trim().toLowerCase();
  return ALIASES.get(l) ?? l;
}

const C_LIKE: string[] = ['if', 'else', 'for', 'while', 'do', 'return', 'break', 'continue', 'switch', 'case',
  'default', 'new', 'class', 'struct', 'enum', 'const', 'static', 'public', 'private', 'protected', 'void', 'int',
  'float', 'double', 'char', 'bool', 'true', 'false', 'null', 'this', 'import', 'package', 'try', 'catch',
  'finally', 'throw', 'throws', 'interface', 'extends', 'implements', 'final', 'var', 'let', 'function', 'fun',
  'val', 'func', 'fn', 'mut', 'pub', 'use', 'mod', 'impl', 'trait', 'match', 'async', 'await', 'export', 'from',
  'typeof', 'instanceof', 'undefined', 'nil', 'self', 'struct', 'type', 'go', 'defer', 'chan', 'select', 'range',
  'namespace', 'using', 'include', 'override', 'when', 'object', 'guard', 'in', 'of', 'as', 'is', 'where'];
const PYTHON: string[] = ['def', 'class', 'if', 'elif', 'else', 'for', 'while', 'return', 'import', 'from', 'as',
  'with', 'try', 'except', 'finally', 'raise', 'lambda', 'yield', 'pass', 'break', 'continue', 'and', 'or', 'not',
  'in', 'is', 'None', 'True', 'False', 'global', 'nonlocal', 'async', 'await', 'self'];
const RUBY: string[] = ['def', 'end', 'class', 'module', 'if', 'elsif', 'else', 'unless', 'while', 'do', 'return',
  'require', 'nil', 'true', 'false', 'self', 'yield', 'begin', 'rescue', 'ensure'];
const SQL: string[] = ['select', 'from', 'where', 'and', 'or', 'not', 'insert', 'into', 'values', 'update', 'set',
  'delete', 'create', 'table', 'drop', 'alter', 'join', 'left', 'right', 'inner', 'outer', 'on', 'group', 'by',
  'order', 'having', 'limit', 'as', 'null', 'is', 'in', 'distinct', 'union', 'primary', 'key', 'index'];
const BASH: string[] = ['if', 'then', 'else', 'elif', 'fi', 'for', 'while', 'do', 'done', 'case', 'esac', 'in',
  'function', 'return', 'export', 'local', 'echo', 'exit', 'set', 'unset'];
const LUA: string[] = ['function', 'local', 'end', 'if', 'then', 'else', 'elseif', 'for', 'while', 'do', 'return',
  'nil', 'true', 'false', 'and', 'or', 'not', 'repeat', 'until', 'in'];

class LangRules {
  keywords: string[];
  caseInsensitive: boolean;
  lineComments: string[];
  blockComment: string[];

  constructor(keywords: string[], caseInsensitive: boolean, lineComments: string[], blockComment: string[]) {
    this.keywords = keywords;
    this.caseInsensitive = caseInsensitive;
    this.lineComments = lineComments;
    this.blockComment = blockComment;
  }
}

function rulesFor(lang: string): LangRules | undefined {
  switch (canonicalLanguage(lang)) {
    case 'python':
    case 'r':
      return new LangRules(PYTHON, false, ['#'], []);
    case 'ruby':
      return new LangRules(RUBY, false, ['#'], []);
    case 'bash':
      return new LangRules(BASH, false, ['#'], []);
    case 'yaml':
      return new LangRules(['true', 'false', 'null', 'yes', 'no'], false, ['#'], []);
    case 'sql':
      return new LangRules(SQL, true, ['--'], ['/*', '*/']);
    case 'lua':
      return new LangRules(LUA, false, ['--'], []);
    case 'html':
      return new LangRules([], false, [], ['<!--', '-->']);
    case 'css':
      return new LangRules(['important', 'inherit', 'none', 'auto'], false, [], ['/*', '*/']);
    case 'json':
      return new LangRules(['true', 'false', 'null'], false, [], []);
    case 'c':
    case 'cpp':
    case 'csharp':
    case 'dart':
    case 'go':
    case 'java':
    case 'javascript':
    case 'kotlin':
    case 'php':
    case 'rust':
    case 'swift':
    case 'typescript':
      return new LangRules(C_LIKE, false, ['//'], ['/*', '*/']);
    default:
      return undefined;
  }
}

function span(start: number, end: number, color: string, italic: boolean): CodeSpan {
  return { start: start, end: end, color: color, bold: false, italic: italic };
}

/**
 * Colored ranges for `code` (offsets in the code), lines firstLine..lastLine (0-based, inclusive;
 * -1 for the end). Unknown languages give no spans (MD-15: plain monospace).
 */
export function stubHighlight(lang: string, code: string, dark: boolean, firstLine: number,
  lastLine: number): CodeSpan[] {
  const rules = rulesFor(lang);
  if (rules === undefined) {
    return [];
  }
  const p = dark ? DARK_CODE : LIGHT_CODE;
  const out: CodeSpan[] = [];
  // Offsets of the requested lines.
  let from = 0;
  for (let l = 0; l < firstLine && from >= 0; l++) {
    const nl = code.indexOf('\n', from);
    from = nl < 0 ? code.length : nl + 1;
  }
  let to = code.length;
  if (lastLine >= 0) {
    let at = 0;
    for (let l = 0; l <= lastLine; l++) {
      const nl = code.indexOf('\n', at);
      if (nl < 0) {
        at = code.length;
        break;
      }
      at = nl + 1;
    }
    to = at;
  }
  const kw = new Set<string>(rules.keywords);
  let i = from;
  while (i < to) {
    const c = code.charAt(i);
    let matched = false;
    for (const lc of rules.lineComments) {
      if (code.startsWith(lc, i)) {
        let e = code.indexOf('\n', i);
        if (e < 0) {
          e = code.length;
        }
        out.push(span(i, e, p.comment, true));
        i = e;
        matched = true;
        break;
      }
    }
    if (matched) {
      continue;
    }
    if (rules.blockComment.length === 2 && code.startsWith(rules.blockComment[0], i)) {
      let e = code.indexOf(rules.blockComment[1], i + rules.blockComment[0].length);
      e = e < 0 ? code.length : e + rules.blockComment[1].length;
      out.push(span(i, e, p.comment, true));
      i = e;
      continue;
    }
    if (c === '"' || c === '\'' || c === '`') {
      let e = i + 1;
      while (e < code.length && code.charAt(e) !== c && !(c !== '`' && code.charAt(e) === '\n')) {
        e += code.charAt(e) === '\\' ? 2 : 1;
      }
      e = Math.min(code.length, e + 1);
      out.push(span(i, e, p.str, false));
      i = e;
      continue;
    }
    if (/[0-9]/.test(c) && (i === 0 || !/[\w$]/.test(code.charAt(i - 1)))) {
      let e = i + 1;
      while (e < code.length && /[0-9a-fA-FxX._]/.test(code.charAt(e))) {
        e++;
      }
      out.push(span(i, e, p.num, false));
      i = e;
      continue;
    }
    if (/[A-Za-z_]/.test(c)) {
      let e = i + 1;
      while (e < code.length && /[\w$]/.test(code.charAt(e))) {
        e++;
      }
      const word = code.substring(i, e);
      if (kw.has(rules.caseInsensitive ? word.toLowerCase() : word)) {
        const s = span(i, e, p.keyword, false);
        s.bold = false;
        out.push(s);
      }
      i = e;
      continue;
    }
    i++;
  }
  return out;
}

/** Code with tabs expanded to `width` spaces (MD-15 tab width setting), for drawing only. */
export function expandTabs(code: string, width: number): string {
  if (code.indexOf('\t') < 0) {
    return code;
  }
  return code.split('\n').map((line: string) => {
    let out = '';
    for (let i = 0; i < line.length; i++) {
      const c = line.charAt(i);
      if (c === '\t') {
        const n = width - (out.length % width);
        out += ' '.repeat(n);
      } else {
        out += c;
      }
    }
    return out;
  }).join('\n');
}
