import type common from "@ohos:app.ability.common";
import fs from "@ohos:file.fs";
import hilog from "@ohos:hilog";
import inkstead from "@normalized:Y&&&libinkstead_ohos.so&";
import type { IndexStatus, InkLibrary, InkPoint, ItemKind, JoinPending, MdSpan, NoteProperty, StrokeStyle } from "@normalized:Y&&&libinkstead_ohos.so&";
import { DeviceSettings } from "@normalized:N&&&entry/src/main/ets/common/DeviceSettings&";
import { StubJoinPending, StubLibrary, stubOutline } from "@normalized:N&&&entry/src/main/ets/core/StubCore&";
import { stubMarkdownHtml, stubMarkdownSpans, stubNoteProperties } from "@normalized:N&&&entry/src/main/ets/core/StubMarkdown&";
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
let bjccovmvpno3at = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/core/CoreBridge.ets", hash: "eb4ddcb20bc8a6ff217c4d54101d8c4b99c13eb38f649512629d6f7d0bd9ad9a", lineCnt: 396, count: 0, projectPath: "", functions: { 0: { name: "isNativeCore", count: 0, regions: { 0: { startLoc: { line: 37, col: 1 }, endLoc: { line: 39, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 38, col: 3 }, endLoc: { line: 39, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "coreVersion", count: 0, regions: { 0: { startLoc: { line: 41, col: 1 }, endLoc: { line: 50, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 42, col: 7 }, endLoc: { line: 46, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 46, col: 5 }, endLoc: { line: 48, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 43, col: 25 }, endLoc: { line: 45, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 49, col: 3 }, endLoc: { line: 50, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 43, col: 9 }, endLoc: { line: 43, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 1 }, 2: { name: "hasNativeInk", count: 0, regions: { 0: { startLoc: { line: 53, col: 1 }, endLoc: { line: 56, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 54, col: 3 }, endLoc: { line: 56, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "hasNativeLibrary", count: 0, regions: { 0: { startLoc: { line: 59, col: 1 }, endLoc: { line: 62, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 60, col: 3 }, endLoc: { line: 62, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 }, 4: { name: "hasNativeSync", count: 0, regions: { 0: { startLoc: { line: 72, col: 1 }, endLoc: { line: 75, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 73, col: 3 }, endLoc: { line: 75, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 4 }, 5: { name: "librarySyncs", count: 0, regions: { 0: { startLoc: { line: 78, col: 1 }, endLoc: { line: 80, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 79, col: 3 }, endLoc: { line: 80, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 5 }, 6: { name: "LibraryDirs.constructor", count: 0, regions: { 0: { startLoc: { line: 88, col: 3 }, endLoc: { line: 92, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 89, col: 5 }, endLoc: { line: 92, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "libraryDirs", count: 0, regions: { 0: { startLoc: { line: 100, col: 1 }, endLoc: { line: 106, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 101, col: 3 }, endLoc: { line: 106, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 102, col: 16 }, endLoc: { line: 102, col: 74 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 104, col: 17 }, endLoc: { line: 104, col: 102 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 7 }, 8: { name: "newLibraryDir", count: 0, regions: { 0: { startLoc: { line: 109, col: 1 }, endLoc: { line: 111, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 110, col: 3 }, endLoc: { line: 111, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 8 }, 9: { name: "ensureDir", count: 0, regions: { 0: { startLoc: { line: 113, col: 1 }, endLoc: { line: 117, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 114, col: 29 }, endLoc: { line: 116, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 114, col: 7 }, endLoc: { line: 114, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 9 }, 10: { name: "deviceIdForOpen", count: 0, regions: { 0: { startLoc: { line: 120, col: 1 }, endLoc: { line: 135, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 122, col: 25 }, endLoc: { line: 124, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 125, col: 7 }, endLoc: { line: 131, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 131, col: 5 }, endLoc: { line: 133, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 126, col: 53 }, endLoc: { line: 130, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 134, col: 3 }, endLoc: { line: 135, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 122, col: 7 }, endLoc: { line: 122, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 126, col: 9 }, endLoc: { line: 126, col: 51 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 10 }, 11: { name: "prepare", count: 0, regions: { 0: { startLoc: { line: 138, col: 1 }, endLoc: { line: 150, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 139, col: 7 }, endLoc: { line: 142, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 142, col: 5 }, endLoc: { line: 144, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 145, col: 7 }, endLoc: { line: 147, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 147, col: 5 }, endLoc: { line: 149, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "openInkLibrary", count: 0, regions: { 0: { startLoc: { line: 160, col: 1 }, endLoc: { line: 185, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 161, col: 30 }, endLoc: { line: 163, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 164, col: 27 }, endLoc: { line: 182, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 165, col: 9 }, endLoc: { line: 179, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 179, col: 7 }, endLoc: { line: 181, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 168, col: 32 }, endLoc: { line: 171, col: 8 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 171, col: 14 }, endLoc: { line: 173, col: 8 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 183, col: 3 }, endLoc: { line: 185, col: 2 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 174, col: 7 }, endLoc: { line: 179, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 161, col: 7 }, endLoc: { line: 161, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 164, col: 7 }, endLoc: { line: 164, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 167, col: 24 }, endLoc: { line: 167, col: 64 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 168, col: 11 }, endLoc: { line: 168, col: 30 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 12 }, 13: { name: "appLibrary", count: 0, regions: { 0: { startLoc: { line: 188, col: 1 }, endLoc: { line: 190, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 189, col: 3 }, endLoc: { line: 190, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 13 }, 14: { name: "isLibraryOpen", count: 0, regions: { 0: { startLoc: { line: 193, col: 1 }, endLoc: { line: 195, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 194, col: 3 }, endLoc: { line: 195, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 14 }, 15: { name: "adopt", count: 0, regions: { 0: { startLoc: { line: 201, col: 1 }, endLoc: { line: 225, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 203, col: 47 }, endLoc: { line: 210, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 204, col: 9 }, endLoc: { line: 207, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 207, col: 7 }, endLoc: { line: 209, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 214, col: 15 }, endLoc: { line: 223, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 217, col: 9 }, endLoc: { line: 219, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 219, col: 7 }, endLoc: { line: 221, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 224, col: 3 }, endLoc: { line: 225, col: 2 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 222, col: 5 }, endLoc: { line: 223, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 203, col: 7 }, endLoc: { line: 203, col: 45 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 213, col: 14 }, endLoc: { line: 213, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 214, col: 7 }, endLoc: { line: 214, col: 13 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 15 }, 16: { name: "PendingJoin.constructor", count: 0, regions: { 0: { startLoc: { line: 236, col: 3 }, endLoc: { line: 240, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 237, col: 5 }, endLoc: { line: 240, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 16 }, 17: { name: "PendingJoin.confirmCode", count: 0, regions: { 0: { startLoc: { line: 243, col: 3 }, endLoc: { line: 245, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 244, col: 5 }, endLoc: { line: 245, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 17 }, 18: { name: "PendingJoin.finish", count: 0, regions: { 0: { startLoc: { line: 247, col: 3 }, endLoc: { line: 250, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 248, col: 5 }, endLoc: { line: 250, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 18 }, 19: { name: "PendingJoin.cancel", count: 0, regions: { 0: { startLoc: { line: 253, col: 3 }, endLoc: { line: 255, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 254, col: 5 }, endLoc: { line: 255, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 19 }, 20: { name: "startInkJoin", count: 0, regions: { 0: { startLoc: { line: 263, col: 1 }, endLoc: { line: 276, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 265, col: 24 }, endLoc: { line: 273, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 274, col: 3 }, endLoc: { line: 276, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 265, col: 7 }, endLoc: { line: 265, col: 22 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 270, col: 35 }, endLoc: { line: 270, col: 88 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 274, col: 18 }, endLoc: { line: 274, col: 93 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 20 }, 21: { name: "recoverInkLibrary", count: 0, regions: { 0: { startLoc: { line: 279, col: 1 }, endLoc: { line: 293, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 281, col: 24 }, endLoc: { line: 289, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 290, col: 3 }, endLoc: { line: 293, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 281, col: 7 }, endLoc: { line: 281, col: 22 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 21 }, 22: { name: "isNativeLibrary", count: 0, regions: { 0: { startLoc: { line: 296, col: 1 }, endLoc: { line: 298, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 297, col: 3 }, endLoc: { line: 298, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 22 }, 23: { name: "libraryRootPath", count: 0, regions: { 0: { startLoc: { line: 301, col: 1 }, endLoc: { line: 303, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 302, col: 3 }, endLoc: { line: 303, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 23 }, 24: { name: "refreshIndex", count: 0, regions: { 0: { startLoc: { line: 306, col: 1 }, endLoc: { line: 313, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 307, col: 7 }, endLoc: { line: 309, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 309, col: 5 }, endLoc: { line: 312, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 24 }, 25: { name: "normalizeKind", count: 0, regions: { 0: { startLoc: { line: 316, col: 1 }, endLoc: { line: 318, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 317, col: 3 }, endLoc: { line: 318, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 25 }, 26: { name: "itemKindOf", count: 0, regions: { 0: { startLoc: { line: 321, col: 1 }, endLoc: { line: 327, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 323, col: 59 }, endLoc: { line: 325, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 326, col: 3 }, endLoc: { line: 327, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 323, col: 7 }, endLoc: { line: 323, col: 57 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 26 }, 27: { name: "markdownSpans", count: 0, regions: { 0: { startLoc: { line: 330, col: 1 }, endLoc: { line: 341, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 331, col: 22 }, endLoc: { line: 339, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 332, col: 9 }, endLoc: { line: 336, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 336, col: 7 }, endLoc: { line: 338, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 340, col: 3 }, endLoc: { line: 341, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 331, col: 7 }, endLoc: { line: 331, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 27 }, 28: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 333, col: 47 }, endLoc: { line: 335, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 334, col: 9 }, endLoc: { line: 335, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 28 }, 29: { name: "markdownHtml", count: 0, regions: { 0: { startLoc: { line: 344, col: 1 }, endLoc: { line: 353, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 345, col: 22 }, endLoc: { line: 351, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 346, col: 9 }, endLoc: { line: 348, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 348, col: 7 }, endLoc: { line: 350, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 352, col: 3 }, endLoc: { line: 353, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 345, col: 7 }, endLoc: { line: 345, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 29 }, 30: { name: "noteProperties", count: 0, regions: { 0: { startLoc: { line: 355, col: 1 }, endLoc: { line: 364, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 356, col: 22 }, endLoc: { line: 362, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 357, col: 9 }, endLoc: { line: 359, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 359, col: 7 }, endLoc: { line: 361, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 363, col: 3 }, endLoc: { line: 364, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 356, col: 7 }, endLoc: { line: 356, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 30 }, 31: { name: "errorText", count: 0, regions: { 0: { startLoc: { line: 367, col: 1 }, endLoc: { line: 372, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 368, col: 27 }, endLoc: { line: 370, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 371, col: 3 }, endLoc: { line: 372, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 368, col: 7 }, endLoc: { line: 368, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 31 }, 32: { name: "strokeOutline", count: 0, regions: { 0: { startLoc: { line: 375, col: 1 }, endLoc: { line: 384, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 376, col: 23 }, endLoc: { line: 382, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 377, col: 9 }, endLoc: { line: 379, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 379, col: 7 }, endLoc: { line: 381, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 383, col: 3 }, endLoc: { line: 384, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 376, col: 7 }, endLoc: { line: 376, col: 21 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 32 }, 33: { name: "builtinTemplates", count: 0, regions: { 0: { startLoc: { line: 386, col: 1 }, endLoc: { line: 395, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 387, col: 74 }, endLoc: { line: 393, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 388, col: 9 }, endLoc: { line: 390, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 390, col: 7 }, endLoc: { line: 392, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 394, col: 3 }, endLoc: { line: 395, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 387, col: 7 }, endLoc: { line: 387, col: 72 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 33 } }, exeLine: { 0: 3, 1: 4, 2: 5, 3: 6, 4: 7, 5: 8, 6: 9, 7: 10, 8: 11, 9: 12, 10: 13, 11: 14, 12: 15, 13: 16, 14: 17, 15: 18, 16: 21, 17: 22, 18: 23, 19: 27, 20: 30, 21: 37, 22: 38, 23: 41, 24: 42, 25: 43, 26: 44, 27: 46, 28: 47, 29: 49, 30: 53, 31: 54, 32: 55, 33: 59, 34: 60, 35: 61, 36: 65, 37: 67, 38: 68, 39: 69, 40: 72, 41: 73, 42: 74, 43: 78, 44: 79, 45: 83, 46: 84, 47: 85, 48: 86, 49: 88, 50: 89, 51: 90, 52: 91, 53: 100, 54: 101, 55: 102, 56: 103, 57: 104, 58: 105, 59: 109, 60: 110, 61: 113, 62: 114, 63: 115, 64: 120, 65: 121, 66: 122, 67: 123, 68: 125, 69: 126, 70: 127, 71: 128, 72: 129, 73: 131, 74: 132, 75: 134, 76: 138, 77: 139, 78: 140, 79: 141, 80: 142, 81: 143, 82: 145, 83: 146, 84: 147, 85: 148, 86: 160, 87: 161, 88: 162, 89: 164, 90: 165, 91: 166, 92: 167, 93: 168, 94: 169, 95: 170, 96: 171, 97: 172, 98: 174, 99: 175, 100: 176, 101: 177, 102: 178, 103: 179, 104: 180, 105: 183, 106: 184, 107: 188, 108: 189, 109: 193, 110: 194, 111: 201, 112: 202, 113: 203, 114: 204, 115: 205, 116: 206, 117: 207, 118: 208, 119: 211, 120: 212, 121: 213, 122: 214, 123: 215, 124: 217, 125: 218, 126: 219, 127: 220, 128: 222, 129: 224, 130: 231, 131: 232, 132: 233, 133: 234, 134: 236, 135: 237, 136: 238, 137: 239, 138: 243, 139: 244, 140: 247, 141: 248, 142: 249, 143: 253, 144: 254, 145: 263, 146: 264, 147: 265, 148: 266, 149: 267, 150: 268, 151: 269, 152: 270, 153: 271, 154: 272, 155: 274, 156: 275, 157: 279, 158: 280, 159: 281, 160: 282, 161: 283, 162: 284, 163: 285, 164: 286, 165: 287, 166: 288, 167: 290, 168: 291, 169: 292, 170: 296, 171: 297, 172: 301, 173: 302, 174: 306, 175: 307, 176: 308, 177: 309, 178: 310, 179: 311, 180: 316, 181: 317, 182: 321, 183: 322, 184: 323, 185: 324, 186: 326, 187: 330, 188: 331, 189: 332, 190: 333, 191: 334, 192: 336, 193: 337, 194: 340, 195: 344, 196: 345, 197: 346, 198: 347, 199: 348, 200: 349, 201: 352, 202: 355, 203: 356, 204: 357, 205: 358, 206: 359, 207: 360, 208: 363, 209: 367, 210: 368, 211: 369, 212: 371, 213: 375, 214: 376, 215: 377, 216: 378, 217: 379, 218: 380, 219: 383, 220: 386, 221: 387, 222: 388, 223: 389, 224: 390, 225: 391, 226: 394 } });
/** The core version, and whether it came from the native library. */
export interface CoreVersion {
    value: string;
    isNative: boolean;
}
/** Shown when the native core is not available. */
export const STUB_VERSION: string = '0.0.0';
/** Templates the stub offers; the core reports its own list. */
const STUB_TEMPLATES: string[] = ['blank', 'lined', 'dotted', 'grid'];
/**
 * The one place the app talks to the Rust core (core/crates/inkstead-ohos, loaded from
 * entry/libs/<abi>/libinkstead_ohos.so). When the library is not packaged the import resolves
 * to undefined, and the bridge falls back to the in-memory stub in StubCore.ets instead of failing.
 */
