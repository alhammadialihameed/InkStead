// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';
import { DocBookmark, DocHit, Highlight, OutlineEntry, OwnOutlineEntry } from 'libinkstead_ohos.so';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { snippetRuns, SnippetRun } from '../common/TextUtil';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { SyncCenter } from '../core/SyncCenter';
import { DocIcons } from '../design/DocIcons';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors, isDarkMode } from '../design/Theme';
import { MIN_TOUCH, touchArea } from '../common/A11yRules';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import {
  arkColor, commentChanged, commentConflict, excerptNoteTitle, fileNameOf, HIGHLIGHT_COLORS, highlightFill, joinPath,
  parentOf, PendingComments, withNote
} from './DocModel';
import { DocSidebar } from './DocSidebar';
import {
  bookProgression,
  cfiInner,
  cfiSpineIndex,
  chapterForProgression,
  clampFontScale,
  dirOf,
  fragmentOf,
  injectReader,
  isHtmlPath,
  locatorTarget,
  mimeFor,
  minutesLeft,
  parseLocator,
  positionNumber,
  progressParts,
  READER_THEMES,
  readerThemeColors,
  resolveReaderTheme,
  ReaderSettings,
  resolveHref,
  settingsJson,
  stripFragment
} from './EpubBook';
import { ChapterHighlight, EpubSession } from './EpubSession';
import { inkDialog, inkSheet, inkToast } from '../design/SheetStyle';
import { aiTextMenu } from '../ai/AiTextMenu';
import { DocumentPrefs } from './DocumentPrefs';
import {
  InkButton,
  InkButtonVariant,
  InkSearchField,
  InkSelection,
  InkSwitch,
  InkTextField,
  InkTextFieldKind,
  InkToolbarButton,
  inkPanelShadow
} from 'inkdesign';
import { COLOR_BLIND_KEY, highlightShape } from './HighlightShapes';

// The EPUB reader on ArkWeb (DOC-08, DOC-09, Q-DOC-3): chapters come from the core through
// onInterceptRequest under a private origin; nothing else loads (no remote resources). The
// reader script (rawfile/reader/reader.js) paginates with readium-css, reports locations and
// selections, and draws highlights.

const ORIGIN = 'https://book.inkstead.invalid';
const ASSETS = '__inkstead/';
const READIUM_FILES: string[] = ['ReadiumCSS-before.css', 'ReadiumCSS-default.css', 'ReadiumCSS-after.css'];
const SIDEBAR_WIDTH = 300;

class LocationMsg {
  cfi: string = '';
  /** The first words on the page, for the locator's text. */
  text: string = '';
  progression: number = 0;
  page: number = 0;
  pages: number = 1;
}

class SelectionMsg {
  text: string = '';
  cfi: string = '';
  before: string = '';
  after: string = '';
  /** 0..1 in the chapter, where the selection starts. */
  progression: number = 0;
  x: number = 0;
  y: number = 0;
}

class TapMsg {
  id: string = '';
  x: number = 0;
  y: number = 0;
}

class LinkMsg {
  href: string = '';
  type: string = '';
}

/** Where to go once a chapter has loaded. */
class Target {
  kind: string;
  value: string;
  flash: boolean;

  constructor(kind: string, value: string, flash: boolean) {
    this.kind = kind;
    this.value = value;
    this.flash = flash;
  }
}

class InitMsg {
  style: string = '';
  paginated: boolean = true;
  rtl: boolean = false;
  background: string = '';
  text: string = '';
  fontScale: number = 1;
  font: string = '';
  lineHeight: number = 0;
  columns: number = 1;
  highlights: ChapterHighlight[] = [];
  target: Target = new Target('start', '', false);
}

/** The object the reader script calls (javaScriptProxy). Every method takes one string. */
class ReaderHost {
  ready: (json: string) => void = () => {
  };
  location: (json: string) => void = () => {
  };
  selection: (json: string) => void = () => {
  };
  highlightTap: (json: string) => void = () => {
  };
  edge: (dir: string) => void = () => {
  };
  tapCenter: () => void = () => {
  };
  link: (json: string) => void = () => {
  };

  onReady(json: string): void {
    this.ready(json);
  }

  onLocation(json: string): void {
    this.location(json);
  }

  onSelection(json: string): void {
    this.selection(json);
  }

  onHighlightTap(json: string): void {
    this.highlightTap(json);
  }

  onEdge(dir: string): void {
    this.edge(dir);
  }

  onTapCenter(json: string): void {
    this.tapCenter();
  }

  onLink(json: string): void {
    this.link(json);
  }
}

enum Popup {
  None,
  Selection,
  Highlight
}

