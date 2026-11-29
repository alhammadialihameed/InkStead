// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { calloutSnippet, EMBED_START } from '../main/ets/markdown/Callouts';
import { openLinkQuery } from '../main/ets/markdown/MdRuns';
import { templateName } from '../main/ets/knowledge/SaveAsTemplate';
import { filterGraphKinds, GraphKinds, isDailyNote } from '../main/ets/graph/GraphLogic';
import { GraphNode, GraphNodeKind, LocalGraph } from 'libinkstead_ohos.so';

export default function ownerRowsMarkdownTest() {
  describe('OwnerRowsMarkdown', () => {
    it('aFoldableCalloutStartsFolded', 0, () => {
      expect(calloutSnippet('tip', '', true)).assertEqual('> [!tip]-\n> ');
      expect(calloutSnippet('tip', 'Remember', true)).assertEqual('> [!tip]- Remember\n> ');
      // Not foldable: as before.
      expect(calloutSnippet('tip', '')).assertEqual('> [!tip]\n> ');
    });

    it('theGraphLeavesOutTheKindsSwitchedOff', 0, () => {
      const node = (path: string, kind: GraphNodeKind, depth: number): GraphNode => {
        const n: GraphNode = {
          path: path, title: path, kind: kind, depth: depth, encrypted: false, locked: false, links: 1, x: 0, y: 0
        };
        return n;
      };
      const g: LocalGraph = {
        nodes: [node('Waves.md', 'note', 0), node('Daily notes/2026-11-30.md', 'note', 1), node('Lab.ink', 'notebook', 1),
          node('Mechanics.pdf', 'file', 1), node('Tides.md', 'note', 1)],
        edges: [{ from: 0, to: 1, both: false }, { from: 0, to: 2, both: false }, { from: 0, to: 3, both: false },
          { from: 0, to: 4, both: true }],
        tags: [], folders: [], truncated: false, hidden: 0
      };
      expect(isDailyNote('Daily notes/2026-11-30.md', 'Daily notes')).assertTrue();
      expect(isDailyNote('Journal/2026-11-30.md', 'Daily notes')).assertTrue();
      expect(isDailyNote('Tides.md', 'Daily notes')).assertFalse();
      const all = filterGraphKinds(g, new GraphKinds(), 'Daily notes');
      expect(all.nodes.length).assertEqual(5);
      const off = new GraphKinds();
      off.daily = false;
      off.handwriting = false;
      off.files = false;
      const left = filterGraphKinds(g, off, 'Daily notes');
      // The note and Tides stay, with the link between them renumbered.
      expect(left.nodes.map((n: GraphNode) => n.path).join(',')).assertEqual('Waves.md,Tides.md');
      expect(left.edges.length).assertEqual(1);
      expect(left.edges[0].to).assertEqual(1);
      expect(left.edges[0].both).assertTrue();
    });

    it('aTemplateIsNamedAfterItsNote', 0, () => {
      expect(templateName('Lab report', 'Template')).assertEqual('Lab report');
      expect(templateName('  ', 'Template')).assertEqual('Template');
    });

    it('anEmbedStartsWhereTheNotePickerOpens', 0, () => {
      // Insert › Embed writes `![[` and the caret after it: the `[[` picker opens with an empty query, and the
      // name it writes closes the embed as ![[Name]].
      const text = `Intro\n${EMBED_START}`;
      const q = openLinkQuery(text, text.length);
      expect(q !== undefined).assertTrue();
      expect(q?.query).assertEqual('');
      expect(text.charAt((q?.start ?? 0) - 3)).assertEqual('!');
    });
  });
}
