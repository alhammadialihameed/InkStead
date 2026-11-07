// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { PageSummary, PenPreset } from 'libinkstead_ohos.so';
import { OutlineItem } from '../main/ets/canvas/CanvasApi';
import { parseSeen, TipSession, Tips, TipStore } from '../main/ets/common/Onboarding';
import {
  cleanPresetName,
  folderOf,
  groupPages,
  headingOf,
  movePreset,
  orderTemplates,
  paperSizeName
} from '../main/ets/editor/EditorFlow2';

function pages(n: number): PageSummary[] {
  const out: PageSummary[] = [];
  for (let i = 0; i < n; i++) {
    out.push({ id: `p${i}`, index: i, template: 'lined', width: 595.28, height: 841.89, bookmarked: false, modifiedMs: i, kind: 'paper', locked: false });
  }
  return out;
}

function heading(title: string, page: number, y: number, parent: string, deleted: boolean): OutlineItem {
  return { id: `o-${title}`, title: title, pageId: `p${page}`, y: y, parent: parent, order: 'a', pageDeleted: deleted };
}

function preset(id: string): PenPreset {
  return { id: id, name: id, style: { tool: 'ballpoint', color: '#000000FF', width: 1 } };
}

class MemoryTips implements TipStore {
  on: boolean = true;
  seen: string = '';

  readOn(): boolean {
    return this.on;
  }

  writeOn(on: boolean): void {
    this.on = on;
  }

  readSeen(): string {
    return this.seen;
  }

  writeSeen(seen: string): void {
    this.seen = seen;
  }

  seenAt: string = '';

  readSeenAt(): string {
    return this.seenAt;
  }

  writeSeenAt(seenAt: string): void {
    this.seenAt = seenAt;
  }
}

/** Flow 2 recheck: page groups, the context line, pen reorder, paper names and the write hint. */
export default function editorFlow2Test() {
  describe('EditorFlow2', () => {
    it('pagesGroupUnderTheirHeadings', 0, () => {
      const ps = pages(6);
      const outline = [
        heading('Lab 4: the pendulum', 4, 50, '', false),
        heading('Goal', 4, 120, 'o-Lab 4: the pendulum', false),
        heading('Lab 3: springs', 1, 50, '', false)
      ];
      const groups = groupPages(ps, outline);
      expect(groups.length).assertEqual(3);
      expect(groups[0].title).assertEqual('');
      expect(groups[0].indices.join(',')).assertEqual('0');
      expect(groups[1].title).assertEqual('Lab 3: springs');
      expect(groups[1].indices.join(',')).assertEqual('1,2,3');
      expect(groups[2].firstIndex).assertEqual(4);
      expect(groups[2].indices.join(',')).assertEqual('4,5');
      expect(headingOf(3, ps, outline)).assertEqual('Lab 3: springs');
      expect(headingOf(0, ps, outline)).assertEqual('');
    });

    it('withoutHeadingsThePlainGridStays', 0, () => {
      expect(groupPages(pages(3), []).length).assertEqual(0);
      expect(groupPages(pages(3), [heading('Goal', 1, 0, 'x', false), heading('Old', 2, 0, '', true)]).length).assertEqual(0);
      const two = groupPages(pages(2), [heading('Second', 0, 300, '', false), heading('First', 0, 20, '', false)]);
      expect(two.length).assertEqual(1);
      expect(two[0].title).assertEqual('First');
    });

    it('contextLineNamesTheFolder', 0, () => {
      expect(folderOf('School/Physics lab.inkstead')).assertEqual('School');
      expect(folderOf('School/Physics/Lab.inkstead')).assertEqual('Physics');
      expect(folderOf('Lab.inkstead')).assertEqual('');
    });

    it('savedPensMoveAndRename', 0, () => {
      const ps = [preset('a'), preset('b'), preset('c'), preset('d')];
      expect(movePreset(ps, 0, 2).map((p: PenPreset) => p.id).join('')).assertEqual('bcad');
      expect(movePreset(ps, 3, -5).map((p: PenPreset) => p.id).join('')).assertEqual('dabc');
      expect(movePreset(ps, 1, 1) === ps).assertTrue();
      expect(movePreset(ps, 9, 0) === ps).assertTrue();
      expect(cleanPresetName('  Ink ')).assertEqual('Ink');
      expect(cleanPresetName('   ')).assertEqual('');
      expect(cleanPresetName('xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx').length).assertEqual(24);
    });

    it('paperSizesAndOrder', 0, () => {
      expect(paperSizeName(595.28, 841.89)).assertEqual('A4');
      expect(paperSizeName(841.89, 595.28)).assertEqual('A4');
      expect(paperSizeName(612, 792)).assertEqual('Letter');
      expect(paperSizeName(420, 595)).assertEqual('A5');
      expect(paperSizeName(500, 900)).assertEqual('');
      expect(orderTemplates(['dotted', 'music', 'grid', 'lined', 'blank']).join(',')).assertEqual('blank,lined,grid,dotted,music');
    });

    it('theWriteHintShowsOnceAndNeverAgain', 0, () => {
      const store = new MemoryTips();
      const session = new TipSession();
      const tips = new Tips(store, session);
      expect(tips.offer('writeHint')).assertTrue();
      tips.dismiss();
      expect(tips.offer('writeHint')).assertFalse();
      session.newOpen();
      expect(new Tips(store, new TipSession()).offer('writeHint')).assertFalse();
      expect(parseSeen(store.seen).join(',')).assertEqual('writeHint');
      const off = new MemoryTips();
      off.on = false;
      expect(new Tips(off, new TipSession()).offer('writeHint')).assertFalse();
    });
  });
}