export function isNativeCore(): boolean {
    bjccovmvpno3at.instrumentFunction(0);
    bjccovmvpno3at.instrumentRegion(0, 1);
    return inkstead !== undefined && typeof inkstead.coreVersion === 'function';
}
export function coreVersion(): CoreVersion {
    bjccovmvpno3at.instrumentFunction(1);
    try {
        bjccovmvpno3at.instrumentRegion(1, 1);
        if (isNativeCore()) {
            bjccovmvpno3at.instrumentBranch(1, 0, true);
            bjccovmvpno3at.instrumentRegion(1, 3);
            return { value: inkstead.coreVersion(), isNative: true };
        }
        else {
            bjccovmvpno3at.instrumentBranch(1, 0, false);
        }
    }
    catch (e) {
        bjccovmvpno3at.instrumentRegion(1, 2);
        hilog.warn(0x0000, 'Inkstead', 'core: coreVersion failed: %{public}s', JSON.stringify(e));
    }
    bjccovmvpno3at.instrumentRegion(1, 4);
    return { value: STUB_VERSION, isNative: false };
}
/** True when the packaged library has the M1 notebook API, not only the M0 functions. */
export function hasNativeInk(): boolean {
    bjccovmvpno3at.instrumentFunction(2);
    bjccovmvpno3at.instrumentRegion(2, 1);
    return isNativeCore() && typeof inkstead.openLibrary === 'function' &&
        typeof inkstead.strokeOutline === 'function';
}
/** True when the packaged library has the M2 library, Markdown and search API. */
export function hasNativeLibrary(): boolean {
    bjccovmvpno3at.instrumentFunction(3);
    bjccovmvpno3at.instrumentRegion(3, 1);
    return hasNativeInk() && typeof inkstead.markdownSpans === 'function' &&
        typeof inkstead.markdownHtml === 'function';
}
/** Days an item stays in the trash (ORG-05). */
export const TRASH_RETENTION_DAYS: number = 30;
let library: InkLibrary | undefined = undefined;
let nativeLibrary: boolean = false;
let rootPath: string = '';
/** True when the packaged library has the M2b sync API (open with keys, join, recover). */
export function hasNativeSync(): boolean {
    bjccovmvpno3at.instrumentFunction(4);
    bjccovmvpno3at.instrumentRegion(4, 1);
    return hasNativeLibrary() && typeof inkstead.openLibraryWith === 'function' &&
        typeof inkstead.startJoin === 'function' && typeof inkstead.recoverLibrary === 'function';
}
/** Whether this library object has the sync methods (the stub always has them). */
export function librarySyncs(lib: InkLibrary): boolean {
    bjccovmvpno3at.instrumentFunction(5);
    bjccovmvpno3at.instrumentRegion(5, 1);
    return typeof lib.syncStatus === 'function' && typeof lib.setObserver === 'function';
}
/** Where the app keeps the library, its index and the device keys. */
export class LibraryDirs {
    library: string;
    index: string;
    keys: string;
    constructor(library: string, index: string, keys: string) {
        bjccovmvpno3at.instrumentFunction(6);
        bjccovmvpno3at.instrumentRegion(6, 1);
        this.library = library;
        this.index = index;
        this.keys = keys;
    }
}
/**
 * The folders for the app's library: filesDir/library by default, or the folder a joined or
 * recovered library went to (DeviceSettings.libraryPath). Each library gets its own index
 * folder. Device keys live in filesDir/keys, which is app-private and outside every library.
 */
