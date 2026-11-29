// SPDX-License-Identifier: GPL-3.0-or-later

import {
  GraphEdge,
  GraphNode,
  GraphNodeKind,
  GraphOptions,
  InkLibrary,
  LibraryItem,
  LinkRef,
  LocalGraph,
  TagCount
} from 'libinkstead_ohos.so';

// The local graph of a note (MD-22, M9) without ArkUI: records copied into plain objects, the
// synced setting, the viewport that fits, zooms and pans the core's positions, and the stub's
// walk over links both ways (nodes on rings instead of the core's force layout).

/** The synced setting (SYN-10) with depth and dead links, the same key on all three apps. */
export const GRAPH_SETTING: string = 'graph.local';

export function defaultGraphOptions(): GraphOptions {
  return { depth: 1, showMissing: true, tags: [], folders: [] };
}

/** Depth and dead links from the synced setting; the filters stay with the panel. */
export function graphOptionsFrom(json: string | null | undefined): GraphOptions {
  const options = defaultGraphOptions();
  if (json === null || json === undefined) {
    return options;
  }
  const depth = /"depth"\s*:\s*(\d+)/.exec(json);
  if (depth !== null) {
    options.depth = Math.min(Math.max(Number(depth[1]), 1), 3);
  }
  const missing = /"showMissing"\s*:\s*(true|false)/.exec(json);
  if (missing !== null) {
    options.showMissing = missing[1] === 'true';
  }
  return options;
}

export function graphSettingJson(options: GraphOptions): string {
  return `{"depth":${options.depth},"showMissing":${options.showMissing}}`;
}

function kindOf(kind: string): GraphNodeKind {
  const k = `${kind}`.toLowerCase();
  if (k === 'notebook' || k === 'file' || k === 'missing') {
    return k as GraphNodeKind;
  }
  return 'note';
}

/** A graph with plain numbers and lowercase kinds (napi may give bigint). */
export function normGraph(g: LocalGraph): LocalGraph {
  const nodes: GraphNode[] = g.nodes.map((n: GraphNode): GraphNode => {
    const node: GraphNode = {
      path: n.path,
      title: n.title,
      kind: kindOf(n.kind),
      depth: Number(n.depth),
      encrypted: n.encrypted === true,
      locked: n.locked === true,
      links: Number(n.links),
      x: Number(n.x),
      y: Number(n.y)
    };
    return node;
  });
  const edges: GraphEdge[] = g.edges.map((e: GraphEdge): GraphEdge => {
    const edge: GraphEdge = { from: Number(e.from), to: Number(e.to), both: e.both === true };
    return edge;
  });
  return {
    nodes: nodes,
    edges: edges,
    tags: g.tags.slice(),
    folders: g.folders.slice(),
    truncated: g.truncated === true,
    hidden: Number(g.hidden)
  };
}

export function emptyGraph(): LocalGraph {
  return { nodes: [], edges: [], tags: [], folders: [], truncated: false, hidden: 0 };
}

/** Node radius in vp: the note larger, the others by their links. */
export function nodeRadius(n: GraphNode): number {
  return n.depth === 0 ? 14 : 6 + Math.min(n.links, 12) * 0.6;
}

/** Fits the graph into a view and maps graph points to view points, with zoom and pan on top. */
export class GraphView {
  static readonly MARGIN: number = 48;
  static readonly MIN_ZOOM: number = 0.3;
  static readonly MAX_ZOOM: number = 6;

  width: number;
  height: number;
  minX: number = 0;
  minY: number = 0;
  maxX: number = 0;
  maxY: number = 0;
  zoom: number = 1;
  panX: number = 0;
  panY: number = 0;

  constructor(nodes: GraphNode[], width: number, height: number) {
    this.width = width;
    this.height = height;
    if (nodes.length > 0) {
      this.minX = Math.min(...nodes.map((n: GraphNode) => n.x));
      this.minY = Math.min(...nodes.map((n: GraphNode) => n.y));
      this.maxX = Math.max(...nodes.map((n: GraphNode) => n.x));
      this.maxY = Math.max(...nodes.map((n: GraphNode) => n.y));
    }
  }

  fitScale(): number {
    const sx = (this.width - 2 * GraphView.MARGIN) / Math.max(this.maxX - this.minX, 1);
    const sy = (this.height - 2 * GraphView.MARGIN) / Math.max(this.maxY - this.minY, 1);
    return Math.max(0.05, Math.min(sx, sy, 1.6));
  }

  scale(): number {
    return this.fitScale() * this.zoom;
  }

  x(gx: number): number {
    return this.width / 2 + (gx - (this.minX + this.maxX) / 2) * this.scale() + this.panX;
  }

