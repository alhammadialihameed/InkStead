// SPDX-License-Identifier: GPL-3.0-or-later

import { clearOfCrease, FoldState } from '../common/Folds';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  DocBookmark, DocHit, DocRect, FormField, Highlight, NoteVersion, OutlineEntry, OwnOutlineEntry, PenPreset, ReadingPage
} from 'libinkstead_ohos.so';
import { HistoryPanel } from '../history/HistoryPanel';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { DeviceSettings, FingerDrawing } from '../common/DeviceSettings';
import { snippetRuns, SnippetRun } from '../common/TextUtil';
import { InkIcon } from '../components/InkIcon';
import { NamePrompt } from '../components/Overlays';
import { appLibrary, errorText } from '../core/CoreBridge';
import { aiOf, cardsFromNoteShows } from '../ai/AiDevice';
import { ListenPanel } from '../listen/ListenPanel';
import { CardsFromNoteSheet } from '../study/CardsFromNoteSheet';
import { deckFilesOf, deckForFolder, folderOfPath } from '../study/CardDecks';
import { LibraryApi } from '../core/LibraryApi';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { SyncCenter } from '../core/SyncCenter';
import { DocIcons } from '../design/DocIcons';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { MIN_TOUCH, touchArea } from '../common/A11yRules';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion, InkPen } from '../design/Motion';
import { DEFAULT_PEN_COLORS, DEFAULT_PEN_WIDTHS, ERASER_RADII, isPenTool, PEN_TOOLS, penIndex } from '../editor/PenState';
import { EraserPanel, PenBox, ToolTray } from '../editor/ToolTray';
import { exportDocument, shareCopy } from './DocExport';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { fileUri } from '@kit.CoreFileKit';
import { common, Want } from '@kit.AbilityKit';
import {
  arkColor,
  commentChanged,
  commentConflict,
  excerptNoteTitle,
  excerptScale,
  fromCorePage,
  HIGHLIGHT_COLORS,
  joinPath,
  marginFor,
  MARGIN_DEFAULT_FRACTION,
  parentOf,
  parsePageInput,
  PendingComments,
  pdfStartPage,
  sortHighlights,
  withNote
} from './DocModel';
import { DocSidebar } from './DocSidebar';
import { PdfCanvas, pdfFieldId } from './PdfCanvas';
import {
  insertedAfter, insertedLabel, isLineMark, MARK_HIGHLIGHT, MARK_STRIKETHROUGH, MARK_UNDERLINE, markKindOf, SWITCHABLE_KINDS
} from './MarkKinds';
import { InsertedInk } from './InsertedInk';
import { PdfSession, selectionRects } from './PdfSession';
import { TextSelection } from './PdfText';
import { PdfViewController } from './PdfViewController';
import { ScanReaderBar } from '../scan/ScanReaderBar';
import { canRecognize } from '../scan/ScanOcr';
import { inkDialog, inkSheet } from '../design/SheetStyle';
import { panelAtEnd, WritingHand } from '../common/Onboarding';
import { cardImageUri } from '../study/CardSide';
import { i18n } from '@kit.LocalizationKit';
import {
  ExcerptEntry,
  excerptIsFrom,
  excerptSources,
  FLASHCARD_FOLDER,
  flashcardAddition,
  flashcardDeckName,
  flashcardDeckPath,
  flashcardSource,
  marginPullAdds,
  marginPullFraction,
  marginPullOutcome,
  marginPullPercent,
  parseExcerptCollection
} from './ReaderFlow4b';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { aiTextMenu } from '../ai/AiTextMenu';
import { DocumentPrefs } from './DocumentPrefs';
import {
  InkButton,
  InkButtonVariant,
  InkSearchField,
  InkSelection,
  InkSettingsRow,
  InkSettingsRowKind,
  InkSlider,
  InkSwitch,
  InkTextField,
  InkTextFieldKind,
  InkToolbarButton,
  inkPanelShadow
} from 'inkdesign';
import { COLOR_BLIND_KEY, highlightShape } from './HighlightShapes';

const SIDEBAR_WIDTH = 300;
const SEARCH_LIMIT = 500;

/** What the floating menu over the page is for. */
enum Popup {
  None,
  Selection,
  Excerpt,
  Highlight,
  LookUp
}

/** Flow 4 P5: the web search Look up opens, after asking (HarmonyOS has no system web search action). */
const WEB_SEARCH = 'https://www.bing.com/search?q=';

/**
 * The PDF reader (flow 4): title bar with page number, sidebar, search, the continuous page view
 * with ink, highlights and form fields, the pen tray with the text and excerpt tools, and the
 * margin and export sheets.
 */
@Component
export struct PdfReader {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  /**
   * HDS component-level breakpoint from the workspace: the pane's own (each side of a split view, sm in the floating
   * window). '' outside a split, where the window's holds. Read both through bp().
   */
  @Prop paneBreakpoint: string = '';
  @StorageProp('inkstead.folds') foldsJson: string = '';
  /** The tool row's width on a flat screen, to place it beside a crease. */
  @State toolRowW: number = 0;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp('inkstead.backgroundAt') @Watch('onBackground') backgroundAt: number = 0;
  @StorageProp('inkstead.writingHand') hand: WritingHand = DeviceSettings.writingHand();
  @Prop docPath: string = '';
  /** Page to open at (0-based), -1 for the first page or the handoff position. */
  @Prop initialPage: number = -1;
  onClose: () => void = () => {
  };
  onOpenNote: (path: string) => void = () => {
  };
  /** Study now from Make cards from this note: the library's Study place; unset where there is no Study to go to. */
  onOpenStudy?: () => void = undefined;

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
  /** Flow 4 P8: a field changed (the count follows); the field Previous / Next is on (-1 before the first). */
  @State formTick: number = 0;
  @State fieldAt: number = -1;
  /** Flow 4 P5: the words Look up is about, and whether the web is offered (not for protected PDFs). */
  @State lookUpText: string = '';
  @State webLookUp: boolean = false;
  @State showFields: boolean = true;

  // Tools
  // Flow 4 P1 (Ali, 26 Nov 2026): the PDF opens for reading; Annotate brings out the tray. A stylus writes in every
  // mode with the last pen; a finger selects text while reading.
  @State tool: string = 'text';
  /** The last pen picked, for the stylus while reading. */
  @State lastPen: string = PEN_TOOLS[0];
  @State penColors: string[] = DEFAULT_PEN_COLORS.slice();
  @State penWidths: number[] = DEFAULT_PEN_WIDTHS.slice();
  @State eraserPartial: boolean = false;
  @State eraserRadius: number = ERASER_RADII[1];
  @State presets: PenPreset[] = [];
  @State penBoxOpen: boolean = false;
  @State eraserOpen: boolean = false;

  // Panels
  @State sidebarOpen: boolean = false;
  @StorageProp(COLOR_BLIND_KEY) colorBlind: boolean = false;
  /** Settings › PDF and ePub on this device. */
  private docPrefs: DocumentPrefs = new DocumentPrefs();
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
  /** CMT-8: the newer stored note when the typed text was based on an older one; undefined without a conflict. */
  @State commentConflictNote: string | undefined = undefined;
  @State showOtherComment: boolean = false;
  @State editColor: string = HIGHLIGHT_COLORS[0];
  @State goToOpen: boolean = false;
  @State marginSheet: boolean = false;
  @State marginFraction: number = MARGIN_DEFAULT_FRACTION;
  @State marginAll: boolean = false;
  @State exportSheet: boolean = false;
  @State historySheet: boolean = false;
  /** AUD-26 (Apple #873): Listen to the PDF's recognized text, in a sheet over the reader (no side slot here). */
  @State listenSheet: boolean = false;
  @State listenCount: number = 0;
  /** LRN-16 (Apple #873): Make cards from this note, in a sheet over the reader. */
  @State cardsNoteSheet: boolean = false;
  private cardsNoteDecks: string[] = [];
  private cardsNoteNames: Map<string, string> = new Map<string, string>();
  private cardsNoteDeck: string = '';
  @State exportFlatten: boolean = true;
  @State exporting: boolean = false;
  @State bookmarks: DocBookmark[] = [];
  /** Flow 4, Nav A1: "Your outline". */
  @State ownOutline: OwnOutlineEntry[] = [];
  /** Flow 4, Main and Nav A2: PDF and inserted pages in reading order, and the inserted page on screen. */
  @State readingOrder: ReadingPage[] = [];
  @State insertedShown: string = '';
  @State insertedDelete: boolean = false;
  /** Margin A2: bumped when the view moved, so the grip follows the page edge. */
  @State edgeTick: number = 0;
  @State pulling: boolean = false;
  @State pullFraction: number = 0;
  private pullStart: number = 0;
  private edgeTimer: number = -1;
  /** Search scope (Nav A3): 0 whole book, 1 this chapter, 2 my notes. */
  @State searchScope: number = 0;
  // Margin A3 and A4: how the excerpt pen catches, and the collection of excerpts.
  @State excerptLoop: boolean = true;
  @State collectionSheet: boolean = false;
  @State collection: ExcerptEntry[] = [];
  @State collectionGrid: boolean = true;
  // Mark A1: a flashcard from the selection.
  @State cardSheet: boolean = false;
  @State cardFront: string = '';
  @State cardBack: string = '';
  private cardPage: number = 0;
  // Flow 10 (DOC-13): the scan bar; More › Recognize text asks it to start.
  @State scanAsk: number = 0;
  @State scanLike: boolean = false;

