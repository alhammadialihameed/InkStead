// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { InkLibrary, PageSummary, PenPreset, PenTool } from 'libinkstead_ohos.so';
import { Breakpoints } from '../common/Breakpoints';
import { DeviceSettings, FingerDrawing } from '../common/DeviceSettings';
import { InkIcon } from '../components/InkIcon';
import { appLibrary, builtinTemplates } from '../core/CoreBridge';
import { SyncCenter } from '../core/SyncCenter';
import { concerns } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { ReadingFont } from '../design/ReadingFont';
import { EditorController } from './EditorController';
import { PageOverview, PaperSheet } from './PageOverview';
import { PageCanvas } from './PageCanvas';
import {
  DEFAULT_PEN_COLORS,
  DEFAULT_PEN_WIDTHS,
  ERASER_RADII,
  isPenTool,
  PEN_TOOLS,
  penIndex
} from './PenState';
import { EraserPanel, PenBox, ToolTray } from './ToolTray';

const PANEL_WIDTH = 280;

/**
 * The notebook editor (flow 2): title bar, page overview panel, the page and the floating pen
 * tray. All core work goes through EditorController.
 */
@Component
export struct NotebookEditor {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.SM;
  @StorageProp('inkstead.backgroundAt') @Watch('onBackground') backgroundAt: number = 0;
  @StorageProp('inkstead.settingsVersion') @Watch('reloadPresets') settingsVersion: number = 0;
  @Prop notebookId: string = '';
  /** Library path of the notebook, for sync positions and remote changes; '' when unknown. */
  @Prop notebookPath: string = '';
  /** Page to open first ("Continue where you left off"), '' for the first page. */
  @Prop initialPageId: string = '';
  onClose: () => void = () => {
  };

  // Tools
  @State tool: string = 'ballpoint';
  @State penColors: string[] = DEFAULT_PEN_COLORS.slice();
  @State penWidths: number[] = DEFAULT_PEN_WIDTHS.slice();
  @State eraserPartial: boolean = false;
  @State eraserRadius: number = ERASER_RADII[1];
  @State presets: PenPreset[] = [];
  @State activePreset: string = '';
  @State penBoxOpen: boolean = false;
  @State eraserOpen: boolean = false;

  // Document
  @State title: string = '';
  @State pages: PageSummary[] = [];
  @State pageIndex: number = 0;
  @State canUndo: boolean = false;
  @State canRedo: boolean = false;
  @State loaded: boolean = false;

  // Panels and sheets
  @State panelOpen: boolean = false;
  @State overviewSheet: boolean = false;
  @State paperSheet: boolean = false;
  @State paperAdding: boolean = true;
  @State paperTemplate: string = 'lined';
  private paperPageId: string = '';
  private templates: string[] = builtinTemplates();

  private library: InkLibrary | undefined = undefined;
  private controller: EditorController | undefined = undefined;
  private remoteListener: number = -1;
  private reportedPage: string = '';

  aboutToAppear(): void {
    const context = getContext(this);
    this.library = appLibrary(context);
    const c = new EditorController(this.library, context.cacheDir);
    c.onStateChanged = () => this.syncState();
    c.onError = (message: string) => this.toast(message);
    this.controller = c;
    this.loaded = c.open(this.notebookId, this.initialPageId.length > 0 ? this.initialPageId : undefined);
    this.title = c.title;
    this.syncState();
    this.reloadPresets();
    this.remoteListener = SyncCenter.addDocumentListener((path: string) => {
      if (concerns(path, this.notebookPath)) {
        this.controller?.pullRemote();
        this.title = this.controller?.title ?? this.title;
      }
    });
  }

  aboutToDisappear(): void {
    SyncCenter.removeDocumentListener(this.remoteListener);
    this.controller?.close();
  }

  /** Pen presets are synced settings; another device may have changed them. */
  reloadPresets(): void {
    try {
      this.presets = this.library?.penPresets() ?? [];
    } catch (e) {
      this.presets = [];
    }
  }

  onBackground(): void {
    this.controller?.saveNow();
  }

