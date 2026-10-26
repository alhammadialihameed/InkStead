import type { TagCount } from "@normalized:Y&&&libinkstead_ohos.so&";
class BjcCov {
    coverage: {
        [key: string]: string | number;
    };
    constructor(covData: object) {
        const gcv = "__coverage__";
        let coverage = globalThis[gcv] 
        /**
         * Natural order, case-insensitive: "Lesson 2" before "Lesson 10". Runs of digits compare by
         * value; everything else by UTF-16 code after lowercasing (the core does the real collation).
         */
        || (globalThis[gcv] = {});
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
let bjccovmvpno3hq = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/common/TextUtil.ets", hash: "cf4389ad5301bf065313a6c77922fab6871d7d68eb2e8d6dc09b775f0c3f2b78", lineCnt: 147, count: 0, projectPath: "", functions: { 0: { name: "naturalCompare", count: 0, regions: { 0: { startLoc: { line: 11, col: 1 }, endLoc: { line: 47, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 16, col: 3 }, endLoc: { line: 45, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 19, col: 37 }, endLoc: { line: 39, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 21, col: 7 }, endLoc: { line: 23, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 25, col: 7 }, endLoc: { line: 27, col: 8 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 30, col: 36 }, endLoc: { line: 32, col: 8 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 33, col: 22 }, endLoc: { line: 35, col: 8 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 40, col: 20 }, endLoc: { line: 42, col: 6 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 46, col: 3 }, endLoc: { line: 47, col: 2 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 43, col: 5 }, endLoc: { line: 45, col: 4 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 36, col: 7 }, endLoc: { line: 39, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 19, col: 9 }, endLoc: { line: 19, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 30, col: 11 }, endLoc: { line: 30, col: 34 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 33, col: 11 }, endLoc: { line: 33, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 34, col: 16 }, endLoc: { line: 34, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 40, col: 9 }, endLoc: { line: 40, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 0 }, 1: { name: "isDigit", count: 0, regions: { 0: { startLoc: { line: 49, col: 1 }, endLoc: { line: 51, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 50, col: 3 }, endLoc: { line: 51, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "SnippetRun.constructor", count: 0, regions: { 0: { startLoc: { line: 58, col: 3 }, endLoc: { line: 61, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 59, col: 5 }, endLoc: { line: 61, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "snippetRuns", count: 0, regions: { 0: { startLoc: { line: 65, col: 1 }, endLoc: { line: 85, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 68, col: 3 }, endLoc: { line: 83, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 70, col: 19 }, endLoc: { line: 73, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 74, col: 19 }, endLoc: { line: 76, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 78, col: 20 }, endLoc: { line: 80, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 84, col: 3 }, endLoc: { line: 85, col: 2 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 81, col: 5 }, endLoc: { line: 83, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 70, col: 9 }, endLoc: { line: 70, col: 17 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 74, col: 9 }, endLoc: { line: 74, col: 17 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 78, col: 9 }, endLoc: { line: 78, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "isolate", count: 0, regions: { 0: { startLoc: { line: 88, col: 1 }, endLoc: { line: 90, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 89, col: 3 }, endLoc: { line: 90, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 4 }, 5: { name: "folderOf", count: 0, regions: { 0: { startLoc: { line: 93, col: 1 }, endLoc: { line: 96, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 94, col: 3 }, endLoc: { line: 96, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 95, col: 10 }, endLoc: { line: 95, col: 43 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "lastSegment", count: 0, regions: { 0: { startLoc: { line: 99, col: 1 }, endLoc: { line: 101, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 100, col: 3 }, endLoc: { line: 101, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "firstStrongIsRtl", count: 0, regions: { 0: { startLoc: { line: 104, col: 1 }, endLoc: { line: 116, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 105, col: 3 }, endLoc: { line: 114, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 107, col: 103 }, endLoc: { line: 109, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 111, col: 37 }, endLoc: { line: 113, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 115, col: 3 }, endLoc: { line: 116, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 107, col: 9 }, endLoc: { line: 107, col: 101 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 110, col: 9 }, endLoc: { line: 111, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 7 }, 8: { name: "TagNode.constructor", count: 0, regions: { 0: { startLoc: { line: 124, col: 3 }, endLoc: { line: 128, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 125, col: 5 }, endLoc: { line: 128, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 8 }, 9: { name: "tagTree", count: 0, regions: { 0: { startLoc: { line: 132, col: 1 }, endLoc: { line: 146, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 134, col: 3 }, endLoc: { line: 141, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 137, col: 5 }, endLoc: { line: 140, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 142, col: 3 }, endLoc: { line: 146, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 138, col: 14 }, endLoc: { line: 138, col: 56 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 139, col: 51 }, endLoc: { line: 139, col: 87 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 9 }, 10: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 143, col: 18 }, endLoc: { line: 143, col: 56 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "anonymous_1", count: 0, regions: { 0: { startLoc: { line: 144, col: 13 }, endLoc: { line: 144, col: 123 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 144, col: 39 }, endLoc: { line: 144, col: 123 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 144, col: 81 }, endLoc: { line: 144, col: 122 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 11 }, 12: { name: "anonymous_2", count: 0, regions: { 0: { startLoc: { line: 145, col: 19 }, endLoc: { line: 145, col: 93 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 12 } }, exeLine: { 0: 3, 1: 11, 2: 12, 3: 13, 4: 14, 5: 15, 6: 16, 7: 17, 8: 18, 9: 19, 10: 20, 11: 21, 12: 22, 13: 24, 14: 25, 15: 26, 16: 28, 17: 29, 18: 30, 19: 31, 20: 33, 21: 34, 22: 36, 23: 37, 24: 38, 25: 40, 26: 41, 27: 43, 28: 44, 29: 46, 30: 49, 31: 50, 32: 54, 33: 55, 34: 56, 35: 58, 36: 59, 37: 60, 38: 65, 39: 66, 40: 67, 41: 68, 42: 69, 43: 70, 44: 71, 45: 72, 46: 74, 47: 75, 48: 77, 49: 78, 50: 79, 51: 81, 52: 82, 53: 84, 54: 88, 55: 89, 56: 93, 57: 94, 58: 95, 59: 99, 60: 100, 61: 104, 62: 105, 63: 106, 64: 107, 65: 108, 66: 110, 67: 111, 68: 112, 69: 115, 70: 119, 71: 120, 72: 121, 73: 122, 74: 124, 75: 125, 76: 126, 77: 127, 78: 132, 79: 133, 80: 134, 81: 135, 82: 136, 83: 137, 84: 138, 85: 139, 86: 142, 87: 143, 88: 144, 89: 145 } });
// Text helpers without platform imports, so the unit tests can load them.
/**
 * Natural order, case-insensitive: "Lesson 2" before "Lesson 10". Runs of digits compare by
 * value; everything else by UTF-16 code after lowercasing (the core does the real collation).
 */
export function naturalCompare(a: string, b: string): number {
    bjccovmvpno3hq.instrumentFunction(0);
    const x = a.normalize('NFC').toLowerCase();
    const y = b.normalize('NFC').toLowerCase();
    let i = 0;
    let j = 0;
    while (i < x.length && j < y.length) {
        bjccovmvpno3hq.instrumentRegion(0, 1);
        const cx = x.charCodeAt(i);
        const cy = y.charCodeAt(j);
        if (isDigit(cx) && isDigit(cy)) {
            bjccovmvpno3hq.instrumentBranch(0, 0, true);
            bjccovmvpno3hq.instrumentRegion(0, 2);
            let ei = i;
            while (ei < x.length && isDigit(x.charCodeAt(ei))) {
                bjccovmvpno3hq.instrumentRegion(0, 3);
                ei++;
            }
            let ej = j;
            while (ej < y.length && isDigit(y.charCodeAt(ej))) {
                bjccovmvpno3hq.instrumentRegion(0, 4);
                ej++;
            }
            const nx = x.substring(i, ei).replace(/^0+(?=\d)/, '');
            const ny = y.substring(j, ej).replace(/^0+(?=\d)/, '');
            if (nx.length !== ny.length) {
                bjccovmvpno3hq.instrumentBranch(0, 1, true);
                bjccovmvpno3hq.instrumentRegion(0, 5);
                return nx.length - ny.length;
            }
            else {
                bjccovmvpno3hq.instrumentBranch(0, 1, false);
            }
            if (nx !== ny) {
                bjccovmvpno3hq.instrumentBranch(0, 2, true);
                bjccovmvpno3hq.instrumentRegion(0, 6);
                return nx < ny ? (bjccovmvpno3hq.instrumentBranch(0, 3, true), -1) : (bjccovmvpno3hq.instrumentBranch(0, 3, false), 1);
            }
            else {
                bjccovmvpno3hq.instrumentBranch(0, 2, false);
            }
            bjccovmvpno3hq.instrumentRegion(0, 10);
            i = ei;
            j = ej;
            continue;
        }
        else {
            bjccovmvpno3hq.instrumentBranch(0, 0, false);
        }
        if (cx !== cy) {
            bjccovmvpno3hq.instrumentBranch(0, 4, true);
            bjccovmvpno3hq.instrumentRegion(0, 7);
            return cx - cy;
        }
        else {
            bjccovmvpno3hq.instrumentBranch(0, 4, false);
        }
        bjccovmvpno3hq.instrumentRegion(0, 9);
        i++;
        j++;
    }
    bjccovmvpno3hq.instrumentRegion(0, 8);
    return (x.length - i) - (y.length - j);
}
function isDigit(c: number): boolean {
    bjccovmvpno3hq.instrumentFunction(1);
    bjccovmvpno3hq.instrumentRegion(1, 1);
    return c >= 48 && c <= 57;
}
/** One run of a search snippet; `hit` runs are the matched words. */
export class SnippetRun {
    text: string;
    hit: boolean;
    constructor(text: string, hit: boolean) {
        bjccovmvpno3hq.instrumentFunction(2);
        bjccovmvpno3hq.instrumentRegion(2, 1);
        this.text = text;
        this.hit = hit;
    }
}
/** Splits a core snippet on its U+0002 ... U+0003 markers. */
export function snippetRuns(snippet: string): SnippetRun[] {
    bjccovmvpno3hq.instrumentFunction(3);
    const runs: SnippetRun[] = [];
    let rest = snippet;
    while (rest.length > 0) {
        bjccovmvpno3hq.instrumentRegion(3, 1);
        const open = rest.indexOf('\u0002');
        if (open < 0) {
            bjccovmvpno3hq.instrumentBranch(3, 0, true);
            bjccovmvpno3hq.instrumentRegion(3, 2);
            runs.push(new SnippetRun(rest, false));
            break;
        }
        else {
            bjccovmvpno3hq.instrumentBranch(3, 0, false);
        }
        if (open > 0) {
            bjccovmvpno3hq.instrumentBranch(3, 1, true);
            bjccovmvpno3hq.instrumentRegion(3, 3);
            runs.push(new SnippetRun(rest.substring(0, open), false));
        }
        else {
            bjccovmvpno3hq.instrumentBranch(3, 1, false);
        }
        let close = rest.indexOf('\u0003', open + 1);
        if (close < 0) {
            bjccovmvpno3hq.instrumentBranch(3, 2, true);
            bjccovmvpno3hq.instrumentRegion(3, 4);
            close = rest.length;
        }
        else {
            bjccovmvpno3hq.instrumentBranch(3, 2, false);
        }
        bjccovmvpno3hq.instrumentRegion(3, 6);
        runs.push(new SnippetRun(rest.substring(open + 1, close), true));
        rest = rest.substring(Math.min(rest.length, close + 1));
    }
    bjccovmvpno3hq.instrumentRegion(3, 5);
    return runs;
}
/** Wraps a name in first-strong isolates so it does not reorder the text around it (UI-08). */
export function isolate(name: string): string {
    bjccovmvpno3hq.instrumentFunction(4);
    bjccovmvpno3hq.instrumentRegion(4, 1);
    return `⁨${name}⁩`;
}
/** The folder part of an item path ("" for the root). */
export function folderOf(path: string): string {
    bjccovmvpno3hq.instrumentFunction(5);
    bjccovmvpno3hq.instrumentRegion(5, 1);
    const i = path.lastIndexOf('/');
    return i < 0 ? (bjccovmvpno3hq.instrumentBranch(5, 0, true), '') : (bjccovmvpno3hq.instrumentBranch(5, 0, false), path.substring(0, i));
}
/** The last segment of an item path. */
export function lastSegment(path: string): string {
    bjccovmvpno3hq.instrumentFunction(6);
    bjccovmvpno3hq.instrumentRegion(6, 1);
    return path.substring(path.lastIndexOf('/') + 1);
}
/** True when the first strong character of the text is right-to-left (Arabic, Hebrew, ...). */
export function firstStrongIsRtl(text: string): boolean {
    bjccovmvpno3hq.instrumentFunction(7);
    for (let i = 0; i < text.length; i++) {
        bjccovmvpno3hq.instrumentRegion(7, 1);
        const c = text.charCodeAt(i);
        if ((c >= 0x0590 && c <= 0x08FF) || (c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFF)) {
            bjccovmvpno3hq.instrumentBranch(7, 0, true);
            bjccovmvpno3hq.instrumentRegion(7, 2);
            return true;
        }
        else {
            bjccovmvpno3hq.instrumentBranch(7, 0, false);
        }
        if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0xC0 && c <= 0x024F) ||
            (c >= 0x0370 && c <= 0x058F)) {
            bjccovmvpno3hq.instrumentBranch(7, 1, true);
            bjccovmvpno3hq.instrumentRegion(7, 3);
            return false;
        }
        else {
            bjccovmvpno3hq.instrumentBranch(7, 1, false);
        }
    }
    bjccovmvpno3hq.instrumentRegion(7, 4);
    return false;
}
/** One row of the tag tree: the full tag, its depth and the notes counted on it. */
export class TagNode {
    tag: string;
    depth: number;
    count: number;
    constructor(tag: string, depth: number, count: number) {
        bjccovmvpno3hq.instrumentFunction(8);
        bjccovmvpno3hq.instrumentRegion(8, 1);
        this.tag = tag;
        this.depth = depth;
        this.count = count;
    }
}
/** Nested tags as a flat tree: parents that only exist through children are added (MD-09). */
export function tagTree(tags: TagCount[]): TagNode[] {
    bjccovmvpno3hq.instrumentFunction(9);
    const counts: Map<string, number> = new Map();
    for (const t of tags) {
        bjccovmvpno3hq.instrumentRegion(9, 1);
        const parts = t.tag.split('/');
        let path = '';
        for (let i = 0; i < parts.length; i++) {
            bjccovmvpno3hq.instrumentRegion(9, 2);
            path = i === 0 ? (bjccovmvpno3hq.instrumentBranch(9, 0, true), parts[0]) : (bjccovmvpno3hq.instrumentBranch(9, 0, false), `${path}/${parts[i]}`);
            counts.set(path, (counts.get(path) ?? 0) + (i === parts.length - 1 ? (bjccovmvpno3hq.instrumentBranch(9, 1, true), t.count) : (bjccovmvpno3hq.instrumentBranch(9, 1, false), 0)));
        }
    }
    bjccovmvpno3hq.instrumentRegion(9, 3);
    const keys: string[] = [];
    counts.forEach((n: number, k: string) => { bjccovmvpno3hq.instrumentFunction(10); return keys.push(k); });
    keys.sort((a: string, b: string) => { bjccovmvpno3hq.instrumentFunction(11); return a.toLowerCase() < b.toLowerCase() ? (bjccovmvpno3hq.instrumentBranch(11, 0, true), -1) : (bjccovmvpno3hq.instrumentBranch(11, 0, false), (a.toLowerCase() > b.toLowerCase() ? (bjccovmvpno3hq.instrumentBranch(11, 1, true), 1) : (bjccovmvpno3hq.instrumentBranch(11, 1, false), 0))); });
    return keys.map((k: string) => { bjccovmvpno3hq.instrumentFunction(12); return new TagNode(k, k.split('/').length - 1, counts.get(k) ?? 0); });
}
