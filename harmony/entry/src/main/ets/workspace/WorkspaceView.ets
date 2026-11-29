// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem, Workspace, WorkspaceTab } from 'libinkstead_ohos.so';
import { Breakpoints } from '../common/Breakpoints';
import { InkIcon } from '../components/InkIcon';
import { iconForKind } from '../components/LibraryView';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion } from '../design/Motion';
import { isDocPath } from '../document/DocModel';
import { TabPane } from './TabPane';
import {
  activateTab,
  canArrange,
  clampPipFrame,
  clampRatio,
  closeOtherTabs,
  closeSplit,
  closeTab,
  defaultPipFrame,
  emptyWorkspace,
  floatTab,
  openBeside,
  paneBreakpoint,
  PaneSlot,
  pipIndex,
  PipFrame,
  pipToFront,
  splitIndex,
  swapSides,
  tabName,
  unfloat
} from './WorkspaceModel';
import { inkContextMenu } from '../design/SheetStyle';
import {
  InkDocumentTab,
  InkDocumentTabsLook,
  InkFloatingWindowLook,
  InkSplitDivider,
  InkSplitViewLook,
  InkToolbarButton
} from 'inkdesign';

/** Width of the divider between the panes (the grip is drawn in its middle). */
const DIVIDER_W = 12;
const PIP_TITLE_H = 36;
const CHIP_MAX_W = 200;

/** What a chip shows for one tab. */
export class TabChip {
  path: string;
  name: string;
  icon: string;
  /** M9: a closed locked notebook whose title is hidden: the chip says "Locked notebook". */
  hidden: boolean;

  constructor(path: string, name: string, icon: string, hidden: boolean = false) {
    this.path = path;
    this.name = name;
    this.icon = icon;
    this.hidden = hidden;
  }
}

/**
 * Where the last opened tab starts: a line of a note (from search), a notebook page id or a PDF
 * page. A new `rev` makes a new editor for that tab, so an open tab can be sent to another place.
 */
export class OpenHint {
  path: string;
  line: number;
  page: string;
  rev: number;

  constructor(path: string, line: number, page: string, rev: number) {
    this.path = path;
    this.line = line;
    this.page = page;
    this.rev = rev;
  }
}

function chipOf(api: LibraryApi, path: string): TabChip {
  const item: LibraryItem | undefined = api.find(path);
  const kind = item === undefined ? 'file' : item.kind;
  const icon = kind === 'file' && isDocPath(path) ? IconPaths.reading : iconForKind(kind);
  return new TabChip(path, item === undefined ? tabName(path) : tabName(item.path), icon, item?.titleHidden === true);
}

/**
 * M9: the workspace that covers the library while items are open. The tab strip on top (Library,
 * the chips, + for a new tab), below it one pane or, at the large breakpoint, two panes with a
 * draggable divider, and a floating window above them. Every change goes to `onChange`; the
 * owner saves it through the core and passes back what the core kept.
 */