export function libraryDirs(context: common.Context): LibraryDirs {
    bjccovmvpno3at.instrumentFunction(7);
    bjccovmvpno3at.instrumentRegion(7, 1);
    const chosen = DeviceSettings.libraryPath();
    const path = chosen.length > 0 ? (bjccovmvpno3at.instrumentBranch(7, 0, true), chosen) : (bjccovmvpno3at.instrumentBranch(7, 0, false), `${context.filesDir}/library`);
    const leaf = path.substring(path.lastIndexOf('/') + 1);
    const index = chosen.length > 0 ? (bjccovmvpno3at.instrumentBranch(7, 1, true), `${context.filesDir}/index-${leaf}`) : (bjccovmvpno3at.instrumentBranch(7, 1, false), `${context.filesDir}/index`);
    return new LibraryDirs(path, index, `${context.filesDir}/keys`);
}
/** A new, empty folder for a library that comes in from another device. */
export function newLibraryDir(context: common.Context): string {
    bjccovmvpno3at.instrumentFunction(8);
    bjccovmvpno3at.instrumentRegion(8, 1);
    return `${context.filesDir}/libraries/${Date.now().toString(36)}`;
}
function ensureDir(path: string): void {
    bjccovmvpno3at.instrumentFunction(9);
    if (!fs.accessSync(path)) {
        bjccovmvpno3at.instrumentBranch(9, 0, true);
        bjccovmvpno3at.instrumentRegion(9, 1);
        fs.mkdirSync(path, true);
    }
    else {
        bjccovmvpno3at.instrumentBranch(9, 0, false);
    }
}
/** The device id for the core, created once per install. '' when the core cannot make one. */
function deviceIdForOpen(): string {
    bjccovmvpno3at.instrumentFunction(10);
    const known = DeviceSettings.deviceId();
    if (known.length > 0) {
        bjccovmvpno3at.instrumentBranch(10, 0, true);
        bjccovmvpno3at.instrumentRegion(10, 1);
        return known;
    }
    else {
        bjccovmvpno3at.instrumentBranch(10, 0, false);
    }
    try {
        bjccovmvpno3at.instrumentRegion(10, 2);
        if (typeof inkstead.newDeviceId === 'function') {
            bjccovmvpno3at.instrumentBranch(10, 1, true);
            bjccovmvpno3at.instrumentRegion(10, 4);
            const id = inkstead.newDeviceId();
            DeviceSettings.setDeviceId(id);
            return id;
        }
        else {
            bjccovmvpno3at.instrumentBranch(10, 1, false);
        }
    }
    catch (e) {
        bjccovmvpno3at.instrumentRegion(10, 3);
        hilog.warn(0x0000, 'Inkstead', 'core: newDeviceId failed: %{public}s', JSON.stringify(e));
    }
    bjccovmvpno3at.instrumentRegion(10, 5);
    return '';
}
/** Attaches the search index and purges old trash; failures are logged, never thrown. */
function prepare(lib: InkLibrary, indexDir: string): void {
    bjccovmvpno3at.instrumentFunction(11);
    try {
        bjccovmvpno3at.instrumentRegion(11, 1);
        ensureDir(indexDir);
        lib.attachIndex(indexDir);
    }
    catch (e) {
        bjccovmvpno3at.instrumentRegion(11, 2);
        hilog.error(0x0000, 'Inkstead', 'core: attachIndex failed: %{public}s', JSON.stringify(e));
    }
    try {
        bjccovmvpno3at.instrumentRegion(11, 3);
        lib.purgeTrash(TRASH_RETENTION_DAYS);
    }
    catch (e) {
        bjccovmvpno3at.instrumentRegion(11, 4);
        hilog.warn(0x0000, 'Inkstead', 'core: purgeTrash failed: %{public}s', JSON.stringify(e));
    }
}
/**
 * The library for this app, opened once. The native core keeps it in `dirs.library` (created
 * when missing), its search index in `dirs.index` (app-private, never inside the library) and,
 * with the M2b API, the device keys in `dirs.keys`. The stub keeps everything in memory and
 * starts with a few sample notes. If the native library fails to open, the stub is used so the
 * app stays usable, and the failure is logged. A native build without the M2 API also gets the
 * stub.
 */
