import { LineHeight, Radius, Spacing, TypeSize } from "@normalized:N&&&entry/src/main/ets/design/Tokens&";
import type { ThemeColors } from "@normalized:N&&&entry/src/main/ets/design/Tokens&";
class BjcCov {
    coverage: {
        [key: string]: string | number;
    };
    constructor(covData: object) {
        const gcv = "__coverage__";
        let coverage = globalThis[gcv] || (globalThis[gcv] = {});
        if (!coverage[covData.path] && true) {
            coverage[covData.path] = covData;
        }
        this.coverage = coverage[covData.path];
    }
    instrumentFunction(func: number) {
        this.coverage.functions[func].count++;
        this.coverage.functions[func].regions[0].count++;
    }
    instrumentRegion(func: number, region: number) {
        this.coverage.functions[func].regions[region].count++;
    }
    instrumentReturn(func: number, retIdx: number) {
        this.coverage.functions[func].returnes[retIdx].count++;
    }
    instrumentBranch(func: number, branch: number, trueOrFalse: boolean) {
        if (trueOrFalse) {
            this.coverage.functions[func].branches[branch].trueCount++;
            for (let r of Object.values(this.coverage.functions[func].branches[branch].group)) {
                if (r !== branch) {
                    this.coverage.functions[func].branches[r as number].falseCount++;
                }
            }
        }
        else {
            this.coverage.functions[func].branches[branch].falseCount++;
        }
    }
}
let bjccovmvph52i1 = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/markdown/ReadingPage.ets", hash: "4c66586a22cff92d45bc8eb53b712bc255512d3e91cd636e2c932375a7f194a0", lineCnt: 106, count: 0, projectPath: "", functions: { 0: { name: "cssColor", count: 0, regions: { 0: { startLoc: { line: 6, col: 1 }, endLoc: { line: 16, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 8, col: 23 }, endLoc: { line: 14, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 15, col: 3 }, endLoc: { line: 16, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 7, col: 13 }, endLoc: { line: 7, col: 63 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 8, col: 7 }, endLoc: { line: 8, col: 21 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 0 }, 1: { name: "readingDocument", count: 0, regions: { 0: { startLoc: { line: 23, col: 1 }, endLoc: { line: 60, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 24, col: 3 }, endLoc: { line: 60, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 57, col: 54 }, endLoc: { line: 57, col: 73 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 1 }, 2: { name: "ReadingLink.constructor", count: 0, regions: { 0: { startLoc: { line: 68, col: 3 }, endLoc: { line: 71, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 69, col: 5 }, endLoc: { line: 71, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "queryParam", count: 0, regions: { 0: { startLoc: { line: 74, col: 1 }, endLoc: { line: 87, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 76, col: 14 }, endLoc: { line: 78, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 79, col: 3 }, endLoc: { line: 85, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 82, col: 23 }, endLoc: { line: 84, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 86, col: 3 }, endLoc: { line: 87, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 76, col: 7 }, endLoc: { line: 76, col: 12 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 81, col: 17 }, endLoc: { line: 81, col: 54 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 82, col: 9 }, endLoc: { line: 82, col: 21 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 83, col: 34 }, endLoc: { line: 83, col: 70 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "parseReadingLink", count: 0, regions: { 0: { startLoc: { line: 90, col: 1 }, endLoc: { line: 105, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 91, col: 42 }, endLoc: { line: 97, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 93, col: 28 }, endLoc: { line: 95, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 98, col: 42 }, endLoc: { line: 100, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 101, col: 93 }, endLoc: { line: 103, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 104, col: 3 }, endLoc: { line: 105, col: 2 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 96, col: 5 }, endLoc: { line: 97, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 91, col: 7 }, endLoc: { line: 91, col: 40 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 93, col: 9 }, endLoc: { line: 93, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 98, col: 7 }, endLoc: { line: 98, col: 40 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 101, col: 7 }, endLoc: { line: 101, col: 91 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 } }, exeLine: { 0: 3, 1: 6, 2: 7, 3: 8, 4: 9, 5: 10, 6: 11, 7: 12, 8: 13, 9: 15, 10: 23, 11: 24, 12: 25, 13: 26, 14: 27, 15: 29, 16: 31, 17: 32, 18: 33, 19: 34, 20: 35, 21: 37, 22: 38, 23: 39, 24: 41, 25: 42, 26: 45, 27: 46, 28: 47, 29: 48, 30: 50, 31: 51, 32: 53, 33: 54, 34: 55, 35: 57, 36: 58, 37: 59, 38: 63, 39: 65, 40: 66, 41: 68, 42: 69, 43: 70, 44: 74, 45: 75, 46: 76, 47: 77, 48: 79, 49: 80, 50: 81, 51: 82, 52: 83, 53: 86, 54: 90, 55: 91, 56: 92, 57: 93, 58: 94, 59: 96, 60: 98, 61: 99, 62: 101, 63: 102, 64: 104 } });
/** '#AARRGGBB' (ArkUI order) to a CSS color. */
export function cssColor(token: string): string {
    bjccovmvph52i1.instrumentFunction(0);
    const h = token.startsWith('#') ? (bjccovmvph52i1.instrumentBranch(0, 0, true), token.substring(1)) : (bjccovmvph52i1.instrumentBranch(0, 0, false), token);
    if (h.length === 8) {
        bjccovmvph52i1.instrumentBranch(0, 1, true);
        bjccovmvph52i1.instrumentRegion(0, 1);
        const a = parseInt(h.substring(0, 2), 16) / 255;
        const r = parseInt(h.substring(2, 4), 16);
        const g = parseInt(h.substring(4, 6), 16);
        const b = parseInt(h.substring(6, 8), 16);
        return `rgba(${r},${g},${b},${a.toFixed(3)})`;
    }
    else {
        bjccovmvph52i1.instrumentBranch(0, 1, false);
    }
    bjccovmvph52i1.instrumentRegion(0, 2);
    return `#${h}`;
}
/**
 * The reading view document: the core's HTML body wrapped with CSS from the tokens. Every block
 * takes its own direction from its first strong character (UI-08); code and math stay left to
 * right. No scripts run (JavaScript is off in the Web component too).
 */
