// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { GraphEdge, GraphNode, GraphOptions, LocalGraph } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { appLibrary, errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { defaultGraphOptions, emptyGraph, filterGraphKinds, GraphKinds, GraphView, nodeRadius } from './GraphLogic';
import { KnowledgeDefaults, KnowledgeKeys, settingString } from '../knowledge/KnowledgeSettings';
import { lockedNotebookText } from '../encryption/AppLockView';
import { inkContextMenu } from '../design/SheetStyle';
import { InkButton, InkButtonVariant, InkToolbarButton } from 'inkdesign';

/** Width of a node's label, with the circle at its top centre. */
const LABEL_WIDTH: number = 140;

/**
 * The local graph of a note (MD-22): the note in the middle, what it links to and what links to
 * it around it. Tap a node to open it, long-press for its title and links, pinch to zoom, drag to
 * pan, double-tap to fit. Depth and filters sit above the graph.
 */
@Component
export struct NoteGraphView {
  @StorageProp('inkstead.colorMode') @Watch('redraw') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('load') libraryVersion: number = 0;
  @Prop @Watch('load') notePath: string = '';
  /** Shown full screen: no expand button. */
  @Prop expanded: boolean = false;
  @State graph: LocalGraph | null = null;
  @State options: GraphOptions = defaultGraphOptions();
  /** Filter › daily notes, handwriting pages, PDFs and files: for this look only, not synced. */
  @State kinds: GraphKinds = new GraphKinds();
  @State view: GraphView = new GraphView([], 0, 0);
  onOpen: (node: GraphNode) => void = () => {
  };
  onExpand: () => void = () => {
  };

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private gestureStart: GraphView | undefined = undefined;
  private shownPaths: string = '';

  aboutToAppear(): void {
    this.options = LibraryApi.of(getContext(this)).graphOptions();
    this.load();
  }

