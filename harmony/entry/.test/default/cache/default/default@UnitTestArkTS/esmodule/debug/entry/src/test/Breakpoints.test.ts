import { describe, expect, it } from "@normalized:N&&&@ohos/hypium/index&1.0.19";
import { Breakpoints } from "@normalized:N&&&entry/src/main/ets/common/Breakpoints&";
export default function breakpointsTest() {
    describe('Breakpoints', () => {
        it('usesSidebarOnlyFromExpandedWidth', 0, () => {
            expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(390))).assertFalse();
            expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(800))).assertFalse();
            expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(840))).assertTrue();
            expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(1280))).assertTrue();
        });
        it('picksGridColumnsPerBreakpoint', 0, () => {
            expect(Breakpoints.gridColumns(Breakpoints.SM)).assertEqual(2);
            expect(Breakpoints.gridColumns(Breakpoints.MD)).assertEqual(3);
            expect(Breakpoints.gridColumns(Breakpoints.LG)).assertEqual(4);
        });
    });
}
