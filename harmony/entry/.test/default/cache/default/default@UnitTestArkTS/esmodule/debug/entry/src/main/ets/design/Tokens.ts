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
let bjccovmvph52ef = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/design/Tokens.ets", hash: "5ca382e4028b19d74fab85f4285579a09fd8e286dd787d02fd5a017053d726ba", lineCnt: 375, count: 0, projectPath: "", functions: { 0: { name: "themeColors", count: 0, regions: { 0: { startLoc: { line: 223, col: 1 }, endLoc: { line: 238, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 225, col: 5 }, endLoc: { line: 226, col: 20 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 227, col: 5 }, endLoc: { line: 228, col: 19 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 229, col: 5 }, endLoc: { line: 230, col: 20 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 231, col: 5 }, endLoc: { line: 232, col: 22 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 233, col: 5 }, endLoc: { line: 234, col: 21 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 235, col: 5 }, endLoc: { line: 236, col: 19 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 225, col: 10 }, endLoc: { line: 225, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 1: { startLoc: { line: 227, col: 10 }, endLoc: { line: 227, col: 16 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 2: { startLoc: { line: 229, col: 10 }, endLoc: { line: 229, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 3: { startLoc: { line: 231, col: 10 }, endLoc: { line: 231, col: 20 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 4: { startLoc: { line: 233, col: 10 }, endLoc: { line: 233, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 5: { startLoc: { line: 235, col: 5 }, endLoc: { line: 235, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 } }, ignored: 0, index: 0 } }, exeLine: { 0: 9, 1: 10, 2: 11, 3: 12, 4: 13, 5: 14, 6: 15, 7: 16, 8: 17, 9: 18, 10: 19, 11: 20, 12: 21, 13: 22, 14: 23, 15: 24, 16: 25, 17: 26, 18: 27, 19: 28, 20: 29, 21: 30, 22: 31, 23: 32, 24: 33, 25: 34, 26: 35, 27: 36, 28: 39, 29: 40, 30: 41, 31: 42, 32: 43, 33: 44, 34: 45, 35: 46, 36: 47, 37: 48, 38: 49, 39: 50, 40: 51, 41: 52, 42: 53, 43: 54, 44: 55, 45: 56, 46: 57, 47: 58, 48: 59, 49: 60, 50: 61, 51: 62, 52: 63, 53: 64, 54: 65, 55: 66, 56: 69, 57: 70, 58: 71, 59: 72, 60: 73, 61: 74, 62: 75, 63: 76, 64: 77, 65: 78, 66: 79, 67: 80, 68: 81, 69: 82, 70: 83, 71: 84, 72: 85, 73: 86, 74: 87, 75: 88, 76: 89, 77: 90, 78: 91, 79: 92, 80: 93, 81: 94, 82: 95, 83: 96, 84: 99, 85: 100, 86: 101, 87: 102, 88: 103, 89: 104, 90: 105, 91: 106, 92: 107, 93: 108, 94: 109, 95: 110, 96: 111, 97: 112, 98: 113, 99: 114, 100: 115, 101: 116, 102: 117, 103: 118, 104: 119, 105: 120, 106: 121, 107: 122, 108: 123, 109: 124, 110: 125, 111: 126, 112: 129, 113: 130, 114: 131, 115: 132, 116: 133, 117: 134, 118: 135, 119: 136, 120: 137, 121: 138, 122: 139, 123: 140, 124: 141, 125: 142, 126: 143, 127: 144, 128: 145, 129: 146, 130: 147, 131: 148, 132: 149, 133: 150, 134: 151, 135: 152, 136: 153, 137: 154, 138: 155, 139: 156, 140: 159, 141: 160, 142: 161, 143: 162, 144: 163, 145: 164, 146: 165, 147: 166, 148: 167, 149: 168, 150: 169, 151: 170, 152: 171, 153: 172, 154: 173, 155: 174, 156: 175, 157: 176, 158: 177, 159: 178, 160: 179, 161: 180, 162: 181, 163: 182, 164: 183, 165: 184, 166: 185, 167: 186, 168: 189, 169: 190, 170: 191, 171: 192, 172: 193, 173: 194, 174: 195, 175: 196, 176: 197, 177: 198, 178: 199, 179: 200, 180: 201, 181: 202, 182: 203, 183: 204, 184: 205, 185: 206, 186: 207, 187: 208, 188: 209, 189: 210, 190: 211, 191: 212, 192: 213, 193: 214, 194: 215, 195: 216, 196: 219, 197: 221, 198: 223, 199: 224, 200: 225, 201: 226, 202: 227, 203: 228, 204: 229, 205: 230, 206: 231, 207: 232, 208: 233, 209: 234, 210: 235, 211: 236, 212: 241, 213: 242, 214: 243, 215: 244, 216: 245, 217: 246, 218: 247, 219: 248, 220: 249, 221: 250, 222: 251, 223: 252, 224: 253, 225: 254, 226: 255, 227: 256, 228: 257, 229: 261, 230: 262, 231: 263, 232: 264, 233: 265, 234: 266, 235: 267, 236: 268, 237: 271, 238: 272, 239: 273, 240: 274, 241: 275, 242: 276, 243: 279, 244: 280, 245: 281, 246: 282, 247: 283, 248: 284, 249: 285, 250: 286, 251: 289, 252: 290, 253: 291, 254: 292, 255: 293, 256: 294, 257: 295, 258: 296, 259: 297, 260: 298, 261: 299, 262: 300, 263: 301, 264: 302, 265: 303, 266: 304, 267: 305, 268: 308, 269: 309, 270: 310, 271: 311, 272: 312, 273: 313, 274: 314, 275: 315, 276: 316, 277: 317, 278: 318, 279: 319, 280: 320, 281: 321, 282: 322, 283: 323, 284: 324, 285: 327, 286: 328, 287: 329, 288: 330, 289: 331, 290: 332, 291: 333, 292: 334, 293: 335, 294: 336, 295: 337, 296: 338, 297: 339, 298: 340, 299: 341, 300: 342, 301: 343, 302: 347, 303: 348, 304: 349, 305: 350, 306: 351, 307: 355, 308: 356, 309: 357, 310: 360, 311: 361, 312: 362, 313: 363, 314: 364, 315: 365, 316: 366, 317: 367, 318: 368, 319: 369, 320: 370, 321: 371, 322: 372, 323: 373 } });
// Generated by tools/tokens/generate.py, do not edit.
// SPDX-License-Identifier: GPL-3.0-or-later
// Colors are '#RRGGBB' or '#AARRGGBB' strings. Sizes are vp; font sizes and line
// heights are fp (the ArkUI default for a number in fontSize and lineHeight).
// Durations are milliseconds.
/** Semantic colors for one theme. Every theme has the same fields. */
export interface ThemeColors {
    surface: string;
    surfaceRaised: string;
    surfaceSunken: string;
    outline: string;
    outlineStrong: string;
    onSurface: string;
    onSurfaceMuted: string;
    accent: string;
    onAccent: string;
    accentContainer: string;
    onAccentContainer: string;
    danger: string;
    onDanger: string;
    dangerContainer: string;
    warning: string;
    warningContainer: string;
    success: string;
    successContainer: string;
    focusRing: string;
    page: string;
    pageTinted: string;
    templateLine: string;
    templateLineTinted: string;
    pageEdgeTinted: string;
    inkDisplayCap: string;
    lasso: string;
    scrim: string;
}
export const light: ThemeColors = {
    surface: '#F6F8F8',
    surfaceRaised: '#FFFFFF',
    surfaceSunken: '#E9EEEE',
    outline: '#D3DCDC',
    outlineStrong: '#6F8284',
    onSurface: '#152022',
    onSurfaceMuted: '#4B5B5D',
    accent: '#00687A',
    onAccent: '#FFFFFF',
    accentContainer: '#D2EDF1',
    onAccentContainer: '#003842',
    danger: '#B3261E',
    onDanger: '#FFFFFF',
    dangerContainer: '#FBE3E0',
    warning: '#7D4F00',
    warningContainer: '#FBEFD6',
    success: '#1D5D9E',
    successContainer: '#DCE8F6',
    focusRing: '#00687A',
    page: '#FFFFFF',
    pageTinted: '#FFFFFF',
    templateLine: '#BCD0E2',
    templateLineTinted: '#BCD0E2',
    pageEdgeTinted: '#00000000',
    inkDisplayCap: '#1A1A1A',
    lasso: '#00687A',
    scrim: '#660A1416'
};
export const dark: ThemeColors = {
    surface: '#121718',
    surfaceRaised: '#1B2223',
    surfaceSunken: '#0B0F10',
    outline: '#2C3637',
    outlineStrong: '#7B8E90',
    onSurface: '#E5EDED',
    onSurfaceMuted: '#A3B2B3',
    accent: '#5CC8D6',
    onAccent: '#00262D',
    accentContainer: '#123F47',
    onAccentContainer: '#C8F0F5',
    danger: '#FF8F80',
    onDanger: '#3B0905',
    dangerContainer: '#43160F',
    warning: '#F0B44B',
    warningContainer: '#3A2908',
    success: '#8FBAF0',
    successContainer: '#14304D',
    focusRing: '#5CC8D6',
    page: '#FFFFFF',
    pageTinted: '#25292A',
    templateLine: '#BCD0E2',
    templateLineTinted: '#434A4E',
    pageEdgeTinted: '#14FFFFFF',
    inkDisplayCap: '#ECECEC',
    lasso: '#00687A',
    scrim: '#99000000'
};
export const paper: ThemeColors = {
    surface: '#F5F0E6',
    surfaceRaised: '#FBF8F1',
    surfaceSunken: '#EBE4D5',
    outline: '#D9CFBB',
    outlineStrong: '#857A64',
    onSurface: '#28231A',
    onSurfaceMuted: '#5B5344',
    accent: '#005F6F',
    onAccent: '#FFFFFF',
    accentContainer: '#D5E7E2',
    onAccentContainer: '#00353E',
    danger: '#A8281F',
    onDanger: '#FFFFFF',
    dangerContainer: '#F6DCD3',
    warning: '#774B00',
    warningContainer: '#F3E3C2',
    success: '#1F5893',
    successContainer: '#DCE3EA',
    focusRing: '#005F6F',
    page: '#FBF7EE',
    pageTinted: '#FBF7EE',
    templateLine: '#D6C9AD',
    templateLineTinted: '#D6C9AD',
    pageEdgeTinted: '#00000000',
    inkDisplayCap: '#1A1A1A',
    lasso: '#005F6F',
    scrim: '#6628231A'
};
export const hcLight: ThemeColors = {
    surface: '#FFFFFF',
    surfaceRaised: '#FFFFFF',
    surfaceSunken: '#EEEEEE',
    outline: '#595959',
    outlineStrong: '#000000',
    onSurface: '#000000',
    onSurfaceMuted: '#2E2E2E',
    accent: '#004753',
    onAccent: '#FFFFFF',
    accentContainer: '#C9EAEF',
    onAccentContainer: '#00232A',
    danger: '#8A1209',
    onDanger: '#FFFFFF',
    dangerContainer: '#FBE3E0',
    warning: '#553300',
    warningContainer: '#FBEFD6',
    success: '#0D3E72',
    successContainer: '#DCE8F6',
    focusRing: '#000000',
    page: '#FFFFFF',
    pageTinted: '#FFFFFF',
    templateLine: '#7F9BB6',
    templateLineTinted: '#7F9BB6',
    pageEdgeTinted: '#00000000',
    inkDisplayCap: '#000000',
    lasso: '#004753',
    scrim: '#99000000'
};
export const hcDark: ThemeColors = {
    surface: '#000000',
    surfaceRaised: '#0E0E0E',
    surfaceSunken: '#000000',
    outline: '#8A8A8A',
    outlineStrong: '#FFFFFF',
    onSurface: '#FFFFFF',
    onSurfaceMuted: '#D9D9D9',
    accent: '#8FE3EE',
    onAccent: '#000000',
    accentContainer: '#003A43',
    onAccentContainer: '#E0FAFD',
    danger: '#FFB4A8',
    onDanger: '#000000',
    dangerContainer: '#3A0D07',
    warning: '#FFD27A',
    warningContainer: '#332200',
    success: '#B8D5FF',
    successContainer: '#0C2440',
    focusRing: '#FFFFFF',
    page: '#FFFFFF',
    pageTinted: '#000000',
    templateLine: '#7F9BB6',
    templateLineTinted: '#6B767C',
    pageEdgeTinted: '#29FFFFFF',
    inkDisplayCap: '#FFFFFF',
    lasso: '#004753',
    scrim: '#CC000000'
};
export const eink: ThemeColors = {
    surface: '#FFFFFF',
    surfaceRaised: '#FFFFFF',
    surfaceSunken: '#D0D0D0',
    outline: '#8C8C8C',
    outlineStrong: '#000000',
    onSurface: '#000000',
    onSurfaceMuted: '#4A4A4A',
    accent: '#000000',
    onAccent: '#FFFFFF',
    accentContainer: '#D0D0D0',
    onAccentContainer: '#000000',
    danger: '#000000',
    onDanger: '#FFFFFF',
    dangerContainer: '#FFFFFF',
    warning: '#000000',
    warningContainer: '#FFFFFF',
    success: '#000000',
    successContainer: '#FFFFFF',
    focusRing: '#000000',
    page: '#FFFFFF',
    pageTinted: '#FFFFFF',
    templateLine: '#8C8C8C',
    templateLineTinted: '#8C8C8C',
    pageEdgeTinted: '#00000000',
    inkDisplayCap: '#000000',
    lasso: '#000000',
    scrim: '#80000000'
};
export type ThemeId = 'light' | 'dark' | 'paper' | 'hc-light' | 'hc-dark' | 'eink';
export const themeIds: ThemeId[] = ['light', 'dark', 'paper', 'hc-light', 'hc-dark', 'eink'];
export function themeColors(id: ThemeId): ThemeColors {
    bjccovmvph52ef.instrumentFunction(0);
    switch (id) {
        case 'light':
            bjccovmvph52ef.instrumentBranch(0, 0, true);
            bjccovmvph52ef.instrumentRegion(0, 1);
            return light;
        case 'dark':
            bjccovmvph52ef.instrumentBranch(0, 1, true);
            bjccovmvph52ef.instrumentRegion(0, 2);
            return dark;
        case 'paper':
            bjccovmvph52ef.instrumentBranch(0, 2, true);
            bjccovmvph52ef.instrumentRegion(0, 3);
            return paper;
        case 'hc-light':
            bjccovmvph52ef.instrumentBranch(0, 3, true);
            bjccovmvph52ef.instrumentRegion(0, 4);
            return hcLight;
        case 'hc-dark':
            bjccovmvph52ef.instrumentBranch(0, 4, true);
            bjccovmvph52ef.instrumentRegion(0, 5);
            return hcDark;
        default: // 'eink'
            bjccovmvph52ef.instrumentBranch(0, 5, true);
            bjccovmvph52ef.instrumentRegion(0, 6);
            return eink;
    }
}
/** Default pen and highlighter colors. The same in every theme. */
export class Ink {
    static readonly inkBlack: string = '#1A1A1A';
    static readonly inkGray: string = '#6B6B6B';
    static readonly inkBlue: string = '#1F5FBF';
    static readonly inkLightBlue: string = '#3FA7E0';
    static readonly inkRed: string = '#D62828';
    static readonly inkPink: string = '#E0559B';
    static readonly inkGreen: string = '#2A9D4B';
    static readonly inkOlive: string = '#7A8B2E';
    static readonly inkOrange: string = '#F07F1A';
    static readonly inkBrown: string = '#8A5A2B';
    static readonly inkPurple: string = '#7B3FB8';
    static readonly inkWhite: string = '#FFFFFF';
    static readonly hlYellow: string = '#FFE14D';
    static readonly hlGreen: string = '#9BE67A';
    static readonly hlPink: string = '#FF9CCB';
    static readonly hlBlue: string = '#8CCBFF';
}
/** Spacing on a 4vp grid: s1 is 4, s6 is 24. */
export class Spacing {
    static readonly s1: number = 4;
    static readonly s2: number = 8;
    static readonly s3: number = 12;
    static readonly s4: number = 16;
    static readonly s6: number = 24;
    static readonly s8: number = 32;
    static readonly s12: number = 48;
}
export class Radius {
    static readonly s: number = 6;
    static readonly m: number = 10;
    static readonly l: number = 16;
    static readonly xl: number = 24;
    static readonly full: number = 999;
}
export class Size {
    static readonly hitTarget: number = 44;
    static readonly toolButton: number = 44;
    static readonly toolbarHeight: number = 56;
    static readonly tabHeight: number = 40;
    static readonly swatch: number = 28;
    static readonly sidebarWidth: number = 264;
    static readonly focusWidth: number = 2;
}
export class TypeSize {
    static readonly largeTitle: number = 34;
    static readonly title: number = 22;
    static readonly headline: number = 17;
    static readonly body: number = 17;
    static readonly callout: number = 16;
    static readonly subhead: number = 15;
    static readonly footnote: number = 13;
    static readonly caption: number = 12;
    static readonly mdH1: number = 30;
    static readonly mdH2: number = 24;
    static readonly mdH3: number = 20;
    static readonly mdBody: number = 18;
    static readonly mdQuote: number = 18;
    static readonly arBody: number = 18;
    static readonly arHeading: number = 26;
    static readonly code: number = 15;
}
export class LineHeight {
    static readonly largeTitle: number = 41;
    static readonly title: number = 28;
    static readonly headline: number = 22;
    static readonly body: number = 22;
    static readonly callout: number = 21;
    static readonly subhead: number = 20;
    static readonly footnote: number = 18;
    static readonly caption: number = 16;
    static readonly mdH1: number = 38;
    static readonly mdH2: number = 32;
    static readonly mdH3: number = 28;
    static readonly mdBody: number = 29;
    static readonly mdQuote: number = 29;
    static readonly arBody: number = 36;
    static readonly arHeading: number = 44;
    static readonly code: number = 22;
}
export class FontWeights {
    static readonly largeTitle: number = 700;
    static readonly title: number = 600;
    static readonly headline: number = 600;
    static readonly body: number = 400;
    static readonly callout: number = 500;
    static readonly subhead: number = 400;
    static readonly footnote: number = 400;
    static readonly caption: number = 500;
    static readonly mdH1: number = 600;
    static readonly mdH2: number = 600;
    static readonly mdH3: number = 600;
    static readonly mdBody: number = 400;
    static readonly mdQuote: number = 400;
    static readonly arBody: number = 400;
    static readonly arHeading: number = 600;
    static readonly code: number = 400;
}
/** Control points for curves.cubicBezierCurve(x1, y1, x2, y2). */
export interface Curve {
    x1: number;
    y1: number;
    x2: number;
    y2: number;
}
/** Arguments for curves.springMotion(response, dampingFraction). */
export interface Spring {
    response: number;
    dampingFraction: number;
}
export class Motion {
    static readonly short: number = 120;
    static readonly medium: number = 200;
    static readonly long: number = 300;
    static readonly extraLong: number = 400;
    static readonly stagger: number = 30;
    static readonly reduced: number = 0;
    static readonly easeOut: Curve = { x1: 0.2, y1: 0, x2: 0, y2: 1 };
    static readonly easeInOut: Curve = { x1: 0.4, y1: 0, x2: 0.2, y2: 1 };
    static readonly easeEmphasized: Curve = { x1: 0.3, y1: 0, x2: 0, y2: 1 };
    static readonly easeIn: Curve = { x1: 0.3, y1: 0, x2: 1, y2: 1 };
    static readonly springSnappy: Spring = { response: 0.3, dampingFraction: 0.85 };
    static readonly springSmooth: Spring = { response: 0.45, dampingFraction: 1 };
    static readonly springBouncy: Spring = { response: 0.4, dampingFraction: 0.7 };
}
