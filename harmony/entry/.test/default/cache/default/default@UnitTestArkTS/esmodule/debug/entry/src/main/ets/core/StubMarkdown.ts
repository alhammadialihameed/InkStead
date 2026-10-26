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
let bjccovmvpno3ch = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/core/StubMarkdown.ets", hash: "1e3c0b1fc2c4717d5195ad06ffe45a4f7cdf835531edacdfbbf22686a4bf6db3", lineCnt: 433, count: 0, projectPath: "", functions: { 0: { name: "SpanList.add", count: 0, regions: { 0: { startLoc: { line: 21, col: 3 }, endLoc: { line: 25, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 22, col: 22 }, endLoc: { line: 24, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 22, col: 9 }, endLoc: { line: 22, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 0 }, 1: { name: "Line.constructor", count: 0, regions: { 0: { startLoc: { line: 32, col: 3 }, endLoc: { line: 35, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 33, col: 5 }, endLoc: { line: 35, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "splitLines", count: 0, regions: { 0: { startLoc: { line: 38, col: 1 }, endLoc: { line: 50, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 41, col: 3 }, endLoc: { line: 48, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 43, col: 18 }, endLoc: { line: 45, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 49, col: 3 }, endLoc: { line: 50, col: 2 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 46, col: 5 }, endLoc: { line: 48, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 43, col: 9 }, endLoc: { line: 43, col: 16 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 2 }, 3: { name: "frontMatterEnd", count: 0, regions: { 0: { startLoc: { line: 53, col: 1 }, endLoc: { line: 64, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 54, col: 62 }, endLoc: { line: 56, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 57, col: 3 }, endLoc: { line: 62, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 59, col: 37 }, endLoc: { line: 61, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 63, col: 3 }, endLoc: { line: 64, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 54, col: 7 }, endLoc: { line: 54, col: 60 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 59, col: 9 }, endLoc: { line: 59, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "mask", count: 0, regions: { 0: { startLoc: { line: 67, col: 1 }, endLoc: { line: 69, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 68, col: 3 }, endLoc: { line: 69, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 4 }, 5: { name: "pairs", count: 0, regions: { 0: { startLoc: { line: 72, col: 1 }, endLoc: { line: 88, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 76, col: 3 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 82, col: 73 }, endLoc: { line: 84, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 87, col: 3 }, endLoc: { line: 88, col: 2 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 85, col: 5 }, endLoc: { line: 86, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 82, col: 9 }, endLoc: { line: 82, col: 71 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "inlineSpans", count: 0, regions: { 0: { startLoc: { line: 90, col: 1 }, endLoc: { line: 169, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 99, col: 3 }, endLoc: { line: 110, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 114, col: 3 }, endLoc: { line: 123, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 127, col: 3 }, endLoc: { line: 131, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 136, col: 3 }, endLoc: { line: 144, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 146, col: 3 }, endLoc: { line: 149, col: 4 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 155, col: 3 }, endLoc: { line: 168, col: 4 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 156, col: 78 }, endLoc: { line: 158, col: 6 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 160, col: 5 }, endLoc: { line: 162, col: 6 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 164, col: 75 }, endLoc: { line: 166, col: 6 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 167, col: 5 }, endLoc: { line: 168, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 103, col: 33 }, endLoc: { line: 103, col: 61 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 104, col: 18 }, endLoc: { line: 104, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 106, col: 42 }, endLoc: { line: 106, col: 66 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 119, col: 35 }, endLoc: { line: 119, col: 63 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 156, col: 9 }, endLoc: { line: 156, col: 76 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 5: { startLoc: { line: 164, col: 9 }, endLoc: { line: 164, col: 73 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 6 }, 7: { name: "stubMarkdownSpans", count: 0, regions: { 0: { startLoc: { line: 172, col: 1 }, endLoc: { line: 244, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 177, col: 15 }, endLoc: { line: 181, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 184, col: 3 }, endLoc: { line: 238, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 188, col: 26 }, endLoc: { line: 195, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 189, col: 55 }, endLoc: { line: 193, col: 8 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 196, col: 25 }, endLoc: { line: 201, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 203, col: 27 }, endLoc: { line: 208, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 209, col: 23 }, endLoc: { line: 213, col: 6 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 216, col: 25 }, endLoc: { line: 220, col: 6 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 223, col: 24 }, endLoc: { line: 233, col: 6 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 229, col: 26 }, endLoc: { line: 232, col: 8 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 234, col: 40 }, endLoc: { line: 236, col: 6 }, count: 0, ignored: 0 }, 12: { startLoc: { line: 239, col: 24 }, endLoc: { line: 241, col: 4 }, count: 0, ignored: 0 }, 13: { startLoc: { line: 242, col: 3 }, endLoc: { line: 244, col: 2 }, count: 0, ignored: 0 }, 14: { startLoc: { line: 237, col: 5 }, endLoc: { line: 238, col: 4 }, count: 0, ignored: 0 }, 15: { startLoc: { line: 194, col: 7 }, endLoc: { line: 195, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 177, col: 7 }, endLoc: { line: 177, col: 13 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 188, col: 9 }, endLoc: { line: 188, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 189, col: 11 }, endLoc: { line: 189, col: 53 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 196, col: 9 }, endLoc: { line: 196, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 203, col: 9 }, endLoc: { line: 203, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 5: { startLoc: { line: 209, col: 9 }, endLoc: { line: 209, col: 21 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 6: { startLoc: { line: 216, col: 9 }, endLoc: { line: 216, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 7: { startLoc: { line: 223, col: 9 }, endLoc: { line: 223, col: 22 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 8: { startLoc: { line: 229, col: 11 }, endLoc: { line: 229, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 9: { startLoc: { line: 231, col: 41 }, endLoc: { line: 231, col: 82 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 10: { startLoc: { line: 234, col: 9 }, endLoc: { line: 234, col: 38 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 11: { startLoc: { line: 239, col: 7 }, endLoc: { line: 239, col: 22 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 7 }, 8: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 242, col: 18 }, endLoc: { line: 242, col: 78 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 8 }, 9: { name: "escapeHtml", count: 0, regions: { 0: { startLoc: { line: 246, col: 1 }, endLoc: { line: 248, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 247, col: 3 }, endLoc: { line: 248, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "inlineHtml", count: 0, regions: { 0: { startLoc: { line: 252, col: 1 }, endLoc: { line: 282, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 253, col: 3 }, endLoc: { line: 282, col: 2 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 257, col: 5 }, endLoc: { line: 258, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 264, col: 5 }, endLoc: { line: 265, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 268, col: 5 }, endLoc: { line: 271, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "anonymous_1", count: 0, regions: { 0: { startLoc: { line: 255, col: 31 }, endLoc: { line: 258, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "anonymous_2", count: 0, regions: { 0: { startLoc: { line: 259, col: 39 }, endLoc: { line: 265, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 261, col: 33 }, endLoc: { line: 263, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 261, col: 9 }, endLoc: { line: 261, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 12 }, 13: { name: "anonymous_3", count: 0, regions: { 0: { startLoc: { line: 266, col: 38 }, endLoc: { line: 271, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 268, col: 20 }, endLoc: { line: 268, col: 64 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 269, col: 19 }, endLoc: { line: 269, col: 64 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 13 }, 14: { name: "anonymous_4", count: 0, regions: { 0: { startLoc: { line: 279, col: 5 }, endLoc: { line: 279, col: 115 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 14 }, 15: { name: "anonymous_5", count: 0, regions: { 0: { startLoc: { line: 280, col: 39 }, endLoc: { line: 280, col: 85 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "stubMarkdownHtml", count: 0, regions: { 0: { startLoc: { line: 285, col: 1 }, endLoc: { line: 363, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 303, col: 3 }, endLoc: { line: 359, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 306, col: 25 }, endLoc: { line: 318, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 311, col: 7 }, endLoc: { line: 314, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 321, col: 32 }, endLoc: { line: 324, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 324, col: 12 }, endLoc: { line: 357, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 324, col: 34 }, endLoc: { line: 329, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 329, col: 12 }, endLoc: { line: 357, col: 6 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 329, col: 30 }, endLoc: { line: 333, col: 6 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 333, col: 12 }, endLoc: { line: 357, col: 6 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 333, col: 31 }, endLoc: { line: 337, col: 6 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 337, col: 12 }, endLoc: { line: 357, col: 6 }, count: 0, ignored: 0 }, 12: { startLoc: { line: 337, col: 31 }, endLoc: { line: 354, col: 6 }, count: 0, ignored: 0 }, 13: { startLoc: { line: 354, col: 12 }, endLoc: { line: 357, col: 6 }, count: 0, ignored: 0 }, 14: { startLoc: { line: 340, col: 29 }, endLoc: { line: 344, col: 8 }, count: 0, ignored: 0 }, 15: { startLoc: { line: 347, col: 26 }, endLoc: { line: 351, col: 8 }, count: 0, ignored: 0 }, 16: { startLoc: { line: 351, col: 14 }, endLoc: { line: 353, col: 8 }, count: 0, ignored: 0 }, 17: { startLoc: { line: 360, col: 3 }, endLoc: { line: 363, col: 2 }, count: 0, ignored: 0 }, 18: { startLoc: { line: 294, col: 7 }, endLoc: { line: 295, col: 6 }, count: 0, ignored: 0 }, 19: { startLoc: { line: 300, col: 7 }, endLoc: { line: 301, col: 6 }, count: 0, ignored: 0 }, 20: { startLoc: { line: 358, col: 5 }, endLoc: { line: 359, col: 4 }, count: 0, ignored: 0 }, 21: { startLoc: { line: 315, col: 7 }, endLoc: { line: 318, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 306, col: 9 }, endLoc: { line: 306, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 321, col: 9 }, endLoc: { line: 321, col: 30 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 324, col: 16 }, endLoc: { line: 324, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 329, col: 16 }, endLoc: { line: 329, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 333, col: 16 }, endLoc: { line: 333, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 5: { startLoc: { line: 337, col: 16 }, endLoc: { line: 337, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 6: { startLoc: { line: 339, col: 19 }, endLoc: { line: 339, col: 51 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 7: { startLoc: { line: 340, col: 11 }, endLoc: { line: 340, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 8: { startLoc: { line: 347, col: 11 }, endLoc: { line: 347, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 9: { startLoc: { line: 348, col: 25 }, endLoc: { line: 348, col: 58 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 16 }, 17: { name: "anonymous_6", count: 0, regions: { 0: { startLoc: { line: 291, col: 17 }, endLoc: { line: 296, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 292, col: 26 }, endLoc: { line: 295, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 292, col: 9 }, endLoc: { line: 292, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 17 }, 18: { name: "anonymous_7", count: 0, regions: { 0: { startLoc: { line: 297, col: 21 }, endLoc: { line: 302, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 298, col: 30 }, endLoc: { line: 301, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 298, col: 9 }, endLoc: { line: 298, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 18 }, 19: { name: "unquote", count: 0, regions: { 0: { startLoc: { line: 365, col: 1 }, endLoc: { line: 371, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 367, col: 110 }, endLoc: { line: 369, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 370, col: 3 }, endLoc: { line: 371, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 367, col: 7 }, endLoc: { line: 367, col: 108 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 19 }, 20: { name: "stubNoteProperties", count: 0, regions: { 0: { startLoc: { line: 374, col: 1 }, endLoc: { line: 408, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 379, col: 3 }, endLoc: { line: 406, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 382, col: 38 }, endLoc: { line: 385, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 388, col: 51 }, endLoc: { line: 394, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 394, col: 12 }, endLoc: { line: 405, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 394, col: 34 }, endLoc: { line: 402, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 402, col: 12 }, endLoc: { line: 405, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 397, col: 7 }, endLoc: { line: 400, col: 8 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 407, col: 3 }, endLoc: { line: 408, col: 2 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 401, col: 7 }, endLoc: { line: 402, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 382, col: 9 }, endLoc: { line: 382, col: 36 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 388, col: 9 }, endLoc: { line: 388, col: 49 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 394, col: 16 }, endLoc: { line: 394, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 401, col: 37 }, endLoc: { line: 401, col: 82 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 20 }, 21: { name: "anonymous_8", count: 0, regions: { 0: { startLoc: { line: 390, col: 14 }, endLoc: { line: 390, col: 39 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 21 }, 22: { name: "anonymous_9", count: 0, regions: { 0: { startLoc: { line: 391, col: 17 }, endLoc: { line: 391, col: 44 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 22 }, 23: { name: "stubTagsOf", count: 0, regions: { 0: { startLoc: { line: 411, col: 1 }, endLoc: { line: 432, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 414, col: 3 }, endLoc: { line: 418, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 415, col: 27 }, endLoc: { line: 417, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 419, col: 3 }, endLoc: { line: 430, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 420, col: 46 }, endLoc: { line: 422, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 423, col: 34 }, endLoc: { line: 426, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 426, col: 12 }, endLoc: { line: 429, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 431, col: 3 }, endLoc: { line: 432, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 415, col: 9 }, endLoc: { line: 415, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 420, col: 9 }, endLoc: { line: 420, col: 44 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 423, col: 9 }, endLoc: { line: 423, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 23 }, 24: { name: "anonymous_10", count: 0, regions: { 0: { startLoc: { line: 425, col: 20 }, endLoc: { line: 425, col: 80 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 24 }, 25: { name: "anonymous_11", count: 0, regions: { 0: { startLoc: { line: 427, col: 38 }, endLoc: { line: 427, col: 65 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 25 }, 26: { name: "anonymous_12", count: 0, regions: { 0: { startLoc: { line: 428, col: 18 }, endLoc: { line: 428, col: 78 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 26 }, 27: { name: "anonymous_13", count: 0, regions: { 0: { startLoc: { line: 431, col: 23 }, endLoc: { line: 431, col: 71 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 27 } }, exeLine: { 0: 3, 1: 9, 2: 10, 3: 11, 4: 12, 5: 13, 6: 14, 7: 16, 8: 18, 9: 19, 10: 21, 11: 22, 12: 23, 13: 28, 14: 29, 15: 30, 16: 32, 17: 33, 18: 34, 19: 38, 20: 39, 21: 40, 22: 41, 23: 42, 24: 43, 25: 44, 26: 46, 27: 47, 28: 49, 29: 53, 30: 54, 31: 55, 32: 57, 33: 58, 34: 59, 35: 60, 36: 63, 37: 67, 38: 68, 39: 72, 40: 73, 41: 74, 42: 75, 43: 76, 44: 77, 45: 78, 46: 79, 47: 80, 48: 81, 49: 82, 50: 83, 51: 85, 52: 87, 53: 90, 54: 91, 55: 92, 56: 93, 57: 94, 58: 97, 59: 98, 60: 99, 61: 100, 62: 101, 63: 102, 64: 103, 65: 104, 66: 105, 67: 106, 68: 107, 69: 108, 70: 109, 71: 112, 72: 113, 73: 114, 74: 115, 75: 116, 76: 117, 77: 118, 78: 119, 79: 120, 80: 121, 81: 122, 82: 125, 83: 126, 84: 127, 85: 128, 86: 129, 87: 130, 88: 133, 89: 134, 90: 135, 91: 136, 92: 137, 93: 138, 94: 139, 95: 140, 96: 141, 97: 142, 98: 143, 99: 145, 100: 146, 101: 147, 102: 148, 103: 150, 104: 151, 105: 152, 106: 155, 107: 156, 108: 157, 109: 159, 110: 160, 111: 161, 112: 163, 113: 164, 114: 165, 115: 167, 116: 172, 117: 173, 118: 174, 119: 175, 120: 176, 121: 177, 122: 178, 123: 179, 124: 180, 125: 182, 126: 183, 127: 184, 128: 185, 129: 186, 130: 187, 131: 188, 132: 189, 133: 190, 134: 191, 135: 192, 136: 194, 137: 196, 138: 197, 139: 198, 140: 199, 141: 200, 142: 202, 143: 203, 144: 204, 145: 205, 146: 206, 147: 207, 148: 209, 149: 210, 150: 211, 151: 212, 152: 214, 153: 215, 154: 216, 155: 217, 156: 218, 157: 219, 158: 221, 159: 222, 160: 223, 161: 224, 162: 225, 163: 226, 164: 227, 165: 228, 166: 229, 167: 230, 168: 231, 169: 234, 170: 235, 171: 237, 172: 239, 173: 240, 174: 242, 175: 243, 176: 246, 177: 247, 178: 250, 179: 252, 180: 253, 181: 254, 182: 255, 183: 256, 184: 257, 185: 259, 186: 260, 187: 261, 188: 262, 189: 264, 190: 266, 191: 267, 192: 268, 193: 269, 194: 270, 195: 272, 196: 273, 197: 274, 198: 275, 199: 276, 200: 277, 201: 278, 202: 279, 203: 280, 204: 281, 205: 285, 206: 286, 207: 287, 208: 288, 209: 289, 210: 290, 211: 291, 212: 292, 213: 293, 214: 294, 215: 297, 216: 298, 217: 299, 218: 300, 219: 303, 220: 304, 221: 305, 222: 306, 223: 307, 224: 308, 225: 309, 226: 310, 227: 311, 228: 312, 229: 313, 230: 315, 231: 316, 232: 317, 233: 319, 234: 320, 235: 321, 236: 322, 237: 323, 238: 324, 239: 325, 240: 326, 241: 327, 242: 328, 243: 329, 244: 330, 245: 331, 246: 332, 247: 333, 248: 334, 249: 335, 250: 336, 251: 337, 252: 338, 253: 339, 254: 340, 255: 341, 256: 342, 257: 343, 258: 345, 259: 346, 260: 347, 261: 348, 262: 349, 263: 350, 264: 351, 265: 352, 266: 354, 267: 355, 268: 356, 269: 358, 270: 360, 271: 361, 272: 362, 273: 365, 274: 366, 275: 367, 276: 368, 277: 370, 278: 374, 279: 375, 280: 376, 281: 377, 282: 378, 283: 379, 284: 380, 285: 381, 286: 382, 287: 383, 288: 384, 289: 386, 290: 387, 291: 388, 292: 389, 293: 390, 294: 391, 295: 392, 296: 393, 297: 394, 298: 395, 299: 396, 300: 397, 301: 398, 302: 399, 303: 401, 304: 402, 305: 403, 306: 404, 307: 407, 308: 411, 309: 412, 310: 413, 311: 414, 312: 415, 313: 416, 314: 419, 315: 420, 316: 421, 317: 423, 318: 424, 319: 425, 320: 426, 321: 427, 322: 428, 323: 431 } });
// Simple stand-ins for the core's Markdown functions, used with the in-memory stub only. They
// cover the common syntax line by line and are good enough to try the editor; the core parses
// with comrak and is the reference.
const FENCE = /^\s{0,3}(```|~~~)/;
const HEADING = /^(#{1,6})[ \t]+/;
const QUOTE = /^\s{0,3}>[ \t]?/;
const LIST = /^([ \t]*)([-*+]|\d{1,9}[.)])[ \t]+/;
const TASK = /^\[([ xX])\][ \t]/;
const RULE = /^\s{0,3}(\*{3,}|-{3,}|_{3,})\s*$/;
// Characters that end a tag: whitespace and ASCII punctuation except _ - /.
const TAG_STOP = /[\s!"#$%&'()*+,.:;<=>?@\[\\\]^`{|}~]/;
class SpanList {
    spans: MdSpan[] = [];
    add(start: number, end: number, kind: string, level: number): void {
        bjccovmvpno3ch.instrumentFunction(0);
        if (end > start) {
            bjccovmvpno3ch.instrumentBranch(0, 0, true);
            bjccovmvpno3ch.instrumentRegion(0, 1);
            this.spans.push({ start: start, end: end, kind: kind, level: level });
        }
        else {
            bjccovmvpno3ch.instrumentBranch(0, 0, false);
        }
    }
}
class Line {
    start: number;
    text: string;
    constructor(start: number, text: string) {
        bjccovmvpno3ch.instrumentFunction(1);
        bjccovmvpno3ch.instrumentRegion(1, 1);
        this.start = start;
        this.text = text;
    }
}
function splitLines(text: string): Line[] {
    bjccovmvpno3ch.instrumentFunction(2);
    const lines: Line[] = [];
    let start = 0;
    while (start <= text.length) {
        bjccovmvpno3ch.instrumentRegion(2, 1);
        let end = text.indexOf('\n', start);
        if (end < 0) {
            bjccovmvpno3ch.instrumentBranch(2, 0, true);
            bjccovmvpno3ch.instrumentRegion(2, 2);
            end = text.length;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(2, 0, false);
        }
        bjccovmvpno3ch.instrumentRegion(2, 4);
        lines.push(new Line(start, text.substring(start, end)));
        start = end + 1;
    }
    bjccovmvpno3ch.instrumentRegion(2, 3);
    return lines;
}
/** Index of the line that closes the front matter, or -1 when the text has none. */
function frontMatterEnd(lines: Line[]): number {
    bjccovmvpno3ch.instrumentFunction(3);
    if (lines.length < 2 || lines[0].text.trimEnd() !== '---') {
        bjccovmvpno3ch.instrumentBranch(3, 0, true);
        bjccovmvpno3ch.instrumentRegion(3, 1);
        return -1;
    }
    else {
        bjccovmvpno3ch.instrumentBranch(3, 0, false);
    }
    for (let i = 1; i < lines.length; i++) {
        bjccovmvpno3ch.instrumentRegion(3, 2);
        const t = lines[i].text.trimEnd();
        if (t === '---' || t === '...') {
            bjccovmvpno3ch.instrumentBranch(3, 1, true);
            bjccovmvpno3ch.instrumentRegion(3, 3);
            return i;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(3, 1, false);
        }
    }
    bjccovmvpno3ch.instrumentRegion(3, 4);
    return -1;
}
/** Replaces a range with spaces so later passes skip it; keeps offsets. */
function mask(s: string, start: number, end: number): string {
    bjccovmvpno3ch.instrumentFunction(4);
    bjccovmvpno3ch.instrumentRegion(4, 1);
    return s.substring(0, start) + ' '.repeat(end - start) + s.substring(end);
}
/** A pair of markers around text: the whole run gets `kind`, the markers also get 'syntax'. */
function pairs(out: SpanList, base: number, work: string, re: RegExp, marker: number, kind: string): string {
    bjccovmvpno3ch.instrumentFunction(5);
    re.lastIndex = 0;
    let m = re.exec(work);
    let masked = work;
    while (m !== null) {
        bjccovmvpno3ch.instrumentRegion(5, 1);
        const s = m.index;
        const e = s + m[0].length;
        out.add(base + s, base + e, kind, 0);
        out.add(base + s, base + s + marker, 'syntax', 0);
        out.add(base + e - marker, base + e, 'syntax', 0);
        if (kind === 'inlinecode' || kind === 'math' || kind === 'comment') {
            bjccovmvpno3ch.instrumentBranch(5, 0, true);
            bjccovmvpno3ch.instrumentRegion(5, 2);
            masked = mask(masked, s, e);
        }
        else {
            bjccovmvpno3ch.instrumentBranch(5, 0, false);
        }
        bjccovmvpno3ch.instrumentRegion(5, 4);
        m = re.exec(work);
    }
    bjccovmvpno3ch.instrumentRegion(5, 3);
    return masked;
}
function inlineSpans(out: SpanList, base: number, line: string): void {
    bjccovmvpno3ch.instrumentFunction(6);
    let work = line;
    work = pairs(out, base, work, /`[^`\n]+`/g, 1, 'inlinecode');
    work = pairs(out, base, work, /%%[^%\n]+%%/g, 2, 'comment');
    work = pairs(out, base, work, /\$[^$\s][^$\n]*\$/g, 1, 'math');
    // Embeds and wikilinks: the brackets and the target before "|" are syntax.
    const wiki = /(!?)\[\[([^\]\n]+)\]\]/g;
    let m = wiki.exec(work);
    while (m !== null) {
        bjccovmvpno3ch.instrumentRegion(6, 1);
        const s = m.index;
        const e = s + m[0].length;
        const embed = m[1].length > 0;
        out.add(base + s, base + e, embed ? (bjccovmvpno3ch.instrumentBranch(6, 0, true), 'embed') : (bjccovmvpno3ch.instrumentBranch(6, 0, false), 'wikilink'), 0);
        const open = embed ? (bjccovmvpno3ch.instrumentBranch(6, 1, true), 3) : (bjccovmvpno3ch.instrumentBranch(6, 1, false), 2);
        const pipe = m[2].indexOf('|');
        out.add(base + s, base + s + open + (pipe >= 0 ? (bjccovmvpno3ch.instrumentBranch(6, 2, true), pipe + 1) : (bjccovmvpno3ch.instrumentBranch(6, 2, false), 0)), 'syntax', 0);
        out.add(base + e - 2, base + e, 'syntax', 0);
        work = mask(work, s, e);
        m = wiki.exec(work);
    }
    const link = /!?\[([^\]\n]*)\]\(([^)\n]*)\)/g;
    m = link.exec(work);
    while (m !== null) {
        bjccovmvpno3ch.instrumentRegion(6, 2);
        const s = m.index;
        const e = s + m[0].length;
        const textEnd = s + m[0].indexOf('](');
        out.add(base + s, base + e, 'link', 0);
        out.add(base + s, base + s + (m[0].startsWith('!') ? (bjccovmvpno3ch.instrumentBranch(6, 3, true), 2) : (bjccovmvpno3ch.instrumentBranch(6, 3, false), 1)), 'syntax', 0);
        out.add(base + textEnd, base + e, 'syntax', 0);
        work = mask(work, s, e);
        m = link.exec(work);
    }
    const url = /https?:\/\/[^\s<>()\]]+/g;
    m = url.exec(work);
    while (m !== null) {
        bjccovmvpno3ch.instrumentRegion(6, 3);
        out.add(base + m.index, base + m.index + m[0].length, 'url', 0);
        work = mask(work, m.index, m.index + m[0].length);
        m = url.exec(work);
    }
    const bold = /(\*\*|__)(?=\S)(.*?\S)\1/g;
    m = bold.exec(work);
    const boldRuns: number[] = [];
    while (m !== null) {
        bjccovmvpno3ch.instrumentRegion(6, 4);
        const s = m.index;
        const e = s + m[0].length;
        out.add(base + s, base + e, 'bold', 0);
        out.add(base + s, base + s + 2, 'syntax', 0);
        out.add(base + e - 2, base + e, 'syntax', 0);
        boldRuns.push(s, e);
        m = bold.exec(work);
    }
    let italicWork = work;
    for (let i = 0; i < boldRuns.length; i += 2) {
        bjccovmvpno3ch.instrumentRegion(6, 5);
        italicWork = mask(italicWork, boldRuns[i], boldRuns[i] + 2);
        italicWork = mask(italicWork, boldRuns[i + 1] - 2, boldRuns[i + 1]);
    }
    pairs(out, base, italicWork, /(?:\*|\b_)(?=\S)[^*_\n]*?\S(?:\*|_\b)/g, 1, 'italic');
    pairs(out, base, work, /~~(?=\S)[^~\n]*?~~/g, 2, 'strike');
    pairs(out, base, work, /==(?=\S)[^=\n]*?==/g, 2, 'highlight');
    // Tags: # at the start or after whitespace, then at least one character that is not a digit.
    for (let i = 0; i < work.length; i++) {
        bjccovmvpno3ch.instrumentRegion(6, 6);
        if (work.charAt(i) !== '#' || (i > 0 && !/\s/.test(work.charAt(i - 1)))) {
            bjccovmvpno3ch.instrumentBranch(6, 4, true);
            bjccovmvpno3ch.instrumentRegion(6, 7);
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(6, 4, false);
        }
        let j = i + 1;
        while (j < work.length && !TAG_STOP.test(work.charAt(j))) {
            bjccovmvpno3ch.instrumentRegion(6, 8);
            j++;
        }
        const body = work.substring(i + 1, j);
        if (body.length > 0 && !/^[0-9]+$/.test(body.replace(/[\/_-]/g, ''))) {
            bjccovmvpno3ch.instrumentBranch(6, 5, true);
            bjccovmvpno3ch.instrumentRegion(6, 9);
            out.add(base + i, base + j, 'tag', 0);
        }
        else {
            bjccovmvpno3ch.instrumentBranch(6, 5, false);
        }
        bjccovmvpno3ch.instrumentRegion(6, 10);
        i = j;
    }
}
/** Spans for source and live styling; see MdSpan. */
export function stubMarkdownSpans(text: string): MdSpan[] {
    bjccovmvpno3ch.instrumentFunction(7);
    const out = new SpanList();
    const lines = splitLines(text);
    let first = 0;
    const fm = frontMatterEnd(lines);
    if (fm > 0) {
        bjccovmvpno3ch.instrumentBranch(7, 0, true);
        bjccovmvpno3ch.instrumentRegion(7, 1);
        const end = lines[fm].start + lines[fm].text.length;
        out.add(0, end, 'frontmatter', 0);
        first = fm + 1;
    }
    else {
        bjccovmvpno3ch.instrumentBranch(7, 0, false);
    }
    let fenceStart = -1;
    let fenceMarker = '';
    for (let i = first; i < lines.length; i++) {
        bjccovmvpno3ch.instrumentRegion(7, 2);
        const ln = lines[i];
        const t = ln.text;
        const fence = FENCE.exec(t);
        if (fenceStart >= 0) {
            bjccovmvpno3ch.instrumentBranch(7, 1, true);
            bjccovmvpno3ch.instrumentRegion(7, 3);
            if (fence !== null && fence[1] === fenceMarker) {
                bjccovmvpno3ch.instrumentBranch(7, 2, true);
                bjccovmvpno3ch.instrumentRegion(7, 4);
                out.add(lines[fenceStart].start, ln.start + t.length, 'codeblock', 0);
                out.add(ln.start, ln.start + t.length, 'syntax', 0);
                fenceStart = -1;
            }
            else {
                bjccovmvpno3ch.instrumentBranch(7, 2, false);
            }
            bjccovmvpno3ch.instrumentRegion(7, 15);
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(7, 1, false);
        }
        if (fence !== null) {
            bjccovmvpno3ch.instrumentBranch(7, 3, true);
            bjccovmvpno3ch.instrumentRegion(7, 5);
            fenceStart = i;
            fenceMarker = fence[1];
            out.add(ln.start, ln.start + t.length, 'syntax', 0);
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(7, 3, false);
        }
        const heading = HEADING.exec(t);
        if (heading !== null) {
            bjccovmvpno3ch.instrumentBranch(7, 4, true);
            bjccovmvpno3ch.instrumentRegion(7, 6);
            out.add(ln.start, ln.start + t.length, 'heading', heading[1].length);
            out.add(ln.start, ln.start + heading[0].length, 'syntax', 0);
            inlineSpans(out, ln.start, t);
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(7, 4, false);
        }
        if (RULE.test(t)) {
            bjccovmvpno3ch.instrumentBranch(7, 5, true);
            bjccovmvpno3ch.instrumentRegion(7, 7);
            out.add(ln.start, ln.start + t.length, 'rule', 0);
            out.add(ln.start, ln.start + t.length, 'syntax', 0);
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(7, 5, false);
        }
        let offset = 0;
        const quote = QUOTE.exec(t);
        if (quote !== null) {
            bjccovmvpno3ch.instrumentBranch(7, 6, true);
            bjccovmvpno3ch.instrumentRegion(7, 8);
            out.add(ln.start, ln.start + t.length, 'quote', 0);
            out.add(ln.start, ln.start + quote[0].length, 'syntax', 0);
            offset = quote[0].length;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(7, 6, false);
        }
        const rest = t.substring(offset);
        const list = LIST.exec(rest);
        if (list !== null) {
            bjccovmvpno3ch.instrumentBranch(7, 7, true);
            bjccovmvpno3ch.instrumentRegion(7, 9);
            const depth = Math.floor(list[1].replace(/\t/g, '    ').length / 2) + 1;
            const markerStart = ln.start + offset + list[1].length;
            out.add(markerStart, ln.start + offset + list[0].length, 'listmarker', depth);
            const after = rest.substring(list[0].length);
            const task = TASK.exec(after);
            if (task !== null) {
                bjccovmvpno3ch.instrumentBranch(7, 8, true);
                bjccovmvpno3ch.instrumentRegion(7, 10);
                const boxStart = ln.start + offset + list[0].length;
                out.add(boxStart, boxStart + 3, task[1] === ' ' ? (bjccovmvpno3ch.instrumentBranch(7, 9, true), 'taskopen') : (bjccovmvpno3ch.instrumentBranch(7, 9, false), 'taskdone'), 0);
            }
            else {
                bjccovmvpno3ch.instrumentBranch(7, 8, false);
            }
        }
        else {
            bjccovmvpno3ch.instrumentBranch(7, 7, false);
        }
        if (t.trimStart().startsWith('|')) {
            bjccovmvpno3ch.instrumentBranch(7, 10, true);
            bjccovmvpno3ch.instrumentRegion(7, 11);
            out.add(ln.start, ln.start + t.length, 'table', 0);
        }
        else {
            bjccovmvpno3ch.instrumentBranch(7, 10, false);
        }
        bjccovmvpno3ch.instrumentRegion(7, 14);
        inlineSpans(out, ln.start, t);
    }
    if (fenceStart >= 0) {
        bjccovmvpno3ch.instrumentBranch(7, 11, true);
        bjccovmvpno3ch.instrumentRegion(7, 12);
        out.add(lines[fenceStart].start, text.length, 'codeblock', 0);
    }
    else {
        bjccovmvpno3ch.instrumentBranch(7, 11, false);
    }
    bjccovmvpno3ch.instrumentRegion(7, 13);
    out.spans.sort((a: MdSpan, b: MdSpan) => { bjccovmvpno3ch.instrumentFunction(8); return a.start - b.start || b.end - a.end; });
    return out.spans;
}
function escapeHtml(s: string): string {
    bjccovmvpno3ch.instrumentFunction(9);
    bjccovmvpno3ch.instrumentRegion(9, 1);
    return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}
const IMAGE_EXT = /\.(avif|bmp|gif|jpe?g|png|svg|webp|heic)$/i;
function inlineHtml(raw: string): string {
    bjccovmvpno3ch.instrumentFunction(10);
    bjccovmvpno3ch.instrumentRegion(10, 1);
    let s = escapeHtml(raw);
    const codes: string[] = [];
    s = s.replace(/`([^`]+)`/g, (whole: string, code: string) => {
        bjccovmvpno3ch.instrumentFunction(11);
        codes.push(`<code>${code}</code>`);
        bjccovmvpno3ch.instrumentRegion(10, 2);
        return `\u0001${codes.length - 1}\u0001`;
    });
    s = s.replace(/!\[\[([^\]]+)\]\]/g, (whole: string, inner: string) => {
        bjccovmvpno3ch.instrumentFunction(12);
        const target = inner.split('|')[0];
        if (IMAGE_EXT.test(target)) {
            bjccovmvpno3ch.instrumentBranch(12, 0, true);
            bjccovmvpno3ch.instrumentRegion(12, 1);
            return `<img src="${target}" alt="">`;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(12, 0, false);
        }
        bjccovmvpno3ch.instrumentRegion(10, 3);
        return `<a href="inkstead://open?path=${encodeURIComponent(target)}" class="embed">${target}</a>`;
    });
    s = s.replace(/\[\[([^\]]+)\]\]/g, (whole: string, inner: string) => {
        bjccovmvpno3ch.instrumentFunction(13);
        const pipe = inner.indexOf('|');
        bjccovmvpno3ch.instrumentRegion(10, 4);
        const target = pipe >= 0 ? (bjccovmvpno3ch.instrumentBranch(13, 0, true), inner.substring(0, pipe)) : (bjccovmvpno3ch.instrumentBranch(13, 0, false), inner);
        const label = pipe >= 0 ? (bjccovmvpno3ch.instrumentBranch(13, 1, true), inner.substring(pipe + 1)) : (bjccovmvpno3ch.instrumentBranch(13, 1, false), inner);
        return `<a href="inkstead://open?path=${encodeURIComponent(target)}">${label}</a>`;
    });
    s = s.replace(/!\[([^\]]*)\]\(([^)]*)\)/g, '<img src="$2" alt="$1">');
    s = s.replace(/\[([^\]]+)\]\(([^)]*)\)/g, '<a href="$2">$1</a>');
    s = s.replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>');
    s = s.replace(/\*([^*]+)\*/g, '<em>$1</em>');
    s = s.replace(/~~(.+?)~~/g, '<del>$1</del>');
    s = s.replace(/==(.+?)==/g, '<mark>$1</mark>');
    s = s.replace(/(^|\s)#([^\s#.,;:!?()\[\]{}"']*[^\s#.,;:!?()\[\]{}"'0-9][^\s#.,;:!?()\[\]{}"']*)/g, (whole: string, lead: string, tag: string) => { bjccovmvpno3ch.instrumentFunction(14); return `${lead}<a href="inkstead://tag/${tag}" class="tag">#${tag}</a>`; });
    s = s.replace(/\u0001(\d+)\u0001/g, (whole: string, n: string) => { bjccovmvpno3ch.instrumentFunction(15); return codes[Number(n)]; });
    return s;
}
/** Reading view body for the stub: headings, paragraphs, lists, tasks, quotes and code. */
export function stubMarkdownHtml(text: string): string {
    bjccovmvpno3ch.instrumentFunction(16);
    const lines = splitLines(text);
    const html: string[] = [];
    let i = frontMatterEnd(lines) + 1;
    let para: string[] = [];
    let listOpen = '';
    const flush = () => {
        bjccovmvpno3ch.instrumentFunction(17);
        if (para.length > 0) {
            bjccovmvpno3ch.instrumentBranch(17, 0, true);
            bjccovmvpno3ch.instrumentRegion(17, 1);
            html.push(`<p>${para.join('<br>')}</p>`);
            bjccovmvpno3ch.instrumentRegion(16, 18);
            para = [];
        }
        else {
            bjccovmvpno3ch.instrumentBranch(17, 0, false);
        }
    };
    const closeList = () => {
        bjccovmvpno3ch.instrumentFunction(18);
        if (listOpen.length > 0) {
            bjccovmvpno3ch.instrumentBranch(18, 0, true);
            bjccovmvpno3ch.instrumentRegion(18, 1);
            html.push(`</${listOpen}>`);
            bjccovmvpno3ch.instrumentRegion(16, 19);
            listOpen = '';
        }
        else {
            bjccovmvpno3ch.instrumentBranch(18, 0, false);
        }
    };
    while (i < lines.length) {
        bjccovmvpno3ch.instrumentRegion(16, 1);
        const t = lines[i].text;
        const fence = FENCE.exec(t);
        if (fence !== null) {
            bjccovmvpno3ch.instrumentBranch(16, 0, true);
            bjccovmvpno3ch.instrumentRegion(16, 2);
            flush();
            closeList();
            const code: string[] = [];
            i++;
            while (i < lines.length && !lines[i].text.trimStart().startsWith(fence[1])) {
                bjccovmvpno3ch.instrumentRegion(16, 3);
                code.push(escapeHtml(lines[i].text));
                i++;
            }
            bjccovmvpno3ch.instrumentRegion(16, 21);
            html.push(`<pre><code>${code.join('\n')}</code></pre>`);
            i++;
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(16, 0, false);
        }
        const heading = HEADING.exec(t);
        const list = LIST.exec(t);
        if (t.trim().length === 0) {
            bjccovmvpno3ch.instrumentBranch(16, 1, true);
            bjccovmvpno3ch.instrumentRegion(16, 4);
            flush();
            closeList();
        }
        else {
            bjccovmvpno3ch.instrumentBranch(16, 1, false);
            bjccovmvpno3ch.instrumentRegion(16, 5);
            if (heading !== null) {
                bjccovmvpno3ch.instrumentBranch(16, 2, true);
                bjccovmvpno3ch.instrumentRegion(16, 6);
                flush();
                closeList();
                const n = heading[1].length;
                html.push(`<h${n}>${inlineHtml(t.substring(heading[0].length))}</h${n}>`);
            }
            else {
                bjccovmvpno3ch.instrumentBranch(16, 2, false);
                bjccovmvpno3ch.instrumentRegion(16, 7);
                if (RULE.test(t)) {
                    bjccovmvpno3ch.instrumentBranch(16, 3, true);
                    bjccovmvpno3ch.instrumentRegion(16, 8);
                    flush();
                    closeList();
                    html.push('<hr>');
                }
                else {
                    bjccovmvpno3ch.instrumentBranch(16, 3, false);
                    bjccovmvpno3ch.instrumentRegion(16, 9);
                    if (QUOTE.test(t)) {
                        bjccovmvpno3ch.instrumentBranch(16, 4, true);
                        bjccovmvpno3ch.instrumentRegion(16, 10);
                        flush();
                        closeList();
                        html.push(`<blockquote><p>${inlineHtml(t.replace(QUOTE, ''))}</p></blockquote>`);
                    }
                    else {
                        bjccovmvpno3ch.instrumentBranch(16, 4, false);
                        bjccovmvpno3ch.instrumentRegion(16, 11);
                        if (list !== null) {
                            bjccovmvpno3ch.instrumentBranch(16, 5, true);
                            bjccovmvpno3ch.instrumentRegion(16, 12);
                            flush();
                            const tag = /\d/.test(list[2]) ? (bjccovmvpno3ch.instrumentBranch(16, 6, true), 'ol') : (bjccovmvpno3ch.instrumentBranch(16, 6, false), 'ul');
                            if (listOpen !== tag) {
                                bjccovmvpno3ch.instrumentBranch(16, 7, true);
                                bjccovmvpno3ch.instrumentRegion(16, 14);
                                closeList();
                                html.push(`<${tag}>`);
                                listOpen = tag;
                            }
                            else {
                                bjccovmvpno3ch.instrumentBranch(16, 7, false);
                            }
                            let body = t.substring(list[0].length);
                            const task = TASK.exec(body);
                            if (task !== null) {
                                bjccovmvpno3ch.instrumentBranch(16, 8, true);
                                bjccovmvpno3ch.instrumentRegion(16, 15);
                                const checked = task[1] === ' ' ? (bjccovmvpno3ch.instrumentBranch(16, 9, true), '') : (bjccovmvpno3ch.instrumentBranch(16, 9, false), ' checked');
                                body = `<input type="checkbox" disabled${checked}> ${inlineHtml(body.substring(task[0].length))}`;
                                html.push(`<li class="task">${body}</li>`);
                            }
                            else {
                                bjccovmvpno3ch.instrumentBranch(16, 8, false);
                                bjccovmvpno3ch.instrumentRegion(16, 16);
                                html.push(`<li>${inlineHtml(body)}</li>`);
                            }
                        }
                        else {
                            bjccovmvpno3ch.instrumentBranch(16, 5, false);
                            bjccovmvpno3ch.instrumentRegion(16, 13);
                            closeList();
                            para.push(inlineHtml(t));
                        }
                    }
                }
            }
        }
        bjccovmvpno3ch.instrumentRegion(16, 20);
        i++;
    }
    bjccovmvpno3ch.instrumentRegion(16, 17);
    flush();
    closeList();
    return html.join('\n');
}
function unquote(v: string): string {
    bjccovmvpno3ch.instrumentFunction(19);
    const t = v.trim();
    if (t.length >= 2 && ((t.startsWith('"') && t.endsWith('"')) || (t.startsWith('\'') && t.endsWith('\'')))) {
        bjccovmvpno3ch.instrumentBranch(19, 0, true);
        bjccovmvpno3ch.instrumentRegion(19, 1);
        return t.substring(1, t.length - 1);
    }
    else {
        bjccovmvpno3ch.instrumentBranch(19, 0, false);
    }
    bjccovmvpno3ch.instrumentRegion(19, 2);
    return t;
}
/** Front matter as key and value; lists come back joined as JSON, like the core does. */
export function stubNoteProperties(text: string): NoteProperty[] {
    bjccovmvpno3ch.instrumentFunction(20);
    const lines = splitLines(text);
    const end = frontMatterEnd(lines);
    const props: NoteProperty[] = [];
    let i = 1;
    while (i < end) {
        bjccovmvpno3ch.instrumentRegion(20, 1);
        const t = lines[i].text;
        const colon = t.indexOf(':');
        if (colon <= 0 || /^\s/.test(t)) {
            bjccovmvpno3ch.instrumentBranch(20, 0, true);
            bjccovmvpno3ch.instrumentRegion(20, 2);
            i++;
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(20, 0, false);
        }
        const key = t.substring(0, colon).trim();
        const raw = t.substring(colon + 1).trim();
        if (raw.startsWith('[') && raw.endsWith(']')) {
            bjccovmvpno3ch.instrumentBranch(20, 1, true);
            bjccovmvpno3ch.instrumentRegion(20, 3);
            const items = raw.substring(1, raw.length - 1).split(',')
                .map((s: string) => { bjccovmvpno3ch.instrumentFunction(21); return unquote(s); })
                .filter((s: string) => { bjccovmvpno3ch.instrumentFunction(22); return s.length > 0; });
            props.push({ key: key, value: JSON.stringify(items) });
            i++;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(20, 1, false);
            bjccovmvpno3ch.instrumentRegion(20, 4);
            if (raw.length === 0) {
                bjccovmvpno3ch.instrumentBranch(20, 2, true);
                bjccovmvpno3ch.instrumentRegion(20, 5);
                const items: string[] = [];
                i++;
                while (i < end && /^\s*-\s+/.test(lines[i].text)) {
                    bjccovmvpno3ch.instrumentRegion(20, 7);
                    items.push(unquote(lines[i].text.replace(/^\s*-\s+/, '')));
                    i++;
                }
                bjccovmvpno3ch.instrumentRegion(20, 9);
                props.push({ key: key, value: items.length > 0 ? (bjccovmvpno3ch.instrumentBranch(20, 3, true), JSON.stringify(items)) : (bjccovmvpno3ch.instrumentBranch(20, 3, false), '') });
            }
            else {
                bjccovmvpno3ch.instrumentBranch(20, 2, false);
                bjccovmvpno3ch.instrumentRegion(20, 6);
                props.push({ key: key, value: unquote(raw) });
                i++;
            }
        }
    }
    bjccovmvpno3ch.instrumentRegion(20, 8);
    return props;
}
/** Tags in the text and in the `tags` property, without '#', lowercase, no duplicates. */
export function stubTagsOf(text: string): string[] {
    bjccovmvpno3ch.instrumentFunction(23);
    const found: string[] = [];
    const spans = stubMarkdownSpans(text);
    for (const s of spans) {
        bjccovmvpno3ch.instrumentRegion(23, 1);
        if (s.kind === 'tag') {
            bjccovmvpno3ch.instrumentBranch(23, 0, true);
            bjccovmvpno3ch.instrumentRegion(23, 2);
            found.push(text.substring(s.start + 1, s.end).toLowerCase());
        }
        else {
            bjccovmvpno3ch.instrumentBranch(23, 0, false);
        }
    }
    for (const p of stubNoteProperties(text)) {
        bjccovmvpno3ch.instrumentRegion(23, 3);
        if (p.key !== 'tags' && p.key !== 'tag') {
            bjccovmvpno3ch.instrumentBranch(23, 1, true);
            bjccovmvpno3ch.instrumentRegion(23, 4);
            continue;
        }
        else {
            bjccovmvpno3ch.instrumentBranch(23, 1, false);
        }
        if (p.value.startsWith('[')) {
            bjccovmvpno3ch.instrumentBranch(23, 2, true);
            bjccovmvpno3ch.instrumentRegion(23, 5);
            const list = JSON.parse(p.value) as string[];
            list.forEach((t: string) => { bjccovmvpno3ch.instrumentFunction(24); return found.push(t.replace(/^#/, '').toLowerCase()); });
        }
        else {
            bjccovmvpno3ch.instrumentBranch(23, 2, false);
            bjccovmvpno3ch.instrumentRegion(23, 6);
            p.value.split(/[\s,]+/).filter((t: string) => { bjccovmvpno3ch.instrumentFunction(25); return t.length > 0; })
                .forEach((t: string) => { bjccovmvpno3ch.instrumentFunction(26); return found.push(t.replace(/^#/, '').toLowerCase()); });
        }
    }
    bjccovmvpno3ch.instrumentRegion(23, 7);
    return found.filter((t: string, i: number) => { bjccovmvpno3ch.instrumentFunction(27); return found.indexOf(t) === i; });
}
