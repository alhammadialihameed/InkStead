import type { Affine, InkPoint, Rect } from "@normalized:Y&&&libinkstead_ohos.so&";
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
let bjccovmvpno3dm = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/editor/InkGeometry.ets", hash: "c9cbe637c0956d2806487aaee6a872c2c7a1c25633c80d2d9fe4456df630902c", lineCnt: 140, count: 0, projectPath: "", functions: { 0: { name: "applyAffine", count: 0, regions: { 0: { startLoc: { line: 8, col: 1 }, endLoc: { line: 10, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 9, col: 3 }, endLoc: { line: 10, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "translation", count: 0, regions: { 0: { startLoc: { line: 12, col: 1 }, endLoc: { line: 14, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 13, col: 3 }, endLoc: { line: 14, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "scaleAbout", count: 0, regions: { 0: { startLoc: { line: 17, col: 1 }, endLoc: { line: 19, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 18, col: 3 }, endLoc: { line: 19, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "distanceToSegment", count: 0, regions: { 0: { startLoc: { line: 21, col: 1 }, endLoc: { line: 28, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 22, col: 3 }, endLoc: { line: 28, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 25, col: 11 }, endLoc: { line: 25, col: 66 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "pointInPolygon", count: 0, regions: { 0: { startLoc: { line: 31, col: 1 }, endLoc: { line: 44, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 34, col: 3 }, endLoc: { line: 42, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 39, col: 77 }, endLoc: { line: 41, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 43, col: 3 }, endLoc: { line: 44, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 39, col: 9 }, endLoc: { line: 39, col: 75 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 }, 5: { name: "unionRect", count: 0, regions: { 0: { startLoc: { line: 46, col: 1 }, endLoc: { line: 55, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 47, col: 24 }, endLoc: { line: 49, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 50, col: 3 }, endLoc: { line: 55, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 47, col: 7 }, endLoc: { line: 47, col: 22 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "insetRect", count: 0, regions: { 0: { startLoc: { line: 57, col: 1 }, endLoc: { line: 59, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 58, col: 3 }, endLoc: { line: 59, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "rectContains", count: 0, regions: { 0: { startLoc: { line: 61, col: 1 }, endLoc: { line: 63, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 62, col: 3 }, endLoc: { line: 63, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 7 }, 8: { name: "canvasColor", count: 0, regions: { 0: { startLoc: { line: 66, col: 1 }, endLoc: { line: 73, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 67, col: 3 }, endLoc: { line: 73, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 67, col: 13 }, endLoc: { line: 67, col: 57 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 71, col: 13 }, endLoc: { line: 71, col: 70 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 8 }, 9: { name: "coreColor", count: 0, regions: { 0: { startLoc: { line: 76, col: 1 }, endLoc: { line: 79, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 77, col: 3 }, endLoc: { line: 79, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 77, col: 13 }, endLoc: { line: 77, col: 57 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 9 }, 10: { name: "rgbPart", count: 0, regions: { 0: { startLoc: { line: 82, col: 1 }, endLoc: { line: 84, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 83, col: 3 }, endLoc: { line: 84, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "tiltToAngles", count: 0, regions: { 0: { startLoc: { line: 91, col: 1 }, endLoc: { line: 99, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 95, col: 20 }, endLoc: { line: 97, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 98, col: 3 }, endLoc: { line: 99, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 95, col: 7 }, endLoc: { line: 95, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 11 }, 12: { name: "predictTail", count: 0, regions: { 0: { startLoc: { line: 105, col: 1 }, endLoc: { line: 139, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 107, col: 14 }, endLoc: { line: 109, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 114, col: 27 }, endLoc: { line: 116, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 121, col: 21 }, endLoc: { line: 124, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 127, col: 48 }, endLoc: { line: 130, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 131, col: 3 }, endLoc: { line: 139, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 107, col: 7 }, endLoc: { line: 107, col: 12 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 114, col: 7 }, endLoc: { line: 114, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 121, col: 7 }, endLoc: { line: 121, col: 19 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 127, col: 7 }, endLoc: { line: 127, col: 46 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 12 } }, exeLine: { 0: 3, 1: 8, 2: 9, 3: 12, 4: 13, 5: 17, 6: 18, 7: 21, 8: 22, 9: 23, 10: 24, 11: 25, 12: 26, 13: 27, 14: 31, 15: 32, 16: 33, 17: 34, 18: 35, 19: 36, 20: 37, 21: 38, 22: 39, 23: 40, 24: 43, 25: 46, 26: 47, 27: 48, 28: 50, 29: 51, 30: 52, 31: 53, 32: 54, 33: 57, 34: 58, 35: 61, 36: 62, 37: 66, 38: 67, 39: 68, 40: 69, 41: 70, 42: 71, 43: 72, 44: 76, 45: 77, 46: 78, 47: 82, 48: 83, 49: 91, 50: 92, 51: 93, 52: 94, 53: 95, 54: 96, 55: 98, 56: 105, 57: 106, 58: 107, 59: 108, 60: 110, 61: 111, 62: 112, 63: 113, 64: 114, 65: 115, 66: 117, 67: 118, 68: 119, 69: 120, 70: 121, 71: 122, 72: 123, 73: 125, 74: 126, 75: 127, 76: 128, 77: 129, 78: 131, 79: 132, 80: 133, 81: 134, 82: 135, 83: 136, 84: 137 } });
// Small helpers for the editor. Stroke geometry itself comes from the core; these only map
// between screen and page, test hits for the selection box and convert colors and tilt.
export function applyAffine(m: Affine, x: number, y: number): number[] {
    bjccovmvpno3dm.instrumentFunction(0);
    bjccovmvpno3dm.instrumentRegion(0, 1);
    return [m.a * x + m.c * y + m.tx, m.b * x + m.d * y + m.ty];
}
export function translation(dx: number, dy: number): Affine {
    bjccovmvpno3dm.instrumentFunction(1);
    bjccovmvpno3dm.instrumentRegion(1, 1);
    return { a: 1, b: 0, c: 0, d: 1, tx: dx, ty: dy };
}
/** Uniform scale by k around (ox, oy). */
export function scaleAbout(k: number, ox: number, oy: number): Affine {
    bjccovmvpno3dm.instrumentFunction(2);
    bjccovmvpno3dm.instrumentRegion(2, 1);
    return { a: k, b: 0, c: 0, d: k, tx: ox - k * ox, ty: oy - k * oy };
}
export function distanceToSegment(px: number, py: number, ax: number, ay: number, bx: number, by: number): number {
    bjccovmvpno3dm.instrumentFunction(3);
    bjccovmvpno3dm.instrumentRegion(3, 1);
    const dx = bx - ax;
    const dy = by - ay;
    const len2 = dx * dx + dy * dy;
    let t = len2 > 0 ? (bjccovmvpno3dm.instrumentBranch(3, 0, true), ((px - ax) * dx + (py - ay) * dy) / len2) : (bjccovmvpno3dm.instrumentBranch(3, 0, false), 0);
    t = Math.max(0, Math.min(1, t));
    return Math.hypot(px - (ax + t * dx), py - (ay + t * dy));
}
/** Even-odd test against a flat polygon x0, y0, x1, y1, ... */
export function pointInPolygon(x: number, y: number, poly: number[]): boolean {
    bjccovmvpno3dm.instrumentFunction(4);
    let inside = false;
    const n = poly.length / 2;
    for (let i = 0, j = n - 1; i < n; j = i++) {
        bjccovmvpno3dm.instrumentRegion(4, 1);
        const xi = poly[2 * i];
        const yi = poly[2 * i + 1];
        const xj = poly[2 * j];
        const yj = poly[2 * j + 1];
        if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
            bjccovmvpno3dm.instrumentBranch(4, 0, true);
            bjccovmvpno3dm.instrumentRegion(4, 2);
            inside = !inside;
        }
        else {
            bjccovmvpno3dm.instrumentBranch(4, 0, false);
        }
    }
    bjccovmvpno3dm.instrumentRegion(4, 3);
    return inside;
}
export function unionRect(a: Rect | undefined, b: Rect): Rect {
    bjccovmvpno3dm.instrumentFunction(5);
    if (a === undefined) {
        bjccovmvpno3dm.instrumentBranch(5, 0, true);
        bjccovmvpno3dm.instrumentRegion(5, 1);
        return { x: b.x, y: b.y, width: b.width, height: b.height };
    }
    else {
        bjccovmvpno3dm.instrumentBranch(5, 0, false);
    }
    bjccovmvpno3dm.instrumentRegion(5, 2);
    const x = Math.min(a.x, b.x);
    const y = Math.min(a.y, b.y);
    const right = Math.max(a.x + a.width, b.x + b.width);
    const bottom = Math.max(a.y + a.height, b.y + b.height);
    return { x: x, y: y, width: right - x, height: bottom - y };
}
export function insetRect(r: Rect, by: number): Rect {
    bjccovmvpno3dm.instrumentFunction(6);
    bjccovmvpno3dm.instrumentRegion(6, 1);
    return { x: r.x - by, y: r.y - by, width: r.width + 2 * by, height: r.height + 2 * by };
}
export function rectContains(r: Rect, x: number, y: number): boolean {
    bjccovmvpno3dm.instrumentFunction(7);
    bjccovmvpno3dm.instrumentRegion(7, 1);
    return x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height;
}
/** "#RRGGBB" or "#RRGGBBAA" (the core's order) to a canvas color, with an extra alpha factor. */
export function canvasColor(hex: string, alpha: number): string {
    bjccovmvpno3dm.instrumentFunction(8);
    bjccovmvpno3dm.instrumentRegion(8, 1);
    const h = hex.startsWith('#') ? (bjccovmvpno3dm.instrumentBranch(8, 0, true), hex.substring(1)) : (bjccovmvpno3dm.instrumentBranch(8, 0, false), hex);
    const r = parseInt(h.substring(0, 2), 16);
    const g = parseInt(h.substring(2, 4), 16);
    const b = parseInt(h.substring(4, 6), 16);
    const a = h.length >= 8 ? (bjccovmvpno3dm.instrumentBranch(8, 1, true), parseInt(h.substring(6, 8), 16) / 255) : (bjccovmvpno3dm.instrumentBranch(8, 1, false), 1);
    return `rgba(${r},${g},${b},${(a * alpha).toFixed(3)})`;
}
/** "#RRGGBB" from the tokens to the core's "#RRGGBBAA". */
export function coreColor(rgb: string): string {
    bjccovmvpno3dm.instrumentFunction(9);
    bjccovmvpno3dm.instrumentRegion(9, 1);
    const h = rgb.startsWith('#') ? (bjccovmvpno3dm.instrumentBranch(9, 0, true), rgb.substring(1)) : (bjccovmvpno3dm.instrumentBranch(9, 0, false), rgb);
    return `#${h.substring(0, 6).toUpperCase()}FF`;
}
/** The "#RRGGBB" part of a core color, for comparing swatches. */
export function rgbPart(color: string): string {
    bjccovmvpno3dm.instrumentFunction(10);
    bjccovmvpno3dm.instrumentRegion(10, 1);
    return color.substring(0, 7).toUpperCase();
}
/**
 * ArkUI reports tilt as two angles from the vertical, in degrees, along x and y. The core wants
 * altitude (angle above the screen, pi/2 is upright) and azimuth (direction of the tilt in the
 * screen plane), in radians.
 */
