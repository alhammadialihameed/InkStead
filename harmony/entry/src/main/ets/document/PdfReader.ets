// SPDX-License-Identifier: GPL-3.0-or-later

import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DocHit, DocRect, FormField, Highlight, NoteVersion, OutlineEntry, PenPreset } from 'libinkstead_ohos.so';
import { HistoryPanel } from '../history/HistoryPanel';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { DeviceSettings, FingerDrawing } from '../common/DeviceSettings';
import { snippetRuns, SnippetRun } from '../common/TextUtil';
import { InkIcon } from '../components/InkIcon';
import { NamePrompt } from '../components/Overlays';
import { appLibrary, errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { SyncCenter } from '../core/SyncCenter';
import { DocIcons } from '../design/DocIcons';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { MIN_TOUCH, touchArea } from '../common/A11yRules';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion, InkPen } from '../design/Motion';
import { DEFAULT_PEN_COLORS, DEFAULT_PEN_WIDTHS, ERASER_RADII, isPenTool, PEN_TOOLS, penIndex } from '../editor/PenState';
import { EraserPanel, PenBox, ToolTray } from '../editor/ToolTray';
import { exportDocument } from './DocExport';
import {
  arkColor,
  excerptNoteTitle,
  excerptScale,
  HIGHLIGHT_COLORS,
  joinPath,
  marginFor,
  MARGIN_DEFAULT_FRACTION,
  parentOf,
  parsePageInput,
  pdfStartPage,
  sortHighlights
} from './DocModel';
import { DocSidebar } from './DocSidebar';
import { PdfCanvas } from './PdfCanvas';
import { PdfSession, selectionRects } from './PdfSession';
import { TextSelection } from './PdfText';
import { PdfViewController } from './PdfViewController';
import { inkDialog, inkMenu, inkSheet } from '../design/SheetStyle';

const SIDEBAR_WIDTH = 300;
const SEARCH_LIMIT = 500;

/** What the floating menu over the page is for. */
enum Popup {
  None,
  Selection,
  Excerpt,
  Highlight
}

/**
 * The PDF reader (flow 4): title bar with page number, sidebar, search, the continuous page view
 * with ink, highlights and form fields, the pen tray with the text and excerpt tools, and the
 * margin and export sheets.
 */
@Component
export struct PdfReader {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.SM;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp('inkstead.backgroundAt') @Watch('onBackground') backgroundAt: number = 0;
  @Prop docPath: string = '';
  /** Page to open at (0-based), -1 for the first page or the handoff position. */
  @Prop initialPage: number = -1;
  onClose: () => void = () => {
  };
  onOpenNote: (path: string) => void = () => {
  };

  @State loaded: boolean = false;
  @State failed: string = '';
  @State title: string = '';
  @State pageCount: number = 0;
  @State page: number = 0;
  @State version: number = 0;
  @State canUndo: boolean = false;
  @State canRedo: boolean = false;
  @State highlights: Highlight[] = [];
  @State outlineEntries: OutlineEntry[] = [];
  @State hasForm: boolean = false;
  @State showFields: boolean = true;

  // Tools
  @State tool: string = 'text';
  @State penColors: string[] = DEFAULT_PEN_COLORS.slice();
  @State penWidths: number[] = DEFAULT_PEN_WIDTHS.slice();
  @State eraserPartial: boolean = false;
  @State eraserRadius: number = ERASER_RADII[1];
  @State presets: PenPreset[] = [];
  @State penBoxOpen: boolean = false;
  @State eraserOpen: boolean = false;

  // Panels
  @State sidebarOpen: boolean = false;
  @State sidebarSheet: boolean = false;
  @State searchOpen: boolean = false;
  @State query: string = '';
  @State hits: DocHit[] = [];
  @State searching: boolean = false;
  @State activeHit: number = -1;
  @State popup: Popup = Popup.None;
  @State popupX: number = 0;
  @State popupY: number = 0;
  @State noteText: string = '';
  @State editColor: string = HIGHLIGHT_COLORS[0];
  @State goToOpen: boolean = false;
  @State marginSheet: boolean = false;
  @State marginFraction: number = MARGIN_DEFAULT_FRACTION;
  @State marginAll: boolean = false;
  @State exportSheet: boolean = false;
  @State historySheet: boolean = false;
  @State exportFlatten: boolean = true;
  @State exporting: boolean = false;

  private session: PdfSession | undefined = undefined;
  private view: PdfViewController = new PdfViewController();
  private selection: TextSelection | undefined = undefined;
  private selectionPage: number = -1;
  private excerptPage: number = -1;
  private excerptRect: DocRect | undefined = undefined;
  private editing: Highlight | undefined = undefined;
  private cancelSearch: () => void = () => {
  };
  private remoteListener: number = -1;
  private reportedPage: number = -1;