export function openInkLibrary(dirs: LibraryDirs): InkLibrary {
    bjccovmvpno3at.instrumentFunction(12);
    if (library !== undefined) {
        bjccovmvpno3at.instrumentBranch(12, 0, true);
        bjccovmvpno3at.instrumentRegion(12, 1);
        return library;
    }
    else {
        bjccovmvpno3at.instrumentBranch(12, 0, false);
    }
    if (hasNativeLibrary()) {
        bjccovmvpno3at.instrumentBranch(12, 1, true);
        bjccovmvpno3at.instrumentRegion(12, 2);
        try {
            bjccovmvpno3at.instrumentRegion(12, 3);
            let lib: InkLibrary;
            const deviceId = hasNativeSync() ? (bjccovmvpno3at.instrumentBranch(12, 2, true), deviceIdForOpen()) : (bjccovmvpno3at.instrumentBranch(12, 2, false), '');
            if (deviceId.length > 0) {
                bjccovmvpno3at.instrumentBranch(12, 3, true);
                bjccovmvpno3at.instrumentRegion(12, 5);
                ensureDir(dirs.keys);
                lib = inkstead.openLibraryWith(dirs.library, dirs.keys, deviceId);
            }
            else {
                bjccovmvpno3at.instrumentBranch(12, 3, false);
                bjccovmvpno3at.instrumentRegion(12, 6);
                lib = inkstead.openLibrary(dirs.library);
            }
            bjccovmvpno3at.instrumentRegion(12, 8);
            library = lib;
            nativeLibrary = true;
            rootPath = dirs.library;
            prepare(lib, dirs.index);
            return lib;
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(12, 4);
            hilog.error(0x0000, 'Inkstead', 'core: openLibrary failed: %{public}s', JSON.stringify(e));
        }
    }
    else {
        bjccovmvpno3at.instrumentBranch(12, 1, false);
    }
    bjccovmvpno3at.instrumentRegion(12, 7);
    library = StubLibrary.withSamples();
    return library;
}
/** The library in the app's files folder (see libraryDirs). */
export function appLibrary(context: common.Context): InkLibrary {
    bjccovmvpno3at.instrumentFunction(13);
    bjccovmvpno3at.instrumentRegion(13, 1);
    return openInkLibrary(libraryDirs(context));
}
/** True once the app's library has been opened. */
export function isLibraryOpen(): boolean {
    bjccovmvpno3at.instrumentFunction(14);
    bjccovmvpno3at.instrumentRegion(14, 1);
    return library !== undefined;
}
/**
 * Makes a library that came from a join or recoverLibrary the app's library. The old
 * library's folder stays on disk untouched.
 */
