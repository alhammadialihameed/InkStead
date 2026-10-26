class BjcCov {
    coverage: {
        [key: string]: string | number;
    };
    constructor(covData: object) {
        const gcv = "__coverage__";
        let coverage = globalThis[gcv] || (globalThis[gcv] = {});
        if (!coverage[covData.path] 
        // docs/spec/02-pages-and-canvas.md (1 mm = 2.8346 pt).
        && true) {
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
let bjccovmvph52hj = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/editor/TemplateRenderer.ets", hash: "2d2cbc6c1c33241e189add9f1f44fa56de35073fee7bf9e8ff73d72c188cc8a3", lineCnt: 113, count: 0, projectPath: "", functions: { 0: { name: "templateLabel", count: 0, regions: { 0: { startLoc: { line: 10, col: 1 }, endLoc: { line: 33, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 12, col: 5 }, endLoc: { line: 13, col: 22 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 14, col: 5 }, endLoc: { line: 15, col: 22 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 16, col: 5 }, endLoc: { line: 17, col: 29 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 18, col: 5 }, endLoc: { line: 19, col: 27 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 20, col: 5 }, endLoc: { line: 21, col: 23 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 22, col: 5 }, endLoc: { line: 23, col: 21 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 24, col: 5 }, endLoc: { line: 25, col: 28 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 26, col: 5 }, endLoc: { line: 27, col: 24 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 28, col: 5 }, endLoc: { line: 31, col: 6 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 30, col: 7 }, endLoc: { line: 31, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 12, col: 10 }, endLoc: { line: 12, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 1: { startLoc: { line: 14, col: 10 }, endLoc: { line: 14, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 2: { startLoc: { line: 16, col: 10 }, endLoc: { line: 16, col: 24 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 3: { startLoc: { line: 18, col: 10 }, endLoc: { line: 18, col: 22 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 4: { startLoc: { line: 20, col: 10 }, endLoc: { line: 20, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 5: { startLoc: { line: 22, col: 10 }, endLoc: { line: 22, col: 16 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 6: { startLoc: { line: 24, col: 10 }, endLoc: { line: 24, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 7: { startLoc: { line: 26, col: 10 }, endLoc: { line: 26, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 8: { startLoc: { line: 28, col: 5 }, endLoc: { line: 28, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8 }, ignored: 0 }, 9: { startLoc: { line: 30, col: 14 }, endLoc: { line: 30, col: 88 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 0 }, 1: { name: "lineSpacing", count: 0, regions: { 0: { startLoc: { line: 35, col: 1 }, endLoc: { line: 43, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 36, col: 30 }, endLoc: { line: 38, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 39, col: 28 }, endLoc: { line: 41, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 42, col: 3 }, endLoc: { line: 43, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 36, col: 7 }, endLoc: { line: 36, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 39, col: 7 }, endLoc: { line: 39, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 1 }, 2: { name: "hLines", count: 0, regions: { 0: { startLoc: { line: 45, col: 1 }, endLoc: { line: 52, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 47, col: 3 }, endLoc: { line: 50, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 51, col: 3 }, endLoc: { line: 52, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "vLines", count: 0, regions: { 0: { startLoc: { line: 54, col: 1 }, endLoc: { line: 61, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 56, col: 3 }, endLoc: { line: 59, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 60, col: 3 }, endLoc: { line: 61, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "drawTemplate", count: 0, regions: { 0: { startLoc: { line: 67, col: 1 }, endLoc: { line: 112, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 73, col: 51 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 86, col: 10 }, endLoc: { line: 110, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 81, col: 27 }, endLoc: { line: 84, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 86, col: 29 }, endLoc: { line: 90, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 90, col: 10 }, endLoc: { line: 110, col: 4 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 90, col: 30 }, endLoc: { line: 99, col: 4 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 99, col: 10 }, endLoc: { line: 110, col: 4 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 99, col: 48 }, endLoc: { line: 110, col: 4 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 102, col: 5 }, endLoc: { line: 109, col: 6 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 104, col: 7 }, endLoc: { line: 107, col: 8 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 111, col: 3 }, endLoc: { line: 112, col: 2 }, count: 0, ignored: 0 }, 12: { startLoc: { line: 85, col: 5 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 }, 13: { startLoc: { line: 108, col: 7 }, endLoc: { line: 109, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 73, col: 7 }, endLoc: { line: 73, col: 49 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 74, col: 18 }, endLoc: { line: 74, col: 63 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 76, col: 33 }, endLoc: { line: 76, col: 66 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 77, col: 20 }, endLoc: { line: 77, col: 56 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 79, col: 24 }, endLoc: { line: 79, col: 57 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 5: { startLoc: { line: 80, col: 24 }, endLoc: { line: 80, col: 58 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 6: { startLoc: { line: 81, col: 9 }, endLoc: { line: 81, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 7: { startLoc: { line: 86, col: 14 }, endLoc: { line: 86, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 8: { startLoc: { line: 90, col: 14 }, endLoc: { line: 90, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 9: { startLoc: { line: 99, col: 14 }, endLoc: { line: 99, col: 46 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 } }, exeLine: { 0: 7, 1: 10, 2: 11, 3: 12, 4: 13, 5: 14, 6: 15, 7: 16, 8: 17, 9: 18, 10: 19, 11: 20, 12: 21, 13: 22, 14: 23, 15: 24, 16: 25, 17: 26, 18: 27, 19: 28, 20: 29, 21: 30, 22: 35, 23: 36, 24: 37, 25: 39, 26: 40, 27: 42, 28: 45, 29: 46, 30: 47, 31: 48, 32: 49, 33: 51, 34: 54, 35: 55, 36: 56, 37: 57, 38: 58, 39: 60, 40: 67, 41: 68, 42: 69, 43: 70, 44: 71, 45: 72, 46: 73, 47: 74, 48: 75, 49: 76, 50: 77, 51: 78, 52: 79, 53: 80, 54: 81, 55: 82, 56: 83, 57: 85, 58: 86, 59: 87, 60: 88, 61: 89, 62: 90, 63: 91, 64: 92, 65: 93, 66: 94, 67: 95, 68: 96, 69: 97, 70: 98, 71: 99, 72: 100, 73: 101, 74: 102, 75: 103, 76: 104, 77: 105, 78: 106, 79: 108, 80: 111 } });
// SPDX-License-Identifier: GPL-3.0-or-later
// Paper templates (PAG-03). The core only stores the template name; each platform draws the
// pattern from the name and the template-line token. Values are in pt, from the table in
// docs/spec/02-pages-and-canvas.md (1 mm = 2.8346 pt).
const MM = 2.8346;
/** Name shown in the UI for a template id from the core. */
export function templateLabel(id: string): string {
    bjccovmvph52hj.instrumentFunction(0);
    switch (id) {
        case 'blank':
            bjccovmvph52hj.instrumentBranch(0, 0, true);
            bjccovmvph52hj.instrumentRegion(0, 1);
            return 'Blank';
        case 'lined':
            bjccovmvph52hj.instrumentBranch(0, 1, true);
            bjccovmvph52hj.instrumentRegion(0, 2);
            return 'Lined';
        case 'lined-narrow':
            bjccovmvph52hj.instrumentBranch(0, 2, true);
            bjccovmvph52hj.instrumentRegion(0, 3);
            return 'Narrow lined';
        case 'lined-wide':
            bjccovmvph52hj.instrumentBranch(0, 3, true);
            bjccovmvph52hj.instrumentRegion(0, 4);
            return 'Wide lined';
        case 'dotted':
            bjccovmvph52hj.instrumentBranch(0, 4, true);
            bjccovmvph52hj.instrumentRegion(0, 5);
            return 'Dotted';
        case 'grid':
            bjccovmvph52hj.instrumentBranch(0, 5, true);
            bjccovmvph52hj.instrumentRegion(0, 6);
            return 'Grid';
        case 'graph':
            bjccovmvph52hj.instrumentBranch(0, 6, true);
            bjccovmvph52hj.instrumentRegion(0, 7);
            return 'Graph paper';
        case 'cornell':
            bjccovmvph52hj.instrumentBranch(0, 7, true);
            bjccovmvph52hj.instrumentRegion(0, 8);
            return 'Cornell';
        default:
            bjccovmvph52hj.instrumentBranch(0, 8, true);
            bjccovmvph52hj.instrumentRegion(0, 9);
            {
                const words = id.split(new RegExp('[-_]')).join(' ');
                bjccovmvph52hj.instrumentRegion(0, 10);
                return words.length > 0 ? (bjccovmvph52hj.instrumentBranch(0, 9, true), words.charAt(0).toUpperCase() + words.substring(1)) : (bjccovmvph52hj.instrumentBranch(0, 9, false), id);
            }
    }
}
function lineSpacing(id: string): number {
    bjccovmvph52hj.instrumentFunction(1);
    if (id.includes('narrow')) {
        bjccovmvph52hj.instrumentBranch(1, 0, true);
        bjccovmvph52hj.instrumentRegion(1, 1);
        return 6 * MM;
    }
    else {
        bjccovmvph52hj.instrumentBranch(1, 0, false);
    }
    if (id.includes('wide')) {
        bjccovmvph52hj.instrumentBranch(1, 1, true);
        bjccovmvph52hj.instrumentRegion(1, 2);
        return 8.7 * MM;
    }
    else {
        bjccovmvph52hj.instrumentBranch(1, 1, false);
    }
    bjccovmvph52hj.instrumentRegion(1, 3);
    return 7.1 * MM;
}
function hLines(ctx: CanvasRenderingContext2D, x0: number, x1: number, y0: number, y1: number, step: number): void {
    bjccovmvph52hj.instrumentFunction(2);
    ctx.beginPath();
    for (let y = y0; y <= y1; y += step) {
        bjccovmvph52hj.instrumentRegion(2, 1);
        ctx.moveTo(x0, y);
        ctx.lineTo(x1, y);
    }
    bjccovmvph52hj.instrumentRegion(2, 2);
    ctx.stroke();
}
function vLines(ctx: CanvasRenderingContext2D, x0: number, x1: number, y0: number, y1: number, step: number): void {
    bjccovmvph52hj.instrumentFunction(3);
    ctx.beginPath();
    for (let x = x0; x <= x1; x += step) {
        bjccovmvph52hj.instrumentRegion(3, 1);
        ctx.moveTo(x, y0);
        ctx.lineTo(x, y1);
    }
    bjccovmvph52hj.instrumentRegion(3, 2);
    ctx.stroke();
}
/**
 * Draws the template for a page of w by h pt. The context must already map page pt to the
 * canvas; `hairline` is the line width in pt that comes out at about one device pixel.
 */
export function drawTemplate(ctx: CanvasRenderingContext2D, id: string, w: number, h: number, color: string, hairline: number): void {
    bjccovmvph52hj.instrumentFunction(4);
    ctx.save();
    ctx.strokeStyle = color;
    ctx.fillStyle = color;
    ctx.lineWidth = Math.max(hairline, 0.5);
    if (id.startsWith('lined') || id === 'cornell') {
        bjccovmvph52hj.instrumentBranch(4, 0, true);
        bjccovmvph52hj.instrumentRegion(4, 1);
        const step = id === 'cornell' ? (bjccovmvph52hj.instrumentBranch(4, 1, true), 7.1 * MM) : (bjccovmvph52hj.instrumentBranch(4, 1, false), lineSpacing(id));
        const top = 25 * MM;
        hLines(ctx, 0, w, top, h - (id === 'cornell' ? (bjccovmvph52hj.instrumentBranch(4, 2, true), 50 * MM) : (bjccovmvph52hj.instrumentBranch(4, 2, false), step)), step);
        const margin = id === 'cornell' ? (bjccovmvph52hj.instrumentBranch(4, 3, true), 64 * MM) : (bjccovmvph52hj.instrumentBranch(4, 3, false), 25 * MM);
        ctx.beginPath();
        ctx.moveTo(margin, id === 'cornell' ? (bjccovmvph52hj.instrumentBranch(4, 4, true), top - step) : (bjccovmvph52hj.instrumentBranch(4, 4, false), 0));
        ctx.lineTo(margin, id === 'cornell' ? (bjccovmvph52hj.instrumentBranch(4, 5, true), h - 50 * MM) : (bjccovmvph52hj.instrumentBranch(4, 5, false), h));
        if (id === 'cornell') {
            bjccovmvph52hj.instrumentBranch(4, 6, true);
            bjccovmvph52hj.instrumentRegion(4, 3);
            ctx.moveTo(0, h - 50 * MM);
            ctx.lineTo(w, h - 50 * MM);
        }
        else {
            bjccovmvph52hj.instrumentBranch(4, 6, false);
        }
        bjccovmvph52hj.instrumentRegion(4, 12);
        ctx.stroke();
    }
    else {
        bjccovmvph52hj.instrumentBranch(4, 0, false);
        bjccovmvph52hj.instrumentRegion(4, 2);
        if (id === 'grid') {
            bjccovmvph52hj.instrumentBranch(4, 7, true);
            bjccovmvph52hj.instrumentRegion(4, 4);
            const step = 5 * MM;
            hLines(ctx, 0, w, step, h, step);
            vLines(ctx, step, w, 0, h, step);
        }
        else {
            bjccovmvph52hj.instrumentBranch(4, 7, false);
            bjccovmvph52hj.instrumentRegion(4, 5);
            if (id === 'graph') {
                bjccovmvph52hj.instrumentBranch(4, 8, true);
                bjccovmvph52hj.instrumentRegion(4, 6);
                const fine = 1 * MM;
                ctx.globalAlpha = 0.5;
                hLines(ctx, 0, w, fine, h, fine);
                vLines(ctx, fine, w, 0, h, fine);
                ctx.globalAlpha = 1;
                ctx.lineWidth = Math.max(hairline * 1.5, 0.75);
                hLines(ctx, 0, w, 5 * MM, h, 5 * MM);
                vLines(ctx, 5 * MM, w, 0, h, 5 * MM);
            }
            else {
                bjccovmvph52hj.instrumentBranch(4, 8, false);
                bjccovmvph52hj.instrumentRegion(4, 7);
                if (id === 'dotted' || id === 'dots') {
                    bjccovmvph52hj.instrumentBranch(4, 9, true);
                    bjccovmvph52hj.instrumentRegion(4, 8);
                    const step = 5 * MM;
                    const r = Math.max(hairline, 0.7);
                    for (let y = step; y < h; y += step) {
                        bjccovmvph52hj.instrumentRegion(4, 9);
                        ctx.beginPath();
                        for (let x = step; x < w; x += step) {
                            bjccovmvph52hj.instrumentRegion(4, 10);
                            ctx.moveTo(x + r, y);
                            ctx.arc(x, y, r, 0, Math.PI * 2);
                        }
                        bjccovmvph52hj.instrumentRegion(4, 13);
                        ctx.fill();
                    }
                }
                else {
                    bjccovmvph52hj.instrumentBranch(4, 9, false);
                }
            }
        }
    }
    bjccovmvph52hj.instrumentRegion(4, 11);
    ctx.restore();
}