  y(gy: number): number {
    return this.height / 2 + (gy - (this.minY + this.maxY) / 2) * this.scale() + this.panY;
  }

  /** Zooms by `factor` keeping the view point (ax, ay) in place. */
  zoomed(factor: number, ax: number, ay: number): GraphView {
    const next = this.copy();
    const zoom = Math.min(Math.max(this.zoom * factor, GraphView.MIN_ZOOM), GraphView.MAX_ZOOM);
    const applied = zoom / this.zoom;
    const cx = this.width / 2 + this.panX;
    const cy = this.height / 2 + this.panY;
    next.zoom = zoom;
    next.panX = this.panX + (ax - cx) * (1 - applied);
    next.panY = this.panY + (ay - cy) * (1 - applied);
    return next;
  }

  copy(): GraphView {
    const v = new GraphView([], this.width, this.height);
    v.minX = this.minX;
    v.minY = this.minY;
    v.maxX = this.maxX;
    v.maxY = this.maxY;
    v.zoom = this.zoom;
    v.panX = this.panX;
    v.panY = this.panY;
    return v;
  }
}

/** The wikilink targets in a note's text, without anchor and alias. */
function linkTargets(text: string): string[] {
  const out: string[] = [];
  const re = /!?\[\[([^\]]+)\]\]/g;
  let m = re.exec(text);
  while (m !== null) {
    const target = m[1].split('|')[0].split('#')[0].trim();
    if (target.length > 0) {
      out.push(target);
    }
    m = re.exec(text);
  }
  return out;
}

class Walk {
  nodes: GraphNode[] = [];
  index: Map<string, number> = new Map<string, number>();
  edges: string[] = [];

  add(item: LibraryItem, depth: number): number {
    const at = this.index.get(item.path);
    if (at !== undefined) {
      return at;
    }
    const k = `${item.kind}`.toLowerCase();
    const node: GraphNode = {
      path: item.path,
      title: item.name,
      kind: k === 'note' ? 'note' : (k === 'notebook' ? 'notebook' : 'file'),
      depth: depth,
      encrypted: item.encrypted === true,
      locked: false,
      titleHidden: item.titleHidden === true,
      links: 0,
      x: 0,
      y: 0
    };
    this.nodes.push(node);
    this.index.set(item.path, this.nodes.length - 1);
    return this.nodes.length - 1;
  }

  missing(target: string, depth: number): number {
    const key = `?${target.toLowerCase()}`;
    const at = this.index.get(key);
    if (at !== undefined) {
      return at;
    }
    const node: GraphNode = {
      path: target,
      title: target.substring(target.lastIndexOf('/') + 1),
      kind: 'missing',
      depth: depth,
      encrypted: false,
      locked: false,
      links: 0,
      x: 0,
      y: 0
    };
    this.nodes.push(node);
    this.index.set(key, this.nodes.length - 1);
    return this.nodes.length - 1;
  }

  link(from: number, to: number): void {
    const key = `${from}>${to}`;
    if (from !== to && this.edges.indexOf(key) < 0) {
      this.edges.push(key);
    }
  }
}