function adopt(context: common.Context, lib: InkLibrary, path: string, native: boolean): InkLibrary {
    bjccovmvpno3at.instrumentFunction(15);
    const old = library;
    if (old !== undefined && librarySyncs(old)) {
        bjccovmvpno3at.instrumentBranch(15, 0, true);
        bjccovmvpno3at.instrumentRegion(15, 1);
        try {
            bjccovmvpno3at.instrumentRegion(15, 2);
            old.setObserver(null);
            old.pause();
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(15, 3);
            hilog.warn(0x0000, 'Inkstead', 'core: closing the old library failed: %{public}s', JSON.stringify(e));
        }
    }
    else {
        bjccovmvpno3at.instrumentBranch(15, 0, false);
    }
    library = lib;
    nativeLibrary = native;
    rootPath = native ? (bjccovmvpno3at.instrumentBranch(15, 1, true), path) : (bjccovmvpno3at.instrumentBranch(15, 1, false), '');
    if (native) {
        bjccovmvpno3at.instrumentBranch(15, 2, true);
        bjccovmvpno3at.instrumentRegion(15, 4);
        DeviceSettings.setLibraryPath(path);
        // The next start opens this library with openLibraryWith, under the id the core gave it.
        try {
            bjccovmvpno3at.instrumentRegion(15, 5);
            DeviceSettings.setDeviceId(lib.deviceId());
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(15, 6);
            hilog.warn(0x0000, 'Inkstead', 'core: deviceId failed: %{public}s', JSON.stringify(e));
        }
        bjccovmvpno3at.instrumentRegion(15, 8);
        prepare(lib, libraryDirs(context).index);
    }
    else {
        bjccovmvpno3at.instrumentBranch(15, 2, false);
    }
    bjccovmvpno3at.instrumentRegion(15, 7);
    return lib;
}
/**
 * A join that waits for the person on the other device (SYN-06 step 7): show confirmCode(), then
 * finish() makes the joined library the app's library once the other device added this one.
 */
