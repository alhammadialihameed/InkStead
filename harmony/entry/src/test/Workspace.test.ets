// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Breakpoints } from '../main/ets/common/Breakpoints';
import { Workspace, WorkspaceTab } from 'libinkstead_ohos.so';
import {
  activateTab,
  clampPipFrame,
  closeOtherTabs,
  closeSplit,
  closeTab,
  closeTabsWhere,
  defaultPipFrame,
  emptyWorkspace,
  floatTab,
  MAX_TABS,
  neighbourOf,
  normalizeWorkspace,
  openBeside,
  openTab,
  paneBreakpoint,
  pipIndex,
  PipFrame,
  pipToFront,
  ratioAt,
  renameTab,
  sameWorkspace,
  setSplitRatio,
  splitIndex,
  swapSides,
  tabName,
  unfloat
} from '../main/ets/workspace/WorkspaceModel';
import { fragmentText, imageExtOf } from '../main/ets/workspace/PaneDrop';
import { loadWorkspace, saveWorkspace } from '../main/ets/workspace/WorkspaceStore';
import { StubLibrary } from '../main/ets/core/StubCore';

function paths(w: Workspace): string {
  return w.tabs.map((t: WorkspaceTab) => t.path).join(',');
}

/** Tabs a, b, c, d with `active` in front. */
function four(active: number): Workspace {
  let w = emptyWorkspace();
  w = openTab(w, 'a.md', null);
  w = openTab(w, 'b.md', null);
  w = openTab(w, 'c.md', null);
  w = openTab(w, 'd.md', null);
  return activateTab(w, active);
}