@Component
export struct WorkspaceView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  @Prop @Watch('onTabs') workspace: Workspace = emptyWorkspace();
  @Prop @Watch('onHint') hint: OpenHint = new OpenHint('', -1, '', 0);
  onChange: (w: Workspace) => void = () => {
  };
  onShowLibrary: () => void = () => {
  };
  onNewTab: () => void = () => {
  };
  onOpenPath: (path: string, pageId: string, line: number) => void = () => {
  };
  onOpenTag: (tag: string) => void = () => {
  };
  /** Study now from a notebook's Make cards from this note. */
  onOpenStudy: () => void = () => {
  };
  onRenamed: (from: string, to: string) => void = () => {
  };
  /** M9: moves the tab to a window of its own; unset where windows can't open. */
  onNewWindow?: (index: number) => void = undefined;
  @State private chips: TabChip[] = [];
  private tabScroller: ListScroller = new ListScroller();
  /** The tab the strip last scrolled to. */
  private shownTab: number = -1;
  @State private areaW: number = 0;
  @State private areaH: number = 0;
  /** The ratio while the divider is dragged; -1 otherwise. */
  @State private dragRatio: number = -1;
  @State private pip: PipFrame = new PipFrame(0, 0, 0, 0);
  private dragStartRatio: number = 0.5;
  private pipStart: PipFrame = new PipFrame(0, 0, 0, 0);
  /** The last hint revision of each path, part of its pane's key. */
  private revs: Map<string, number> = new Map();

  aboutToAppear(): void {
    this.onTabs();
    this.onHint();
  }

  onHint(): void {
    if (this.hint.path.length > 0) {
      this.revs.set(this.hint.path, this.hint.rev);
    }
  }

  onTabs(): void {
    const api = LibraryApi.of(getContext(this));
    this.chips = this.workspace.tabs.map((t: WorkspaceTab) => chipOf(api, t.path));
    // The open tab scrolls into view, as on the iPad and Android; at once when motion is off.
    const active = this.workspace.active;
    if (active >= 0 && active < this.chips.length && active !== this.shownTab) {
      this.shownTab = active;
      setTimeout((): void => {
        this.tabScroller.scrollToIndex(active, !InkMotion.isOff(), ScrollAlign.AUTO);
      }, 0);
    }
  }

  build() {
    Column() {
      this.tabStrip()
      Stack({ alignContent: Alignment.TopStart }) {
        Row() {
          Stack() {
            this.paneSlot(this.workspace.active, this.splitOn() ? 'leading' : 'single')
          }
          .width(this.splitOn() ? this.leadingWidth() : '100%')
          .height('100%')
          if (this.splitOn()) {
            this.divider()
            Stack() {
              this.paneSlot(splitIndex(this.workspace), 'trailing')
            }
            .layoutWeight(1)
            .height('100%')
          }
        }
        .width('100%')
        .height('100%')
        .alignItems(VerticalAlign.Top)

        if (this.pipOn() && this.pip.width > 0) {
          this.pipWindow()
        }
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
      .onAreaChange((oldArea: Area, newArea: Area) => this.onArea(Number(newArea.width), Number(newArea.height)))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  // The tab strip

  @Builder
  tabStrip() {
    Row({ space: Spacing.s1 }) {
      this.stripButton(IconPaths.grid, $r('app.string.tabs_library'), 'tabsLibrary', () => this.onShowLibrary())
      // A list, so the strip can bring the open tab into view (design/motion.md, "Scroll").
      List({ space: Spacing.s1, scroller: this.tabScroller }) {
        ForEach(this.chips, (chip: TabChip, i: number) => {
          ListItem() {
            this.chip(chip, i)
          }
          .height('100%')
        }, (chip: TabChip, i: number) => `${chip.path}:${i}`)
      }
      .listDirection(Axis.Horizontal)
      .alignListItem(ListItemAlign.Center)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .layoutWeight(1)
      .height('100%')
      if (this.splitOn()) {
        this.stripButton(IconPaths.restore, $r('app.string.tabs_swap'), 'tabsSwap',
          () => this.change(swapSides(this.workspace)))
        this.stripButton(IconPaths.close, $r('app.string.tabs_close_split'), 'tabsCloseSplit',
          () => this.change(closeSplit(this.workspace)))
      }
      this.stripButton(IconPaths.plus, $r('app.string.tabs_new'), 'tabsNew', () => this.onNewTab())
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .backgroundColor(InkDocumentTabsLook.of(this.c()).strip)
    .border({ width: { bottom: 1 }, color: InkSplitViewLook.of(this.c()).edge })
  }

  @Builder
  stripButton(icon: string, label: Resource, id: string, action: () => void) {
    InkToolbarButton({
      icon: icon,
      label: label,
      controlId: id,
      onTap: action
    })
  }

  @Builder
  chip(chip: TabChip, i: number) {
    InkDocumentTab({
      icon: chip.icon,
      label: this.label(chip),
      open: i === this.workspace.active,
      // The tab in the trailing pane, or the floating one.
      badge: this.splitOn() && i === splitIndex(this.workspace) ? IconPaths.pages :
        (this.pipOn() && i === pipIndex(this.workspace) ? IconPaths.pin : ''),
      badgeLabel: this.splitOn() && i === splitIndex(this.workspace) ? $r('app.string.tabs_beside') :
        $r('app.string.tabs_floating'),
      closeLabel: $r('app.string.tabs_close_named', this.label(chip)),
      // ArkUI has no named screen reader actions: say where the menu is (UI-20 item 4).
      hint: $r('app.string.a11y_tab_actions'),
      maxWidth: CHIP_MAX_W,
      controlId: `tab-${i}`,
      onOpen: () => this.change(activateTab(this.workspace, i)),
      onClose: () => this.change(closeTab(this.workspace, i))
    })
      .bindContextMenu(this.tabMenu(i), ResponseType.LongPress, inkContextMenu())
      .bindContextMenu(this.tabMenu(i), ResponseType.RightClick, inkContextMenu())
  }

  @Builder
  tabMenu(i: number) {
    Menu() {
      if (this.wide() && canArrange(this.workspace) && i !== splitIndex(this.workspace)) {
        MenuItem({ content: $r('app.string.tabs_open_beside') })
          .onClick(() => this.change(openBeside(this.workspace, i)))
      }
      if (this.wide() && canArrange(this.workspace) && i !== pipIndex(this.workspace)) {
        MenuItem({ content: $r('app.string.tabs_float') })
          .onClick(() => this.floatAt(i))
      }
      if (this.onNewWindow !== undefined) {
        MenuItem({ content: $r('app.string.tabs_new_window') })
          .onClick(() => this.onNewWindow?.(i))
          .id(`tabNewWindow-${i}`)
      }
      MenuItem({ content: $r('app.string.tabs_close') })
        .onClick(() => this.change(closeTab(this.workspace, i)))
      if (this.workspace.tabs.length > 1) {
        MenuItem({ content: $r('app.string.tabs_close_others') })
          .onClick(() => this.change(closeOtherTabs(this.workspace, i)))
      }
    }
  }

  // The panes

  @Builder
  paneSlot(index: number, slot: PaneSlot) {
    // A side of a split view waits for the workspace's width, so its editor starts in its own layout rather than
    // the window's for one frame.
    if (slot === 'single' || slot === 'pip' || this.areaW > 0) {
      // A new key makes a new editor: another tab, or the same tab asked to go to another place.
      ForEach(this.paneKeys(index), (key: string) => {
        this.pane(index, slot)
      }, (key: string) => key)
    }
  }

  @Builder
  pane(index: number, slot: PaneSlot) {
    TabPane({
      path: this.pathAt(index),
      // HDS sizes: the editor lays itself out by its pane (each side of a split, the floating window as a phone).
      // By the saved ratio, not the one being dragged: the layout changes once, when the divider is let go, and
      // an open panel doesn't turn into a sheet under the finger.
      paneBreakpoint: paneBreakpoint(slot, this.areaW, Number(this.workspace.splitRatio), DIVIDER_W),
      page: this.hint.path === this.pathAt(index) ? this.hint.page : '',
      line: this.hint.path === this.pathAt(index) ? this.hint.line : -1,
      onClose: () => this.closePath(this.pathAt(index)),
      onOpenPath: (path: string, pageId: string, line: number) => this.onOpenPath(path, pageId, line),
      onOpenTag: (tag: string) => this.onOpenTag(tag),
      onOpenStudy: () => this.onOpenStudy(),
      onRenamed: (path: string) => this.onRenamed(this.pathAt(index), path)
    })
  }

  @Builder
  divider() {
    InkSplitDivider({
      dragging: this.dragRatio >= 0,
      dividerWidth: DIVIDER_W,
      label: $r('app.string.tabs_divider'),
      percent: 100 * (this.dragRatio >= 0 ? this.dragRatio : clampRatio(Number(this.workspace.splitRatio))),
      controlId: 'tabsDivider',
      onStep: (direction: number) => this.stepDivider(direction)
    })
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 1 })
        .onActionStart(() => {
          this.dragStartRatio = clampRatio(Number(this.workspace.splitRatio));
          this.dragRatio = this.dragStartRatio;
        })
        .onActionUpdate((event: GestureEvent) => {
          const usable = Math.max(1, this.areaW - DIVIDER_W);
          const dx = this.layoutRtl ? -event.offsetX : event.offsetX;
          this.dragRatio = clampRatio(this.dragStartRatio + dx / usable);
        })
        .onActionEnd(() => this.endDividerDrag())
        .onActionCancel(() => this.endDividerDrag())
    )
  }

  // The floating window

  @Builder
  pipWindow() {
    Column() {
      Row({ space: Spacing.s1 }) {
        Text(this.chipName(pipIndex(this.workspace)))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.title)
          .fontColor(InkFloatingWindowLook.of(this.c()).title)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        this.stripButton(IconPaths.arrowUp, $r('app.string.tabs_bring_front'), 'pipFront',
          () => this.change(pipToFront(this.workspace)))
        this.stripButton(IconPaths.close, $r('app.string.tabs_close_window'), 'pipClose',
          () => this.change(unfloat(this.workspace)))
      }
      .width('100%')
      .height(PIP_TITLE_H)
      .padding({ left: Spacing.s3, right: Spacing.s1 })
      .backgroundColor(InkFloatingWindowLook.of(this.c()).fill)
      .border({ width: { bottom: 1 }, color: InkFloatingWindowLook.of(this.c()).grab })
      .id('pipTitle')
      .gesture(
        PanGesture({ distance: 1 })
          .onActionStart(() => {
            this.pipStart = this.pip;
          })
          .onActionUpdate((event: GestureEvent) => {
            this.pip = clampPipFrame(new PipFrame(this.pipStart.x + event.offsetX, this.pipStart.y + event.offsetY,
              this.pipStart.width, this.pipStart.height), this.areaW, this.areaH);
          })
      )
      Stack({ alignContent: Alignment.BottomEnd }) {
        this.paneSlot(pipIndex(this.workspace), 'pip')
        // The resize handle in the corner.
        Stack() {
          Column()
            .width(14)
            .height(14)
            .borderRadius({ bottomRight: 4 })
            .border({ width: { right: 3, bottom: 3 }, color: InkFloatingWindowLook.of(this.c()).corner })
        }
        .width(Size.hitTarget - 12)
        .height(Size.hitTarget - 12)
        .responseRegion({ x: -6, y: -6, width: Size.hitTarget, height: Size.hitTarget })
        .align(Alignment.Center)
        .accessibilityText($r('app.string.tabs_resize_window'))
        .id('pipResize')
        .gesture(
          PanGesture({ distance: 1 })
            .onActionStart(() => {
              this.pipStart = this.pip;
            })
            .onActionUpdate((event: GestureEvent) => {
              this.pip = clampPipFrame(new PipFrame(this.pipStart.x, this.pipStart.y,
                this.pipStart.width + event.offsetX, this.pipStart.height + event.offsetY), this.areaW, this.areaH);
            })
        )
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width(this.pip.width)
    .height(this.pip.height)
    .position({ x: this.pip.x, y: this.pip.y })
    .borderRadius(Radius.l)
    .clip(true)
    // Floating window (group 2): its fill and its 3:1 edge over the tabs under it.
    .border({ width: 1, color: InkFloatingWindowLook.of(this.c()).edge })
    .backgroundColor(InkFloatingWindowLook.of(this.c()).fill)
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .direction(this.layoutRtl ? Direction.Rtl : Direction.Ltr)
    .id('pipWindow')
  }

  // Helpers

  private change(next: Workspace): void {
    this.onChange(next);
  }

  private closePath(path: string): void {
    const at = this.workspace.tabs.findIndex((t: WorkspaceTab) => t.path === path);
    if (at >= 0) {
      this.change(closeTab(this.workspace, at));
    }
  }

  private floatAt(i: number): void {
    if (this.pip.width <= 0) {
      this.pip = defaultPipFrame(this.areaW, this.areaH, this.layoutRtl);
    }
    this.change(floatTab(this.workspace, i));
  }

  /** An arrow key on the divider: 5 % at a time, toward the side the arrow points to on screen. */
  private stepDivider(direction: number): void {
    const step = (this.layoutRtl ? 0 - direction : direction) * 0.05;
    this.dragRatio = clampRatio(clampRatio(Number(this.workspace.splitRatio)) + step);
    this.endDividerDrag();
  }

  private endDividerDrag(): void {
    const ratio = this.dragRatio;
    this.dragRatio = -1;
    if (ratio >= 0) {
      const next: Workspace = {
        tabs: this.workspace.tabs,
        active: this.workspace.active,
        split: this.workspace.split,
        splitRatio: ratio,
        pip: this.workspace.pip
      };
      this.change(next);
    }
  }

  private onArea(width: number, height: number): void {
    this.areaW = width;
    this.areaH = height;
    this.pip = this.pip.width > 0 ? clampPipFrame(this.pip, width, height) :
      defaultPipFrame(width, height, this.layoutRtl);
  }

  /** Split view and the floating window only at the large breakpoint; phones get one pane. */
  private wide(): boolean {
    return Breakpoints.usesSidebar(this.breakpoint);
  }

  private splitOn(): boolean {
    return this.wide() && splitIndex(this.workspace) >= 0;
  }

  private pipOn(): boolean {
    return this.wide() && pipIndex(this.workspace) >= 0;
  }

  private leadingWidth(): number {
    const ratio = this.dragRatio >= 0 ? this.dragRatio : clampRatio(Number(this.workspace.splitRatio));
    return Math.max(0, (this.areaW - DIVIDER_W) * ratio);
  }

  private pathAt(index: number): string {
    return index >= 0 && index < this.workspace.tabs.length ? this.workspace.tabs[index].path : '';
  }

  private chipName(index: number): string {
    return index >= 0 && index < this.chips.length ? this.label(this.chips[index]) : '';
  }

  /** A chip's name, or "Locked notebook" while the core hides that notebook's title (PAG-25). */
  private label(chip: TabChip): string {
    if (!chip.hidden) {
      return chip.name;
    }
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.applock_locked_notebook').id);
    } catch (e) {
      return '';
    }
  }

  private paneKeys(index: number): string[] {
    const path = this.pathAt(index);
    if (path.length === 0) {
      return [];
    }
    return [`${path}#${this.revs.get(path) ?? 0}`];
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** "N tabs" on the library, bottom trailing: brings the workspace back. */
@Component
export struct TabsPill {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop count: number = 0;
  onOpen: () => void = () => {
  };

  build() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: IconPaths.pages, color: inkColors(this.colorMode).onAccent, iconSize: 18 })
      Text($r('app.plural.tabs_count', this.count, this.count))
        .fontSize(TypeSize.callout)
        .fontWeight(FontWeights.callout)
        .fontColor(inkColors(this.colorMode).onAccent)
    }
    .height(Size.hitTarget)
    .padding({ left: Spacing.s4, right: Spacing.s4 })
    .borderRadius(Radius.full)
    .backgroundColor(inkColors(this.colorMode).accent)
    .shadow(ShadowStyle.OUTER_DEFAULT_SM)
    .onClick(() => this.onOpen())
    .id('tabsPill')
  }
}