export class PendingJoin {
    private pending: JoinPending;
    private dir: string;
    private native: boolean;
    constructor(pending: JoinPending, dir: string, native: boolean) {
        bjccovmvpno3at.instrumentFunction(16);
        bjccovmvpno3at.instrumentRegion(16, 1);
        this.pending = pending;
        this.dir = dir;
        this.native = native;
    }
    /** Six digits, the same as on the other device. */
    confirmCode(): string {
        bjccovmvpno3at.instrumentFunction(17);
        bjccovmvpno3at.instrumentRegion(17, 1);
        return this.pending.confirmCode();
    }
    async finish(context: common.Context): Promise<InkLibrary> {
        bjccovmvpno3at.instrumentFunction(18);
        bjccovmvpno3at.instrumentRegion(18, 1);
        const lib: InkLibrary = await this.pending.finish();
        return adopt(context, lib, this.dir, this.native);
    }
    /** finish() then rejects. */
    cancel(): void {
        bjccovmvpno3at.instrumentFunction(19);
        bjccovmvpno3at.instrumentRegion(19, 1);
        this.pending.cancel();
    }
}
/**
 * Starts joining a library from another device with a QR payload or a typed code (SYN-06).
 * Resolves once this device's keys are sent; the other device then has to add it. The stub
 * waits a moment and then brings a sample library with sync on.
 */
