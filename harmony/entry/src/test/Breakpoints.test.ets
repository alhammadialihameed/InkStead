// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Breakpoints } from '../main/ets/common/Breakpoints';
import { NavItem, PHONE_NOTES_MENU } from '../main/ets/common/Destinations';
import { stubParse, TOOLBAR_OFFER } from '../main/ets/common/DisplaySettings';
import { drawsTrayObjects, hasTrayObject } from '../main/ets/editor/TrayObject';

export default function breakpointsTest() {
  describe('Breakpoints', () => {
    // Flow 1 (QA-HM-2): the library's side bar from md; only a phone has the Notes home.
    it('givesTheLibraryASideBarFromMd', 0, () => {
      expect(Breakpoints.libraryHasSidebar(Breakpoints.SM)).assertFalse();
      expect(Breakpoints.libraryHasSidebar(Breakpoints.MD)).assertTrue();
      expect(Breakpoints.libraryHasSidebar(Breakpoints.LG)).assertTrue();
    });

    it('usesSidebarOnlyFromExpandedWidth', 0, () => {
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(390))).assertFalse();
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(800))).assertFalse();
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(840))).assertTrue();
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(1280))).assertTrue();
    });

    // Per device (as Android's AppLayoutWindowsTest): the sidebar from 840 vp, the tab bar below,
    // the unfolded foldable and the tablet in portrait included.
    it('eachDeviceWindowGetsItsLayout', 0, () => {
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(412))).assertFalse(); // phone
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(360))).assertFalse(); // foldable, folded
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(673))).assertFalse(); // foldable, unfolded
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(800))).assertFalse(); // tablet, portrait
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(1280))).assertTrue(); // tablet, landscape
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(915))).assertTrue(); // phone, landscape
      expect(Breakpoints.usesSidebar(Breakpoints.fromWidth(839))).assertFalse();
      expect(Breakpoints.isPhone(Breakpoints.fromWidth(673))).assertFalse();
    });

    it('picksGridColumnsPerBreakpoint', 0, () => {
      expect(Breakpoints.gridColumns(Breakpoints.SM)).assertEqual(2);
      expect(Breakpoints.gridColumns(Breakpoints.MD)).assertEqual(3);
      expect(Breakpoints.gridColumns(Breakpoints.LG)).assertEqual(4);
      // Flow 1's library grid: 3 on a phone (2 at the largest text), 5 in a landscape tablet's pane, 4 in portrait.
      expect(Breakpoints.libraryGridColumns(true, 360, 1, 2)).assertEqual(3);
      expect(Breakpoints.libraryGridColumns(true, 360, 1.75, 2)).assertEqual(2);
      expect(Breakpoints.libraryGridColumns(false, 916, 1, 4)).assertEqual(5);
      expect(Breakpoints.libraryGridColumns(false, 800, 1, 3)).assertEqual(4);
      expect(Breakpoints.libraryGridColumns(false, 0, 1, 4)).assertEqual(4);
    });

    it('treatsOnlyTheSmallBreakpointAsAPhone', 0, () => {
      expect(Breakpoints.isPhone(Breakpoints.fromWidth(360))).assertTrue();
      expect(Breakpoints.isPhone(Breakpoints.fromWidth(599))).assertTrue();
      expect(Breakpoints.isPhone(Breakpoints.fromWidth(600))).assertFalse();
      expect(Breakpoints.isPhone(Breakpoints.fromWidth(1280))).assertFalse();
    });

    it('floatsTheToolbarOnAPhone', 0, () => {
      expect(Breakpoints.toolbarPosition(Breakpoints.SM, 'left')).assertEqual('floating');
      expect(Breakpoints.toolbarPosition(Breakpoints.SM, 'top')).assertEqual('floating');
      expect(Breakpoints.toolbarPosition(Breakpoints.MD, 'left')).assertEqual('left');
      expect(Breakpoints.toolbarPosition(Breakpoints.LG, 'right')).assertEqual('right');
    });

    it('listsPinnedInThePhoneNotesMenu', 0, () => {
      const ids: string[] = PHONE_NOTES_MENU.map((item: NavItem) => item.id);
      expect(ids.indexOf('recent')).assertEqual(0);
      expect(ids.indexOf('pinned')).assertEqual(1);
      expect(ids.indexOf('trash')).assertEqual(ids.length - 1);
    });

    it('aPhoneTrayShowsTheDrawnPens', 0, () => {
      // #175 on HarmonyOS (e2-phone-write): the phone's floating tray draws the design's pens, not
      // line glyphs; only a tray on a side or in e-ink mode keeps the icons.
      const position = Breakpoints.toolbarPosition(Breakpoints.SM, 'left');
      expect(position).assertEqual('floating');
      expect(drawsTrayObjects(position !== 'floating' && position !== 'top', false)).assertTrue();
      expect(drawsTrayObjects(true, false)).assertFalse();
      expect(drawsTrayObjects(false, true)).assertFalse();
      const phone = Breakpoints.trayTools(stubParse('', TOOLBAR_OFFER).tools, true);
      expect(phone.length).assertLarger(0);
      for (const tool of phone) {
        expect(hasTrayObject(tool)).assertTrue();
      }
    });

    // HDS component-level breakpoints: a pane's own width; '' (the window's) until measured.
    it('givesAPaneItsOwnBreakpoint', 0, () => {
      expect(Breakpoints.ofPane(0)).assertEqual('');
      expect(Breakpoints.ofPane(-1)).assertEqual('');
      expect(Breakpoints.ofPane(Number.NaN)).assertEqual('');
      expect(Breakpoints.ofPane(320)).assertEqual(Breakpoints.SM);
      expect(Breakpoints.ofPane(599)).assertEqual(Breakpoints.SM);
      expect(Breakpoints.ofPane(600)).assertEqual(Breakpoints.MD);
      expect(Breakpoints.ofPane(840)).assertEqual(Breakpoints.LG);
      expect(Breakpoints.effective('', Breakpoints.LG)).assertEqual(Breakpoints.LG);
      expect(Breakpoints.effective(Breakpoints.SM, Breakpoints.LG)).assertEqual(Breakpoints.SM);
      expect(Breakpoints.effective(Breakpoints.MD, Breakpoints.SM)).assertEqual(Breakpoints.MD);
    });

    it('keepsSevenToolsInTheOrderOnAPhone', 0, () => {
      const tools: string[] = ['laser', 'ballpoint', 'fountain', 'pencil', 'highlighter', 'eraser', 'lasso', 'shape', 'text', 'more'];
      const phone = Breakpoints.trayTools(tools, true);
      expect(phone.length).assertEqual(Breakpoints.PHONE_TRAY_TOOLS);
      expect(phone[0]).assertEqual('laser');
      expect(phone[6]).assertEqual('lasso');
      expect(phone.indexOf('more')).assertEqual(-1);
      expect(Breakpoints.trayTools(tools, false).length).assertEqual(9);
    });
  });
}
