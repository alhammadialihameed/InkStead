import type { PenTool } from "@normalized:Y&&&libinkstead_ohos.so&";
import { IconPaths } from "@normalized:N&&&entry/src/main/ets/design/IconPaths&";
import { Ink } from "@normalized:N&&&entry/src/main/ets/design/Tokens&";
import { coreColor } from "@normalized:N&&&entry/src/main/ets/editor/InkGeometry&";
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
let bjccovmvph52hp = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/editor/PenState.ets", hash: "238aafdfed131b01df010e25a641377fcf1e12266cd8f0fadecce400dcc02978", lineCnt: 86, count: 0, projectPath: "", functions: { 0: { name: "isPenTool", count: 0, regions: { 0: { startLoc: { line: 33, col: 1 }, endLoc: { line: 35, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 34, col: 3 }, endLoc: { line: 35, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "penIndex", count: 0, regions: { 0: { startLoc: { line: 37, col: 1 }, endLoc: { line: 39, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 38, col: 3 }, endLoc: { line: 39, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "toolIcon", count: 0, regions: { 0: { startLoc: { line: 41, col: 1 }, endLoc: { line: 56, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 43, col: 5 }, endLoc: { line: 44, col: 36 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 45, col: 5 }, endLoc: { line: 46, col: 31 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 47, col: 5 }, endLoc: { line: 48, col: 36 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 49, col: 5 }, endLoc: { line: 50, col: 31 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 51, col: 5 }, endLoc: { line: 52, col: 30 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 53, col: 5 }, endLoc: { line: 54, col: 34 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 43, col: 10 }, endLoc: { line: 43, col: 20 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 1: { startLoc: { line: 45, col: 10 }, endLoc: { line: 45, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 2: { startLoc: { line: 47, col: 10 }, endLoc: { line: 47, col: 23 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 3: { startLoc: { line: 49, col: 10 }, endLoc: { line: 49, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 4: { startLoc: { line: 51, col: 10 }, endLoc: { line: 51, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 5: { startLoc: { line: 53, col: 5 }, endLoc: { line: 53, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 } }, ignored: 0, index: 2 }, 3: { name: "toolLabel", count: 0, regions: { 0: { startLoc: { line: 58, col: 1 }, endLoc: { line: 73, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 60, col: 5 }, endLoc: { line: 61, col: 45 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 62, col: 5 }, endLoc: { line: 63, col: 43 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 64, col: 5 }, endLoc: { line: 65, col: 48 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 66, col: 5 }, endLoc: { line: 67, col: 43 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 68, col: 5 }, endLoc: { line: 69, col: 42 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 70, col: 5 }, endLoc: { line: 71, col: 46 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 60, col: 10 }, endLoc: { line: 60, col: 20 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 1: { startLoc: { line: 62, col: 10 }, endLoc: { line: 62, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 2: { startLoc: { line: 64, col: 10 }, endLoc: { line: 64, col: 23 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 3: { startLoc: { line: 66, col: 10 }, endLoc: { line: 66, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 4: { startLoc: { line: 68, col: 10 }, endLoc: { line: 68, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 }, 5: { startLoc: { line: 70, col: 5 }, endLoc: { line: 70, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5 }, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "widthStep", count: 0, regions: { 0: { startLoc: { line: 76, col: 1 }, endLoc: { line: 85, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 79, col: 3 }, endLoc: { line: 83, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 80, col: 75 }, endLoc: { line: 82, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 84, col: 3 }, endLoc: { line: 85, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 77, col: 16 }, endLoc: { line: 77, col: 75 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 80, col: 9 }, endLoc: { line: 80, col: 73 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 } }, exeLine: { 0: 3, 1: 4, 2: 5, 3: 6, 4: 9, 5: 10, 6: 13, 7: 14, 8: 15, 9: 18, 10: 19, 11: 20, 12: 21, 13: 25, 14: 28, 15: 29, 16: 31, 17: 33, 18: 34, 19: 37, 20: 38, 21: 41, 22: 42, 23: 43, 24: 44, 25: 45, 26: 46, 27: 47, 28: 48, 29: 49, 30: 50, 31: 51, 32: 52, 33: 53, 34: 54, 35: 58, 36: 59, 37: 60, 38: 61, 39: 62, 40: 63, 41: 64, 42: 65, 43: 66, 44: 67, 45: 68, 46: 69, 47: 70, 48: 71, 49: 76, 50: 77, 51: 78, 52: 79, 53: 80, 54: 81, 55: 84 } });
/** Tools in the tray, in the order of design/app-frame.md. */
export const TRAY_TOOLS: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter', 'eraser', 'lasso'];
export const PEN_TOOLS: PenTool[] = ['ballpoint', 'fountain', 'pencil', 'highlighter'];
/** Width steps of the pen box in pt, with their labels in mm. The highlighter uses four times these. */
export const WIDTHS_PT: number[] = [1.4, 2.2, 3.4, 5, 7];
export const WIDTH_LABELS_MM: string[] = ['0.3', '0.5', '0.7', '1.0', '1.4'];
export const HIGHLIGHTER_FACTOR = 4;
/** Quick colors in the tray, and the full row in the pen box (flow 2 prototype). */
export const TRAY_COLORS: string[] = [Ink.inkBlack, Ink.inkBlue, Ink.inkRed];
export const PANEL_COLORS: string[] = [
    Ink.inkBlack, Ink.inkGray, Ink.inkBlue, Ink.inkLightBlue, Ink.inkRed, Ink.inkPink, Ink.inkGreen,
    Ink.inkOrange, Ink.inkPurple, Ink.hlYellow, Ink.hlGreen, Ink.hlPink
];
/** Eraser sizes in pt (radius). */
export const ERASER_RADII: number[] = [4, 8, 16];
/** Starting color and width per pen, as in the prototype. Index follows PEN_TOOLS. */
export const DEFAULT_PEN_COLORS: string[] = [
    coreColor(Ink.inkBlack), coreColor(Ink.inkBlue), coreColor(Ink.inkGray), coreColor(Ink.hlYellow)
];
export const DEFAULT_PEN_WIDTHS: number[] = [2.2, 3.4, 2.6, 16];
export function isPenTool(tool: string): boolean {
    bjccovmvph52hp.instrumentFunction(0);
    bjccovmvph52hp.instrumentRegion(0, 1);
    return PEN_TOOLS.indexOf(tool as PenTool) >= 0;
}
export function penIndex(tool: string): number {
    bjccovmvph52hp.instrumentFunction(1);
    bjccovmvph52hp.instrumentRegion(1, 1);
    return Math.max(0, PEN_TOOLS.indexOf(tool as PenTool));
}
export function toolIcon(tool: string): string {
    bjccovmvph52hp.instrumentFunction(2);
    switch (tool) {
        case 'fountain':
            bjccovmvph52hp.instrumentBranch(2, 0, true);
            bjccovmvph52hp.instrumentRegion(2, 1);
            return IconPaths.fountainPen;
        case 'pencil':
            bjccovmvph52hp.instrumentBranch(2, 1, true);
            bjccovmvph52hp.instrumentRegion(2, 2);
            return IconPaths.pencil;
        case 'highlighter':
            bjccovmvph52hp.instrumentBranch(2, 2, true);
            bjccovmvph52hp.instrumentRegion(2, 3);
            return IconPaths.highlighter;
        case 'eraser':
            bjccovmvph52hp.instrumentBranch(2, 3, true);
            bjccovmvph52hp.instrumentRegion(2, 4);
            return IconPaths.eraser;
        case 'lasso':
            bjccovmvph52hp.instrumentBranch(2, 4, true);
            bjccovmvph52hp.instrumentRegion(2, 5);
            return IconPaths.lasso;
        default:
            bjccovmvph52hp.instrumentBranch(2, 5, true);
            bjccovmvph52hp.instrumentRegion(2, 6);
            return IconPaths.ballpoint;
    }
}
export function toolLabel(tool: string): Resource {
    bjccovmvph52hp.instrumentFunction(3);
    switch (tool) {
        case 'fountain':
            bjccovmvph52hp.instrumentBranch(3, 0, true);
            bjccovmvph52hp.instrumentRegion(3, 1);
            return { "id": 16777383, "type": 10003, params: [], "bundleName": "org.inkstead.app", "moduleName": "entry" };
        case 'pencil':
            bjccovmvph52hp.instrumentBranch(3, 1, true);
            bjccovmvph52hp.instrumentRegion(3, 2);
            return { "id": 16777386, "type": 10003, params: [], "bundleName": "org.inkstead.app", "moduleName": "entry" };
        case 'highlighter':
            bjccovmvph52hp.instrumentBranch(3, 2, true);
            bjccovmvph52hp.instrumentRegion(3, 3);
            return { "id": 16777384, "type": 10003, params: [], "bundleName": "org.inkstead.app", "moduleName": "entry" };
        case 'eraser':
            bjccovmvph52hp.instrumentBranch(3, 3, true);
            bjccovmvph52hp.instrumentRegion(3, 4);
            return { "id": 16777382, "type": 10003, params: [], "bundleName": "org.inkstead.app", "moduleName": "entry" };
        case 'lasso':
            bjccovmvph52hp.instrumentBranch(3, 4, true);
            bjccovmvph52hp.instrumentRegion(3, 5);
            return { "id": 16777385, "type": 10003, params: [], "bundleName": "org.inkstead.app", "moduleName": "entry" };
        default:
            bjccovmvph52hp.instrumentBranch(3, 5, true);
            bjccovmvph52hp.instrumentRegion(3, 6);
            return { "id": 16777381, "type": 10003, params: [], "bundleName": "org.inkstead.app", "moduleName": "entry" };
    }
}
/** The width step closest to a pen's width, for the pen box. */
export function widthStep(tool: string, width: number): number {
    bjccovmvph52hp.instrumentFunction(4);
    const base = tool === 'highlighter' ? (bjccovmvph52hp.instrumentBranch(4, 0, true), width / HIGHLIGHTER_FACTOR) : (bjccovmvph52hp.instrumentBranch(4, 0, false), width);
    let best = 0;
    for (let i = 1; i < WIDTHS_PT.length; i++) {
        bjccovmvph52hp.instrumentRegion(4, 1);
        if (Math.abs(WIDTHS_PT[i] - base) < Math.abs(WIDTHS_PT[best] - base)) {
            bjccovmvph52hp.instrumentBranch(4, 1, true);
            bjccovmvph52hp.instrumentRegion(4, 2);
            best = i;
        }
        else {
            bjccovmvph52hp.instrumentBranch(4, 1, false);
        }
    }
    bjccovmvph52hp.instrumentRegion(4, 3);
    return best;
}
