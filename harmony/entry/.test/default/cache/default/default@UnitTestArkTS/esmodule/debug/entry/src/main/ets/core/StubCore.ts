import type { Affine, ChangeKind, DeviceInfo, Handoff, IndexStatus, InkLibrary, InkNote, InkNotebook, InkPage, InkPoint, JoinPending, LibraryChange, LibraryItem, LibraryObserver, LinkRef, NotebookSummary, PageChange, PageSummary, PairingOffer, PairingRequest, PenPreset, Rect, SearchHit, SortOrder, StrokeStyle, StrokeView, SyncStatus, TagCount, TrashEntry } from "@normalized:Y&&&libinkstead_ohos.so&";
import { applyAffine, distanceToSegment, pointInPolygon } from "@normalized:N&&&entry/src/main/ets/editor/InkGeometry&";
import { baseName, StubNode, StubNote, StubTree } from "@normalized:N&&&entry/src/main/ets/core/StubTree&";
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
let bjccovmvpno3dw = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/core/StubCore.ets", hash: "e70b9517c75e48433afccc67b98c177c9e237ae124d0c12929207f4461f68f70", lineCnt: 964, count: 0, projectPath: "", functions: { 0: { name: "newId", count: 0, regions: { 0: { startLoc: { line: 47, col: 1 }, endLoc: { line: 50, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 48, col: 3 }, endLoc: { line: 50, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 0 }, 1: { name: "stubOpacity", count: 0, regions: { 0: { startLoc: { line: 53, col: 1 }, endLoc: { line: 58, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 54, col: 31 }, endLoc: { line: 56, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 57, col: 3 }, endLoc: { line: 58, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 54, col: 7 }, endLoc: { line: 54, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 57, col: 10 }, endLoc: { line: 57, col: 37 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 1 }, 2: { name: "halfWidth", count: 0, regions: { 0: { startLoc: { line: 61, col: 1 }, endLoc: { line: 73, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 64, col: 5 }, endLoc: { line: 65, col: 30 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 66, col: 5 }, endLoc: { line: 67, col: 56 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 68, col: 5 }, endLoc: { line: 69, col: 55 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 70, col: 5 }, endLoc: { line: 71, col: 56 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 62, col: 20 }, endLoc: { line: 62, col: 79 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 64, col: 10 }, endLoc: { line: 64, col: 23 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4 }, ignored: 0 }, 2: { startLoc: { line: 66, col: 10 }, endLoc: { line: 66, col: 20 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4 }, ignored: 0 }, 3: { startLoc: { line: 68, col: 10 }, endLoc: { line: 68, col: 18 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4 }, ignored: 0 }, 4: { startLoc: { line: 70, col: 5 }, endLoc: { line: 70, col: 5 }, trueCount: 0, falseCount: 0, group: { 0: 1, 1: 2, 2: 3, 3: 4 }, ignored: 0 } }, ignored: 0, index: 2 }, 3: { name: "stubOutline", count: 0, regions: { 0: { startLoc: { line: 76, col: 1 }, endLoc: { line: 115, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 78, col: 28 }, endLoc: { line: 80, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 81, col: 28 }, endLoc: { line: 88, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 83, col: 5 }, endLoc: { line: 86, col: 6 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 91, col: 3 }, endLoc: { line: 107, col: 4 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 97, col: 21 }, endLoc: { line: 100, col: 6 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 100, col: 12 }, endLoc: { line: 103, col: 6 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 108, col: 3 }, endLoc: { line: 110, col: 4 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 111, col: 3 }, endLoc: { line: 113, col: 4 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 114, col: 3 }, endLoc: { line: 115, col: 2 }, count: 0, ignored: 0 }, 10: { startLoc: { line: 87, col: 5 }, endLoc: { line: 88, col: 4 }, count: 0, ignored: 0 }, 11: { startLoc: { line: 104, col: 5 }, endLoc: { line: 107, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 78, col: 7 }, endLoc: { line: 78, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 81, col: 7 }, endLoc: { line: 81, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 97, col: 9 }, endLoc: { line: 97, col: 19 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 3 }, 4: { name: "boundsOf", count: 0, regions: { 0: { startLoc: { line: 117, col: 1 }, endLoc: { line: 132, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 118, col: 28 }, endLoc: { line: 120, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 125, col: 3 }, endLoc: { line: 130, col: 4 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 131, col: 3 }, endLoc: { line: 132, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 118, col: 7 }, endLoc: { line: 118, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 4 }, 5: { name: "StubStroke.constructor", count: 0, regions: { 0: { startLoc: { line: 139, col: 3 }, endLoc: { line: 143, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 140, col: 5 }, endLoc: { line: 143, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 5 }, 6: { name: "StubStroke.view", count: 0, regions: { 0: { startLoc: { line: 145, col: 3 }, endLoc: { line: 153, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 146, col: 5 }, endLoc: { line: 153, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 6 }, 7: { name: "StubPageData.constructor", count: 0, regions: { 0: { startLoc: { line: 169, col: 3 }, endLoc: { line: 172, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 170, col: 5 }, endLoc: { line: 172, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 7 }, 8: { name: "changeOf", count: 0, regions: { 0: { startLoc: { line: 175, col: 1 }, endLoc: { line: 182, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 176, col: 3 }, endLoc: { line: 182, col: 2 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 176, col: 19 }, endLoc: { line: 176, col: 54 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 177, col: 17 }, endLoc: { line: 177, col: 52 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 8 }, 9: { name: "anonymous_0", count: 0, regions: { 0: { startLoc: { line: 179, col: 22 }, endLoc: { line: 179, col: 49 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 9 }, 10: { name: "anonymous_1", count: 0, regions: { 0: { startLoc: { line: 180, col: 26 }, endLoc: { line: 180, col: 49 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 10 }, 11: { name: "StubPage.constructor", count: 0, regions: { 0: { startLoc: { line: 190, col: 3 }, endLoc: { line: 193, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 191, col: 5 }, endLoc: { line: 193, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 11 }, 12: { name: "StubPage.summary", count: 0, regions: { 0: { startLoc: { line: 195, col: 3 }, endLoc: { line: 197, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 196, col: 5 }, endLoc: { line: 197, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 12 }, 13: { name: "StubPage.strokes", count: 0, regions: { 0: { startLoc: { line: 199, col: 3 }, endLoc: { line: 201, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 200, col: 5 }, endLoc: { line: 201, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 13 }, 14: { name: "anonymous_2", count: 0, regions: { 0: { startLoc: { line: 200, col: 34 }, endLoc: { line: 200, col: 61 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 14 }, 15: { name: "StubPage.addStroke", count: 0, regions: { 0: { startLoc: { line: 203, col: 3 }, endLoc: { line: 209, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 204, col: 5 }, endLoc: { line: 209, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 15 }, 16: { name: "StubPage.eraseStrokesAt", count: 0, regions: { 0: { startLoc: { line: 211, col: 3 }, endLoc: { line: 219, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 213, col: 5 }, endLoc: { line: 217, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 214, col: 62 }, endLoc: { line: 216, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 218, col: 5 }, endLoc: { line: 219, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 214, col: 11 }, endLoc: { line: 214, col: 60 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 16 }, 17: { name: "StubPage.erasePartial", count: 0, regions: { 0: { startLoc: { line: 221, col: 3 }, endLoc: { line: 245, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 223, col: 5 }, endLoc: { line: 243, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 225, col: 42 }, endLoc: { line: 227, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 230, col: 7 }, endLoc: { line: 239, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 231, col: 40 }, endLoc: { line: 236, col: 10 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 236, col: 16 }, endLoc: { line: 238, col: 10 }, count: 0, ignored: 0 }, 6: { startLoc: { line: 232, col: 31 }, endLoc: { line: 234, col: 12 }, count: 0, ignored: 0 }, 7: { startLoc: { line: 240, col: 27 }, endLoc: { line: 242, col: 8 }, count: 0, ignored: 0 }, 8: { startLoc: { line: 244, col: 5 }, endLoc: { line: 245, col: 4 }, count: 0, ignored: 0 }, 9: { startLoc: { line: 235, col: 11 }, endLoc: { line: 236, col: 10 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 225, col: 11 }, endLoc: { line: 225, col: 40 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 231, col: 13 }, endLoc: { line: 231, col: 38 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 232, col: 15 }, endLoc: { line: 232, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 240, col: 11 }, endLoc: { line: 240, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 17 }, 18: { name: "StubPage.selectLasso", count: 0, regions: { 0: { startLoc: { line: 247, col: 3 }, endLoc: { line: 261, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 249, col: 5 }, endLoc: { line: 259, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 251, col: 7 }, endLoc: { line: 255, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 252, col: 48 }, endLoc: { line: 254, col: 10 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 256, col: 67 }, endLoc: { line: 258, col: 8 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 260, col: 5 }, endLoc: { line: 261, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 252, col: 13 }, endLoc: { line: 252, col: 46 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 256, col: 11 }, endLoc: { line: 256, col: 65 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 18 }, 19: { name: "StubPage.transform", count: 0, regions: { 0: { startLoc: { line: 263, col: 3 }, endLoc: { line: 286, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 265, col: 5 }, endLoc: { line: 284, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 266, col: 34 }, endLoc: { line: 268, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 285, col: 5 }, endLoc: { line: 286, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 269, col: 7 }, endLoc: { line: 284, col: 6 }, count: 0, ignored: 0 }, 5: { startLoc: { line: 272, col: 9 }, endLoc: { line: 280, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 266, col: 11 }, endLoc: { line: 266, col: 32 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 19 }, 20: { name: "anonymous_3", count: 0, regions: { 0: { startLoc: { line: 270, col: 34 }, endLoc: { line: 280, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 20 }, 21: { name: "StubPage.delete", count: 0, regions: { 0: { startLoc: { line: 288, col: 3 }, endLoc: { line: 296, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 290, col: 5 }, endLoc: { line: 294, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 291, col: 35 }, endLoc: { line: 293, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 295, col: 5 }, endLoc: { line: 296, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 291, col: 11 }, endLoc: { line: 291, col: 33 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 21 }, 22: { name: "StubPage.undo", count: 0, regions: { 0: { startLoc: { line: 298, col: 3 }, endLoc: { line: 306, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 300, col: 29 }, endLoc: { line: 302, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 303, col: 5 }, endLoc: { line: 306, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 300, col: 9 }, endLoc: { line: 300, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 22 }, 23: { name: "StubPage.redo", count: 0, regions: { 0: { startLoc: { line: 308, col: 3 }, endLoc: { line: 316, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 310, col: 29 }, endLoc: { line: 312, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 313, col: 5 }, endLoc: { line: 316, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 310, col: 9 }, endLoc: { line: 310, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 23 }, 24: { name: "StubPage.canUndo", count: 0, regions: { 0: { startLoc: { line: 318, col: 3 }, endLoc: { line: 320, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 319, col: 5 }, endLoc: { line: 320, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 24 }, 25: { name: "StubPage.canRedo", count: 0, regions: { 0: { startLoc: { line: 322, col: 3 }, endLoc: { line: 324, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 323, col: 5 }, endLoc: { line: 324, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 25 }, 26: { name: "StubPage.save", count: 0, regions: { 0: { startLoc: { line: 326, col: 3 }, endLoc: { line: 328, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 26 }, 27: { name: "StubPage.takeRemoteChange", count: 0, regions: { 0: { startLoc: { line: 331, col: 3 }, endLoc: { line: 333, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 332, col: 5 }, endLoc: { line: 333, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 27 }, 28: { name: "StubPage.commit", count: 0, regions: { 0: { startLoc: { line: 335, col: 3 }, endLoc: { line: 343, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 336, col: 63 }, endLoc: { line: 338, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 339, col: 5 }, endLoc: { line: 343, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 336, col: 9 }, endLoc: { line: 336, col: 61 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 28 }, 29: { name: "StubPage.apply", count: 0, regions: { 0: { startLoc: { line: 345, col: 3 }, endLoc: { line: 359, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 349, col: 29 }, endLoc: { line: 354, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 351, col: 23 }, endLoc: { line: 353, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 355, col: 5 }, endLoc: { line: 359, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 346, col: 21 }, endLoc: { line: 346, col: 56 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 347, col: 19 }, endLoc: { line: 347, col: 54 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 349, col: 9 }, endLoc: { line: 349, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 3: { startLoc: { line: 351, col: 11 }, endLoc: { line: 351, col: 21 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 29 }, 30: { name: "anonymous_4", count: 0, regions: { 0: { startLoc: { line: 355, col: 43 }, endLoc: { line: 355, col: 84 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 30 }, 31: { name: "StubPage.touches", count: 0, regions: { 0: { startLoc: { line: 361, col: 3 }, endLoc: { line: 368, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 362, col: 5 }, endLoc: { line: 366, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 363, col: 38 }, endLoc: { line: 365, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 367, col: 5 }, endLoc: { line: 368, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 363, col: 11 }, endLoc: { line: 363, col: 36 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 31 }, 32: { name: "StubPage.near", count: 0, regions: { 0: { startLoc: { line: 370, col: 3 }, endLoc: { line: 380, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 371, col: 28 }, endLoc: { line: 373, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 374, col: 5 }, endLoc: { line: 378, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 375, col: 101 }, endLoc: { line: 377, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 379, col: 5 }, endLoc: { line: 380, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 371, col: 9 }, endLoc: { line: 371, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 375, col: 11 }, endLoc: { line: 375, col: 99 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 32 }, 33: { name: "StubNotebook.constructor", count: 0, regions: { 0: { startLoc: { line: 388, col: 3 }, endLoc: { line: 392, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 389, col: 5 }, endLoc: { line: 392, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 33 }, 34: { name: "StubNotebook.id", count: 0, regions: { 0: { startLoc: { line: 394, col: 3 }, endLoc: { line: 396, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 395, col: 5 }, endLoc: { line: 396, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 34 }, 35: { name: "StubNotebook.title", count: 0, regions: { 0: { startLoc: { line: 398, col: 3 }, endLoc: { line: 400, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 399, col: 5 }, endLoc: { line: 400, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 35 }, 36: { name: "StubNotebook.setTitle", count: 0, regions: { 0: { startLoc: { line: 402, col: 3 }, endLoc: { line: 404, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 403, col: 5 }, endLoc: { line: 404, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 36 }, 37: { name: "StubNotebook.pages", count: 0, regions: { 0: { startLoc: { line: 406, col: 3 }, endLoc: { line: 408, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 407, col: 5 }, endLoc: { line: 408, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 37 }, 38: { name: "anonymous_5", count: 0, regions: { 0: { startLoc: { line: 407, col: 26 }, endLoc: { line: 407, col: 64 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 38 }, 39: { name: "StubNotebook.addPage", count: 0, regions: { 0: { startLoc: { line: 410, col: 3 }, endLoc: { line: 415, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 411, col: 5 }, endLoc: { line: 415, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 39 }, 40: { name: "StubNotebook.movePage", count: 0, regions: { 0: { startLoc: { line: 417, col: 3 }, endLoc: { line: 423, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 418, col: 47 }, endLoc: { line: 420, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 421, col: 5 }, endLoc: { line: 423, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 418, col: 9 }, endLoc: { line: 418, col: 45 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 40 }, 41: { name: "StubNotebook.duplicatePage", count: 0, regions: { 0: { startLoc: { line: 425, col: 3 }, endLoc: { line: 432, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 426, col: 5 }, endLoc: { line: 432, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 41 }, 42: { name: "anonymous_6", count: 0, regions: { 0: { startLoc: { line: 429, col: 39 }, endLoc: { line: 429, col: 111 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 42 }, 43: { name: "StubNotebook.deletePage", count: 0, regions: { 0: { startLoc: { line: 434, col: 3 }, endLoc: { line: 439, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 436, col: 33 }, endLoc: { line: 438, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 436, col: 9 }, endLoc: { line: 436, col: 31 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 43 }, 44: { name: "StubNotebook.setTemplate", count: 0, regions: { 0: { startLoc: { line: 441, col: 3 }, endLoc: { line: 443, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 442, col: 5 }, endLoc: { line: 443, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 44 }, 45: { name: "StubNotebook.setBookmark", count: 0, regions: { 0: { startLoc: { line: 445, col: 3 }, endLoc: { line: 447, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 446, col: 5 }, endLoc: { line: 447, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 45 }, 46: { name: "StubNotebook.openPage", count: 0, regions: { 0: { startLoc: { line: 449, col: 3 }, endLoc: { line: 451, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 450, col: 5 }, endLoc: { line: 451, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 46 }, 47: { name: "StubNotebook.pageSvg", count: 0, regions: { 0: { startLoc: { line: 453, col: 3 }, endLoc: { line: 466, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 454, col: 5 }, endLoc: { line: 466, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 461, col: 7 }, endLoc: { line: 463, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 47 }, 48: { name: "anonymous_7", count: 0, regions: { 0: { startLoc: { line: 455, col: 36 }, endLoc: { line: 463, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 458, col: 7 }, endLoc: { line: 460, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 459, col: 17 }, endLoc: { line: 459, col: 36 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 48 }, 49: { name: "StubNotebook.summaryOf", count: 0, regions: { 0: { startLoc: { line: 468, col: 3 }, endLoc: { line: 478, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 469, col: 5 }, endLoc: { line: 478, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 49 }, 50: { name: "StubNotebook.indexOf", count: 0, regions: { 0: { startLoc: { line: 480, col: 3 }, endLoc: { line: 486, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 482, col: 20 }, endLoc: { line: 484, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 485, col: 5 }, endLoc: { line: 486, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 482, col: 9 }, endLoc: { line: 482, col: 18 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 50 }, 51: { name: "anonymous_8", count: 0, regions: { 0: { startLoc: { line: 481, col: 39 }, endLoc: { line: 481, col: 75 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 51 }, 52: { name: "stubCode", count: 0, regions: { 0: { startLoc: { line: 493, col: 1 }, endLoc: { line: 503, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 495, col: 3 }, endLoc: { line: 501, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 497, col: 5 }, endLoc: { line: 499, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 502, col: 3 }, endLoc: { line: 503, col: 2 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 500, col: 5 }, endLoc: { line: 501, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 52 }, 53: { name: "stubConfirmCode", count: 0, regions: { 0: { startLoc: { line: 515, col: 1 }, endLoc: { line: 517, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 516, col: 3 }, endLoc: { line: 517, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 53 }, 54: { name: "StubLibrary.withSamples", count: 0, regions: { 0: { startLoc: { line: 538, col: 3 }, endLoc: { line: 554, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 539, col: 5 }, endLoc: { line: 554, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 54 }, 55: { name: "StubLibrary.id", count: 0, regions: { 0: { startLoc: { line: 556, col: 3 }, endLoc: { line: 558, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 557, col: 5 }, endLoc: { line: 558, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 55 }, 56: { name: "StubLibrary.name", count: 0, regions: { 0: { startLoc: { line: 560, col: 3 }, endLoc: { line: 562, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 561, col: 5 }, endLoc: { line: 562, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 56 }, 57: { name: "StubLibrary.deviceId", count: 0, regions: { 0: { startLoc: { line: 564, col: 3 }, endLoc: { line: 566, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 565, col: 5 }, endLoc: { line: 566, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 57 }, 58: { name: "StubLibrary.listNotebooks", count: 0, regions: { 0: { startLoc: { line: 568, col: 3 }, endLoc: { line: 572, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 569, col: 5 }, endLoc: { line: 572, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 58 }, 59: { name: "anonymous_9", count: 0, regions: { 0: { startLoc: { line: 569, col: 42 }, endLoc: { line: 571, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 570, col: 7 }, endLoc: { line: 571, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 59 }, 60: { name: "StubLibrary.createNotebook", count: 0, regions: { 0: { startLoc: { line: 574, col: 3 }, endLoc: { line: 577, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 575, col: 5 }, endLoc: { line: 577, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 60 }, 61: { name: "StubLibrary.openNotebook", count: 0, regions: { 0: { startLoc: { line: 579, col: 3 }, endLoc: { line: 585, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 581, col: 29 }, endLoc: { line: 583, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 584, col: 5 }, endLoc: { line: 585, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 581, col: 9 }, endLoc: { line: 581, col: 27 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 61 }, 62: { name: "anonymous_10", count: 0, regions: { 0: { startLoc: { line: 580, col: 34 }, endLoc: { line: 580, col: 68 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 62 }, 63: { name: "StubLibrary.penPresets", count: 0, regions: { 0: { startLoc: { line: 587, col: 3 }, endLoc: { line: 589, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 588, col: 5 }, endLoc: { line: 589, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 63 }, 64: { name: "StubLibrary.setPenPresets", count: 0, regions: { 0: { startLoc: { line: 591, col: 3 }, endLoc: { line: 593, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 592, col: 5 }, endLoc: { line: 593, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 64 }, 65: { name: "StubLibrary.listFolder", count: 0, regions: { 0: { startLoc: { line: 595, col: 3 }, endLoc: { line: 597, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 596, col: 5 }, endLoc: { line: 597, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 65 }, 66: { name: "StubLibrary.item", count: 0, regions: { 0: { startLoc: { line: 599, col: 3 }, endLoc: { line: 601, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 600, col: 5 }, endLoc: { line: 601, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 66 }, 67: { name: "StubLibrary.createFolder", count: 0, regions: { 0: { startLoc: { line: 603, col: 3 }, endLoc: { line: 606, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 604, col: 5 }, endLoc: { line: 606, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 67 }, 68: { name: "StubLibrary.createNote", count: 0, regions: { 0: { startLoc: { line: 608, col: 3 }, endLoc: { line: 611, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 609, col: 5 }, endLoc: { line: 611, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 68 }, 69: { name: "StubLibrary.createNotebookIn", count: 0, regions: { 0: { startLoc: { line: 613, col: 3 }, endLoc: { line: 620, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 614, col: 5 }, endLoc: { line: 620, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 69 }, 70: { name: "StubLibrary.renameItem", count: 0, regions: { 0: { startLoc: { line: 622, col: 3 }, endLoc: { line: 627, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 623, col: 5 }, endLoc: { line: 627, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 70 }, 71: { name: "anonymous_11", count: 0, regions: { 0: { startLoc: { line: 624, col: 34 }, endLoc: { line: 624, col: 81 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 71 }, 72: { name: "StubLibrary.moveItem", count: 0, regions: { 0: { startLoc: { line: 629, col: 3 }, endLoc: { line: 631, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 630, col: 5 }, endLoc: { line: 631, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 72 }, 73: { name: "StubLibrary.importFile", count: 0, regions: { 0: { startLoc: { line: 633, col: 3 }, endLoc: { line: 641, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 634, col: 5 }, endLoc: { line: 641, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 637, col: 22 }, endLoc: { line: 637, col: 79 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 638, col: 68 }, endLoc: { line: 638, col: 92 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 2: { startLoc: { line: 639, col: 17 }, endLoc: { line: 639, col: 57 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 73 }, 74: { name: "StubLibrary.trashItem", count: 0, regions: { 0: { startLoc: { line: 643, col: 3 }, endLoc: { line: 645, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 644, col: 5 }, endLoc: { line: 645, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 74 }, 75: { name: "StubLibrary.listTrash", count: 0, regions: { 0: { startLoc: { line: 647, col: 3 }, endLoc: { line: 649, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 648, col: 5 }, endLoc: { line: 649, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 75 }, 76: { name: "StubLibrary.restoreTrash", count: 0, regions: { 0: { startLoc: { line: 651, col: 3 }, endLoc: { line: 653, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 652, col: 5 }, endLoc: { line: 653, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 76 }, 77: { name: "StubLibrary.deleteTrash", count: 0, regions: { 0: { startLoc: { line: 655, col: 3 }, endLoc: { line: 657, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 656, col: 5 }, endLoc: { line: 657, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 77 }, 78: { name: "StubLibrary.emptyTrash", count: 0, regions: { 0: { startLoc: { line: 659, col: 3 }, endLoc: { line: 661, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 660, col: 5 }, endLoc: { line: 661, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 78 }, 79: { name: "StubLibrary.purgeTrash", count: 0, regions: { 0: { startLoc: { line: 663, col: 3 }, endLoc: { line: 665, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 664, col: 5 }, endLoc: { line: 665, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 79 }, 80: { name: "StubLibrary.openNote", count: 0, regions: { 0: { startLoc: { line: 667, col: 3 }, endLoc: { line: 673, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 669, col: 31 }, endLoc: { line: 671, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 672, col: 5 }, endLoc: { line: 673, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 669, col: 9 }, endLoc: { line: 669, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 80 }, 81: { name: "StubLibrary.attachIndex", count: 0, regions: { 0: { startLoc: { line: 675, col: 3 }, endLoc: { line: 677, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 676, col: 5 }, endLoc: { line: 677, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 81 }, 82: { name: "StubLibrary.reindex", count: 0, regions: { 0: { startLoc: { line: 679, col: 3 }, endLoc: { line: 681, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 680, col: 5 }, endLoc: { line: 681, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 82 }, 83: { name: "StubLibrary.search", count: 0, regions: { 0: { startLoc: { line: 683, col: 3 }, endLoc: { line: 685, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 684, col: 5 }, endLoc: { line: 685, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 83 }, 84: { name: "StubLibrary.quickSwitch", count: 0, regions: { 0: { startLoc: { line: 687, col: 3 }, endLoc: { line: 689, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 688, col: 5 }, endLoc: { line: 689, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 84 }, 85: { name: "StubLibrary.markOpened", count: 0, regions: { 0: { startLoc: { line: 691, col: 3 }, endLoc: { line: 693, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 692, col: 5 }, endLoc: { line: 693, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 85 }, 86: { name: "StubLibrary.recent", count: 0, regions: { 0: { startLoc: { line: 695, col: 3 }, endLoc: { line: 697, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 696, col: 5 }, endLoc: { line: 697, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 86 }, 87: { name: "StubLibrary.backlinks", count: 0, regions: { 0: { startLoc: { line: 699, col: 3 }, endLoc: { line: 701, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 700, col: 5 }, endLoc: { line: 701, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 87 }, 88: { name: "StubLibrary.unlinkedMentions", count: 0, regions: { 0: { startLoc: { line: 703, col: 3 }, endLoc: { line: 705, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 704, col: 5 }, endLoc: { line: 705, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 88 }, 89: { name: "StubLibrary.resolveLink", count: 0, regions: { 0: { startLoc: { line: 707, col: 3 }, endLoc: { line: 709, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 708, col: 5 }, endLoc: { line: 709, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 89 }, 90: { name: "StubLibrary.tags", count: 0, regions: { 0: { startLoc: { line: 711, col: 3 }, endLoc: { line: 713, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 712, col: 5 }, endLoc: { line: 713, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 90 }, 91: { name: "StubLibrary.itemsWithTag", count: 0, regions: { 0: { startLoc: { line: 715, col: 3 }, endLoc: { line: 717, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 716, col: 5 }, endLoc: { line: 717, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 91 }, 92: { name: "StubLibrary.setObserver", count: 0, regions: { 0: { startLoc: { line: 721, col: 3 }, endLoc: { line: 723, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 722, col: 5 }, endLoc: { line: 723, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 92 }, 93: { name: "StubLibrary.syncStatus", count: 0, regions: { 0: { startLoc: { line: 725, col: 3 }, endLoc: { line: 737, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 726, col: 39 }, endLoc: { line: 728, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 729, col: 5 }, endLoc: { line: 737, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 726, col: 9 }, endLoc: { line: 726, col: 37 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 730, col: 14 }, endLoc: { line: 730, col: 52 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 93 }, 94: { name: "StubLibrary.enableSync", count: 0, regions: { 0: { startLoc: { line: 739, col: 3 }, endLoc: { line: 752, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 740, col: 40 }, endLoc: { line: 742, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 747, col: 37 }, endLoc: { line: 749, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 750, col: 5 }, endLoc: { line: 752, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 740, col: 9 }, endLoc: { line: 740, col: 38 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 747, col: 9 }, endLoc: { line: 747, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 94 }, 95: { name: "StubLibrary.disableSync", count: 0, regions: { 0: { startLoc: { line: 754, col: 3 }, endLoc: { line: 758, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 755, col: 5 }, endLoc: { line: 758, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 95 }, 96: { name: "StubLibrary.pairingOffer", count: 0, regions: { 0: { startLoc: { line: 761, col: 3 }, endLoc: { line: 780, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 762, col: 39 }, endLoc: { line: 764, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 767, col: 21 }, endLoc: { line: 769, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 770, col: 5 }, endLoc: { line: 780, col: 4 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 773, col: 7 }, endLoc: { line: 774, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 762, col: 9 }, endLoc: { line: 762, col: 37 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 767, col: 9 }, endLoc: { line: 767, col: 19 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 96 }, 97: { name: "anonymous_12", count: 0, regions: { 0: { startLoc: { line: 771, col: 36 }, endLoc: { line: 774, col: 6 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 97 }, 98: { name: "StubLibrary.simulatePairingRequest", count: 0, regions: { 0: { startLoc: { line: 783, col: 3 }, endLoc: { line: 788, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 784, col: 5 }, endLoc: { line: 788, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 98 }, 99: { name: "StubLibrary.pairingRequest", count: 0, regions: { 0: { startLoc: { line: 790, col: 3 }, endLoc: { line: 792, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 791, col: 5 }, endLoc: { line: 792, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 99 }, 100: { name: "StubLibrary.answerPairing", count: 0, regions: { 0: { startLoc: { line: 794, col: 3 }, endLoc: { line: 810, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 796, col: 26 }, endLoc: { line: 798, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 800, col: 17 }, endLoc: { line: 808, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 809, col: 5 }, endLoc: { line: 810, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 796, col: 9 }, endLoc: { line: 796, col: 24 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 800, col: 9 }, endLoc: { line: 800, col: 15 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 100 }, 101: { name: "StubLibrary.devices", count: 0, regions: { 0: { startLoc: { line: 812, col: 3 }, endLoc: { line: 824, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 813, col: 39 }, endLoc: { line: 815, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 816, col: 5 }, endLoc: { line: 824, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 813, col: 9 }, endLoc: { line: 813, col: 37 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 101 }, 102: { name: "StubLibrary.revokeDevice", count: 0, regions: { 0: { startLoc: { line: 826, col: 3 }, endLoc: { line: 833, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 828, col: 44 }, endLoc: { line: 830, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 831, col: 5 }, endLoc: { line: 833, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 828, col: 9 }, endLoc: { line: 828, col: 42 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 102 }, 103: { name: "anonymous_13", count: 0, regions: { 0: { startLoc: { line: 827, col: 36 }, endLoc: { line: 827, col: 66 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 103 }, 104: { name: "StubLibrary.recoveryCode", count: 0, regions: { 0: { startLoc: { line: 835, col: 3 }, endLoc: { line: 840, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 836, col: 37 }, endLoc: { line: 838, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 839, col: 5 }, endLoc: { line: 840, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 836, col: 9 }, endLoc: { line: 836, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 104 }, 105: { name: "StubLibrary.setOnline", count: 0, regions: { 0: { startLoc: { line: 842, col: 3 }, endLoc: { line: 850, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 843, col: 37 }, endLoc: { line: 849, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 845, col: 19 }, endLoc: { line: 847, col: 8 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 848, col: 7 }, endLoc: { line: 849, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 843, col: 9 }, endLoc: { line: 843, col: 35 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 845, col: 11 }, endLoc: { line: 845, col: 17 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 105 }, 106: { name: "StubLibrary.pause", count: 0, regions: { 0: { startLoc: { line: 852, col: 3 }, endLoc: { line: 854, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 106 }, 107: { name: "StubLibrary.resume", count: 0, regions: { 0: { startLoc: { line: 856, col: 3 }, endLoc: { line: 858, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 107 }, 108: { name: "StubLibrary.syncNow", count: 0, regions: { 0: { startLoc: { line: 860, col: 3 }, endLoc: { line: 865, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 861, col: 56 }, endLoc: { line: 864, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 861, col: 9 }, endLoc: { line: 861, col: 54 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 108 }, 109: { name: "StubLibrary.setting", count: 0, regions: { 0: { startLoc: { line: 867, col: 3 }, endLoc: { line: 869, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 868, col: 5 }, endLoc: { line: 869, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 109 }, 110: { name: "StubLibrary.setSetting", count: 0, regions: { 0: { startLoc: { line: 871, col: 3 }, endLoc: { line: 873, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 872, col: 5 }, endLoc: { line: 873, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 110 }, 111: { name: "StubLibrary.setPosition", count: 0, regions: { 0: { startLoc: { line: 875, col: 3 }, endLoc: { line: 877, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 111 }, 112: { name: "StubLibrary.handoff", count: 0, regions: { 0: { startLoc: { line: 879, col: 3 }, endLoc: { line: 881, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 880, col: 5 }, endLoc: { line: 881, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 112 }, 113: { name: "StubLibrary.endOffer", count: 0, regions: { 0: { startLoc: { line: 883, col: 3 }, endLoc: { line: 887, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 884, col: 5 }, endLoc: { line: 887, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 113 }, 114: { name: "StubLibrary.notify", count: 0, regions: { 0: { startLoc: { line: 889, col: 3 }, endLoc: { line: 896, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 891, col: 28 }, endLoc: { line: 893, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 894, col: 5 }, endLoc: { line: 896, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 891, col: 9 }, endLoc: { line: 891, col: 26 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 114 }, 115: { name: "anonymous_14", count: 0, regions: { 0: { startLoc: { line: 911, col: 24 }, endLoc: { line: 911, col: 47 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 115 }, 116: { name: "StubJoinPending.constructor", count: 0, regions: { 0: { startLoc: { line: 913, col: 3 }, endLoc: { line: 918, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 914, col: 5 }, endLoc: { line: 918, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 116 }, 117: { name: "StubJoinPending.confirmCode", count: 0, regions: { 0: { startLoc: { line: 920, col: 3 }, endLoc: { line: 922, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 921, col: 5 }, endLoc: { line: 922, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 117 }, 118: { name: "StubJoinPending.finish", count: 0, regions: { 0: { startLoc: { line: 924, col: 3 }, endLoc: { line: 939, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 925, col: 5 }, endLoc: { line: 939, col: 4 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 930, col: 7 }, endLoc: { line: 938, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 928, col: 9 }, endLoc: { line: 929, col: 8 }, count: 0, ignored: 0 }, 4: { startLoc: { line: 933, col: 9 }, endLoc: { line: 937, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 118 }, 119: { name: "anonymous_15", count: 0, regions: { 0: { startLoc: { line: 925, col: 36 }, endLoc: { line: 938, col: 6 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 926, col: 27 }, endLoc: { line: 929, col: 8 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 926, col: 11 }, endLoc: { line: 926, col: 25 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 119 }, 120: { name: "anonymous_16", count: 0, regions: { 0: { startLoc: { line: 925, col: 46 }, endLoc: { line: 925, col: 71 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 120 }, 121: { name: "anonymous_17", count: 0, regions: { 0: { startLoc: { line: 925, col: 81 }, endLoc: { line: 925, col: 104 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 121 }, 122: { name: "anonymous_18", count: 0, regions: { 0: { startLoc: { line: 931, col: 31 }, endLoc: { line: 937, col: 8 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 122 }, 123: { name: "StubJoinPending.cancel", count: 0, regions: { 0: { startLoc: { line: 941, col: 3 }, endLoc: { line: 950, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 947, col: 31 }, endLoc: { line: 949, col: 6 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 947, col: 9 }, endLoc: { line: 947, col: 29 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 123 }, 124: { name: "defaultPresets", count: 0, regions: { 0: { startLoc: { line: 954, col: 1 }, endLoc: { line: 963, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 955, col: 3 }, endLoc: { line: 963, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 124 } }, exeLine: { 0: 4, 1: 5, 2: 6, 3: 7, 4: 8, 5: 9, 6: 10, 7: 11, 8: 12, 9: 13, 10: 14, 11: 15, 12: 16, 13: 17, 14: 18, 15: 19, 16: 20, 17: 21, 18: 22, 19: 23, 20: 24, 21: 25, 22: 26, 23: 27, 24: 28, 25: 29, 26: 30, 27: 31, 28: 32, 29: 33, 30: 34, 31: 35, 32: 42, 33: 43, 34: 45, 35: 47, 36: 48, 37: 49, 38: 53, 39: 54, 40: 55, 41: 57, 42: 61, 43: 62, 44: 63, 45: 64, 46: 65, 47: 66, 48: 67, 49: 68, 50: 69, 51: 70, 52: 71, 53: 76, 54: 77, 55: 78, 56: 79, 57: 81, 58: 82, 59: 83, 60: 84, 61: 85, 62: 87, 63: 89, 64: 90, 65: 91, 66: 92, 67: 93, 68: 94, 69: 95, 70: 96, 71: 97, 72: 98, 73: 99, 74: 100, 75: 101, 76: 102, 77: 104, 78: 105, 79: 106, 80: 108, 81: 109, 82: 111, 83: 112, 84: 114, 85: 117, 86: 118, 87: 119, 88: 121, 89: 122, 90: 123, 91: 124, 92: 125, 93: 126, 94: 127, 95: 128, 96: 129, 97: 131, 98: 134, 99: 135, 100: 136, 101: 137, 102: 139, 103: 140, 104: 141, 105: 142, 106: 145, 107: 146, 108: 147, 109: 148, 110: 149, 111: 150, 112: 151, 113: 157, 114: 158, 115: 159, 116: 162, 117: 163, 118: 164, 119: 165, 120: 166, 121: 167, 122: 169, 123: 170, 124: 171, 125: 175, 126: 176, 127: 177, 128: 178, 129: 179, 130: 180, 131: 184, 132: 185, 133: 186, 134: 187, 135: 188, 136: 190, 137: 191, 138: 192, 139: 195, 140: 196, 141: 199, 142: 200, 143: 203, 144: 204, 145: 205, 146: 206, 147: 207, 148: 208, 149: 211, 150: 212, 151: 213, 152: 214, 153: 215, 154: 218, 155: 221, 156: 222, 157: 223, 158: 224, 159: 225, 160: 226, 161: 228, 162: 229, 163: 230, 164: 231, 165: 232, 166: 233, 167: 235, 168: 236, 169: 237, 170: 240, 171: 241, 172: 244, 173: 247, 174: 248, 175: 249, 176: 250, 177: 251, 178: 252, 179: 253, 180: 256, 181: 257, 182: 260, 183: 263, 184: 264, 185: 265, 186: 266, 187: 267, 188: 269, 189: 270, 190: 271, 191: 272, 192: 273, 193: 274, 194: 275, 195: 276, 196: 277, 197: 278, 198: 281, 199: 282, 200: 283, 201: 285, 202: 288, 203: 289, 204: 290, 205: 291, 206: 292, 207: 295, 208: 298, 209: 299, 210: 300, 211: 301, 212: 303, 213: 304, 214: 305, 215: 308, 216: 309, 217: 310, 218: 311, 219: 313, 220: 314, 221: 315, 222: 318, 223: 319, 224: 322, 225: 323, 226: 326, 227: 331, 228: 332, 229: 335, 230: 336, 231: 337, 232: 339, 233: 340, 234: 341, 235: 342, 236: 345, 237: 346, 238: 347, 239: 348, 240: 349, 241: 350, 242: 351, 243: 352, 244: 355, 245: 356, 246: 357, 247: 358, 248: 361, 249: 362, 250: 363, 251: 364, 252: 367, 253: 370, 254: 371, 255: 372, 256: 374, 257: 375, 258: 376, 259: 379, 260: 383, 261: 384, 262: 385, 263: 386, 264: 388, 265: 389, 266: 390, 267: 391, 268: 394, 269: 395, 270: 398, 271: 399, 272: 402, 273: 403, 274: 406, 275: 407, 276: 410, 277: 411, 278: 412, 279: 413, 280: 414, 281: 417, 282: 418, 283: 419, 284: 421, 285: 422, 286: 425, 287: 426, 288: 427, 289: 428, 290: 429, 291: 430, 292: 431, 293: 434, 294: 435, 295: 436, 296: 437, 297: 441, 298: 442, 299: 445, 300: 446, 301: 449, 302: 450, 303: 453, 304: 454, 305: 455, 306: 456, 307: 457, 308: 458, 309: 459, 310: 461, 311: 462, 312: 464, 313: 465, 314: 468, 315: 469, 316: 470, 317: 471, 318: 472, 319: 473, 320: 474, 321: 475, 322: 476, 323: 480, 324: 481, 325: 482, 326: 483, 327: 485, 328: 490, 329: 493, 330: 494, 331: 495, 332: 496, 333: 497, 334: 498, 335: 500, 336: 502, 337: 506, 338: 509, 339: 512, 340: 515, 341: 516, 342: 519, 343: 520, 344: 521, 345: 522, 346: 524, 347: 525, 348: 526, 349: 527, 350: 528, 351: 529, 352: 530, 353: 531, 354: 533, 355: 534, 356: 535, 357: 538, 358: 539, 359: 540, 360: 541, 361: 542, 362: 543, 363: 544, 364: 545, 365: 546, 366: 547, 367: 548, 368: 549, 369: 550, 370: 551, 371: 552, 372: 553, 373: 556, 374: 557, 375: 560, 376: 561, 377: 564, 378: 565, 379: 568, 380: 569, 381: 570, 382: 574, 383: 575, 384: 576, 385: 579, 386: 580, 387: 581, 388: 582, 389: 584, 390: 587, 391: 588, 392: 591, 393: 592, 394: 595, 395: 596, 396: 599, 397: 600, 398: 603, 399: 604, 400: 605, 401: 608, 402: 609, 403: 610, 404: 613, 405: 614, 406: 615, 407: 616, 408: 617, 409: 618, 410: 619, 411: 622, 412: 623, 413: 624, 414: 625, 415: 626, 416: 629, 417: 630, 418: 633, 419: 634, 420: 635, 421: 636, 422: 637, 423: 638, 424: 639, 425: 640, 426: 643, 427: 644, 428: 647, 429: 648, 430: 651, 431: 652, 432: 655, 433: 656, 434: 659, 435: 660, 436: 663, 437: 664, 438: 667, 439: 668, 440: 669, 441: 670, 442: 672, 443: 675, 444: 676, 445: 679, 446: 680, 447: 683, 448: 684, 449: 687, 450: 688, 451: 691, 452: 692, 453: 695, 454: 696, 455: 699, 456: 700, 457: 703, 458: 704, 459: 707, 460: 708, 461: 711, 462: 712, 463: 715, 464: 716, 465: 721, 466: 722, 467: 725, 468: 726, 469: 727, 470: 729, 471: 730, 472: 731, 473: 732, 474: 733, 475: 734, 476: 735, 477: 739, 478: 740, 479: 741, 480: 743, 481: 744, 482: 745, 483: 746, 484: 747, 485: 748, 486: 750, 487: 751, 488: 754, 489: 755, 490: 756, 491: 757, 492: 761, 493: 762, 494: 763, 495: 765, 496: 766, 497: 767, 498: 768, 499: 770, 500: 771, 501: 772, 502: 773, 503: 774, 504: 775, 505: 776, 506: 777, 507: 778, 508: 783, 509: 784, 510: 785, 511: 786, 512: 787, 513: 790, 514: 791, 515: 794, 516: 795, 517: 796, 518: 797, 519: 799, 520: 800, 521: 801, 522: 802, 523: 803, 524: 804, 525: 805, 526: 806, 527: 809, 528: 812, 529: 813, 530: 814, 531: 816, 532: 817, 533: 818, 534: 819, 535: 820, 536: 821, 537: 823, 538: 826, 539: 827, 540: 828, 541: 829, 542: 831, 543: 832, 544: 835, 545: 836, 546: 837, 547: 839, 548: 842, 549: 843, 550: 844, 551: 845, 552: 846, 553: 848, 554: 852, 555: 856, 556: 860, 557: 861, 558: 862, 559: 863, 560: 867, 561: 868, 562: 871, 563: 872, 564: 875, 565: 879, 566: 880, 567: 883, 568: 884, 569: 885, 570: 886, 571: 889, 572: 890, 573: 891, 574: 892, 575: 894, 576: 895, 577: 903, 578: 904, 579: 905, 580: 906, 581: 907, 582: 908, 583: 909, 584: 910, 585: 911, 586: 913, 587: 914, 588: 915, 589: 916, 590: 917, 591: 920, 592: 921, 593: 924, 594: 925, 595: 926, 596: 927, 597: 928, 598: 930, 599: 931, 600: 932, 601: 933, 602: 934, 603: 935, 604: 936, 605: 937, 606: 941, 607: 942, 608: 943, 609: 944, 610: 945, 611: 946, 612: 947, 613: 948, 614: 954, 615: 955, 616: 956, 617: 957, 618: 958, 619: 959, 620: 960, 621: 961 } });
// An in-memory stand-in for the Rust core, used when libinkstead_ohos.so is not packaged (for
// example on a fresh checkout in the emulator). It implements the same interfaces with simple
// geometry so the editors can be tried end to end. Nothing is written to disk. The library tree,
// trash, search and links are in StubTree.ets, the Markdown functions in StubMarkdown.ets.
const A4_WIDTH = 595.28;
const A4_HEIGHT = 841.89;
let nextId = 1;
function newId(prefix: string): string {
    bjccovmvpno3dw.instrumentFunction(0);
    bjccovmvpno3dw.instrumentRegion(0, 1);
    nextId += 1;
    return `${prefix}-${Date.now().toString(36)}-${nextId.toString(36)}`;
}
/** Opacity per tool, close to what the core uses. */
export function stubOpacity(tool: string): number {
    bjccovmvpno3dw.instrumentFunction(1);
    if (tool === 'highlighter') {
        bjccovmvpno3dw.instrumentBranch(1, 0, true);
        bjccovmvpno3dw.instrumentRegion(1, 1);
        return 0.35;
    }
    else {
        bjccovmvpno3dw.instrumentBranch(1, 0, false);
    }
    bjccovmvpno3dw.instrumentRegion(1, 2);
    return tool === 'pencil' ? (bjccovmvpno3dw.instrumentBranch(1, 1, true), 0.9) : (bjccovmvpno3dw.instrumentBranch(1, 1, false), 1);
}
/** Half width at one point. Ballpoint barely reacts to pressure; the highlighter not at all. */
function halfWidth(style: StrokeStyle, p: InkPoint): number {
    bjccovmvpno3dw.instrumentFunction(2);
    const pressure = p.pressure < 0 ? (bjccovmvpno3dw.instrumentBranch(2, 0, true), 0.5) : (bjccovmvpno3dw.instrumentBranch(2, 0, false), Math.min(1, Math.max(0, p.pressure)));
    switch (style.tool) {
        case 'highlighter':
            bjccovmvpno3dw.instrumentBranch(2, 1, true);
            bjccovmvpno3dw.instrumentRegion(2, 1);
            return style.width / 2;
        case 'fountain':
            bjccovmvpno3dw.instrumentBranch(2, 2, true);
            bjccovmvpno3dw.instrumentRegion(2, 2);
            return style.width / 2 * (0.45 + 1.1 * pressure);
        case 'pencil':
            bjccovmvpno3dw.instrumentBranch(2, 3, true);
            bjccovmvpno3dw.instrumentRegion(2, 3);
            return style.width / 2 * (0.6 + 0.6 * pressure);
        default:
            bjccovmvpno3dw.instrumentBranch(2, 4, true);
            bjccovmvpno3dw.instrumentRegion(2, 4);
            return style.width / 2 * (0.85 + 0.3 * pressure);
    }
}
/** A variable-width outline: left side forward, right side back, round dot for a single point. */
export function stubOutline(style: StrokeStyle, points: InkPoint[]): number[] {
    bjccovmvpno3dw.instrumentFunction(3);
    const out: number[] = [];
    if (points.length === 0) {
        bjccovmvpno3dw.instrumentBranch(3, 0, true);
        bjccovmvpno3dw.instrumentRegion(3, 1);
        return out;
    }
    else {
        bjccovmvpno3dw.instrumentBranch(3, 0, false);
    }
    if (points.length === 1) {
        bjccovmvpno3dw.instrumentBranch(3, 1, true);
        bjccovmvpno3dw.instrumentRegion(3, 2);
        const r = halfWidth(style, points[0]);
        for (let i = 0; i < 12; i++) {
            bjccovmvpno3dw.instrumentRegion(3, 3);
            const a = i / 12 * Math.PI * 2;
            out.push(points[0].x + Math.cos(a) * r, points[0].y + Math.sin(a) * r);
        }
        bjccovmvpno3dw.instrumentRegion(3, 10);
        return out;
    }
    else {
        bjccovmvpno3dw.instrumentBranch(3, 1, false);
    }
    const left: number[] = [];
    const right: number[] = [];
    for (let i = 0; i < points.length; i++) {
        bjccovmvpno3dw.instrumentRegion(3, 4);
        const prev = points[Math.max(0, i - 1)];
        const next = points[Math.min(points.length - 1, i + 1)];
        let dx = next.x - prev.x;
        let dy = next.y - prev.y;
        const len = Math.hypot(dx, dy);
        if (len < 1e-6) {
            bjccovmvpno3dw.instrumentBranch(3, 2, true);
            bjccovmvpno3dw.instrumentRegion(3, 5);
            dx = 1;
            dy = 0;
        }
        else {
            bjccovmvpno3dw.instrumentBranch(3, 2, false);
            bjccovmvpno3dw.instrumentRegion(3, 6);
            dx /= len;
            dy /= len;
        }
        bjccovmvpno3dw.instrumentRegion(3, 11);
        const r = halfWidth(style, points[i]);
        left.push(points[i].x - dy * r, points[i].y + dx * r);
        right.push(points[i].x + dy * r, points[i].y - dx * r);
    }
    for (let i = 0; i < left.length; i += 2) {
        bjccovmvpno3dw.instrumentRegion(3, 7);
        out.push(left[i], left[i + 1]);
    }
    for (let i = right.length - 2; i >= 0; i -= 2) {
        bjccovmvpno3dw.instrumentRegion(3, 8);
        out.push(right[i], right[i + 1]);
    }
    bjccovmvpno3dw.instrumentRegion(3, 9);
    return out;
}
function boundsOf(points: InkPoint[]): Rect {
    bjccovmvpno3dw.instrumentFunction(4);
    if (points.length === 0) {
        bjccovmvpno3dw.instrumentBranch(4, 0, true);
        bjccovmvpno3dw.instrumentRegion(4, 1);
        return { x: 0, y: 0, width: 0, height: 0 };
    }
    else {
        bjccovmvpno3dw.instrumentBranch(4, 0, false);
    }
    let minX = points[0].x;
    let minY = points[0].y;
    let maxX = minX;
    let maxY = minY;
    for (const p of points) {
        bjccovmvpno3dw.instrumentRegion(4, 2);
        minX = Math.min(minX, p.x);
        minY = Math.min(minY, p.y);
        maxX = Math.max(maxX, p.x);
        maxY = Math.max(maxY, p.y);
    }
    bjccovmvpno3dw.instrumentRegion(4, 3);
    return { x: minX, y: minY, width: maxX - minX, height: maxY - minY };
}
class StubStroke {
    id: string;
    style: StrokeStyle;
    points: InkPoint[];
    constructor(id: string, style: StrokeStyle, points: InkPoint[]) {
        bjccovmvpno3dw.instrumentFunction(5);
        bjccovmvpno3dw.instrumentRegion(5, 1);
        this.id = id;
        this.style = style;
        this.points = points;
    }
    view(): StrokeView {
        bjccovmvpno3dw.instrumentFunction(6);
        bjccovmvpno3dw.instrumentRegion(6, 1);
        return {
            id: this.id,
            style: this.style,
            bbox: boundsOf(this.points),
            outline: stubOutline(this.style, this.points),
            opacity: stubOpacity(this.style.tool)
        };
    }
}
/** One undo step: strokes it removed and strokes it added. */
class StubEdit {
    removed: StubStroke[] = [];
    added: StubStroke[] = [];
}
class StubPageData {
    id: string;
    template: string;
    bookmarked: boolean = false;
    modifiedMs: number = Date.now();
    strokes: StubStroke[] = [];
    constructor(id: string, template: string) {
        bjccovmvpno3dw.instrumentFunction(7);
        bjccovmvpno3dw.instrumentRegion(7, 1);
        this.id = id;
        this.template = template;
    }
}
function changeOf(edit: StubEdit, reverse: boolean): PageChange {
    bjccovmvpno3dw.instrumentFunction(8);
    bjccovmvpno3dw.instrumentRegion(8, 1);
    const removed = reverse ? (bjccovmvpno3dw.instrumentBranch(8, 0, true), edit.added) : (bjccovmvpno3dw.instrumentBranch(8, 0, false), edit.removed);
    const added = reverse ? (bjccovmvpno3dw.instrumentBranch(8, 1, true), edit.removed) : (bjccovmvpno3dw.instrumentBranch(8, 1, false), edit.added);
    return {
        added: added.map((s: StubStroke) => { bjccovmvpno3dw.instrumentFunction(9); return s.view(); }),
        removed: removed.map((s: StubStroke) => { bjccovmvpno3dw.instrumentFunction(10); return s.id; })
    };
}
class StubPage implements InkPage {
    private data: StubPageData;
    private book: StubNotebook;
    private undoStack: StubEdit[] = [];
    private redoStack: StubEdit[] = [];
    constructor(book: StubNotebook, data: StubPageData) {
        bjccovmvpno3dw.instrumentFunction(11);
        bjccovmvpno3dw.instrumentRegion(11, 1);
        this.book = book;
        this.data = data;
    }
    summary(): PageSummary {
        bjccovmvpno3dw.instrumentFunction(12);
        bjccovmvpno3dw.instrumentRegion(12, 1);
        return this.book.summaryOf(this.data);
    }
    strokes(): StrokeView[] {
        bjccovmvpno3dw.instrumentFunction(13);
        bjccovmvpno3dw.instrumentRegion(13, 1);
        return this.data.strokes.map((s: StubStroke) => { bjccovmvpno3dw.instrumentFunction(14); return s.view(); });
    }
    addStroke(style: StrokeStyle, points: InkPoint[]): StrokeView {
        bjccovmvpno3dw.instrumentFunction(15);
        bjccovmvpno3dw.instrumentRegion(15, 1);
        const stroke = new StubStroke(newId('s'), style, points.slice());
        const edit = new StubEdit();
        edit.added.push(stroke);
        this.commit(edit);
        return stroke.view();
    }
    eraseStrokesAt(path: InkPoint[], radius: number): PageChange {
        bjccovmvpno3dw.instrumentFunction(16);
        const edit = new StubEdit();
        for (const s of this.data.strokes) {
            bjccovmvpno3dw.instrumentRegion(16, 1);
            if (this.touches(s, path, radius + s.style.width / 2)) {
                bjccovmvpno3dw.instrumentBranch(16, 0, true);
                bjccovmvpno3dw.instrumentRegion(16, 2);
                edit.removed.push(s);
            }
            else {
                bjccovmvpno3dw.instrumentBranch(16, 0, false);
            }
        }
        bjccovmvpno3dw.instrumentRegion(16, 3);
        return this.commit(edit);
    }
    erasePartial(path: InkPoint[], radius: number): PageChange {
        bjccovmvpno3dw.instrumentFunction(17);
        const edit = new StubEdit();
        for (const s of this.data.strokes) {
            bjccovmvpno3dw.instrumentRegion(17, 1);
            const reach = radius + s.style.width / 2;
            if (!this.touches(s, path, reach)) {
                bjccovmvpno3dw.instrumentBranch(17, 0, true);
                bjccovmvpno3dw.instrumentRegion(17, 2);
                continue;
            }
            else {
                bjccovmvpno3dw.instrumentBranch(17, 0, false);
            }
            edit.removed.push(s);
            let run: InkPoint[] = [];
            for (const p of s.points) {
                bjccovmvpno3dw.instrumentRegion(17, 3);
                if (this.near(p, path, reach)) {
                    bjccovmvpno3dw.instrumentBranch(17, 1, true);
                    bjccovmvpno3dw.instrumentRegion(17, 4);
                    if (run.length > 1) {
                        bjccovmvpno3dw.instrumentBranch(17, 2, true);
                        bjccovmvpno3dw.instrumentRegion(17, 6);
                        edit.added.push(new StubStroke(newId('s'), s.style, run));
                    }
                    else {
                        bjccovmvpno3dw.instrumentBranch(17, 2, false);
                    }
                    bjccovmvpno3dw.instrumentRegion(17, 9);
                    run = [];
                }
                else {
                    bjccovmvpno3dw.instrumentBranch(17, 1, false);
                    bjccovmvpno3dw.instrumentRegion(17, 5);
                    run.push(p);
                }
            }
            if (run.length > 1) {
                bjccovmvpno3dw.instrumentBranch(17, 3, true);
                bjccovmvpno3dw.instrumentRegion(17, 7);
                edit.added.push(new StubStroke(newId('s'), s.style, run));
            }
            else {
                bjccovmvpno3dw.instrumentBranch(17, 3, false);
            }
        }
        bjccovmvpno3dw.instrumentRegion(17, 8);
        return this.commit(edit);
    }
    selectLasso(polygon: number[]): string[] {
        bjccovmvpno3dw.instrumentFunction(18);
        const ids: string[] = [];
        for (const s of this.data.strokes) {
            bjccovmvpno3dw.instrumentRegion(18, 1);
            let inside = 0;
            for (const p of s.points) {
                bjccovmvpno3dw.instrumentRegion(18, 2);
                if (pointInPolygon(p.x, p.y, polygon)) {
                    bjccovmvpno3dw.instrumentBranch(18, 0, true);
                    bjccovmvpno3dw.instrumentRegion(18, 3);
                    inside++;
                }
                else {
                    bjccovmvpno3dw.instrumentBranch(18, 0, false);
                }
            }
            if (s.points.length > 0 && inside / s.points.length >= 0.7) {
                bjccovmvpno3dw.instrumentBranch(18, 1, true);
                bjccovmvpno3dw.instrumentRegion(18, 4);
                ids.push(s.id);
            }
            else {
                bjccovmvpno3dw.instrumentBranch(18, 1, false);
            }
        }
        bjccovmvpno3dw.instrumentRegion(18, 5);
        return ids;
    }
    transform(ids: string[], m: Affine): PageChange {
        bjccovmvpno3dw.instrumentFunction(19);
        const edit = new StubEdit();
        for (const s of this.data.strokes) {
            bjccovmvpno3dw.instrumentRegion(19, 1);
            if (ids.indexOf(s.id) < 0) {
                bjccovmvpno3dw.instrumentBranch(19, 0, true);
                bjccovmvpno3dw.instrumentRegion(19, 2);
                continue;
            }
            else {
                bjccovmvpno3dw.instrumentBranch(19, 0, false);
            }
            bjccovmvpno3dw.instrumentRegion(19, 4);
            edit.removed.push(s);
            const moved = s.points.map((p: InkPoint): InkPoint => {
                bjccovmvpno3dw.instrumentFunction(20);
                const q = applyAffine(m, p.x, p.y);
                bjccovmvpno3dw.instrumentRegion(19, 5);
                return {
                    x: q[0],
                    y: q[1],
                    pressure: p.pressure,
                    altitude: p.altitude,
                    azimuth: p.azimuth,
                    tMs: p.tMs
                };
            });
            const scale = Math.sqrt(Math.abs(m.a * m.d - m.b * m.c));
            const style: StrokeStyle = { tool: s.style.tool, color: s.style.color, width: s.style.width * scale };
            edit.added.push(new StubStroke(newId('s'), style, moved));
        }
        bjccovmvpno3dw.instrumentRegion(19, 3);
        return this.commit(edit);
    }
    delete(ids: string[]): PageChange {
        bjccovmvpno3dw.instrumentFunction(21);
        const edit = new StubEdit();
        for (const s of this.data.strokes) {
            bjccovmvpno3dw.instrumentRegion(21, 1);
            if (ids.indexOf(s.id) >= 0) {
                bjccovmvpno3dw.instrumentBranch(21, 0, true);
                bjccovmvpno3dw.instrumentRegion(21, 2);
                edit.removed.push(s);
            }
            else {
                bjccovmvpno3dw.instrumentBranch(21, 0, false);
            }
        }
        bjccovmvpno3dw.instrumentRegion(21, 3);
        return this.commit(edit);
    }
    undo(): PageChange {
        bjccovmvpno3dw.instrumentFunction(22);
        const edit = this.undoStack.pop();
        if (edit === undefined) {
            bjccovmvpno3dw.instrumentBranch(22, 0, true);
            bjccovmvpno3dw.instrumentRegion(22, 1);
            return { added: [], removed: [] };
        }
        else {
            bjccovmvpno3dw.instrumentBranch(22, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(22, 2);
        this.apply(edit, true);
        this.redoStack.push(edit);
        return changeOf(edit, true);
    }
    redo(): PageChange {
        bjccovmvpno3dw.instrumentFunction(23);
        const edit = this.redoStack.pop();
        if (edit === undefined) {
            bjccovmvpno3dw.instrumentBranch(23, 0, true);
            bjccovmvpno3dw.instrumentRegion(23, 1);
            return { added: [], removed: [] };
        }
        else {
            bjccovmvpno3dw.instrumentBranch(23, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(23, 2);
        this.apply(edit, false);
        this.undoStack.push(edit);
        return changeOf(edit, false);
    }
    canUndo(): boolean {
        bjccovmvpno3dw.instrumentFunction(24);
        bjccovmvpno3dw.instrumentRegion(24, 1);
        return this.undoStack.length > 0;
    }
    canRedo(): boolean {
        bjccovmvpno3dw.instrumentFunction(25);
        bjccovmvpno3dw.instrumentRegion(25, 1);
        return this.redoStack.length > 0;
    }
    save(): void {
        bjccovmvpno3dw.instrumentFunction(26);
    }
    /** The stub is a single device, so nothing ever arrives from elsewhere. */
    takeRemoteChange(): PageChange {
        bjccovmvpno3dw.instrumentFunction(27);
        bjccovmvpno3dw.instrumentRegion(27, 1);
        return { added: [], removed: [] };
    }
    private commit(edit: StubEdit): PageChange {
        bjccovmvpno3dw.instrumentFunction(28);
        if (edit.removed.length === 0 && edit.added.length === 0) {
            bjccovmvpno3dw.instrumentBranch(28, 0, true);
            bjccovmvpno3dw.instrumentRegion(28, 1);
            return { added: [], removed: [] };
        }
        else {
            bjccovmvpno3dw.instrumentBranch(28, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(28, 2);
        this.apply(edit, false);
        this.undoStack.push(edit);
        this.redoStack = [];
        return changeOf(edit, false);
    }
    private apply(edit: StubEdit, reverse: boolean): void {
        bjccovmvpno3dw.instrumentFunction(29);
        const removed = reverse ? (bjccovmvpno3dw.instrumentBranch(29, 0, true), edit.added) : (bjccovmvpno3dw.instrumentBranch(29, 0, false), edit.removed);
        const added = reverse ? (bjccovmvpno3dw.instrumentBranch(29, 1, true), edit.removed) : (bjccovmvpno3dw.instrumentBranch(29, 1, false), edit.added);
        let at = this.data.strokes.length;
        if (removed.length > 0) {
            bjccovmvpno3dw.instrumentBranch(29, 2, true);
            bjccovmvpno3dw.instrumentRegion(29, 1);
            const first = this.data.strokes.indexOf(removed[0]);
            if (first >= 0) {
                bjccovmvpno3dw.instrumentBranch(29, 3, true);
                bjccovmvpno3dw.instrumentRegion(29, 2);
                at = first;
            }
            else {
                bjccovmvpno3dw.instrumentBranch(29, 3, false);
            }
        }
        else {
            bjccovmvpno3dw.instrumentBranch(29, 2, false);
        }
        bjccovmvpno3dw.instrumentRegion(29, 3);
        const kept = this.data.strokes.filter((s: StubStroke) => { bjccovmvpno3dw.instrumentFunction(30); return removed.indexOf(s) < 0; });
        at = Math.min(at, kept.length);
        this.data.strokes = kept.slice(0, at).concat(added).concat(kept.slice(at));
        this.data.modifiedMs = Date.now();
    }
    private touches(s: StubStroke, path: InkPoint[], reach: number): boolean {
        bjccovmvpno3dw.instrumentFunction(31);
        for (const p of s.points) {
            bjccovmvpno3dw.instrumentRegion(31, 1);
            if (this.near(p, path, reach)) {
                bjccovmvpno3dw.instrumentBranch(31, 0, true);
                bjccovmvpno3dw.instrumentRegion(31, 2);
                return true;
            }
            else {
                bjccovmvpno3dw.instrumentBranch(31, 0, false);
            }
        }
        bjccovmvpno3dw.instrumentRegion(31, 3);
        return false;
    }
    private near(p: InkPoint, path: InkPoint[], reach: number): boolean {
        bjccovmvpno3dw.instrumentFunction(32);
        if (path.length === 1) {
            bjccovmvpno3dw.instrumentBranch(32, 0, true);
            bjccovmvpno3dw.instrumentRegion(32, 1);
            return Math.hypot(p.x - path[0].x, p.y - path[0].y) <= reach;
        }
        else {
            bjccovmvpno3dw.instrumentBranch(32, 0, false);
        }
        for (let i = 1; i < path.length; i++) {
            bjccovmvpno3dw.instrumentRegion(32, 2);
            if (distanceToSegment(p.x, p.y, path[i - 1].x, path[i - 1].y, path[i].x, path[i].y) <= reach) {
                bjccovmvpno3dw.instrumentBranch(32, 1, true);
                bjccovmvpno3dw.instrumentRegion(32, 3);
                return true;
            }
            else {
                bjccovmvpno3dw.instrumentBranch(32, 1, false);
            }
        }
        bjccovmvpno3dw.instrumentRegion(32, 4);
        return false;
    }
}
class StubNotebook implements InkNotebook {
    private notebookId: string;
    private notebookTitle: string;
    private list: StubPageData[] = [];
    constructor(id: string, title: string) {
        bjccovmvpno3dw.instrumentFunction(33);
        bjccovmvpno3dw.instrumentRegion(33, 1);
        this.notebookId = id;
        this.notebookTitle = title;
        this.list.push(new StubPageData(newId('p'), 'lined'));
    }
    id(): string {
        bjccovmvpno3dw.instrumentFunction(34);
        bjccovmvpno3dw.instrumentRegion(34, 1);
        return this.notebookId;
    }
    title(): string {
        bjccovmvpno3dw.instrumentFunction(35);
        bjccovmvpno3dw.instrumentRegion(35, 1);
        return this.notebookTitle;
    }
    setTitle(title: string): void {
        bjccovmvpno3dw.instrumentFunction(36);
        bjccovmvpno3dw.instrumentRegion(36, 1);
        this.notebookTitle = title;
    }
    pages(): PageSummary[] {
        bjccovmvpno3dw.instrumentFunction(37);
        bjccovmvpno3dw.instrumentRegion(37, 1);
        return this.list.map((p: StubPageData) => { bjccovmvpno3dw.instrumentFunction(38); return this.summaryOf(p); });
    }
    addPage(at: number, template: string): PageSummary {
        bjccovmvpno3dw.instrumentFunction(39);
        bjccovmvpno3dw.instrumentRegion(39, 1);
        const page = new StubPageData(newId('p'), template);
        const index = Math.max(0, Math.min(this.list.length, at));
        this.list.splice(index, 0, page);
        return this.summaryOf(page);
    }
    movePage(from: number, to: number): void {
        bjccovmvpno3dw.instrumentFunction(40);
        if (from < 0 || from >= this.list.length) {
            bjccovmvpno3dw.instrumentBranch(40, 0, true);
            bjccovmvpno3dw.instrumentRegion(40, 1);
            return;
        }
        else {
            bjccovmvpno3dw.instrumentBranch(40, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(40, 2);
        const page = this.list.splice(from, 1)[0];
        this.list.splice(Math.max(0, Math.min(this.list.length, to)), 0, page);
    }
    duplicatePage(pageId: string): PageSummary {
        bjccovmvpno3dw.instrumentFunction(41);
        bjccovmvpno3dw.instrumentRegion(41, 1);
        const index = this.indexOf(pageId);
        const source = this.list[index];
        const copy = new StubPageData(newId('p'), source.template);
        copy.strokes = source.strokes.map((s: StubStroke) => { bjccovmvpno3dw.instrumentFunction(42); return new StubStroke(newId('s'), s.style, s.points.slice()); });
        this.list.splice(index + 1, 0, copy);
        return this.summaryOf(copy);
    }
    deletePage(pageId: string): void {
        bjccovmvpno3dw.instrumentFunction(43);
        this.list.splice(this.indexOf(pageId), 1);
        if (this.list.length === 0) {
            bjccovmvpno3dw.instrumentBranch(43, 0, true);
            bjccovmvpno3dw.instrumentRegion(43, 1);
            this.list.push(new StubPageData(newId('p'), 'lined'));
        }
        else {
            bjccovmvpno3dw.instrumentBranch(43, 0, false);
        }
    }
    setTemplate(pageId: string, template: string): void {
        bjccovmvpno3dw.instrumentFunction(44);
        bjccovmvpno3dw.instrumentRegion(44, 1);
        this.list[this.indexOf(pageId)].template = template;
    }
    setBookmark(pageId: string, bookmarked: boolean): void {
        bjccovmvpno3dw.instrumentFunction(45);
        bjccovmvpno3dw.instrumentRegion(45, 1);
        this.list[this.indexOf(pageId)].bookmarked = bookmarked;
    }
    openPage(pageId: string): InkPage {
        bjccovmvpno3dw.instrumentFunction(46);
        bjccovmvpno3dw.instrumentRegion(46, 1);
        return new StubPage(this, this.list[this.indexOf(pageId)]);
    }
    pageSvg(pageId: string): string {
        bjccovmvpno3dw.instrumentFunction(47);
        bjccovmvpno3dw.instrumentRegion(47, 1);
        const page = this.list[this.indexOf(pageId)];
        const paths = page.strokes.map((s: StubStroke) => {
            bjccovmvpno3dw.instrumentFunction(48);
            const o = stubOutline(s.style, s.points);
            let d = '';
            for (let i = 0; i < o.length; i += 2) {
                bjccovmvpno3dw.instrumentRegion(48, 1);
                d += `${i === 0 ? (bjccovmvpno3dw.instrumentBranch(48, 0, true), 'M') : (bjccovmvpno3dw.instrumentBranch(48, 0, false), 'L')}${o[i].toFixed(1)} ${o[i + 1].toFixed(1)} `;
            }
            bjccovmvpno3dw.instrumentRegion(47, 2);
            const rgb = s.style.color.substring(0, 7);
            return `<path d="${d}Z" fill="${rgb}" fill-opacity="${stubOpacity(s.style.tool)}"/>`;
        });
        return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${A4_WIDTH} ${A4_HEIGHT}">` +
            `<rect width="${A4_WIDTH}" height="${A4_HEIGHT}" fill="#ffffff"/>${paths.join('')}</svg>`;
    }
    summaryOf(page: StubPageData): PageSummary {
        bjccovmvpno3dw.instrumentFunction(49);
        bjccovmvpno3dw.instrumentRegion(49, 1);
        return {
            id: page.id,
            index: this.list.indexOf(page),
            template: page.template,
            width: A4_WIDTH,
            height: A4_HEIGHT,
            bookmarked: page.bookmarked,
            modifiedMs: page.modifiedMs
        };
    }
    private indexOf(pageId: string): number {
        bjccovmvpno3dw.instrumentFunction(50);
        const index = this.list.findIndex((p: StubPageData) => { bjccovmvpno3dw.instrumentFunction(51); return p.id === pageId; });
        if (index < 0) {
            bjccovmvpno3dw.instrumentBranch(50, 0, true);
            bjccovmvpno3dw.instrumentRegion(50, 1);
            throw new Error(`no page ${pageId}`);
        }
        else {
            bjccovmvpno3dw.instrumentBranch(50, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(50, 2);
        return index;
    }
}
/** Crockford base32 without I, L, O and U, as in the core's codes. */
const CODE_ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
/** `groups` groups of four random characters, joined with '-'. Not secure; the stub only shows it. */
export function stubCode(groups: number): string {
    bjccovmvpno3dw.instrumentFunction(52);
    const parts: string[] = [];
    for (let g = 0; g < groups; g++) {
        bjccovmvpno3dw.instrumentRegion(52, 1);
        let part = '';
        for (let i = 0; i < 4; i++) {
            bjccovmvpno3dw.instrumentRegion(52, 2);
            part += CODE_ALPHABET.charAt(Math.floor(Math.random() * CODE_ALPHABET.length));
        }
        bjccovmvpno3dw.instrumentRegion(52, 4);
        parts.push(part);
    }
    bjccovmvpno3dw.instrumentRegion(52, 3);
    return parts.join('-');
}
/** How long a pairing offer is valid (SYN-06). */
export const PAIRING_VALID_MS = 5 * 60 * 1000;
/** The stub's pretend new device answers an offer this long after it is made. */
export const STUB_REQUEST_AFTER_MS = 4000;
/** The stub's pretend other device adds a joining device this long after the code shows. */
export const STUB_JOIN_WAIT_MS = 3000;
/** Six random digits, zero-padded, like the core's confirmation code. */
export function stubConfirmCode(): string {
    bjccovmvpno3dw.instrumentFunction(53);
    bjccovmvpno3dw.instrumentRegion(53, 1);
    return `${Math.floor(Math.random() * 1000000)}`.padStart(6, '0');
}
export class StubLibrary implements InkLibrary {
    private books: StubNotebook[] = [];
    private presets: PenPreset[] = defaultPresets();
    private tree: StubTree = new StubTree();
    // Sync: the stub fakes one device that is always online once sync is on.
    private syncServer: string = '';
    private syncDeviceName: string = '';
    private syncPlatform: string = 'harmonyos';
    private syncOnline: boolean = true;
    private syncedAt: number = 0;
    private recovery: string = '';
    private observer: LibraryObserver | null = null;
    private settings: Map<string, string> = new Map();
    // Pairing: a pretend new device answers each offer, and the ones added are listed.
    private request: PairingRequest | undefined = undefined;
    private requestTimer: number = -1;
    private added: DeviceInfo[] = [];
    /** A stub library with a few notes, folders and a notebook to try the app with. */
    static withSamples(): StubLibrary {
        bjccovmvpno3dw.instrumentFunction(54);
        bjccovmvpno3dw.instrumentRegion(54, 1);
        const lib = new StubLibrary();
        lib.createFolder('', 'Lab notes');
        lib.createNotebookIn('', 'Physics lectures');
        const shm = lib.createNote('', 'Simple harmonic motion');
        lib.openNote(shm.path).setText('---\ntags: [physics/mechanics, lecture]\ncourse: Physics 2\n---\n' +
            '# Simple harmonic motion\n\nMotion where the restoring force is proportional to the ' +
            'displacement and points back to the rest position.\n\n- Springs\n- Small pendulum swings\n\n' +
            'For a pendulum, see [[The pendulum]]. #physics/mechanics\n');
        const pendulum = lib.createNote('Lab notes', 'The pendulum');
        lib.openNote(pendulum.path).setText('# The pendulum\n\nSecond lab of the mechanics unit. The setup ' +
            'follows [[Simple harmonic motion]] and reuses the stand from [[Lab 3: springs]].\n\n' +
            '## Method\n\n- [x] Measure each length three times\n- [ ] Keep the swing **under 15°**\n\n' +
            '> The period depends only on the length.\n\n#lab #physics/mechanics\n');
        lib.tree.markOpened(pendulum.path);
        return lib;
    }
    id(): string {
        bjccovmvpno3dw.instrumentFunction(55);
        bjccovmvpno3dw.instrumentRegion(55, 1);
        return 'stub-library';
    }
    name(): string {
        bjccovmvpno3dw.instrumentFunction(56);
        bjccovmvpno3dw.instrumentRegion(56, 1);
        return 'Inkstead';
    }
    deviceId(): string {
        bjccovmvpno3dw.instrumentFunction(57);
        bjccovmvpno3dw.instrumentRegion(57, 1);
        return 'stub-device';
    }
    listNotebooks(): NotebookSummary[] {
        bjccovmvpno3dw.instrumentFunction(58);
        bjccovmvpno3dw.instrumentRegion(58, 1);
        return this.tree.notebookNodes().map((n: StubNode): NotebookSummary => {
            bjccovmvpno3dw.instrumentFunction(59);
            bjccovmvpno3dw.instrumentRegion(59, 1);
            return { id: n.notebookId, title: n.title, kind: 'ink', modifiedMs: n.modifiedMs };
        });
    }
    createNotebook(title: string): NotebookSummary {
        bjccovmvpno3dw.instrumentFunction(60);
        bjccovmvpno3dw.instrumentRegion(60, 1);
        const item = this.createNotebookIn('', title);
        return { id: item.notebookId ?? '', title: item.name, kind: 'ink', modifiedMs: item.modifiedMs };
    }
    openNotebook(id: string): InkNotebook {
        bjccovmvpno3dw.instrumentFunction(61);
        const book = this.books.find((b: StubNotebook) => { bjccovmvpno3dw.instrumentFunction(62); return b.id() === id; });
        if (book === undefined) {
            bjccovmvpno3dw.instrumentBranch(61, 0, true);
            bjccovmvpno3dw.instrumentRegion(61, 1);
            throw new Error(`no notebook ${id}`);
        }
        else {
            bjccovmvpno3dw.instrumentBranch(61, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(61, 2);
        return book;
    }
    penPresets(): PenPreset[] {
        bjccovmvpno3dw.instrumentFunction(63);
        bjccovmvpno3dw.instrumentRegion(63, 1);
        return this.presets.slice();
    }
    setPenPresets(presets: PenPreset[]): void {
        bjccovmvpno3dw.instrumentFunction(64);
        bjccovmvpno3dw.instrumentRegion(64, 1);
        this.presets = presets.slice();
    }
    listFolder(path: string, sort: SortOrder): LibraryItem[] {
        bjccovmvpno3dw.instrumentFunction(65);
        bjccovmvpno3dw.instrumentRegion(65, 1);
        return this.tree.listFolder(path, sort);
    }
    item(path: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(66);
        bjccovmvpno3dw.instrumentRegion(66, 1);
        return this.tree.toItem(this.tree.get(path));
    }
    createFolder(parent: string, name: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(67);
        bjccovmvpno3dw.instrumentRegion(67, 1);
        const node = this.tree.add(new StubNode(this.tree.newPath(parent, name), 'folder'));
        return this.tree.toItem(node);
    }
    createNote(parent: string, title: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(68);
        bjccovmvpno3dw.instrumentRegion(68, 1);
        const node = this.tree.add(new StubNode(this.tree.newPath(parent, `${title.trim()}.md`), 'note'));
        return this.tree.toItem(node);
    }
    createNotebookIn(parent: string, title: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(69);
        bjccovmvpno3dw.instrumentRegion(69, 1);
        const book = new StubNotebook(newId('n'), title);
        this.books.push(book);
        const node = new StubNode(this.tree.newPath(parent, `${title.trim()}.ink`), 'notebook');
        node.notebookId = book.id();
        node.title = title;
        return this.tree.toItem(this.tree.add(node));
    }
    renameItem(path: string, newName: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(70);
        bjccovmvpno3dw.instrumentRegion(70, 1);
        const item = this.tree.rename(path, newName);
        const book = this.books.find((b: StubNotebook) => { bjccovmvpno3dw.instrumentFunction(71); return b.id() === item.notebookId; });
        book?.setTitle(item.name);
        return item;
    }
    moveItem(path: string, newParent: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(72);
        bjccovmvpno3dw.instrumentRegion(72, 1);
        return this.tree.move(path, newParent);
    }
    importFile(sourcePath: string, parent: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(73);
        bjccovmvpno3dw.instrumentRegion(73, 1);
        const name = baseName(sourcePath);
        const lower = name.toLowerCase();
        const isText = lower.endsWith('.md') || lower.endsWith('.markdown') || lower.endsWith('.txt');
        const fileName = isText ? (bjccovmvpno3dw.instrumentBranch(73, 0, true), name.replace(/\.(markdown|txt)$/i, '.md')) : (bjccovmvpno3dw.instrumentBranch(73, 0, false), name);
        const node = new StubNode(this.tree.newPath(parent, fileName), isText ? (bjccovmvpno3dw.instrumentBranch(73, 1, true), 'note') : (bjccovmvpno3dw.instrumentBranch(73, 1, false), 'file'));
        node.text = isText ? (bjccovmvpno3dw.instrumentBranch(73, 2, true), `Imported from ${name}.\n`) : (bjccovmvpno3dw.instrumentBranch(73, 2, false), '');
        return this.tree.toItem(this.tree.add(node));
    }
    trashItem(path: string): TrashEntry {
        bjccovmvpno3dw.instrumentFunction(74);
        bjccovmvpno3dw.instrumentRegion(74, 1);
        return this.tree.trashItem(path);
    }
    listTrash(): TrashEntry[] {
        bjccovmvpno3dw.instrumentFunction(75);
        bjccovmvpno3dw.instrumentRegion(75, 1);
        return this.tree.listTrash();
    }
    restoreTrash(id: string): LibraryItem {
        bjccovmvpno3dw.instrumentFunction(76);
        bjccovmvpno3dw.instrumentRegion(76, 1);
        return this.tree.restoreTrash(id);
    }
    deleteTrash(id: string): void {
        bjccovmvpno3dw.instrumentFunction(77);
        bjccovmvpno3dw.instrumentRegion(77, 1);
        this.tree.deleteTrash(id);
    }
    emptyTrash(): void {
        bjccovmvpno3dw.instrumentFunction(78);
        bjccovmvpno3dw.instrumentRegion(78, 1);
        this.tree.emptyTrash();
    }
    purgeTrash(retentionDays: number): number {
        bjccovmvpno3dw.instrumentFunction(79);
        bjccovmvpno3dw.instrumentRegion(79, 1);
        return this.tree.purgeTrash(retentionDays);
    }
    openNote(path: string): InkNote {
        bjccovmvpno3dw.instrumentFunction(80);
        const node = this.tree.get(path);
        if (node.kind !== 'note') {
            bjccovmvpno3dw.instrumentBranch(80, 0, true);
            bjccovmvpno3dw.instrumentRegion(80, 1);
            throw new Error(`${path} is not a note`);
        }
        else {
            bjccovmvpno3dw.instrumentBranch(80, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(80, 2);
        return new StubNote(node);
    }
    attachIndex(cacheDir: string): IndexStatus {
        bjccovmvpno3dw.instrumentFunction(81);
        bjccovmvpno3dw.instrumentRegion(81, 1);
        return this.tree.status();
    }
    reindex(): IndexStatus {
        bjccovmvpno3dw.instrumentFunction(82);
        bjccovmvpno3dw.instrumentRegion(82, 1);
        return this.tree.status();
    }
    search(query: string, limit: number): SearchHit[] {
        bjccovmvpno3dw.instrumentFunction(83);
        bjccovmvpno3dw.instrumentRegion(83, 1);
        return this.tree.search(query, limit);
    }
    quickSwitch(query: string, limit: number): LibraryItem[] {
        bjccovmvpno3dw.instrumentFunction(84);
        bjccovmvpno3dw.instrumentRegion(84, 1);
        return this.tree.quickSwitch(query, limit);
    }
    markOpened(path: string): void {
        bjccovmvpno3dw.instrumentFunction(85);
        bjccovmvpno3dw.instrumentRegion(85, 1);
        this.tree.markOpened(path);
    }
    recent(limit: number): LibraryItem[] {
        bjccovmvpno3dw.instrumentFunction(86);
        bjccovmvpno3dw.instrumentRegion(86, 1);
        return this.tree.recent(limit);
    }
    backlinks(path: string): LinkRef[] {
        bjccovmvpno3dw.instrumentFunction(87);
        bjccovmvpno3dw.instrumentRegion(87, 1);
        return this.tree.backlinks(path);
    }
    unlinkedMentions(path: string): LinkRef[] {
        bjccovmvpno3dw.instrumentFunction(88);
        bjccovmvpno3dw.instrumentRegion(88, 1);
        return this.tree.unlinkedMentions(path);
    }
    resolveLink(target: string, fromPath: string): string | null | undefined {
        bjccovmvpno3dw.instrumentFunction(89);
        bjccovmvpno3dw.instrumentRegion(89, 1);
        return this.tree.resolveLink(target, fromPath);
    }
    tags(): TagCount[] {
        bjccovmvpno3dw.instrumentFunction(90);
        bjccovmvpno3dw.instrumentRegion(90, 1);
        return this.tree.tags();
    }
    itemsWithTag(tag: string): LibraryItem[] {
        bjccovmvpno3dw.instrumentFunction(91);
        bjccovmvpno3dw.instrumentRegion(91, 1);
        return this.tree.itemsWithTag(tag);
    }
    // Sync
    setObserver(observer: LibraryObserver | null): void {
        bjccovmvpno3dw.instrumentFunction(92);
        bjccovmvpno3dw.instrumentRegion(92, 1);
        this.observer = observer;
    }
    syncStatus(): SyncStatus {
        bjccovmvpno3dw.instrumentFunction(93);
        if (this.syncServer.length === 0) {
            bjccovmvpno3dw.instrumentBranch(93, 0, true);
            bjccovmvpno3dw.instrumentRegion(93, 1);
            return { state: 'off', server: null, pending: 0, lastSyncedMs: 0, deviceCount: 0, message: null };
        }
        else {
            bjccovmvpno3dw.instrumentBranch(93, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(93, 2);
        return {
            state: this.syncOnline ? (bjccovmvpno3dw.instrumentBranch(93, 1, true), 'online') : (bjccovmvpno3dw.instrumentBranch(93, 1, false), 'offline'),
            server: this.syncServer,
            pending: 0,
            lastSyncedMs: this.syncedAt,
            deviceCount: 1 + this.added.length,
            message: null
        };
    }
    enableSync(serverUrl: string, deviceName: string, platform: string): SyncStatus {
        bjccovmvpno3dw.instrumentFunction(94);
        if (serverUrl.trim().length === 0) {
            bjccovmvpno3dw.instrumentBranch(94, 0, true);
            bjccovmvpno3dw.instrumentRegion(94, 1);
            throw new Error('server URL is empty');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(94, 0, false);
        }
        this.syncServer = serverUrl.trim();
        this.syncDeviceName = deviceName;
        this.syncPlatform = platform;
        this.syncedAt = Date.now();
        if (this.recovery.length === 0) {
            bjccovmvpno3dw.instrumentBranch(94, 1, true);
            bjccovmvpno3dw.instrumentRegion(94, 2);
            this.recovery = stubCode(12);
        }
        else {
            bjccovmvpno3dw.instrumentBranch(94, 1, false);
        }
        bjccovmvpno3dw.instrumentRegion(94, 3);
        this.notify('status');
        return this.syncStatus();
    }
    disableSync(): void {
        bjccovmvpno3dw.instrumentFunction(95);
        bjccovmvpno3dw.instrumentRegion(95, 1);
        this.syncServer = '';
        this.endOffer();
        this.notify('status');
    }
    /** A new offer replaces the old one; a pretend tablet answers it a few seconds later. */
    pairingOffer(): PairingOffer {
        bjccovmvpno3dw.instrumentFunction(96);
        if (this.syncServer.length === 0) {
            bjccovmvpno3dw.instrumentBranch(96, 0, true);
            bjccovmvpno3dw.instrumentRegion(96, 1);
            throw new Error('sync is off');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(96, 0, false);
        }
        const hadRequest = this.request !== undefined;
        this.endOffer();
        if (hadRequest) {
            bjccovmvpno3dw.instrumentBranch(96, 1, true);
            bjccovmvpno3dw.instrumentRegion(96, 2);
            this.notify('status');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(96, 1, false);
        }
        bjccovmvpno3dw.instrumentRegion(96, 3);
        const code = stubCode(8);
        this.requestTimer = setTimeout(() => {
            bjccovmvpno3dw.instrumentFunction(97);
            this.requestTimer = -1;
            bjccovmvpno3dw.instrumentRegion(96, 4);
            this.simulatePairingRequest('Galaxy Tab S9', 'android');
        }, STUB_REQUEST_AFTER_MS);
        return {
            qrPayload: `inkstead://pair?v=1&s=${encodeURIComponent(this.syncServer)}&p=${code.replace(/-/g, '')}`,
            code: code,
            expiresMs: Date.now() + PAIRING_VALID_MS
        };
    }
    /** Stub only: a new device answers the current offer now. */
    simulatePairingRequest(deviceName: string, platform: string): void {
        bjccovmvpno3dw.instrumentFunction(98);
        bjccovmvpno3dw.instrumentRegion(98, 1);
        clearTimeout(this.requestTimer);
        this.requestTimer = -1;
        this.request = { deviceName: deviceName, platform: platform, confirmCode: stubConfirmCode() };
        this.notify('status');
    }
    pairingRequest(): PairingRequest | null | undefined {
        bjccovmvpno3dw.instrumentFunction(99);
        bjccovmvpno3dw.instrumentRegion(99, 1);
        return this.request;
    }
    answerPairing(accept: boolean): void {
        bjccovmvpno3dw.instrumentFunction(100);
        const r = this.request;
        if (r === undefined) {
            bjccovmvpno3dw.instrumentBranch(100, 0, true);
            bjccovmvpno3dw.instrumentRegion(100, 1);
            throw new Error('No device is waiting to be added.');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(100, 0, false);
        }
        this.request = undefined;
        if (accept) {
            bjccovmvpno3dw.instrumentBranch(100, 1, true);
            bjccovmvpno3dw.instrumentRegion(100, 2);
            this.added.push({
                id: `stub-device-${this.added.length + 2}`,
                name: r.deviceName,
                platform: r.platform,
                lastSeenMs: Date.now(),
                thisDevice: false
            });
        }
        else {
            bjccovmvpno3dw.instrumentBranch(100, 1, false);
        }
        bjccovmvpno3dw.instrumentRegion(100, 3);
        this.notify('status');
    }
    devices(): DeviceInfo[] {
        bjccovmvpno3dw.instrumentFunction(101);
        if (this.syncServer.length === 0) {
            bjccovmvpno3dw.instrumentBranch(101, 0, true);
            bjccovmvpno3dw.instrumentRegion(101, 1);
            return [];
        }
        else {
            bjccovmvpno3dw.instrumentBranch(101, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(101, 2);
        const own: DeviceInfo = {
            id: 'stub-device',
            name: this.syncDeviceName,
            platform: this.syncPlatform,
            lastSeenMs: Date.now(),
            thisDevice: true
        };
        return [own].concat(this.added);
    }
    revokeDevice(id: string): void {
        bjccovmvpno3dw.instrumentFunction(102);
        const left = this.added.filter((d: DeviceInfo) => { bjccovmvpno3dw.instrumentFunction(103); return d.id !== id; });
        if (left.length === this.added.length) {
            bjccovmvpno3dw.instrumentBranch(102, 0, true);
            bjccovmvpno3dw.instrumentRegion(102, 1);
            throw new Error('This device cannot revoke itself');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(102, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(102, 2);
        this.added = left;
        this.notify('status');
    }
    recoveryCode(): string {
        bjccovmvpno3dw.instrumentFunction(104);
        if (this.recovery.length === 0) {
            bjccovmvpno3dw.instrumentBranch(104, 0, true);
            bjccovmvpno3dw.instrumentRegion(104, 1);
            throw new Error('sync is off');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(104, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(104, 2);
        return this.recovery;
    }
    setOnline(online: boolean): void {
        bjccovmvpno3dw.instrumentFunction(105);
        if (this.syncOnline !== online) {
            bjccovmvpno3dw.instrumentBranch(105, 0, true);
            bjccovmvpno3dw.instrumentRegion(105, 1);
            this.syncOnline = online;
            if (online) {
                bjccovmvpno3dw.instrumentBranch(105, 1, true);
                bjccovmvpno3dw.instrumentRegion(105, 2);
                this.syncedAt = Date.now();
            }
            else {
                bjccovmvpno3dw.instrumentBranch(105, 1, false);
            }
            bjccovmvpno3dw.instrumentRegion(105, 3);
            this.notify('status');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(105, 0, false);
        }
    }
    pause(): void {
        bjccovmvpno3dw.instrumentFunction(106);
    }
    resume(): void {
        bjccovmvpno3dw.instrumentFunction(107);
    }
    syncNow(): void {
        bjccovmvpno3dw.instrumentFunction(108);
        if (this.syncServer.length > 0 && this.syncOnline) {
            bjccovmvpno3dw.instrumentBranch(108, 0, true);
            bjccovmvpno3dw.instrumentRegion(108, 1);
            this.syncedAt = Date.now();
            this.notify('status');
        }
        else {
            bjccovmvpno3dw.instrumentBranch(108, 0, false);
        }
    }
    setting(key: string): string | null | undefined {
        bjccovmvpno3dw.instrumentFunction(109);
        bjccovmvpno3dw.instrumentRegion(109, 1);
        return this.settings.get(key);
    }
    setSetting(key: string, value: string): void {
        bjccovmvpno3dw.instrumentFunction(110);
        bjccovmvpno3dw.instrumentRegion(110, 1);
        this.settings.set(key, value);
    }
    setPosition(path: string, pageId: string | null | undefined): void {
        bjccovmvpno3dw.instrumentFunction(111);
    }
    handoff(): Handoff | null | undefined {
        bjccovmvpno3dw.instrumentFunction(112);
        bjccovmvpno3dw.instrumentRegion(112, 1);
        return undefined;
    }
    private endOffer(): void {
        bjccovmvpno3dw.instrumentFunction(113);
        bjccovmvpno3dw.instrumentRegion(113, 1);
        clearTimeout(this.requestTimer);
        this.requestTimer = -1;
        this.request = undefined;
    }
    private notify(kind: ChangeKind): void {
        bjccovmvpno3dw.instrumentFunction(114);
        const observer = this.observer;
        if (observer === null) {
            bjccovmvpno3dw.instrumentBranch(114, 0, true);
            bjccovmvpno3dw.instrumentRegion(114, 1);
            return;
        }
        else {
            bjccovmvpno3dw.instrumentBranch(114, 0, false);
        }
        bjccovmvpno3dw.instrumentRegion(114, 2);
        const change: LibraryChange = { kind: kind, path: null };
        observer(change);
    }
}
/**
 * A join in the stub: shows a code, and the pretend other device adds this one after `waitMs`
 * with a sample library that has sync on. cancel() makes finish() reject.
 */
export class StubJoinPending implements JoinPending {
    private code: string = stubConfirmCode();
    private server: string;
    private deviceName: string;
    private platform: string;
    private waitMs: number;
    private cancelled: boolean = false;
    private timer: number = -1;
    private rejectWait: ((reason: Error) => void) | undefined = undefined;
    constructor(server: string, deviceName: string, platform: string, waitMs: number = STUB_JOIN_WAIT_MS) {
        bjccovmvpno3dw.instrumentFunction(116);
        bjccovmvpno3dw.instrumentRegion(116, 1);
        this.server = server;
        this.deviceName = deviceName;
        this.platform = platform;
        this.waitMs = waitMs;
    }
    confirmCode(): string {
        bjccovmvpno3dw.instrumentFunction(117);
        bjccovmvpno3dw.instrumentRegion(117, 1);
        return this.code;
    }
    finish(): Promise<InkLibrary> {
        bjccovmvpno3dw.instrumentFunction(118);
        bjccovmvpno3dw.instrumentRegion(118, 1);
        return new Promise<InkLibrary>((resolve: (lib: InkLibrary) => void, reject: (reason: Error) => void) => {
            bjccovmvpno3dw.instrumentFunction(119);
            if (this.cancelled) {
                bjccovmvpno3dw.instrumentBranch(119, 0, true);
                bjccovmvpno3dw.instrumentRegion(119, 1);
                reject(new Error('Joining was cancelled.'));
                bjccovmvpno3dw.instrumentRegion(118, 3);
                return;
            }
            else {
                bjccovmvpno3dw.instrumentBranch(119, 0, false);
            }
            bjccovmvpno3dw.instrumentRegion(118, 2);
            this.rejectWait = reject;
            this.timer = setTimeout(() => {
                bjccovmvpno3dw.instrumentFunction(122);
                this.timer = -1;
                bjccovmvpno3dw.instrumentRegion(118, 4);
                this.rejectWait = undefined;
                const lib = StubLibrary.withSamples();
                lib.enableSync(this.server, this.deviceName, this.platform);
                resolve(lib);
            }, this.waitMs);
        });
    }
    cancel(): void {
        bjccovmvpno3dw.instrumentFunction(123);
        this.cancelled = true;
        clearTimeout(this.timer);
        this.timer = -1;
        const reject = this.rejectWait;
        this.rejectWait = undefined;
        if (reject !== undefined) {
            bjccovmvpno3dw.instrumentBranch(123, 0, true);
            bjccovmvpno3dw.instrumentRegion(123, 1);
            reject(new Error('Joining was cancelled.'));
        }
        else {
            bjccovmvpno3dw.instrumentBranch(123, 0, false);
        }
    }
}
/** The pen box of the flow 2 prototype. The core seeds the same set on first run. */
export function defaultPresets(): PenPreset[] {
    bjccovmvpno3dw.instrumentFunction(124);
    bjccovmvpno3dw.instrumentRegion(124, 1);
    return [
        { id: 'black', name: 'Black', style: { tool: 'ballpoint', color: '#1A1A1AFF', width: 2.2 } },
        { id: 'blue', name: 'Blue', style: { tool: 'ballpoint', color: '#1F5FBFFF', width: 2.2 } },
        { id: 'red', name: 'Red', style: { tool: 'ballpoint', color: '#D62828FF', width: 2.2 } },
        { id: 'ink', name: 'Ink', style: { tool: 'fountain', color: '#1F5FBFFF', width: 3.4 } },
        { id: 'sketch', name: 'Sketch', style: { tool: 'pencil', color: '#6B6B6BFF', width: 2.6 } },
        { id: 'mark', name: 'Mark', style: { tool: 'highlighter', color: '#FFE14DFF', width: 16 } }
    ];
}