@Component
export struct EpubReader {
  @StorageProp('inkstead.colorMode') @Watch('onAppTheme') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.tintedPages') @Watch('onAppTheme') tintedPages: boolean = false;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  /**
   * HDS component-level breakpoint from the workspace: the pane's own (each side of a split view, sm in the floating
   * window). '' outside a split, where the window's holds. Read both through bp().
   */
  @Prop paneBreakpoint: string = '';
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp('inkstead.backgroundAt') @Watch('onBackground') backgroundAt: number = 0;
  @Prop docPath: string = '';
  onClose: () => void = () => {
  };
  onOpenNote: (path: string) => void = () => {
  };

  @State loaded: boolean = false;
  @State failed: string = '';
  @State title: string = '';
  @State chapter: number = 0;
  @State inChapter: number = 0;
  @State chapterPage: number = 0;
  @State chapterPages: number = 1;
  @State positionsReady: boolean = false;
  @State settings: ReaderSettings = new ReaderSettings();
  @State textPanel: boolean = false;
  @State sidebarOpen: boolean = false;
  @State sidebarSheet: boolean = false;
  @State searchOpen: boolean = false;
  @State query: string = '';
  @State hits: DocHit[] = [];
  @State highlights: Highlight[] = [];
  @State popup: Popup = Popup.None;
  @State popupX: number = 0;
  @State popupY: number = 0;
  @State noteText: string = '';
  /** CMT-8: the newer stored note when the typed text was based on an older one; undefined without a conflict. */
  @State commentConflictNote: string | undefined = undefined;
  @State showOtherComment: boolean = false;
  @State editColor: string = HIGHLIGHT_COLORS[0];
  @StorageProp(COLOR_BLIND_KEY) colorBlind: boolean = false;
  @State barsVisible: boolean = true;
  /** ePub A2: "Tap the middle of the page for controls", for a moment after the bars hide. */
  @State controlsHint: boolean = false;
  @State bookmarks: DocBookmark[] = [];
  @State ownOutline: OwnOutlineEntry[] = [];
  @State landscape: boolean = false;

  private session: EpubSession | undefined = undefined;
  private web: webview.WebviewController = new webview.WebviewController();
  private host: ReaderHost = new ReaderHost();
  private target: Target = new Target('start', '', false);
  private selection: SelectionMsg | undefined = undefined;
  private editing: Highlight | undefined = undefined;
  private assets: Map<string, string> = new Map();
  private readium: boolean = false;
  private startUrl: string = 'about:blank';
  private lastCfi: string = '';

  /** The breakpoint this editor lays itself out by: its pane's, or its window's. */
  private bp(): string {
    return Breakpoints.effective(this.paneBreakpoint, this.breakpoint);
  }

  aboutToAppear(): void {
    this.loadAssets();
    try {
      const s = EpubSession.open(getContext(this), this.docPath);
      s.onError = (message: string) => this.toast(message);
      this.session = s;
      this.title = s.title;
      this.highlights = s.highlights;
      this.bookmarks = s.bookmarks();
      this.ownOutline = s.ownOutline();
      this.settings = s.loadSettings(DocumentPrefs.load(getContext(this)).bookText / 100);
      this.loaded = s.pkg.spine.length > 0;
      if (!this.loaded) {
        this.failed = 'empty';
        return;
      }
      LibraryApi.of(getContext(this)).markOpened(this.docPath);
      // DOC-08 step 1: open at the last position, also when it came from another device.
      const loc = s.position();
      let start = 0;
      const locator = s.positionLocator();
      if (locator !== undefined) {
        // A Readium locator, as every app writes it: the chapter, then the text or progression.
        start = s.spineIndex(locator.href);
        if (start < 0 && loc !== undefined) {
          start = s.spineIndex(loc.href);
        }
        if (start >= 0) {
          this.target = new Target('locator', JSON.stringify(locatorTarget(locator)), false);
        }
      } else if (loc !== undefined) {
        // An EPUB CFI from an early build.
        const byCfi = cfiSpineIndex(loc.cfi);
        start = byCfi >= 0 ? byCfi : s.spineIndex(loc.href);
        if (start >= 0 && cfiInner(loc.cfi).length > 0) {
          this.target = new Target('cfi', cfiInner(loc.cfi), false);
        }
      }
      this.chapter = Math.max(0, start);
      this.startUrl = this.chapterUrl(this.chapter);
      s.computePositions(() => {
        this.positionsReady = true;
      });
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'epub: open %{public}s failed: %{public}s', this.docPath, errorText(e));
      this.failed = errorText(e);
    }
    this.wireHost();
  }

  aboutToDisappear(): void {
    // Typed comment text goes to the book first, or is kept (CMT-7).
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
    this.session?.save();
  }

  build() {
    Column() {
      if (this.barsVisible) {
        this.titleBar()
        Divider().color(this.c().outline)
      } else if (this.loaded) {
        this.runningHead()
      }
      Row() {
        if (this.usesPanel() && this.sidebarOpen && this.loaded) {
          Column() {
            this.sidebar()
          }
          .width(SIDEBAR_WIDTH)
          .height('100%')
          Divider().vertical(true).color(this.c().outline)
        }
        Stack({ alignContent: Alignment.TopEnd }) {
          if (this.loaded) {
            Web({ src: this.startUrl, controller: this.web, incognitoMode: true })
              .javaScriptAccess(true)
              .fileAccess(false)
              .domStorageAccess(false)
              .onlineImageAccess(false)
              .geolocationAccess(false)
              .zoomAccess(false)
              .horizontalScrollBarAccess(false)
              .verticalScrollBarAccess(!this.settings.paginated)
              .backgroundColor(readerThemeColors(this.pageTheme()).background)
              .javaScriptProxy({
                object: this.host,
                name: 'inksteadHost',
                methodList: ['onReady', 'onLocation', 'onSelection', 'onHighlightTap', 'onEdge', 'onTapCenter',
                  'onLink'],
                controller: this.web
              })
              .onInterceptRequest((event) => {
                if (event === undefined || event === null) {
                  return null;
                }
                return this.respond(event.request.getRequestUrl());
              })
              .onLoadIntercept((event) => {
                // Only the book's own origin may load; links leave through onLink.
                return !event.data.getRequestUrl().startsWith(ORIGIN);
              })
              .onPageEnd(() => this.chapterLoaded())
              .onAreaChange((oldArea: Area, newArea: Area) => {
                const landscape = (newArea.width as number) > (newArea.height as number);
                if (landscape !== this.landscape) {
                  this.landscape = landscape;
                  this.pushSettings();
                }
              })
              .width('100%')
              .height('100%')
              .id('epubWeb')
          } else {
            this.failure()
          }

          if (this.textPanel) {
            this.typographyPanel()
          }
          if (this.searchOpen) {
            this.searchPanel()
          }
          if (this.popup !== Popup.None) {
            this.popupMenu()
          }
          if (this.controlsHint && !this.barsVisible) {
            Column() {
              Blank()
              Text($r('app.string.reader_controls_hint'))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurface)
                .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
                .borderRadius(Radius.full)
                .backgroundColor(this.c().surface)
                .border({ width: 1, color: this.c().outline })
                .margin({ bottom: Spacing.s3 })
                .id('epubControlsHint')
            }
            .width('100%')
            .height('100%')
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

      if (this.loaded) {
        this.statusLine()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.barsVisible ? this.c().surface : readerThemeColors(this.pageTheme()).background)
    .keyboardShortcut('f', [ModifierKey.CTRL], () => {
      this.searchOpen = true;
    })
  }

  /** ePub A2: the book on the leading side and the chapter on the trailing side while the bars are hidden. */
  @Builder
  runningHead() {
    Row({ space: Spacing.s4 }) {
      Text(this.title)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(this.chapterLine())
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1)
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s8, right: Spacing.s8 })
    .backgroundColor(readerThemeColors(this.pageTheme()).background)
    .accessibilityGroup(true)
    .accessibilityDescription($r('app.string.reader_show_controls'))
    .id('epubRunningHead')
    .onClick(() => {
      this.barsVisible = true;
      this.controlsHint = false;
    })
  }

  @Builder
  titleBar() {
    // ePub A1: Library, the chapter over the book's title, then Contents, Search, Text and
    // display, and Bookmark.
    Row({ space: Spacing.s1 }) {
      this.barButton(IconPaths.back, $r('app.string.reader_library'), 'epubBack', () => this.close())
      Column() {
        if (this.chapterLine().length > 0) {
          Text(this.chapterLine())
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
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
      this.barButton(IconPaths.listView, $r('app.string.doc_tab_contents'), 'epubSidebar', () => this.toggleSidebar())
      this.barButton(IconPaths.search, $r('app.string.search'), 'epubSearch', () => {
        this.searchOpen = !this.searchOpen;
        this.textPanel = false;
      })
      this.barButton(DocIcons.textSize, $r('app.string.epub_text_and_display'), 'epubText', () => {
        this.textPanel = !this.textPanel;
        this.searchOpen = false;
      })
      this.barButton(IconPaths.bookmark, this.placeBookmarked() ? $r('app.string.reader_remove_bookmark') :
        $r('app.string.reader_bookmark'), 'epubBookmark', () => this.toggleBookmark())
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .backgroundColor(this.c().surface)
  }

  @Builder
  barButton(icon: string, label: Resource, id: string, action: () => void) {
    // The contents, search and settings panels are on while they show; the rest are actions.
    InkToolbarButton({
      icon: icon,
      label: label,
      directional: id === 'epubBack',
      on: this.barActive(id) ? true : undefined,
      controlId: id,
      onTap: action
    })
  }

  @Builder
  statusLine() {
    // ePub A1: a thin progress bar over "Page 112 of 340 · 33 % · 2 h 10 min left in book".
    Column({ space: Spacing.s2 }) {
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(3)
          .borderRadius(2)
          .backgroundColor(this.c().outline)
        Row()
          .width(`${Math.round(this.bookFraction() * 100)}%`)
          .height(3)
          .borderRadius(2)
          .backgroundColor(this.c().accent)
      }
      .width('100%')
      Text(this.progressText())
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
    }
    .width('100%')
    .padding({ left: this.usesPanel() ? 90 : Spacing.s4, right: this.usesPanel() ? 90 : Spacing.s4, top: Spacing.s2,
      bottom: Spacing.s3 })
    .alignItems(HorizontalAlign.Center)
    .accessibilityGroup(true)
    .backgroundColor(readerThemeColors(this.pageTheme()).background)
  }

  @Builder
  failure() {
    Text(this.failed === 'empty' ? $r('app.string.doc_damaged') : $r('app.string.doc_open_failed'))
      .fontSize(TypeSize.body)
      .fontColor(this.c().onSurface)
      .textAlign(TextAlign.Center)
      .padding(Spacing.s8)
      .width('100%')
      .height('100%')
  }

  @Builder
  sidebar() {
    DocSidebar({
      session: undefined,
      entries: this.session?.toc ?? [],
      highlights: this.highlights,
      currentPage: -1,
      pageCount: 0,
      showPages: false,
      bookmarks: this.bookmarks,
      // Nav A1: "Your outline", by chapter.
      own: this.ownOutline,
      ownAddLabel: $r('app.string.reader_outline_add_chapter'),
      ownSuggested: () => this.chapterTitleNow(),
      ownPlace: (e: OwnOutlineEntry) => '',
      onAddOwn: (title: string) => {
        const href = this.session?.pkg.spine[this.chapter]?.href ?? '';
        if (href.length > 0 && this.session?.setOwnOutline('', title, 1, href) === true) {
          this.toast($r('app.string.reader_outline_added'));
        }
        this.ownOutline = this.session?.ownOutline() ?? [];
      },
      onUpdateOwn: (e: OwnOutlineEntry, title: string, level: number) => {
        this.session?.setOwnOutline(e.id, title, level, e.href ?? '');
        this.ownOutline = this.session?.ownOutline() ?? [];
      },
      onRemoveOwn: (e: OwnOutlineEntry) => {
        if (this.session?.removeOwnOutline(e.id) === true) {
          this.toast($r('app.string.reader_outline_removed'));
        }
        this.ownOutline = this.session?.ownOutline() ?? [];
      },
      onOpenOwn: (e: OwnOutlineEntry) => {
        this.openHref(e.href ?? '', undefined);
        this.sidebarSheet = false;
      },
      onOpenBookmark: (b: DocBookmark) => {
        this.openHref(b.href ?? '', undefined);
        this.sidebarSheet = false;
      },
      currentHref: this.session?.pkg.spine[this.chapter]?.href ?? '',
      onOpenEntry: (e: OutlineEntry) => {
        this.openHref(e.href ?? '', undefined);
        this.sidebarSheet = false;
      },
      onOpenPage: (p: number) => {
      },
      onOpenHighlight: (h: Highlight) => {
        const index = this.session?.highlightChapter(h) ?? -1;
        const locator = parseLocator(h.cfi);
        if (index >= 0) {
          this.openChapter(index, locator !== undefined ?
            new Target('locator', JSON.stringify(locatorTarget(locator)), true) :
            new Target('cfi', cfiInner(h.cfi ?? ''), true));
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

  // DOC-08 step 3: the "Aa" panel.

  @Builder
  typographyPanel() {
    Column({ space: Spacing.s4 }) {
      Row({ space: Spacing.s3 }) {
        Text($r('app.string.epub_text_size'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkButton({
          label: 'A',
          variant: InkButtonVariant.SECONDARY,
          onTap: () => this.change((s: ReaderSettings) => {
            s.fontScale = clampFontScale(s.fontScale - 0.1);
          })
        })
        Text(`${Math.round(this.settings.fontScale * 100)} %`)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .width(56)
          .textAlign(TextAlign.Center)
        InkButton({
          label: 'A',
          variant: InkButtonVariant.SECONDARY,
          onTap: () => this.change((s: ReaderSettings) => {
            s.fontScale = clampFontScale(s.fontScale + 0.1);
          })
        })
      }
      .width('100%')

      this.chipRow($r('app.string.epub_font'), ['publisher', 'serif', 'sans', 'dyslexic', 'arabic'], this.settings.font,
        (v: string) => this.change((s: ReaderSettings) => {
          s.font = v;
        }))
      this.chipRow($r('app.string.epub_line_spacing'), ['0', '1.2', '1.5', '2.0'], `${this.settings.lineHeight === 0 ? '0' :
        this.settings.lineHeight.toFixed(1)}`, (v: string) => this.change((s: ReaderSettings) => {
          s.lineHeight = Number(v);
        }))
      this.chipRow($r('app.string.epub_margins'), ['narrow', 'normal', 'wide'], this.settings.margins,
        (v: string) => this.change((s: ReaderSettings) => {
          s.margins = v;
        }))
      this.switchRow($r('app.string.epub_justify'), this.settings.justify, (on: boolean) => this.change(
        (s: ReaderSettings) => {
          s.justify = on;
        }))
      this.switchRow($r('app.string.reader_hyphenation'), this.settings.hyphens, (on: boolean) => this.change(
        (s: ReaderSettings) => {
          s.hyphens = on;
        }))
      this.switchRow($r('app.string.epub_two_columns'), this.settings.twoColumns, (on: boolean) => this.change(
        (s: ReaderSettings) => {
          s.twoColumns = on;
        }))
      this.switchRow($r('app.string.epub_paginated'), this.settings.paginated, (on: boolean) => this.change(
        (s: ReaderSettings) => {
          s.paginated = on;
        }))
      // The page themes come last (ePub A1).
      this.chipRow($r('app.string.epub_theme'), READER_THEMES, this.settings.theme,
        (v: string) => this.change((s: ReaderSettings) => {
          s.theme = v;
        }))
    }
    .width(this.bp() === Breakpoints.SM ? '94%' : 360)
    .padding(Spacing.s4)
    .margin(Spacing.s2)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow(inkPanelShadow(false, 12))
  }

  @Builder
  chipRow(label: Resource, values: string[], selected: string, pick: (v: string) => void) {
    Column({ space: Spacing.s2 }) {
      Text(label)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
        ForEach(values, (v: string) => {
          Text(this.optionLabel(v))
            .fontSize(TypeSize.footnote)
            .fontColor(v === selected ? this.c().onAccentContainer : this.c().onSurface)
            .backgroundColor(v === selected ? this.c().accentContainer : this.c().surfaceSunken)
            .border(InkSelection.controlEdge(this.c(), v === selected))
            .responseRegion([{ x: 0, y: -10, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .accessibilitySelected(v === selected)
            .borderRadius(Radius.full)
            .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
            .onClick(() => pick(v))
        }, (v: string) => v)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  switchRow(label: Resource, on: boolean, change: (on: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: on,
        label: label,
        onToggle: change
      })
    }
    .width('100%')
  }

  // DOC-08 step 7: search the whole book, results by chapter.

  @Builder
  searchPanel() {
    Column({ space: Spacing.s2 }) {
      InkSearchField({
        value: this.query,
        placeholder: $r('app.string.epub_search_placeholder'),
        focusFirst: true,
        controlId: 'epubSearchInput',
        editMenu: aiTextMenu(),
        onQuery: (value: string) => {
          this.query = value;
        },
        onSearch: () => {
          this.hits = this.session?.search(this.query.trim(), 200) ?? [];
        }
      })
      if (this.query.length > 0) {
        Text($r('app.plural.doc_matches', this.hits.length, this.hits.length))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
      List() {
        ForEach(this.hits, (hit: DocHit, i: number) => {
          ListItem() {
            Column({ space: 2 }) {
              Text(this.chapterTitle(hit.href ?? ''))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
                .maxLines(1)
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
            .onClick(() => this.openHit(hit))
          }
        }, (hit: DocHit, i: number) => `${i}`)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width(this.bp() === Breakpoints.SM ? '94%' : 340)
    .height('70%')
    .padding(Spacing.s3)
    .margin(Spacing.s2)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
  }

  @Builder
  popupMenu() {
    Column({ space: Spacing.s2 }) {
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
            .accessibilityText($r('app.string.doc_highlight_color', i + 1))
            .onClick(() => {
              if (this.popup === Popup.Selection) {
                this.highlightSelection(color);
              } else {
                this.editColor = color;
              }
            })
        }, (color: string) => color)
      }
      if (this.popup === Popup.Selection) {
        Row({ space: Spacing.s1 }) {
          this.menuButton($r('app.string.doc_copy'), 'selCopy', () => {
            this.copyText(this.selection?.text ?? '');
            this.dismiss();
          })
          this.menuButton($r('app.string.doc_add_note'), 'selNote', () => this.highlightWithNote())
          this.menuButton($r('app.string.doc_clip_to_note'), 'selClip', () => this.clipSelection())
          this.menuButton($r('app.string.cancel'), 'selCancel', () => this.dismiss())
        }
      } else {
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
          this.menuButton($r('app.string.done'), 'hlDone', () => this.saveEdit())
        }
      }
    }
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow(inkPanelShadow(false, 12))
    .position({ x: Math.max(Spacing.s2, this.popupX - 150), y: Math.max(Spacing.s2, this.popupY - 130) })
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
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET,
      controlId: id,
      onTap: action
    })
  }

  // Serving the book (onInterceptRequest)

  private loadAssets(): void {
    const rm = getContext(this).resourceManager;
    const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    const read = (name: string): string => {
      try {
        return decoder.decodeToString(rm.getRawFileContentSync(name));
      } catch (e) {
        return '';
      }
    };
    for (const name of ['reader/reader.js', 'reader/reader.css', 'reader/reader-fallback.css']) {
      this.assets.set(name, read(name));
    }
    // readium-css is fetched by scripts/fetch-readium-css.sh; without it the fallback paginates.
    for (const name of READIUM_FILES) {
      const ltr = read(`readium-css/${name}`);
      const rtl = read(`readium-css/rtl/${name}`);
      if (ltr.length > 0) {
        this.assets.set(`readium-css/${name}`, ltr);
      }
      if (rtl.length > 0) {
        this.assets.set(`readium-css/rtl/${name}`, rtl);
      }
    }
    this.readium = this.assets.has(`readium-css/${READIUM_FILES[0]}`);
  }

  private chapterUrl(index: number): string {
    const item = this.session?.pkg.spine[index];
    if (item === undefined) {
      return 'about:blank';
    }
    return `${ORIGIN}/${item.href.split('/').map((p: string) => encodeURIComponent(p)).join('/')}`;
  }

  private stylesheets(): string[] {
    const rtl = this.session?.pkg.rtl === true;
    const sheets: string[] = [];
    if (this.readium) {
      for (const name of READIUM_FILES) {
        const key = rtl && this.assets.has(`readium-css/rtl/${name}`) ? `readium-css/rtl/${name}` : `readium-css/${name}`;
        sheets.push(`/${ASSETS}${key}`);
      }
    } else {
      sheets.push(`/${ASSETS}reader/reader-fallback.css`);
    }
    sheets.push(`/${ASSETS}reader/reader.css`);
    return sheets;
  }

  private respond(url: string): WebResourceResponse {
    const r = new WebResourceResponse();
    r.setResponseEncoding('utf-8');
    if (!url.startsWith(`${ORIGIN}/`)) {
      // DOC-08: remote resources (images, fonts from the web) are never loaded.
      r.setResponseData('');
      r.setResponseMimeType('text/plain');
      r.setResponseCode(403);
      r.setReasonMessage('Forbidden');
      return r;
    }
    let path = url.substring(ORIGIN.length + 1);
    path = stripFragment(path.split('?')[0]);
    try {
      path = decodeURIComponent(path);
    } catch (e) {
      // Keep it as it is.
    }
    try {
      if (path.startsWith(ASSETS)) {
        const text = this.assets.get(path.substring(ASSETS.length)) ?? '';
        r.setResponseData(text);
        r.setResponseMimeType(mimeFor(path));
        r.setResponseCode(text.length > 0 ? 200 : 404);
        r.setReasonMessage(text.length > 0 ? 'OK' : 'Not Found');
        return r;
      }
      const s = this.session;
      if (s === undefined) {
        throw new Error('closed');
      }
      if (isHtmlPath(path)) {
        r.setResponseData(injectReader(s.text(path), this.stylesheets(), `/${ASSETS}reader/reader.js`));
      } else {
        r.setResponseData(s.resource(path));
      }
      r.setResponseMimeType(mimeFor(path));
      r.setResponseCode(200);
      r.setReasonMessage('OK');
    } catch (e) {
      r.setResponseData('');
      r.setResponseMimeType('text/plain');
      r.setResponseCode(404);
      r.setReasonMessage('Not Found');
    }
    return r;
  }

  // The reader script

  private wireHost(): void {
    this.host.location = (json: string) => {
      const m = JSON.parse(json) as LocationMsg;
      this.chapterPage = Number(m.page);
      this.chapterPages = Math.max(1, Number(m.pages));
      this.inChapter = Number(m.progression);
      this.lastCfi = m.cfi;
      const s = this.session;
      const position = s !== undefined && this.positionsReady && s.starts.length > 0 ?
        positionNumber(this.chapter, this.inChapter, s.starts) : 0;
      s?.setPosition(this.chapter, this.inChapter, this.bookProgress(), position, m.text ?? '');
      SyncCenter.setPosition(this.docPath, `${this.chapter}`);
    };
    this.host.selection = (json: string) => {
      if (json.length === 0) {
        if (this.popup === Popup.Selection) {
          this.popup = Popup.None;
        }
        this.selection = undefined;
        return;
      }
      const m = JSON.parse(json) as SelectionMsg;
      if (this.popup === Popup.Highlight) {
        // The open comment saves first, or is kept (CMT-7).
        this.leaveComment();
        this.clearCommentEditor();
      }
      this.selection = m;
      this.popupX = Number(m.x);
      this.popupY = Number(m.y);
      this.popup = Popup.Selection;
    };
    this.host.highlightTap = (json: string) => {
      const m = JSON.parse(json) as TapMsg;
      const shown = this.session?.highlights.find((x: Highlight) => x.id === m.id);
      if (shown !== undefined) {
        if (this.popup === Popup.Highlight) {
          // Another comment that's open saves first, or is kept (CMT-7).
          this.leaveComment();
        }
        // The note as the document has it now, also when another device changed it.
        const h: Highlight = this.session?.freshHighlight(shown) ?? shown;
        this.editing = h;
        this.noteText = h.note;
        this.clearCommentConflict();
        // Text that couldn't be saved when this comment last closed comes back (CMT-7). When the stored note
        // changed since, the editor keeps that text's base, so nothing is written until the person chooses (CMT-8).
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
        this.popupX = Number(m.x);
        this.popupY = Number(m.y);
        this.popup = Popup.Highlight;
      }
    };
    this.host.edge = (dir: string) => {
      const s = this.session;
      if (s === undefined) {
        return;
      }
      if (dir === 'next' && this.chapter + 1 < s.pkg.spine.length) {
        this.openChapter(this.chapter + 1, new Target('start', '', false));
      } else if (dir === 'previous' && this.chapter > 0) {
        this.openChapter(this.chapter - 1, new Target('end', '', false));
      }
    };
    this.host.tapCenter = () => {
      this.barsVisible = !this.barsVisible;
      this.textPanel = false;
      this.searchOpen = false;
      this.controlsHint = !this.barsVisible;
      if (this.controlsHint) {
        setTimeout(() => {
          this.controlsHint = false;
        }, 3000);
      }
    };
    this.host.link = (json: string) => {
      const m = JSON.parse(json) as LinkMsg;
      this.followLink(m.href, m.type);
    };
  }

  private initMsg(): InitMsg {
    const msg = JSON.parse(settingsJson(this.settings, this.landscape, this.pageTheme())) as InitMsg;
    msg.rtl = this.session?.pkg.rtl === true;
    msg.highlights = this.chapterHighlights();
    msg.target = this.target;
    return msg;
  }

  private chapterLoaded(): void {
    this.run(`InksteadReader.init(${JSON.stringify(JSON.stringify(this.initMsg()))})`);
    this.target = new Target('start', '', false);
  }

  private chapterHighlights(): ChapterHighlight[] {
    return this.session?.forChapter(this.chapter, (color: string) => highlightFill(color, 1)) ?? [];
  }

  private pushHighlights(): void {
    this.highlights = this.session?.highlights ?? [];
    this.run(`InksteadReader.highlights(${JSON.stringify(JSON.stringify(this.chapterHighlights()))})`);
  }

  private pushSettings(): void {
    this.run(`InksteadReader.settings(${JSON.stringify(settingsJson(this.settings, this.landscape, this.pageTheme()))})`);
  }

  private run(script: string): void {
    try {
      this.web.runJavaScript(script).catch((e: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'epub: script: %{public}s', e.message);
      });
    } catch (e) {
      // The web view is not attached yet; the next page end retries.
    }
  }

  /** The page theme shown: the reader's pick, or the app theme and "Pages in dark theme". */
  private pageTheme(): string {
    return resolveReaderTheme(this.settings.theme,
      isDarkMode(this.colorMode), this.tintedPages);
  }

  /** The app theme or the dark-pages choice changed: pages that follow the app follow it now. */
  onAppTheme(): void {
    if (this.settings.theme === 'auto' && this.loaded) {
      this.pushSettings();
    }
  }

  private change(edit: (s: ReaderSettings) => void): void {
    const next = new ReaderSettings();
    next.fontScale = this.settings.fontScale;
    next.theme = this.settings.theme;
    next.font = this.settings.font;
    next.lineHeight = this.settings.lineHeight;
    next.margins = this.settings.margins;
    next.justify = this.settings.justify;
    next.paginated = this.settings.paginated;
    next.twoColumns = this.settings.twoColumns;
    edit(next);
    this.settings = next;
    this.session?.saveSettings(next);
    this.pushSettings();
  }

  // Navigation

  private openChapter(index: number, target: Target): void {
    const s = this.session;
    if (s === undefined || index < 0 || index >= s.pkg.spine.length) {
      return;
    }
    this.dismiss();
    if (index === this.chapter) {
      this.run(`InksteadReader.goTo(${JSON.stringify(JSON.stringify(target))})`);
      return;
    }
    this.chapter = index;
    this.target = target;
    try {
      this.web.loadUrl(this.chapterUrl(index));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'epub: loadUrl: %{public}s', errorText(e));
    }
  }

  private openHref(href: string, find: string | undefined): void {
    const s = this.session;
    if (s === undefined || href.length === 0) {
      return;
    }
    const index = s.spineIndex(href);
    if (index < 0) {
      return;
    }
    const fragment = fragmentOf(href);
    const target = find !== undefined ? new Target('find', find, true) :
      (fragment.length > 0 ? new Target('fragment', fragment, false) : new Target('start', '', false));
    this.openChapter(index, target);
  }

  private openHit(hit: DocHit): void {
    const runs = snippetRuns(hit.snippet);
    const match = runs.find((r: SnippetRun) => r.hit);
    this.openHref(hit.href ?? '', match === undefined ? this.query : match.text);
    if (this.bp() === Breakpoints.SM) {
      this.searchOpen = false;
    }
  }

  /** Links inside the book: footnotes and chapters open here, web links ask first. */
  private followLink(href: string, type: string): void {
    if (/^[a-z]+:/i.test(href)) {
      promptAction.showDialog(inkDialog({
        title: $r('app.string.epub_open_web_link'),
        message: href,
        buttons: [{ text: $r('app.string.open'), color: this.c().accent }, { text: $r('app.string.cancel'),
          color: this.c().onSurface }]
      })).then((r: promptAction.ShowDialogSuccessResponse) => {
        if (r.index === 0) {
          const context = getContext(this) as common.UIAbilityContext;
          context.openLink(href).catch(() => {
          });
        }
      }).catch(() => {
      });
      return;
    }
    const current = this.session?.pkg.spine[this.chapter]?.href ?? '';
    const resolved = href.startsWith('#') ? `${current}${href}` : resolveHref(dirOf(current), href);
    this.openHref(resolved, undefined);
  }

  // Highlights and notes (DOC-09)

  private highlightSelection(color: string): Highlight | undefined {
    const s = this.session;
    const sel = this.selection;
    if (s === undefined || sel === undefined) {
      return undefined;
    }
    const quote = sel.text.normalize('NFKC').trim();
    const inChapter = Number(sel.progression);
    const total = this.positionsReady && s.starts.length > 0 ?
      bookProgression(this.chapter, inChapter, s.starts) : -1;
    const h = s.addHighlight(this.chapter, quote, sel.before ?? '', sel.after ?? '', inChapter, total, color, '');
    this.dismiss();
    this.pushHighlights();
    return h;
  }

  private highlightWithNote(): void {
    const x = this.popupX;
    const y = this.popupY;
    const h = this.highlightSelection(HIGHLIGHT_COLORS[0]);
    if (h !== undefined) {
      this.editing = h;
      this.noteText = '';
      this.clearCommentConflict();
      this.editColor = h.color;
      this.popupX = x;
      this.popupY = y;
      this.popup = Popup.Highlight;
    }
  }

  private saveEdit(): void {
    const r = this.keepComment();
    if (r !== 'none' && r !== 'saved') {
      // It stays open with the text (CMT-7, CMT-8).
      if (r !== 'changed') {
        this.toast($r('app.string.comment_not_saved'));
      }
      return;
    }
    this.popup = Popup.None;
    this.clearCommentEditor();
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
      this.pushHighlights();
    } else if (r === 'changed') {
      // The editor asks: show the other text, replace it, or copy mine (CMT-8). Nothing is written until then.
      this.commentConflictNote = (this.session?.freshHighlight(h) ?? h).note;
    }
    return r;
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
      this.pushHighlights();
      this.popup = Popup.None;
      this.clearCommentEditor();
    } else if (r === 'changed') {
      this.commentConflictNote = (this.session?.freshHighlight(h) ?? h).note;
    } else {
      this.toast($r('app.string.comment_not_saved'));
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

  private deleteHighlight(): void {
    const h = this.editing;
    if (h !== undefined) {
      this.session?.deleteHighlight(h.id);
      this.pushHighlights();
    }
    // Deleted: its text isn't kept.
    this.editing = undefined;
    this.dismiss();
  }

  /** DOC-10 step 9: in an EPUB the excerpt is the quote with a link to the book. */
  private clipSelection(): void {
    const sel = this.selection;
    const s = this.session;
    this.dismiss();
    if (sel === undefined || s === undefined) {
      return;
    }
    try {
      const api = LibraryApi.of(getContext(this));
      const parent = parentOf(this.docPath);
      const title = excerptNoteTitle(this.docPath);
      let notePath = joinPath(parent, `${title}.md`);
      if (api.find(notePath) === undefined) {
        notePath = api.createNote(parent, title).path;
      }
      const note = s.library().openNote(notePath);
      const quote = sel.text.replace(/\s+/g, ' ').trim();
      const text = note.text();
      const sep = text.length === 0 || text.endsWith('\n\n') ? '' : (text.endsWith('\n') ? '\n' : '\n\n');
      note.setText(`${text}${sep}> ${quote}\n> Source: [[${fileNameOf(this.docPath)}]]\n`);
      note.save();
      bumpLibrary();
      promptAction.showDialog(inkDialog({
        message: $r('app.string.doc_excerpt_added'),
        buttons: [{ text: $r('app.string.doc_open_note'), color: this.c().accent }, { text: $r('app.string.done'),
          color: this.c().onSurface }]
      })).then((r: promptAction.ShowDialogSuccessResponse) => {
        if (r.index === 0) {
          this.onOpenNote(notePath);
        }
      }).catch(() => {
      });
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'epub clip failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private copyText(text: string): void {
    if (text.length === 0) {
      return;
    }
    pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)).then(() => {
      this.toast($r('app.string.doc_copied'));
    }).catch(() => {
    });
  }

  private dismiss(): void {
    if (this.popup === Popup.Selection) {
      this.run('InksteadReader.clearSelection()');
    }
    if (this.popup === Popup.Highlight) {
      // A new chapter or another popup: the comment's text is saved first, or kept (CMT-7).
      this.leaveComment();
    }
    this.popup = Popup.None;
    this.selection = undefined;
    this.clearCommentEditor();
  }

  // Helpers

  private bookProgress(): number {
    const s = this.session;
    if (s === undefined) {
      return 0;
    }
    if (this.positionsReady && s.starts.length > 0) {
      return bookProgression(this.chapter, this.inChapter, s.starts);
    }
    const n = Math.max(1, s.pkg.spine.length);
    return Math.min(1, (this.chapter + this.inChapter) / n);
  }

  /** "Page 112 of 340 · 33%" once positions are known, else the chapter page. */
  private progressText(): ResourceStr {
    const s = this.session;
    if (s !== undefined && this.positionsReady && s.starts.length > 0) {
      const parts = progressParts(this.chapter, this.inChapter, s.starts);
      return $r('app.string.reader_epub_progress', parts[0], parts[1], `${parts[2]} %`,
        this.durationText(minutesLeft(parts[0], parts[1])));
    }
    return $r('app.string.epub_progress_chapter', this.chapterPage + 1, this.chapterPages);
  }

  /** Where the book stands, 0 to 1, for the progress bar. */
  private bookFraction(): number {
    const s = this.session;
    if (s === undefined || !this.positionsReady || s.starts.length === 0) {
      return 0;
    }
    return Math.max(0, Math.min(1, progressParts(this.chapter, this.inChapter, s.starts)[2] / 100));
  }

  /** "2 h 10 min" or "14 min". */
  private durationText(minutes: number): string {
    const h = Math.floor(minutes / 60);
    const m = minutes % 60;
    const ctx = getContext(this);
    try {
      return h > 0 ? ctx.resourceManager.getStringByNameSync('reader_hours_minutes', h, m) :
        ctx.resourceManager.getStringByNameSync('reader_minutes', m);
    } catch (e) {
      return h > 0 ? `${h} h ${m} min` : `${m} min`;
    }
  }

  /** "7 · The pendulum clock": the chapter's number before its name. */
  private chapterLine(): string {
    const s = this.session;
    if (s === undefined || !this.loaded) {
      return '';
    }
    const name = this.chapterTitle(s.pkg.spine[this.chapter]?.href ?? '');
    if (name.length === 0 || /^\d/.test(name)) {
      return name;
    }
    const n = s.toc.findIndex((e: OutlineEntry) => Number(e.level) === 0 &&
      s.spineIndex(e.href ?? '') === this.chapter);
    return n >= 0 ? `${n + 1} · ${name}` : name;
  }

  /** The bookmark title of the place on screen: chapter and percent, so places in one chapter differ. */
  private placeTitle(): string {
    const s = this.session;
    const pct = s !== undefined && this.positionsReady && s.starts.length > 0 ?
      progressParts(this.chapter, this.inChapter, s.starts)[2] : 0;
    return `${this.chapterLine()} · ${pct}%`;
  }

  private placeHref(): string {
    return this.session?.pkg.spine[this.chapter]?.href ?? '';
  }

  private placeBookmarked(): boolean {
    const href = this.placeHref();
    const title = this.placeTitle();
    return this.bookmarks.some((b: DocBookmark) => (b.href ?? '') === href && b.title === title);
  }

  private toggleBookmark(): void {
    const s = this.session;
    if (s === undefined) {
      return;
    }
    s.toggleBookmark(this.placeHref(), this.placeTitle());
    this.bookmarks = s.bookmarks();
  }

  private chapterTitle(href: string): string {
    const s = this.session;
    if (s === undefined) {
      return '';
    }
    const index = s.spineIndex(href);
    for (const e of s.toc) {
      if (s.spineIndex(e.href ?? '') === index && index >= 0) {
        return e.title;
      }
    }
    return fileNameOf(stripFragment(href));
  }

  private optionLabel(v: string): ResourceStr {
    switch (v) {
      case 'auto':
        return $r('app.string.epub_theme_auto');
      case 'light':
        return $r('app.string.epub_theme_light');
      case 'sepia':
        return $r('app.string.epub_theme_sepia');
      case 'dark':
        return $r('app.string.epub_theme_dark');
      case 'black':
        return $r('app.string.epub_theme_black');
      case 'publisher':
        return $r('app.string.epub_font_publisher');
      case 'serif':
        return $r('app.string.epub_font_serif');
      case 'sans':
        return $r('app.string.epub_font_sans');
      case 'dyslexic':
        return $r('app.string.epub_font_dyslexic');
      case 'arabic':
        return $r('app.string.reader_font_arabic');
      case '0':
        return $r('app.string.epub_font_publisher');
      case 'narrow':
        return $r('app.string.epub_margins_narrow');
      case 'normal':
        return $r('app.string.epub_margins_normal');
      case 'wide':
        return $r('app.string.epub_margins_wide');
      default:
        return v;
    }
  }

  private toggleSidebar(): void {
    if (this.usesPanel()) {
      this.sidebarOpen = !this.sidebarOpen;
    } else {
      this.sidebarSheet = true;
    }
  }

  private barActive(id: string): boolean {
    if (id === 'epubSidebar') {
      return this.sidebarOpen && this.usesPanel();
    }
    if (id === 'epubText') {
      return this.textPanel;
    }
    if (id === 'epubBookmark') {
      return this.placeBookmarked();
    }
    return id === 'epubSearch' && this.searchOpen;
  }

  private usesPanel(): boolean {
    return this.bp() !== Breakpoints.SM;
  }

  private close(): void {
    this.session?.save();
    this.onClose();
  }

  /** The chapter on screen, for a new heading's title. */
  private chapterTitleNow(): string {
    const href = (this.session?.pkg.spine[this.chapter]?.href ?? '').split('#')[0];
    const toc = this.session?.toc ?? [];
    const e = toc.find((x: OutlineEntry) => (x.href ?? '').split('#')[0] === href);
    return e !== undefined ? e.title : this.title;
  }

  private toast(message: ResourceStr): void {
    try {
      inkToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      // Best effort.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