  private session: PdfSession | undefined = undefined;
  private view: PdfViewController = new PdfViewController();
  private selection: TextSelection | undefined = undefined;
  private selectionPage: number = -1;
  private excerptPage: number = -1;
  private excerptRect: DocRect | undefined = undefined;
  private editing: Highlight | undefined = undefined;
  /** Mark A2: the kind of the mark being edited. */
  @State editKind: string = MARK_HIGHLIGHT;
  private cancelSearch: () => void = () => {
  };
  private remoteListener: number = -1;
  private reportedPage: number = -1;

  /** The breakpoint this editor lays itself out by: its pane's, or its window's. */
  private bp(): string {
    return Breakpoints.effective(this.paneBreakpoint, this.breakpoint);
  }

  aboutToAppear(): void {
    this.view.viewMoved = () => this.viewMoved();
    // Settings › PDF and ePub: the pages beside the PDF when it opens, where there is room for them.
    this.docPrefs = DocumentPrefs.load(getContext(this));
    this.sidebarOpen = this.docPrefs.showPages && this.usesPanel();
    try {
      const s = PdfSession.open(getContext(this), this.docPath);
      s.onError = (message: string) => this.toast(message);
      this.session = s;
      this.view.session = s;
      this.view.layout.setPages(s.sizes, s.margins);
      this.title = s.title;
      this.pageCount = s.pageCount;
      this.highlights = sortHighlights(s.highlights, false);
      this.bookmarks = s.bookmarks();
      this.outlineEntries = s.outline();
      this.reloadOwnPages();
      this.hasForm = s.hasForm();
      this.webLookUp = !this.protectedDoc();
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
    // Typed comment text goes to the document first, or is kept (CMT-7).
    this.leaveComment();
    this.clearCommentEditor();
    this.session?.close();
  }

  onBackground(): void {
    const h = this.editing;
    if (this.keepComment() === 'saved') {
      if (h !== undefined) {
        // A synced field the person hasn't seen must not become the baseline of their edit.
        const updated = withNote(h, this.noteText);
        updated.color = this.editColor;
        this.editing = updated;
      }
      this.clearCommentConflict();
    }
    this.session?.saveNow();
  }

  build() {
    Column() {
      this.titleBar()
      Divider().color(this.c().outline)
      if (this.hasForm && this.loaded) {
        this.formBar()
      }
      if (this.loaded) {
        ScanReaderBar({
          docPath: this.docPath,
          page: this.page,
          ask: this.scanAsk,
          session: this.session,
          onPageReady: (p: number) => {
            this.session?.forgetText(p);
            this.version++;
          },
          onMessage: (message: string) => {
            if (message.length > 0) {
              this.toast(message);
            }
          },
          onScanLike: (scanLike: boolean) => {
            this.scanLike = scanLike;
          }
        })
      }
      Row() {
        // Flow 11: the sidebar on the side away from the writing hand.
        if (this.usesPanel() && this.sidebarOpen && this.loaded && !this.panelAtEnd()) {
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
              readingPen: this.lastPen,
              color: this.currentColor(),
              penWidth: this.currentWidth(),
              eraserPartial: this.eraserPartial,
              eraserRadius: this.eraserRadius,
              version: this.version,
              showFields: this.showFields,
              twoFingerTap: this.docPrefs.twoFingerTap,
              pageTurn: this.docPrefs.pageTurn,
              onTogglePages: () => this.toggleSidebar(),
              onPageChanged: (p: number) => this.pageChanged(p),
              onSelection: (sel: TextSelection | undefined, p: number, x: number, y: number) =>
              this.selectionChanged(sel, p, x, y),
              onExcerpt: (p: number, rect: DocRect, x: number, y: number) => this.excerptReady(p, rect, x, y),
              onTapHighlight: (h: Highlight, x: number, y: number) => this.editHighlight(h, x, y),
              onInkChanged: () => this.inkChanged(),
              onPointerDown: () => this.closePanels(),
              onFieldValue: (field: FormField, value: string) => {
                this.session?.setFormValue(field, value);
                this.formTick++;
              }
            })
          } else {
            this.failure()
          }

          // Margin A2: the grip on the page edge, while writing or selecting text.
          if (this.loaded && this.insertedShown.length === 0 && this.popup === Popup.None &&
            (this.tool !== 'excerpt') && this.edgeVisible()) {
            this.marginHandle()
          }

          // Main, Nav A2: an inserted page shows over the PDF page it follows.
          if (this.loaded && this.insertedShown.length > 0) {
            this.insertedPage()
          }

          if (this.popup !== Popup.None) {
            this.popupMenu()
          }

          if (this.loaded && this.annotating()) {
            this.trays()
          }
          if (this.loaded && !this.annotating() && this.popup === Popup.None) {
            // Mark A1: the hint while the finger selects text.
            Row({ space: Spacing.s2 }) {
              Text($r('app.string.reader_select_hint'))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
            }
            .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
            .borderRadius(Radius.m)
            .backgroundColor(this.c().surfaceRaised)
            .border({ width: 1, color: this.c().outline })
            .margin({ bottom: Spacing.s4 })
            .hitTestBehavior(HitTestMode.Transparent)
            .id('docSelectHint')
          }

          if (this.searchOpen) {
            Column() {
              this.searchPanel()
            }
            .width('100%')
            .height('100%')
            .alignItems(this.panelAtEnd() ? HorizontalAlign.Start : HorizontalAlign.End)
            .hitTestBehavior(HitTestMode.Transparent)
          }
        }
        .layoutWeight(1)
        .height('100%')
        if (this.usesPanel() && this.sidebarOpen && this.loaded && this.panelAtEnd()) {
          Divider().vertical(true).color(this.c().outline)
          Column() {
            this.sidebar()
          }
          .width(SIDEBAR_WIDTH)
          .height('100%')
          .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
        }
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
    .bindSheet($$this.collectionSheet, this.collectionSheetContent(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.collectionSheet = false;
      }
    }))
    .bindSheet($$this.cardSheet, this.cardSheetContent(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.cardSheet = false;
      }
    }))
    .bindSheet($$this.listenSheet, this.listenContent(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.listenSheet = false;
      }
    }))
    .bindSheet($$this.cardsNoteSheet, this.cardsNoteContent(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.cardsNoteSheet = false;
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
    // Read A1: Library, where the reader is over the title, the page field, undo and redo,
    // Annotate, Search, Bookmark, Extra margin, Share and More.
    Row({ space: Spacing.s1 }) {
      this.barButton(IconPaths.back, $r('app.string.reader_library'), 'docBack', () => this.close())
      this.barButton(DocIcons.contents, $r('app.string.doc_sidebar'), 'docSidebar', () => this.toggleSidebar())
      Column() {
        if (this.pageCount > 0) {
          Text(this.contextLine())
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => {
              this.goToOpen = true;
            })
            .accessibilityText($r('app.string.doc_go_to_page'))
            .id('docPageNumber')
        }
        Text(this.title)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontFamily('Inkstead Text')
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ start: LengthMetrics.vp(Spacing.s2) })

      if (this.usesPanel() && this.pageCount > 0) {
        Row() {
          Text(`${this.page + 1}`)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
          Text(` / ${this.pageCount}`)
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
        }
        .height(Size.hitTarget)
        .padding({ left: Spacing.s3, right: Spacing.s3 })
        .borderRadius(Radius.m)
        .backgroundColor(this.c().surfaceSunken)
        // "112 / 486" keeps its order in right-to-left layouts.
        .direction(Direction.Ltr)
        .accessibilityGroup(true)
        .accessibilityText($r('app.string.reader_page_field_label', this.page + 1, this.pageCount))
        .onClick(() => {
          this.goToOpen = true;
        })
        .id('docPageField')
        this.barRule()
      }
      // Flow 4 P2 (Ali, 26 Nov 2026): Undo and Redo only while Annotate is on; on a phone they are More's first rows.
      if (this.annotating() && this.usesPanel()) {
        this.barButton(IconPaths.undo, $r('app.string.undo'), 'docUndo', () => this.undo())
        this.barButton(IconPaths.redo, $r('app.string.redo'), 'docRedo', () => this.redo())
      }
      if (this.usesPanel()) {
        this.barRule()
        this.barButton(IconPaths.pencil, $r('app.string.reader_annotate'), 'docAnnotate', () => this.toggleAnnotate())
      }
      this.barButton(IconPaths.search, $r('app.string.search'), 'docSearch', () => {
        this.searchOpen = !this.searchOpen;
      })
      if (this.usesPanel()) {
        this.barButton(IconPaths.bookmark, this.pageBookmarked() ? $r('app.string.reader_remove_bookmark') :
          $r('app.string.reader_bookmark'), 'docBookmark', () => this.toggleBookmark())
        this.barButton(DocIcons.margin, $r('app.string.doc_extra_margin'), 'docMargin', () => this.openMargin())
        // Flow 4 P3: Share hands a flattened copy to the share sheet in one tap.
        this.barButton(DocIcons.share, $r('app.string.reader_share'), 'docShare', () => this.shareFlattened())
      }
      InkToolbarButton({
        icon: IconPaths.more,
        label: $r('app.string.more'),
        available: this.loaded,
        controlId: 'docMore',
        hasMenu: true,
        menu: (): void => this.moreMenu()
      })
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .backgroundColor(this.c().surface)
  }

  @Builder
  barRule() {
    Divider()
      .vertical(true)
      .height(24)
      .color(this.c().outline)
      .margin({ left: Spacing.s1, right: Spacing.s1 })
  }

  @Builder
  barButton(icon: string, label: Resource, id: string, action: () => void) {
    // Annotate, the sidebar and search are on while they show; the rest are actions.
    InkToolbarButton({
      icon: icon,
      label: label,
      directional: id === 'docBack' || id === 'docUndo' || id === 'docRedo',
      on: this.barActive(id) ? true : undefined,
      available: this.barEnabled(id),
      controlId: id,
      onTap: action
    })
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

  /** AUD-26: the PDF read aloud with the device's voices; Save as recording keeps it next to the PDF. */
  @Builder
  listenContent() {
    if (this.listenSheet) {
      ListenPanel({
        path: this.docPath,
        title: this.title,
        notebookId: '',
        openCount: this.listenCount,
        onClose: () => {
          this.listenSheet = false;
        },
        onSaved: () => bumpLibrary()
      })
    }
  }

  /** LRN-16: drafts of cards from this PDF; Study now goes to Study (Apple #873, provisional). */
  @Builder
  cardsNoteContent() {
    if (this.cardsNoteSheet) {
      Column() {
        CardsFromNoteSheet({
          phone: Breakpoints.isPhone(this.bp()),
          decks: this.cardsNoteDecks,
          deckNames: this.cardsNoteNames,
          firstDeck: this.cardsNoteDeck,
          fixedNote: this.docPath,
          onStudy: (deckFile: string, deckName: string) => {
            this.cardsNoteSheet = false;
            const study = this.onOpenStudy;
            if (study !== undefined) {
              study();
            }
          },
          onClose: () => {
            this.cardsNoteSheet = false;
          }
        })
      }
      .id('docCardsFromNote')
    }
  }

  /** Listen reads aloud with the device's voices; it is not an AI feature, but the core's script needs its assistant. */
  private listenShows(): boolean {
    const ai = aiOf(appLibrary(getContext(this)));
    return ai !== undefined && typeof ai.listenScript === 'function';
  }

  private openListen(): void {
    this.session?.saveNow();
    this.listenCount++;
    this.listenSheet = true;
  }

  /** Make cards from this note: the decks as Study lists them, the one named like the PDF's folder first. */
  private openCardsFromNote(): void {
    this.session?.saveNow();
    const names = new Map<string, string>();
    this.cardsNoteDecks = deckFilesOf(getContext(this), names);
    this.cardsNoteNames = names;
    this.cardsNoteDeck = deckForFolder(folderOfPath(this.docPath), this.cardsNoteDecks, names);
    this.cardsNoteSheet = true;
  }

  @Builder
  moreMenu() {
    Menu() {
      if (!this.usesPanel() && this.annotating()) {
        MenuItemGroup() {
          MenuItem({ content: $r('app.string.undo') })
            .enabled(this.canUndo)
            .onClick(() => this.undo())
            .id('docUndo')
          MenuItem({ content: $r('app.string.redo') })
            .enabled(this.canRedo)
            .onClick(() => this.redo())
            .id('docRedo')
        }
      }
      if (!this.usesPanel()) {
        MenuItem({ content: $r('app.string.reader_annotate') })
          .selected(this.annotating())
          .selectIcon(true)
          .onClick(() => this.toggleAnnotate())
        MenuItem({ content: this.pageBookmarked() ? $r('app.string.reader_remove_bookmark') :
          $r('app.string.reader_bookmark') })
          .onClick(() => this.toggleBookmark())
      }
      MenuItem({ content: $r('app.string.history_menu') })
        .onClick(() => {
          this.session?.saveNow();
          this.historySheet = true;
        })
        .id('versionHistory')
      // AUD-26 and LRN-16 (Apple #873; Android plans the same sheet): sheets over the reader.
      if (this.listenShows()) {
        MenuItem({ content: $r('app.string.listen_title') })
          .onClick(() => this.openListen())
          .id('docListen')
      }
      if (this.onOpenStudy !== undefined && cardsFromNoteShows(aiOf(appLibrary(getContext(this))))) {
        MenuItem({ content: $r('app.string.study_cards_from_this_note') })
          .onClick(() => this.openCardsFromNote())
          .id('docCardsFromNoteMore')
      }
      MenuItem({ content: $r('app.string.doc_extra_margin') })
        .onClick(() => this.openMargin())
      MenuItem({ content: $r('app.string.reader_collection') })
        .onClick(() => this.openCollection())
        .id('docCollection')
      MenuItem({ content: $r('app.string.reader_share') })
        .onClick(() => this.shareFlattened())
        .id('docShareMore')
      // Flow 4 P3: the export sheet's own entry (flattened or with annotation layers, into the library).
      MenuItem({ content: $r('app.string.reader_export_pdf') })
        .onClick(() => {
          this.exportSheet = true;
        })
        .id('docExportPdf')
      MenuItem({ content: $r('app.string.doc_go_to_page') })
        .onClick(() => {
          this.goToOpen = true;
        })
      if (this.scanLike && canRecognize()) {
        MenuItem({ content: $r('app.string.sc_recognize') })
          .onClick(() => {
            this.scanAsk++;
          })
          .id('docRecognizeText')
      }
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
      Column({ space: 2 }) {
        Text($r('app.string.doc_has_form'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onAccentContainer)
        // Flow 4 P8 (Ali, 26 Nov 2026): Fill in field by field, with the count.
        Text($r('app.string.doc_fields_filled', this.filledCount(this.formTick), this.fillable().length))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onAccentContainer)
          .id('docFieldsFilled')
      }
      .alignItems(HorizontalAlign.Start)
      InkToolbarButton({
        icon: IconPaths.chevronUp,
        label: $r('app.string.doc_field_previous'),
        available: this.fillable().length > 0,
        controlId: 'docFieldPrevious',
        onTap: () => this.goField(-1)
      })
      InkToolbarButton({
        icon: IconPaths.chevronDown,
        label: $r('app.string.doc_field_next'),
        available: this.fillable().length > 0,
        controlId: 'docFieldNext',
        onTap: () => this.goField(1)
      })
      Blank()
        .layoutWeight(1)
      Text($r('app.string.doc_highlight_fields'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onAccentContainer)
      InkSwitch({
        isOn: this.showFields,
        label: $r('app.string.doc_highlight_fields'),
        controlId: 'docFieldsToggle',
        onToggle: (on: boolean) => {
          this.showFields = on;
        }
      })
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
      bookmarks: this.bookmarks,
      own: this.ownOutline,
      ownAddLabel: $r('app.string.reader_outline_add_page'),
      ownSuggested: () => this.suggestedOutlineTitle(),
      ownPlace: (e: OwnOutlineEntry) => e.page !== null && e.page !== undefined ? `${Number(e.page) + 1}` : '',
      onAddOwn: (title: string) => {
        const s = this.session;
        if (s !== undefined && s.setOwnOutline('', title, 1, this.outlinePage())) {
          this.toast($r('app.string.reader_outline_added'));
        }
        this.reloadOwnPages();
      },
      onUpdateOwn: (e: OwnOutlineEntry, title: string, level: number) => {
        this.session?.setOwnOutline(e.id, title, level, e.page ?? -1);
        this.reloadOwnPages();
      },
      onRemoveOwn: (e: OwnOutlineEntry) => {
        if (this.session?.removeOwnOutline(e.id) === true) {
          this.toast($r('app.string.reader_outline_removed'));
        }
        this.reloadOwnPages();
      },
      onOpenOwn: (e: OwnOutlineEntry) => {
        if (e.page !== undefined && e.page !== null) {
          this.insertedShown = '';
          this.view.goToPage(Number(e.page), 0);
        }
        this.sidebarSheet = false;
      },
      readingOrder: this.readingOrder,
      insertedShown: this.insertedShown,
      onInsertAfter: (page: number) => this.insertPageAfter(page),
      onOpenInserted: (id: string) => {
        this.insertedShown = id;
        this.sidebarSheet = false;
      },
      onDeleteInserted: (id: string) => this.deleteInserted(id),
      onOpenBookmark: (b: DocBookmark) => {
        const p = fromCorePage(b.page);
        if (p >= 0) {
          this.view.goToPage(p, 0);
        }
        this.sidebarSheet = false;
      },
      onOpenEntry: (e: OutlineEntry) => {
        if (e.page !== undefined && e.page !== null) {
          this.view.goToPage(Number(e.page), 0);
        }
        this.sidebarSheet = false;
      },
      onOpenPage: (p: number) => {
        this.insertedShown = '';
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
          panelWidth: Math.max(240, Math.min(this.bp() === Breakpoints.SM ? 328 : 400, this.view.layout.viewW - 24)),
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
          // The excerpt pen sits with the pens (Read A1); selecting text is Annotate off.
          this.docTool(DocIcons.scissors, $r('app.string.doc_tool_excerpt'), 'excerpt')
        }
        .padding(Spacing.s1)
        .borderRadius(Radius.full)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline })
        ToolTray({
          tool: this.tool,
          penColors: this.penColors,
          // HDS foldables: half-folded, the phone form, as in the notebook.
          compact: this.bp() === Breakpoints.SM || this.creaseHere(),
          onPick: (t: string) => this.pickTool(t),
          onColor: (color: string) => this.setColor(color)
        })
          .layoutWeight(this.creaseHere() ? 1 : 0)
      }
      // Half-folded: the tools sit wholly in one half (narrower, the tray scrolls), not across the crease.
      .constraintSize({ maxWidth: this.creaseHere() ? clearOfCrease(this.foldsJson, this.rowW())[1] : '100%' })
      .offset({ x: this.creaseHere() ? clearOfCrease(this.foldsJson, this.rowW())[0] : 0 })
      .onAreaChange((_old: Area, area: Area) => {
        if (!this.creaseHere()) {
          this.toolRowW = area.width as number;
        }
      })
    }
    .alignItems(HorizontalAlign.Center)
    .margin({ bottom: Spacing.s6 })
  }

  /** A half-folded screen: the tool row keeps to one half. */
  private creaseHere(): boolean {
    return FoldState.parse(this.foldsJson).folds.length > 0;
  }

  /** The tool row's width as measured flat, or the tablet tray's usual width before that. */
  private rowW(): number {
    return this.toolRowW > 0 ? this.toolRowW : 560;
  }

  @Builder
  docTool(icon: string, label: Resource, id: string) {
    InkToolbarButton({
      icon: icon,
      label: label,
      on: this.tool === id,
      controlId: `docTool-${id}`,
      onTap: () => this.pickTool(id)
    })
  }

  // Popups over the page: selection menu, excerpt menu, highlight editor.

  @Builder
  popupMenu() {
    Column({ space: Spacing.s2 }) {
      if (this.popup === Popup.Selection) {
        // Mark A1: the colors and Underline and Strikethrough over a rule, then Copy, Add note
        // and Clip to note.
        Row({ space: Spacing.s2 }) {
          this.colorRow((color: string) => this.highlightSelection(color, ''))
          Divider().vertical(true).height(24).color(this.c().outline)
          this.markButton(IconPaths.underline, $r('app.string.reader_underline'), 'selUnderline', MARK_UNDERLINE)
          this.markButton(IconPaths.strikethrough, $r('app.string.reader_strikethrough'), 'selStrikethrough',
            MARK_STRIKETHROUGH)
        }
        Divider().color(this.c().outline)
        Row({ space: Spacing.s1 }) {
          this.menuButton($r('app.string.doc_copy'), 'selCopy', () => this.copySelection())
          this.menuButton($r('app.string.doc_add_note'), 'selNote', () => this.highlightWithNote())
          this.menuButton($r('app.string.doc_clip_to_note'), 'selClip', () => this.clipSelection())
          this.menuButton($r('app.string.reader_flashcard'), 'selFlashcard', () => this.openFlashcard())
          this.menuButton($r('app.string.reader_look_up'), 'selLookUp', () => this.openLookUp())
          this.menuButton($r('app.string.cancel'), 'selCancel', () => this.dismissPopup(true))
        }
      } else if (this.popup === Popup.LookUp) {
        // Flow 4 P5 (Ali, 26 Nov 2026): Look up as a card: this book, my notes, and the web after asking.
        Text(`“${this.lookUpText}”`)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 320 })
        Column() {
          this.menuButton($r('app.string.reader_search_book'), 'lookUpBook', () => this.lookUpInBook())
          this.menuButton($r('app.string.reader_search_notes'), 'lookUpNotes', () => this.lookUpInNotes())
          if (this.webLookUp) {
            this.menuButton($r('app.string.reader_search_web'), 'lookUpWeb', () => this.lookUpOnWeb())
          }
          this.menuButton($r('app.string.cancel'), 'lookUpCancel', () => this.dismissPopup(true))
        }
        .alignItems(HorizontalAlign.Start)
      } else if (this.popup === Popup.Excerpt) {
        // Margin A3: Copy and Add to collection, and the link the excerpt keeps.
        Row({ space: Spacing.s1 }) {
          this.menuButton($r('app.string.doc_copy'), 'exCopy', () => this.copyExcerptText())
          this.menuButton($r('app.string.doc_add_to_collection'), 'exCollect', () => this.saveExcerpt())
          this.menuButton($r('app.string.cancel'), 'exCancel', () => this.dismissPopup(true))
        }
        Divider().color(this.c().outline)
        Row({ space: Spacing.s2 }) {
          Text($r('app.string.reader_excerpt_link', `${this.title}, p. ${this.excerptPage + 1}`))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
          // Margin A3: whether the pen draws a loop or drags a rectangle.
          Row({ space: 2 }) {
            this.shapeChoice($r('app.string.reader_excerpt_loop'), true)
            this.shapeChoice($r('app.string.reader_excerpt_rectangle'), false)
          }
          .padding(3)
          .borderRadius(Radius.m)
          .backgroundColor(this.c().surfaceSunken)
        }
        .width(360)
      } else if (this.popup === Popup.Highlight) {
        // Mark A2: Highlight, Underline and Strikethrough; a line has no marker colors.
        Row({ space: 2 }) {
          ForEach(SWITCHABLE_KINDS, (kind: string) => {
            Text(kind === MARK_UNDERLINE ? $r('app.string.reader_underline') : kind === MARK_STRIKETHROUGH ?
              $r('app.string.reader_strikethrough') : $r('app.string.reader_mark_highlight'))
              .fontSize(TypeSize.footnote)
              .fontWeight(this.editKind === kind ? FontWeights.headline : FontWeights.footnote)
              .fontColor(this.editKind === kind ? this.c().accent : this.c().onSurface)
              .backgroundColor(this.editKind === kind ? this.c().surfaceRaised : Color.Transparent)
              .border(InkSelection.edge(this.c(), this.editKind === kind))
              .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
              .borderRadius(Radius.s)
              .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
              .accessibilitySelected(this.editKind === kind)
              .onClick(() => this.switchKind(kind))
              .id(`markKind-${kind}`)
          }, (kind: string) => kind)
        }
        .padding(3)
        .borderRadius(Radius.m)
        .backgroundColor(this.c().surfaceSunken)
        if (!isLineMark(this.editKind)) {
          this.colorRow((color: string) => {
            this.editColor = color;
          })
        }
        InkTextField({
          value: this.noteText,
          placeholder: $r('app.string.doc_note_placeholder'),
          kind: InkTextFieldKind.MULTI_LINE,
          controlId: 'docNoteInput',
          editMenu: aiTextMenu(),
          onValue: (value: string) => {
            this.noteText = value;
          }
        })
          .width(280)
        if (this.commentConflictNote !== undefined) {
          this.conflictChoices()
        }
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
    .shadow(inkPanelShadow(false, 12))
    .position({ x: Math.max(Spacing.s2, this.popupX - 150), y: Math.max(Spacing.s2, this.popupY - 120) })
    .direction(this.layoutRtl ? Direction.Rtl : Direction.Ltr)
  }

  @Builder
  shapeChoice(label: Resource, loop: boolean) {
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET,
      controlId: loop ? 'exLoop' : 'exRectangle',
      onTap: () => {
        this.excerptLoop = loop;
        this.view.excerptLoop = loop;
        this.view.redraw();
      }
    })
      .accessibilitySelected(this.excerptLoop === loop)
  }

  // Margin A4: the excerpts "Add to collection" keeps, each with its page.

  @Builder
  collectionSheetContent() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.reader_collection'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
      Text(excerptNoteTitle(this.docPath))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.headline)
        .fontFamily('Inkstead Text')
        .fontColor(this.c().onSurface)
        .accessibilityLevel('yes')
      Row({ space: Spacing.s2 }) {
        Text($r('app.plural.reader_excerpts', this.collection.length, this.collection.length))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
          .padding({ left: Spacing.s2, right: Spacing.s2, top: 4, bottom: 4 })
          .borderRadius(Radius.s)
          .backgroundColor(this.c().surfaceSunken)
        Text($r('app.plural.reader_sources', excerptSources(this.collection), excerptSources(this.collection)))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
          .padding({ left: Spacing.s2, right: Spacing.s2, top: 4, bottom: 4 })
          .borderRadius(Radius.s)
          .backgroundColor(this.c().surfaceSunken)
        Blank()
        Row({ space: 2 }) {
          this.viewChoice($r('app.string.reader_grid'), true)
          this.viewChoice($r('app.string.reader_list'), false)
        }
        .padding(3)
        .borderRadius(Radius.m)
        .backgroundColor(this.c().surfaceSunken)
      }
      .width('100%')
      if (this.collection.length === 0) {
        Text($r('app.string.reader_collection_empty'))
          .fontSize(TypeSize.body)
          .fontFamily('Inkstead Text')
          .fontColor(this.c().onSurface)
      } else {
        Grid() {
          ForEach(this.collection, (e: ExcerptEntry, i: number) => {
            GridItem() {
              this.excerptCard(e)
            }
          }, (e: ExcerptEntry, i: number) => `${i}-${e.image}-${e.page}`)
        }
        .columnsTemplate(this.collectionGrid ? '1fr 1fr' : '1fr')
        .columnsGap(Spacing.s3)
        .rowsGap(Spacing.s3)
        .layoutWeight(1)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .width('100%')
    .height('100%')
  }

  @Builder
  viewChoice(label: Resource, grid: boolean) {
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET,
      onTap: () => {
        this.collectionGrid = grid;
      }
    })
      .accessibilitySelected(this.collectionGrid === grid)
  }

  @Builder
  excerptCard(e: ExcerptEntry) {
    Column() {
      Stack() {
        if (e.image.length > 0) {
          Image(cardImageUri(e.image, ''))
            .objectFit(ImageFit.Contain)
            .width('100%')
            .height('100%')
        } else if (e.quote.length > 0) {
          Text(`“${e.quote}”`)
            .fontSize(TypeSize.body)
            .fontStyle(FontStyle.Italic)
            .fontFamily('Inkstead Text')
            .fontColor('#1D1D1D') // ink-content: an excerpt's paper and text and the search hit yellow on the PDF page
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding(Spacing.s3)
        }
      }
      .width('100%')
      .height(this.collectionGrid ? 120 : 76)
      .backgroundColor('#FFFFFF') // ink-content: an excerpt's paper and text and the search hit yellow on the PDF page
      Divider().color(this.c().outline)
      Column({ space: 4 }) {
        if (e.quote.length > 0 && e.image.length > 0) {
          Text(e.quote)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Text(e.label)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(Spacing.s3)
    }
    .borderRadius(Radius.l)
    .border({ width: 1, color: this.c().outline })
    .backgroundColor(this.c().surfaceRaised)
    .clip(true)
    .accessibilityGroup(true)
    .accessibilityText($r('app.string.reader_source_go', e.label))
    .enabled(excerptIsFrom(e, this.docPath))
    .onClick(() => {
      this.collectionSheet = false;
      this.view.goToPage(Math.max(0, e.page - 1), 0);
    })
  }

  // Mark A1: "Make a flashcard" from the selection, written as the iPad and Android write it.

  @Builder
  cardSheetContent() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.reader_make_flashcard'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
      InkTextField({
        label: $r('app.string.reader_card_front'),
        value: this.cardFront,
        placeholder: $r('app.string.reader_card_question'),
        kind: InkTextFieldKind.MULTI_LINE,
        controlId: 'cardFront',
        editMenu: aiTextMenu(),
        onValue: (value: string) => {
          this.cardFront = value;
        }
      })
      InkTextField({
        label: $r('app.string.reader_card_back'),
        value: this.cardBack,
        placeholder: $r('app.string.reader_card_answer'),
        kind: InkTextFieldKind.MULTI_LINE,
        controlId: 'cardBack',
        editMenu: aiTextMenu(),
        onValue: (value: string) => {
          this.cardBack = value;
        }
      })
      Text($r('app.string.reader_card_linked', `${this.title}, p. ${this.cardPage + 1}`))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s2 }) {
        Blank()
        InkButton({
          label: $r('app.string.cancel'),
          variant: InkButtonVariant.QUIET,
          onTap: () => {
            this.cardSheet = false;
          }
        })
        InkButton({
          label: $r('app.string.reader_add_card'),
          variant: InkButtonVariant.PRIMARY,
          available: this.cardFront.trim().length > 0 && this.cardBack.trim().length > 0,
          controlId: 'cardAdd',
          onTap: () => this.addFlashcard()
        })
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .width('100%')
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
          // Colors for color blindness: a shape on the swatch too.
          .overlay(highlightShape(i, this.colorBlind))
          .onClick(() => pick(color))
          .accessibilityText($r('app.string.doc_highlight_color', i + 1))
          .id(`highlight-${i}`)
      }, (color: string) => color)
    }
  }

  /** Underline or Strikethrough beside the colors (Mark A1). */
  @Builder
  markButton(icon: string, label: Resource, id: string, kind: string) {
    InkToolbarButton({
      icon: icon,
      label: label,
      controlId: id,
      onTap: () => this.markSelection(kind)
    })
  }

  /** Mark A2: turns the mark being edited into a highlight, an underline or a strikethrough. */
  private switchKind(kind: string): void {
    const s = this.session;
    const h = this.editing;
    if (s === undefined || h === undefined || kind === this.editKind) {
      return;
    }
    s.setMarkKind(h, kind);
    this.editKind = kind;
    const fresh = s.highlights.find((x: Highlight) => x.id === h.id);
    if (fresh !== undefined) {
      this.editing = withNote(fresh, h.note);
      this.editColor = fresh.color;
    }
    this.refreshAnnotations();
  }

  /** Underlines or strikes through the selection. */
  private markSelection(kind: string): void {
    const s = this.session;
    const sel = this.selection;
    if (s === undefined || sel === undefined || this.selectionPage < 0) {
      return;
    }
    s.addMark(kind, this.selectionPage, selectionRects(sel), sel.quote);
    this.dismissPopup(true);
    this.refreshAnnotations();
  }

  /** CMT-8: the comment changed somewhere else since this text was typed. Only "Replace it with mine" writes. */
  @Builder
  conflictChoices() {
    Column({ space: Spacing.s1 }) {
      Text($r('app.string.comment_changed_title'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurface)
      if (this.showOtherComment) {
        Text(this.commentConflictNote ?? '')
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .id('cmtOtherText')
      }
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s1), cross: LengthMetrics.vp(Spacing.s1) } }) {
        this.menuButton($r('app.string.comment_show_other'), 'cmtShowOther', () => {
          this.showOtherComment = !this.showOtherComment;
        })
        this.menuButton($r('app.string.comment_replace'), 'cmtReplace', () => this.replaceComment())
        this.menuButton($r('app.string.comment_copy_mine'), 'cmtCopyMine', () => this.copyText(this.noteText))
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width(280)
  }

  @Builder
  menuButton(label: Resource, id: string, action: () => void) {
    // The menu over a highlight: quiet actions, Delete in quiet danger.
    InkButton({
      label: label,
      variant: id === 'hlDelete' ? InkButtonVariant.QUIET_DANGER : InkButtonVariant.QUIET,
      controlId: id,
      onTap: action
    })
  }

  // Search (DOC-04 step 5)

  @Builder
  searchPanel() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        InkSearchField({
          value: this.query,
          placeholder: $r('app.string.doc_search_placeholder'),
          focusFirst: true,
          controlId: 'docSearchInput',
          editMenu: aiTextMenu(),
          onQuery: (value: string) => {
            this.query = value;
          },
          onSearch: () => this.runSearch()
        })
          .layoutWeight(1)
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.doc_close'),
          onTap: () => this.closeSearch()
        })
      }
      // Nav A3: Whole book, This chapter and My notes, with the count.
      Row({ space: Spacing.s2 }) {
        this.scopeChip($r('app.string.reader_scope_book'), 0)
        this.scopeChip($r('app.string.reader_scope_chapter'), 1)
        this.scopeChip($r('app.string.reader_scope_notes'), 2)
        Blank()
        if (this.searching || this.query.length > 0) {
          Text(this.searching ? $r('app.string.doc_searching') : $r('app.plural.doc_matches', this.resultCount(),
            this.resultCount()))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .width('100%')
      List() {
        if (this.searchScope === 2) {
          ForEach(this.noteMatches(), (h: Highlight) => {
            ListItem() {
              Row({ space: Spacing.s3 }) {
                Text(`${Number(h.page) + 1}`)
                  .fontSize(TypeSize.footnote)
                  .fontWeight(FontWeights.headline)
                  .fontColor(this.c().onSurfaceMuted)
                  .width(36)
                Text(h.note.length > 0 ? h.note : h.quote)
                  .fontSize(TypeSize.subhead)
                  .fontFamily('Inkstead Text')
                  .fontColor(this.c().onSurface)
                  .maxLines(3)
                  .layoutWeight(1)
              }
              .width('100%')
              .padding(Spacing.s2)
              .onClick(() => {
                if (h.page !== undefined && h.page !== null && h.rects.length > 0) {
                  this.view.flashArea(Number(h.page), h.rects[0]);
                }
              })
            }
          }, (h: Highlight) => h.id)
        } else {
          ForEach(this.hits, (hit: DocHit, i: number) => {
            if (this.inScope(hit)) {
              ListItem() {
                Row({ space: Spacing.s3 }) {
                  Text(hit.page !== undefined && hit.page !== null ? `${Number(hit.page) + 1}` : '')
                    .fontSize(TypeSize.footnote)
                    .fontWeight(FontWeights.headline)
                    .fontColor(i === this.activeHit ? this.c().accent : this.c().onSurfaceMuted)
                    .width(36)
                  Text() {
                    ForEach(snippetRuns(hit.snippet), (run: SnippetRun) => {
                      Span(run.text)
                        .fontWeight(run.hit ? FontWeights.headline : FontWeights.footnote)
                        .fontColor(this.c().onSurface)
                        .backgroundColor(run.hit ? '#FFF0A8' : Color.Transparent) // ink-content: an excerpt's paper and text and the search hit yellow on the PDF page
                    })
                  }
                  .fontSize(TypeSize.subhead)
                  .fontFamily('Inkstead Text')
                  .maxLines(3)
                  .layoutWeight(1)
                }
                .width('100%')
                .padding(Spacing.s2)
                .borderRadius(Radius.m)
                .backgroundColor(i === this.activeHit ? this.c().accentContainer : Color.Transparent)
                .border(InkSelection.edge(this.c(), i === this.activeHit))
                .onClick(() => this.showHit(i))
              }
            }
          }, (hit: DocHit, i: number) => `${i}-${hit.page}`)
        }
      }
      .layoutWeight(1)
      .width('100%')
      if (this.searchScope !== 2 && this.hits.length > 0) {
        // "3 of 27" with previous and next.
        Row({ space: Spacing.s1 }) {
          Text(this.activeHit >= 0 ? $r('app.string.reader_result_of', this.scopedPosition() + 1, this.resultCount()) :
            $r('app.plural.doc_matches', this.resultCount(), this.resultCount()))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
            .id('docSearchPosition')
          this.barButton(IconPaths.arrowUp, $r('app.string.reader_previous_result'), 'docSearchPrevious',
            () => this.stepHit(-1))
          this.barButton(IconPaths.arrowDown, $r('app.string.reader_next_result'), 'docSearchNext',
            () => this.stepHit(1))
        }
        .width('100%')
      }
    }
    .width(this.bp() === Breakpoints.SM ? '100%' : 410)
    .height('94%')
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
      InkSlider({
        value: this.marginFraction * 100,
        min: 10,
        max: 100,
        step: 5,
        label: $r('app.string.doc_margin_width'),
        controlId: 'docMarginSlider',
        onValue: (value: number) => {
          this.marginFraction = value / 100;
        }
      })
      Row() {
        Text($r('app.string.doc_margin_all_pages'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.marginAll,
          label: $r('app.string.doc_margin_all_pages'),
          onToggle: (on: boolean) => {
            this.marginAll = on;
          }
        })
      }
      .width('100%')
      Text($r('app.string.doc_margin_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s3 }) {
        InkButton({
          label: $r('app.string.doc_remove_margin'),
          variant: InkButtonVariant.QUIET_DANGER,
          onTap: () => this.applyMargin(true)
        })
        Blank()
        InkButton({
          label: $r('app.string.doc_apply'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'docMarginApply',
          onTap: () => this.applyMargin(false)
        })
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
        InkButton({
          label: this.exporting ? $r('app.string.doc_exporting') : $r('app.string.doc_export_action'),
          variant: InkButtonVariant.PRIMARY,
          available: !this.exporting,
          controlId: 'docExportRun',
          onTap: () => this.runExport()
        })
      }
      .width('100%')
    }
    .padding(Spacing.s6)
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  exportOption(label: Resource, hint: Resource, flatten: boolean) {
    InkSettingsRow({
      kind: InkSettingsRowKind.CHOICE,
      title: label,
      hint: hint,
      on: this.exportFlatten === flatten,
      group: 'docExportType',
      divider: false,
      onTap: () => {
        this.exportFlatten = flatten;
      }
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

  // Margin A2: pulling the page edge out

  /** The page on screen's right edge, with its margin, in view vp; -1 when unknown. */
  private edgeX(): number {
    const tick = this.edgeTick;
    const s = this.session;
    const l = this.view.layout;
    if (s === undefined || tick < 0 || this.page >= s.sizes.length) {
      return -1;
    }
    const width = s.sizes[this.page].width;
    const margin = this.page < s.margins.length ? s.margins[this.page] : 0;
    const box = l.boxes[this.page];
    if (box === undefined) {
      return -1;
    }
    return l.toViewX(box.x + width + (this.pulling ? width * this.pullFraction : margin));
  }

  private edgeVisible(): boolean {
    const x = this.edgeX();
    return x >= 0 && x <= this.view.layout.viewW + 1;
  }

  /** The margin the page has now, as a fraction of its width. */
  private currentFraction(): number {
    const s = this.session;
    if (s === undefined || this.page >= s.sizes.length) {
      return 0;
    }
    const margin = this.page < s.margins.length ? s.margins[this.page] : 0;
    return margin / Math.max(1, s.sizes[this.page].width);
  }

  @Builder
  marginHandle() {
    Stack() {
      Column() {
        InkIcon({ path: KIcons.grip, color: this.c().accent, iconSize: 16 })
      }
      .width(18)
      .height(72)
      .justifyContent(FlexAlign.Center)
      .borderRadius(9)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 2, color: this.c().accent })
      .accessibilityText($r('app.string.cg_margin_pull'))
      // A 48 vp wide target around the 18 vp handle.
      .responseRegion({ x: -15, y: 0, width: 48, height: '100%' })
      .onClick(() => this.openMargin())
      .gesture(PanGesture({ direction: PanDirection.Horizontal })
        .onActionStart(() => {
          this.pullStart = this.currentFraction();
          this.pullFraction = this.pullStart;
          this.pulling = true;
        })
        .onActionUpdate((e: GestureEvent) => {
          const s = this.session;
          const width = s !== undefined && this.page < s.sizes.length ? s.sizes[this.page].width : 1;
          // The page edge is on the right in every language: the canvas is not mirrored.
          this.pullFraction = marginPullFraction(this.pullStart, e.offsetX, width * this.view.layout.scale());
        })
        .onActionEnd(() => this.pullReleased())
        .onActionCancel(() => {
          this.pulling = false;
        }))
      .id('marginHandle')
      if (this.pulling) {
        Column({ space: 2 }) {
          Text($r('app.string.cg_margin_percent', marginPullPercent(this.pullFraction)))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().surface)
          Text(marginPullAdds(this.pullFraction) ? $r('app.string.cg_margin_release') : $r('app.string.cg_margin_further'))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().surface)
        }
        .alignItems(HorizontalAlign.Start)
        .width(132)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(10)
        .backgroundColor(this.c().onSurface)
        .position({ x: -150, y: -64 })
        .id('marginPullLabel')
      }
    }
    .position({ x: Math.min(this.view.layout.viewW - 18, Math.max(0, this.edgeX() - 9)), y: '50%' })
    .markAnchor({ x: 0, y: 36 })
    .zIndex(2)
  }

  private pullReleased(): void {
    this.pulling = false;
    const s = this.session;
    if (s === undefined) {
      return;
    }
    const outcome = marginPullOutcome(this.pullFraction, this.currentFraction() > 0);
    if (outcome < 0) {
      return;
    }
    // It goes on every page, each relative to its own width.
    for (let p = 0; p < s.pageCount; p++) {
      s.setMargin([p], outcome === 0 ? 0 : marginFor(s.sizes[p].width, outcome));
    }
    if (outcome === 0) {
      this.toast($r('app.string.doc_margin_removed'));
    }
    this.view.relayout();
    this.version++;
  }

  /** The grip follows the view at most every 100 ms. */
  private viewMoved(): void {
    if (this.edgeTimer >= 0) {
      return;
    }
    this.edgeTimer = setTimeout(() => {
      this.edgeTimer = -1;
      this.edgeTick++;
    }, 100);
  }

  // "Your outline" and inserted pages (flow 4, PR #137)

  private reloadOwnPages(): void {
    const s = this.session;
    if (s === undefined) {
      return;
    }
    this.ownOutline = s.ownOutline();
    this.readingOrder = s.readingOrder();
    if (this.insertedShown.length > 0 && insertedAfter(this.readingOrder, this.insertedShown) < 0) {
      this.insertedShown = '';
    }
  }

  /** The page a new heading goes to: the page on screen, or the one an inserted page follows. */
  private outlinePage(): number {
    const after = this.insertedShown.length > 0 ? insertedAfter(this.readingOrder, this.insertedShown) : -1;
    return after >= 0 ? after : this.page;
  }

  /** The section on screen, for a new heading's title. */
  private suggestedOutlineTitle(): string {
    const page = this.outlinePage();
    let title = '';
    for (const e of this.outlineEntries) {
      if (e.page !== undefined && e.page !== null && Number(e.page) <= page) {
        title = e.title;
      }
    }
    return title.length > 0 ? title :
      getContext(this).resourceManager.getStringByNameSync('a11y_page', page + 1);
  }

  /** "Insert page after": a lined page after [page], shown at once. */
  private insertPageAfter(page: number): void {
    const id = this.session?.insertPageAfter(page) ?? '';
    this.reloadOwnPages();
    if (id.length > 0) {
      this.insertedShown = id;
      this.sidebarSheet = false;
      this.toast(getContext(this).resourceManager.getStringByNameSync('reader_inserted_toast', page + 1));
    }
  }

  private deleteInserted(id: string): void {
    if (this.session?.deleteInsertedPage(id) === true) {
      this.toast($r('app.string.reader_inserted_deleted'));
    }
    if (this.insertedShown === id) {
      this.insertedShown = '';
    }
    this.reloadOwnPages();
  }

  /**
   * An inserted page over the PDF (Main): Back to the PDF page and Delete page above its lined
   * paper, written on like a PDF page, and "Inserted after page 112 · the PDF file stays the same"
   * under it.
   */
  @Builder
  insertedPage() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        InkButton({
          label: $r('app.string.canvas_back_to_page', Math.max(0, insertedAfter(this.readingOrder, this.insertedShown)) + 1),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'insertedBack',
          onTap: () => {
            this.insertedShown = '';
          }
        })
        Blank()
        InkButton({
          label: $r('app.string.reader_delete_page'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'insertedDelete',
          onTap: () => this.confirmDeleteInserted()
        })
      }
      .width('100%')
      Column() {
        // Written on with the reader's pens and eraser; a new page id makes a new canvas.
        ForEach([this.insertedShown], (id: string) => {
          InsertedInk({
            page: this.session?.openInsertedInk(id),
            pageWidth: this.session?.sizes[Math.max(0, insertedAfter(this.readingOrder, id))]?.width ?? 595,
            pageHeight: this.session?.sizes[Math.max(0, insertedAfter(this.readingOrder, id))]?.height ?? 842,
            tool: this.tool,
            color: this.currentColor(),
            penWidth: this.currentWidth(),
            eraserRadius: this.eraserRadius,
            eraserPartial: this.eraserPartial
          })
            .constraintSize({ maxWidth: 720 })
            .shadow(inkPanelShadow(false, 8))
            .accessibilityText($r('app.string.reader_inserted_page', insertedLabel(this.readingOrder, id)))
        }, (id: string) => id)
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .clip(true)
      Text($r('app.string.reader_inserted_caption', Math.max(0, insertedAfter(this.readingOrder, this.insertedShown)) + 1))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .id('insertedCaption')
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.s4)
    .backgroundColor(this.c().surfaceSunken)
    .id('insertedPage')
  }

  private confirmDeleteInserted(): void {
    const id = this.insertedShown;
    promptAction.showDialog(inkDialog({
      title: getContext(this).resourceManager.getStringByNameSync('reader_delete_inserted_title'),
      message: getContext(this).resourceManager.getStringByNameSync('reader_pdf_stays'),
      buttons: [
        { text: $r('app.string.reader_delete_page'), color: this.c().danger },
        { text: $r('app.string.cancel'), color: this.c().onSurface }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 0) {
        this.deleteInserted(id);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private refreshAnnotations(): void {
    const s = this.session;
    if (s === undefined) {
      return;
    }
    this.highlights = sortHighlights(s.highlights, false);
    this.reloadOwnPages();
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
    if (isPenTool(t)) {
      this.lastPen = t;
    }
    this.penBoxOpen = false;
    this.eraserOpen = false;
    this.dismissPopup(true);
    if (t === 'excerpt' && this.excerptLoop) {
      this.toast($r('app.string.reader_excerpt_pen_hint'));
    }
  }

  /** Flow 11 (UI-06): the sidebar sits on the side away from the writing hand. */
  private panelAtEnd(): boolean {
    let rtl = false;
    try {
      rtl = i18n.isRTL(i18n.System.getAppPreferredLanguage());
    } catch (e) {
      rtl = false;
    }
    return panelAtEnd(this.hand, rtl);
  }

  /** Margin A4: reads the collection note next to the PDF and shows its excerpts. */
  private openCollection(): void {
    const path = joinPath(parentOf(this.docPath), `${excerptNoteTitle(this.docPath)}.md`);
    let entries: ExcerptEntry[] = [];
    try {
      if (LibraryApi.of(getContext(this)).find(path) !== undefined) {
        entries = parseExcerptCollection(appLibrary(getContext(this)).openNote(path).text(), path);
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'collection: %{public}s', errorText(e));
    }
    this.collection = entries;
    this.collectionSheet = true;
  }

  private openFlashcard(): void {
    const sel = this.selection;
    if (sel === undefined) {
      return;
    }
    this.cardFront = '';
    this.cardBack = sel.quote;
    this.cardPage = this.selectionPage;
    this.dismissPopup(true);
    this.cardSheet = true;
  }

  /** Adds `front::back` and the page link to `Flashcards/<document>.md`. */
  private addFlashcard(): void {
    const ctx = getContext(this);
    try {
      const api = LibraryApi.of(ctx);
      if (api.find(FLASHCARD_FOLDER) === undefined) {
        api.createFolder('', FLASHCARD_FOLDER);
      }
      const deck = flashcardDeckName(this.docPath);
      const file = flashcardDeckPath(this.docPath);
      const exists = api.find(file) !== undefined;
      const path = exists ? file : api.createNote(FLASHCARD_FOLDER, deck).path;
      const note = appLibrary(ctx).openNote(path);
      const text = exists ? note.text() : '';
      const add = flashcardAddition(text, deck, this.cardFront, this.cardBack, flashcardSource(this.docPath, this.cardPage));
      if (text.length === 0) {
        note.setText(add);
      } else {
        note.replace(text.length, 0, add);
      }
      note.save();
      bumpLibrary();
      this.cardSheet = false;
      this.toast($r('app.string.reader_card_added', deck));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'flashcard: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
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
    this.lastPen = p.style.tool;
  }

  private penToolForBox(): string {
    return isPenTool(this.tool) ? this.tool : this.lastPen;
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
      // A touch on the page closes the comment editor only once its text is saved (CMT-7).
      const r = this.keepComment();
      if (r === 'none' || r === 'saved') {
        this.clearCommentEditor();
        this.popup = Popup.None;
      } else {
        this.commentNotSaved(r);
      }
    }
  }

  /**
   * Saves the comment editor's changes: 'none' when there are none, else 'saved', 'changed' (the note changed
   * somewhere else, nothing written) or 'failed'.
   */
  private keepComment(): string {
    const h = this.editing;
    if (this.popup !== Popup.Highlight || !commentChanged(h, this.editColor, this.noteText) || h === undefined) {
      return 'none';
    }
    const r = this.session?.saveHighlightEdit(h, this.editColor, this.noteText) ?? 'failed';
    if (r === 'saved') {
      this.refreshAnnotations();
    } else if (r === 'changed') {
      // The editor asks: show the other text, replace it, or copy mine (CMT-8). Nothing is written until then.
      this.commentConflictNote = (this.session?.freshHighlight(h) ?? h).note;
    }
    return r;
  }

  private commentNotSaved(r: string): void {
    if (r !== 'changed') {
      this.toast($r('app.string.comment_not_saved'));
    }
  }

  private clearCommentConflict(): void {
    this.commentConflictNote = undefined;
    this.showOtherComment = false;
  }

  private clearCommentEditor(): void {
    this.editing = undefined;
    this.clearCommentConflict();
  }

  /** "Replace it with mine": writes the typed text only over the newer note the person was shown (CMT-8). */
  private replaceComment(): void {
    const h = this.editing;
    const newer = this.commentConflictNote;
    if (h === undefined || newer === undefined) {
      return;
    }
    const r = this.session?.saveHighlightEdit(withNote(h, newer), this.editColor, this.noteText) ?? 'failed';
    if (r === 'saved') {
      this.refreshAnnotations();
      this.clearCommentEditor();
      this.popup = Popup.None;
    } else if (r === 'changed') {
      // It changed again: the editor asks again, with that text.
      this.commentConflictNote = (this.session?.freshHighlight(h) ?? h).note;
    } else {
      this.commentNotSaved(r);
    }
  }

  /** Another popup replaces the comment editor: its text is saved first, or kept. */
  private leaveOpenComment(): void {
    if (this.popup === Popup.Highlight) {
      this.leaveComment();
      this.clearCommentEditor();
    }
  }

  /** The comment editor goes away now: what can't be saved is kept for its next open. */
  private leaveComment(): void {
    const h = this.editing;
    const r = this.keepComment();
    if ((r === 'changed' || r === 'failed') && h !== undefined && this.noteText !== h.note) {
      PendingComments.keep(this.docPath, h.id, this.noteText, h.note);
      this.toast($r('app.string.comment_kept'));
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
    this.leaveOpenComment();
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
    // Another comment that's open saves first, or is kept (CMT-7).
    this.leaveOpenComment();
    // The note as the document has it now, also when another device changed it.
    const h: Highlight = this.session?.freshHighlight(shown) ?? shown;
    this.editing = h;
    this.noteText = h.note;
    this.clearCommentConflict();
    // Text that couldn't be saved when this comment last closed comes back (CMT-7). When the stored note changed
    // since, the editor keeps that text's base, so nothing is written until the person chooses (CMT-8).
    const kept = PendingComments.take(this.docPath, h.id);
    if (kept !== undefined) {
      this.noteText = kept.text;
      const newer = commentConflict(kept.basedOn, h.note);
      if (newer !== undefined) {
        this.editing = withNote(h, kept.basedOn);
        this.commentConflictNote = newer;
      }
    }
    this.editColor = h.color;
    this.editKind = markKindOf(h);
    this.popupX = x;
    this.popupY = y;
    this.popup = Popup.Highlight;
  }

  private saveHighlightEdit(): void {
    const r = this.keepComment();
    if (r !== 'none' && r !== 'saved') {
      // It stays open with the text (CMT-7, CMT-8).
      this.commentNotSaved(r);
      return;
    }
    this.clearCommentEditor();
    this.popup = Popup.None;
  }

  private deleteHighlight(): void {
    const h = this.editing;
    if (h !== undefined) {
      this.session?.deleteHighlight(h.id);
      this.refreshAnnotations();
    }
    this.clearCommentEditor();
    this.popup = Popup.None;
  }

  /** The form's fields that can be filled, page by page in the form's order. */
  private fillable(): FormField[] {
    const s = this.session;
    if (s === undefined) {
      return [];
    }
    const out: FormField[] = [];
    for (let p = 0; p < this.pageCount; p++) {
      s.formFields(p).filter((f: FormField) => !f.readOnly).forEach((f: FormField) => out.push(f));
    }
    return out;
  }

  /** How many are filled (`tick` only makes the bar read it again after a change). */
  private filledCount(tick: number): number {
    return this.fillable().filter((f: FormField) => f.value.length > 0 && f.value !== 'false').length;
  }

  /** Previous / Next: the field before or after, on its page, with the keyboard on it. */
  private goField(step: number): void {
    const list = this.fillable();
    if (list.length === 0) {
      return;
    }
    const at = this.fieldAt < 0 ? (step > 0 ? 0 : list.length - 1) :
      (this.fieldAt + step + list.length) % list.length;
    this.fieldAt = at;
    const field = list[at];
    let page = 0;
    for (let p = 0; p < this.pageCount; p++) {
      if (this.session?.formFields(p).some((f: FormField) => f.id === field.id)) {
        page = p;
        break;
      }
    }
    this.view.goToPage(page, Math.max(0, field.rect.y - 40));
    setTimeout(() => focusControl.requestFocus(pdfFieldId(field)), 250);
  }

  private openLookUp(): void {
    const sel = this.selection;
    if (sel === undefined || sel.quote.trim().length === 0) {
      return;
    }
    this.lookUpText = sel.quote.trim();
    this.leaveOpenComment();
    this.popup = Popup.LookUp;
  }

  private lookUpInBook(): void {
    const q = this.lookUpText;
    this.dismissPopup(true);
    this.query = q;
    this.searchOpen = true;
    this.runSearch();
  }

  /** My notes: the library's Search with the words (Index opens it; the reader closes). */
  private lookUpInNotes(): void {
    const q = this.lookUpText;
    this.dismissPopup(true);
    AppStorage.setOrCreate<string>('inkstead.searchFor', `${Date.now()}\n${q}`);
  }

  /** The web, only after asking: the words leave the device for the search engine (P5). */
  private lookUpOnWeb(): void {
    const q = this.lookUpText;
    this.dismissPopup(true);
    promptAction.showDialog(inkDialog({
      title: $r('app.string.reader_web_title'),
      message: $r('app.string.reader_web_line', q),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.reader_open_browser'), color: this.c().accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index !== 1) {
        return;
      }
      const want: Want = { action: 'ohos.want.action.viewData', uri: WEB_SEARCH + encodeURIComponent(q) };
      (getContext(this) as common.UIAbilityContext).startAbility(want).catch((err: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'browser failed: %{public}d', err.code);
        this.toast($r('app.string.toast_failed'));
      });
    }).catch(() => {
    });
  }

  /**
   * No web Look up for a PDF in an encrypted folder or a locked notebook (as on Android): its words stay on the
   * device.
   */
  private protectedDoc(): boolean {
    try {
      const api = LibraryApi.of(getContext(this));
      let path = this.docPath;
      while (path.length > 0) {
        const item = api.find(path);
        if (item !== undefined && item.encrypted === true) {
          return true;
        }
        if (AppLockCenter.access(path) !== 'open') {
          return true;
        }
        const cut = path.lastIndexOf('/');
        path = cut < 0 ? '' : path.substring(0, cut);
      }
    } catch (e) {
      return true;
    }
    return false;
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
    if (this.popup === Popup.Highlight) {
      this.leaveComment();
    }
    this.popup = Popup.None;
    this.selection = undefined;
    this.excerptRect = undefined;
    this.clearCommentEditor();
    if (clearSelection) {
      this.view.clearSelection();
    }
  }

  // Excerpts (DOC-10)

  private excerptReady(page: number, rect: DocRect, x: number, y: number): void {
    this.leaveOpenComment();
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

  /** Flow 4 P3: a flattened copy to the system share sheet. */
  private shareFlattened(): void {
    const s = this.session;
    if (s === undefined || this.exporting) {
      return;
    }
    this.exporting = true;
    shareCopy(getContext(this), s).then((dest: string) => {
      this.exporting = false;
      try {
        const data = new systemShare.SharedData({
          utd: utd.UniformDataType.PDF,
          uri: fileUri.getUriFromPath(dest),
          title: dest.substring(dest.lastIndexOf('/') + 1)
        });
        new systemShare.ShareController(data).show(getContext(this) as common.UIAbilityContext, {
          selectionMode: systemShare.SelectionMode.SINGLE,
          previewMode: systemShare.SharePreviewMode.DEFAULT
        }).catch((err: BusinessError) => {
          hilog.warn(0x0000, 'Inkstead', 'share failed: %{public}d', err.code);
        });
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'share failed: %{public}s', errorText(e));
        this.toast($r('app.string.toast_failed'));
      }
    }).catch((e: Error) => {
      this.exporting = false;
      hilog.error(0x0000, 'Inkstead', 'share copy failed: %{public}s', e.message);
      this.toast($r('app.string.toast_failed'));
    });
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

  @Builder
  scopeChip(label: Resource, scope: number) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontColor(this.searchScope === scope ? this.c().onAccentContainer : this.c().onSurface)
      .backgroundColor(this.searchScope === scope ? this.c().accentContainer : this.c().surfaceRaised)
      .border(InkSelection.controlEdge(this.c(), this.searchScope === scope))
      .borderRadius(Radius.s)
      .padding({ left: Spacing.s2, right: Spacing.s2, top: Spacing.s1, bottom: Spacing.s1 })
      .accessibilitySelected(this.searchScope === scope)
      .onClick(() => {
        this.searchScope = scope;
      })
  }

  private inScope(hit: DocHit): boolean {
    if (this.searchScope !== 1) {
      return true;
    }
    const range = this.chapterRange();
    const p = hit.page === undefined || hit.page === null ? -1 : Number(hit.page);
    return p >= range[0] && p < range[1];
  }

  private noteMatches(): Highlight[] {
    const q = this.query.trim().toLowerCase();
    if (q.length === 0) {
      return [];
    }
    return this.highlights.filter((h: Highlight) => h.page !== undefined && h.page !== null &&
      (h.quote.toLowerCase().indexOf(q) >= 0 || h.note.toLowerCase().indexOf(q) >= 0));
  }

  /** Indexes of the hits in the chosen scope. */
  private scopedHits(): number[] {
    const out: number[] = [];
    this.hits.forEach((h: DocHit, i: number) => {
      if (this.inScope(h)) {
        out.push(i);
      }
    });
    return out;
  }

  private resultCount(): number {
    return this.searchScope === 2 ? this.noteMatches().length : this.scopedHits().length;
  }

  private scopedPosition(): number {
    return Math.max(0, this.scopedHits().indexOf(this.activeHit));
  }

  private stepHit(step: number): void {
    const list = this.scopedHits();
    if (list.length === 0) {
      return;
    }
    const at = list.indexOf(this.activeHit);
    const next = at < 0 ? 0 : (at + step + list.length) % list.length;
    this.showHit(list[next]);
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
    if (id === 'docAnnotate') {
      return this.annotating();
    }
    if (id === 'docBookmark') {
      return this.pageBookmarked();
    }
    if (id === 'docMargin') {
      return this.marginSheet;
    }
    return id === 'docSearch' && this.searchOpen;
  }

  /** Annotate is on (the pen tray) unless the finger selects text (Read A1, Mark A1). */
  private annotating(): boolean {
    return this.tool !== 'text';
  }

  private toggleAnnotate(): void {
    this.dismissPopup(true);
    this.pickTool(this.annotating() ? 'text' : PEN_TOOLS[0]);
  }

  private pageBookmarked(): boolean {
    return this.bookmarks.some((b: DocBookmark) => b.page !== undefined && b.page !== null && fromCorePage(b.page) === this.page);
  }

  private toggleBookmark(): void {
    const s = this.session;
    if (s === undefined) {
      return;
    }
    s.toggleBookmark(this.page, this.sectionTitle(this.page) ?? `${this.page + 1}`);
    this.bookmarks = s.bookmarks();
  }

  /** The top-level outline entry [page] is in, for "Chapter 4 · Page 112 of 486". */
  private chapterTitle(page: number): string | undefined {
    let found: string | undefined = undefined;
    for (const e of this.outlineEntries) {
      if (Number(e.level) === 0 && e.page !== undefined && e.page !== null && Number(e.page) <= page) {
        found = e.title;
      }
    }
    return found;
  }

  private sectionTitle(page: number): string | undefined {
    let found: string | undefined = undefined;
    for (const e of this.outlineEntries) {
      if (e.page !== undefined && e.page !== null && Number(e.page) <= page) {
        found = e.title;
      }
    }
    return found;
  }

  /** Pages of the chapter the page on screen is in (Nav A3, This chapter). */
  private chapterRange(): number[] {
    let start = 0;
    let end = this.pageCount;
    for (const e of this.outlineEntries) {
      if (Number(e.level) !== 0 || e.page === undefined || e.page === null) {
        continue;
      }
      const p = Number(e.page);
      if (p <= this.page) {
        start = p;
      } else if (p < end) {
        end = p;
        break;
      }
    }
    return [start, end];
  }

  private contextLine(): ResourceStr {
    const chapter = this.chapterTitle(this.page);
    if (chapter === undefined) {
      return $r('app.string.page_of', this.page + 1, this.pageCount);
    }
    return $r('app.string.reader_context_page', chapter, this.page + 1, this.pageCount);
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
    return this.bp() !== Breakpoints.SM;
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
