import type { ThemeColors } from '../design/Tokens';
import { canvasColor } from "@normalized:N&&&entry/src/main/ets/editor/InkGeometry&";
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
let bjccovmvph52eq = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/editor/DarkPages.ets", hash: "55658c2eaafabcedcaa4e835d3a1734e0dc00f6c040f256f0dd584a0e0fe555d", lineCnt: 210, count: 0, projectPath: "", functions: { 0: { name: "PagePaint.constructor", count: 0, regions: { 0: { startLoc: { line: 18, col: 3 }, endLoc: { line: 23, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 19, col: 5 }, endLoc: { line: 23, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "pagePaint", count: 0, regions: { 0: { startLoc: { line: 26, col: 1 }, endLoc: { line: 31, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 27, col: 35 }, endLoc: { line: 29, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 30, col: 3 }, endLoc: { line: 31, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 27, col: 7 }, endLoc: { line: 27, col: 33 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 1 }, 2: { name: "Rgb.constructor", count: 0, regions: { 0: { startLoc: { line: 38, col: 3 }, endLoc: { line: 42, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 39, col: 5 }, endLoc: { line: 42, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "Hsl.constructor", count: 0, regions: { 0: { startLoc: { line: 50, col: 3 }, endLoc: { line: 54, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 51, col: 5 }, endLoc: { line: 54, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "parseRgb", count: 0, regions: { 0: { startLoc: { line: 58, col: 1 }, endLoc: { line: 65, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 60, col: 37 }, endLoc: { line: 62, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 63, col: 3 }, endLoc: { line: 65, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 59, col: 11 }, endLoc: { line: 59, col: 55 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 60, col: 7 }, endLoc: { line: 60, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 }, 5: { name: "alphaOf", count: 0, regions: { 0: { startLoc: { line: 67, col: 1 }, endLoc: { line: 70, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 68, col: 3 }, endLoc: { line: 70, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 68, col: 13 }, endLoc: { line: 68, col: 69 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 69, col: 10 }, endLoc: { line: 69, col: 67 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "toHsl", count: 0, regions: { 0: { startLoc: { line: 72, col: 1 }, endLoc: { line: 90, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 77, col: 16 }, endLoc: { line: 79, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 82, col: 20 }, endLoc: { line: 84, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 84, col: 10 }, endLoc: { line: 88, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 84, col: 27 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 86, col: 10 }, endLoc: { line: 88, col: 4 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 89, col: 3 }, endLoc: { line: 90, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 77, col: 7 }, endLoc: { line: 77, col: 14 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 82, col: 7 }, endLoc: { line: 82, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 84, col: 14 }, endLoc: { line: 84, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 89, col: 18 }, endLoc: { line: 89, col: 52 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 6 }, 7: { name: "fromHsl", count: 0, regions: { 0: { startLoc: { line: 92, col: 1 }, endLoc: { line: 120, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 99, col: 15 }, endLoc: { line: 102, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 102, col: 10 }, endLoc: { line: 117, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 102, col: 22 }, endLoc: { line: 105, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 105, col: 10 }, endLoc: { line: 117, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 105, col: 22 }, endLoc: { line: 108, col: 4 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 108, col: 10 }, endLoc: { line: 117, col: 4 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 108, col: 22 }, endLoc: { line: 111, col: 4 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 111, col: 10 }, endLoc: { line: 117, col: 4 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 111, col: 22 }, endLoc: { line: 114, col: 4 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 114, col: 10 }, endLoc: { line: 117, col: 4 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 118, col: 3 }, endLoc: { line: 120, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 99, col: 7 }, endLoc: { line: 99, col: 13 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 102, col: 14 }, endLoc: { line: 102, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 105, col: 14 }, endLoc: { line: 105, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 108, col: 14 }, endLoc: { line: 108, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 111, col: 14 }, endLoc: { line: 111, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 7 }, 8: { name: "channel", count: 0, regions: { 0: { startLoc: { line: 122, col: 1 }, endLoc: { line: 124, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 123, col: 3 }, endLoc: { line: 124, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 123, col: 10 }, endLoc: { line: 123, col: 71 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 8 }, 9: { name: "luminance", count: 0, regions: { 0: { startLoc: { line: 126, col: 1 }, endLoc: { line: 128, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 127, col: 3 }, endLoc: { line: 128, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "contrast", count: 0, regions: { 0: { startLoc: { line: 131, col: 1 }, endLoc: { line: 135, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 132, col: 3 }, endLoc: { line: 135, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "contrastOf", count: 0, regions: { 0: { startLoc: { line: 138, col: 1 }, endLoc: { line: 140, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 139, col: 3 }, endLoc: { line: 140, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "rgbaToHex", count: 0, regions: { 0: { startLoc: { line: 143, col: 1 }, endLoc: { line: 150, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 145, col: 19 }, endLoc: { line: 147, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 148, col: 3 }, endLoc: { line: 150, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 145, col: 7 }, endLoc: { line: 145, col: 17 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 12 }, 13: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 148, col: 15 }, endLoc: { line: 148, col: 69 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 13 }, 14: { name: "mix", count: 0, regions: { 0: { startLoc: { line: 153, col: 1 }, endLoc: { line: 155, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 154, col: 3 }, endLoc: { line: 155, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 14 }, 15: { name: "css", count: 0, regions: { 0: { startLoc: { line: 157, col: 1 }, endLoc: { line: 162, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 158, col: 3 }, endLoc: { line: 162, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "inkDisplayColor", count: 0, regions: { 0: { startLoc: { line: 172, col: 1 }, endLoc: { line: 209, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 174, col: 22 }, endLoc: { line: 176, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 179, col: 26 }, endLoc: { line: 181, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 188, col: 68 }, endLoc: { line: 191, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 191, col: 10 }, endLoc: { line: 206, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 191, col: 45 }, endLoc: { line: 194, col: 4 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 194, col: 10 }, endLoc: { line: 206, col: 4 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 194, col: 29 }, endLoc: { line: 197, col: 4 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 197, col: 10 }, endLoc: { line: 206, col: 4 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 201, col: 5 }, endLoc: { line: 204, col: 6 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 207, col: 3 }, endLoc: { line: 209, col: 2 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 205, col: 5 }, endLoc: { line: 206, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 174, col: 7 }, endLoc: { line: 174, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 179, col: 7 }, endLoc: { line: 179, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 188, col: 7 }, endLoc: { line: 188, col: 66 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 190, col: 14 }, endLoc: { line: 190, col: 83 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 191, col: 14 }, endLoc: { line: 191, col: 43 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 5: { startLoc: { line: 194, col: 14 }, endLoc: { line: 194, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 16 } }, exeLine: { 0: 3, 1: 4, 2: 11, 3: 12, 4: 13, 5: 15, 6: 16, 7: 18, 8: 19, 9: 20, 10: 21, 11: 22, 12: 26, 13: 27, 14: 28, 15: 30, 16: 33, 17: 34, 18: 35, 19: 36, 20: 38, 21: 39, 22: 40, 23: 41, 24: 45, 25: 46, 26: 47, 27: 48, 28: 50, 29: 51, 30: 52, 31: 53, 32: 58, 33: 59, 34: 60, 35: 61, 36: 63, 37: 64, 38: 67, 39: 68, 40: 69, 41: 72, 42: 73, 43: 74, 44: 75, 45: 76, 46: 77, 47: 78, 48: 80, 49: 81, 50: 82, 51: 83, 52: 84, 53: 85, 54: 86, 55: 87, 56: 89, 57: 92, 58: 93, 59: 94, 60: 95, 61: 96, 62: 97, 63: 98, 64: 99, 65: 100, 66: 101, 67: 102, 68: 103, 69: 104, 70: 105, 71: 106, 72: 107, 73: 108, 74: 109, 75: 110, 76: 111, 77: 112, 78: 113, 79: 114, 80: 115, 81: 116, 82: 118, 83: 119, 84: 122, 85: 123, 86: 126, 87: 127, 88: 131, 89: 132, 90: 133, 91: 134, 92: 138, 93: 139, 94: 143, 95: 144, 96: 145, 97: 146, 98: 148, 99: 149, 100: 153, 101: 154, 102: 157, 103: 158, 104: 159, 105: 160, 106: 161, 107: 164, 108: 172, 109: 173, 110: 174, 111: 175, 112: 177, 113: 178, 114: 179, 115: 180, 116: 182, 117: 183, 118: 184, 119: 185, 120: 186, 121: 187, 122: 188, 123: 190, 124: 191, 125: 193, 126: 194, 127: 196, 128: 197, 129: 199, 130: 200, 131: 201, 132: 202, 133: 203, 134: 205, 135: 207, 136: 208 } });
// Pages in the dark theme (PAG-23, design/dark-pages.md). With "Tinted" the page turns dark gray
// and ink is adjusted for display only; stored colors never change. With "Paper" (the default)
// and in the light theme, pages and ink are drawn as they are.
/** How the page itself is painted. */
export class PagePaint {
    page: string;
    templateLine: string;
    /** Hairline around the page. */
    edge: string;
    tinted: boolean;
    constructor(page: string, templateLine: string, edge: string, tinted: boolean) {
        bjccovmvph52eq.instrumentFunction(0);
        bjccovmvph52eq.instrumentRegion(0, 1);
        this.page = page;
        this.templateLine = templateLine;
        this.edge = edge;
        this.tinted = tinted;
    }
}
export function pagePaint(colors: ThemeColors, darkTheme: boolean, tintedSetting: boolean): PagePaint {
    bjccovmvph52eq.instrumentFunction(1);
    if (darkTheme && tintedSetting) {
        bjccovmvph52eq.instrumentBranch(1, 0, true);
        bjccovmvph52eq.instrumentRegion(1, 1);
        return new PagePaint(colors.pageTinted, colors.templateLineTinted, colors.pageEdgeTinted, true);
    }
    else {
        bjccovmvph52eq.instrumentBranch(1, 0, false);
    }
    bjccovmvph52eq.instrumentRegion(1, 2);
    return new PagePaint(colors.page, colors.templateLine, colors.outline, false);
}
class Rgb {
    r: number;
    g: number;
    b: number;
    constructor(r: number, g: number, b: number) {
        bjccovmvph52eq.instrumentFunction(2);
        bjccovmvph52eq.instrumentRegion(2, 1);
        this.r = r;
        this.g = g;
        this.b = b;
    }
}
class Hsl {
    h: number;
    s: number;
    l: number;
    constructor(h: number, s: number, l: number) {
        bjccovmvph52eq.instrumentFunction(3);
        bjccovmvph52eq.instrumentRegion(3, 1);
        this.h = h;
        this.s = s;
        this.l = l;
    }
}
/** Parses '#RRGGBB', '#RRGGBBAA' (core) or '#AARRGGBB' (tokens, when `alphaFirst`). */
function parseRgb(hex: string, alphaFirst: boolean): Rgb {
    bjccovmvph52eq.instrumentFunction(4);
    let h = hex.startsWith('#') ? (bjccovmvph52eq.instrumentBranch(4, 0, true), hex.substring(1)) : (bjccovmvph52eq.instrumentBranch(4, 0, false), hex);
    if (h.length === 8 && alphaFirst) {
        bjccovmvph52eq.instrumentBranch(4, 1, true);
        bjccovmvph52eq.instrumentRegion(4, 1);
        h = h.substring(2);
    }
    else {
        bjccovmvph52eq.instrumentBranch(4, 1, false);
    }
    bjccovmvph52eq.instrumentRegion(4, 2);
    return new Rgb(parseInt(h.substring(0, 2), 16) / 255, parseInt(h.substring(2, 4), 16) / 255, parseInt(h.substring(4, 6), 16) / 255);
}
function alphaOf(coreHex: string): number {
    bjccovmvph52eq.instrumentFunction(5);
    bjccovmvph52eq.instrumentRegion(5, 1);
    const h = coreHex.startsWith('#') ? (bjccovmvph52eq.instrumentBranch(5, 0, true), coreHex.substring(1)) : (bjccovmvph52eq.instrumentBranch(5, 0, false), coreHex);
    return h.length >= 8 ? (bjccovmvph52eq.instrumentBranch(5, 1, true), parseInt(h.substring(6, 8), 16) / 255) : (bjccovmvph52eq.instrumentBranch(5, 1, false), 1);
}
function toHsl(c: Rgb): Hsl {
    bjccovmvph52eq.instrumentFunction(6);
    const max = Math.max(c.r, c.g, c.b);
    const min = Math.min(c.r, c.g, c.b);
    const l = (max + min) / 2;
    const d = max - min;
    if (d === 0) {
        bjccovmvph52eq.instrumentBranch(6, 0, true);
        bjccovmvph52eq.instrumentRegion(6, 1);
        return new Hsl(0, 0, l);
    }
    else {
        bjccovmvph52eq.instrumentBranch(6, 0, false);
    }
    const s = d / (1 - Math.abs(2 * l - 1));
    let h = 0;
    if (max === c.r) {
        bjccovmvph52eq.instrumentBranch(6, 1, true);
        bjccovmvph52eq.instrumentRegion(6, 2);
        h = ((c.g - c.b) / d) % 6;
    }
    else {
        bjccovmvph52eq.instrumentBranch(6, 1, false);
        bjccovmvph52eq.instrumentRegion(6, 3);
        if (max === c.g) {
            bjccovmvph52eq.instrumentBranch(6, 2, true);
            bjccovmvph52eq.instrumentRegion(6, 4);
            h = (c.b - c.r) / d + 2;
        }
        else {
            bjccovmvph52eq.instrumentBranch(6, 2, false);
            bjccovmvph52eq.instrumentRegion(6, 5);
            h = (c.r - c.g) / d + 4;
        }
    }
    bjccovmvph52eq.instrumentRegion(6, 6);
    return new Hsl(h * 60 < 0 ? (bjccovmvph52eq.instrumentBranch(6, 3, true), h * 60 + 360) : (bjccovmvph52eq.instrumentBranch(6, 3, false), h * 60), s, l);
}
function fromHsl(c: Hsl): Rgb {
    bjccovmvph52eq.instrumentFunction(7);
    const chroma = (1 - Math.abs(2 * c.l - 1)) * c.s;
    const hp = c.h / 60;
    const x = chroma * (1 - Math.abs(hp % 2 - 1));
    let r = 0;
    let g = 0;
    let b = 0;
    if (hp < 1) {
        bjccovmvph52eq.instrumentBranch(7, 0, true);
        bjccovmvph52eq.instrumentRegion(7, 1);
        r = chroma;
        g = x;
    }
    else {
        bjccovmvph52eq.instrumentBranch(7, 0, false);
        bjccovmvph52eq.instrumentRegion(7, 2);
        if (hp < 2) {
            bjccovmvph52eq.instrumentBranch(7, 1, true);
            bjccovmvph52eq.instrumentRegion(7, 3);
            r = x;
            g = chroma;
        }
        else {
            bjccovmvph52eq.instrumentBranch(7, 1, false);
            bjccovmvph52eq.instrumentRegion(7, 4);
            if (hp < 3) {
                bjccovmvph52eq.instrumentBranch(7, 2, true);
                bjccovmvph52eq.instrumentRegion(7, 5);
                g = chroma;
                b = x;
            }
            else {
                bjccovmvph52eq.instrumentBranch(7, 2, false);
                bjccovmvph52eq.instrumentRegion(7, 6);
                if (hp < 4) {
                    bjccovmvph52eq.instrumentBranch(7, 3, true);
                    bjccovmvph52eq.instrumentRegion(7, 7);
                    g = x;
                    b = chroma;
                }
                else {
                    bjccovmvph52eq.instrumentBranch(7, 3, false);
                    bjccovmvph52eq.instrumentRegion(7, 8);
                    if (hp < 5) {
                        bjccovmvph52eq.instrumentBranch(7, 4, true);
                        bjccovmvph52eq.instrumentRegion(7, 9);
                        r = x;
                        b = chroma;
                    }
                    else {
                        bjccovmvph52eq.instrumentBranch(7, 4, false);
                        bjccovmvph52eq.instrumentRegion(7, 10);
                        r = chroma;
                        b = x;
                    }
                }
            }
        }
    }
    bjccovmvph52eq.instrumentRegion(7, 11);
    const m = c.l - chroma / 2;
    return new Rgb(r + m, g + m, b + m);
}
function channel(v: number): number {
    bjccovmvph52eq.instrumentFunction(8);
    bjccovmvph52eq.instrumentRegion(8, 1);
    return v <= 0.04045 ? (bjccovmvph52eq.instrumentBranch(8, 0, true), v / 12.92) : (bjccovmvph52eq.instrumentBranch(8, 0, false), Math.pow((v + 0.055) / 1.055, 2.4));
}
function luminance(c: Rgb): number {
    bjccovmvph52eq.instrumentFunction(9);
    bjccovmvph52eq.instrumentRegion(9, 1);
    return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}
