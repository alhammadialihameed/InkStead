// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { GraphEdge, GraphNode, LocalGraph } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  defaultGraphOptions,
  graphOptionsFrom,
  graphSettingJson,
  GraphView,
  normGraph
} from '../main/ets/graph/GraphLogic';

function node(path: string, depth: number, x: number, y: number): GraphNode {
  return {
    path: path, title: path, kind: 'note', depth: depth, encrypted: false, locked: false, links: 1, x: x, y: y
  };
}

function write(lib: StubLibrary, title: string, text: string): void {
  const item = lib.createNote('', title);
  const note = lib.openNote(item.path);
  note.setText(text);
  note.save();
}

/** The local graph (MD-22): the stub walks links like the core; the viewport fits and zooms. */
export default function graphTest() {
  describe('LocalGraph', () => {
    it('follows links both ways in the stub', 0, () => {
      const lib = new StubLibrary();
      write(lib, 'Cells', 'See [[Membrane]] and [[Organelles]].');
      write(lib, 'Membrane', 'Part of [[Cells]]. Made of [[Proteins]].');
      write(lib, 'Proteins', 'Chains.');
      write(lib, 'Lecture', 'Today: [[Cells]].');

      const one: LocalGraph = lib.localGraph('Cells.md', defaultGraphOptions());
      expect(one.nodes[0].path).assertEqual('Cells.md');
      const paths = one.nodes.map((n: GraphNode): string => n.path).sort();
      expect(paths.join(',')).assertEqual('Cells.md,Lecture.md,Membrane.md,Organelles');
      const missing = one.nodes.filter((n: GraphNode): boolean => n.path === 'Organelles');
      expect(missing[0].kind).assertEqual('missing');
      const membrane = one.nodes.findIndex((n: GraphNode): boolean => n.path === 'Membrane.md');
      expect(one.edges.some((e: GraphEdge): boolean => e.from === 0 && e.to === membrane && e.both)).assertTrue();

      const options = defaultGraphOptions();
      options.depth = 2;
      options.showMissing = false;
      const two = lib.localGraph('Cells.md', options);
      expect(two.nodes.some((n: GraphNode): boolean => n.path === 'Proteins.md')).assertTrue();
      expect(two.nodes.some((n: GraphNode): boolean => n.kind === 'missing')).assertFalse();
    });

    it('keeps depth and dead links as the synced setting', 0, () => {
      const options = defaultGraphOptions();
      options.depth = 3;
      options.showMissing = false;
      options.tags = ['biology'];
      const back = graphOptionsFrom(graphSettingJson(options));
      expect(back.depth).assertEqual(3);
      expect(back.showMissing).assertFalse();
      expect(back.tags.length).assertEqual(0);
      expect(graphOptionsFrom('{"depth":9}').depth).assertEqual(3);
      expect(graphOptionsFrom(null).depth).assertEqual(1);
    });

    it('fits the graph and zooms around the fingers', 0, () => {
      const nodes = [node('a', 0, 0, 0), node('b', 1, 200, 100)];
      const view = new GraphView(nodes, 400, 300);
      nodes.forEach((n: GraphNode) => {
        expect(view.x(n.x) >= 47.5 && view.x(n.x) <= 352.5).assertTrue();
        expect(view.y(n.y) >= 0 && view.y(n.y) <= 300).assertTrue();
      });
      const zoomed = view.zoomed(2, 120, 90);
      expect(zoomed.zoom).assertEqual(2);
      expect(Math.abs((zoomed.x(200) - 120) - (view.x(200) - 120) * 2) < 0.001).assertTrue();
      expect(Math.abs((zoomed.y(100) - 90) - (view.y(100) - 90) * 2) < 0.001).assertTrue();
    });

    it('copies napi records into plain numbers and kinds', 0, () => {
      const raw: LocalGraph = {
        nodes: [node('a', 0, 1, 2)], edges: [], tags: ['t'], folders: [''], truncated: false, hidden: 0
      };
      const g = normGraph(raw);
      expect(g.nodes[0].kind).assertEqual('note');
      expect(g.nodes[0].x).assertEqual(1);
      expect(g.folders[0]).assertEqual('');
    });
  });
}
