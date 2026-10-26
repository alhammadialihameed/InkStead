// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Breakpoints } from '../main/ets/common/Breakpoints';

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