/** WCAG 2 contrast ratio. */
function contrast(a: Rgb, b: Rgb): number {
    bjccovmvph52eq.instrumentFunction(10);
    bjccovmvph52eq.instrumentRegion(10, 1);
    const la = luminance(a);
    const lb = luminance(b);
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}
/** WCAG 2 contrast ratio of two '#RRGGBB' colors. */
export function contrastOf(a: string, b: string): number {
    bjccovmvph52eq.instrumentFunction(11);
    bjccovmvph52eq.instrumentRegion(11, 1);
    return contrast(parseRgb(a, false), parseRgb(b, false));
}
/** Parses the rgba() string this file produces, back to '#RRGGBB'. */
export function rgbaToHex(rgba: string): string {
    bjccovmvph52eq.instrumentFunction(12);
    const m = /rgba\((\d+),(\d+),(\d+)/.exec(rgba);
    if (m === null) {
        bjccovmvph52eq.instrumentBranch(12, 0, true);
        bjccovmvph52eq.instrumentRegion(12, 1);
        return '#000000';
    }
    else {
        bjccovmvph52eq.instrumentBranch(12, 0, false);
    }
    bjccovmvph52eq.instrumentRegion(12, 2);
    const hex = (v: string) => { bjccovmvph52eq.instrumentFunction(13); return Number(v).toString(16).padStart(2, '0'); };
    return `#${hex(m[1])}${hex(m[2])}${hex(m[3])}`.toUpperCase();
}
/** a + (b - a) * t per channel. */
function mix(a: Rgb, b: Rgb, t: number): Rgb {
    bjccovmvph52eq.instrumentFunction(14);
    bjccovmvph52eq.instrumentRegion(14, 1);
    return new Rgb(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);
}
function css(c: Rgb, alpha: number): string {
    bjccovmvph52eq.instrumentFunction(15);
    bjccovmvph52eq.instrumentRegion(15, 1);
    const r = Math.round(Math.min(1, Math.max(0, c.r)) * 255);
    const g = Math.round(Math.min(1, Math.max(0, c.g)) * 255);
    const b = Math.round(Math.min(1, Math.max(0, c.b)) * 255);
    return `rgba(${r},${g},${b},${alpha.toFixed(3)})`;
}
const cache: Map<string, string> = new Map();
/**
 * The canvas color for a stroke. `coreHex` is the stored '#RRGGBBAA'; `opacity` the tool's
 * opacity from the core. On a tinted page the rules of design/dark-pages.md apply:
 * neutral ink flips its lightness, white ink stays near white, colored ink is lifted to 5:1,
 * highlighters are dimmed.
 */
export function inkDisplayColor(coreHex: string, opacity: number, tool: string, paint: PagePaint, colors: ThemeColors): string {
    bjccovmvph52eq.instrumentFunction(16);
    if (!paint.tinted) {
        bjccovmvph52eq.instrumentBranch(16, 0, true);
        bjccovmvph52eq.instrumentRegion(16, 1);
        return canvasColor(coreHex, opacity);
    }
    else {
        bjccovmvph52eq.instrumentBranch(16, 0, false);
    }
    const key = `${coreHex}|${opacity}|${tool}|${paint.page}`;
    const hit = cache.get(key);
    if (hit !== undefined) {
        bjccovmvph52eq.instrumentBranch(16, 1, true);
        bjccovmvph52eq.instrumentRegion(16, 2);
        return hit;
    }
    else {
        bjccovmvph52eq.instrumentBranch(16, 1, false);
    }
    const page = parseRgb(paint.page, true);
    const ink = parseRgb(coreHex, false);
    const alpha = alphaOf(coreHex) * opacity;
    const hsl = toHsl(ink);
    const chroma = Math.max(ink.r, ink.g, ink.b) - Math.min(ink.r, ink.g, ink.b);
    let result = '';
    if (tool === 'highlighter' || (hsl.l >= 0.72 && chroma >= 0.10)) {
        bjccovmvph52eq.instrumentBranch(16, 2, true);
        bjccovmvph52eq.instrumentRegion(16, 3);
        // Rule 4: a translucent highlighter keeps its color and is dimmed through alpha.
        result = alpha < 1 ? (bjccovmvph52eq.instrumentBranch(16, 3, true), css(ink, alpha * 0.62)) : (bjccovmvph52eq.instrumentBranch(16, 3, false), css(mix(ink, page, 0.62), alpha));
    }
    else {
        bjccovmvph52eq.instrumentBranch(16, 2, false);
        bjccovmvph52eq.instrumentRegion(16, 4);
        if (chroma < 0.10 && hsl.l >= 0.9) {
            bjccovmvph52eq.instrumentBranch(16, 4, true);
            bjccovmvph52eq.instrumentRegion(16, 5);
            // Rule 2: white ink.
            result = css(parseRgb('#F4F6F6', false), alpha);
        }
        else {
            bjccovmvph52eq.instrumentBranch(16, 4, false);
            bjccovmvph52eq.instrumentRegion(16, 6);
            if (chroma < 0.10) {
                bjccovmvph52eq.instrumentBranch(16, 5, true);
                bjccovmvph52eq.instrumentRegion(16, 7);
                // Rule 1: neutral ink flips its lightness onto the page.
                result = css(mix(parseRgb(colors.inkDisplayCap, true), page, hsl.l), alpha);
            }
            else {
                bjccovmvph52eq.instrumentBranch(16, 5, false);
                bjccovmvph52eq.instrumentRegion(16, 8);
                // Rule 3: colored ink keeps its hue; lightness rises until 5:1 against the page.
                let lifted = ink;
                let l = hsl.l;
                while (contrast(lifted, page) < 5 && l < 0.97) {
                    bjccovmvph52eq.instrumentRegion(16, 9);
                    l = Math.min(0.97, l + 0.01);
                    lifted = fromHsl(new Hsl(hsl.h, hsl.s, l));
                }
                bjccovmvph52eq.instrumentRegion(16, 11);
                result = css(lifted, alpha);
            }
        }
    }
    bjccovmvph52eq.instrumentRegion(16, 10);
    cache.set(key, result);
    return result;
}