  load(): void {
    let next: LocalGraph = emptyGraph();
    try {
      next = LibraryApi.of(getContext(this)).localGraph(this.notePath, this.options);
      next = filterGraphKinds(next, this.kinds, this.dailyFolder());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'localGraph failed: %{public}s', errorText(e));
    }
    const paths = next.nodes.map((n: GraphNode) => n.path).join('\n');
    const fresh = new GraphView(next.nodes, this.view.width, this.view.height);
    if (paths === this.shownPaths) {
      fresh.zoom = this.view.zoom;
      fresh.panX = this.view.panX;
      fresh.panY = this.view.panY;
    }
    this.shownPaths = paths;
    this.graph = next;
    this.view = fresh;
    this.redraw();
  }

  private setOptions(next: GraphOptions, synced: boolean): void {
    this.options = next;
    if (synced) {
      LibraryApi.of(getContext(this)).saveGraphOptions(next);
    }
    this.load();
  }

  private copyOptions(): GraphOptions {
    return {
      depth: this.options.depth,
      showMissing: this.options.showMissing,
      tags: this.options.tags.slice(),
      folders: this.options.folders.slice()
    };
  }

  private fit(): void {
    const v = this.view.copy();
    v.zoom = 1;
    v.panX = 0;
    v.panY = 0;
    this.view = v;
    this.redraw();
  }

  build() {
    Column() {
      this.controls()
      Divider().color(this.c().outline)
      Stack() {
        Canvas(this.ctx)
          .width('100%')
          .height('100%')
          .direction(Direction.Ltr)
          .onReady(() => this.redraw())
        if (this.graph !== null) {
          ForEach(this.graph.nodes, (n: GraphNode) => {
            this.nodeView(n)
          }, (n: GraphNode) => n.path)
          if (this.graph.nodes.length <= 1) {
            Text($r('app.string.graph_no_links'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
              .position({ x: 0, y: this.view.height / 2 + 32 })
              .width('100%')
              .textAlign(TextAlign.Center)
              .id('graphEmpty')
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
      .direction(Direction.Ltr)
      .alignContent(Alignment.TopStart)
      .backgroundColor(this.c().surfaceSunken)
      .onAreaChange((oldArea: Area, newArea: Area) => {
        const v = this.view.copy();
        v.width = newArea.width as number;
        v.height = newArea.height as number;
        this.view = v;
        this.redraw();
      })
      .gesture(
        PanGesture({ distance: 6 })
          .onActionStart(() => {
            this.gestureStart = this.view.copy();
          })
          .onActionUpdate((e: GestureEvent) => {
            if (this.gestureStart === undefined) {
              return;
            }
            const v = this.gestureStart.copy();
            v.panX += e.offsetX;
            v.panY += e.offsetY;
            this.view = v;
            this.redraw();
          })
          .onActionEnd(() => {
            this.gestureStart = undefined;
          })
      )
      .parallelGesture(
        PinchGesture()
          .onActionStart(() => {
            this.gestureStart = this.view.copy();
          })
          .onActionUpdate((e: GestureEvent) => {
            if (this.gestureStart === undefined) {
              return;
            }
            this.view = this.gestureStart.zoomed(e.scale, e.pinchCenterX, e.pinchCenterY);
            this.redraw();
          })
          .onActionEnd(() => {
            this.gestureStart = undefined;
          })
      )
      .parallelGesture(TapGesture({ count: 2 }).onAction(() => this.fit()))
      .id('graphArea')

      if (this.graph !== null && this.graph.hidden > 0) {
        Text($r('app.plural.graph_hidden', this.graph.hidden, this.graph.hidden))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding(Spacing.s2)
          .id('graphHidden')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('graphPanel')
  }

  @Builder
  controls() {
    Row({ space: Spacing.s2 }) {
      Text($r('app.string.graph_depth'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row() {
        ForEach([1, 2, 3], (d: number) => {
          InkButton({
            label: `${d}`,
            variant: InkButtonVariant.SECONDARY
          })
            .width(40)
            // A 48 vp touch target around the smaller visual (design/accessibility.md).
            .responseRegion({ x: -4, y: -8, width: 48, height: 48 })
            .margin({ right: 2 })
            .onClick(() => {
              const next = this.copyOptions();
              next.depth = d;
              this.setOptions(next, true);
            })
            .id(`graphDepth${d}`)
        }, (d: number) => `${d}`)
      }
      Blank()
      // On while a filter applies.
      InkToolbarButton({
        icon: IconPaths.filter,
        label: $r('app.string.graph_filter'),
        on: this.filtering() ? true : undefined,
        controlId: 'graphFilter',
        hasMenu: true,
        menu: (): void => this.filterMenu()
      })
      InkToolbarButton({
        icon: IconPaths.fit,
        label: $r('app.string.graph_fit'),
        controlId: 'graphFit',
        onTap: () => this.fit()
      })
      if (!this.expanded) {
        InkToolbarButton({
          icon: IconPaths.expand,
          label: $r('app.string.graph_full_screen'),
          controlId: 'graphExpand',
          onTap: () => this.onExpand()
        })
      }
    }
    .width('100%')
    .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
  }

  private filtering(): boolean {
    return this.options.tags.length > 0 || this.options.folders.length > 0 || !this.options.showMissing ||
      !this.kinds.daily || !this.kinds.handwriting || !this.kinds.files;
  }

  private dailyFolder(): string {
    try {
      return settingString(appLibrary(getContext(this)), KnowledgeKeys.DAILY_FOLDER, KnowledgeDefaults.DAILY_FOLDER);
    } catch (e) {
      return KnowledgeDefaults.DAILY_FOLDER;
    }
  }

  /** One of the three kind switches turned over. */
  private toggleKind(which: string): void {
    const next = new GraphKinds();
    next.daily = which === 'daily' ? !this.kinds.daily : this.kinds.daily;
    next.handwriting = which === 'handwriting' ? !this.kinds.handwriting : this.kinds.handwriting;
    next.files = which === 'files' ? !this.kinds.files : this.kinds.files;
    this.kinds = next;
    this.load();
  }

  @Builder
  filterMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.graph_show_missing') })
        .selected(this.options.showMissing)
        .selectIcon(true)
        .onClick(() => {
          const next = this.copyOptions();
          next.showMissing = !next.showMissing;
          this.setOptions(next, true);
        })
        .id('graphMissing')
      // Flow 3 (owner-kept row): three kinds of node, each on or off.
      MenuItem({ content: $r('app.string.okr3_graph_daily') })
        .selected(this.kinds.daily)
        .selectIcon(true)
        .onClick(() => this.toggleKind('daily'))
        .id('graphDaily')
      MenuItem({ content: $r('app.string.okr3_graph_handwriting') })
        .selected(this.kinds.handwriting)
        .selectIcon(true)
        .onClick(() => this.toggleKind('handwriting'))
        .id('graphHandwriting')
      MenuItem({ content: $r('app.string.okr3_graph_files') })
        .selected(this.kinds.files)
        .selectIcon(true)
        .onClick(() => this.toggleKind('files'))
        .id('graphFiles')
      if (this.graph !== null && this.graph.tags.length > 0) {
        MenuItemGroup({ header: $r('app.string.tags') }) {
          ForEach(this.graph.tags, (tag: string) => {
            MenuItem({ content: `#${tag}` })
              .selected(this.options.tags.indexOf(tag) >= 0)
              .selectIcon(true)
              .onClick(() => this.toggle(tag, true))
          }, (tag: string) => tag)
        }
      }
      if (this.graph !== null && this.graph.folders.length > 0) {
        MenuItemGroup({ header: $r('app.string.graph_folders') }) {
          ForEach(this.graph.folders, (folder: string) => {
            MenuItem({ content: folder.length === 0 ? $r('app.string.graph_top_level') : folder.split('/').join(' › ') })
              .selected(this.options.folders.indexOf(folder) >= 0)
              .selectIcon(true)
              .onClick(() => this.toggle(folder, false))
          }, (folder: string) => `f:${folder}`)
        }
      }
      if (this.options.tags.length > 0 || this.options.folders.length > 0) {
        MenuItem({ content: $r('app.string.graph_clear_filters') })
          .onClick(() => {
            const next = this.copyOptions();
            next.tags = [];
            next.folders = [];
            this.setOptions(next, false);
          })
      }
    }
  }

  /** Tag and folder filters are for this look only, not synced. */
  private toggle(value: string, tag: boolean): void {
    const next = this.copyOptions();
    const list = tag ? next.tags : next.folders;
    const at = list.indexOf(value);
    if (at >= 0) {
      list.splice(at, 1);
    } else {
      list.push(value);
    }
    this.setOptions(next, false);
  }

  private showLabels(): boolean {
    return this.graph === null || this.graph.nodes.length <= 40 || this.view.scale() >= 0.9;
  }

  @Builder
  nodeView(n: GraphNode) {
    Column({ space: 2 }) {
      Stack() {
        if (n.kind === 'missing') {
          Circle()
            .width(nodeRadius(n) * 2)
            .height(nodeRadius(n) * 2)
            .fill(this.c().surface)
            .stroke(this.c().onSurfaceMuted)
            .strokeWidth(1.5)
            .strokeDashArray([3, 2])
        } else if (n.kind === 'note') {
          Circle()
            .width(nodeRadius(n) * 2)
            .height(nodeRadius(n) * 2)
            .fill(n.depth === 0 ? this.c().accent : this.c().outlineStrong)
          if (n.encrypted) {
            InkIcon({
              path: IconPaths.lock,
              color: n.depth === 0 ? this.c().onAccent : this.c().surface,
              iconSize: Math.max(nodeRadius(n) * 1.2, 9)
            })
          }
        } else {
          Circle()
            .width(nodeRadius(n) * 2)
            .height(nodeRadius(n) * 2)
            .fill(this.c().surfaceRaised)
            .stroke(this.c().outlineStrong)
            .strokeWidth(1.5)
          InkIcon({
            path: n.kind === 'notebook' ? IconPaths.notebook : IconPaths.note,
            color: this.c().onSurfaceMuted,
            iconSize: Math.max(nodeRadius(n) * 1.2, 9)
          })
        }
      }
      .width(Math.max(nodeRadius(n) * 2, 32))
      .height(Math.max(nodeRadius(n) * 2, 32))
      .onClick(() => this.onOpen(n))
      .bindContextMenu(this.nodeMenu(n), ResponseType.LongPress, inkContextMenu())
      .accessibilityGroup(true)
      .accessibilityText(n.titleHidden === true ? lockedNotebookText(getContext(this)) : n.title)
      .accessibilityDescription(this.linkText(n))
      .id(n.depth === 0 ? 'graphCenter' : `graphNode-${n.title}`)
      if (this.showLabels() || n.depth <= 1) {
        Text(n.titleHidden === true ? $r('app.string.applock_locked_notebook') : n.title)
          .fontSize(n.depth === 0 ? TypeSize.footnote : TypeSize.caption)
          .fontWeight(n.depth === 0 ? FontWeights.headline : FontWeights.body)
          .fontColor(n.kind === 'missing' ? this.c().onSurfaceMuted : this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: LABEL_WIDTH })
          .direction(Direction.Auto)
      }
    }
    .width(LABEL_WIDTH)
    .position({
      x: this.view.x(n.x) - LABEL_WIDTH / 2,
      y: this.view.y(n.y) - Math.max(nodeRadius(n) * 2, 32) / 2
    })
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  nodeMenu(n: GraphNode) {
    Menu() {
      MenuItem({ content: n.title, labelInfo: this.linkText(n) })
        .enabled(false)
      MenuItem({ content: n.kind === 'missing' ? $r('app.string.graph_create_note') : $r('app.string.graph_open') })
        .onClick(() => this.onOpen(n))
    }
  }

  private linkText(n: GraphNode): string {
    const links = getContext(this).resourceManager.getPluralStringValueSync($r('app.plural.graph_links').id, n.links);
    if (n.kind === 'missing') {
      return `${getContext(this).resourceManager.getStringSync($r('app.string.graph_missing').id)}, ${links}`;
    }
    if (n.locked) {
      return `${getContext(this).resourceManager.getStringSync($r('app.string.graph_locked').id)}, ${links}`;
    }
    return links;
  }

  /** Edges, with an arrowhead at the linked node (both ends when they link to each other). */
  redraw(): void {
    const ctx = this.ctx;
    const w = this.view.width;
    const h = this.view.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    ctx.clearRect(0, 0, w, h);
    const g = this.graph;
    if (g === null) {
      return;
    }
    g.edges.forEach((e: GraphEdge) => {
      const a = g.nodes[e.from];
      const b = g.nodes[e.to];
      if (a === undefined || b === undefined) {
        return;
      }
      const central = a.depth === 0 || b.depth === 0;
      this.edge(this.view.x(a.x), this.view.y(a.y), this.view.x(b.x), this.view.y(b.y),
        nodeRadius(a), nodeRadius(b), e.both, central ? this.c().accent : this.c().outlineStrong);
    });
  }

  private edge(px: number, py: number, qx: number, qy: number, r0: number, r1: number, both: boolean,
    color: string): void {
    const dx = qx - px;
    const dy = qy - py;
    const length = Math.sqrt(dx * dx + dy * dy);
    if (length <= r0 + r1 + 2) {
      return;
    }
    const ux = dx / length;
    const uy = dy / length;
    const sx = px + ux * (r0 + 1);
    const sy = py + uy * (r0 + 1);
    const ex = qx - ux * (r1 + 1);
    const ey = qy - uy * (r1 + 1);
    const ctx = this.ctx;
    ctx.globalAlpha = 0.7;
    ctx.strokeStyle = color;
    ctx.fillStyle = color;
    ctx.lineWidth = 1.2;
    ctx.beginPath();
    ctx.moveTo(sx, sy);
    ctx.lineTo(ex, ey);
    ctx.stroke();
    this.head(ex, ey, ux, uy);
    if (both) {
      this.head(sx, sy, -ux, -uy);
    }
    ctx.globalAlpha = 1;
  }

  private head(x: number, y: number, ux: number, uy: number): void {
    const s = 7;
    const ctx = this.ctx;
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.lineTo(x - ux * s - uy * s * 0.5, y - uy * s + ux * s * 0.5);
    ctx.lineTo(x - ux * s + uy * s * 0.5, y - uy * s - ux * s * 0.5);
    ctx.closePath();
    ctx.fill();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
