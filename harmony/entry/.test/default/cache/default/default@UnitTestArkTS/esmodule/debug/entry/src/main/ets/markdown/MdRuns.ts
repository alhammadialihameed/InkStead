import type { MdSpan, NoteProperty } from "@normalized:Y&&&libinkstead_ohos.so&";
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
let bjccovmvpno3bp = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/markdown/MdRuns.ets", hash: "c6ddfde6eb3270caff53f7b0e67484881faf10147a5f364fec928a6467a75f14", lineCnt: 343, count: 0, projectPath: "", functions: { 0: { name: "RunStyle.equals", count: 0, regions: { 0: { startLoc: { line: 28, col: 3 }, endLoc: { line: 32, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 29, col: 5 }, endLoc: { line: 32, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "RunStyle.isPlain", count: 0, regions: { 0: { startLoc: { line: 34, col: 3 }, endLoc: { line: 37, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 35, col: 5 }, endLoc: { line: 37, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "StyleRun.constructor", count: 0, regions: { 0: { startLoc: { line: 45, col: 3 }, endLoc: { line: 49, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 46, col: 5 }, endLoc: { line: 49, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "ActiveRange.constructor", count: 0, regions: { 0: { startLoc: { line: 57, col: 3 }, endLoc: { line: 60, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 58, col: 5 }, endLoc: { line: 60, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "activeRangeAt", count: 0, regions: { 0: { startLoc: { line: 63, col: 1 }, endLoc: { line: 76, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 65, col: 3 }, endLoc: { line: 69, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 66, col: 93 }, endLoc: { line: 68, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 72, col: 16 }, endLoc: { line: 74, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 75, col: 3 }, endLoc: { line: 76, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 66, col: 9 }, endLoc: { line: 66, col: 91 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 72, col: 7 }, endLoc: { line: 72, col: 14 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 }, 5: { name: "applySpan", count: 0, regions: { 0: { startLoc: { line: 80, col: 1 }, endLoc: { line: 138, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 82, col: 5 }, endLoc: { line: 84, col: 13 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 85, col: 5 }, endLoc: { line: 87, col: 13 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 88, col: 5 }, endLoc: { line: 90, col: 13 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 91, col: 5 }, endLoc: { line: 93, col: 13 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 94, col: 5 }, endLoc: { line: 96, col: 13 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 97, col: 5 }, endLoc: { line: 97, col: 23 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 98, col: 5 }, endLoc: { line: 98, col: 22 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 99, col: 5 }, endLoc: { line: 99, col: 18 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 100, col: 5 }, endLoc: { line: 102, col: 13 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 103, col: 5 }, endLoc: { line: 110, col: 13 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 111, col: 5 }, endLoc: { line: 111, col: 18 }, count: 0, ignored: 0 }, 12: { startLoc: { line: 112, col: 5 }, endLoc: { line: 112, col: 20 }, count: 0, ignored: 0 }, 13: { startLoc: { line: 113, col: 5 }, endLoc: { line: 115, col: 13 }, count: 0, ignored: 0 }, 14: { startLoc: { line: 116, col: 5 }, endLoc: { line: 118, col: 13 }, count: 0, ignored: 0 }, 15: { startLoc: { line: 119, col: 5 }, endLoc: { line: 124, col: 13 }, count: 0, ignored: 0 }, 16: { startLoc: { line: 125, col: 5 }, endLoc: { line: 126, col: 13 }, count: 0, ignored: 0 }, 17: { startLoc: { line: 106, col: 81 }, endLoc: { line: 109, col: 8 }, count: 0, ignored: 0 }, 18: { startLoc: { line: 121, col: 78 }, endLoc: { line: 123, col: 8 }, count: 0, ignored: 0 }, 19: { startLoc: { line: 128, col: 37 }, endLoc: { line: 137, col: 4 }, count: 0, ignored: 0 }, 20: { startLoc: { line: 129, col: 57 }, endLoc: { line: 131, col: 6 }, count: 0, ignored: 0 }, 21: { startLoc: { line: 132, col: 26 }, endLoc: { line: 136, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 82, col: 10 }, endLoc: { line: 82, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 1: { startLoc: { line: 85, col: 10 }, endLoc: { line: 85, col: 16 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 2: { startLoc: { line: 88, col: 10 }, endLoc: { line: 88, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 3: { startLoc: { line: 91, col: 10 }, endLoc: { line: 91, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 4: { startLoc: { line: 94, col: 10 }, endLoc: { line: 94, col: 21 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 5: { startLoc: { line: 97, col: 10 }, endLoc: { line: 97, col: 22 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 6: { startLoc: { line: 98, col: 10 }, endLoc: { line: 98, col: 21 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 7: { startLoc: { line: 99, col: 10 }, endLoc: { line: 99, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 8: { startLoc: { line: 100, col: 10 }, endLoc: { line: 100, col: 16 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 9: { startLoc: { line: 103, col: 10 }, endLoc: { line: 103, col: 23 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 10: { startLoc: { line: 111, col: 10 }, endLoc: { line: 111, col: 17 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 11: { startLoc: { line: 112, col: 10 }, endLoc: { line: 112, col: 19 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 12: { startLoc: { line: 113, col: 10 }, endLoc: { line: 113, col: 16 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 13: { startLoc: { line: 116, col: 10 }, endLoc: { line: 116, col: 22 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 14: { startLoc: { line: 119, col: 10 }, endLoc: { line: 119, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 15: { startLoc: { line: 125, col: 5 }, endLoc: { line: 125, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15 }, ignored: 0 }, 16: { startLoc: { line: 106, col: 11 }, endLoc: { line: 106, col: 79 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 17: { startLoc: { line: 121, col: 11 }, endLoc: { line: 121, col: 76 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 18: { startLoc: { line: 128, col: 7 }, endLoc: { line: 128, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 19: { startLoc: { line: 129, col: 9 }, endLoc: { line: 129, col: 55 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 20: { startLoc: { line: 132, col: 9 }, endLoc: { line: 132, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "styleRuns", count: 0, regions: { 0: { startLoc: { line: 145, col: 1 }, endLoc: { line: 187, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 152, col: 3 }, endLoc: { line: 154, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 162, col: 3 }, endLoc: { line: 185, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 165, col: 5 }, endLoc: { line: 168, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 171, col: 5 }, endLoc: { line: 175, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 172, col: 39 }, endLoc: { line: 174, col: 8 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 176, col: 26 }, endLoc: { line: 178, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 180, col: 75 }, endLoc: { line: 182, col: 6 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 182, col: 12 }, endLoc: { line: 184, col: 6 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 186, col: 3 }, endLoc: { line: 187, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 172, col: 11 }, endLoc: { line: 172, col: 37 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 176, col: 9 }, endLoc: { line: 176, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 179, col: 18 }, endLoc: { line: 179, col: 69 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 180, col: 9 }, endLoc: { line: 180, col: 73 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 6 }, 7: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 147, col: 30 }, endLoc: { line: 147, col: 77 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 7 }, 8: { name: "anonymous_1", count: 0, regions: { 0: { startLoc: { line: 148, col: 10 }, endLoc: { line: 150, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 149, col: 7 }, endLoc: { line: 150, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 8 }, 9: { name: "anonymous_2", count: 0, regions: { 0: { startLoc: { line: 155, col: 13 }, endLoc: { line: 155, col: 44 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "anonymous_3", count: 0, regions: { 0: { startLoc: { line: 156, col: 30 }, endLoc: { line: 156, col: 84 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "anonymous_4", count: 0, regions: { 0: { startLoc: { line: 157, col: 14 }, endLoc: { line: 157, col: 57 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "anonymous_5", count: 0, regions: { 0: { startLoc: { line: 169, col: 24 }, endLoc: { line: 169, col: 48 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 12 }, 13: { name: "wikiTarget", count: 0, regions: { 0: { startLoc: { line: 190, col: 1 }, endLoc: { line: 197, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 193, col: 18 }, endLoc: { line: 195, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 196, col: 3 }, endLoc: { line: 197, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 193, col: 7 }, endLoc: { line: 193, col: 16 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 13 }, 14: { name: "linkUrl", count: 0, regions: { 0: { startLoc: { line: 200, col: 1 }, endLoc: { line: 206, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 202, col: 17 }, endLoc: { line: 204, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 205, col: 3 }, endLoc: { line: 206, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 202, col: 7 }, endLoc: { line: 202, col: 15 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 14 }, 15: { name: "LinkQuery.constructor", count: 0, regions: { 0: { startLoc: { line: 214, col: 3 }, endLoc: { line: 217, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 215, col: 5 }, endLoc: { line: 217, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "openLinkQuery", count: 0, regions: { 0: { startLoc: { line: 220, col: 1 }, endLoc: { line: 232, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 224, col: 17 }, endLoc: { line: 226, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 228, col: 108 }, endLoc: { line: 230, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 231, col: 3 }, endLoc: { line: 232, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 224, col: 7 }, endLoc: { line: 224, col: 15 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 228, col: 7 }, endLoc: { line: 228, col: 106 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 16 }, 17: { name: "OutlineEntry.constructor", count: 0, regions: { 0: { startLoc: { line: 240, col: 3 }, endLoc: { line: 244, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 241, col: 5 }, endLoc: { line: 244, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 17 }, 18: { name: "outlineOf", count: 0, regions: { 0: { startLoc: { line: 247, col: 1 }, endLoc: { line: 251, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 248, col: 3 }, endLoc: { line: 251, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 18 }, 19: { name: "anonymous_6", count: 0, regions: { 0: { startLoc: { line: 248, col: 23 }, endLoc: { line: 248, col: 58 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 19 }, 20: { name: "anonymous_7", count: 0, regions: { 0: { startLoc: { line: 249, col: 10 }, endLoc: { line: 250, col: 107 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 20 }, 21: { name: "LineEdit.constructor", count: 0, regions: { 0: { startLoc: { line: 260, col: 3 }, endLoc: { line: 265, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 261, col: 5 }, endLoc: { line: 265, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 21 }, 22: { name: "togglePrefix", count: 0, regions: { 0: { startLoc: { line: 272, col: 1 }, endLoc: { line: 289, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 275, col: 16 }, endLoc: { line: 277, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 282, col: 26 }, endLoc: { line: 285, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 286, col: 3 }, endLoc: { line: 289, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 275, col: 7 }, endLoc: { line: 275, col: 14 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 282, col: 7 }, endLoc: { line: 282, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 286, col: 18 }, endLoc: { line: 286, col: 55 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 22 }, 23: { name: "wrapSelection", count: 0, regions: { 0: { startLoc: { line: 292, col: 1 }, endLoc: { line: 300, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 296, col: 16 }, endLoc: { line: 298, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 299, col: 3 }, endLoc: { line: 300, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 296, col: 7 }, endLoc: { line: 296, col: 14 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 23 }, 24: { name: "propertyText", count: 0, regions: { 0: { startLoc: { line: 303, col: 1 }, endLoc: { line: 314, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 305, col: 45 }, endLoc: { line: 312, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 306, col: 9 }, endLoc: { line: 309, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 309, col: 7 }, endLoc: { line: 311, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 313, col: 3 }, endLoc: { line: 314, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 305, col: 7 }, endLoc: { line: 305, col: 43 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 24 }, 25: { name: "anonymous_8", count: 0, regions: { 0: { startLoc: { line: 308, col: 23 }, endLoc: { line: 308, col: 91 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 308, col: 38 }, endLoc: { line: 308, col: 91 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 25 }, 26: { name: "linkMentionIn", count: 0, regions: { 0: { startLoc: { line: 321, col: 1 }, endLoc: { line: 342, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 323, col: 41 }, endLoc: { line: 325, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 330, col: 3 }, endLoc: { line: 340, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 333, col: 22 }, endLoc: { line: 338, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 341, col: 3 }, endLoc: { line: 342, col: 2 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 339, col: 5 }, endLoc: { line: 340, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 323, col: 7 }, endLoc: { line: 323, col: 39 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 333, col: 9 }, endLoc: { line: 333, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 335, col: 20 }, endLoc: { line: 335, col: 78 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 26 } }, exeLine: { 0: 3, 1: 8, 2: 11, 3: 13, 4: 14, 5: 15, 6: 16, 7: 17, 8: 19, 9: 21, 10: 23, 11: 25, 12: 26, 13: 28, 14: 29, 15: 30, 16: 31, 17: 34, 18: 35, 19: 36, 20: 40, 21: 41, 22: 42, 23: 43, 24: 45, 25: 46, 26: 47, 27: 48, 28: 53, 29: 54, 30: 55, 31: 57, 32: 58, 33: 59, 34: 63, 35: 64, 36: 65, 37: 66, 38: 67, 39: 70, 40: 71, 41: 72, 42: 73, 43: 75, 44: 78, 45: 80, 46: 81, 47: 82, 48: 83, 49: 84, 50: 85, 51: 86, 52: 87, 53: 88, 54: 89, 55: 90, 56: 91, 57: 92, 58: 93, 59: 94, 60: 95, 61: 96, 62: 97, 63: 98, 64: 99, 65: 100, 66: 101, 67: 102, 68: 103, 69: 104, 70: 105, 71: 106, 72: 108, 73: 110, 74: 111, 75: 112, 76: 113, 77: 114, 78: 115, 79: 116, 80: 117, 81: 118, 82: 119, 83: 120, 84: 121, 85: 122, 86: 124, 87: 125, 88: 126, 89: 128, 90: 129, 91: 130, 92: 132, 93: 133, 94: 134, 95: 135, 96: 145, 97: 146, 98: 147, 99: 148, 100: 149, 101: 151, 102: 152, 103: 153, 104: 155, 105: 156, 106: 157, 107: 159, 108: 160, 109: 161, 110: 162, 111: 163, 112: 164, 113: 165, 114: 166, 115: 167, 116: 169, 117: 170, 118: 171, 119: 172, 120: 173, 121: 176, 122: 177, 123: 179, 124: 180, 125: 181, 126: 182, 127: 183, 128: 186, 129: 190, 130: 191, 131: 192, 132: 193, 133: 194, 134: 196, 135: 200, 136: 201, 137: 202, 138: 203, 139: 205, 140: 209, 141: 211, 142: 212, 143: 214, 144: 215, 145: 216, 146: 220, 147: 221, 148: 222, 149: 223, 150: 224, 151: 225, 152: 227, 153: 228, 154: 229, 155: 231, 156: 235, 157: 236, 158: 237, 159: 238, 160: 240, 161: 241, 162: 242, 163: 243, 164: 247, 165: 248, 166: 249, 167: 250, 168: 254, 169: 255, 170: 256, 171: 257, 172: 258, 173: 260, 174: 261, 175: 262, 176: 263, 177: 264, 178: 272, 179: 273, 180: 274, 181: 275, 182: 276, 183: 278, 184: 279, 185: 280, 186: 281, 187: 282, 188: 283, 189: 284, 190: 286, 191: 287, 192: 288, 193: 292, 194: 293, 195: 294, 196: 295, 197: 296, 198: 297, 199: 299, 200: 303, 201: 304, 202: 305, 203: 306, 204: 307, 205: 308, 206: 309, 207: 310, 208: 313, 209: 321, 210: 322, 211: 323, 212: 324, 213: 326, 214: 327, 215: 328, 216: 329, 217: 330, 218: 331, 219: 332, 220: 333, 221: 334, 222: 335, 223: 336, 224: 337, 225: 339, 226: 341 } });
// Turns the core's overlapping Markdown spans into flat runs with one merged style each, for the
// source and live views. Pure code (no ArkUI), so it is unit tested.
export type EditorMode = 'source' | 'live';
/** What a run looks like; the editor maps these onto token fonts and colors. */
export class RunStyle {
    /** 0 for body text, 1 to 6 for headings. */
    heading: number = 0;
    bold: boolean = false;
    italic: boolean = false;
    strike: boolean = false;
    code: boolean = false;
    /** 'accent' (links, tags, list markers), 'muted' (quotes, syntax), 'highlight' or ''. */
    tone: string = '';
    /** Syntax markers away from the cursor in live view. */
    hidden: boolean = false;
    /** 'wikilink', 'embed', 'link', 'url', 'tag', 'taskopen', 'taskdone' or ''. */
    action: string = '';
    /** Start of the span that carries the action, to find its text. */
    actionStart: number = -1;
    actionEnd: number = -1;
    equals(o: RunStyle): boolean {
        bjccovmvpno3bp.instrumentFunction(0);
        bjccovmvpno3bp.instrumentRegion(0, 1);
        return this.heading === o.heading && this.bold === o.bold && this.italic === o.italic &&
            this.strike === o.strike && this.code === o.code && this.tone === o.tone && this.hidden === o.hidden &&
            this.action === o.action && this.actionStart === o.actionStart;
    }
    isPlain(): boolean {
        bjccovmvpno3bp.instrumentFunction(1);
        bjccovmvpno3bp.instrumentRegion(1, 1);
        return this.heading === 0 && !this.bold && !this.italic && !this.strike && !this.code &&
            this.tone.length === 0 && !this.hidden && this.action.length === 0;
    }
}
export class StyleRun {
    start: number;
    end: number;
    style: RunStyle;
    constructor(start: number, end: number, style: RunStyle) {
        bjccovmvpno3bp.instrumentFunction(2);
        bjccovmvpno3bp.instrumentRegion(2, 1);
        this.start = start;
        this.end = end;
        this.style = style;
    }
}
/** The text range the cursor is "on" in live view: its line, or the whole front matter. */
export class ActiveRange {
    start: number;
    end: number;
    constructor(start: number, end: number) {
        bjccovmvpno3bp.instrumentFunction(3);
        bjccovmvpno3bp.instrumentRegion(3, 1);
        this.start = start;
        this.end = end;
    }
}
export function activeRangeAt(text: string, caret: number, spans: MdSpan[]): ActiveRange {
    bjccovmvpno3bp.instrumentFunction(4);
    const c = Math.max(0, Math.min(text.length, caret));
    for (const s of spans) {
        bjccovmvpno3bp.instrumentRegion(4, 1);
        if ((s.kind === 'frontmatter' || s.kind === 'codeblock') && c >= s.start && c <= s.end) {
            bjccovmvpno3bp.instrumentBranch(4, 0, true);
            bjccovmvpno3bp.instrumentRegion(4, 2);
            return new ActiveRange(s.start, s.end);
        }
        else {
            bjccovmvpno3bp.instrumentBranch(4, 0, false);
        }
    }
    const start = text.lastIndexOf('\n', c - 1) + 1;
    let end = text.indexOf('\n', c);
    if (end < 0) {
        bjccovmvpno3bp.instrumentBranch(4, 1, true);
        bjccovmvpno3bp.instrumentRegion(4, 3);
        end = text.length;
    }
    else {
        bjccovmvpno3bp.instrumentBranch(4, 1, false);
    }
    bjccovmvpno3bp.instrumentRegion(4, 4);
    return new ActiveRange(start, end);
}
const ACTIONS: string[] = ['wikilink', 'embed', 'link', 'url', 'tag', 'taskopen', 'taskdone'];
function applySpan(style: RunStyle, s: MdSpan, mode: EditorMode, active: ActiveRange): void {
    bjccovmvpno3bp.instrumentFunction(5);
    switch (s.kind) {
        case 'heading':
            bjccovmvpno3bp.instrumentBranch(5, 0, true);
            bjccovmvpno3bp.instrumentRegion(5, 1);
            style.heading = Math.max(1, Math.min(6, s.level));
            break;
        case 'bold':
            bjccovmvpno3bp.instrumentBranch(5, 1, true);
            bjccovmvpno3bp.instrumentRegion(5, 2);
            style.bold = true;
            break;
        case 'italic':
            bjccovmvpno3bp.instrumentBranch(5, 2, true);
            bjccovmvpno3bp.instrumentRegion(5, 3);
            style.italic = true;
            break;
        case 'strike':
            bjccovmvpno3bp.instrumentBranch(5, 3, true);
            bjccovmvpno3bp.instrumentRegion(5, 4);
            style.strike = true;
            break;
        case 'highlight':
            bjccovmvpno3bp.instrumentBranch(5, 4, true);
            bjccovmvpno3bp.instrumentRegion(5, 5);
            style.tone = 'highlight';
            break;
        case 'inlinecode':
            bjccovmvpno3bp.instrumentBranch(5, 5, true);
            bjccovmvpno3bp.instrumentRegion(5, 6);
        case 'codeblock':
            bjccovmvpno3bp.instrumentBranch(5, 6, true);
            bjccovmvpno3bp.instrumentRegion(5, 7);
        case 'table':
            bjccovmvpno3bp.instrumentBranch(5, 7, true);
            bjccovmvpno3bp.instrumentRegion(5, 8);
        case 'math':
            bjccovmvpno3bp.instrumentBranch(5, 8, true);
            bjccovmvpno3bp.instrumentRegion(5, 9);
            style.code = true;
            break;
        case 'frontmatter':
            bjccovmvpno3bp.instrumentBranch(5, 9, true);
            bjccovmvpno3bp.instrumentRegion(5, 10);
            style.code = true;
            style.tone = 'muted';
            if (mode === 'live' && !(active.start <= s.start && active.end >= s.end)) {
                bjccovmvpno3bp.instrumentBranch(5, 16, true);
                bjccovmvpno3bp.instrumentRegion(5, 17);
                // The properties block above the editor shows it instead.
                style.hidden = true;
            }
            else {
                bjccovmvpno3bp.instrumentBranch(5, 16, false);
            }
            break;
        case 'quote':
            bjccovmvpno3bp.instrumentBranch(5, 10, true);
            bjccovmvpno3bp.instrumentRegion(5, 11);
        case 'comment':
            bjccovmvpno3bp.instrumentBranch(5, 11, true);
            bjccovmvpno3bp.instrumentRegion(5, 12);
        case 'rule':
            bjccovmvpno3bp.instrumentBranch(5, 12, true);
            bjccovmvpno3bp.instrumentRegion(5, 13);
            style.tone = 'muted';
            break;
        case 'listmarker':
            bjccovmvpno3bp.instrumentBranch(5, 13, true);
            bjccovmvpno3bp.instrumentRegion(5, 14);
            style.tone = 'accent';
            break;
        case 'syntax':
            bjccovmvpno3bp.instrumentBranch(5, 14, true);
            bjccovmvpno3bp.instrumentRegion(5, 15);
            style.tone = 'muted';
            if (mode === 'live' && (s.end < active.start || s.start > active.end)) {
                bjccovmvpno3bp.instrumentBranch(5, 17, true);
                bjccovmvpno3bp.instrumentRegion(5, 18);
                style.hidden = true;
            }
            else {
                bjccovmvpno3bp.instrumentBranch(5, 17, false);
            }
            break;
        default:
            bjccovmvpno3bp.instrumentBranch(5, 15, true);
            bjccovmvpno3bp.instrumentRegion(5, 16);
            break;
    }
    if (ACTIONS.indexOf(s.kind) >= 0) {
        bjccovmvpno3bp.instrumentBranch(5, 18, true);
        bjccovmvpno3bp.instrumentRegion(5, 19);
        if (s.kind !== 'taskopen' && s.kind !== 'taskdone') {
            bjccovmvpno3bp.instrumentBranch(5, 19, true);
            bjccovmvpno3bp.instrumentRegion(5, 20);
            style.tone = 'accent';
        }
        else {
            bjccovmvpno3bp.instrumentBranch(5, 19, false);
        }
        if (mode === 'live') {
            bjccovmvpno3bp.instrumentBranch(5, 20, true);
            bjccovmvpno3bp.instrumentRegion(5, 21);
            style.action = s.kind;
            style.actionStart = s.start;
            style.actionEnd = s.end;
        }
        else {
            bjccovmvpno3bp.instrumentBranch(5, 20, false);
        }
    }
    else {
        bjccovmvpno3bp.instrumentBranch(5, 18, false);
    }
}
/**
 * Flat runs covering [0, text.length): every boundary of every span splits the text, each piece
 * takes the merged style of the spans over it, and equal neighbors are joined. Plain runs are
 * left out (the editor's base style covers them).
 */
