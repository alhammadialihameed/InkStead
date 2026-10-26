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
let bjccovmvph52ec = new BjcCov({ version: "bjc v1.0.0", versionCode: 10000, path: "entry/src/main/ets/common/Breakpoints.ets", hash: "fb8ce7ce1fa394fabd6ac0a6586910f62ea994e8f76ca8329dd85415b940438b", lineCnt: 60, count: 0, projectPath: "", functions: { 0: { name: "Breakpoints.fromWidth", count: 0, regions: { 0: { startLoc: { line: 12, col: 3 }, endLoc: { line: 20, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 13, col: 25 }, endLoc: { line: 15, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 16, col: 25 }, endLoc: { line: 18, col: 6 }, count: 0, ignored: 0 }, 3: { startLoc: { line: 19, col: 5 }, endLoc: { line: 20, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 13, col: 9 }, endLoc: { line: 13, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 16, col: 9 }, endLoc: { line: 16, col: 23 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 0 }, 1: { name: "Breakpoints.usesSidebar", count: 0, regions: { 0: { startLoc: { line: 23, col: 3 }, endLoc: { line: 25, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 24, col: 5 }, endLoc: { line: 25, col: 4 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 1 }, 2: { name: "Breakpoints.gridColumns", count: 0, regions: { 0: { startLoc: { line: 28, col: 3 }, endLoc: { line: 33, col: 4 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 29, col: 40 }, endLoc: { line: 31, col: 6 }, count: 0, ignored: 0 }, 2: { startLoc: { line: 32, col: 5 }, endLoc: { line: 33, col: 4 }, count: 0, ignored: 0 } }, branches: { 0: { startLoc: { line: 29, col: 9 }, endLoc: { line: 29, col: 38 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 }, 1: { startLoc: { line: 32, col: 12 }, endLoc: { line: 32, col: 49 }, trueCount: 0, falseCount: 0, group: {}, ignored: 0 } }, ignored: 0, index: 2 }, 3: { name: "bumpLibrary", count: 0, regions: { 0: { startLoc: { line: 57, col: 1 }, endLoc: { line: 59, col: 2 }, count: 0, ignored: 0 }, 1: { startLoc: { line: 58, col: 3 }, endLoc: { line: 59, col: 2 }, count: 0, ignored: 0 } }, branches: {}, ignored: 0, index: 3 } }, exeLine: { 0: 7, 1: 8, 2: 9, 3: 10, 4: 12, 5: 13, 6: 14, 7: 16, 8: 17, 9: 19, 10: 23, 11: 24, 12: 28, 13: 29, 14: 30, 15: 32, 16: 37, 17: 38, 18: 39, 19: 41, 20: 43, 21: 45, 22: 47, 23: 49, 24: 51, 25: 53, 26: 57, 27: 58 } });
// SPDX-License-Identifier: GPL-3.0-or-later
/**
 * Width breakpoints, the same bounds as Android's window size classes. The ability writes
 * the current one to AppStorage under AppKeys.BREAKPOINT.
 */
export class Breakpoints {
    static readonly SM: string = 'sm';
    static readonly MD: string = 'md';
    static readonly LG: string = 'lg';
    static fromWidth(widthVp: number): string {
        bjccovmvph52ec.instrumentFunction(0);
        if (widthVp >= 840) {
            bjccovmvph52ec.instrumentBranch(0, 0, true);
            bjccovmvph52ec.instrumentRegion(0, 1);
            return Breakpoints.LG;
        }
        else {
            bjccovmvph52ec.instrumentBranch(0, 0, false);
        }
        if (widthVp >= 600) {
            bjccovmvph52ec.instrumentBranch(0, 1, true);
            bjccovmvph52ec.instrumentRegion(0, 2);
            return Breakpoints.MD;
        }
        else {
            bjccovmvph52ec.instrumentBranch(0, 1, false);
        }
        bjccovmvph52ec.instrumentRegion(0, 3);
        return Breakpoints.SM;
    }
    /** The permanent sidebar needs the full tablet width; narrower windows get tabs. */
    static usesSidebar(breakpoint: string): boolean {
        bjccovmvph52ec.instrumentFunction(1);
        bjccovmvph52ec.instrumentRegion(1, 1);
        return breakpoint === Breakpoints.LG;
    }
    /** Columns of the library grid. */
    static gridColumns(breakpoint: string): number {
        bjccovmvph52ec.instrumentFunction(2);
        if (breakpoint === Breakpoints.LG) {
            bjccovmvph52ec.instrumentBranch(2, 0, true);
            bjccovmvph52ec.instrumentRegion(2, 1);
            return 4;
        }
        else {
            bjccovmvph52ec.instrumentBranch(2, 0, false);
        }
        bjccovmvph52ec.instrumentRegion(2, 2);
        return breakpoint === Breakpoints.MD ? (bjccovmvph52ec.instrumentBranch(2, 1, true), 3) : (bjccovmvph52ec.instrumentBranch(2, 1, false), 2);
    }
}
/** AppStorage keys. Decorators need literals, so @StorageProp repeats these strings. */
export class AppKeys {
    static readonly BREAKPOINT: string = 'inkstead.breakpoint';
    static readonly COLOR_MODE: string = 'inkstead.colorMode';
    /** Time the app last went to the background; the editor saves when it changes. */
    static readonly BACKGROUND_AT: string = 'inkstead.backgroundAt';
    /** Time the app last came to the foreground; the library reindexes when it changes. */
    static readonly FOREGROUND_AT: string = 'inkstead.foregroundAt';
    /** The device's own color mode, kept so "System" can be restored after Light or Dark. */
    static readonly SYSTEM_COLOR_MODE: string = 'inkstead.systemColorMode';
    /** True when pages turn dark gray in the dark theme (PAG-23 "Tinted"). */
    static readonly TINTED_PAGES: string = 'inkstead.tintedPages';
    /** True when the app language is written right to left. */
    static readonly RTL: string = 'inkstead.rtl';
    /** Bumped when the app language changes, so the page rebuilds with the new strings. */
    static readonly LANGUAGE_EPOCH: string = 'inkstead.languageEpoch';
    /** Bumped after any change to the library tree, so every list reloads. */
    static readonly LIBRARY_VERSION: string = 'inkstead.libraryVersion';
}
/** Tells every list that the library changed. */
export function bumpLibrary(): void {
    bjccovmvph52ec.instrumentFunction(3);
    bjccovmvph52ec.instrumentRegion(3, 1);
    AppStorage.setOrCreate<number>(AppKeys.LIBRARY_VERSION, (AppStorage.get<number>(AppKeys.LIBRARY_VERSION) ?? 0) + 1);
}