export function tiltToAngles(tiltXDeg: number, tiltYDeg: number): number[] {
    bjccovmvpno3dm.instrumentFunction(11);
    const tx = Math.tan(tiltXDeg * Math.PI / 180);
    const ty = Math.tan(tiltYDeg * Math.PI / 180);
    const lean = Math.hypot(tx, ty);
    if (lean < 1e-6) {
        bjccovmvpno3dm.instrumentBranch(11, 0, true);
        bjccovmvpno3dm.instrumentRegion(11, 1);
        return [Math.PI / 2, 0];
    }
    else {
        bjccovmvpno3dm.instrumentBranch(11, 0, false);
    }
    bjccovmvpno3dm.instrumentRegion(11, 2);
    return [Math.PI / 2 - Math.atan(lean), Math.atan2(ty, tx)];
}
/**
 * A short predicted tail (PEN-02): linear extrapolation of the last movement, at most 20 ms and
 * 8.5 pt (3 mm) ahead, halved after a sharp turn. Display only, never stored.
 */
export function predictTail(points: InkPoint[]): InkPoint | undefined {
    bjccovmvpno3dm.instrumentFunction(12);
    const n = points.length;
    if (n < 3) {
        bjccovmvpno3dm.instrumentBranch(12, 0, true);
        bjccovmvpno3dm.instrumentRegion(12, 1);
        return undefined;
    }
    else {
        bjccovmvpno3dm.instrumentBranch(12, 0, false);
    }
    const a = points[n - 3];
    const b = points[n - 2];
    const c = points[n - 1];
    const dt = c.tMs - b.tMs;
    if (dt <= 0 || dt > 50) {
        bjccovmvpno3dm.instrumentBranch(12, 1, true);
        bjccovmvpno3dm.instrumentRegion(12, 2);
        return undefined;
    }
    else {
        bjccovmvpno3dm.instrumentBranch(12, 1, false);
    }
    let dx = (c.x - b.x) / dt * 20;
    let dy = (c.y - b.y) / dt * 20;
    const len = Math.hypot(dx, dy);
    const maxLen = 8.5;
    if (len > maxLen) {
        bjccovmvpno3dm.instrumentBranch(12, 2, true);
        bjccovmvpno3dm.instrumentRegion(12, 3);
        dx = dx / len * maxLen;
        dy = dy / len * maxLen;
    }
    else {
        bjccovmvpno3dm.instrumentBranch(12, 2, false);
    }
    const ux = b.x - a.x;
    const uy = b.y - a.y;
    if (ux * (c.x - b.x) + uy * (c.y - b.y) < 0) {
        bjccovmvpno3dm.instrumentBranch(12, 3, true);
        bjccovmvpno3dm.instrumentRegion(12, 4);
        dx /= 2;
        dy /= 2;
    }
    else {
        bjccovmvpno3dm.instrumentBranch(12, 3, false);
    }
    bjccovmvpno3dm.instrumentRegion(12, 5);
    return {
        x: c.x + dx,
        y: c.y + dy,
        pressure: c.pressure,
        altitude: c.altitude,
        azimuth: c.azimuth,
        tMs: c.tMs + 20
    };
}