export async function startInkJoin(context: common.Context, offer: string, serverUrl: string, deviceName: string, platform: string): Promise<PendingJoin> {
    bjccovmvpno3at.instrumentFunction(20);
    if (hasNativeSync()) {
        bjccovmvpno3at.instrumentBranch(20, 0, true);
        bjccovmvpno3at.instrumentRegion(20, 1);
        const dir = newLibraryDir(context);
        ensureDir(dir);
        const keys = libraryDirs(context).keys;
        ensureDir(keys);
        const server: string | null = serverUrl.trim().length > 0 ? (bjccovmvpno3at.instrumentBranch(20, 1, true), serverUrl.trim()) : (bjccovmvpno3at.instrumentBranch(20, 1, false), null);
        const pending: JoinPending = await inkstead.startJoin(offer.trim(), server, dir, keys, deviceName, platform);
        return new PendingJoin(pending, dir, true);
    }
    else {
        bjccovmvpno3at.instrumentBranch(20, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(20, 2);
    const server = serverUrl.trim().length > 0 ? (bjccovmvpno3at.instrumentBranch(20, 2, true), serverUrl.trim()) : (bjccovmvpno3at.instrumentBranch(20, 2, false), 'https://sync.example.com');
    return new PendingJoin(new StubJoinPending(server, deviceName, platform), '', false);
}
/** Restores a library from the recovery code (SYN-08). */
export async function recoverInkLibrary(context: common.Context, recoveryCode: string, serverUrl: string, deviceName: string, platform: string): Promise<InkLibrary> {
    bjccovmvpno3at.instrumentFunction(21);
    if (hasNativeSync()) {
        bjccovmvpno3at.instrumentBranch(21, 0, true);
        bjccovmvpno3at.instrumentRegion(21, 1);
        const dir = newLibraryDir(context);
        ensureDir(dir);
        const keys = libraryDirs(context).keys;
        ensureDir(keys);
        const lib: InkLibrary = await inkstead.recoverLibrary(recoveryCode.trim(), serverUrl.trim(), dir, keys, deviceName, platform);
        return adopt(context, lib, dir, true);
    }
    else {
        bjccovmvpno3at.instrumentBranch(21, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(21, 2);
    const stub = StubLibrary.withSamples();
    stub.enableSync(serverUrl.trim(), deviceName, platform);
    return adopt(context, stub, '', false);
}
/** Whether the library is the native one (files on disk) or the in-memory stub. */
export function isNativeLibrary(): boolean {
    bjccovmvpno3at.instrumentFunction(22);
    bjccovmvpno3at.instrumentRegion(22, 1);
    return nativeLibrary;
}
/** Folder of the open library on disk, '' for the stub. */
export function libraryRootPath(): string {
    bjccovmvpno3at.instrumentFunction(23);
    bjccovmvpno3at.instrumentRegion(23, 1);
    return rootPath;
}
/** Brings the index up to date (on open and on return to the app). Never throws. */
export function refreshIndex(lib: InkLibrary): IndexStatus {
    bjccovmvpno3at.instrumentFunction(24);
    try {
        bjccovmvpno3at.instrumentRegion(24, 1);
        return lib.reindex();
    }
    catch (e) {
        bjccovmvpno3at.instrumentRegion(24, 2);
        hilog.warn(0x0000, 'Inkstead', 'core: reindex failed: %{public}s', JSON.stringify(e));
        return { indexed: 0, total: 0, ready: false };
    }
}
/** 'InlineCode', 'inline_code' and 'inlinecode' all become 'inlinecode'. */
export function normalizeKind(kind: string): string {
    bjccovmvpno3at.instrumentFunction(25);
    bjccovmvpno3at.instrumentRegion(25, 1);
    return kind.replace(/[_\-\s]/g, '').toLowerCase();
}
/** Item kind as the app compares it, whatever case the native enum uses. */
export function itemKindOf(kind: string): ItemKind {
    bjccovmvpno3at.instrumentFunction(26);
    const k = normalizeKind(kind);
    if (k === 'folder' || k === 'notebook' || k === 'note') {
        bjccovmvpno3at.instrumentBranch(26, 0, true);
        bjccovmvpno3at.instrumentRegion(26, 1);
        return k as ItemKind;
    }
    else {
        bjccovmvpno3at.instrumentBranch(26, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(26, 2);
    return 'file';
}
/** Spans for source and live styling, kinds normalized (see normalizeKind). */
export function markdownSpans(text: string): MdSpan[] {
    bjccovmvpno3at.instrumentFunction(27);
    if (nativeLibrary) {
        bjccovmvpno3at.instrumentBranch(27, 0, true);
        bjccovmvpno3at.instrumentRegion(27, 1);
        try {
            bjccovmvpno3at.instrumentRegion(27, 2);
            return inkstead.markdownSpans(text).map((s: MdSpan): MdSpan => {
                bjccovmvpno3at.instrumentFunction(28);
                bjccovmvpno3at.instrumentRegion(28, 1);
                return { start: s.start, end: s.end, kind: normalizeKind(s.kind), level: s.level };
            });
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(27, 3);
            hilog.warn(0x0000, 'Inkstead', 'core: markdownSpans failed: %{public}s', JSON.stringify(e));
        }
    }
    else {
        bjccovmvpno3at.instrumentBranch(27, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(27, 4);
    return stubMarkdownSpans(text);
}
/** The reading view body for a note. */
export function markdownHtml(text: string, notePath: string): string {
    bjccovmvpno3at.instrumentFunction(29);
    if (nativeLibrary) {
        bjccovmvpno3at.instrumentBranch(29, 0, true);
        bjccovmvpno3at.instrumentRegion(29, 1);
        try {
            bjccovmvpno3at.instrumentRegion(29, 2);
            return inkstead.markdownHtml(text, notePath);
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(29, 3);
            hilog.warn(0x0000, 'Inkstead', 'core: markdownHtml failed: %{public}s', JSON.stringify(e));
        }
    }
    else {
        bjccovmvpno3at.instrumentBranch(29, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(29, 4);
    return stubMarkdownHtml(text);
}
export function noteProperties(text: string): NoteProperty[] {
    bjccovmvpno3at.instrumentFunction(30);
    if (nativeLibrary) {
        bjccovmvpno3at.instrumentBranch(30, 0, true);
        bjccovmvpno3at.instrumentRegion(30, 1);
        try {
            bjccovmvpno3at.instrumentRegion(30, 2);
            return inkstead.noteProperties(text);
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(30, 3);
            hilog.warn(0x0000, 'Inkstead', 'core: noteProperties failed: %{public}s', JSON.stringify(e));
        }
    }
    else {
        bjccovmvpno3at.instrumentBranch(30, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(30, 4);
    return stubNoteProperties(text);
}
/** The message of an error thrown by the core or the stub, for logs and toasts. */
export function errorText(e: Object): string {
    bjccovmvpno3at.instrumentFunction(31);
    if (e instanceof Error) {
        bjccovmvpno3at.instrumentBranch(31, 0, true);
        bjccovmvpno3at.instrumentRegion(31, 1);
        return e.message;
    }
    else {
        bjccovmvpno3at.instrumentBranch(31, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(31, 2);
    return JSON.stringify(e);
}
/** Outline polygon of the stroke so far, for the live (wet) stroke. */
export function strokeOutline(style: StrokeStyle, points: InkPoint[]): number[] {
    bjccovmvpno3at.instrumentFunction(32);
    if (hasNativeInk()) {
        bjccovmvpno3at.instrumentBranch(32, 0, true);
        bjccovmvpno3at.instrumentRegion(32, 1);
        try {
            bjccovmvpno3at.instrumentRegion(32, 2);
            return inkstead.strokeOutline(style, points);
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(32, 3);
            hilog.warn(0x0000, 'Inkstead', 'core: strokeOutline failed: %{public}s', JSON.stringify(e));
        }
    }
    else {
        bjccovmvpno3at.instrumentBranch(32, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(32, 4);
    return stubOutline(style, points);
}
export function builtinTemplates(): string[] {
    bjccovmvpno3at.instrumentFunction(33);
    if (hasNativeInk() && typeof inkstead.builtinTemplates === 'function') {
        bjccovmvpno3at.instrumentBranch(33, 0, true);
        bjccovmvpno3at.instrumentRegion(33, 1);
        try {
            bjccovmvpno3at.instrumentRegion(33, 2);
            return inkstead.builtinTemplates();
        }
        catch (e) {
            bjccovmvpno3at.instrumentRegion(33, 3);
            hilog.warn(0x0000, 'Inkstead', 'core: builtinTemplates failed: %{public}s', JSON.stringify(e));
        }
    }
    else {
        bjccovmvpno3at.instrumentBranch(33, 0, false);
    }
    bjccovmvpno3at.instrumentRegion(33, 4);
    return STUB_TEMPLATES;
}
