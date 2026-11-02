// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AiAnchor, AiAssistant, AiLocalStatus, AiPassage } from 'libinkstead_ohos.so';
import {
  clock,
  hasLocalModels,
  insertBlock,
  insertOffset,
  isExternal,
  isMostlyRtl,
  localReady,
  notebookOfRecording,
  offsetOfLine,
  parentOf,
  parseFailure,
  parseFolders,
  parseTags,
  stem,
  targetOf
} from '../main/ets/ai/AiModel';

function passage(anchor: AiAnchor, path: string): AiPassage {
  const p: AiPassage = {
    id: 'c1',
    n: 1,
    path: path,
    kind: 'note',
    anchor: anchor,
    label: '',
    text: 'text',
    tokens: 1,
    included: true
  };
  return p;
}

function anchor(kind: string, line: number, page: number, pageId: string, recording: string): AiAnchor {
  const a: AiAnchor = {
    kind: kind,
    line: line,
    heading: null,
    pageId: pageId.length > 0 ? pageId : null,
    page: page,
    rect: null,
    recording: recording.length > 0 ? recording : null,
    atMs: 0,
    link: ''
  };
  return a;
}

export default function aiTest() {
  describe('AiModel', () => {
    it('readsTheCoresFailures', 0, () => {
      const http = parseFailure('http|HTTP 401: invalid key');
      expect(http.kind).assertEqual('http');
      expect(http.status).assertEqual(401);
      expect(http.detail).assertEqual('invalid key');
      expect(parseFailure('network|timed out').kind).assertEqual('network');
      expect(parseFailure('noConsent|no consent').kind).assertEqual('noConsent');
      expect(parseFailure('plain message').kind).assertEqual('other');
    });

    it('putsSummariesAfterFrontMatterAndTitle', 0, () => {
      expect(insertOffset('Just text\n')).assertEqual(0);
      expect(insertOffset('# Title\nBody\n')).assertEqual(8);
      expect(insertOffset('---\ntags: [a]\n---\n# Title\nBody')).assertEqual(26);
      expect(insertBlock('## Summary\n', 'Body', 0)).assertEqual('## Summary\n\n');
      expect(insertBlock('## Summary', '# Title\nBody', 8)).assertEqual('\n## Summary\n\n');
      expect(insertBlock('## Summary', '# Title', 7)).assertEqual('\n\n## Summary\n\n');
    });

    it('findsRightToLeftAnswers', 0, () => {
      expect(isMostlyRtl('الخلية هي وحدة الحياة (cell)')).assertTrue();
      expect(isMostlyRtl('The cell is the unit of life (الخلية)')).assertFalse();
      expect(isMostlyRtl('123')).assertFalse();
    });

    it('namesPathsAndTimes', 0, () => {
      expect(stem('Biology/Cells.md')).assertEqual('Cells');
      expect(stem('Lab.ink')).assertEqual('Lab');
      expect(parentOf('Biology/Cells.md')).assertEqual('Biology');
      expect(parentOf('Cells.md')).assertEqual('');
      expect(clock(754000)).assertEqual('12:34');
      expect(clock(3723000)).assertEqual('1:02:03');
      expect(notebookOfRecording('Biology.ink/audio/r_1.m4a')).assertEqual('Biology.ink');
      expect(offsetOfLine('a\nbc\nd', 2)).assertEqual(5);
      expect(offsetOfLine('a', 4)).assertEqual(1);
    });

    it('parsesTheExclusionFields', 0, () => {
      expect(parseTags('#private, #work #private').join(',')).assertEqual('private,work');
      expect(parseFolders('Diary, /Health/Notes/').join(',')).assertEqual('Diary,Health/Notes');
    });

    it('opensSourcesAtTheirSpot', 0, () => {
      const page = targetOf(passage(anchor('page', 0, 2, 'p-1', ''), 'Lab.ink'));
      expect(page.pageId).assertEqual('p-1');
      const doc = targetOf(passage(anchor('docPage', 0, 4, '', ''), 'Paper.pdf'));
      expect(doc.page).assertEqual(4);
      const time = targetOf(passage(anchor('time', 0, 0, '', 'Lab.ink/audio/r_1.m4a'), 'Lab.ink/audio/r_1.m4a'));
      expect(time.path).assertEqual('Lab.ink');
      const line = targetOf(passage(anchor('line', 3, 0, '', ''), 'Biology.md'));
      expect(line.line).assertEqual(3);
    });

    it('knowsWhichEnginesLeaveTheDevice', 0, () => {
      expect(isExternal('openai-compatible')).assertTrue();
      expect(isExternal('own-server')).assertTrue();
      expect(isExternal('local')).assertFalse();
      expect(isExternal('off')).assertFalse();
    });

    it('knowsWhenALocalModelCanAnswer', 0, () => {
      expect(hasLocalModels(undefined)).assertFalse();
      const old: Record<string, Object> = {};
      expect(hasLocalModels(old as Object as AiAssistant)).assertFalse();
      const runtime: AiLocalStatus = { runtime: true, chat: 'qwen-3b', embed: null };
      expect(localReady(runtime)).assertTrue();
      // Without llama.cpp the core only says which model it would use.
      const noRuntime: AiLocalStatus = { runtime: false, chat: 'qwen-3b' };
      expect(localReady(noRuntime)).assertFalse();
      const nothing: AiLocalStatus = { runtime: true, chat: null };
      expect(localReady(nothing)).assertFalse();
    });
  });
}