export default function workspaceTest() {
  describe('WorkspaceModel', () => {
    it('opensTabsRightOfTheActiveOne', 0, () => {
      let w = openTab(emptyWorkspace(), 'a.md', null);
      expect(paths(w)).assertEqual('a.md');
      expect(w.active).assertEqual(0);
      w = openTab(w, 'b.md', null);
      w = activateTab(w, 0);
      w = openTab(w, 'c.md', null);
      expect(paths(w)).assertEqual('a.md,c.md,b.md');
      expect(w.active).assertEqual(1);
    });

    it('activatesAnExistingTabInsteadOfOpeningItAgain', 0, () => {
      let w = four(3);
      w = openTab(w, 'b.md', 'p-2');
      expect(w.tabs.length).assertEqual(4);
      expect(w.active).assertEqual(1);
      expect(w.tabs[1].page).assertEqual('p-2');
      // Without a page, the remembered one stays.
      w = openTab(w, 'b.md', null);
      expect(w.tabs[1].page).assertEqual('p-2');
    });

    it('keepsTheSplitAndTheWindowWhenATabOpensBeforeThem', 0, () => {
      let w = openBeside(four(0), 2);
      w = floatTab(w, 3);
      w = openTab(w, 'e.md', null);
      expect(paths(w)).assertEqual('a.md,e.md,b.md,c.md,d.md');
      expect(w.active).assertEqual(1);
      expect(splitIndex(w)).assertEqual(3);
      expect(pipIndex(w)).assertEqual(4);
    });

    it('closesTheLeftmostTabOffScreenPastTheLimit', 0, () => {
      let w = emptyWorkspace();
      for (let i = 0; i < MAX_TABS; i++) {
        w = openTab(w, `${i}.md`, null);
      }
      w = activateTab(w, 0);
      w = openTab(w, 'new.md', null);
      expect(w.tabs.length).assertEqual(MAX_TABS);
      // 0.md was in front before the new tab took its place; it is the leftmost one off screen.
      expect(w.tabs[0].path).assertEqual('new.md');
      expect(w.tabs[w.active].path).assertEqual('new.md');
      expect(w.tabs[1].path).assertEqual('1.md');
    });

    it('findsTheNeighbourOnTheRightElseTheLeft', 0, () => {
      const w = four(0);
      expect(neighbourOf(w, 1)).assertEqual(2);
      expect(neighbourOf(w, 3)).assertEqual(2);
      expect(neighbourOf(openTab(emptyWorkspace(), 'a.md', null), 0)).assertEqual(-1);
    });

    it('closingTheActiveTabBringsTheNeighbourToTheFront', 0, () => {
      let w = closeTab(four(1), 1);
      expect(paths(w)).assertEqual('a.md,c.md,d.md');
      expect(w.tabs[w.active].path).assertEqual('c.md');
      w = closeTab(w, 2);
      expect(w.tabs[w.active].path).assertEqual('c.md');
      w = activateTab(w, 1);
      w = closeTab(w, 1);
      expect(paths(w)).assertEqual('a.md');
      expect(w.active).assertEqual(0);
    });

    it('closingAnotherTabKeepsTheOneInFront', 0, () => {
      const w = closeTab(four(3), 0);
      expect(w.tabs[w.active].path).assertEqual('d.md');
    });

    it('closingTheLastTabLeavesNothing', 0, () => {
      const w = closeTab(setSplitRatio(openTab(emptyWorkspace(), 'a.md', null), 0.3), 0);
      expect(w.tabs.length).assertEqual(0);
      expect(w.split).assertNull();
      expect(w.pip).assertNull();
      expect(w.splitRatio).assertEqual(0.3);
      expect(closeTab(w, 0).tabs.length).assertEqual(0);
    });

    it('closesOtherTabs', 0, () => {
      const w = closeOtherTabs(floatTab(openBeside(four(0), 1), 2), 3);
      expect(paths(w)).assertEqual('d.md');
      expect(w.active).assertEqual(0);
      expect(w.split).assertNull();
      expect(w.pip).assertNull();
    });

    it('opensATabBeside', 0, () => {
      let w = openBeside(four(0), 2);
      expect(w.active).assertEqual(0);
      expect(splitIndex(w)).assertEqual(2);
      // The tab in front goes beside: its neighbour takes the leading pane.
      w = openBeside(four(1), 1);
      expect(w.active).assertEqual(2);
      expect(splitIndex(w)).assertEqual(1);
      // One tab cannot be split.
      w = openBeside(openTab(emptyWorkspace(), 'a.md', null), 0);
      expect(w.split).assertNull();
    });

    it('tappingTheSplitTabSwapsTheSides', 0, () => {
      let w = openBeside(four(0), 2);
      w = activateTab(w, 2);
      expect(w.active).assertEqual(2);
      expect(splitIndex(w)).assertEqual(0);
      w = swapSides(w);
      expect(w.active).assertEqual(0);
      expect(splitIndex(w)).assertEqual(2);
      w = activateTab(w, 3);
      expect(w.active).assertEqual(3);
      expect(splitIndex(w)).assertEqual(2);
    });

    it('closingASplitSideLeavesOnePane', 0, () => {
      let w = closeTab(openBeside(four(0), 2), 2);
      expect(w.split).assertNull();
      expect(w.tabs[w.active].path).assertEqual('a.md');
      // The leading tab closes and its neighbour was beside it: that one fills the screen.
      w = closeTab(openBeside(four(0), 1), 0);
      expect(w.tabs[w.active].path).assertEqual('b.md');
      expect(w.split).assertNull();
      w = closeSplit(openBeside(four(0), 1));
      expect(w.split).assertNull();
      expect(w.active).assertEqual(0);
    });

    it('floatsATabAndBringsItBack', 0, () => {
      let w = floatTab(four(0), 2);
      expect(pipIndex(w)).assertEqual(2);
      expect(w.active).assertEqual(0);
      w = unfloat(w);
      expect(w.pip).assertNull();
      expect(w.tabs.length).assertEqual(4);
      w = floatTab(w, 0);
      expect(pipIndex(w)).assertEqual(0);
      expect(w.active).assertEqual(1);
      w = pipToFront(w);
      expect(w.active).assertEqual(0);
      expect(w.pip).assertNull();
    });

    it('floatingTheActiveTabOfASplitLeavesTheOtherSide', 0, () => {
      let w = floatTab(openBeside(four(0), 3), 0);
      expect(w.active).assertEqual(3);
      expect(w.split).assertNull();
      expect(pipIndex(w)).assertEqual(0);
      // The floating tab goes beside: it leaves the window.
      w = openBeside(w, 0);
      expect(splitIndex(w)).assertEqual(0);
      expect(w.pip).assertNull();
      // Tapping the floating tab's chip brings it to the leading pane.
      w = activateTab(floatTab(four(0), 2), 2);
      expect(w.active).assertEqual(2);
      expect(w.pip).assertNull();
    });

    it('neverShowsOneTabInTwoPlaces', 0, () => {
      const bad: Workspace = {
        tabs: [{ path: 'a.md', page: null }, { path: 'b.md', page: null }, { path: 'a.md', page: 'x' }],
        active: 0, split: 2, splitRatio: 0.95, pip: 0
      };
      const w = normalizeWorkspace(bad);
      expect(paths(w)).assertEqual('a.md,b.md');
      expect(w.split).assertNull();
      expect(w.pip).assertNull();
      expect(w.splitRatio).assertEqual(0.8);
      const empty: Workspace = { tabs: [{ path: '', page: null }], active: 7, split: 9, splitRatio: Number.NaN, pip: null };
      const e = normalizeWorkspace(empty);
      expect(e.tabs.length).assertEqual(0);
      expect(e.active).assertEqual(0);
      expect(e.splitRatio).assertEqual(0.5);
    });

    it('followsRenamesAndClosesMatchingTabs', 0, () => {
      let w = renameTab(openBeside(four(0), 1), 'b.md', 'B.md');
      expect(w.tabs[1].path).assertEqual('B.md');
      expect(splitIndex(w)).assertEqual(1);
      w = closeTabsWhere(w, (p: string) => p === 'a.md' || p === 'c.md');
      expect(paths(w)).assertEqual('B.md,d.md');
      expect(w.tabs[w.active].path).assertEqual('B.md');
    });

    it('comparesWorkspaces', 0, () => {
      expect(sameWorkspace(four(1), four(1))).assertTrue();
      expect(sameWorkspace(four(1), four(2))).assertFalse();
      expect(sameWorkspace(four(1), setSplitRatio(four(1), 0.4))).assertFalse();
    });

    it('keepsTheRatioAndTheWindowInBounds', 0, () => {
      expect(setSplitRatio(four(0), 0.1).splitRatio).assertEqual(0.2);
      expect(ratioAt(300, 1000, false)).assertEqual(0.3);
      expect(ratioAt(300, 1000, true)).assertEqual(0.7);
      expect(ratioAt(10, 1000, false)).assertEqual(0.2);
      const f = defaultPipFrame(1200, 800, false);
      expect(f.width).assertEqual(320);
      expect(f.height).assertEqual(420);
      expect(f.x).assertEqual(1200 - 320 - 16);
      expect(f.y).assertEqual(800 - 420 - 16);
      expect(defaultPipFrame(1200, 800, true).x).assertEqual(16);
      const moved = clampPipFrame(new PipFrame(5000, -40, 100, 2000), 1200, 800);
      expect(moved.width).assertEqual(240);
      expect(moved.height).assertEqual(800 - 32);
      expect(moved.x).assertEqual(1200 - 240 - 16);
      expect(moved.y).assertEqual(16);
    });

    it('namesTabs', 0, () => {
      expect(tabName('Physics/Waves.md')).assertEqual('Waves');
      expect(tabName('Lab book.ink')).assertEqual('Lab book');
      expect(tabName('.hidden')).assertEqual('.hidden');
    });
  });

  // HDS sizes: the editor in a pane lays itself out by the pane, not the window (12 vp divider, as WorkspaceView).
  describe('WorkspacePaneBreakpoint', () => {
    it('splitsAn840WindowIntoTwoPhonePanes', 0, () => {
      expect(Breakpoints.fromWidth(840)).assertEqual(Breakpoints.LG);
      expect(paneBreakpoint('leading', 840, 0.5, 12)).assertEqual(Breakpoints.SM);
      expect(paneBreakpoint('trailing', 840, 0.5, 12)).assertEqual(Breakpoints.SM);
      expect(paneBreakpoint('pip', 840, 0.5, 12)).assertEqual(Breakpoints.SM);
      // Alone, the editor follows the window.
      expect(paneBreakpoint('single', 840, 0.5, 12)).assertEqual('');
      expect(Breakpoints.effective(paneBreakpoint('single', 840, 0.5, 12), Breakpoints.LG)).assertEqual(Breakpoints.LG);
    });

    it('splitsA1280WindowByEachPanesWidth', 0, () => {
      // 1268 vp to share: 634 a side at the middle.
      expect(paneBreakpoint('leading', 1280, 0.5, 12)).assertEqual(Breakpoints.MD);
      expect(paneBreakpoint('trailing', 1280, 0.5, 12)).assertEqual(Breakpoints.MD);
      // Divider dragged to 70 %: 887.6 and 380.4 vp.
      expect(paneBreakpoint('leading', 1280, 0.7, 12)).assertEqual(Breakpoints.LG);
      expect(paneBreakpoint('trailing', 1280, 0.7, 12)).assertEqual(Breakpoints.SM);
      // Past the bound the ratio stops at 80 %.
      expect(paneBreakpoint('leading', 1280, 0.95, 12)).assertEqual(Breakpoints.LG);
      expect(paneBreakpoint('trailing', 1280, 0.95, 12)).assertEqual(Breakpoints.SM);
      expect(paneBreakpoint('single', 1280, 0.5, 12)).assertEqual('');
    });

    it('keepsTheFloatingWindowAPhone', 0, () => {
      expect(paneBreakpoint('pip', 1280, 0.5, 12)).assertEqual(Breakpoints.SM);
      expect(paneBreakpoint('pip', 0, 0.5, 12)).assertEqual(Breakpoints.SM);
      expect(Breakpoints.effective(paneBreakpoint('pip', 1280, 0.5, 12), Breakpoints.LG)).assertEqual(Breakpoints.SM);
    });

    it('followsTheWindowUntilMeasured', 0, () => {
      expect(paneBreakpoint('leading', 0, 0.5, 12)).assertEqual('');
      expect(paneBreakpoint('trailing', Number.NaN, 0.5, 12)).assertEqual('');
      // A ratio that isn't a number shares the width in half.
      expect(paneBreakpoint('leading', 1280, Number.NaN, 12)).assertEqual(Breakpoints.MD);
    });
  });

  describe('WorkspaceDrop', () => {
    it('readsTheTextOfAFragment', 0, () => {
      const frag = '{"format":"org.inkstead.inkj","version":1,"strokes":[],"objects":[' +
        '{"type":"text","md":"First"},{"type":"image","src":"a.png"},{"type":"text","md":"  Second "}]}';
      expect(fragmentText(frag)).assertEqual('First\n\nSecond');
      expect(fragmentText('not json')).assertEqual('');
    });

    it('findsTheImageExtension', 0, () => {
      expect(imageExtOf('file://media/Photo/1/IMG_1.JPG')).assertEqual('jpg');
      expect(imageExtOf('file://docs/a.b/picture')).assertEqual('png');
      expect(imageExtOf('file://x/y.webp?t=1')).assertEqual('webp');
    });
  });

  describe('WorkspaceStub', () => {
    it('savesTheTabsThroughTheLibrary', 0, () => {
      const lib = StubLibrary.withSamples();
      expect(loadWorkspace(lib).tabs.length).assertEqual(0);
      const note = lib.createNote('', 'Tabbed');
      const other = lib.createNote('', 'Other');
      let w = openTab(emptyWorkspace(), note.path, null);
      w = openTab(w, other.path, null);
      w = openTab(w, note.path, null);
      const kept = saveWorkspace(lib, openBeside(w, 1));
      expect(kept.tabs.length).assertEqual(2);
      expect(kept.active).assertEqual(0);
      expect(splitIndex(kept)).assertEqual(1);
      expect(sameWorkspace(loadWorkspace(lib), kept)).assertTrue();
    });

    it('dropsTabsOfDeletedItems', 0, () => {
      const lib = StubLibrary.withSamples();
      const a = lib.createNote('', 'Keep');
      const b = lib.createNote('', 'Gone');
      saveWorkspace(lib, openTab(openTab(emptyWorkspace(), a.path, null), b.path, null));
      lib.trashItem(b.path);
      const w = loadWorkspace(lib);
      expect(paths(w)).assertEqual(a.path);
      expect(w.active).assertEqual(0);
    });
  });
}