export function readingDocument(body: string, colors: ThemeColors, lang: string, rtl: boolean): string {
    bjccovmvph52i1.instrumentFunction(1);
    bjccovmvph52i1.instrumentRegion(1, 1);
    const css = `
html, body { margin: 0; padding: 0; background: ${cssColor(colors.surface)}; }
body { color: ${cssColor(colors.onSurface)}; font-family: system-ui, -apple-system, sans-serif;
  font-size: ${TypeSize.mdBody}px; line-height: ${(LineHeight.mdBody / TypeSize.mdBody).toFixed(3)};
  -webkit-text-size-adjust: 100%; }
article { max-width: 720px; margin: 0 auto; padding: ${Spacing.s4}px ${Spacing.s6}px ${Spacing.s12}px; }
p, li, h1, h2, h3, h4, h5, h6, blockquote, td, th, dt, dd, figcaption { unicode-bidi: plaintext; text-align: start; }
h1 { font-size: ${TypeSize.mdH1}px; line-height: ${LineHeight.mdH1}px; font-weight: 600; margin: 1.2em 0 0.4em; }
h2 { font-size: ${TypeSize.mdH2}px; line-height: ${LineHeight.mdH2}px; font-weight: 600; margin: 1.1em 0 0.4em; }
h3 { font-size: ${TypeSize.mdH3}px; line-height: ${LineHeight.mdH3}px; font-weight: 600; margin: 1em 0 0.3em; }
h4, h5, h6 { font-size: ${TypeSize.mdBody}px; font-weight: 600; }
a { color: ${cssColor(colors.accent)}; text-decoration: none; }
a.unresolved { opacity: 0.6; }
a.tag { background: ${cssColor(colors.accentContainer)}; color: ${cssColor(colors.onAccentContainer)};
  border-radius: ${Radius.s}px; padding: 0 4px; unicode-bidi: isolate; }
code, pre, .math { font-family: ui-monospace, "HarmonyOS Sans Mono", monospace; font-size: ${TypeSize.code}px;
  direction: ltr; unicode-bidi: isolate; }
code { background: ${cssColor(colors.surfaceSunken)}; border-radius: ${Radius.s}px; padding: 1px 4px; }
pre { background: ${cssColor(colors.surfaceSunken)}; border-radius: ${Radius.m}px; padding: ${Spacing.s3}px;
  overflow-x: auto; text-align: left; }
pre code { background: none; padding: 0; }
blockquote { margin: 1em 0; padding: 0 ${Spacing.s4}px; border-inline-start: 3px solid ${cssColor(colors.outline)};
  color: ${cssColor(colors.onSurfaceMuted)}; }
mark { background: ${cssColor(colors.warningContainer)}; color: inherit; border-radius: 2px; }
hr { border: none; border-top: 1px solid ${cssColor(colors.outline)}; margin: 2em 0; }
table { border-collapse: collapse; margin: 1em 0; display: block; overflow-x: auto; }
th, td { border: 1px solid ${cssColor(colors.outline)}; padding: 4px 8px; }
img { max-width: 100%; height: auto; border-radius: ${Radius.m}px; }
li.task, li:has(> input[type=checkbox]) { list-style: none; }
input[type=checkbox] { accent-color: ${cssColor(colors.accent)}; margin-inline-end: 6px; }
.embed, .internal-embed { display: block; border: 1px solid ${cssColor(colors.outline)}; border-radius: ${Radius.m}px;
  padding: ${Spacing.s3}px; margin: 1em 0; }
`;
    return `<!doctype html><html lang="${lang}" dir="${rtl ? (bjccovmvph52i1.instrumentBranch(1, 0, true), 'rtl') : (bjccovmvph52i1.instrumentBranch(1, 0, false), 'ltr')}"><head><meta charset="utf-8">` +
        `<meta name="viewport" content="width=device-width, initial-scale=1"><style>${css}</style></head>` +
        `<body><article>${body}</article></body></html>`;
}
/** What an inkstead:// link in the reading view asks for. */
export class ReadingLink {
    /** 'open', 'create', 'tag' or 'external'. */
    action: string;
    value: string;
    constructor(action: string, value: string) {
        bjccovmvph52i1.instrumentFunction(2);
        bjccovmvph52i1.instrumentRegion(2, 1);
        this.action = action;
        this.value = value;
    }
}
function queryParam(url: string, name: string): string {
    bjccovmvph52i1.instrumentFunction(3);
    const q = url.indexOf('?');
    if (q < 0) {
        bjccovmvph52i1.instrumentBranch(3, 0, true);
        bjccovmvph52i1.instrumentRegion(3, 1);
        return '';
    }
    else {
        bjccovmvph52i1.instrumentBranch(3, 0, false);
    }
    for (const pair of url.substring(q + 1).split('&')) {
        bjccovmvph52i1.instrumentRegion(3, 2);
        const eq = pair.indexOf('=');
        const key = eq < 0 ? (bjccovmvph52i1.instrumentBranch(3, 1, true), pair) : (bjccovmvph52i1.instrumentBranch(3, 1, false), pair.substring(0, eq));
        if (key === name) {
            bjccovmvph52i1.instrumentBranch(3, 2, true);
            bjccovmvph52i1.instrumentRegion(3, 3);
            return decodeURIComponent((eq < 0 ? (bjccovmvph52i1.instrumentBranch(3, 3, true), '') : (bjccovmvph52i1.instrumentBranch(3, 3, false), pair.substring(eq + 1))).replace(/\+/g, ' '));
        }
        else {
            bjccovmvph52i1.instrumentBranch(3, 2, false);
        }
    }
    bjccovmvph52i1.instrumentRegion(3, 4);
    return '';
}
/** Parses the links the core writes into the reading view (see markdownHtml in index.d.ts). */
export function parseReadingLink(url: string): ReadingLink | undefined {
    bjccovmvph52i1.instrumentFunction(4);
    if (url.startsWith('inkstead://open')) {
        bjccovmvph52i1.instrumentBranch(4, 0, true);
        bjccovmvph52i1.instrumentRegion(4, 1);
        const create = queryParam(url, 'create');
        if (create.length > 0) {
            bjccovmvph52i1.instrumentBranch(4, 1, true);
            bjccovmvph52i1.instrumentRegion(4, 2);
            return new ReadingLink('create', create);
        }
        else {
            bjccovmvph52i1.instrumentBranch(4, 1, false);
        }
        bjccovmvph52i1.instrumentRegion(4, 6);
        return new ReadingLink('open', queryParam(url, 'path'));
    }
    else {
        bjccovmvph52i1.instrumentBranch(4, 0, false);
    }
    if (url.startsWith('inkstead://tag/')) {
        bjccovmvph52i1.instrumentBranch(4, 2, true);
        bjccovmvph52i1.instrumentRegion(4, 3);
        return new ReadingLink('tag', decodeURIComponent(url.substring('inkstead://tag/'.length)));
    }
    else {
        bjccovmvph52i1.instrumentBranch(4, 2, false);
    }
    if (url.startsWith('http://') || url.startsWith('https://') || url.startsWith('mailto:')) {
        bjccovmvph52i1.instrumentBranch(4, 3, true);
        bjccovmvph52i1.instrumentRegion(4, 4);
        return new ReadingLink('external', url);
    }
    else {
        bjccovmvph52i1.instrumentBranch(4, 3, false);
    }
    bjccovmvph52i1.instrumentRegion(4, 5);
    return undefined;
}
