import type { IndexStatus, InkNote, ItemKind, LibraryItem, LinkRef, SearchHit, SortOrder, TagCount, TextEdit, TrashEntry } from "@normalized:Y&&&libinkstead_ohos.so&";
import { naturalCompare } from "@normalized:N&&&entry/src/main/ets/common/TextUtil&";
import { stubTagsOf } from "@normalized:N&&&entry/src/main/ets/core/StubMarkdown&";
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
let bjccovmvpno3hz = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/core/StubTree.ets", hash: "cb7b1e22c80b97d8819002f1229312967c19e084586ee281786fb5c78ec3dafc", lineCnt: 801, count: 0, projectPath: "", functions: { 0: { name: "StubNode.constructor", count: 0, regions: { 0: { startLoc: { line: 38, col: 3 }, endLoc: { line: 41, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 39, col: 5 }, endLoc: { line: 41, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "StubTrashed.constructor", count: 0, regions: { 0: { startLoc: { line: 48, col: 3 }, endLoc: { line: 51, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 49, col: 5 }, endLoc: { line: 51, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "StubTextEdit.constructor", count: 0, regions: { 0: { startLoc: { line: 59, col: 3 }, endLoc: { line: 63, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 60, col: 5 }, endLoc: { line: 63, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 2 }, 3: { name: "parentOf", count: 0, regions: { 0: { startLoc: { line: 66, col: 1 }, endLoc: { line: 69, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 67, col: 3 }, endLoc: { line: 69, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 68, col: 10 }, endLoc: { line: 68, col: 43 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "baseName", count: 0, regions: { 0: { startLoc: { line: 71, col: 1 }, endLoc: { line: 73, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 72, col: 3 }, endLoc: { line: 73, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 4 }, 5: { name: "join", count: 0, regions: { 0: { startLoc: { line: 75, col: 1 }, endLoc: { line: 77, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 76, col: 3 }, endLoc: { line: 77, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 76, col: 10 }, endLoc: { line: 76, col: 58 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 5 }, 6: { name: "extensionOf", count: 0, regions: { 0: { startLoc: { line: 79, col: 1 }, endLoc: { line: 82, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 80, col: 3 }, endLoc: { line: 82, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 81, col: 10 }, endLoc: { line: 81, col: 45 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 6 }, 7: { name: "stemOf", count: 0, regions: { 0: { startLoc: { line: 84, col: 1 }, endLoc: { line: 87, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 85, col: 3 }, endLoc: { line: 87, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 86, col: 10 }, endLoc: { line: 86, col: 50 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 7 }, 8: { name: "utf8Length", count: 0, regions: { 0: { startLoc: { line: 89, col: 1 }, endLoc: { line: 105, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 91, col: 3 }, endLoc: { line: 103, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 93, col: 19 }, endLoc: { line: 95, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 95, col: 12 }, endLoc: { line: 102, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 95, col: 27 }, endLoc: { line: 97, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 97, col: 12 }, endLoc: { line: 102, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 97, col: 44 }, endLoc: { line: 100, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 100, col: 12 }, endLoc: { line: 102, col: 6 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 104, col: 3 }, endLoc: { line: 105, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 93, col: 9 }, endLoc: { line: 93, col: 17 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 95, col: 16 }, endLoc: { line: 95, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 97, col: 16 }, endLoc: { line: 97, col: 42 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 8 }, 9: { name: "kindRank", count: 0, regions: { 0: { startLoc: { line: 107, col: 1 }, endLoc: { line: 118, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 109, col: 5 }, endLoc: { line: 110, col: 16 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 111, col: 5 }, endLoc: { line: 112, col: 16 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 113, col: 5 }, endLoc: { line: 114, col: 16 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 115, col: 5 }, endLoc: { line: 116, col: 16 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 109, col: 10 }, endLoc: { line: 109, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3 }, ignored: 0 }, 1: { startLoc: { line: 111, col: 10 }, endLoc: { line: 111, col: 20 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3 }, ignored: 0 }, 2: { startLoc: { line: 113, col: 10 }, endLoc: { line: 113, col: 16 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3 }, ignored: 0 }, 3: { startLoc: { line: 115, col: 5 }, endLoc: { line: 115, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 0, 1: 1, 2: 2, 3: 3 }, ignored: 0 } }, ignored: 0, index: 9 }, 10: { name: "StubNote.constructor", count: 0, regions: { 0: { startLoc: { line: 126, col: 3 }, endLoc: { line: 128, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 127, col: 5 }, endLoc: { line: 128, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "StubNote.path", count: 0, regions: { 0: { startLoc: { line: 130, col: 3 }, endLoc: { line: 132, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 131, col: 5 }, endLoc: { line: 132, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "StubNote.title", count: 0, regions: { 0: { startLoc: { line: 134, col: 3 }, endLoc: { line: 136, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 135, col: 5 }, endLoc: { line: 136, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 12 }, 13: { name: "StubNote.text", count: 0, regions: { 0: { startLoc: { line: 138, col: 3 }, endLoc: { line: 140, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 139, col: 5 }, endLoc: { line: 140, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 13 }, 14: { name: "StubNote.replace", count: 0, regions: { 0: { startLoc: { line: 142, col: 3 }, endLoc: { line: 153, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 147, col: 66 }, endLoc: { line: 149, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 150, col: 5 }, endLoc: { line: 153, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 147, col: 9 }, endLoc: { line: 147, col: 64 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 14 }, 15: { name: "StubNote.setText", count: 0, regions: { 0: { startLoc: { line: 155, col: 3 }, endLoc: { line: 167, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 158, col: 5 }, endLoc: { line: 160, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 162, col: 5 }, endLoc: { line: 165, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 166, col: 5 }, endLoc: { line: 167, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "StubNote.undo", count: 0, regions: { 0: { startLoc: { line: 169, col: 3 }, endLoc: { line: 177, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 171, col: 29 }, endLoc: { line: 173, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 174, col: 5 }, endLoc: { line: 177, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 171, col: 9 }, endLoc: { line: 171, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 16 }, 17: { name: "StubNote.redo", count: 0, regions: { 0: { startLoc: { line: 179, col: 3 }, endLoc: { line: 187, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 181, col: 29 }, endLoc: { line: 183, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 184, col: 5 }, endLoc: { line: 187, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 181, col: 9 }, endLoc: { line: 181, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 17 }, 18: { name: "StubNote.canUndo", count: 0, regions: { 0: { startLoc: { line: 189, col: 3 }, endLoc: { line: 191, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 190, col: 5 }, endLoc: { line: 191, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 18 }, 19: { name: "StubNote.canRedo", count: 0, regions: { 0: { startLoc: { line: 193, col: 3 }, endLoc: { line: 195, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 194, col: 5 }, endLoc: { line: 195, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 19 }, 20: { name: "StubNote.save", count: 0, regions: { 0: { startLoc: { line: 197, col: 3 }, endLoc: { line: 199, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 20 }, 21: { name: "StubNote.takeRemoteEdits", count: 0, regions: { 0: { startLoc: { line: 202, col: 3 }, endLoc: { line: 204, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 203, col: 5 }, endLoc: { line: 204, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 21 }, 22: { name: "StubNote.apply", count: 0, regions: { 0: { startLoc: { line: 206, col: 3 }, endLoc: { line: 213, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 207, col: 5 }, endLoc: { line: 213, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 208, col: 20 }, endLoc: { line: 208, col: 58 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 209, col: 20 }, endLoc: { line: 209, col: 58 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 22 }, 23: { name: "StubQuery.parse", count: 0, regions: { 0: { startLoc: { line: 225, col: 3 }, endLoc: { line: 250, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 228, col: 5 }, endLoc: { line: 248, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 232, col: 49 }, endLoc: { line: 234, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 235, col: 37 }, endLoc: { line: 237, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 237, col: 14 }, endLoc: { line: 247, col: 8 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 237, col: 45 }, endLoc: { line: 239, col: 8 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 239, col: 14 }, endLoc: { line: 247, col: 8 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 239, col: 45 }, endLoc: { line: 241, col: 8 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 241, col: 14 }, endLoc: { line: 247, col: 8 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 241, col: 46 }, endLoc: { line: 243, col: 8 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 243, col: 14 }, endLoc: { line: 247, col: 8 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 243, col: 28 }, endLoc: { line: 245, col: 8 }, count: 0, ignored: 0 }, 12: { startLoc: { line: 245, col: 14 }, endLoc: { line: 247, col: 8 }, count: 0, ignored: 0 }, 13: { startLoc: { line: 249, col: 5 }, endLoc: { line: 250, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 230, col: 19 }, endLoc: { line: 230, col: 52 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 232, col: 11 }, endLoc: { line: 232, col: 47 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 235, col: 11 }, endLoc: { line: 235, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 237, col: 18 }, endLoc: { line: 237, col: 43 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 239, col: 18 }, endLoc: { line: 239, col: 43 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 5: { startLoc: { line: 241, col: 18 }, endLoc: { line: 241, col: 44 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 6: { startLoc: { line: 243, col: 18 }, endLoc: { line: 243, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 23 }, 24: { name: "StubQuery.isEmpty", count: 0, regions: { 0: { startLoc: { line: 252, col: 3 }, endLoc: { line: 255, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 253, col: 5 }, endLoc: { line: 255, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 24 }, 25: { name: "StubTree.get", count: 0, regions: { 0: { startLoc: { line: 266, col: 3 }, endLoc: { line: 272, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 268, col: 29 }, endLoc: { line: 270, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 271, col: 5 }, endLoc: { line: 272, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 268, col: 9 }, endLoc: { line: 268, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 25 }, 26: { name: "StubTree.has", count: 0, regions: { 0: { startLoc: { line: 274, col: 3 }, endLoc: { line: 276, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 275, col: 5 }, endLoc: { line: 276, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 26 }, 27: { name: "StubTree.add", count: 0, regions: { 0: { startLoc: { line: 278, col: 3 }, endLoc: { line: 282, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 279, col: 5 }, endLoc: { line: 282, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 27 }, 28: { name: "StubTree.uniqueName", count: 0, regions: { 0: { startLoc: { line: 285, col: 3 }, endLoc: { line: 295, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 290, col: 5 }, endLoc: { line: 293, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 294, col: 5 }, endLoc: { line: 295, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 28 }, 29: { name: "StubTree.newPath", count: 0, regions: { 0: { startLoc: { line: 297, col: 3 }, endLoc: { line: 306, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 298, col: 89 }, endLoc: { line: 300, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 302, col: 29 }, endLoc: { line: 304, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 305, col: 5 }, endLoc: { line: 306, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 298, col: 9 }, endLoc: { line: 298, col: 87 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 302, col: 9 }, endLoc: { line: 302, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 29 }, 30: { name: "StubTree.notebookNodes", count: 0, regions: { 0: { startLoc: { line: 308, col: 3 }, endLoc: { line: 316, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 309, col: 5 }, endLoc: { line: 316, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 30 }, 31: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 310, col: 24 }, endLoc: { line: 314, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 311, col: 34 }, endLoc: { line: 313, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 311, col: 11 }, endLoc: { line: 311, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 31 }, 32: { name: "StubTree.toItem", count: 0, regions: { 0: { startLoc: { line: 318, col: 3 }, endLoc: { line: 344, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 321, col: 33 }, endLoc: { line: 331, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 332, col: 5 }, endLoc: { line: 344, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 321, col: 9 }, endLoc: { line: 321, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 335, col: 13 }, endLoc: { line: 335, col: 97 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 335, col: 54 }, endLoc: { line: 335, col: 96 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 342, col: 19 }, endLoc: { line: 342, col: 73 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 32 }, 33: { name: "anonymous_1", count: 0, regions: { 0: { startLoc: { line: 323, col: 26 }, endLoc: { line: 330, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 324, col: 45 }, endLoc: { line: 326, col: 10 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 327, col: 40 }, endLoc: { line: 329, col: 10 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 324, col: 13 }, endLoc: { line: 324, col: 43 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 327, col: 13 }, endLoc: { line: 327, col: 38 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 33 }, 34: { name: "StubTree.listFolder", count: 0, regions: { 0: { startLoc: { line: 348, col: 3 }, endLoc: { line: 359, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 349, col: 26 }, endLoc: { line: 351, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 352, col: 5 }, endLoc: { line: 359, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 349, col: 9 }, endLoc: { line: 349, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 34 }, 35: { name: "anonymous_2", count: 0, regions: { 0: { startLoc: { line: 353, col: 24 }, endLoc: { line: 357, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 354, col: 38 }, endLoc: { line: 356, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 354, col: 11 }, endLoc: { line: 354, col: 36 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 35 }, 36: { name: "StubTree.rename", count: 0, regions: { 0: { startLoc: { line: 361, col: 3 }, endLoc: { line: 385, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 364, col: 28 }, endLoc: { line: 366, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 367, col: 35 }, endLoc: { line: 371, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 373, col: 31 }, endLoc: { line: 375, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 377, col: 52 }, endLoc: { line: 379, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 381, col: 31 }, endLoc: { line: 383, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 384, col: 5 }, endLoc: { line: 385, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 364, col: 9 }, endLoc: { line: 364, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 367, col: 9 }, endLoc: { line: 367, col: 33 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 373, col: 9 }, endLoc: { line: 373, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 377, col: 9 }, endLoc: { line: 377, col: 50 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 381, col: 9 }, endLoc: { line: 381, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 36 }, 37: { name: "StubTree.move", count: 0, regions: { 0: { startLoc: { line: 387, col: 3 }, endLoc: { line: 403, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 388, col: 65 }, endLoc: { line: 390, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 391, col: 98 }, endLoc: { line: 393, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 395, col: 26 }, endLoc: { line: 397, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 398, col: 33 }, endLoc: { line: 400, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 401, col: 5 }, endLoc: { line: 403, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 388, col: 9 }, endLoc: { line: 388, col: 63 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 391, col: 9 }, endLoc: { line: 391, col: 96 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 395, col: 9 }, endLoc: { line: 395, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 398, col: 9 }, endLoc: { line: 398, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 37 }, 38: { name: "StubTree.relocate", count: 0, regions: { 0: { startLoc: { line: 405, col: 3 }, endLoc: { line: 419, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 412, col: 5 }, endLoc: { line: 416, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 417, col: 5 }, endLoc: { line: 419, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 38 }, 39: { name: "anonymous_3", count: 0, regions: { 0: { startLoc: { line: 407, col: 24 }, endLoc: { line: 411, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 408, col: 61 }, endLoc: { line: 410, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 408, col: 11 }, endLoc: { line: 408, col: 59 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 39 }, 40: { name: "anonymous_4", count: 0, regions: { 0: { startLoc: { line: 417, col: 37 }, endLoc: { line: 418, col: 81 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 418, col: 7 }, endLoc: { line: 418, col: 81 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 40 }, 41: { name: "StubTree.updateLinks", count: 0, regions: { 0: { startLoc: { line: 422, col: 3 }, endLoc: { line: 436, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 423, col: 30 }, endLoc: { line: 425, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 426, col: 5 }, endLoc: { line: 436, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 434, col: 7 }, endLoc: { line: 435, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 431, col: 9 }, endLoc: { line: 433, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 423, col: 9 }, endLoc: { line: 423, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 41 }, 42: { name: "anonymous_5", count: 0, regions: { 0: { startLoc: { line: 428, col: 24 }, endLoc: { line: 435, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 429, col: 49 }, endLoc: { line: 433, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 429, col: 11 }, endLoc: { line: 429, col: 47 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 42 }, 43: { name: "StubTree.trashItem", count: 0, regions: { 0: { startLoc: { line: 440, col: 3 }, endLoc: { line: 461, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 441, col: 5 }, endLoc: { line: 461, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 43 }, 44: { name: "anonymous_6", count: 0, regions: { 0: { startLoc: { line: 443, col: 24 }, endLoc: { line: 447, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 444, col: 61 }, endLoc: { line: 446, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 444, col: 11 }, endLoc: { line: 444, col: 59 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 44 }, 45: { name: "anonymous_7", count: 0, regions: { 0: { startLoc: { line: 448, col: 19 }, endLoc: { line: 448, col: 61 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 45 }, 46: { name: "anonymous_8", count: 0, regions: { 0: { startLoc: { line: 449, col: 40 }, endLoc: { line: 449, col: 72 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 46 }, 47: { name: "StubTree.listTrash", count: 0, regions: { 0: { startLoc: { line: 463, col: 3 }, endLoc: { line: 476, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 464, col: 5 }, endLoc: { line: 476, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 467, col: 7 }, endLoc: { line: 475, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 47 }, 48: { name: "anonymous_9", count: 0, regions: { 0: { startLoc: { line: 465, col: 27 }, endLoc: { line: 475, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 48 }, 49: { name: "anonymous_10", count: 0, regions: { 0: { startLoc: { line: 475, col: 13 }, endLoc: { line: 475, col: 72 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 49 }, 50: { name: "StubTree.restoreTrash", count: 0, regions: { 0: { startLoc: { line: 478, col: 3 }, endLoc: { line: 497, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 480, col: 20 }, endLoc: { line: 482, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 488, col: 28 }, endLoc: { line: 490, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 492, col: 5 }, endLoc: { line: 495, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 496, col: 5 }, endLoc: { line: 497, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 480, col: 9 }, endLoc: { line: 480, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 488, col: 9 }, endLoc: { line: 488, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 50 }, 51: { name: "anonymous_11", count: 0, regions: { 0: { startLoc: { line: 479, col: 40 }, endLoc: { line: 479, col: 77 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 51 }, 52: { name: "StubTree.deleteTrash", count: 0, regions: { 0: { startLoc: { line: 499, col: 3 }, endLoc: { line: 501, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 500, col: 5 }, endLoc: { line: 501, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 52 }, 53: { name: "anonymous_12", count: 0, regions: { 0: { startLoc: { line: 500, col: 36 }, endLoc: { line: 500, col: 73 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 53 }, 54: { name: "StubTree.emptyTrash", count: 0, regions: { 0: { startLoc: { line: 503, col: 3 }, endLoc: { line: 505, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 504, col: 5 }, endLoc: { line: 505, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 54 }, 55: { name: "StubTree.purgeTrash", count: 0, regions: { 0: { startLoc: { line: 507, col: 3 }, endLoc: { line: 512, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 508, col: 5 }, endLoc: { line: 512, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 55 }, 56: { name: "anonymous_13", count: 0, regions: { 0: { startLoc: { line: 510, col: 36 }, endLoc: { line: 510, col: 82 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 56 }, 57: { name: "StubTree.status", count: 0, regions: { 0: { startLoc: { line: 516, col: 3 }, endLoc: { line: 518, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 517, col: 5 }, endLoc: { line: 518, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 57 }, 58: { name: "StubTree.search", count: 0, regions: { 0: { startLoc: { line: 520, col: 3 }, endLoc: { line: 555, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 523, col: 22 }, endLoc: { line: 525, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 526, col: 5 }, endLoc: { line: 555, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 552, col: 7 }, endLoc: { line: 553, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 523, col: 9 }, endLoc: { line: 523, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 58 }, 59: { name: "anonymous_14", count: 0, regions: { 0: { startLoc: { line: 526, col: 24 }, endLoc: { line: 553, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 527, col: 56 }, endLoc: { line: 529, col: 8 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 534, col: 62 }, endLoc: { line: 536, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 537, col: 102 }, endLoc: { line: 539, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 540, col: 67 }, endLoc: { line: 542, col: 8 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 543, col: 115 }, endLoc: { line: 545, col: 8 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 546, col: 30 }, endLoc: { line: 551, col: 8 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 548, col: 103 }, endLoc: { line: 550, col: 10 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 527, col: 11 }, endLoc: { line: 527, col: 54 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 534, col: 11 }, endLoc: { line: 534, col: 60 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 537, col: 11 }, endLoc: { line: 537, col: 100 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 540, col: 11 }, endLoc: { line: 540, col: 65 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 543, col: 11 }, endLoc: { line: 543, col: 113 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 5: { startLoc: { line: 546, col: 11 }, endLoc: { line: 546, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 6: { startLoc: { line: 548, col: 13 }, endLoc: { line: 548, col: 101 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 59 }, 60: { name: "anonymous_15", count: 0, regions: { 0: { startLoc: { line: 537, col: 24 }, endLoc: { line: 537, col: 99 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 60 }, 61: { name: "anonymous_16", count: 0, regions: { 0: { startLoc: { line: 540, col: 29 }, endLoc: { line: 540, col: 64 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 61 }, 62: { name: "anonymous_17", count: 0, regions: { 0: { startLoc: { line: 543, col: 24 }, endLoc: { line: 543, col: 57 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 62 }, 63: { name: "anonymous_18", count: 0, regions: { 0: { startLoc: { line: 543, col: 78 }, endLoc: { line: 543, col: 112 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 63 }, 64: { name: "anonymous_19", count: 0, regions: { 0: { startLoc: { line: 548, col: 27 }, endLoc: { line: 548, col: 100 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 64 }, 65: { name: "anonymous_20", count: 0, regions: { 0: { startLoc: { line: 548, col: 52 }, endLoc: { line: 548, col: 99 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 65 }, 66: { name: "StubTree.quickSwitch", count: 0, regions: { 0: { startLoc: { line: 557, col: 3 }, endLoc: { line: 576, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 559, col: 25 }, endLoc: { line: 561, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 562, col: 5 }, endLoc: { line: 576, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 571, col: 9 }, endLoc: { line: 572, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 559, col: 9 }, endLoc: { line: 559, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 66 }, 67: { name: "anonymous_21", count: 0, regions: { 0: { startLoc: { line: 563, col: 24 }, endLoc: { line: 573, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 564, col: 32 }, endLoc: { line: 566, col: 8 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 569, col: 22 }, endLoc: { line: 572, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 564, col: 11 }, endLoc: { line: 564, col: 30 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 569, col: 11 }, endLoc: { line: 569, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 570, col: 29 }, endLoc: { line: 570, col: 70 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 67 }, 68: { name: "anonymous_22", count: 0, regions: { 0: { startLoc: { line: 574, col: 17 }, endLoc: { line: 574, col: 112 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 68 }, 69: { name: "anonymous_23", count: 0, regions: { 0: { startLoc: { line: 575, col: 39 }, endLoc: { line: 575, col: 64 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 69 }, 70: { name: "StubTree.markOpened", count: 0, regions: { 0: { startLoc: { line: 578, col: 3 }, endLoc: { line: 580, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 579, col: 5 }, endLoc: { line: 580, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 70 }, 71: { name: "anonymous_24", count: 0, regions: { 0: { startLoc: { line: 579, col: 54 }, endLoc: { line: 579, col: 79 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 71 }, 72: { name: "StubTree.recent", count: 0, regions: { 0: { startLoc: { line: 582, col: 3 }, endLoc: { line: 585, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 583, col: 5 }, endLoc: { line: 585, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 72 }, 73: { name: "anonymous_25", count: 0, regions: { 0: { startLoc: { line: 583, col: 32 }, endLoc: { line: 583, col: 64 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 73 }, 74: { name: "anonymous_26", count: 0, regions: { 0: { startLoc: { line: 584, col: 12 }, endLoc: { line: 584, col: 51 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 74 }, 75: { name: "StubTree.resolveLink", count: 0, regions: { 0: { startLoc: { line: 589, col: 3 }, endLoc: { line: 624, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 591, col: 25 }, endLoc: { line: 593, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 614, col: 34 }, endLoc: { line: 616, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 617, col: 5 }, endLoc: { line: 624, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 620, col: 7 }, endLoc: { line: 622, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 591, col: 9 }, endLoc: { line: 591, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 614, col: 9 }, endLoc: { line: 614, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 75 }, 76: { name: "anonymous_27", count: 0, regions: { 0: { startLoc: { line: 597, col: 24 }, endLoc: { line: 613, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 598, col: 32 }, endLoc: { line: 600, col: 8 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 602, col: 36 }, endLoc: { line: 606, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 606, col: 14 }, endLoc: { line: 612, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 603, col: 106 }, endLoc: { line: 605, col: 10 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 609, col: 71 }, endLoc: { line: 611, col: 10 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 598, col: 11 }, endLoc: { line: 598, col: 30 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 602, col: 11 }, endLoc: { line: 602, col: 34 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 603, col: 13 }, endLoc: { line: 603, col: 104 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 608, col: 13 }, endLoc: { line: 609, col: 69 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 76 }, 77: { name: "anonymous_28", count: 0, regions: { 0: { startLoc: { line: 618, col: 21 }, endLoc: { line: 622, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 619, col: 21 }, endLoc: { line: 619, col: 56 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 620, col: 21 }, endLoc: { line: 620, col: 56 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 77 }, 78: { name: "StubTree.backlinks", count: 0, regions: { 0: { startLoc: { line: 626, col: 3 }, endLoc: { line: 646, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 627, col: 5 }, endLoc: { line: 646, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 632, col: 7 }, endLoc: { line: 644, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 641, col: 11 }, endLoc: { line: 642, col: 10 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 639, col: 13 }, endLoc: { line: 640, col: 12 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 78 }, 79: { name: "anonymous_29", count: 0, regions: { 0: { startLoc: { line: 628, col: 24 }, endLoc: { line: 644, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 629, col: 49 }, endLoc: { line: 631, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 629, col: 11 }, endLoc: { line: 629, col: 47 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 79 }, 80: { name: "anonymous_30", count: 0, regions: { 0: { startLoc: { line: 633, col: 21 }, endLoc: { line: 643, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 636, col: 9 }, endLoc: { line: 642, col: 10 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 637, col: 56 }, endLoc: { line: 640, col: 12 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 637, col: 15 }, endLoc: { line: 637, col: 54 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 80 }, 81: { name: "StubTree.unlinkedMentions", count: 0, regions: { 0: { startLoc: { line: 648, col: 3 }, endLoc: { line: 668, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 651, col: 53 }, endLoc: { line: 653, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 654, col: 5 }, endLoc: { line: 668, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 659, col: 7 }, endLoc: { line: 666, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 651, col: 9 }, endLoc: { line: 651, col: 51 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 81 }, 82: { name: "anonymous_31", count: 0, regions: { 0: { startLoc: { line: 655, col: 24 }, endLoc: { line: 666, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 656, col: 49 }, endLoc: { line: 658, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 656, col: 11 }, endLoc: { line: 656, col: 47 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 82 }, 83: { name: "anonymous_32", count: 0, regions: { 0: { startLoc: { line: 659, col: 34 }, endLoc: { line: 665, col: 8 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 662, col: 90 }, endLoc: { line: 664, col: 10 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 662, col: 13 }, endLoc: { line: 662, col: 88 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 83 }, 84: { name: "StubTree.tags", count: 0, regions: { 0: { startLoc: { line: 670, col: 3 }, endLoc: { line: 680, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 671, col: 5 }, endLoc: { line: 680, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 84 }, 85: { name: "anonymous_33", count: 0, regions: { 0: { startLoc: { line: 672, col: 24 }, endLoc: { line: 676, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 673, col: 30 }, endLoc: { line: 675, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 673, col: 11 }, endLoc: { line: 673, col: 28 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 85 }, 86: { name: "anonymous_34", count: 0, regions: { 0: { startLoc: { line: 674, col: 36 }, endLoc: { line: 674, col: 90 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 86 }, 87: { name: "anonymous_35", count: 0, regions: { 0: { startLoc: { line: 678, col: 20 }, endLoc: { line: 678, col: 89 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 87 }, 88: { name: "anonymous_36", count: 0, regions: { 0: { startLoc: { line: 679, col: 22 }, endLoc: { line: 679, col: 80 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 88 }, 89: { name: "StubTree.itemsWithTag", count: 0, regions: { 0: { startLoc: { line: 682, col: 3 }, endLoc: { line: 691, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 683, col: 5 }, endLoc: { line: 691, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 89 }, 90: { name: "anonymous_37", count: 0, regions: { 0: { startLoc: { line: 685, col: 24 }, endLoc: { line: 689, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 686, col: 112 }, endLoc: { line: 688, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 686, col: 11 }, endLoc: { line: 686, col: 110 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 90 }, 91: { name: "anonymous_38", count: 0, regions: { 0: { startLoc: { line: 686, col: 56 }, endLoc: { line: 686, col: 109 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 91 }, 92: { name: "anonymous_39", count: 0, regions: { 0: { startLoc: { line: 690, col: 23 }, endLoc: { line: 690, col: 89 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 92 }, 93: { name: "ScoredItem.constructor", count: 0, regions: { 0: { startLoc: { line: 698, col: 3 }, endLoc: { line: 701, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 699, col: 5 }, endLoc: { line: 701, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 93 }, 94: { name: "isWordEdge", count: 0, regions: { 0: { startLoc: { line: 704, col: 1 }, endLoc: { line: 706, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 705, col: 3 }, endLoc: { line: 706, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 94 }, 95: { name: "linkRef", count: 0, regions: { 0: { startLoc: { line: 708, col: 1 }, endLoc: { line: 710, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 709, col: 3 }, endLoc: { line: 710, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 95 }, 96: { name: "fuzzyScore", count: 0, regions: { 0: { startLoc: { line: 713, col: 1 }, endLoc: { line: 740, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 717, col: 3 }, endLoc: { line: 735, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 719, col: 20 }, endLoc: { line: 721, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 723, col: 20 }, endLoc: { line: 725, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 727, col: 29 }, endLoc: { line: 729, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 730, col: 56 }, endLoc: { line: 732, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 736, col: 31 }, endLoc: { line: 738, col: 4 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 739, col: 3 }, endLoc: { line: 740, col: 2 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 733, col: 5 }, endLoc: { line: 735, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 719, col: 9 }, endLoc: { line: 719, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 723, col: 9 }, endLoc: { line: 723, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 727, col: 9 }, endLoc: { line: 727, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 730, col: 9 }, endLoc: { line: 730, col: 54 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 736, col: 7 }, endLoc: { line: 736, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 96 }, 97: { name: "snippetHit", count: 0, regions: { 0: { startLoc: { line: 742, col: 1 }, endLoc: { line: 765, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 746, col: 3 }, endLoc: { line: 753, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 748, col: 59 }, endLoc: { line: 752, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 754, col: 29 }, endLoc: { line: 756, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 757, col: 3 }, endLoc: { line: 763, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 759, col: 34 }, endLoc: { line: 762, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 764, col: 3 }, endLoc: { line: 765, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 745, col: 17 }, endLoc: { line: 745, col: 49 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 748, col: 9 }, endLoc: { line: 748, col: 57 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 754, col: 7 }, endLoc: { line: 754, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 759, col: 9 }, endLoc: { line: 759, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 97 }, 98: { name: "anonymous_40", count: 0, regions: { 0: { startLoc: { line: 748, col: 20 }, endLoc: { line: 748, col: 56 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 98 }, 99: { name: "sortItems", count: 0, regions: { 0: { startLoc: { line: 768, col: 1 }, endLoc: { line: 800, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 769, col: 3 }, endLoc: { line: 800, col: 2 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 798, col: 5 }, endLoc: { line: 799, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 769, col: 15 }, endLoc: { line: 769, col: 38 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 99 }, 100: { name: "anonymous_41", count: 0, regions: { 0: { startLoc: { line: 770, col: 21 }, endLoc: { line: 799, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 771, col: 28 }, endLoc: { line: 777, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 774, col: 22 }, endLoc: { line: 776, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 780, col: 7 }, endLoc: { line: 782, col: 15 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 783, col: 7 }, endLoc: { line: 785, col: 15 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 786, col: 7 }, endLoc: { line: 788, col: 15 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 789, col: 7 }, endLoc: { line: 791, col: 15 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 792, col: 7 }, endLoc: { line: 793, col: 15 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 795, col: 18 }, endLoc: { line: 797, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 771, col: 9 }, endLoc: { line: 771, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 772, col: 18 }, endLoc: { line: 772, col: 45 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 773, col: 18 }, endLoc: { line: 773, col: 45 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 774, col: 11 }, endLoc: { line: 774, col: 20 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 4: { startLoc: { line: 780, col: 12 }, endLoc: { line: 780, col: 22 }, trueCount: 0, falseCount: 0, group: { 0: 4, 1: 5, 2: 6, 3: 7, 4: 8 }, ignored: 0 }, 5: { startLoc: { line: 783, col: 12 }, endLoc: { line: 783, col: 21 }, trueCount: 0, falseCount: 0, group: { 0: 4, 1: 5, 2: 6, 3: 7, 4: 8 }, ignored: 0 }, 6: { startLoc: { line: 786, col: 12 }, endLoc: { line: 786, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 4, 1: 5, 2: 6, 3: 7, 4: 8 }, ignored: 0 }, 7: { startLoc: { line: 789, col: 12 }, endLoc: { line: 789, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 4, 1: 5, 2: 6, 3: 7, 4: 8 }, ignored: 0 }, 8: { startLoc: { line: 792, col: 7 }, endLoc: { line: 792, col: 7 }, trueCount: 0, falseCount: 0, group: { 0: 4, 1: 5, 2: 6, 3: 7, 4: 8 }, ignored: 0 }, 9: { startLoc: { line: 795, col: 9 }, endLoc: { line: 795, col: 16 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 100 } }, exeLine: { 0: 4, 1: 5, 2: 6, 3: 7, 4: 8, 5: 9, 6: 10, 7: 11, 8: 12, 9: 13, 10: 14, 11: 15, 12: 16, 13: 21, 14: 22, 15: 23, 16: 24, 17: 26, 18: 28, 19: 29, 20: 30, 21: 31, 22: 32, 23: 33, 24: 35, 25: 36, 26: 38, 27: 39, 28: 40, 29: 44, 30: 45, 31: 46, 32: 48, 33: 49, 34: 50, 35: 54, 36: 55, 37: 56, 38: 57, 39: 59, 40: 60, 41: 61, 42: 62, 43: 66, 44: 67, 45: 68, 46: 71, 47: 72, 48: 75, 49: 76, 50: 79, 51: 80, 52: 81, 53: 84, 54: 85, 55: 86, 56: 89, 57: 90, 58: 91, 59: 92, 60: 93, 61: 94, 62: 95, 63: 96, 64: 97, 65: 98, 66: 99, 67: 100, 68: 101, 69: 104, 70: 107, 71: 108, 72: 109, 73: 110, 74: 111, 75: 112, 76: 113, 77: 114, 78: 115, 79: 116, 80: 121, 81: 122, 82: 123, 83: 124, 84: 126, 85: 127, 86: 130, 87: 131, 88: 134, 89: 135, 90: 138, 91: 139, 92: 142, 93: 143, 94: 144, 95: 145, 96: 146, 97: 147, 98: 148, 99: 150, 100: 151, 101: 152, 102: 155, 103: 156, 104: 157, 105: 158, 106: 159, 107: 161, 108: 162, 109: 163, 110: 164, 111: 166, 112: 169, 113: 170, 114: 171, 115: 172, 116: 174, 117: 175, 118: 176, 119: 179, 120: 180, 121: 181, 122: 182, 123: 184, 124: 185, 125: 186, 126: 189, 127: 190, 128: 193, 129: 194, 130: 197, 131: 202, 132: 203, 133: 206, 134: 207, 135: 208, 136: 209, 137: 210, 138: 211, 139: 212, 140: 217, 141: 218, 142: 219, 143: 220, 144: 221, 145: 222, 146: 223, 147: 225, 148: 226, 149: 227, 150: 228, 151: 229, 152: 230, 153: 231, 154: 232, 155: 233, 156: 235, 157: 236, 158: 237, 159: 238, 160: 239, 161: 240, 162: 241, 163: 242, 164: 243, 165: 244, 166: 245, 167: 246, 168: 249, 169: 252, 170: 253, 171: 254, 172: 258, 173: 259, 174: 260, 175: 261, 176: 262, 177: 266, 178: 267, 179: 268, 180: 269, 181: 271, 182: 274, 183: 275, 184: 278, 185: 279, 186: 280, 187: 281, 188: 285, 189: 286, 190: 287, 191: 288, 192: 289, 193: 290, 194: 291, 195: 292, 196: 294, 197: 297, 198: 298, 199: 299, 200: 301, 201: 302, 202: 303, 203: 305, 204: 308, 205: 309, 206: 310, 207: 311, 208: 312, 209: 315, 210: 318, 211: 319, 212: 320, 213: 321, 214: 322, 215: 323, 216: 324, 217: 325, 218: 327, 219: 328, 220: 332, 221: 333, 222: 334, 223: 335, 224: 336, 225: 337, 226: 338, 227: 339, 228: 340, 229: 341, 230: 342, 231: 348, 232: 349, 233: 350, 234: 352, 235: 353, 236: 354, 237: 355, 238: 358, 239: 361, 240: 362, 241: 363, 242: 364, 243: 365, 244: 367, 245: 368, 246: 369, 247: 370, 248: 372, 249: 373, 250: 374, 251: 376, 252: 377, 253: 378, 254: 380, 255: 381, 256: 382, 257: 384, 258: 387, 259: 388, 260: 389, 261: 391, 262: 392, 263: 394, 264: 395, 265: 396, 266: 398, 267: 399, 268: 401, 269: 402, 270: 405, 271: 406, 272: 407, 273: 408, 274: 409, 275: 412, 276: 413, 277: 414, 278: 415, 279: 417, 280: 418, 281: 422, 282: 423, 283: 424, 284: 426, 285: 427, 286: 428, 287: 429, 288: 430, 289: 431, 290: 432, 291: 434, 292: 440, 293: 441, 294: 442, 295: 443, 296: 444, 297: 445, 298: 448, 299: 449, 300: 450, 301: 451, 302: 452, 303: 453, 304: 454, 305: 455, 306: 456, 307: 457, 308: 459, 309: 460, 310: 463, 311: 464, 312: 465, 313: 466, 314: 467, 315: 468, 316: 469, 317: 470, 318: 471, 319: 472, 320: 473, 321: 475, 322: 478, 323: 479, 324: 480, 325: 481, 326: 483, 327: 484, 328: 485, 329: 486, 330: 487, 331: 488, 332: 489, 333: 491, 334: 492, 335: 493, 336: 494, 337: 496, 338: 499, 339: 500, 340: 503, 341: 504, 342: 507, 343: 508, 344: 509, 345: 510, 346: 511, 347: 516, 348: 517, 349: 520, 350: 521, 351: 522, 352: 523, 353: 524, 354: 526, 355: 527, 356: 528, 357: 530, 358: 531, 359: 532, 360: 533, 361: 534, 362: 535, 363: 537, 364: 538, 365: 540, 366: 541, 367: 543, 368: 544, 369: 546, 370: 547, 371: 548, 372: 549, 373: 552, 374: 554, 375: 557, 376: 558, 377: 559, 378: 560, 379: 562, 380: 563, 381: 564, 382: 565, 383: 567, 384: 568, 385: 569, 386: 570, 387: 571, 388: 574, 389: 575, 390: 578, 391: 579, 392: 582, 393: 583, 394: 584, 395: 589, 396: 590, 397: 591, 398: 592, 399: 594, 400: 595, 401: 596, 402: 597, 403: 598, 404: 599, 405: 601, 406: 602, 407: 603, 408: 604, 409: 606, 410: 607, 411: 608, 412: 609, 413: 610, 414: 614, 415: 615, 416: 617, 417: 618, 418: 619, 419: 620, 420: 621, 421: 623, 422: 626, 423: 627, 424: 628, 425: 629, 426: 630, 427: 632, 428: 633, 429: 634, 430: 635, 431: 636, 432: 637, 433: 638, 434: 639, 435: 641, 436: 645, 437: 648, 438: 649, 439: 650, 440: 651, 441: 652, 442: 654, 443: 655, 444: 656, 445: 657, 446: 659, 447: 660, 448: 661, 449: 662, 450: 663, 451: 667, 452: 670, 453: 671, 454: 672, 455: 673, 456: 674, 457: 677, 458: 678, 459: 679, 460: 682, 461: 683, 462: 684, 463: 685, 464: 686, 465: 687, 466: 690, 467: 694, 468: 695, 469: 696, 470: 698, 471: 699, 472: 700, 473: 704, 474: 705, 475: 708, 476: 709, 477: 713, 478: 714, 479: 715, 480: 716, 481: 717, 482: 718, 483: 719, 484: 720, 485: 722, 486: 723, 487: 724, 488: 726, 489: 727, 490: 728, 491: 730, 492: 731, 493: 733, 494: 734, 495: 736, 496: 737, 497: 739, 498: 742, 499: 743, 500: 744, 501: 745, 502: 746, 503: 747, 504: 748, 505: 749, 506: 750, 507: 751, 508: 754, 509: 755, 510: 757, 511: 758, 512: 759, 513: 760, 514: 761, 515: 764, 516: 768, 517: 769, 518: 770, 519: 771, 520: 772, 521: 773, 522: 774, 523: 775, 524: 778, 525: 779, 526: 780, 527: 781, 528: 782, 529: 783, 530: 784, 531: 785, 532: 786, 533: 787, 534: 788, 535: 789, 536: 790, 537: 791, 538: 792, 539: 793, 540: 795, 541: 796, 542: 798 } });
// The library tree of the in-memory stub: folders, Markdown notes, notebooks and plain files,
// addressed by path like the core. Search, links and tags are simple scans over the notes.
const DAY_MS = 24 * 60 * 60 * 1000;
const RECENT_MAX = 50;
const MARK_START = '\u0002';
const MARK_END = '\u0003';
export class StubNode {
    /** Path relative to the root, "/" separated. */
    path: string;
    kind: ItemKind;
    createdMs: number = Date.now();
    modifiedMs: number = Date.now();
    text: string = '';
    notebookId: string = '';
    /** Notebook title (notebooks keep a title separate from their folder name). */
    title: string = '';
    bytes: number = 0;
    constructor(path: string, kind: ItemKind) {
        bjccovmvpno3hz.instrumentFunction(0);
        bjccovmvpno3hz.instrumentRegion(0, 1);
        this.path = path;
        this.kind = kind;
    }
}
class StubTrashed {
    entry: TrashEntry;
    nodes: StubNode[];
    constructor(entry: TrashEntry, nodes: StubNode[]) {
        bjccovmvpno3hz.instrumentFunction(1);
        bjccovmvpno3hz.instrumentRegion(1, 1);
        this.entry = entry;
        this.nodes = nodes;
    }
}
class StubTextEdit {
    start: number;
    removed: string;
    inserted: string;
    constructor(start: number, removed: string, inserted: string) {
        bjccovmvpno3hz.instrumentFunction(2);
        bjccovmvpno3hz.instrumentRegion(2, 1);
        this.start = start;
        this.removed = removed;
        this.inserted = inserted;
    }
}
export function parentOf(path: string): string {
    bjccovmvpno3hz.instrumentFunction(3);
    bjccovmvpno3hz.instrumentRegion(3, 1);
    const i = path.lastIndexOf('/');
    return i < 0 ? (bjccovmvpno3hz.instrumentBranch(3, 0, true), '') : (bjccovmvpno3hz.instrumentBranch(3, 0, false), path.substring(0, i));
}
export function baseName(path: string): string {
    bjccovmvpno3hz.instrumentFunction(4);
    bjccovmvpno3hz.instrumentRegion(4, 1);
    return path.substring(path.lastIndexOf('/') + 1);
}
function join(parent: string, name: string): string {
    bjccovmvpno3hz.instrumentFunction(5);
    bjccovmvpno3hz.instrumentRegion(5, 1);
    return parent.length === 0 ? (bjccovmvpno3hz.instrumentBranch(5, 0, true), name) : (bjccovmvpno3hz.instrumentBranch(5, 0, false), `${parent}/${name}`);
}
function extensionOf(name: string): string {
    bjccovmvpno3hz.instrumentFunction(6);
    bjccovmvpno3hz.instrumentRegion(6, 1);
    const dot = name.lastIndexOf('.');
    return dot <= 0 ? (bjccovmvpno3hz.instrumentBranch(6, 0, true), '') : (bjccovmvpno3hz.instrumentBranch(6, 0, false), name.substring(dot));
}
function stemOf(name: string): string {
    bjccovmvpno3hz.instrumentFunction(7);
    bjccovmvpno3hz.instrumentRegion(7, 1);
    const dot = name.lastIndexOf('.');
    return dot <= 0 ? (bjccovmvpno3hz.instrumentBranch(7, 0, true), name) : (bjccovmvpno3hz.instrumentBranch(7, 0, false), name.substring(0, dot));
}
function utf8Length(s: string): number {
    bjccovmvpno3hz.instrumentFunction(8);
    let n = 0;
    for (let i = 0; i < s.length; i++) {
        bjccovmvpno3hz.instrumentRegion(8, 1);
        const c = s.charCodeAt(i);
        if (c < 0x80) {
            bjccovmvpno3hz.instrumentBranch(8, 0, true);
            bjccovmvpno3hz.instrumentRegion(8, 2);
            n += 1;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(8, 0, false);
            bjccovmvpno3hz.instrumentRegion(8, 3);
            if (c < 0x800) {
                bjccovmvpno3hz.instrumentBranch(8, 1, true);
                bjccovmvpno3hz.instrumentRegion(8, 4);
                n += 2;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(8, 1, false);
                bjccovmvpno3hz.instrumentRegion(8, 5);
                if (c >= 0xD800 && c <= 0xDBFF) {
                    bjccovmvpno3hz.instrumentBranch(8, 2, true);
                    bjccovmvpno3hz.instrumentRegion(8, 6);
                    n += 4;
                    i++;
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(8, 2, false);
                    bjccovmvpno3hz.instrumentRegion(8, 7);
                    n += 3;
                }
            }
        }
    }
    bjccovmvpno3hz.instrumentRegion(8, 8);
    return n;
}
function kindRank(kind: ItemKind): number {
    bjccovmvpno3hz.instrumentFunction(9);
    switch (kind) {
        case 'folder':
            bjccovmvpno3hz.instrumentBranch(9, 0, true);
            bjccovmvpno3hz.instrumentRegion(9, 1);
            return 0;
        case 'notebook':
            bjccovmvpno3hz.instrumentBranch(9, 1, true);
            bjccovmvpno3hz.instrumentRegion(9, 2);
            return 1;
        case 'note':
            bjccovmvpno3hz.instrumentBranch(9, 2, true);
            bjccovmvpno3hz.instrumentRegion(9, 3);
            return 2;
        default:
            bjccovmvpno3hz.instrumentBranch(9, 3, true);
            bjccovmvpno3hz.instrumentRegion(9, 4);
            return 3;
    }
}
/** A Markdown note held by the stub tree, with undo of whole edits. */
export class StubNote implements InkNote {
    private node: StubNode;
    private undoStack: StubTextEdit[] = [];
    private redoStack: StubTextEdit[] = [];
    constructor(node: StubNode) {
        bjccovmvpno3hz.instrumentFunction(10);
        bjccovmvpno3hz.instrumentRegion(10, 1);
        this.node = node;
    }
    path(): string {
        bjccovmvpno3hz.instrumentFunction(11);
        bjccovmvpno3hz.instrumentRegion(11, 1);
        return this.node.path;
    }
    title(): string {
        bjccovmvpno3hz.instrumentFunction(12);
        bjccovmvpno3hz.instrumentRegion(12, 1);
        return stemOf(baseName(this.node.path));
    }
    text(): string {
        bjccovmvpno3hz.instrumentFunction(13);
        bjccovmvpno3hz.instrumentRegion(13, 1);
        return this.node.text;
    }
    replace(start: number, len: number, text: string): void {
        bjccovmvpno3hz.instrumentFunction(14);
        const t = this.node.text;
        const s = Math.max(0, Math.min(t.length, start));
        const e = Math.max(s, Math.min(t.length, s + len));
        const edit = new StubTextEdit(s, t.substring(s, e), text);
        if (edit.removed.length === 0 && edit.inserted.length === 0) {
            bjccovmvpno3hz.instrumentBranch(14, 0, true);
            bjccovmvpno3hz.instrumentRegion(14, 1);
            return;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(14, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(14, 2);
        this.apply(edit, false);
        this.undoStack.push(edit);
        this.redoStack = [];
    }
    setText(text: string): void {
        bjccovmvpno3hz.instrumentFunction(15);
        const old = this.node.text;
        let prefix = 0;
        while (prefix < old.length && prefix < text.length && old.charCodeAt(prefix) === text.charCodeAt(prefix)) {
            bjccovmvpno3hz.instrumentRegion(15, 1);
            prefix++;
        }
        let suffix = 0;
        while (suffix < old.length - prefix && suffix < text.length - prefix &&
            old.charCodeAt(old.length - 1 - suffix) === text.charCodeAt(text.length - 1 - suffix)) {
            bjccovmvpno3hz.instrumentRegion(15, 2);
            suffix++;
        }
        bjccovmvpno3hz.instrumentRegion(15, 3);
        this.replace(prefix, old.length - prefix - suffix, text.substring(prefix, text.length - suffix));
    }
    undo(): boolean {
        bjccovmvpno3hz.instrumentFunction(16);
        const edit = this.undoStack.pop();
        if (edit === undefined) {
            bjccovmvpno3hz.instrumentBranch(16, 0, true);
            bjccovmvpno3hz.instrumentRegion(16, 1);
            return false;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(16, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(16, 2);
        this.apply(edit, true);
        this.redoStack.push(edit);
        return true;
    }
    redo(): boolean {
        bjccovmvpno3hz.instrumentFunction(17);
        const edit = this.redoStack.pop();
        if (edit === undefined) {
            bjccovmvpno3hz.instrumentBranch(17, 0, true);
            bjccovmvpno3hz.instrumentRegion(17, 1);
            return false;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(17, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(17, 2);
        this.apply(edit, false);
        this.undoStack.push(edit);
        return true;
    }
    canUndo(): boolean {
        bjccovmvpno3hz.instrumentFunction(18);
        bjccovmvpno3hz.instrumentRegion(18, 1);
        return this.undoStack.length > 0;
    }
    canRedo(): boolean {
        bjccovmvpno3hz.instrumentFunction(19);
        bjccovmvpno3hz.instrumentRegion(19, 1);
        return this.redoStack.length > 0;
    }
    save(): void {
        bjccovmvpno3hz.instrumentFunction(20);
    }
    /** The stub is a single device, so nothing ever arrives from elsewhere. */
    takeRemoteEdits(): TextEdit[] {
        bjccovmvpno3hz.instrumentFunction(21);
        bjccovmvpno3hz.instrumentRegion(21, 1);
        return [];
    }
    private apply(edit: StubTextEdit, reverse: boolean): void {
        bjccovmvpno3hz.instrumentFunction(22);
        bjccovmvpno3hz.instrumentRegion(22, 1);
        const t = this.node.text;
        const remove = reverse ? (bjccovmvpno3hz.instrumentBranch(22, 0, true), edit.inserted) : (bjccovmvpno3hz.instrumentBranch(22, 0, false), edit.removed);
        const insert = reverse ? (bjccovmvpno3hz.instrumentBranch(22, 1, true), edit.removed) : (bjccovmvpno3hz.instrumentBranch(22, 1, false), edit.inserted);
        this.node.text = t.substring(0, edit.start) + insert + t.substring(edit.start + remove.length);
        this.node.bytes = utf8Length(this.node.text);
        this.node.modifiedMs = Date.now();
    }
}
/** Parsed search query: the subset of ORG-10 the stub understands. */
class StubQuery {
    words: string[] = [];
    excluded: string[] = [];
    tags: string[] = [];
    kinds: string[] = [];
    paths: string[] = [];
    titleWords: string[] = [];
    static parse(query: string): StubQuery {
        bjccovmvpno3hz.instrumentFunction(23);
        const q = new StubQuery();
        const tokens = query.match(/-?"[^"]*"|\S+/g) ?? [];
        for (const raw of tokens) {
            bjccovmvpno3hz.instrumentRegion(23, 1);
            const negative = raw.startsWith('-') && raw.length > 1;
            let token = negative ? (bjccovmvpno3hz.instrumentBranch(23, 0, true), raw.substring(1)) : (bjccovmvpno3hz.instrumentBranch(23, 0, false), raw);
            token = token.replace(/^"|"$/g, '').toLowerCase();
            if (token.length === 0 || token === 'or') {
                bjccovmvpno3hz.instrumentBranch(23, 1, true);
                bjccovmvpno3hz.instrumentRegion(23, 2);
                continue;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(23, 1, false);
            }
            if (token.startsWith('tag:')) {
                bjccovmvpno3hz.instrumentBranch(23, 2, true);
                bjccovmvpno3hz.instrumentRegion(23, 3);
                q.tags.push(token.substring(4).replace(/^#/, ''));
            }
            else {
                bjccovmvpno3hz.instrumentBranch(23, 2, false);
                bjccovmvpno3hz.instrumentRegion(23, 4);
                if (token.startsWith('kind:')) {
                    bjccovmvpno3hz.instrumentBranch(23, 3, true);
                    bjccovmvpno3hz.instrumentRegion(23, 5);
                    q.kinds.push(token.substring(5));
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(23, 3, false);
                    bjccovmvpno3hz.instrumentRegion(23, 6);
                    if (token.startsWith('path:')) {
                        bjccovmvpno3hz.instrumentBranch(23, 4, true);
                        bjccovmvpno3hz.instrumentRegion(23, 7);
                        q.paths.push(token.substring(5));
                    }
                    else {
                        bjccovmvpno3hz.instrumentBranch(23, 4, false);
                        bjccovmvpno3hz.instrumentRegion(23, 8);
                        if (token.startsWith('title:')) {
                            bjccovmvpno3hz.instrumentBranch(23, 5, true);
                            bjccovmvpno3hz.instrumentRegion(23, 9);
                            q.titleWords.push(token.substring(6));
                        }
                        else {
                            bjccovmvpno3hz.instrumentBranch(23, 5, false);
                            bjccovmvpno3hz.instrumentRegion(23, 10);
                            if (negative) {
                                bjccovmvpno3hz.instrumentBranch(23, 6, true);
                                bjccovmvpno3hz.instrumentRegion(23, 11);
                                q.excluded.push(token);
                            }
                            else {
                                bjccovmvpno3hz.instrumentBranch(23, 6, false);
                                bjccovmvpno3hz.instrumentRegion(23, 12);
                                q.words.push(token.replace(/\*$/, ''));
                            }
                        }
                    }
                }
            }
        }
        bjccovmvpno3hz.instrumentRegion(23, 13);
        return q;
    }
    isEmpty(): boolean {
        bjccovmvpno3hz.instrumentFunction(24);
        bjccovmvpno3hz.instrumentRegion(24, 1);
        return this.words.length + this.tags.length + this.kinds.length + this.paths.length +
            this.titleWords.length === 0;
    }
}
export class StubTree {
    private nodes: Map<string, StubNode> = new Map();
    private trash: StubTrashed[] = [];
    private recents: string[] = [];
    private nextTrashId: number = 1;
    // Nodes
    get(path: string): StubNode {
        bjccovmvpno3hz.instrumentFunction(25);
        const node = this.nodes.get(path);
        if (node === undefined) {
            bjccovmvpno3hz.instrumentBranch(25, 0, true);
            bjccovmvpno3hz.instrumentRegion(25, 1);
            throw new Error(`no item at ${path}`);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(25, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(25, 2);
        return node;
    }
    has(path: string): boolean {
        bjccovmvpno3hz.instrumentFunction(26);
        bjccovmvpno3hz.instrumentRegion(26, 1);
        return path.length === 0 || this.nodes.has(path);
    }
    add(node: StubNode): StubNode {
        bjccovmvpno3hz.instrumentFunction(27);
        bjccovmvpno3hz.instrumentRegion(27, 1);
        node.bytes = utf8Length(node.text);
        this.nodes.set(node.path, node);
        return node;
    }
    /** "Name.md", then "Name (2).md" and so on, unique in the folder. */
    uniqueName(parent: string, name: string): string {
        bjccovmvpno3hz.instrumentFunction(28);
        const ext = extensionOf(name);
        const stem = stemOf(name);
        let candidate = name;
        let n = 2;
        while (this.nodes.has(join(parent, candidate))) {
            bjccovmvpno3hz.instrumentRegion(28, 1);
            candidate = `${stem} (${n})${ext}`;
            n++;
        }
        bjccovmvpno3hz.instrumentRegion(28, 2);
        return candidate;
    }
    newPath(parent: string, name: string): string {
        bjccovmvpno3hz.instrumentFunction(29);
        if (!this.has(parent) || (parent.length > 0 && this.get(parent).kind !== 'folder')) {
            bjccovmvpno3hz.instrumentBranch(29, 0, true);
            bjccovmvpno3hz.instrumentRegion(29, 1);
            throw new Error(`no folder at ${parent}`);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(29, 0, false);
        }
        const clean = name.trim().replace(/[\/\\]/g, '-');
        if (clean.length === 0) {
            bjccovmvpno3hz.instrumentBranch(29, 1, true);
            bjccovmvpno3hz.instrumentRegion(29, 2);
            throw new Error('empty name');
        }
        else {
            bjccovmvpno3hz.instrumentBranch(29, 1, false);
        }
        bjccovmvpno3hz.instrumentRegion(29, 3);
        return join(parent, this.uniqueName(parent, clean));
    }
    notebookNodes(): StubNode[] {
        bjccovmvpno3hz.instrumentFunction(30);
        bjccovmvpno3hz.instrumentRegion(30, 1);
        const list: StubNode[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(31);
            if (n.kind === 'notebook') {
                bjccovmvpno3hz.instrumentBranch(31, 0, true);
                bjccovmvpno3hz.instrumentRegion(31, 1);
                list.push(n);
            }
            else {
                bjccovmvpno3hz.instrumentBranch(31, 0, false);
            }
        });
        return list;
    }
    toItem(node: StubNode): LibraryItem {
        bjccovmvpno3hz.instrumentFunction(32);
        let children = 0;
        let size = node.bytes;
        if (node.kind === 'folder') {
            bjccovmvpno3hz.instrumentBranch(32, 0, true);
            bjccovmvpno3hz.instrumentRegion(32, 1);
            const prefix = node.path + '/';
            this.nodes.forEach((n: StubNode) => {
                bjccovmvpno3hz.instrumentFunction(33);
                if (parentOf(n.path) === node.path) {
                    bjccovmvpno3hz.instrumentBranch(33, 0, true);
                    bjccovmvpno3hz.instrumentRegion(33, 1);
                    children++;
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(33, 0, false);
                }
                if (n.path.startsWith(prefix)) {
                    bjccovmvpno3hz.instrumentBranch(33, 1, true);
                    bjccovmvpno3hz.instrumentRegion(33, 2);
                    size += n.bytes;
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(33, 1, false);
                }
            });
        }
        else {
            bjccovmvpno3hz.instrumentBranch(32, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(32, 2);
        const name = baseName(node.path);
        return {
            path: node.path,
            name: node.kind === 'notebook' ? (bjccovmvpno3hz.instrumentBranch(32, 1, true), node.title) : (bjccovmvpno3hz.instrumentBranch(32, 1, false), (node.kind === 'note' ? (bjccovmvpno3hz.instrumentBranch(32, 2, true), stemOf(name)) : (bjccovmvpno3hz.instrumentBranch(32, 2, false), name))),
            kind: node.kind,
            parent: parentOf(node.path),
            modifiedMs: node.modifiedMs,
            createdMs: node.createdMs,
            size: size,
            childCount: children,
            notebookId: node.kind === 'notebook' ? (bjccovmvpno3hz.instrumentBranch(32, 3, true), node.notebookId) : (bjccovmvpno3hz.instrumentBranch(32, 3, false), undefined)
        };
    }
    // Folders
    listFolder(path: string, sort: SortOrder): LibraryItem[] {
        bjccovmvpno3hz.instrumentFunction(34);
        if (!this.has(path)) {
            bjccovmvpno3hz.instrumentBranch(34, 0, true);
            bjccovmvpno3hz.instrumentRegion(34, 1);
            throw new Error(`no folder at ${path}`);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(34, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(34, 2);
        const items: LibraryItem[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(35);
            if (parentOf(n.path) === path) {
                bjccovmvpno3hz.instrumentBranch(35, 0, true);
                bjccovmvpno3hz.instrumentRegion(35, 1);
                items.push(this.toItem(n));
            }
            else {
                bjccovmvpno3hz.instrumentBranch(35, 0, false);
            }
        });
        return sortItems(items, sort);
    }
    rename(path: string, newName: string): LibraryItem {
        bjccovmvpno3hz.instrumentFunction(36);
        const node = this.get(path);
        let name = newName.trim().replace(/[\/\\]/g, '-');
        if (name.length === 0) {
            bjccovmvpno3hz.instrumentBranch(36, 0, true);
            bjccovmvpno3hz.instrumentRegion(36, 1);
            throw new Error('empty name');
        }
        else {
            bjccovmvpno3hz.instrumentBranch(36, 0, false);
        }
        if (node.kind === 'notebook') {
            bjccovmvpno3hz.instrumentBranch(36, 1, true);
            bjccovmvpno3hz.instrumentRegion(36, 2);
            node.title = name;
            node.modifiedMs = Date.now();
            return this.toItem(node);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(36, 1, false);
        }
        const oldStem = stemOf(baseName(path));
        if (node.kind === 'note') {
            bjccovmvpno3hz.instrumentBranch(36, 2, true);
            bjccovmvpno3hz.instrumentRegion(36, 3);
            name = name + extensionOf(baseName(path));
        }
        else {
            bjccovmvpno3hz.instrumentBranch(36, 2, false);
        }
        const target = join(parentOf(path), name);
        if (target !== path && this.nodes.has(target)) {
            bjccovmvpno3hz.instrumentBranch(36, 3, true);
            bjccovmvpno3hz.instrumentRegion(36, 4);
            throw new Error(`${name} already exists`);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(36, 3, false);
        }
        this.relocate(path, target);
        if (node.kind === 'note') {
            bjccovmvpno3hz.instrumentBranch(36, 4, true);
            bjccovmvpno3hz.instrumentRegion(36, 5);
            this.updateLinks(oldStem, stemOf(name));
        }
        else {
            bjccovmvpno3hz.instrumentBranch(36, 4, false);
        }
        bjccovmvpno3hz.instrumentRegion(36, 6);
        return this.toItem(this.get(target));
    }
    move(path: string, newParent: string): LibraryItem {
        bjccovmvpno3hz.instrumentFunction(37);
        if (newParent === path || newParent.startsWith(path + '/')) {
            bjccovmvpno3hz.instrumentBranch(37, 0, true);
            bjccovmvpno3hz.instrumentRegion(37, 1);
            throw new Error('cannot move a folder into itself');
        }
        else {
            bjccovmvpno3hz.instrumentBranch(37, 0, false);
        }
        if (!this.has(newParent) || (newParent.length > 0 && this.get(newParent).kind !== 'folder')) {
            bjccovmvpno3hz.instrumentBranch(37, 1, true);
            bjccovmvpno3hz.instrumentRegion(37, 2);
            throw new Error(`no folder at ${newParent}`);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(37, 1, false);
        }
        const target = join(newParent, baseName(path));
        if (target === path) {
            bjccovmvpno3hz.instrumentBranch(37, 2, true);
            bjccovmvpno3hz.instrumentRegion(37, 3);
            return this.toItem(this.get(path));
        }
        else {
            bjccovmvpno3hz.instrumentBranch(37, 2, false);
        }
        if (this.nodes.has(target)) {
            bjccovmvpno3hz.instrumentBranch(37, 3, true);
            bjccovmvpno3hz.instrumentRegion(37, 4);
            throw new Error(`${baseName(path)} already exists there`);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(37, 3, false);
        }
        bjccovmvpno3hz.instrumentRegion(37, 5);
        this.relocate(path, target);
        return this.toItem(this.get(target));
    }
    private relocate(from: string, to: string): void {
        bjccovmvpno3hz.instrumentFunction(38);
        const moved: StubNode[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(39);
            if (n.path === from || n.path.startsWith(from + '/')) {
                bjccovmvpno3hz.instrumentBranch(39, 0, true);
                bjccovmvpno3hz.instrumentRegion(39, 1);
                moved.push(n);
            }
            else {
                bjccovmvpno3hz.instrumentBranch(39, 0, false);
            }
        });
        for (const n of moved) {
            bjccovmvpno3hz.instrumentRegion(38, 1);
            this.nodes.delete(n.path);
            n.path = to + n.path.substring(from.length);
            this.nodes.set(n.path, n);
        }
        bjccovmvpno3hz.instrumentRegion(38, 2);
        this.recents = this.recents.map((p: string) => { bjccovmvpno3hz.instrumentFunction(40); return p === from || p.startsWith(from + '/') ? (bjccovmvpno3hz.instrumentBranch(40, 0, true), to + p.substring(from.length)) : (bjccovmvpno3hz.instrumentBranch(40, 0, false), p); });
    }
    /** [[Old]], [[Old|alias]] and [[Old#heading]] become the new name. */
    private updateLinks(oldStem: string, newStem: string): void {
        bjccovmvpno3hz.instrumentFunction(41);
        if (oldStem === newStem) {
            bjccovmvpno3hz.instrumentBranch(41, 0, true);
            bjccovmvpno3hz.instrumentRegion(41, 1);
            return;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(41, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(41, 2);
        const escaped = oldStem.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        const re = new RegExp(`(!?\\[\\[)${escaped}(?=[\\]|#])`, 'gi');
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(42);
            if (n.kind === 'note' && re.test(n.text)) {
                bjccovmvpno3hz.instrumentBranch(42, 0, true);
                bjccovmvpno3hz.instrumentRegion(42, 1);
                re.lastIndex = 0;
                bjccovmvpno3hz.instrumentRegion(41, 4);
                n.text = n.text.replace(re, `$1${newStem}`);
                n.bytes = utf8Length(n.text);
            }
            else {
                bjccovmvpno3hz.instrumentBranch(42, 0, false);
            }
            bjccovmvpno3hz.instrumentRegion(41, 3);
            re.lastIndex = 0;
        });
    }
    // Trash
    trashItem(path: string): TrashEntry {
        bjccovmvpno3hz.instrumentFunction(43);
        bjccovmvpno3hz.instrumentRegion(43, 1);
        const node = this.get(path);
        const nodes: StubNode[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(44);
            if (n.path === path || n.path.startsWith(path + '/')) {
                bjccovmvpno3hz.instrumentBranch(44, 0, true);
                bjccovmvpno3hz.instrumentRegion(44, 1);
                nodes.push(n);
            }
            else {
                bjccovmvpno3hz.instrumentBranch(44, 0, false);
            }
        });
        nodes.forEach((n: StubNode) => { bjccovmvpno3hz.instrumentFunction(45); return this.nodes.delete(n.path); });
        this.recents = this.recents.filter((p: string) => { bjccovmvpno3hz.instrumentFunction(46); return this.nodes.has(p); });
        const item = this.toItem(node);
        const entry: TrashEntry = {
            id: `t${this.nextTrashId++}`,
            name: item.name,
            kind: node.kind,
            originalParent: parentOf(path),
            trashedMs: Date.now(),
            daysLeft: 30
        };
        this.trash.push(new StubTrashed(entry, nodes));
        return entry;
    }
    listTrash(): TrashEntry[] {
        bjccovmvpno3hz.instrumentFunction(47);
        bjccovmvpno3hz.instrumentRegion(47, 1);
        const now = Date.now();
        return this.trash.map((t: StubTrashed): TrashEntry => {
            bjccovmvpno3hz.instrumentFunction(48);
            const e = t.entry;
            bjccovmvpno3hz.instrumentRegion(47, 2);
            return {
                id: e.id,
                name: e.name,
                kind: e.kind,
                originalParent: e.originalParent,
                trashedMs: e.trashedMs,
                daysLeft: Math.max(0, 30 - Math.floor((now - e.trashedMs) / DAY_MS))
            };
        }).sort((a: TrashEntry, b: TrashEntry) => { bjccovmvpno3hz.instrumentFunction(49); return b.trashedMs - a.trashedMs; });
    }
    restoreTrash(id: string): LibraryItem {
        bjccovmvpno3hz.instrumentFunction(50);
        const index = this.trash.findIndex((t: StubTrashed) => { bjccovmvpno3hz.instrumentFunction(51); return t.entry.id === id; });
        if (index < 0) {
            bjccovmvpno3hz.instrumentBranch(50, 0, true);
            bjccovmvpno3hz.instrumentRegion(50, 1);
            throw new Error(`no trash entry ${id}`);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(50, 0, false);
        }
        const t = this.trash[index];
        this.trash.splice(index, 1);
        const root = t.nodes[0];
        const oldPath = root.path;
        let parent = t.entry.originalParent;
        if (!this.has(parent)) {
            bjccovmvpno3hz.instrumentBranch(50, 1, true);
            bjccovmvpno3hz.instrumentRegion(50, 2);
            parent = '';
        }
        else {
            bjccovmvpno3hz.instrumentBranch(50, 1, false);
        }
        const target = join(parent, this.uniqueName(parent, baseName(oldPath)));
        for (const n of t.nodes) {
            bjccovmvpno3hz.instrumentRegion(50, 3);
            n.path = target + n.path.substring(oldPath.length);
            this.nodes.set(n.path, n);
        }
        bjccovmvpno3hz.instrumentRegion(50, 4);
        return this.toItem(this.get(target));
    }
    deleteTrash(id: string): void {
        bjccovmvpno3hz.instrumentFunction(52);
        bjccovmvpno3hz.instrumentRegion(52, 1);
        this.trash = this.trash.filter((t: StubTrashed) => { bjccovmvpno3hz.instrumentFunction(53); return t.entry.id !== id; });
    }
    emptyTrash(): void {
        bjccovmvpno3hz.instrumentFunction(54);
        bjccovmvpno3hz.instrumentRegion(54, 1);
        this.trash = [];
    }
    purgeTrash(retentionDays: number): number {
        bjccovmvpno3hz.instrumentFunction(55);
        bjccovmvpno3hz.instrumentRegion(55, 1);
        const cutoff = Date.now() - retentionDays * DAY_MS;
        const before = this.trash.length;
        this.trash = this.trash.filter((t: StubTrashed) => { bjccovmvpno3hz.instrumentFunction(56); return t.entry.trashedMs > cutoff; });
        return before - this.trash.length;
    }
    // Index, search, recents
    status(): IndexStatus {
        bjccovmvpno3hz.instrumentFunction(57);
        bjccovmvpno3hz.instrumentRegion(57, 1);
        return { indexed: this.nodes.size, total: this.nodes.size, ready: true };
    }
    search(query: string, limit: number): SearchHit[] {
        bjccovmvpno3hz.instrumentFunction(58);
        const q = StubQuery.parse(query);
        const hits: SearchHit[] = [];
        if (q.isEmpty()) {
            bjccovmvpno3hz.instrumentBranch(58, 0, true);
            bjccovmvpno3hz.instrumentRegion(58, 1);
            return hits;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(58, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(58, 2);
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(59);
            if (hits.length >= limit || n.kind === 'folder') {
                bjccovmvpno3hz.instrumentBranch(59, 0, true);
                bjccovmvpno3hz.instrumentRegion(59, 1);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(59, 0, false);
            }
            const item = this.toItem(n);
            const title = item.name.toLowerCase();
            const body = n.text.toLowerCase();
            const all = `${title}\n${body}`;
            if (q.kinds.length > 0 && q.kinds.indexOf(n.kind) < 0) {
                bjccovmvpno3hz.instrumentBranch(59, 1, true);
                bjccovmvpno3hz.instrumentRegion(59, 2);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(59, 1, false);
            }
            if (q.paths.some((p: string) => { bjccovmvpno3hz.instrumentFunction(60); return !n.path.toLowerCase().startsWith(p.replace(/\/$/, '') + '/'); })) {
                bjccovmvpno3hz.instrumentBranch(59, 2, true);
                bjccovmvpno3hz.instrumentRegion(59, 3);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(59, 2, false);
            }
            if (q.titleWords.some((w: string) => { bjccovmvpno3hz.instrumentFunction(61); return title.indexOf(w) < 0; })) {
                bjccovmvpno3hz.instrumentBranch(59, 3, true);
                bjccovmvpno3hz.instrumentRegion(59, 4);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(59, 3, false);
            }
            if (q.words.some((w: string) => { bjccovmvpno3hz.instrumentFunction(62); return all.indexOf(w) < 0; }) || q.excluded.some((w: string) => { bjccovmvpno3hz.instrumentFunction(63); return all.indexOf(w) >= 0; })) {
                bjccovmvpno3hz.instrumentBranch(59, 4, true);
                bjccovmvpno3hz.instrumentRegion(59, 5);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(59, 4, false);
            }
            if (q.tags.length > 0) {
                bjccovmvpno3hz.instrumentBranch(59, 5, true);
                bjccovmvpno3hz.instrumentRegion(59, 6);
                const tags = stubTagsOf(n.text);
                if (!q.tags.every((t: string) => { bjccovmvpno3hz.instrumentFunction(64); return tags.some((x: string) => { bjccovmvpno3hz.instrumentFunction(65); return x === t || x.startsWith(t + '/'); }); })) {
                    bjccovmvpno3hz.instrumentBranch(59, 6, true);
                    bjccovmvpno3hz.instrumentRegion(59, 7);
                    return;
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(59, 6, false);
                }
            }
            else {
                bjccovmvpno3hz.instrumentBranch(59, 5, false);
            }
            bjccovmvpno3hz.instrumentRegion(58, 3);
            hits.push(snippetHit(item, n.text, q.words));
        });
        return hits;
    }
    quickSwitch(query: string, limit: number): LibraryItem[] {
        bjccovmvpno3hz.instrumentFunction(66);
        const q = query.trim().toLowerCase();
        if (q.length === 0) {
            bjccovmvpno3hz.instrumentBranch(66, 0, true);
            bjccovmvpno3hz.instrumentRegion(66, 1);
            return this.recent(limit);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(66, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(66, 2);
        const scored: ScoredItem[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(67);
            if (n.kind === 'folder') {
                bjccovmvpno3hz.instrumentBranch(67, 0, true);
                bjccovmvpno3hz.instrumentRegion(67, 1);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(67, 0, false);
            }
            const item = this.toItem(n);
            const score = fuzzyScore(item.name.toLowerCase(), q);
            if (score > 0) {
                bjccovmvpno3hz.instrumentBranch(67, 1, true);
                bjccovmvpno3hz.instrumentRegion(67, 2);
                const recentBonus = this.recents.indexOf(n.path) >= 0 ? (bjccovmvpno3hz.instrumentBranch(67, 2, true), 5) : (bjccovmvpno3hz.instrumentBranch(67, 2, false), 0);
                bjccovmvpno3hz.instrumentRegion(66, 3);
                scored.push(new ScoredItem(item, score + recentBonus));
            }
            else {
                bjccovmvpno3hz.instrumentBranch(67, 1, false);
            }
        });
        scored.sort((a: ScoredItem, b: ScoredItem) => { bjccovmvpno3hz.instrumentFunction(68); return b.score - a.score || naturalCompare(a.item.name, b.item.name); });
        return scored.slice(0, limit).map((s: ScoredItem) => { bjccovmvpno3hz.instrumentFunction(69); return s.item; });
    }
    markOpened(path: string): void {
        bjccovmvpno3hz.instrumentFunction(70);
        bjccovmvpno3hz.instrumentRegion(70, 1);
        this.recents = [path].concat(this.recents.filter((p: string) => { bjccovmvpno3hz.instrumentFunction(71); return p !== path; })).slice(0, RECENT_MAX);
    }
    recent(limit: number): LibraryItem[] {
        bjccovmvpno3hz.instrumentFunction(72);
        bjccovmvpno3hz.instrumentRegion(72, 1);
        return this.recents.filter((p: string) => { bjccovmvpno3hz.instrumentFunction(73); return this.nodes.has(p); }).slice(0, limit)
            .map((p: string) => { bjccovmvpno3hz.instrumentFunction(74); return this.toItem(this.get(p)); });
    }
    // Links and tags
    resolveLink(target: string, fromPath: string): string | undefined {
        bjccovmvpno3hz.instrumentFunction(75);
        let t = target.split('|')[0].split('#')[0].trim();
        if (t.length === 0) {
            bjccovmvpno3hz.instrumentBranch(75, 0, true);
            bjccovmvpno3hz.instrumentRegion(75, 1);
            return fromPath;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(75, 0, false);
        }
        t = t.normalize('NFC');
        const lower = t.toLowerCase();
        const candidates: StubNode[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(76);
            if (n.kind === 'folder') {
                bjccovmvpno3hz.instrumentBranch(76, 0, true);
                bjccovmvpno3hz.instrumentRegion(76, 1);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(76, 0, false);
            }
            const p = n.path.toLowerCase();
            if (lower.indexOf('/') >= 0) {
                bjccovmvpno3hz.instrumentBranch(76, 1, true);
                bjccovmvpno3hz.instrumentRegion(76, 2);
                if (p === lower || p === `${lower}.md` || p.endsWith(`/${lower}`) || p.endsWith(`/${lower}.md`)) {
                    bjccovmvpno3hz.instrumentBranch(76, 2, true);
                    bjccovmvpno3hz.instrumentRegion(76, 4);
                    candidates.push(n);
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(76, 2, false);
                }
            }
            else {
                bjccovmvpno3hz.instrumentBranch(76, 1, false);
                bjccovmvpno3hz.instrumentRegion(76, 3);
                const name = baseName(p);
                if (name === `${lower}.md` || (n.kind !== 'note' && name === lower) ||
                    (n.kind === 'notebook' && n.title.toLowerCase() === lower)) {
                    bjccovmvpno3hz.instrumentBranch(76, 3, true);
                    bjccovmvpno3hz.instrumentRegion(76, 5);
                    candidates.push(n);
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(76, 3, false);
                }
            }
        });
        if (candidates.length === 0) {
            bjccovmvpno3hz.instrumentBranch(75, 1, true);
            bjccovmvpno3hz.instrumentRegion(75, 2);
            return undefined;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(75, 1, false);
        }
        bjccovmvpno3hz.instrumentRegion(75, 3);
        const folder = parentOf(fromPath);
        candidates.sort((a: StubNode, b: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(77);
            const sameA = parentOf(a.path) === folder ? (bjccovmvpno3hz.instrumentBranch(77, 0, true), 0) : (bjccovmvpno3hz.instrumentBranch(77, 0, false), 1);
            bjccovmvpno3hz.instrumentRegion(75, 4);
            const sameB = parentOf(b.path) === folder ? (bjccovmvpno3hz.instrumentBranch(77, 1, true), 0) : (bjccovmvpno3hz.instrumentBranch(77, 1, false), 1);
            return sameA - sameB || a.path.length - b.path.length || naturalCompare(a.path, b.path);
        });
        return candidates[0].path;
    }
    backlinks(path: string): LinkRef[] {
        bjccovmvpno3hz.instrumentFunction(78);
        bjccovmvpno3hz.instrumentRegion(78, 1);
        const refs: LinkRef[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(79);
            if (n.kind !== 'note' || n.path === path) {
                bjccovmvpno3hz.instrumentBranch(79, 0, true);
                bjccovmvpno3hz.instrumentRegion(79, 1);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(79, 0, false);
            }
            bjccovmvpno3hz.instrumentRegion(78, 2);
            const lines = n.text.split('\n');
            lines.forEach((line: string, i: number) => {
                bjccovmvpno3hz.instrumentFunction(80);
                const re = /\[\[([^\]]+)\]\]/g;
                let m = re.exec(line);
                while (m !== null) {
                    bjccovmvpno3hz.instrumentRegion(80, 1);
                    if (this.resolveLink(m[1], n.path) === path) {
                        bjccovmvpno3hz.instrumentBranch(80, 0, true);
                        bjccovmvpno3hz.instrumentRegion(80, 2);
                        refs.push(linkRef(n, i, line));
                        bjccovmvpno3hz.instrumentRegion(78, 4);
                        break;
                    }
                    else {
                        bjccovmvpno3hz.instrumentBranch(80, 0, false);
                    }
                    bjccovmvpno3hz.instrumentRegion(78, 3);
                    m = re.exec(line);
                }
            });
        });
        return refs;
    }
    unlinkedMentions(path: string): LinkRef[] {
        bjccovmvpno3hz.instrumentFunction(81);
        const refs: LinkRef[] = [];
        const title = this.toItem(this.get(path)).name;
        if (title.length < 3 || /^[0-9]+$/.test(title)) {
            bjccovmvpno3hz.instrumentBranch(81, 0, true);
            bjccovmvpno3hz.instrumentRegion(81, 1);
            return refs;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(81, 0, false);
        }
        bjccovmvpno3hz.instrumentRegion(81, 2);
        const needle = title.toLowerCase();
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(82);
            if (n.kind !== 'note' || n.path === path) {
                bjccovmvpno3hz.instrumentBranch(82, 0, true);
                bjccovmvpno3hz.instrumentRegion(82, 1);
                return;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(82, 0, false);
            }
            bjccovmvpno3hz.instrumentRegion(81, 3);
            n.text.split('\n').forEach((line: string, i: number) => {
                bjccovmvpno3hz.instrumentFunction(83);
                const bare = line.replace(/\[\[[^\]]*\]\]/g, ' ').replace(/`[^`]*`/g, ' ').toLowerCase();
                const at = bare.indexOf(needle);
                if (at >= 0 && isWordEdge(bare, at - 1) && isWordEdge(bare, at + needle.length)) {
                    bjccovmvpno3hz.instrumentBranch(83, 0, true);
                    bjccovmvpno3hz.instrumentRegion(83, 1);
                    refs.push(linkRef(n, i, line));
                }
                else {
                    bjccovmvpno3hz.instrumentBranch(83, 0, false);
                }
            });
        });
        return refs;
    }
    tags(): TagCount[] {
        bjccovmvpno3hz.instrumentFunction(84);
        bjccovmvpno3hz.instrumentRegion(84, 1);
        const counts: Map<string, number> = new Map();
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(85);
            if (n.kind === 'note') {
                bjccovmvpno3hz.instrumentBranch(85, 0, true);
                bjccovmvpno3hz.instrumentRegion(85, 1);
                stubTagsOf(n.text).forEach((t: string) => { bjccovmvpno3hz.instrumentFunction(86); return counts.set(t, (counts.get(t) ?? 0) + 1); });
            }
            else {
                bjccovmvpno3hz.instrumentBranch(85, 0, false);
            }
        });
        const list: TagCount[] = [];
        counts.forEach((count: number, tag: string) => { bjccovmvpno3hz.instrumentFunction(87); return list.push({ tag: tag, count: count }); });
        return list.sort((a: TagCount, b: TagCount) => { bjccovmvpno3hz.instrumentFunction(88); return naturalCompare(a.tag, b.tag); });
    }
    itemsWithTag(tag: string): LibraryItem[] {
        bjccovmvpno3hz.instrumentFunction(89);
        bjccovmvpno3hz.instrumentRegion(89, 1);
        const want = tag.replace(/^#/, '').toLowerCase();
        const items: LibraryItem[] = [];
        this.nodes.forEach((n: StubNode) => {
            bjccovmvpno3hz.instrumentFunction(90);
            if (n.kind === 'note' && stubTagsOf(n.text).some((t: string) => { bjccovmvpno3hz.instrumentFunction(91); return t === want || t.startsWith(want + '/'); })) {
                bjccovmvpno3hz.instrumentBranch(90, 0, true);
                bjccovmvpno3hz.instrumentRegion(90, 1);
                items.push(this.toItem(n));
            }
            else {
                bjccovmvpno3hz.instrumentBranch(90, 0, false);
            }
        });
        return items.sort((a: LibraryItem, b: LibraryItem) => { bjccovmvpno3hz.instrumentFunction(92); return naturalCompare(a.name, b.name); });
    }
}
class ScoredItem {
    item: LibraryItem;
    score: number;
    constructor(item: LibraryItem, score: number) {
        bjccovmvpno3hz.instrumentFunction(93);
        bjccovmvpno3hz.instrumentRegion(93, 1);
        this.item = item;
        this.score = score;
    }
}
function isWordEdge(s: string, i: number): boolean {
    bjccovmvpno3hz.instrumentFunction(94);
    bjccovmvpno3hz.instrumentRegion(94, 1);
    return i < 0 || i >= s.length || /[\s.,;:!?()\[\]"'-]/.test(s.charAt(i));
}
function linkRef(n: StubNode, line: number, context: string): LinkRef {
    bjccovmvpno3hz.instrumentFunction(95);
    bjccovmvpno3hz.instrumentRegion(95, 1);
    return { sourcePath: n.path, sourceTitle: stemOf(baseName(n.path)), line: line, context: context };
}
/** Subsequence match: consecutive and word-start characters score higher; 0 is no match. */
export function fuzzyScore(name: string, query: string): number {
    bjccovmvpno3hz.instrumentFunction(96);
    let score = 0;
    let at = 0;
    let last = -2;
    for (let i = 0; i < query.length; i++) {
        bjccovmvpno3hz.instrumentRegion(96, 1);
        const c = query.charAt(i);
        if (c === ' ') {
            bjccovmvpno3hz.instrumentBranch(96, 0, true);
            bjccovmvpno3hz.instrumentRegion(96, 2);
            continue;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(96, 0, false);
        }
        const found = name.indexOf(c, at);
        if (found < 0) {
            bjccovmvpno3hz.instrumentBranch(96, 1, true);
            bjccovmvpno3hz.instrumentRegion(96, 3);
            return 0;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(96, 1, false);
        }
        score += 1;
        if (found === last + 1) {
            bjccovmvpno3hz.instrumentBranch(96, 2, true);
            bjccovmvpno3hz.instrumentRegion(96, 4);
            score += 2;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(96, 2, false);
        }
        if (found === 0 || name.charAt(found - 1) === ' ') {
            bjccovmvpno3hz.instrumentBranch(96, 3, true);
            bjccovmvpno3hz.instrumentRegion(96, 5);
            score += 3;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(96, 3, false);
        }
        bjccovmvpno3hz.instrumentRegion(96, 8);
        last = found;
        at = found + 1;
    }
    if (name.startsWith(query)) {
        bjccovmvpno3hz.instrumentBranch(96, 4, true);
        bjccovmvpno3hz.instrumentRegion(96, 6);
        score += 10;
    }
    else {
        bjccovmvpno3hz.instrumentBranch(96, 4, false);
    }
    bjccovmvpno3hz.instrumentRegion(96, 7);
    return score;
}
function snippetHit(item: LibraryItem, text: string, words: string[]): SearchHit {
    bjccovmvpno3hz.instrumentFunction(97);
    const lines = text.split('\n');
    let line = 0;
    let snippet = lines.length > 0 ? (bjccovmvpno3hz.instrumentBranch(97, 0, true), lines[0]) : (bjccovmvpno3hz.instrumentBranch(97, 0, false), '');
    for (let i = 0; i < lines.length && words.length > 0; i++) {
        bjccovmvpno3hz.instrumentRegion(97, 1);
        const lower = lines[i].toLowerCase();
        if (words.some((w: string) => { bjccovmvpno3hz.instrumentFunction(98); return lower.indexOf(w) >= 0; })) {
            bjccovmvpno3hz.instrumentBranch(97, 1, true);
            bjccovmvpno3hz.instrumentRegion(97, 2);
            line = i;
            snippet = lines[i];
            break;
        }
        else {
            bjccovmvpno3hz.instrumentBranch(97, 1, false);
        }
    }
    if (snippet.length > 160) {
        bjccovmvpno3hz.instrumentBranch(97, 2, true);
        bjccovmvpno3hz.instrumentRegion(97, 3);
        snippet = snippet.substring(0, 160) + '…';
    }
    else {
        bjccovmvpno3hz.instrumentBranch(97, 2, false);
    }
    for (const w of words) {
        bjccovmvpno3hz.instrumentRegion(97, 4);
        const at = snippet.toLowerCase().indexOf(w);
        if (at >= 0 && w.length > 0) {
            bjccovmvpno3hz.instrumentBranch(97, 3, true);
            bjccovmvpno3hz.instrumentRegion(97, 5);
            snippet = snippet.substring(0, at) + MARK_START + snippet.substring(at, at + w.length) + MARK_END +
                snippet.substring(at + w.length);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(97, 3, false);
        }
    }
    bjccovmvpno3hz.instrumentRegion(97, 6);
    return { path: item.path, title: item.name, kind: item.kind, snippet: snippet, line: line };
}
/** Sorts like the core: folders first when asked, then the field, natural order for names. */
export function sortItems(items: LibraryItem[], sort: SortOrder): LibraryItem[] {
    bjccovmvpno3hz.instrumentFunction(99);
    bjccovmvpno3hz.instrumentRegion(99, 1);
    const dir = sort.ascending ? (bjccovmvpno3hz.instrumentBranch(99, 0, true), 1) : (bjccovmvpno3hz.instrumentBranch(99, 0, false), -1);
    return items.sort((a: LibraryItem, b: LibraryItem) => {
        bjccovmvpno3hz.instrumentFunction(100);
        if (sort.foldersFirst) {
            bjccovmvpno3hz.instrumentBranch(100, 0, true);
            bjccovmvpno3hz.instrumentRegion(100, 1);
            const fa = a.kind === 'folder' ? (bjccovmvpno3hz.instrumentBranch(100, 1, true), 0) : (bjccovmvpno3hz.instrumentBranch(100, 1, false), 1);
            const fb = b.kind === 'folder' ? (bjccovmvpno3hz.instrumentBranch(100, 2, true), 0) : (bjccovmvpno3hz.instrumentBranch(100, 2, false), 1);
            if (fa !== fb) {
                bjccovmvpno3hz.instrumentBranch(100, 3, true);
                bjccovmvpno3hz.instrumentRegion(100, 2);
                return fa - fb;
            }
            else {
                bjccovmvpno3hz.instrumentBranch(100, 3, false);
            }
        }
        else {
            bjccovmvpno3hz.instrumentBranch(100, 0, false);
        }
        let c = 0;
        switch (sort.field) {
            case 'modified':
                bjccovmvpno3hz.instrumentBranch(100, 4, true);
                bjccovmvpno3hz.instrumentRegion(100, 3);
                c = a.modifiedMs - b.modifiedMs;
                break;
            case 'created':
                bjccovmvpno3hz.instrumentBranch(100, 5, true);
                bjccovmvpno3hz.instrumentRegion(100, 4);
                c = a.createdMs - b.createdMs;
                break;
            case 'size':
                bjccovmvpno3hz.instrumentBranch(100, 6, true);
                bjccovmvpno3hz.instrumentRegion(100, 5);
                c = a.size - b.size;
                break;
            case 'kind':
                bjccovmvpno3hz.instrumentBranch(100, 7, true);
                bjccovmvpno3hz.instrumentRegion(100, 6);
                c = kindRank(a.kind) - kindRank(b.kind);
                break;
            default:
                bjccovmvpno3hz.instrumentBranch(100, 8, true);
                bjccovmvpno3hz.instrumentRegion(100, 7);
                c = 0;
        }
        if (c === 0) {
            bjccovmvpno3hz.instrumentBranch(100, 9, true);
            bjccovmvpno3hz.instrumentRegion(100, 8);
            c = naturalCompare(a.name, b.name);
        }
        else {
            bjccovmvpno3hz.instrumentBranch(100, 9, false);
        }
        bjccovmvpno3hz.instrumentRegion(99, 2);
        return c * dir;
    });
}
