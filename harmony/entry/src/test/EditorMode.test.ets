// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { MdSpan } from 'libinkstead_ohos.so';
import {
  applyTextStyle, currentTextStyle, EditorModeStore, textStyleOfLine
} from '../main/ets/markdown/EditorMode';
import { ActiveRange, LineEdit, styleRuns, StyleRun, togglePrefix, wrapSelection } from '../main/ets/markdown/MdRuns';

function freshStore(): EditorModeStore {
  const map: Map<string, string> = new Map<string, string>();
  return new EditorModeStore((key: string): string => map.get(key) ?? '', (key: string, value: string) => {
    if (value.length === 0) {
      map.delete(key);
    } else {
      map.set(key, value);
    }
  });
}

function applied(text: string, edit: LineEdit): string {
  return text.substring(0, edit.start) + edit.insert + text.substring(edit.start + edit.len);
}

// #184: which editor a note opens in, the edits of the Simple bar, and the hidden marks.
export default function editorModeTest() {
  describe('EditorMode', () => {
    it('simpleIsTheDefault', 0, () => {
      const s = freshStore();
      expect(s.deviceDefault()).assertEqual('simple');
      expect(s.override('a.md')).assertUndefined();
      expect(s.openMode('a.md')).assertEqual('simple');
    });

    it('forThisNoteOnlySetsAnOverride', 0, () => {
      const s = freshStore();
      s.choose('advanced', 'a.md', false);
      expect(s.openMode('a.md')).assertEqual('advanced');
      expect(s.openMode('b.md')).assertEqual('simple');
      expect(s.deviceDefault()).assertEqual('simple');
    });

    it('forEveryNoteSetsTheDefaultAndClearsTheOverride', 0, () => {
      const s = freshStore();
      s.choose('advanced', 'a.md', false);
      s.choose('simple', 'b.md', false);
      s.choose('advanced', 'b.md', true);
      expect(s.deviceDefault()).assertEqual('advanced');
      expect(s.override('b.md')).assertUndefined();
      expect(s.openMode('c.md')).assertEqual('advanced');
      s.choose('simple', 'c.md', false);
      expect(s.openMode('c.md')).assertEqual('simple');
      s.restoreDefault();
      expect(s.deviceDefault()).assertEqual('simple');
      expect(s.openMode('a.md')).assertEqual('advanced');
    });

    it('textStylesReplaceTheLineMarker', 0, () => {
      expect(applied('Hello', applyTextStyle('Hello', 0, 'title'))).assertEqual('# Hello');
      expect(applied('# Hello', applyTextStyle('# Hello', 3, 'heading'))).assertEqual('## Hello');
      expect(applied('## Hello', applyTextStyle('## Hello', 3, 'subheading'))).assertEqual('### Hello');
      expect(applied('### Hello', applyTextStyle('### Hello', 5, 'body'))).assertEqual('Hello');
      expect(applied('## Hello', applyTextStyle('## Hello', 0, 'quote'))).assertEqual('> Hello');
      expect(applied('one\ntwo', applyTextStyle('one\ntwo', 5, 'heading'))).assertEqual('one\n## two');
      expect(applyTextStyle('Hello', 3, 'title').caret).assertEqual(5);
      expect(textStyleOfLine('#tag')).assertEqual('body');
      expect(currentTextStyle('a\n## b', 4)).assertEqual('heading');
    });

    it('theBarsOtherButtonsWritePlainMarkdown', 0, () => {
      expect(applied('a word', wrapSelection('a word', 2, 6, '**', '**'))).assertEqual('a **word**');
      expect(applied('milk', togglePrefix('milk', 0, '- '))).assertEqual('- milk');
      expect(applied('- milk', togglePrefix('- milk', 0, '- [ ] '))).assertEqual('- [ ] milk');
      expect(applied('Plan', wrapSelection('Plan', 0, 4, '[[', ']]'))).assertEqual('[[Plan]]');
    });

    it('simpleHidesTheMarksOnTheCursorLineToo', 0, () => {
      const spans: MdSpan[] = [
        { start: 0, end: 2, kind: 'syntax', level: 0 },
        { start: 0, end: 8, kind: 'bold', level: 0 },
        { start: 6, end: 8, kind: 'syntax', level: 0 }
      ];
      const onLine = styleRuns('**bold**', spans, 'live', new ActiveRange(0, 8));
      const none = styleRuns('**bold**', spans, 'live', new ActiveRange(-2, -2));
      expect(onLine.filter((r: StyleRun) => r.style.hidden).length).assertEqual(0);
      expect(none.filter((r: StyleRun) => r.style.hidden).length).assertEqual(2);
    });
  });
}