  aboutToAppear(): void {
    try {
      const s = PdfSession.open(getContext(this), this.docPath);
      s.onError = (message: string) => this.toast(message);
      this.session = s;
      this.view.session = s;
      this.view.layout.setPages(s.sizes, s.margins);
      this.title = s.title;
      this.pageCount = s.pageCount;
      this.highlights = sortHighlights(s.highlights, false);
      this.outlineEntries = s.outline();
      this.hasForm = s.hasForm();
      this.loaded = s.pageCount > 0;
      if (!this.loaded) {
        this.failed = 'empty';
      }
      LibraryApi.of(getContext(this)).markOpened(this.docPath);
      // A #page link or jump first, then another device's newer position, then the last one read.
      const start = pdfStartPage(this.initialPage, this.handoffPage(), s.readingPage(), s.pageCount);
      if (start > 0) {
        this.view.goToPage(start, 0);
        this.page = start;
      }
      s.setReadingPage(start);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'pdf: open %{public}s failed: %{public}s', this.docPath, errorText(e));
      this.failed = errorText(e);
    }
    try {
      this.presets = appLibrary(getContext(this)).penPresets();
    } catch (e) {
      this.presets = [];
    }
    this.remoteListener = SyncCenter.addDocumentListener((changed: string) => {
      if (changed.length === 0 || changed.startsWith(this.docPath)) {
        if (this.session?.pullRemote() === true) {
          this.refreshAnnotations();
        }
      }
    });
  }

  aboutToDisappear(): void {
    SyncCenter.removeDocumentListener(this.remoteListener);
    this.cancelSearch();
    this.session?.close();
  }

  onBackground(): void {
    this.session?.saveNow();
  }

  build() {
    Column() {
      this.titleBar()
      Divider().color(this.c().outline)
      if (this.hasForm && this.loaded) {
        this.formBar()
      }
      Row() {
        if (this.usesPanel() && this.sidebarOpen && this.loaded) {
          Column() {
            this.sidebar()
          }
          .width(SIDEBAR_WIDTH)
          .height('100%')
          .transition(InkMotion.slide(TransitionEdge.START, Motion.panel))
          Divider().vertical(true).color(this.c().outline)
        }
        Stack({ alignContent: Alignment.Bottom }) {
          if (this.loaded) {
            PdfCanvas({
              controller: this.view,
              tool: this.tool,
              color: this.currentColor(),
              penWidth: this.currentWidth(),
              eraserPartial: this.eraserPartial,
              eraserRadius: this.eraserRadius,
              version: this.version,
              showFields: this.showFields,
              onPageChanged: (p: number) => this.pageChanged(p),
              onSelection: (sel: TextSelection | undefined, p: number, x: number, y: number) =>
              this.selectionChanged(sel, p, x, y),
              onExcerpt: (p: number, rect: DocRect, x: number, y: number) => this.excerptReady(p, rect, x, y),
              onTapHighlight: (h: Highlight, x: number, y: number) => this.editHighlight(h, x, y),
              onInkChanged: () => this.inkChanged(),
              onPointerDown: () => this.closePanels(),
              onFieldValue: (field: FormField, value: string) => this.session?.setFormValue(field, value)
            })
          } else {
            this.failure()
          }

          if (this.popup !== Popup.None) {
            this.popupMenu()
          }

          if (this.loaded) {
            this.trays()
          }

          if (this.searchOpen) {
            Column() {
              this.searchPanel()
            }
            .width('100%')
            .height('100%')
            .alignItems(HorizontalAlign.End)
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .layoutWeight(1)
        .height('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .bindSheet($$this.sidebarSheet, this.sidebarSheetContent(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.sidebarSheet = false;
        }
      }))

      if (this.goToOpen) {
        NamePrompt({
          heading: $r('app.string.doc_go_to_page'),
          initial: `${this.page + 1}`,
          confirmLabel: $r('app.string.doc_go'),
          onDone: (value: string) => this.goTo(value),
          onCancel: () => {
            this.goToOpen = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .bindSheet($$this.marginSheet, this.marginSheetContent(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.marginSheet = false;
      }
    }))
    .bindSheet($$this.exportSheet, this.exportSheetContent(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.exportSheet = false;
      }
    }))
    .bindSheet($$this.historySheet, this.historySheetContent(), inkSheet({
      height: SheetSize.LARGE,
      width: '92%',
      dragBar: true,
      title: { title: $r('app.string.history_title') },
      onDisappear: () => {
        this.historySheet = false;
      }
    }))
    .keyboardShortcut('f', [ModifierKey.CTRL], () => {
      this.searchOpen = true;
    })
  }

  // Title bar

  @Builder
  titleBar() {
    Row({ space: Spacing.s1 }) {
      this.barButton(IconPaths.back, $r('app.string.back'), 'docBack', () => this.close())
      this.barButton(DocIcons.contents, $r('app.string.doc_sidebar'), 'docSidebar', () => this.toggleSidebar())
      Column() {
        Text(this.title)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.pageCount > 0) {
          Text($r('app.string.page_of', this.page + 1, this.pageCount))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().accent)
            .maxLines(1)
            .onClick(() => {
              this.goToOpen = true;
            })
            .accessibilityText($r('app.string.doc_go_to_page'))
            .id('docPageNumber')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ start: LengthMetrics.vp(Spacing.s2) })

      this.barButton(IconPaths.undo, $r('app.string.undo'), 'docUndo', () => this.undo())
      this.barButton(IconPaths.redo, $r('app.string.redo'), 'docRedo', () => this.redo())
      this.barButton(IconPaths.search, $r('app.string.search'), 'docSearch', () => {
        this.searchOpen = !this.searchOpen;
      })
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.more, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.more'))
      .bindMenu(this.moreMenu(), inkMenu())
      .enabled(this.loaded)
      .id('docMore')
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .backgroundColor(this.c().surface)
  }

  @Builder
  barButton(icon: string, label: Resource, id: string, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({
        path: icon,
        directional: id === 'docBack',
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
  historySheetContent() {
    if (this.historySheet && this.session !== undefined) {
      HistoryPanel({
        source: this.session.versionSource(),
        onRestored: (version: NoteVersion) => {
          this.historySheet = false;
          this.session?.pullRemote();
          this.refreshAnnotations();
        }
      })
    }
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.history_menu') })
        .onClick(() => {
          this.session?.saveNow();
          this.historySheet = true;
        })
        .id('versionHistory')
      MenuItem({ content: $r('app.string.doc_extra_margin') })
        .onClick(() => this.openMargin())
      MenuItem({ content: $r('app.string.doc_export') })
        .onClick(() => {
          this.exportSheet = true;
        })
      MenuItem({ content: $r('app.string.doc_go_to_page') })
        .onClick(() => {
          this.goToOpen = true;
        })
      MenuItem({ content: $r('app.string.doc_zoom_in') })
        .onClick(() => this.view.zoomBy(1.25))
      MenuItem({ content: $r('app.string.doc_zoom_out') })
        .onClick(() => this.view.zoomBy(0.8))
      MenuItem({ content: $r('app.string.doc_fit_width') })
        .onClick(() => this.view.fitWidth())
      if (this.hasForm) {
        MenuItem({ content: $r('app.string.doc_highlight_fields') })
          .selected(this.showFields)
          .selectIcon(true)
          .onClick(() => {
            this.showFields = !this.showFields;
          })
      }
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
  formBar() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: DocIcons.form, color: this.c().onAccentContainer, iconSize: 20 })
      Text($r('app.string.doc_has_form'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onAccentContainer)
        .layoutWeight(1)
      Text($r('app.string.doc_highlight_fields'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onAccentContainer)
      Toggle({ type: ToggleType.Switch, isOn: this.showFields })
        .onChange((on: boolean) => {
          this.showFields = on;
        })
        .id('docFieldsToggle')
    }
    .width('100%')
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s1, bottom: Spacing.s1 })
    .backgroundColor(this.c().accentContainer)
  }

  @Builder
  failure() {
    Column({ space: Spacing.s3 }) {
      Text(this.failed === 'empty' ? $r('app.string.doc_damaged') : $r('app.string.doc_open_failed'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
      if (this.failed.length > 0 && this.failed !== 'empty') {
        Text(this.failed)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .textAlign(TextAlign.Center)
      }
    }
    .padding(Spacing.s8)
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  // Sidebar

  @Builder
  sidebar() {
    DocSidebar({
      session: this.session,
      entries: this.outlineEntries,
      highlights: this.highlights,
      currentPage: this.page,
      pageCount: this.pageCount,
      showPages: true,
      onOpenEntry: (e: OutlineEntry) => {
        if (e.page !== undefined && e.page !== null) {
          this.view.goToPage(Number(e.page), 0);
        }
        this.sidebarSheet = false;
      },
      onOpenPage: (p: number) => {
        this.view.goToPage(p, 0);
        this.sidebarSheet = false;
      },
      onOpenHighlight: (h: Highlight) => {
        if (h.page !== undefined && h.page !== null && h.rects.length > 0) {
          this.view.flashArea(Number(h.page), h.rects[0]);
        }
        this.sidebarSheet = false;
      }
    })
  }

  @Builder
  sidebarSheetContent() {
    Column() {
      this.sidebar()
    }
    .width('100%')
    .height('100%')
  }

  // Tools: text select and excerpt next to the notebook's pen tray.

  @Builder
  trays() {
    Column({ space: Spacing.s3 }) {
      if (this.penBoxOpen) {
        PenBox({
          panelWidth: this.breakpoint === Breakpoints.SM ? 328 : 400,
          tool: this.penToolForBox(),
          color: this.currentColor(),
          penWidth: this.currentWidth(),
          presets: this.presets,
          activePreset: '',
          onPreset: (p: PenPreset) => this.applyPreset(p),
          onTool: (t: string) => {
            this.tool = t;
          },
          onWidth: (w: number) => this.setWidth(w),
          onColor: (color: string) => this.setColor(color),
          onSavePreset: () => {
            this.penBoxOpen = false;
          }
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
      Row({ space: Spacing.s2 }) {
        Row({ space: Spacing.s1 }) {
          this.docTool(DocIcons.textSelect, $r('app.string.doc_tool_text'), 'text')
          this.docTool(DocIcons.scissors, $r('app.string.doc_tool_excerpt'), 'excerpt')
        }
        .padding(Spacing.s1)
        .borderRadius(Radius.full)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline })
        ToolTray({
          tool: this.tool,
          penColors: this.penColors,
          compact: this.breakpoint === Breakpoints.SM,
          onPick: (t: string) => this.pickTool(t),
          onColor: (color: string) => this.setColor(color)
        })
      }
    }
    .alignItems(HorizontalAlign.Center)
    .margin({ bottom: Spacing.s6 })
  }

  @Builder
  docTool(icon: string, label: Resource, id: string) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: icon, color: this.tool === id ? this.c().onAccentContainer : this.c().onSurface })
    }
    .width(Size.toolButton)
    .height(Size.toolButton)
    .backgroundColor(this.tool === id ? this.c().accentContainer : Color.Transparent)
    .accessibilityText(label)
    .id(`docTool-${id}`)
    .onClick(() => this.pickTool(id))
  }

  // Popups over the page: selection menu, excerpt menu, highlight editor.

  @Builder
  popupMenu() {
    Column({ space: Spacing.s2 }) {
      if (this.popup === Popup.Selection) {
        this.colorRow((color: string) => this.highlightSelection(color, ''))
        Row({ space: Spacing.s1 }) {
          this.menuButton($r('app.string.doc_copy'), 'selCopy', () => this.copySelection())
          this.menuButton($r('app.string.doc_add_note'), 'selNote', () => this.highlightWithNote())
          this.menuButton($r('app.string.doc_clip_to_note'), 'selClip', () => this.clipSelection())
          this.menuButton($r('app.string.cancel'), 'selCancel', () => this.dismissPopup(true))
        }
      } else if (this.popup === Popup.Excerpt) {
        Row({ space: Spacing.s1 }) {
          this.menuButton($r('app.string.doc_add_to_collection'), 'exCollect', () => this.saveExcerpt())
          this.menuButton($r('app.string.doc_copy'), 'exCopy', () => this.copyExcerptText())
          this.menuButton($r('app.string.cancel'), 'exCancel', () => this.dismissPopup(true))
        }
      } else if (this.popup === Popup.Highlight) {
        this.colorRow((color: string) => {
          this.editColor = color;
        })
        TextArea({ text: this.noteText, placeholder: $r('app.string.doc_note_placeholder') })
          .width(280)
          .height(88)
          .fontSize(TypeSize.subhead)
          .onChange((value: string) => {
            this.noteText = value;
          })
          .id('docNoteInput')
        Row({ space: Spacing.s1 }) {
          this.menuButton($r('app.string.doc_copy'), 'hlCopy', () => this.copyText(this.editing?.quote ?? ''))
          this.menuButton($r('app.string.delete'), 'hlDelete', () => this.deleteHighlight())
          this.menuButton($r('app.string.done'), 'hlDone', () => this.saveHighlightEdit())
        }
      }
    }
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow({ radius: 12, color: '#33000000', offsetY: 4 })
    .position({ x: Math.max(Spacing.s2, this.popupX - 150), y: Math.max(Spacing.s2, this.popupY - 120) })
    .direction(this.layoutRtl ? Direction.Rtl : Direction.Ltr)
  }

  @Builder
  colorRow(pick: (color: string) => void) {
    // 26 vp swatches with 48 vp touch areas that do not overlap.
    Row({ space: MIN_TOUCH - 26 }) {
      ForEach(HIGHLIGHT_COLORS, (color: string, i: number) => {
        Circle()
          .width(26)
          .height(26)
          .responseRegion(touchArea(26, 26))
          .fill(arkColor(color))
          .stroke(this.popup === Popup.Highlight && this.editColor === color ? this.c().onSurface : this.c().outline)
          .strokeWidth(this.popup === Popup.Highlight && this.editColor === color ? 2 : 1)
          .onClick(() => pick(color))
          .accessibilityText($r('app.string.doc_highlight_color', i + 1))
      }, (color: string) => color)
    }
  }

  @Builder
  menuButton(label: Resource, id: string, action: () => void) {
    Button(label)
      .fontSize(TypeSize.footnote)
      .fontColor(id === 'hlDelete' ? this.c().danger : this.c().onSurface)
      .backgroundColor(Color.Transparent)
      .height(Size.hitTarget)
      .id(id)
      .onClick(action)
  }

  // Search (DOC-04 step 5)

  @Builder
  searchPanel() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        TextInput({ text: this.query, placeholder: $r('app.string.doc_search_placeholder') })
          .layoutWeight(1)
          .defaultFocus(true)
          .onChange((value: string) => {
            this.query = value;
          })
          .onSubmit(() => this.runSearch())
          .id('docSearchInput')
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.doc_close'))
        .onClick(() => this.closeSearch())
      }
      if (this.searching || this.hits.length > 0 || this.query.length > 0) {
        Text(this.searching ? $r('app.string.doc_searching') : $r('app.plural.doc_matches', this.hits.length,
          this.hits.length))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
      List() {
        ForEach(this.hits, (hit: DocHit, i: number) => {
          ListItem() {
            Column({ space: 2 }) {
              if (hit.page !== undefined && hit.page !== null) {
                Text($r('app.string.doc_page_short', Number(hit.page) + 1))
                  .fontSize(TypeSize.caption)
                  .fontColor(this.c().onSurfaceMuted)
              }
              Text() {
                ForEach(snippetRuns(hit.snippet), (run: SnippetRun) => {
                  Span(run.text)
                    .fontWeight(run.hit ? FontWeights.headline : FontWeights.footnote)
                    .fontColor(run.hit ? this.c().onSurface : this.c().onSurfaceMuted)
                })
              }
              .fontSize(TypeSize.footnote)
              .maxLines(3)
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding(Spacing.s2)
            .borderRadius(Radius.s)
            .backgroundColor(i === this.activeHit ? this.c().surfaceSunken : Color.Transparent)
            .onClick(() => this.showHit(i))
          }
        }, (hit: DocHit, i: number) => `${i}-${hit.page}`)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width(this.breakpoint === Breakpoints.SM ? '100%' : 320)
    .height('70%')
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .margin(Spacing.s2)
  }

  // Sheets

  @Builder
  marginSheetContent() {
    Column({ space: Spacing.s4 }) {
      Text($r('app.string.doc_extra_margin'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
      Row() {
        Text($r('app.string.doc_margin_width'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text(`${Math.round(this.marginFraction * 100)} %`)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      Slider({ value: this.marginFraction * 100, min: 10, max: 100, step: 5 })
        .width('100%')
        .onChange((value: number) => {
          this.marginFraction = value / 100;
        })
        .id('docMarginSlider')
      Row() {
        Text($r('app.string.doc_margin_all_pages'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.marginAll })
          .onChange((on: boolean) => {
            this.marginAll = on;
          })
      }
      .width('100%')
      Text($r('app.string.doc_margin_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s3 }) {
        Button($r('app.string.doc_remove_margin'))
          .fontColor(this.c().danger)
          .backgroundColor(Color.Transparent)
          .onClick(() => this.applyMargin(true))
        Blank()
        Button($r('app.string.doc_apply'))
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .onClick(() => this.applyMargin(false))
          .id('docMarginApply')
      }
      .width('100%')
    }
    .padding(Spacing.s6)
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  exportSheetContent() {
    Column({ space: Spacing.s4 }) {
      Text($r('app.string.doc_export'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
      this.exportOption($r('app.string.doc_export_flattened'), $r('app.string.doc_export_flattened_hint'), true)
      this.exportOption($r('app.string.doc_export_layers'), $r('app.string.doc_export_layers_hint'), false)
      Text($r('app.string.doc_export_where'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row() {
        Blank()
        Button(this.exporting ? $r('app.string.doc_exporting') : $r('app.string.doc_export_action'))
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .enabled(!this.exporting)
          .onClick(() => this.runExport())
          .id('docExportRun')
      }
      .width('100%')
    }
    .padding(Spacing.s6)
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  exportOption(label: Resource, hint: Resource, flatten: boolean) {
    Row({ space: Spacing.s3 }) {
      Radio({ value: flatten ? 'flat' : 'layers', group: 'docExportType' })
        .checked(this.exportFlatten === flatten)
        .onChange((on: boolean) => {
          if (on) {
            this.exportFlatten = flatten;
          }
        })
      Column({ space: 2 }) {
        Text(label)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(hint)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .onClick(() => {
      this.exportFlatten = flatten;
    })
  }

  // Page and view

  private pageChanged(p: number): void {
    this.page = p;
    this.canUndo = this.session?.canUndo() ?? false;
    this.canRedo = this.session?.canRedo() ?? false;
    this.session?.setReadingPage(p);
    if (p !== this.reportedPage) {
      this.reportedPage = p;
      // SYN-11: other devices can continue at this page. The page id of a PDF is its number.
      SyncCenter.setPosition(this.docPath, `${p + 1}`);
    }
  }

  private handoffPage(): number {
    const h = SyncCenter.handoff();
    if (h === undefined || h.path !== this.docPath) {
      return -1;
    }
    const n = parseInt(h.pageId ?? '', 10);
    return Number.isNaN(n) ? -1 : n - 1;
  }

  private goTo(value: string): void {
    this.goToOpen = false;
    const target = parsePageInput(value, this.pageCount);
    if (target < 0) {
      this.toast($r('app.string.doc_no_such_page', this.pageCount));
      return;
    }
    this.view.goToPage(target, 0);
  }

  private toggleSidebar(): void {
    if (this.usesPanel()) {
      this.sidebarOpen = !this.sidebarOpen;
    } else {
      this.sidebarSheet = true;
    }
  }

  private refreshAnnotations(): void {
    const s = this.session;
    if (s === undefined) {
      return;
    }
    this.highlights = sortHighlights(s.highlights, false);
    this.canUndo = s.canUndo();
    this.canRedo = s.canRedo();
    this.version++;
  }

  private inkChanged(): void {
    this.canUndo = this.session?.canUndo() ?? false;
    this.canRedo = this.session?.canRedo() ?? false;
  }

  private undo(): void {
    if ((this.session?.undo() ?? -1) >= 0) {
      this.refreshAnnotations();
    }
  }

  private redo(): void {
    if ((this.session?.redo() ?? -1) >= 0) {
      this.refreshAnnotations();
    }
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
    this.dismissPopup(true);
  }

  private setColor(color: string): void {
    const pen = isPenTool(this.tool) ? this.tool : 'ballpoint';
    const colors = this.penColors.slice();
    colors[penIndex(pen)] = color;
    this.penColors = colors;
    this.tool = pen;
  }

  private setWidth(width: number): void {
    const pen = this.penToolForBox();
    const widths = this.penWidths.slice();
    widths[penIndex(pen)] = width;
    this.penWidths = widths;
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

  private closePanels(): void {
    this.penBoxOpen = false;
    this.eraserOpen = false;
    if (this.popup === Popup.Highlight) {
      this.popup = Popup.None;
    }
  }

  // Text selection and highlights (DOC-03)

  private selectionChanged(sel: TextSelection | undefined, page: number, x: number, y: number): void {
    this.selection = sel;
    this.selectionPage = page;
    if (sel === undefined) {
      if (this.popup === Popup.Selection) {
        this.popup = Popup.None;
      }
      return;
    }
    this.popupX = x;
    this.popupY = y;
    this.popup = Popup.Selection;
  }

  private highlightSelection(color: string, note: string): Highlight | undefined {
    const s = this.session;
    const sel = this.selection;
    if (s === undefined || sel === undefined || this.selectionPage < 0) {
      return undefined;
    }
    const h = s.addHighlight(this.selectionPage, selectionRects(sel), sel.quote, color, note);
    this.dismissPopup(true);
    this.refreshAnnotations();
    return h;
  }

  private highlightWithNote(): void {
    const x = this.popupX;
    const y = this.popupY;
    const h = this.highlightSelection(HIGHLIGHT_COLORS[0], '');
    if (h !== undefined) {
      this.editHighlight(h, x, y);
    }
  }

  private editHighlight(shown: Highlight, x: number, y: number): void {
    // The note as the document has it now, also when another device changed it.
    const h: Highlight = this.session?.freshHighlight(shown) ?? shown;
    this.editing = h;
    this.noteText = h.note;
    this.editColor = h.color;
    this.popupX = x;
    this.popupY = y;
    this.popup = Popup.Highlight;
  }

  private saveHighlightEdit(): void {
    const h = this.editing;
    if (h !== undefined && (h.note !== this.noteText || h.color !== this.editColor)) {
      this.session?.saveHighlightEdit(h, this.editColor, this.noteText);
      this.refreshAnnotations();
    }
    this.editing = undefined;
    this.popup = Popup.None;
  }

  private deleteHighlight(): void {
    const h = this.editing;
    if (h !== undefined) {
      this.session?.deleteHighlight(h.id);
      this.refreshAnnotations();
    }
    this.editing = undefined;
    this.popup = Popup.None;
  }

  private copySelection(): void {
    const sel = this.selection;
    if (sel !== undefined) {
      this.copyText(sel.quote);
    }
    this.dismissPopup(true);
  }

  private copyText(text: string): void {
    if (text.length === 0) {
      return;
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.toast($r('app.string.doc_copied'));
    }).catch((e: BusinessError) => {
      hilog.warn(0x0000, 'Inkstead', 'pasteboard: %{public}s', e.message);
    });
  }

  private dismissPopup(clearSelection: boolean): void {
    this.popup = Popup.None;
    this.selection = undefined;
    this.excerptRect = undefined;
    this.editing = undefined;
    if (clearSelection) {
      this.view.clearSelection();
    }
  }

  // Excerpts (DOC-10)

  private excerptReady(page: number, rect: DocRect, x: number, y: number): void {
    this.excerptPage = page;
    this.excerptRect = rect;
    this.popupX = x;
    this.popupY = y;
    this.popup = Popup.Excerpt;
  }

  /** "Clip to note" from a text selection: the selection's area as an excerpt. */
  private clipSelection(): void {
    const sel = this.selection;
    if (sel === undefined || sel.rects.length === 0) {
      return;
    }
    let x0 = Number.MAX_VALUE;
    let y0 = Number.MAX_VALUE;
    let x1 = -Number.MAX_VALUE;
    let y1 = -Number.MAX_VALUE;
    for (const r of sel.rects) {
      x0 = Math.min(x0, r.x);
      y0 = Math.min(y0, r.y);
      x1 = Math.max(x1, r.x + r.width);
      y1 = Math.max(y1, r.y + r.height);
    }
    this.excerptPage = this.selectionPage;
    this.excerptRect = { x: x0 - 2, y: y0 - 2, width: x1 - x0 + 4, height: y1 - y0 + 4 };
    this.saveExcerpt();
  }

  private copyExcerptText(): void {
    const s = this.session;
    const rect = this.excerptRect;
    if (s !== undefined && rect !== undefined) {
      // Q-DOC-6: pageText is empty when copying is not allowed, so nothing is copied then.
      const words: string[] = [];
      for (const run of s.pageText(this.excerptPage)) {
        const inside = run.rects.some((r: DocRect) => r.x + r.width / 2 >= rect.x && r.x + r.width / 2 <= rect.x + rect.width &&
          r.y + r.height / 2 >= rect.y && r.y + r.height / 2 <= rect.y + rect.height);
        if (inside) {
          words.push(run.text);
        }
      }
      this.copyText(words.join(' '));
    }
    this.dismissPopup(true);
  }

  /** "Send to collection note": the excerpt goes to "Excerpts - <name>.md" next to the PDF. */
  private saveExcerpt(): void {
    const s = this.session;
    const rect = this.excerptRect;
    const page = this.excerptPage;
    this.dismissPopup(true);
    if (s === undefined || rect === undefined || page < 0) {
      return;
    }
    const api = LibraryApi.of(getContext(this));
    const title = excerptNoteTitle(this.docPath);
    const parent = parentOf(this.docPath);
    let notePath = joinPath(parent, `${title}.md`);
    try {
      if (api.find(notePath) === undefined) {
        notePath = api.createNote(parent, title).path;
      }
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
      return;
    }
    s.excerptPng(page, rect, excerptScale(rect)).then((png: ArrayBuffer) => {
      const written = s.excerpt(page, rect, png, notePath);
      bumpLibrary();
      this.toastWithAction($r('app.string.doc_excerpt_added'), written);
    }).catch((e: Error) => {
      hilog.error(0x0000, 'Inkstead', 'excerpt failed: %{public}s', e.message);
      this.toast($r('app.string.toast_failed'));
    });
  }

  // Margin (DOC-05) and export (DOC-06)

  private openMargin(): void {
    const s = this.session;
    if (s !== undefined && s.sizes.length > 0) {
      const current = this.page < s.margins.length ? s.margins[this.page] : 0;
      const width = s.sizes[this.page].width;
      this.marginFraction = current > 0 ? Math.max(0.1, Math.min(1, current / width)) : MARGIN_DEFAULT_FRACTION;
    }
    this.marginSheet = true;
  }

  private applyMargin(remove: boolean): void {
    const s = this.session;
    this.marginSheet = false;
    if (s === undefined) {
      return;
    }
    const pages: number[] = [];
    if (this.marginAll) {
      for (let i = 0; i < s.pageCount; i++) {
        pages.push(i);
      }
    } else {
      pages.push(this.page);
    }
    // Every page gets a width relative to its own size; ink in a removed margin stays in the file.
    for (const p of pages) {
      s.setMargin([p], remove ? 0 : marginFor(s.sizes[p].width, this.marginFraction));
    }
    if (remove) {
      this.toast($r('app.string.doc_margin_removed'));
    }
    this.view.relayout();
    this.version++;
  }

  private runExport(): void {
    const s = this.session;
    if (s === undefined || this.exporting) {
      return;
    }
    this.exporting = true;
    exportDocument(getContext(this), s, this.exportFlatten).then((dest: string) => {
      this.exporting = false;
      this.exportSheet = false;
      bumpLibrary();
      this.toast($r('app.string.doc_exported', dest.substring(dest.lastIndexOf('/') + 1)));
    }).catch((e: Error) => {
      this.exporting = false;
      hilog.error(0x0000, 'Inkstead', 'export failed: %{public}s', e.message);
      promptAction.showDialog(inkDialog({
        title: $r('app.string.doc_export_failed'),
        message: e.message,
        buttons: [{ text: $r('app.string.done'), color: this.c().accent }]
      })).catch(() => {
      });
    });
  }

  // Search

  private runSearch(): void {
    const s = this.session;
    this.cancelSearch();
    this.hits = [];
    this.activeHit = -1;
    this.view.hits = [];
    if (s === undefined || this.query.trim().length === 0) {
      this.version++;
      return;
    }
    this.searching = true;
    const found: DocHit[] = [];
    this.cancelSearch = s.search(this.query.trim(), SEARCH_LIMIT, (batch: DocHit[], done: boolean) => {
      batch.forEach((h: DocHit) => found.push(h));
      this.hits = found.slice();
      this.view.hits = this.hits;
      this.searching = !done;
      if (this.activeHit < 0 && found.length > 0) {
        this.showHit(0);
      }
      this.version++;
    });
  }

  private showHit(i: number): void {
    const hit = this.hits[i];
    if (hit === undefined || hit.page === undefined || hit.page === null) {
      return;
    }
    this.activeHit = i;
    this.view.activeHit = i;
    const y = hit.rects.length > 0 ? Math.max(0, hit.rects[0].y - 60) : 0;
    this.view.goToPage(Number(hit.page), y);
    this.version++;
  }

  private closeSearch(): void {
    this.cancelSearch();
    this.searchOpen = false;
    this.hits = [];
    this.view.hits = [];
    this.view.activeHit = -1;
    this.version++;
  }

  // Helpers

  private barActive(id: string): boolean {
    if (id === 'docSidebar') {
      return this.sidebarOpen && this.usesPanel();
    }
    return id === 'docSearch' && this.searchOpen;
  }

  private barEnabled(id: string): boolean {
    if (id === 'docUndo') {
      return this.canUndo;
    }
    if (id === 'docRedo') {
      return this.canRedo;
    }
    return id === 'docBack' || this.loaded;
  }

  private usesPanel(): boolean {
    return this.breakpoint !== Breakpoints.SM;
  }

  private close(): void {
    this.session?.saveNow();
    this.onClose();
  }

  private toast(message: ResourceStr): void {
    try {
      // Waits while the pen writes (design/motion.md, rule 4).
      InkPen.toast(message);
    } catch (e) {
      // Toasts are best effort.
    }
  }

  /** A short dialog with "Open note" after an excerpt. */
  private toastWithAction(message: ResourceStr, notePath: string): void {
    promptAction.showDialog(inkDialog({
      message: message,
      buttons: [
        { text: $r('app.string.doc_open_note'), color: this.c().accent },
        { text: $r('app.string.done'), color: this.c().onSurface }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 0) {
        this.session?.saveNow();
        this.onOpenNote(notePath);
      }
    }).catch(() => {
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