export function styleRuns(text: string, spans: MdSpan[], mode: EditorMode, active: ActiveRange): StyleRun[] {
    bjccovmvpno3bp.instrumentFunction(6);
    const len = text.length;
    const valid = spans.filter((s: MdSpan) => { bjccovmvpno3bp.instrumentFunction(7); return s.end > s.start && s.start < len; })
        .map((s: MdSpan): MdSpan => {
        bjccovmvpno3bp.instrumentFunction(8);
        bjccovmvpno3bp.instrumentRegion(8, 1);
        return { start: Math.max(0, s.start), end: Math.min(len, s.end), kind: s.kind, level: s.level };
    });
    const cuts: number[] = [0, len];
    for (const s of valid) {
        bjccovmvpno3bp.instrumentRegion(6, 1);
        cuts.push(s.start, s.end);
    }
    cuts.sort((a: number, b: number) => { bjccovmvpno3bp.instrumentFunction(9); return a - b; });
    const bounds = cuts.filter((v: number, i: number) => { bjccovmvpno3bp.instrumentFunction(10); return i === 0 || v !== cuts[i - 1]; });
    valid.sort((a: MdSpan, b: MdSpan) => { bjccovmvpno3bp.instrumentFunction(11); return a.start - b.start; });
    const runs: StyleRun[] = [];
    let next = 0;
    let open: MdSpan[] = [];
    for (let i = 0; i + 1 < bounds.length; i++) {
        bjccovmvpno3bp.instrumentRegion(6, 2);
        const a = bounds[i];
        const b = bounds[i + 1];
        while (next < valid.length && valid[next].start <= a) {
            bjccovmvpno3bp.instrumentRegion(6, 3);
            open.push(valid[next]);
            next++;
        }
        open = open.filter((s: MdSpan) => { bjccovmvpno3bp.instrumentFunction(12); return s.end > a; });
        const style = new RunStyle();
        for (const s of open) {
            bjccovmvpno3bp.instrumentRegion(6, 4);
            if (s.start <= a && s.end >= b) {
                bjccovmvpno3bp.instrumentBranch(6, 0, true);
                bjccovmvpno3bp.instrumentRegion(6, 5);
                applySpan(style, s, mode, active);
            }
            else {
                bjccovmvpno3bp.instrumentBranch(6, 0, false);
            }
        }
        if (style.isPlain()) {
            bjccovmvpno3bp.instrumentBranch(6, 1, true);
            bjccovmvpno3bp.instrumentRegion(6, 6);
            continue;
        }
        else {
            bjccovmvpno3bp.instrumentBranch(6, 1, false);
        }
        const last = runs.length > 0 ? (bjccovmvpno3bp.instrumentBranch(6, 2, true), runs[runs.length - 1]) : (bjccovmvpno3bp.instrumentBranch(6, 2, false), undefined);
        if (last !== undefined && last.end === a && last.style.equals(style)) {
            bjccovmvpno3bp.instrumentBranch(6, 3, true);
            bjccovmvpno3bp.instrumentRegion(6, 7);
            last.end = b;
        }
        else {
            bjccovmvpno3bp.instrumentBranch(6, 3, false);
            bjccovmvpno3bp.instrumentRegion(6, 8);
            runs.push(new StyleRun(a, b, style));
        }
    }
    bjccovmvpno3bp.instrumentRegion(6, 9);
    return runs;
}
/** Target of a wikilink or embed: "[[Note#Heading|alias]]" gives "Note#Heading". */
export function wikiTarget(raw: string): string {
    bjccovmvpno3bp.instrumentFunction(13);
    let t = raw.replace(/^!?\[\[/, '').replace(/\]\]$/, '');
    const pipe = t.indexOf('|');
    if (pipe >= 0) {
        bjccovmvpno3bp.instrumentBranch(13, 0, true);
        bjccovmvpno3bp.instrumentRegion(13, 1);
        t = t.substring(0, pipe);
    }
    else {
        bjccovmvpno3bp.instrumentBranch(13, 0, false);
    }
    bjccovmvpno3bp.instrumentRegion(13, 2);
    return t.trim();
}
/** URL of a Markdown link "[text](url)". */
export function linkUrl(raw: string): string {
    bjccovmvpno3bp.instrumentFunction(14);
    const open = raw.lastIndexOf('](');
    if (open < 0) {
        bjccovmvpno3bp.instrumentBranch(14, 0, true);
        bjccovmvpno3bp.instrumentRegion(14, 1);
        return raw.trim();
    }
    else {
        bjccovmvpno3bp.instrumentBranch(14, 0, false);
    }
    bjccovmvpno3bp.instrumentRegion(14, 2);
    return raw.substring(open + 2).replace(/\)$/, '').trim().replace(/^<|>$/g, '');
}
/** The open "[[query" before the caret on the same line, or undefined when there is none. */
export class LinkQuery {
    /** Offset just after "[[". */
    start: number;
    query: string;
    constructor(start: number, query: string) {
        bjccovmvpno3bp.instrumentFunction(15);
        bjccovmvpno3bp.instrumentRegion(15, 1);
        this.start = start;
        this.query = query;
    }
}
export function openLinkQuery(text: string, caret: number): LinkQuery | undefined {
    bjccovmvpno3bp.instrumentFunction(16);
    const lineStart = text.lastIndexOf('\n', caret - 1) + 1;
    const before = text.substring(lineStart, caret);
    const open = before.lastIndexOf('[[');
    if (open < 0) {
        bjccovmvpno3bp.instrumentBranch(16, 0, true);
        bjccovmvpno3bp.instrumentRegion(16, 1);
        return undefined;
    }
    else {
        bjccovmvpno3bp.instrumentBranch(16, 0, false);
    }
    const query = before.substring(open + 2);
    if (query.indexOf(']]') >= 0 || query.indexOf('|') >= 0 || query.indexOf('#') >= 0 || query.length > 80) {
        bjccovmvpno3bp.instrumentBranch(16, 1, true);
        bjccovmvpno3bp.instrumentRegion(16, 2);
        return undefined;
    }
    else {
        bjccovmvpno3bp.instrumentBranch(16, 1, false);
    }
    bjccovmvpno3bp.instrumentRegion(16, 3);
    return new LinkQuery(lineStart + open + 2, query);
}
/** Headings for the outline: level, text and offset. */
export class OutlineEntry {
    level: number;
    text: string;
    offset: number;
    constructor(level: number, text: string, offset: number) {
        bjccovmvpno3bp.instrumentFunction(17);
        bjccovmvpno3bp.instrumentRegion(17, 1);
        this.level = level;
        this.text = text;
        this.offset = offset;
    }
}
export function outlineOf(text: string, spans: MdSpan[]): OutlineEntry[] {
    bjccovmvpno3bp.instrumentFunction(18);
    bjccovmvpno3bp.instrumentRegion(18, 1);
    return spans.filter((s: MdSpan) => { bjccovmvpno3bp.instrumentFunction(19); return s.kind === 'heading'; })
        .map((s: MdSpan) => { bjccovmvpno3bp.instrumentFunction(20); return new OutlineEntry(Math.max(1, s.level), text.substring(s.start, s.end).replace(/^#{1,6}[ \t]+/, '').replace(/[ \t]+#+[ \t]*$/, ''), s.start); });
}
/** A whole-line edit for the formatting bar. */
export class LineEdit {
    start: number;
    len: number;
    insert: string;
    caret: number;
    constructor(start: number, len: number, insert: string, caret: number) {
        bjccovmvpno3bp.instrumentFunction(21);
        bjccovmvpno3bp.instrumentRegion(21, 1);
        this.start = start;
        this.len = len;
        this.insert = insert;
        this.caret = caret;
    }
}
/**
 * Sets or toggles a line prefix such as "# ", "- ", "- [ ] ", "1. " or "> " on the line with
 * the caret. Headings replace an existing heading marker; the same prefix again removes it.
 */
export function togglePrefix(text: string, caret: number, prefix: string): LineEdit {
    bjccovmvpno3bp.instrumentFunction(22);
    const start = text.lastIndexOf('\n', caret - 1) + 1;
    let end = text.indexOf('\n', caret);
    if (end < 0) {
        bjccovmvpno3bp.instrumentBranch(22, 0, true);
        bjccovmvpno3bp.instrumentRegion(22, 1);
        end = text.length;
    }
    else {
        bjccovmvpno3bp.instrumentBranch(22, 0, false);
    }
    const line = text.substring(start, end);
    const existing = /^(#{1,6} |- \[[ xX]\] |[-*+] |\d+[.)] |> )/.exec(line);
    let body = line;
    let had = '';
    if (existing !== null) {
        bjccovmvpno3bp.instrumentBranch(22, 1, true);
        bjccovmvpno3bp.instrumentRegion(22, 2);
        had = existing[0];
        body = line.substring(had.length);
    }
    else {
        bjccovmvpno3bp.instrumentBranch(22, 1, false);
    }
    bjccovmvpno3bp.instrumentRegion(22, 3);
    const insert = had === prefix ? (bjccovmvpno3bp.instrumentBranch(22, 2, true), body) : (bjccovmvpno3bp.instrumentBranch(22, 2, false), prefix + body);
    const shift = insert.length - line.length;
    return new LineEdit(start, line.length, insert, Math.max(start, caret + shift));
}
/** Wraps the selection in markers ("**", "_", "`", "==", "~~", "[[" + "]]"). */
export function wrapSelection(text: string, start: number, end: number, open: string, close: string): LineEdit {
    bjccovmvpno3bp.instrumentFunction(23);
    const s = Math.min(start, end);
    const e = Math.max(start, end);
    const inner = text.substring(s, e);
    if (s === e) {
        bjccovmvpno3bp.instrumentBranch(23, 0, true);
        bjccovmvpno3bp.instrumentRegion(23, 1);
        return new LineEdit(s, 0, open + close, s + open.length);
    }
    else {
        bjccovmvpno3bp.instrumentBranch(23, 0, false);
    }
    bjccovmvpno3bp.instrumentRegion(23, 2);
    return new LineEdit(s, e - s, open + inner + close, e + open.length + close.length);
}
/** A property value for display: JSON lists joined with commas. */
export function propertyText(p: NoteProperty): string {
    bjccovmvpno3bp.instrumentFunction(24);
    const v = p.value.trim();
    if (v.startsWith('[') && v.endsWith(']')) {
        bjccovmvpno3bp.instrumentBranch(24, 0, true);
        bjccovmvpno3bp.instrumentRegion(24, 1);
        try {
            bjccovmvpno3bp.instrumentRegion(24, 2);
            const list = JSON.parse(v) as string[];
            return list.map((x: string) => { bjccovmvpno3bp.instrumentFunction(25); return p.key === 'tags' ? (bjccovmvpno3bp.instrumentBranch(25, 0, true), `#${x.replace(/^#/, '')}`) : (bjccovmvpno3bp.instrumentBranch(25, 0, false), `${x}`); }).join(', ');
        }
        catch (e) {
            bjccovmvpno3bp.instrumentRegion(24, 3);
            return v;
        }
    }
    else {
        bjccovmvpno3bp.instrumentBranch(24, 0, false);
    }
    bjccovmvpno3bp.instrumentRegion(24, 4);
    return v;
}
/**
 * Replaces the first unlinked mention of `title` on line `line` of `text` with a wikilink:
 * `[[Title]]`, or `[[Title|text]]` when the text differs (casing). Returns the new text, or ''
 * when the mention is no longer there.
 */
export function linkMentionIn(text: string, line: number, title: string): string {
    bjccovmvpno3bp.instrumentFunction(26);
    const lines = text.split('\n');
    if (line < 0 || line >= lines.length) {
        bjccovmvpno3bp.instrumentBranch(26, 0, true);
        bjccovmvpno3bp.instrumentRegion(26, 1);
        return '';
    }
    else {
        bjccovmvpno3bp.instrumentBranch(26, 0, false);
    }
    const src = lines[line];
    const lower = src.toLowerCase();
    const needle = title.toLowerCase();
    let at = lower.indexOf(needle);
    while (at >= 0) {
        bjccovmvpno3bp.instrumentRegion(26, 2);
        const before = src.substring(0, at);
        const insideLink = before.lastIndexOf('[[') > before.lastIndexOf(']]');
        if (!insideLink) {
            bjccovmvpno3bp.instrumentBranch(26, 1, true);
            bjccovmvpno3bp.instrumentRegion(26, 3);
            const found = src.substring(at, at + title.length);
            const link = found === title ? (bjccovmvpno3bp.instrumentBranch(26, 2, true), `[[${title}]]`) : (bjccovmvpno3bp.instrumentBranch(26, 2, false), `[[${title}|${found}]]`);
            lines[line] = src.substring(0, at) + link + src.substring(at + title.length);
            return lines.join('\n');
        }
        else {
            bjccovmvpno3bp.instrumentBranch(26, 1, false);
        }
        bjccovmvpno3bp.instrumentRegion(26, 5);
        at = lower.indexOf(needle, at + needle.length);
    }
    bjccovmvpno3bp.instrumentRegion(26, 4);
    return '';
}