  build() {
    Column() {
      this.titleBar()
      Divider().color(this.c().outline)

      Row() {
        if (this.usesPanel() && this.panelOpen) {
          Column() {
            this.overview(1)
          }
          .width(PANEL_WIDTH)
          .height('100%')
          Divider().vertical(true).color(this.c().outline)
        }

        Stack({ alignContent: Alignment.Bottom }) {
          if (this.loaded) {
            PageCanvas({
              controller: this.controller,
              tool: this.tool,
              color: this.currentColor(),
              penWidth: this.currentWidth(),
              eraserPartial: this.eraserPartial,
              eraserRadius: this.eraserRadius,
              onToast: (message: ResourceStr) => this.toast(message),
              onStateChanged: () => this.syncState(),
              onPointerDown: () => this.closePanels()
            })
          } else {
            Text($r('app.string.notebook_open_failed'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurfaceMuted)
              .width('100%')
              .height('100%')
              .textAlign(TextAlign.Center)
          }

          Column({ space: Spacing.s3 }) {
            if (this.penBoxOpen) {
              PenBox({
                panelWidth: this.breakpoint === Breakpoints.SM ? 328 : 400,
                tool: this.penToolForBox(),
                color: this.currentColor(),
                penWidth: this.currentWidth(),
                presets: this.presets,
                activePreset: this.activePreset,
                onPreset: (p: PenPreset) => this.applyPreset(p),
                onTool: (t: string) => {
                  this.tool = t;
                  this.activePreset = '';
                },
                onWidth: (w: number) => this.setWidth(w),
                onColor: (color: string) => this.setColor(color),
                onSavePreset: () => this.savePreset()
              })
            }
            if (this.eraserOpen) {
              EraserPanel({
                partial: this.eraserPartial,
                radius: this.eraserRadius,
                onPartial: (partial: boolean) => {
                  this.eraserPartial = partial;
                },
                onRadius: (r: number) => {
                  this.eraserRadius = r;
                }
              })
            }
            ToolTray({
              tool: this.tool,
              penColors: this.penColors,
              compact: this.breakpoint === Breakpoints.SM,
              onPick: (t: string) => this.pickTool(t),
              onColor: (color: string) => this.setColor(color)
            })
          }
          .alignItems(HorizontalAlign.Center)
          .margin({ bottom: Spacing.s6 })
        }
        .layoutWeight(1)
        .height('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .bindSheet($$this.overviewSheet, this.overviewSheetContent(), {
        height: SheetSize.LARGE,
        dragBar: true,
        backgroundColor: this.c().surface,
        onDisappear: () => {
          this.overviewSheet = false;
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .bindSheet($$this.paperSheet, this.paperSheetContent(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      backgroundColor: this.c().surfaceRaised,
      onDisappear: () => {
        this.paperSheet = false;
      }
    })
  }

  // Title bar: back, pages, context line and title; undo, redo, bookmark, add page, more.

  @Builder
  titleBar() {
    Row({ space: Spacing.s1 }) {
      this.barButton(IconPaths.back, $r('app.string.back'), 'editorBack', () => this.close())
      this.barButton(IconPaths.pages, $r('app.string.pages'), 'togglePages', () => this.togglePages())

      Column() {
        Text($r('app.string.page_of', this.pageIndex + 1, Math.max(1, this.pages.length)))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
        Text(this.title)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontFamily(ReadingFont.family(FontWeights.headline, false))
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ start: LengthMetrics.vp(Spacing.s2) })

      this.barButton(IconPaths.undo, $r('app.string.undo'), 'undo', () => this.undo())
      this.barButton(IconPaths.redo, $r('app.string.redo'), 'redo', () => this.redo())
      this.barButton(IconPaths.bookmark, $r('app.string.bookmark_page'), 'bookmark', () => this.toggleBookmark())
      this.barButton(IconPaths.plus, $r('app.string.add_page'), 'addPage', () => this.openAddPage())
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.more, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.more'))
      .bindMenu(this.moreMenu())
      .id('editorMore')
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .backgroundColor(this.c().surface)
  }

  // Builder parameters are passed by value and do not update, so the button's state is read from
  // the component's own state through barActive and barEnabled.
  @Builder
  barButton(icon: string, label: Resource, id: string, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({
        path: icon,
        directional: id === 'editorBack',
        color: !this.barEnabled(id) ? this.c().outlineStrong :
          (this.barActive(id) ? this.c().onAccentContainer : this.c().onSurface)
      })
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .enabled(this.barEnabled(id))
    .backgroundColor(this.barActive(id) ? this.c().accentContainer : Color.Transparent)
    .accessibilityText(label)
    .id(id)
    .onClick(action)
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.change_paper') })
        .onClick(() => this.openChangePaper(this.currentPageId()))
      MenuItem({ content: $r('app.string.duplicate_page') })
        .onClick(() => this.controller?.duplicatePage(this.currentPageId()))
      MenuItem({ content: $r('app.string.delete_page') })
        .contentFontColor(this.c().danger)
        .onClick(() => this.controller?.deletePage(this.currentPageId()))
      MenuItemGroup({ header: $r('app.string.finger_drawing') }) {
        this.fingerItem($r('app.string.finger_auto'), 'auto')
        this.fingerItem($r('app.string.finger_always'), 'always')
        this.fingerItem($r('app.string.finger_never'), 'never')
      }
    }
  }

  @Builder
  fingerItem(label: Resource, mode: FingerDrawing) {
    MenuItem({ content: label })
      .selected(DeviceSettings.fingerDrawing() === mode)
      .selectIcon(true)
      .onClick(() => DeviceSettings.setFingerDrawing(mode))
  }

  @Builder
  overview(columns: number) {
    PageOverview({
      controller: this.controller,
      pages: this.pages,
      currentIndex: this.pageIndex,
      columns: columns,
      onOpen: (i: number) => {
        this.controller?.openPageAt(i);
        if (!this.usesPanel()) {
          this.overviewSheet = false;
        }
      },
      onAdd: () => this.openAddPage(),
      onDuplicate: (id: string) => this.controller?.duplicatePage(id),
      onDelete: (id: string) => this.controller?.deletePage(id),
      onMove: (from: number, to: number) => this.controller?.movePage(from, to),
      onBookmark: (id: string, on: boolean) => this.controller?.setBookmark(id, on),
      onChangePaper: (id: string) => this.openChangePaper(id)
    })
  }

  @Builder
  overviewSheetContent() {
    Column() {
      this.overview(3)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  paperSheetContent() {
    PaperSheet({
      templates: this.templates,
      selected: this.paperTemplate,
      adding: this.paperAdding,
      onPick: (t: string) => {
        this.paperTemplate = t;
      },
      onConfirm: (t: string, atEnd: boolean) => this.confirmPaper(t, atEnd),
      onCancel: () => {
        this.paperSheet = false;
      }
    })
  }

  // Tools

  private pickTool(t: string): void {
    if (t === this.tool && isPenTool(t)) {
      this.penBoxOpen = !this.penBoxOpen;
      this.eraserOpen = false;
      return;
    }
    if (t === this.tool && t === 'eraser') {
      this.eraserOpen = !this.eraserOpen;
      this.penBoxOpen = false;
      return;
    }
    this.tool = t;
    this.penBoxOpen = false;
    this.eraserOpen = false;
  }

  /** Colors go to the active pen, or to the ballpoint when the eraser or lasso is active. */
  private setColor(color: string): void {
    const pen = isPenTool(this.tool) ? this.tool : 'ballpoint';
    const colors = this.penColors.slice();
    colors[penIndex(pen)] = color;
    this.penColors = colors;
    this.tool = pen;
    this.activePreset = '';
  }

  private setWidth(width: number): void {
    const pen = isPenTool(this.tool) ? this.tool : 'ballpoint';
    const widths = this.penWidths.slice();
    widths[penIndex(pen)] = width;
    this.penWidths = widths;
    this.activePreset = '';
  }

  private applyPreset(p: PenPreset): void {
    const i = penIndex(p.style.tool);
    const colors = this.penColors.slice();
    const widths = this.penWidths.slice();
    colors[i] = p.style.color;
    widths[i] = p.style.width;
    this.penColors = colors;
    this.penWidths = widths;
    this.tool = p.style.tool;
    this.activePreset = p.id;
  }

  private savePreset(): void {
    const pen = this.penToolForBox();
    const i = penIndex(pen);
    const preset: PenPreset = {
      id: `preset-${Date.now().toString(36)}`,
      name: `${this.presets.length + 1}`,
      style: { tool: pen as PenTool, color: this.penColors[i], width: this.penWidths[i] }
    };
    const list = this.presets.concat([preset]);
    try {
      this.library?.setPenPresets(list);
      this.presets = list;
      this.activePreset = preset.id;
      this.toast($r('app.string.toast_preset_saved'));
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
  }

  private penToolForBox(): string {
    return isPenTool(this.tool) ? this.tool : PEN_TOOLS[0];
  }

  private currentColor(): string {
    return this.penColors[penIndex(this.penToolForBox())];
  }

  private currentWidth(): number {
    return this.penWidths[penIndex(this.penToolForBox())];
  }

  // Pages

  private togglePages(): void {
    if (this.usesPanel()) {
      this.panelOpen = !this.panelOpen;
    } else {
      this.overviewSheet = true;
    }
  }

  private openAddPage(): void {
    const page = this.pages[this.pageIndex];
    this.paperTemplate = page === undefined ? 'lined' : page.template;
    this.paperAdding = true;
    this.overviewSheet = false;
    this.paperSheet = true;
  }

  private openChangePaper(pageId: string): void {
    const page = this.pages.find((p: PageSummary) => p.id === pageId);
    this.paperPageId = pageId;
    this.paperTemplate = page === undefined ? 'lined' : page.template;
    this.paperAdding = false;
    this.overviewSheet = false;
    this.paperSheet = true;
  }

  private confirmPaper(template: string, atEnd: boolean): void {
    this.paperSheet = false;
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    if (this.paperAdding) {
      c.addPage(atEnd ? this.pages.length : this.pageIndex + 1, template);
      this.toast($r('app.string.toast_page_added', c.pageIndex + 1));
    } else if (this.paperPageId.length > 0) {
      c.setTemplate(this.paperPageId, template);
    }
  }

  private toggleBookmark(): void {
    const page = this.pages[this.pageIndex];
    if (page !== undefined) {
      this.controller?.setBookmark(page.id, !page.bookmarked);
    }
  }

  private isBookmarked(): boolean {
    const page = this.pages[this.pageIndex];
    return page !== undefined && page.bookmarked;
  }

  private currentPageId(): string {
    const page = this.pages[this.pageIndex];
    return page === undefined ? '' : page.id;
  }

  private barActive(id: string): boolean {
    if (id === 'togglePages') {
      return this.panelOpen && this.usesPanel();
    }
    return id === 'bookmark' && this.isBookmarked();
  }

  private barEnabled(id: string): boolean {
    if (id === 'undo') {
      return this.canUndo;
    }
    return id === 'redo' ? this.canRedo : true;
  }

  private closePanels(): void {
    this.penBoxOpen = false;
    this.eraserOpen = false;
  }

  private undo(): void {
    this.controller?.undo();
  }

  private redo(): void {
    this.controller?.redo();
  }

  private close(): void {
    this.controller?.close();
    this.onClose();
  }

  private syncState(): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    this.pages = c.pages.slice();
    this.pageIndex = c.pageIndex;
    this.canUndo = c.canUndo;
    this.canRedo = c.canRedo;
    const page = c.currentPage;
    if (page !== undefined && page.id !== this.reportedPage) {
      this.reportedPage = page.id;
      SyncCenter.setPosition(this.notebookPath, page.id);
    }
  }

  private usesPanel(): boolean {
    return this.breakpoint !== Breakpoints.SM;
  }

  private toast(message: ResourceStr): void {
    try {
      promptAction.showToast({ message: message, duration: 2000 });
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