/** The local graph without the core, for the stub library. */
export function stubLocalGraph(lib: InkLibrary, path: string, options: GraphOptions): LocalGraph {
  const tagsOf: Map<string, string[]> = new Map<string, string[]>();
  lib.tags().forEach((t: TagCount) => {
    lib.itemsWithTag(t.tag).forEach((i: LibraryItem) => {
      const list = tagsOf.get(i.path) ?? [];
      list.push(t.tag);
      tagsOf.set(i.path, list);
    });
  });
  const wantTags = options.tags.map((t: string) => t.toLowerCase());
  const kept = (item: LibraryItem): boolean => {
    const tags = tagsOf.get(item.path) ?? [];
    const tagOk = wantTags.length === 0 || tags.some((t: string) =>
    wantTags.some((w: string) => t.toLowerCase() === w || t.toLowerCase().startsWith(`${w}/`)));
    const folderOk = options.folders.length === 0 || options.folders.some((f: string) =>
    f.length === 0 || item.path === f || item.path.startsWith(`${f}/`));
    return tagOk && folderOk;
  };
  const allTags: Set<string> = new Set<string>();
  const allFolders: Set<string> = new Set<string>();
  const seen = (item: LibraryItem): void => {
    (tagsOf.get(item.path) ?? []).forEach((t: string) => allTags.add(t));
    allFolders.add(item.parent);
  };
  const walk = new Walk();
  walk.add(lib.item(path), 0);
  const depth = Math.min(Math.max(options.depth, 1), 3);
  let frontier: number[] = [0];
  for (let level = 0; level < depth; level++) {
    const next: number[] = [];
    frontier.forEach((i: number) => {
      const node = walk.nodes[i];
      if (node.kind === 'missing') {
        return;
      }
      const reached: number[] = [];
      if (node.kind === 'note') {
        let text = '';
        try {
          text = lib.openNote(node.path).text();
        } catch (e) {
          text = '';
        }
        linkTargets(text).forEach((target: string) => {
          const found = lib.resolveLink(target, node.path);
          if (found !== null && found !== undefined) {
            if (found === node.path) {
              return;
            }
            const item = lib.item(found);
            seen(item);
            if (kept(item)) {
              const j = walk.add(item, level + 1);
              walk.link(i, j);
              reached.push(j);
            }
          } else if (options.showMissing) {
            const j = walk.missing(target, level + 1);
            walk.link(i, j);
            reached.push(j);
          }
        });
      }
      lib.backlinks(node.path).forEach((r: LinkRef) => {
        const item = lib.item(r.sourcePath);
        seen(item);
        if (kept(item)) {
          const j = walk.add(item, level + 1);
          walk.link(j, i);
          reached.push(j);
        }
      });
      reached.forEach((j: number) => {
        if (walk.nodes[j].depth === level + 1 && next.indexOf(j) < 0 && frontier.indexOf(j) < 0) {
          next.push(j);
        }
      });
    });
    frontier = next;
  }
  const edges: GraphEdge[] = [];
  walk.edges.forEach((key: string) => {
    const parts = key.split('>');
    const a = Number(parts[0]);
    const b = Number(parts[1]);
    const reverse = edges.findIndex((e: GraphEdge) => e.from === b && e.to === a);
    if (reverse >= 0) {
      edges[reverse].both = true;
    } else {
      edges.push({ from: a, to: b, both: false });
    }
  });
  edges.forEach((e: GraphEdge) => {
    walk.nodes[e.from].links++;
    walk.nodes[e.to].links++;
  });
  for (let d = 1; d <= depth; d++) {
    const ring: number[] = [];
    walk.nodes.forEach((n: GraphNode, i: number) => {
      if (n.depth === d) {
        ring.push(i);
      }
    });
    ring.forEach((i: number, k: number) => {
      const angle = 2 * Math.PI * k / Math.max(ring.length, 1) + d * 0.4;
      walk.nodes[i].x = Math.cos(angle) * 90 * d;
      walk.nodes[i].y = Math.sin(angle) * 90 * d;
    });
  }
  return {
    nodes: walk.nodes,
    edges: edges,
    tags: Array.from(allTags).sort(),
    folders: Array.from(allFolders).sort(),
    truncated: false,
    hidden: 0
  };
}

/** Graph › Filter's three switches (flow 3, owner-kept row): which kinds of note the graph shows. */
export class GraphKinds {
  daily: boolean = true;
  handwriting: boolean = true;
  files: boolean = true;
}

/** A daily note: in the daily notes folder, or named as a date (2026-11-30). */
export function isDailyNote(path: string, dailyFolder: string): boolean {
  const folder = dailyFolder.replace(/\/+$/, '');
  const name = path.substring(path.lastIndexOf('/') + 1).replace(/\.md$/, '');
  return (folder.length > 0 && path.startsWith(`${folder}/`)) || /^\d{4}-\d{2}-\d{2}$/.test(name);
}

/**
 * The graph without the kinds switched off: notebooks (handwriting pages), files (PDFs and others) and daily notes.
 * The note itself always stays; links between the nodes left keep their numbers in the new list.
 */
export function filterGraphKinds(g: LocalGraph, kinds: GraphKinds, dailyFolder: string): LocalGraph {
  if (kinds.daily && kinds.handwriting && kinds.files) {
    return g;
  }
  const keep: boolean[] = g.nodes.map((n: GraphNode, i: number) => {
    if (i === 0 || n.depth === 0) {
      return true;
    }
    if (n.kind === 'notebook') {
      return kinds.handwriting;
    }
    if (n.kind === 'file') {
      return kinds.files;
    }
    if (n.kind === 'note' && isDailyNote(n.path, dailyFolder)) {
      return kinds.daily;
    }
    return true;
  });
  const index: number[] = [];
  let next = 0;
  for (const k of keep) {
    index.push(k ? next++ : -1);
  }
  const out: LocalGraph = {
    nodes: g.nodes.filter((_n: GraphNode, i: number) => keep[i]),
    edges: g.edges
      .filter((e: GraphEdge) => keep[e.from] && keep[e.to])
      .map((e: GraphEdge): GraphEdge => ({ from: index[e.from], to: index[e.to], both: e.both })),
    tags: g.tags,
    folders: g.folders,
    truncated: g.truncated,
    hidden: g.hidden
  };
  return out;
}
