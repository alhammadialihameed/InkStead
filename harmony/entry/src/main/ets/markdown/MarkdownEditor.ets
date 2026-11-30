// SPDX-License-Identifier: GPL-3.0-or-later

import { WindowSync } from '../common/WindowSync';
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { resourceManager } from '@kit.LocalizationKit';
import { KeyboardAvoidMode, LengthMetrics, promptAction } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  CalloutType,
  GraphNode,
  CardMark,
  LibraryItem,
  MdSpan,
  NoteVersion,
  NaturalDate,
  NoteProperty,
  TaskFields,
  TemplateResult,
  AiPassage,
  AiViewCopy,
  LinkRef,
  ParagraphChange,
  WebRefresh
} from 'libinkstead_ohos.so';
import { AppSettings, NoteView } from '../common/AppSettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { boxOf, FoldState } from '../common/Folds';
import { FoldRect } from 'inkdesign';
import { edges, firstStrongIsRtl, folderOf, isolate } from '../common/Format';
import { lastSegment } from '../common/TextUtil';
import { InkIcon } from '../components/InkIcon';
import { NamePrompt, UndoBar } from '../components/Overlays';
import { CardsFromNoteSheet } from '../study/CardsFromNoteSheet';
import { deckFilesOf, deckForFolder, folderOfPath } from '../study/CardDecks';
import { ReadingFont } from '../design/ReadingFont';
import { appLibrary, errorText, libraryRootPath, markdownHtml, markdownSpans, noteProperties } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { SyncCenter } from '../core/SyncCenter';
import { concerns, shiftCaret } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { NoteGraphView } from '../graph/NoteGraphView';
import { DEFAULT_COLOR_MODE, inkColors, isDarkMode } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { InkMotion } from '../design/Motion';
import {
  activeRangeAt,
  ActiveRange,
  EditorMode,
  LineEdit,
  LinkQuery,
  linkUrl,
  openLinkQuery,
  OutlineEntry,
  outlineOf,
  propertyText,
  RunStyle,
  StyleRun,
  styleRuns,
  togglePrefix,
  wikiTarget,
  wrapSelection
} from './MdRuns';
import { NoteInfo, NoteStats, noteStats } from './NoteInfo';
import { NoteSession } from './NoteSession';
import { parseReadingLink, ReadingLink, readingDocument } from './ReadingPage';
import { deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import { text as graphicsText } from '@kit.ArkGraphics2D';
import { util } from '@kit.ArkTS';
import { setStubCodeTheme } from '../core/StubMarkdown';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { Knowledge, parseNaturalDate } from '../knowledge/KnowledgeCore';
import { KnowledgeKeys, setSettingBool, settingBool, settingString } from '../knowledge/KnowledgeSettings';
import { TemplatePicker } from '../knowledge/TemplatePicker';
import { formatMoment, isoOfMs, langOf, msOf, shortDateLabel } from '../knowledge/Dates';
import {
  diffText,
  isChecklist,
  lineBounds,
  lineOfOffset,
  setFrontmatterLine,
  setFrontmatterValue,
  TextChange,
  toggleChecklistLine
} from '../knowledge/TextEdits';
import { PresentationView } from '../slides/PresentationView';
import { TaskDatePicker } from '../tasks/TaskDatePicker';
import { formatFields, parseTaskLine, ParsedTask, rewriteTaskLine, toggleTaskLine } from '../tasks/TaskLine';
import { blockSource, OffsetMap } from './BlockModel';
import { blockPicture } from './BlockPictures';
import { BUILTIN_CALLOUTS, calloutSnippet, calloutsShown, EMBED_START } from './Callouts';
import { InkBlockHost, InkBlockRequest } from './InkBlockHost';
import { LiveBlocks, PictureJob } from './LiveBlocks';
import { collectJobs, fillRendered, mermaidTheme } from './RenderJobs';
import { applyTextStyle, currentTextStyle, MdEditorMode, SimpleTextStyle } from './EditorMode';
import { EditorModeSheet, SimpleBar } from './SimpleEditor';
import { RenderHost } from './RenderHost';
import { RenderedPicture, RenderService } from './RenderService';
import { aiIsOn, aiOf, cardsFromNoteShows, noteViewsShow } from '../ai/AiDevice';
import { NoteViewsPanel } from '../ai/NoteViews';
import {
  closeSide, keepSide, NoteSide, openSide, sheetGone, sheetOver, SIDE_CARDS, SIDE_INFO, SIDE_LISTEN, SIDE_VIEWS,
  toggleSide
} from './NoteSide';
import { ListenPanel } from '../listen/ListenPanel';
import { insertBlock, insertOffset, offsetOfLine, targetOf, SourceTarget } from '../ai/AiModel';
import { AiPanel } from '../ai/AiPanel';
import { HistoryPanel, versionMoment } from '../history/HistoryPanel';
import { HistoryApi } from '../history/HistoryLogic';
import { CollabCenter } from '../collab/CollabCenter';
import { lineAt } from '../collab/CollabModel';
import { fragmentSvg } from '../canvas/CanvasBridge';
import { copyDropped, DropContent, imageDragData, readDrop, svgToPng } from '../workspace/PaneDrop';
import { PeerAvatars } from '../collab/PeerAvatars';
import { Box, caretBox, caretRectInVp, caretsOf, LayoutOrigin, marksKey, marksOf, originFrom, originWithoutScroll,
  paintMarks, PEER_CARETS_API, PeerCaret, PeerMark } from './PeerCarets';
import { Announcer } from '../common/Accessibility';
import { cardMarkInfo, cardMarkLine, noteCardMarks } from '../study/CardMarks';
import { Study } from '../study/StudyCore';
import {
  ComfortTintLayer,
  inkCover,
  inkMenu,
  inkSheet,
  inkToast
} from '../design/SheetStyle';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { parseDate, statusColors } from '../knowledge/Flow3Logic';
import { cleanTag, PropChip, propertyChips, withTag } from './PropertyLine';
import { LineChip } from './LiveBlocks';
import {
  changeRows,
  moreChanges,
  sideText,
  webNoteFailureOf,
  webNoteSource,
  webProperty
} from '../document/WebNoteModel';
import { WebNoteSaver } from '../document/WebNoteSaver';
import { imageEmbedAt } from './NoteImages';
import { aiTextMenu } from '../ai/AiTextMenu';
import { SelectionTool } from '../selection/SelectionText';
import { SelectionTextMenu, SelectionToolsPresenter } from '../selection/SelectionTools';
import { selectionToolsOf } from '../selection/SelectionActions';
import { CatalogFonts } from '../canvas/CatalogFonts';
import { FontOption, normalizedFont, noteFontFamily, noteFontOf, optionFor, previewWords } from '../fonts/FontChoices';
import { fontMenuOptions, MoreFontsSheet } from '../fonts/FontSheets';
import {
  InkBanner,
  InkBannerKind,
  InkButton,
  InkButtonVariant,
  InkFormatBar,
  InkSelection,
  InkFormatSeparator,
  InkFormatTool,
  InkToolbarButton,
  inkPanelShadow
} from 'inkdesign';
import { saveAsTemplate, templateName } from '../knowledge/SaveAsTemplate';
import { dataviewBase } from '../knowledge/DataviewBase';
import { asksSlideSplit, hasSlideBreaks, SlideSplitChoice, splitSlides } from '../slides/SlideSplit';
import { SlideSplitSheet } from '../slides/SlideSplitSheet';
import { PLAIN_DATES, plainDateText } from '../tasks/PlainDate';

const RESTYLE_DELAY_MS = 150;
/** After a change in the library, before looking whether the note's file is gone (a rename may be under way). */
const FILE_GONE_DELAY_MS = 700;
/** AppStorage key: the next note opened shows its graph (set when opened from the graph). */
const GRAPH_FOLLOWS = 'inkstead.graphFollows';
const INFO_WIDTH = 320;
/** AUD-23: Note views beside the text, as Android's 380 dp. */
const VIEWS_WIDTH = 380;
/** AUD-26: Listen beside the text, as the notebook's. */
const LISTEN_WIDTH = 360;
/** LRN-16: Make cards from this note beside the text, as the notebook's. */
const CARDS_WIDTH = 400;
/** Copy to notes: how long its Undo stays (it goes at the next edit too). */
const COPY_UNDO_MS = 6000;
const READABLE_WIDTH = 720;
const PICKER_LIMIT = 8;
const HIDDEN_COLOR = '#00000000'; // ink-content: transparent: hides the Markdown marks while reading
const REFOLD_DELAY_MS = 60;
/** Simple (#184): no line is the cursor's, so every mark stays hidden. */
const NO_ACTIVE_LINE: ActiveRange = new ActiveRange(-2, -2);
/** How often other people's carets are placed again while shown (the editor reports no scroll). */
const PEER_CARETS_TICK_MS = 120;
/** How often the people here are read again while their carets show (to drop those who left). */
const PEERS_CHECK_MS = 5000;
/** The first API level whose editor tells where it draws its own caret. */
const CARET_RECT_API = 18;

let katexCssCache: string | undefined = undefined;

/**
 * KaTeX's stylesheet for the reading view, read once from the packaged vendor copy with its font
 * URLs pointed at the rawfile folder; '' when the render assets are not packaged.
 */
function katexCss(): string {
  if (katexCssCache !== undefined) {
    return katexCssCache;
  }
  let css = '';
  try {
    const mgr: resourceManager.ResourceManager = getContext().resourceManager;
    const bytes = mgr.getRawFileContentSync('render/vendor/katex/katex.min.css');
    const out = util.TextDecoder.create('utf-8').decodeToString(bytes);
    css = out.replace(/url\((['"]?)fonts\//g, 'url($1resource://rawfile/render/vendor/katex/fonts/');
  } catch (e) {
    css = '';
  }
  katexCssCache = css;
  return css;
}

@Builder
function noInkEditor(req: InkBlockRequest) {
  Column() {
  }
}

const NO_INK_EDITOR: WrappedBuilder<[InkBlockRequest]> = wrapBuilder(noInkEditor);

/** An entry of the Insert menu (MD-13 to MD-17). */
class InsertAction {
  id: string;
  label: Resource;

  constructor(id: string, label: Resource) {
    this.id = id;
    this.label = label;
  }
}

const INSERT_ACTIONS: InsertAction[] = [
  new InsertAction('table', $r('app.string.canvas_insert_table')),
  new InsertAction('math', $r('app.string.insert_math_block')),
  new InsertAction('mermaid', $r('app.string.kn_insert_diagram')),
  new InsertAction('codeblock', $r('app.string.kn_insert_code')),
  new InsertAction('columns', $r('app.string.kn_insert_columns')),
  new InsertAction('embed', $r('app.string.okr3_embed')),
  new InsertAction('template', $r('app.string.kn_insert_template')),
  new InsertAction('date', $r('app.string.kn_insert_today'))
];

/** A button of the formatting bar. */
class FormatAction {
  id: string;
  label: string;
  hint: Resource;

  constructor(id: string, label: string, hint: Resource) {
    this.id = id;
    this.label = label;
    this.hint = hint;
  }
}

/** The text group of the formatting bar (flow 3); the heading shows the line's level. */
const FORMAT_ACTIONS: FormatAction[] = [
  new FormatAction('bold', 'B', $r('app.string.fmt_bold')),
  new FormatAction('italic', 'I', $r('app.string.fmt_italic')),
  new FormatAction('wikilink', '[[ ]]', $r('app.string.fmt_wikilink'))
];

/** The formats under "More formatting" at the end of the bar. */
const MORE_FORMATS: FormatAction[] = [
  new FormatAction('strike', 'S', $r('app.string.fmt_strike')),
  new FormatAction('highlight', '==', $r('app.string.fmt_highlight')),
  new FormatAction('code', '`', $r('app.string.fmt_code')),
  new FormatAction('link', '( )', $r('app.string.fmt_link')),
  new FormatAction('numbered', '1.', $r('app.string.fmt_numbered'))
];

/** A picked photo's name without its extension ("IMG_2041"), for the copy next to the note. */
function pickedName(uri: string): string {
  let name = uri.substring(uri.lastIndexOf('/') + 1);
  try {
    name = decodeURIComponent(name);
  } catch (e) {
    // Keep it as it is.
  }
  const dot = name.lastIndexOf('.');
  const base = (dot > 0 ? name.substring(0, dot) : name).replace(/[\\/:*?"<>|#\[\]]/g, ' ').trim();
  return base.length > 0 ? base : `Image ${Date.now()}`;
}

/** The level of a heading line ("## A" is 2), 0 for any other line. */
function headingLevelOf(line: string): number {
  let n = 0;
  while (n < line.length && line.charAt(n) === '#') {
    n++;
  }
  return n >= 1 && n <= 6 && line.charAt(n) === ' ' ? n : 0;
}

/**
 * The Markdown editor (MD-01, flow 3 prototype): source and live views on a RichEditor styled
 * from the core's markdown_spans, and a reading view in a Web component from markdown_html.
 * Wikilinks open or create notes, `[[` opens a note picker, the info panel shows properties,
 * the outline, backlinks and unlinked mentions.
 */
@Component
export struct MarkdownEditor {
  @StorageProp('inkstead.colorMode') @Watch('onLook') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.rtl') @Watch('onLook') layoutRtl: boolean = false;
  @LocalStorageProp('inkstead.breakpoint') @Watch('keepInfo') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  /**
   * HDS component-level breakpoint from the workspace: the pane's own (each side of a split view, sm in the floating
   * window). '' outside a split, where the window's holds. Read both through bp().
   */
  @Prop @Watch('keepInfo') paneBreakpoint: string = '';
  // Folds (docs/design-system/folds.md): the creases that split the window, in window vp.
  @StorageProp('inkstead.folds') foldsJson: string = '';
  /** Callout › Foldable, for the next callout inserted. */
  @State calloutFoldable: boolean = false;
  /** The editor in window vp, the row the format bar is centered in, and the bar's width. */
  @State editorBox: FoldRect = { left: 0, top: 0, right: 0, bottom: 0 };
  @State formatRowBox: FoldRect = { left: 0, top: 0, right: 0, bottom: 0 };
  @State formatBarW: number = 0;
  @StorageProp('inkstead.backgroundAt') @Watch('onBackground') backgroundAt: number = 0;
  @StorageProp('inkstead.libraryVersion') @Watch('onLibraryChange') libraryVersion: number = 0;
  /** Back in front: the file may have gone while Inkstead was away (Files, another app, a sync). */
  @StorageProp('inkstead.foregroundAt') @Watch('checkFileSoon') foregroundAt: number = 0;
  /** The note's card blocks (LRN-03), read again after each save. */
  @State cardMarks: CardMark[] = [];
  // M8: Follow (SYN-26); the authors legend is read again when the text synced.
  @StorageProp('inkstead.presenceVersion') @Watch('onFollow') presenceVersion: number = 0;
  @State private authorsVersion: number = 0;
  private followedTop: number = -1;
  @Prop @Watch('onPathChange') notePath: string = '';
  /** Line to put the cursor on after opening (from search), or -1. */
  @Prop initialLine: number = -1;
  onClose: () => void = () => {
  };
  onOpenNote: (path: string, line: number) => void = () => {
  };
  onOpenTag: (tag: string) => void = () => {
  };
  /** Study now from Make cards from this note: the library's Study place. Unset where the note opens alone (the
   * capture while the app is locked), and then Make cards from this note isn't offered. */
  onOpenStudy?: () => void = undefined;
  onRenamed: (path: string) => void = () => {
  };

  @State mode: NoteView = 'live';
  /** #184: Simple (the default) or Advanced; Simple always shows the live view, without marks. */
  @State editorMode: MdEditorMode = 'simple';
  @State modeSheet: boolean = false;
  /** UI-27: the note's font menu's rows, and More fonts. */
  @State noteFontRows: FontOption[] = [];
  @State moreFontsSheet: boolean = false;
  /** UI-27: the note's `font` property ('' without one: the reading font). */
  @State noteFont: string = '';
  @State simpleStyle: SimpleTextStyle = 'body';
  @State title: string = '';
  @State contextLine: string = '';
  @State loaded: boolean = false;
  @State canUndo: boolean = false;
  @State canRedo: boolean = false;
  @State infoOpen: boolean = false;
  @State infoSheet: boolean = false;
  /** AUD-23: Note views beside the text (wide) or in a sheet; they share the place beside the text with Note info. */
  @State viewsOpen: boolean = false;
  @State viewsSheet: boolean = false;
  /** AUD-26 (f5-m12, as Apple #873 and Android #915): Listen beside the text or in a sheet, from More or a view. */
  @State listenOpen: boolean = false;
  @State listenSheet: boolean = false;
  /** A view read aloud (from the Views panel), with its name; '' to read the note. */
  @State listenMarkdown: string = '';
  @State listenView: string = '';
  /** Bumped on every Listen, so the panel starts again on what it is given. */
  @State listenCount: number = 0;
  /** LRN-16 (f6-m12 "Cards from this note", as Apple #873 and Android #915): beside the text or a sheet. */
  @State cardsOpen: boolean = false;
  @State cardsSheet: boolean = false;
  private cardsDecks: string[] = [];
  private cardsNames: Map<string, string> = new Map<string, string>();
  private cardsDeck: string = '';
  /** What the cards are made from: this note, or one of its views (LRN-16 from a note view). */
  private cardsSource: string = '';
  /** Copy to notes put a view at the end of the note: "Key points copied to the note." with Undo; '' when gone. */
  @State copyUndoText: string = '';
  private copyUndoTimer: number = -1;
  /** AI and its Note views switch are on, with an engine to make views. */
  @State viewsShown: boolean = false;
  @State props: NoteProperty[] = [];
  /** Flow 3: the properties as chips under the title. */
  @State chipItems: PropChip[] = [];
  /** When the note was made (Note info), 0 when unknown. */
  @State createdMs: number = 0;
  /** Flow 3 M7: Note info's Details show Words, Created and Modified. */
  @State modifiedMs: number = 0;
  /** Flow 3 M9: "/" typed at a line start opens Insert; where that "/" is, until a block replaces it. */
  @State slashMenuShown: boolean = false;
  private slashAt: number = -1;
  @State outlineEntries: OutlineEntry[] = [];
  @State infoStats: NoteStats = new NoteStats();
  @State pickerItems: LibraryItem[] = [];
  @State pickerQuery: string = '';
  @State pickerOpen: boolean = false;
  @State renaming: boolean = false;
  // M6: rich blocks, templates, tasks, slides and handwriting blocks.
  @State caretInCode: boolean = false;
  @State caretTask: boolean = false;
  /** M9: the file of the image embedded at the caret, to drag out of the note; '' when none. */
  @State caretImage: string = '';
  /** The level of the heading on the caret's line, 0 when it is no heading. */
  @State headingLevel: number = 0;
  @State dateHint: string = '';
  @State templateSheet: boolean = false;
  @State dateSheet: boolean = false;
  @State dateFields: TaskFields = { priority: 0 };
  @State presenting: boolean = false;
  /** Flow 3 (owner-kept rows): the question before presenting, and what the presentation gets. */
  @State splitSheet: boolean = false;
  @State presentText: string = '';
  @State presentWhole: boolean = false;
  /** The note's file is gone (`3:md-file-gone`): nothing is saved until Save again or Close. */
  @State fileGone: boolean = false;
  private goneTimer: number = -1;
  /** Block options: the base a Dataview query at the caret would make ('' for none), and line numbers in code. */
  @State caretBase: string = '';
  @State codeNumbers: boolean = false;
  @State inkSheet: boolean = false;
  @State inkRequest: InkBlockRequest = new InkBlockRequest('', '', '', 0);
  /** M5: the AI panel (AUD-16, AUD-17), 'summary' or 'ask'. */
  @State aiSheet: boolean = false;
  // M8: version history (ORG-12).
  @State historySheet: boolean = false;
  /**
   * DOC-16 (f4-m12 "Web page as a note", "Refresh from the web"): the page a note was saved from ('' for other notes),
   * a refresh under way, and "The page changed" with the paragraphs that differ and the page's text now.
   */
  @State webSource: string = '';
  @State webRefreshing: boolean = false;
  @State webChangesSheet: boolean = false;
  /** "N paragraphs differ", from the core's merge. */
  @State webDiffer: number = 0;
  /** The core's "− old / + new" rows (at most 100). */
  @State webRows: ParagraphChange[] = [];
  /** The `saved:` date of the note as shown ("16 Nov"), '' when it has none. */
  @State webSavedOn: string = '';
  /** The note's text with the page's changes merged in (the core's), for "Update the note". */
  private webMerged: string = '';
  // M9: the local graph (MD-22), on its own tab of the info panel and full screen.
  @State infoTab: string = 'info';
  @State graphCover: boolean = false;
  @State aiMode: string = 'summary';

  private session: NoteSession = new NoteSession();
  private rich: RichEditorStyledStringController = new RichEditorStyledStringController();
  /** The text menu: the system's, with Look up, Translate and Search the web (UI-28). */
  private textMenu: EditMenuOptions = aiTextMenu();
  private web: webview.WebviewController = new webview.WebviewController();
  private richReady: boolean = false;
  private webReady: boolean = false;
  private spans: MdSpan[] = [];
  private active: ActiveRange = new ActiveRange(0, 0);
  private restyleTimer: number = -1;
  private applying: boolean = false;
  private linkQuery: LinkQuery | undefined = undefined;
  /** Where the link starts whose picker was cancelled, or -1. */
  private pickerDismissedAt: number = -1;
  /** Caret to restore when the editor is rebuilt after a view change, or -1. */
  private resumeCaret: number = -1;
  private remoteListener: number = -1;
  private windowListener: number = -1;
  private live: LiveBlocks = new LiveBlocks();
  private renderListener: number = -1;
  private refoldTimer: number = -1;
  private snapshotting: boolean = false;
  private pictureJobs: PictureJob[] = [];
  private readingTimer: number = -1;
  private pendingDate: NaturalDate | undefined = undefined;
  private pendingDateLine: number = -1;
  private inkWrapped: WrappedBuilder<[InkBlockRequest]> = NO_INK_EDITOR;
  // M8: other people's cursors over the editor, from its text layout (API 14).
  private caretsOn: boolean = deviceInfo.sdkApiVersion >= PEER_CARETS_API;
  private caretLayer: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private caretLayerReady: boolean = false;
  private caretLayerW: number = 0;
  private caretLayerH: number = 0;
  private caretKey: string = '';
  private caretTimer: number = -1;
  private caretSoon: number = -1;
  private peersCheckedAt: number = 0;

  /** The breakpoint this editor lays itself out by: its pane's, or its window's. */
  private bp(): string {
    return Breakpoints.effective(this.paneBreakpoint, this.breakpoint);
  }

  aboutToAppear(): void {
    this.session.onSaved = () => Announcer.saved(getContext(this));
    this.session.onFileGone = () => {
      this.fileGone = true;
    };
    this.codeNumbers = settingBool(appLibrary(getContext(this)), KnowledgeKeys.MD_LINE_NUMBERS, false);
    this.textMenu = new SelectionTextMenu(
      (text: string) => selectionToolsOf(appLibrary(getContext(this)), this.session.path, text, 'markdown'),
      () => this.shownSelection(),
      (start: number, end: number) => this.shownText(start, end),
      (tool: SelectionTool, text: string) => this.selectionTool(tool, text)).options();
    this.live.onChip = (index: number) => this.tapChip(index);
    try {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'keyboard avoid mode: %{public}s', errorText(e));
    }
    // UI-27: the fonts this library keeps, registered, so a note in one of them draws in it.
    this.noteFontRows = fontMenuOptions(getContext(this), this.getUIContext());
    this.load();
    this.loadCardMarks();
    this.remoteListener = SyncCenter.addDocumentListener((path: string) => this.onRemoteChange(path));
    // M9: the same note typed into in another window.
    this.windowListener = WindowSync.add((path: string, from: number) => {
      if (from !== this.session.token) {
        this.onRemoteChange(path);
      }
    });
    this.renderListener = RenderService.shared().addListener((key: string) => this.onRendered(key));
  }

  aboutToDisappear(): void {
    clearTimeout(this.copyUndoTimer);
    SyncCenter.removeDocumentListener(this.remoteListener);
    WindowSync.remove(this.windowListener);
    // M8: others no longer see this device in the note.
    CollabCenter.view(null, null);
    RenderService.shared().removeListener(this.renderListener);
    RenderService.shared().clearQueue();
    clearTimeout(this.restyleTimer);
    clearTimeout(this.refoldTimer);
    clearTimeout(this.readingTimer);
    clearTimeout(this.goneTimer);
    clearInterval(this.caretTimer);
    clearTimeout(this.caretSoon);
    this.session.close();
    this.checkpoint(this.session.path);
    this.nameFromHeading(this.session.path);
    try {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
    } catch (e) {
      // Nothing to restore.
    }
  }

  onPathChange(): void {
    if (this.notePath !== this.session.path) {
      this.load();
    }
  }

  onBackground(): void {
    this.session.saveNow();
  }

  onLook(): void {
    this.live.reset();
    this.live.dark = this.isDark();
    this.refresh(false);
  }

  private load(): void {
    const lib = appLibrary(getContext(this));
    this.loaded = this.session.open(lib, this.notePath);
    clearTimeout(this.goneTimer);
    this.fileGone = false;
    this.viewsShown = noteViewsShow(aiOf(lib));
    this.title = this.session.title;
    this.contextLine = folderOf(this.session.path);
    try {
      const item = LibraryApi.of(getContext(this)).item(this.session.path);
      this.createdMs = item.createdMs;
      this.modifiedMs = item.modifiedMs;
    } catch (e) {
      this.createdMs = 0;
      this.modifiedMs = 0;
    }
    this.editorMode = AppSettings.editorModes().openMode(this.notePath);
    this.mode = this.editorMode === 'simple' ? 'live' : AppSettings.viewFor(this.notePath);
    this.pickerOpen = false;
    this.resumeCaret = -1;
    this.live.attach(Knowledge.of(getContext(this)), this.session.path);
    this.live.dark = this.isDark();
    LibraryApi.of(getContext(this)).markOpened(this.notePath);
    SyncCenter.setPosition(this.session.path, undefined);
    // M8: other people in a shared library see who has the note open, and where the cursor is.
    CollabCenter.view(this.session.path, null);
    this.refresh(true);
    // A note opened from the graph shows its graph too.
    if (AppStorage.get<boolean>(GRAPH_FOLLOWS) === true) {
      AppStorage.setOrCreate<boolean>(GRAPH_FOLLOWS, false);
      this.infoTab = 'graph';
      if (this.usesSidePanel()) {
        this.infoOpen = true;
      } else {
        this.infoSheet = true;
      }
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // The hidden render page of formulas and diagrams (Q-MD-3), behind everything.
      RenderHost({ dark: this.isDark() })
        .position({ x: 0, y: 0 })
      Column() {
        this.titleBar()
        Divider().color(this.c().outline)
        if (this.fileGone) {
          this.fileGoneBanner()
        }
        // M8: who else has this note open, and on which line.
        PeerAvatars({
          item: this.notePath,
          lineOf: (offset: number): number => lineAt(this.session.text, offset),
          textVersion: this.authorsVersion
        })
        Row() {
          Column() {
            if (!this.loaded) {
              Text($r('app.string.note_open_failed'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurfaceMuted)
                .width('100%')
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
            } else {
              // Flow 3: in the live view the chips sit in the text under the title; the reading view
              // (and a live view that draws no blocks) shows them above.
              if (this.chipItems.length > 0 && this.editorMode === 'advanced' &&
                (this.mode === 'reading' || (this.mode === 'live' && !this.live.enabled))) {
                this.chipRow()
              }
              if (this.mode === 'reading') {
                this.readingView()
                if (this.webSource.length > 0) {
                  this.webNoteBar()
                }
              } else {
                this.textEditor()
                if (this.webSource.length > 0 && !this.pickerOpen) {
                  this.webNoteBar()
                }
                if (this.pickerOpen) {
                  // Link suggestions: a bar (design/motion.md).
                  Column() {
                    this.linkPicker()
                  }
                  .transition(InkMotion.slide(TransitionEdge.BOTTOM, Motion.bar))
                }
                if (this.editorMode === 'simple') {
                  this.simpleBar()
                } else {
                  this.formatBar()
                }
              }
            }
          }
          .layoutWeight(1)
          .height('100%')

          if (this.usesSidePanel() && this.infoOpen) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.infoPanel()
            }
            .width(INFO_WIDTH)
            .height('100%')
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }
          if (this.usesSidePanel() && this.viewsOpen) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.viewsPanel()
            }
            .width(VIEWS_WIDTH)
            .height('100%')
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }
          if (this.usesSidePanel() && this.cardsOpen) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.cardsBody()
            }
            .width(CARDS_WIDTH)
            .height('100%')
            .backgroundColor(this.c().surface)
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }
          if (this.usesSidePanel() && this.listenOpen) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.listenBody()
            }
            .width(LISTEN_WIDTH)
            .height('100%')
            .backgroundColor(this.c().surface)
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surface)
      .bindSheet($$this.infoSheet, this.infoPanel(), inkSheet({
        height: SheetSize.LARGE,
        onDisappear: () => {
          this.infoSheet = false;
        }
      }))
      .bindSheet(this.viewsSheet, this.viewsPanel(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.setSide(sheetGone(this.side(), SIDE_VIEWS, this.usesSidePanel()));
        }
      }))
      .bindSheet(this.cardsSheet, this.cardsBody(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.setSide(sheetGone(this.side(), SIDE_CARDS, this.usesSidePanel()));
        }
      }))
      .bindSheet(this.listenSheet, this.listenBody(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          // Listen from the Views panel is a sheet on any pane: a swipe closes it whatever the width.
          this.setSide(sheetGone(this.side(), SIDE_LISTEN, this.usesSidePanel() && !this.viewsOpen));
        }
      }))
      .bindSheet($$this.templateSheet, this.templateSheetContent(), inkSheet({
        height: SheetSize.MEDIUM,
        title: { title: $r('app.string.kn_insert_template') },
        onDisappear: () => {
          this.templateSheet = false;
        }
      }))
      .bindSheet($$this.dateSheet, this.dateSheetContent(), inkSheet({
        height: SheetSize.LARGE,
        onDisappear: () => {
          this.dateSheet = false;
        }
      }))
      .bindSheet($$this.inkSheet, this.inkSheetContent(), inkSheet({
        height: SheetSize.LARGE,
        onDisappear: () => {
          this.inkSheet = false;
        }
      }))
      .bindContentCover($$this.graphCover, this.graphCoverContent(), inkCover({
        modalTransition: ModalTransition.DEFAULT,
        onDisappear: () => {
          this.graphCover = false;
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
      .bindSheet($$this.moreFontsSheet, this.moreFontsContent(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        title: { title: $r('app.string.fonts_more_title') },
        onDisappear: () => {
          this.moreFontsSheet = false;
        }
      }))
      .bindSheet($$this.modeSheet, this.modeSheetContent(), inkSheet({
        height: SheetSize.MEDIUM,
        dragBar: true,
        onDisappear: () => {
          this.modeSheet = false;
        }
      }))
      .bindSheet($$this.splitSheet, this.splitSheetContent(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.splitSheet = false;
        }
      }))
      .bindSheet($$this.aiSheet, this.aiSheetContent(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.aiSheet = false;
        }
      }))
      .bindSheet($$this.webChangesSheet, this.webChangesContent(), inkSheet({
        height: SheetSize.MEDIUM,
        dragBar: true,
        title: { title: $r('app.string.web_note_changed_title') },
        onDisappear: () => {
          this.webChangesSheet = false;
        }
      }))

      if (this.presenting) {
        PresentationView({
          notePath: this.session.path,
          noteText: this.presentText,
          wholeNote: this.presentWhole,
          onClose: () => {
            this.presenting = false;
          }
        })
      }

      // Copy to notes (AUD-23, as Apple #871 and Android #914): Undo is the note's own, until the next edit.
      if (this.copyUndoText.length > 0) {
        UndoBar({
          message: this.copyUndoText,
          actionLabel: $r('app.string.undo'),
          onAction: () => {
            this.hideCopyUndo();
            this.undoRedo(true);
          }
        })
          .id('copyUndoBar')
      }

      if (this.renaming) {
        NamePrompt({
          heading: $r('app.string.rename'),
          initial: this.title,
          confirmLabel: $r('app.string.rename'),
          onDone: (name: string) => this.rename(name),
          onCancel: () => {
            this.renaming = false;
          }
        })
      }
    }
    .onAreaChange((o: Area, n: Area) => {
      this.editorBox = boxOf(n);
    })
    .width('100%')
    .height('100%')
  }

  // Title bar: back, context line and title; undo, redo, view, info, more.

  @Builder
  titleBar() {
    Row({ space: Spacing.s1 }) {
      InkToolbarButton({
        icon: IconPaths.back,
        label: $r('app.string.back'),
        directional: true,
        controlId: 'noteBack',
        onTap: () => this.close()
      })

      Column() {
        Text(this.contextLine.length > 0 ? isolate(this.contextLine) : $r('app.string.all_notes'))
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
          .onClick(() => {
            this.renaming = true;
          })
          .id('noteTitle')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ start: LengthMetrics.vp(Spacing.s2) })

      this.barButton(IconPaths.undo, $r('app.string.undo'), 'noteUndo', this.canUndo && this.mode !== 'reading',
        () => this.undoRedo(true))
      this.barButton(IconPaths.redo, $r('app.string.redo'), 'noteRedo', this.canRedo && this.mode !== 'reading',
        () => this.undoRedo(false))

      // Simple (#184) has no view switch and inserts from its own bar.
      if (this.editorMode === 'advanced' && this.wideTitleBar()) {
        this.barDivider()
        // The views on a sunken track, the open one raised (flow 3).
        Row({ space: 2 }) {
          this.viewTab($r('app.string.view_live'), 'live')
          this.viewTab($r('app.string.view_source'), 'source')
          this.viewTab($r('app.string.view_reading'), 'reading')
        }
        .padding(3)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(11)
        .keyboardShortcut('e', [ModifierKey.CTRL], () => {
          this.setMode(this.mode === 'source' ? 'live' : 'source');
        })
        .id('noteViewMenu')
      } else if (this.editorMode === 'advanced' && !this.onPhone()) {
        // Flow 3 M2: on a phone the views are under More.
        Column() {
          InkToolbarButton({
            icon: this.modeIcon(),
            label: $r('app.string.note_view'),
            controlId: 'noteViewMenu',
            hasMenu: true,
            menu: (): void => this.viewMenu()
          })
        }
        .keyboardShortcut('e', [ModifierKey.CTRL], () => {
          this.setMode(this.mode === 'source' ? 'live' : 'source');
        })
      }

      // Flow 3 M3: on a phone Insert ends the format bar instead.
      if (this.mode !== 'reading' && this.editorMode === 'advanced' && !this.onPhone()) {
        InkToolbarButton({
          icon: IconPaths.plus,
          label: $r('app.string.kn_insert'),
          controlId: 'fmt-insert',
          hasMenu: true,
          menu: (): void => this.insertMenu()
        })
      }

      if (this.cardMarks.length > 0) {
        // A card that needs a look shows its warning on its card mark in the note (InkCardMarkLook)
        // and in this menu; the bar's icon stays plain, as on Android (danger is for Delete).
        InkToolbarButton({
          icon: KIcons.cards,
          label: $r('app.string.study_note_cards'),
          controlId: 'noteCards',
          hasMenu: true,
          menu: (): void => this.cardsMenu()
        })
      }

      // AUD-23 (as Apple #871 and Android #914): Views while AI and its Note views switch are on; on a phone, in More.
      if (this.viewsShown && !this.onPhone()) {
        InkToolbarButton({
          icon: IconPaths.sparkle,
          label: $r('app.string.ai_views'),
          on: this.viewsOpen,
          controlId: 'noteViewsButton',
          onTap: () => this.toggleViews()
        })
      }

      // Note info opens beside the note: a toggle that says on or off.
      InkToolbarButton({
        icon: IconPaths.info,
        label: $r('app.string.note_info'),
        on: this.infoOpen,
        controlId: 'noteInfoButton',
        onTap: () => this.toggleInfo()
      })

      if (this.wideTitleBar()) {
        this.barDivider()
      }

      Column() {
        InkToolbarButton({
          icon: IconPaths.more,
          label: $r('app.string.more'),
          controlId: 'noteMore',
          hasMenu: true,
          menu: (): void => this.moreMenu()
        })
      }
      .keyboardShortcut('t', [ModifierKey.CTRL], () => {
        if (this.mode !== 'reading') {
          this.templateSheet = true;
        }
      })
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
  }

  /** The card blocks of the note; a tap goes to the block. */
  @Builder
  cardsMenu() {
    Menu() {
      MenuItemGroup({ header: $r('app.string.study_note_cards') }) {
        ForEach(this.cardMarks, (m: CardMark) => {
          MenuItem({
            content: cardMarkLine(this.session.text, m.line),
            labelInfo: cardMarkInfo(getContext(this), m)
          })
            .onClick(() => this.jumpTo(offsetOfLine(this.session.text, m.line)))
        }, (m: CardMark) => `${m.id}:${m.line}:${m.warning ?? ''}`)
      }
    }
  }

  onLibraryChange(): void {
    this.loadCardMarks();
    this.checkFileSoon();
  }

  checkFileSoon(): void {
    clearTimeout(this.goneTimer);
    this.goneTimer = setTimeout(() => this.checkFile(), FILE_GONE_DELAY_MS);
  }

  private checkFile(): void {
    if (!this.loaded) {
      return;
    }
    const was = this.fileGone;
    this.fileGone = this.session.fileGone();
    if (was && !this.fileGone) {
      // Back by itself (restored from the Trash, a sync): what was typed meanwhile is saved now.
      this.session.saveNow();
    }
  }

  /** File gone › Save again: the note as it is on screen, back in the library. */
  private saveNoteAgain(): void {
    const caret = this.richReady ? this.caretText() : 0;
    const before = this.session.path;
    try {
      this.session.saveAgain();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'save again failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
      return;
    }
    this.fileGone = false;
    this.spans = markdownSpans(this.session.text);
    this.refresh(false);
    if (this.richReady) {
      this.applyStyledText(Math.min(caret, this.session.text.length));
    }
    bumpLibrary();
    if (this.session.path !== before) {
      // Its name was taken meanwhile, or its folder is gone: the tab follows, as after a rename.
      this.title = this.session.title;
      this.contextLine = folderOf(this.session.path);
      this.onRenamed(this.session.path);
    }
  }

  loadCardMarks(): void {
    const path = this.session.path;
    if (path.length === 0) {
      this.cardMarks = [];
      return;
    }
    this.cardMarks = noteCardMarks(() => Study.of(getContext(this)).cardMarks(path));
  }

  @Builder
  barButton(icon: string, label: Resource, id: string, enabled: boolean, action: () => void) {
    InkToolbarButton({
      icon: icon,
      label: label,
      // Phase 5 RTL (Ali 2026-11-27): Undo and Redo point the other way in right to left.
      directional: icon === IconPaths.undo || icon === IconPaths.redo,
      available: enabled,
      controlId: id,
      onTap: action
    })
  }

  /** One view on the title bar's track: the open one raised, in the accent. */
  @Builder
  viewTab(label: Resource, mode: NoteView) {
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET,
      controlId: `view-${mode}`,
      onTap: () => this.setMode(mode)
    })
      .shadow(inkPanelShadow(this.mode !== mode, 3))
      // Selected = fill + accent edge: the raised shadow alone did not reach 3:1 (harmony-contrast.md).
      .backgroundColor(InkSelection.fill(this.c(), this.mode === mode))
      .border(InkSelection.edge(this.c(), this.mode === mode))
      .borderRadius(Radius.m)
      .accessibilitySelected(this.mode === mode)
  }

  @Builder
  viewMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.view_live') })
        .selected(this.mode === 'live')
        .selectIcon(true)
        .onClick(() => this.setMode('live'))
      MenuItem({ content: $r('app.string.view_source') })
        .selected(this.mode === 'source')
        .selectIcon(true)
        .onClick(() => this.setMode('source'))
      MenuItem({ content: $r('app.string.view_reading') })
        .selected(this.mode === 'reading')
        .selectIcon(true)
        .onClick(() => this.setMode('reading'))
    }
  }

  @Builder
  moreMenu() {
    Menu() {
      // #184: the editor in use; opens the Simple / Advanced sheet.
      MenuItem({ content: this.editorMode === 'simple' ? $r('app.string.md_editor_simple') : $r('app.string.md_editor_advanced') })
        .onClick(() => {
          this.modeSheet = true;
        })
        .id('editorMode')
      if (this.editorMode === 'advanced' && this.onPhone()) {
        MenuItem({ content: $r('app.string.note_view'), builder: (): void => this.viewMenu() })
          .id('noteViewMore')
      }
      MenuItem({ content: $r('app.string.kn_insert_template') })
        .enabled(this.mode !== 'reading')
        .onClick(() => {
          this.templateSheet = true;
        })
      MenuItem({ content: $r('app.string.kn_present') })
        .onClick(() => this.present())
        .id('notePresent')
      // UI-27 (f3-m12 "Markdown: font"; provisional: the design has it in "Text and display").
      MenuItem({ content: $r('app.string.fonts_font'), builder: (): void => this.noteFontMenu() })
        .id('noteFont')
      if (this.isDaily()) {
        MenuItem({ content: $r('app.string.kn_previous_daily') })
          .onClick(() => this.openAdjacentDaily(-1))
        MenuItem({ content: $r('app.string.kn_next_daily') })
          .onClick(() => this.openAdjacentDaily(1))
      }
      MenuItem({ content: $r('app.string.history_menu') })
        .onClick(() => {
          this.session.saveNow();
          this.historySheet = true;
        })
        .id('versionHistory')
      MenuItem({ content: $r('app.string.rename') })
        .onClick(() => {
          this.renaming = true;
        })
      // LRN-16 (f6-m12, Apple #873, Android #915): drafts from this note; behind AI and its card switch.
      if (this.onOpenStudy !== undefined && cardsFromNoteShows(aiOf(appLibrary(getContext(this))))) {
        MenuItem({ content: $r('app.string.study_cards_from_this_note') })
          .onClick(() => this.openCardsFromNote())
          .id('moreCardsFromNote')
      }
      // AUD-26: the note read aloud with the device's voices (not an AI feature; the core writes the script).
      if (this.listenShows()) {
        MenuItem({ content: $r('app.string.listen_title') })
          .onClick(() => this.openListen('', ''))
          .id('moreListen')
      }
      if (this.viewsShown && this.onPhone()) {
        MenuItem({ content: $r('app.string.ai_views') })
          .onClick(() => this.toggleViews())
          .id('moreViews')
      }
      // Flow 3 M12: one AI item, "Summarize and ask", opening flow 5's sheet (it asks about the note too).
      if (aiIsOn(aiOf(appLibrary(getContext(this))))) {
        MenuItem({ content: $r('app.string.f3_ai_summarize_ask') })
          .onClick(() => this.openAi('summary'))
          .id('aiSummarize')
      }
      // Flow 3 (owner-kept row): a copy of this note in the templates folder.
      MenuItem({ content: $r('app.string.okr3_save_template') })
        .onClick(() => this.saveNoteAsTemplate())
        .id('noteSaveTemplate')
      // Move to Trash last, in red (the list menu element).
      MenuItem({ content: $r('app.string.move_to_trash') })
        .contentFontColor(this.c().danger)
        .onClick(() => this.trashNote())
        .id('noteTrash')
    }
  }

  /** The note's font menu: System, Monospace, Handwriting, the fonts this library keeps, More fonts…. */
  @Builder
  noteFontMenu() {
    Menu() {
      MenuItemGroup() {
        ForEach(this.noteFontRows.filter((o: FontOption) => o.builtIn), (o: FontOption) => {
          this.noteFontItem(o)
        }, (o: FontOption) => o.id)
      }
      if (this.noteFontRows.some((o: FontOption) => !o.builtIn)) {
        MenuItemGroup() {
          ForEach(this.noteFontRows.filter((o: FontOption) => !o.builtIn), (o: FontOption) => {
            this.noteFontItem(o)
          }, (o: FontOption) => o.id)
        }
      }
      MenuItem({ content: $r('app.string.fonts_more_menu') })
        .onClick(() => {
          this.moreFontsSheet = true;
        })
        .id('noteMoreFonts')
    }
  }

  @Builder
  noteFontItem(o: FontOption) {
    MenuItem({ content: o.name })
      .selected(this.noteFont.length > 0 && optionFor(this.noteFontRows, this.noteFont)?.id === o.id)
      .selectIcon(true)
      .contentFont({ family: o.family, size: TypeSize.body })
      .onClick(() => this.setNoteFont(o.id))
  }

  @Builder
  moreFontsContent() {
    if (this.moreFontsSheet) {
      MoreFontsSheet({
        preview: this.title.length > 0 ? this.title : previewWords(this.session.text),
        onPick: (id: string) => {
          this.moreFontsSheet = false;
          this.setNoteFont(id);
        }
      })
    }
  }

  /** UI-27: the pick goes into the note's `font` property, one undoable edit; the editor draws the note in it. */
  private setNoteFont(id: string): void {
    // A font just downloaded joins the menu, registered.
    this.noteFontRows = fontMenuOptions(getContext(this), this.getUIContext());
    if (this.noteFont.length > 0 && normalizedFont(this.noteFont) === normalizedFont(id)) {
      return;
    }
    const text = this.session.text;
    const next = setFrontmatterValue(text, 'font', id);
    if (next === text) {
      return;
    }
    const caret = this.caretText();
    const change: TextChange = diffText(text, next);
    const shifted = caret >= change.start ? caret + change.insert.length - change.removed : caret;
    this.noteFont = id;
    this.applyEdit(new LineEdit(change.start, change.removed, change.insert,
      Math.max(0, Math.min(shifted, next.length))));
  }

  /** The family the note's text draws in: its `font` property's, else the reading face for the weight. */
  private bodyFamily(weight: number, italic: boolean): string {
    const reading = ReadingFont.family(weight, italic);
    return this.noteFont.length > 0 ?
      noteFontFamily(this.noteFont, (id: string) => CatalogFonts.isRegistered(id), reading) : reading;
  }

  @Builder
  aiSheetContent() {
    Scroll() {
      AiPanel({
        mode: this.aiMode,
        path: this.session.path,
        folder: folderOf(this.session.path),
        canInsert: this.mode !== 'reading',
        onOpen: (p: AiPassage) => this.openAiSource(p),
        onInsert: (markdown: string) => this.insertSummary(markdown),
        onClose: () => {
          this.aiSheet = false;
        }
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }

  // Body

  /** The bar of the Simple editor (#184). */
  @Builder
  simpleBar() {
    SimpleBar({
      current: this.simpleStyle,
      narrow: this.bp() === Breakpoints.SM,
      canHandwrite: InkBlockHost.create !== null,
      onAction: (id: string) => this.simpleAction(id),
      onStyle: (style: SimpleTextStyle) => {
        if (this.richReady) {
          this.applyEdit(applyTextStyle(this.session.text, this.caretText(), style));
        }
      }
    })
  }

  /** More › Editor: "How do you want to write?" (#184), in a half-modal sheet. */
  @Builder
  modeSheetContent() {
    EditorModeSheet({
      current: this.editorMode,
      onChoose: (mode: MdEditorMode, forEveryNote: boolean) => {
        this.modeSheet = false;
        this.setEditorMode(mode, forEveryNote);
      },
      onCancel: () => {
        this.modeSheet = false;
      }
    })
  }

  @Builder
  splitSheetContent() {
    if (this.splitSheet) {
      SlideSplitSheet({
        noteText: this.session.text,
        onStart: (choice: SlideSplitChoice) => {
          this.splitSheet = false;
          this.startPresenting(splitSlides(this.session.text, choice), choice === 'whole');
        },
        onCancel: () => {
          this.splitSheet = false;
        }
      })
    }
  }

  /**
   * Flow 3 `3:md-file-gone` (owner-kept row): the note's file was deleted outside Inkstead. The note stays on screen;
   * Save again keeps it, Close leaves it deleted.
   */
  @Builder
  fileGoneBanner() {
    Column() {
      InkBanner({
        kind: InkBannerKind.WARNING,
        title: $r('app.string.okr3_gone_title', isolate(lastSegment(this.session.path))),
        message: $r('app.string.okr3_gone_line'),
        actionLabel: $r('app.string.okr3_gone_save'),
        controlId: 'fileGone',
        onAction: () => this.saveNoteAgain(),
        onClose: () => this.close()
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  /** The properties as a line of chips (flow 3, Write A1): the status moves on when tapped. */
  @Builder
  chipRow() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
      ForEach(this.chipItems, (chip: PropChip, i: number) => {
        Text(this.chipLabel(chip))
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.title)
          .fontColor(this.chipColors(chip)[1])
          .maxLines(1)
          .padding(edges(8, 8, 3, 3))
          .constraintSize({ minHeight: 24 })
          .borderRadius(7)
          .backgroundColor(this.chipColors(chip)[0])
          .responseRegion({ x: 0, y: -12, width: '100%', height: 48 })
          .accessibilityText(`${chip.key}: ${this.chipLabel(chip)}`)
          .accessibilityDescription($r('app.string.f3_props_edit'))
          .onClick(() => this.tapChip(i))
          .id(chip.kind === 'status' ? 'statusChip' : `propChip-${i}`)
      }, (chip: PropChip, i: number) => `${i}:${chip.key}=${chip.value}`)
    }
    .width('100%')
    .constraintSize({ maxWidth: READABLE_WIDTH })
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s3, Spacing.s1))
    .id('propertyChips')
  }

  @Builder
  textEditor() {
    RichEditor({ controller: this.rich })
      .editMenuOptions(this.textMenu)
      .width('100%')
      .constraintSize({ maxWidth: READABLE_WIDTH })
      .layoutWeight(1)
      .padding(edges(Spacing.s6, Spacing.s6, Spacing.s4, Spacing.s4))
      .placeholder(this.editorMode === 'advanced' ? $r('app.string.f3_slash_placeholder') :
        $r('app.string.note_placeholder'), {
        fontColor: this.c().onSurfaceMuted,
        font: { size: TypeSize.mdBody, family: ReadingFont.REGULAR }
      })
      .caretColor(this.c().accent)
      .selectedBackgroundColor(this.c().accentContainer)
      .copyOptions(CopyOptions.LocalDevice)
      .enableDataDetector(false)
      .bindMenu(this.slashMenuShown, this.insertMenu(), inkMenu({
        onDisappear: () => {
          this.slashMenuShown = false;
          this.slashAt = -1;
        }
      }))
      .onReady(() => {
        // The editor is rebuilt when the view changes; listen again on each new one.
        this.rich.onContentChanged({
          onWillChange: (value: StyledStringChangeValue) => this.onWillChange(value),
          onDidChange: (before: TextRange, after: TextRange) => this.onDidChange(after)
        });
        this.richReady = true;
        this.applyStyledText(this.resumeCaret >= 0 ? this.resumeCaret : this.initialCaret());
      })
      .onSelectionChange((range: RichEditorRange) => {
        const start = this.live.map.toText(range.start ?? 0);
        this.onCaretMoved(start);
        // M8: offsets in the note's text, as the other editors use them.
        CollabCenter.cursor(start, this.live.map.toText(range.end ?? range.start ?? 0));
        this.peerCaretsSoon();
      })
      .onAreaChange((oldArea: Area, newArea: Area) => this.onEditorWidth(Number(newArea.width)))
      .onDrop((event: DragEvent) => this.dropHere(event))
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Move || event.type === TouchType.Up) {
          this.peerCaretsSoon();
        }
      })
      .overlay(this.peerCaretsLayer(), { align: Alignment.TopStart })
      .id('noteEditor')
  }

  /** M8: other people's cursors and selections, drawn over the text; touches go through. */
  @Builder
  peerCaretsLayer() {
    if (this.caretsOn) {
      Canvas(this.caretLayer)
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
        .onReady(() => {
          this.caretLayerReady = true;
          this.caretKey = '';
          this.drawPeerCarets();
        })
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.caretLayerW = Number(newArea.width);
          this.caretLayerH = Number(newArea.height);
          this.caretKey = '';
          this.peerCaretsSoon();
        })
        .id('peerCarets')
    }
  }

  @Builder
  readingView() {
    Web({ src: '', controller: this.web })
      .width('100%')
      .layoutWeight(1)
      .javaScriptAccess(false)
      .domStorageAccess(false)
      .fileAccess(true)
      .imageAccess(true)
      .onlineImageAccess(false)
      .backgroundColor(this.c().surface)
      .onControllerAttached(() => {
        this.webReady = true;
        this.loadReading();
      })
      .onLoadIntercept((event: OnLoadInterceptEvent) => {
        const url = event.data.getRequestUrl();
        if (url.startsWith('data:') || url.startsWith('file://') || url.startsWith('about:')) {
          return false;
        }
        const link = parseReadingLink(url);
        if (link !== undefined) {
          this.followReadingLink(link);
        }
        return true;
      })
      .id('noteReading')
  }

  /**
   * The floating formatting bar (flow 3): heading, bold, italic and link to a note; list, task
   * and quote; callout, code block, math and table; the handwriting block; the date hint and
   * the caret's task and code buttons; "More formatting" at the end.
   */
  @Builder
  formatBar() {
    Row() {
      Column() {
        InkFormatBar({ floating: true, controlId: 'formatBar' }) {
          Row({ space: 2 }) {
            this.textButton('heading', this.headingLevel > 0 ? `H${this.headingLevel}` : 'H',
              $r('app.string.format_heading'), this.headingLevel > 0)
            ForEach(FORMAT_ACTIONS, (a: FormatAction) => {
              this.textButton(a.id, a.label, a.hint, a.id === 'wikilink' && this.pickerOpen)
            }, (a: FormatAction) => a.id)
            this.barDivider()
            this.iconButton(KIcons.list, $r('app.string.fmt_bullet'), 'fmt-bullet', () => this.format('bullet'), false)
            this.iconButton(KIcons.checklist, $r('app.string.fmt_task'), 'fmt-task', () => this.format('task'), this.caretTask)
            this.iconButton(KIcons.quote, $r('app.string.fmt_quote'), 'fmt-quote', () => this.format('quote'), false)
            this.barDivider()
            this.knowledgeButtons()
            if (this.caretImage.length > 0) {
              this.barDivider()
              this.imageDragGrip()
            }
            if (this.onPhone()) {
              // Flow 3 M3: Insert (+) ends the phone's format bar, so callouts, code, math, tables and diagrams
              // are in reach.
              this.barDivider()
              InkToolbarButton({
                icon: IconPaths.plus,
                label: $r('app.string.kn_insert'),
                controlId: 'fmt-insert',
                hasMenu: true,
                menu: (): void => this.insertMenu()
              })
            }
          }
          .padding(edges(Spacing.s1, Spacing.s1, 6, 6))
        }
      }
      .constraintSize({ maxWidth: '100%' })
      .onAreaChange((o: Area, n: Area) => {
        this.formatBarW = n.width as number;
      })
      // Clear of a fold: the shorter way to the half it fits in (docs/design-system/folds.md).
      .translate({ x: this.formatBarFoldShift() })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
    .onAreaChange((o: Area, n: Area) => {
      this.formatRowBox = boxOf(n);
    })
  }

  /**
   * M9: hold and drag to take the image embedded at the caret out of the note, to another app or
   * the other side of a split view (a page makes it an image object, a note embeds a copy).
   */
  @Builder
  imageDragGrip() {
    Row({ space: 4 }) {
      Text('⠿')
        .fontSize(TypeSize.body)
        .fontColor(this.c().onAccentContainer)
      Text($r('app.string.ws_drag_image'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onAccentContainer)
    }
    .height(Size.hitTarget)
    .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
    .borderRadius(11)
    .backgroundColor(this.c().accentContainer)
    .accessibilityGroup(true)
    .id('fmt-dragImage')
    .onDragStart((event: DragEvent): DragItemInfo => {
      const data = imageDragData(this.caretImage, getContext(this).cacheDir);
      if (data !== undefined) {
        event.setData(data);
      }
      return { extraInfo: 'image' };
    })
  }

  /** A text button of the bar: 40 high with 11 corners, on the accent container while it applies. */
  @Builder
  textButton(id: string, label: string, hint: Resource, on: boolean) {
    InkFormatTool({
      letter: label,
      label: hint,
      on: on,
      letterFont: this.barFont(id),
      letterWeight: id === 'bold' ? FontWeights.title + 200 : FontWeights.headline,
      letterItalic: id === 'italic',
      controlId: `fmt-${id}`,
      onTap: () => this.format(id)
    })
  }

  /** The reading face for the heading and italic, the code face for the link, else the app's. */
  private barFont(id: string): string {
    if (id === 'heading' || id === 'italic') {
      return ReadingFont.family(FontWeights.headline, id === 'italic');
    }
    return id === 'wikilink' ? 'monospace' : 'HarmonyOS Sans';
  }

  @Builder
  barDivider() {
    InkFormatSeparator()
  }

  /** Callout, code block, math and table, the handwriting block, then what depends on the caret. */
  @Builder
  knowledgeButtons() {
    InkFormatTool({
      icon: KIcons.info,
      label: $r('app.string.kn_insert_callout'),
      controlId: 'fmt-callout',
      hasMenu: true,
      menu: (): void => this.calloutMenu()
    })
    this.iconButton(KIcons.code, $r('app.string.kn_insert_code'), 'fmt-codeblock', () => this.insertBlock('codeblock'), false)
    this.iconButton(KIcons.math, $r('app.string.format_math'), 'fmt-math', () => this.insertBlock('math'), false)
    this.iconButton(KIcons.table, $r('app.string.canvas_insert_table'), 'fmt-table', () => this.insertBlock('table'), false)
    if (InkBlockHost.canCreate()) {
      this.barDivider()
      this.iconButton(KIcons.ink, $r('app.string.kn_insert_ink'), 'fmt-ink', () => this.insertBlock('ink'), false)
    } else {
      this.barDivider()
    }
    // Flow 3: an image from the photo picker, copied next to the note and embedded.
    this.iconButton(IconPaths.image, $r('app.string.f3_insert_image'), 'fmt-image', () => {
      this.pickImage();
    }, false)
    if (this.dateHint.length > 0 || this.caretTask || this.caretInCode) {
      this.barDivider()
    }
    if (this.dateHint.length > 0) {
      InkButton({
        label: this.dateHint,
        variant: InkButtonVariant.SECONDARY,
        controlId: 'fmt-datehint',
        onTap: () => this.acceptDateHint()
      })
    }
    if (this.caretTask) {
      this.iconButton(KIcons.calendar, $r('app.string.kn_task_dates'), 'fmt-taskdate', () => this.openDateSheet(), false)
    }
    if (this.caretInCode) {
      this.iconButton(KIcons.copy, $r('app.string.kn_copy_code'), 'fmt-copycode', () => this.copyCode(), false)
      // Flow 3 `3:md-code` (owner-kept row): the block's menu, beside Copy code.
      InkFormatTool({
        icon: IconPaths.settings,
        label: $r('app.string.okr3_block_options'),
        controlId: 'fmt-blockoptions',
        hasMenu: true,
        menu: (): void => this.blockOptionsMenu()
      })
    }
    InkFormatTool({
      icon: IconPaths.more,
      label: $r('app.string.format_more'),
      controlId: 'fmt-more',
      hasMenu: true,
      menu: (): void => this.moreFormatsMenu()
    })
  }

  @Builder
  blockOptionsMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.kn_copy_code') })
        .onClick(() => this.copyCode())
        .id('blockCopy')
      MenuItem({ content: $r('app.string.kn_set_line_numbers') })
        .selectIcon(true)
        .selected(this.codeNumbers)
        .onChange((on: boolean) => this.setCodeNumbers(on))
        .id('blockLineNumbers')
      // A Dataview query, which Inkstead keeps as text: a base is the live table of notes.
      if (this.caretBase.length > 0) {
        MenuItem({ content: $r('app.string.okr3_make_base') })
          .onClick(() => this.makeBase())
          .id('blockMakeBase')
      }
    }
  }

  @Builder
  moreFormatsMenu() {
    Menu() {
      ForEach(MORE_FORMATS, (a: FormatAction) => {
        MenuItem({ content: a.hint })
          .onClick(() => this.format(a.id))
      }, (a: FormatAction) => a.id)
    }
  }

  @Builder
  iconButton(icon: string, label: Resource, id: string, action: () => void, on: boolean) {
    // A style the caret is in (a task line) is on; the inserts are actions.
    InkFormatTool({
      icon: icon,
      label: label,
      on: on ? true : undefined,
      controlId: id,
      onTap: action
    })
  }

  @Builder
  calloutMenu() {
    // Flow 3 M6: the design's six, each with the line it writes ([!tip]), then More types… for the rest.
    Menu() {
      // Flow 3 (owner-kept row): Foldable, a callout that starts folded ([!tip]-).
      MenuItem({ content: $r('app.string.okr3_foldable') })
        .selectIcon(true)
        .selected(this.calloutFoldable)
        .onChange((on: boolean) => {
          this.calloutFoldable = on;
        })
        .id('calloutFoldable')
      ForEach(calloutsShown(BUILTIN_CALLOUTS, true), (t: CalloutType) => {
        MenuItem({ content: t.name.charAt(0).toUpperCase() + t.name.substring(1), labelInfo: `[!${t.name}]` })
          .onClick(() => {
            this.dropSlash();
            this.insertCallout(t.name);
          })
          .id(`callout-${t.name}`)
      }, (t: CalloutType) => t.name)
      MenuItem({ content: $r('app.string.f3_more_types'), builder: (): void => this.moreCalloutsMenu() })
        .id('calloutMore')
    }
  }

  @Builder
  moreCalloutsMenu() {
    Menu() {
      ForEach(calloutsShown(BUILTIN_CALLOUTS, false), (t: CalloutType) => {
        MenuItem({ content: t.name.charAt(0).toUpperCase() + t.name.substring(1), labelInfo: `[!${t.name}]` })
          .onClick(() => {
            this.dropSlash();
            this.insertCallout(t.name);
          })
          .id(`callout-${t.name}`)
      }, (t: CalloutType) => t.name)
    }
  }

  /** The title bar's "+" (flow 3): the handwriting block first, a callout among the blocks. */
  @Builder
  insertMenu() {
    Menu() {
      if (InkBlockHost.canCreate()) {
        MenuItem({ content: $r('app.string.kn_insert_ink') })
          .onClick(() => {
            this.dropSlash();
            this.insertBlock('ink');
          })
      }
      MenuItem({ content: $r('app.string.kn_insert_callout'), builder: (): void => this.calloutMenu() })
      ForEach(INSERT_ACTIONS, (a: InsertAction) => {
        MenuItem({ content: a.label })
          .onClick(() => {
            this.dropSlash();
            this.insertBlock(a.id);
          })
          .id(`insert-${a.id}`)
      }, (a: InsertAction) => a.id)
    }
  }

  @Builder
  templateSheetContent() {
    TemplatePicker({
      mode: 'insert',
      notePath: this.session.path,
      noteTitle: this.title,
      onInserted: (result: TemplateResult) => this.insertTemplateResult(result),
      onCancel: () => {
        this.templateSheet = false;
      }
    })
  }

  @Builder
  dateSheetContent() {
    TaskDatePicker({
      paneBreakpoint: this.paneBreakpoint,
      fields: this.dateFields,
      onDone: (fields: TaskFields) => this.applyTaskFields(fields),
      onCancel: () => {
        this.dateSheet = false;
      }
    })
  }

  @Builder
  inkSheetContent() {
    Column() {
      this.inkWrapped.builder(this.inkRequest)
    }
    .width('100%')
    .height('100%')
  }

  /**
   * The note picker for `[[`, as flow 3 draws it: the count, the typed part of each name in bold
   * accent, the first match marked, "Create note" with its folder, and Cancel.
   */
  @Builder
  linkPicker() {
    // Flow 3 M4: no "Link to a note · N matches" head; the list says it, and Cancel stays for touch.
    Column() {
      ForEach(this.pickerItems, (item: LibraryItem, index: number) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({
            path: item.kind === 'notebook' ? IconPaths.notebook : IconPaths.note,
            color: index === 0 ? this.c().accent : this.c().onSurfaceMuted,
            iconSize: 18
          })
          Text() {
            Span(this.matchParts(item.name)[0])
            Span(this.matchParts(item.name)[1])
              .fontColor(this.c().accent)
              .fontWeight(FontWeights.title)
            Span(this.matchParts(item.name)[2])
          }
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          Text(isolate(lastSegment(item.parent)))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(10, 10, 0, 0))
        .borderRadius(10)
        .backgroundColor(index === 0 ? this.c().accentContainer : Color.Transparent)
        .border(InkSelection.edge(this.c(), index === 0))
        .onClick(() => this.pickLink(item.name))
      }, (item: LibraryItem) => item.path)
      if (this.pickerQuery.trim().length > 0 &&
        !this.pickerItems.some((i: LibraryItem) => i.name.toLowerCase() === this.pickerQuery.trim().toLowerCase())) {
        Divider().color(this.c().outline).margin(edges(4, 4, 6, 6))
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.plus, color: this.c().onSurfaceMuted, iconSize: 18 })
          Text($r('app.string.create_note_named', this.pickerQuery.trim()))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .layoutWeight(1)
          Text($r('app.string.link_create_in', isolate(this.contextLine.length > 0 ?
            lastSegment(this.contextLine) : this.allNotesName())))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(10, 10, 0, 0))
        .onClick(() => this.pickLink(this.pickerQuery.trim()))
      }
      Row() {
        Text($r('app.string.link_tap_hint'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
        InkButton({
          label: $r('app.string.cancel'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'linkCancel',
          onTap: () => this.cancelLinkPicker()
        })
      }
      .width('100%')
      .padding(edges(10, 4, Spacing.s2, 4))
    }
    .width('100%')
    .constraintSize({ maxWidth: 420 })
    .padding(6)
    .borderRadius(16)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: 16 })
    .shadow(inkPanelShadow(false, 22))
    .margin(edges(Spacing.s3, Spacing.s3, Spacing.s2, 0))
    .id('linkPicker')
  }

  /** The name split around the first match of the query: before, match, after. */
  private matchParts(name: string): string[] {
    const q = this.pickerQuery.trim();
    const at = q.length === 0 ? -1 : name.toLowerCase().indexOf(q.toLowerCase());
    if (at < 0) {
      return [name, '', ''];
    }
    return [name.substring(0, at), name.substring(at, at + q.length), name.substring(at + q.length)];
  }

  private allNotesName(): string {
    try {
      return this.hostContext().resourceManager.getStringByNameSync('all_notes');
    } catch (e) {
      return '';
    }
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  /** Cancel: the picker stays closed for this link; a new `[[` opens it again. */
  private cancelLinkPicker(): void {
    this.pickerDismissedAt = this.linkQuery?.start ?? -1;
    this.pickerOpen = false;
  }

  @Builder
  infoPanel() {
    NoteInfo({
      notePath: this.session.path,
      noteTitle: this.title,
      properties: this.props,
      outlineEntries: this.outlineEntries,
      stats: this.infoStats,
      createdMs: this.createdMs,
      modifiedMs: this.modifiedMs,
      onAddProperty: (key: string, value: string) => this.addProperty(key, value),
      onAddTag: (tag: string) => this.addTag(tag),
      onEditYaml: () => {
        this.infoSheet = false;
        this.infoOpen = false;
        this.setMode('source');
        this.resumeCaret = 0;
      },
      onClose: () => {
        this.infoSheet = false;
        this.infoOpen = false;
      },
      onJump: (offset: number) => this.jumpTo(offset),
      onOpenNote: (path: string, line: number) => {
        this.infoSheet = false;
        this.onOpenNote(path, line);
      },
      tab: this.infoTab,
      onTab: (tab: string) => {
        this.infoTab = tab;
      },
      onOpenGraphNode: (node: GraphNode) => this.openGraphNode(node),
      onExpandGraph: () => {
        this.infoSheet = false;
        this.graphCover = true;
      }
    })
  }

  @Builder
  graphCoverContent() {
    Stack() {
      Column() {
        Row() {
          Text(this.title)
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          InkToolbarButton({
            icon: IconPaths.close,
            label: $r('app.string.graph_close'),
            controlId: 'graphClose',
            onTap: () => {
              this.graphCover = false;
            }
          })
        }
        .width('100%')
        .padding({ left: Spacing.s4, right: Spacing.s2, top: Spacing.s2, bottom: Spacing.s2 })
        if (this.graphCover) {
          NoteGraphView({
            notePath: this.session.path,
            expanded: true,
            onOpen: (node: GraphNode) => this.openGraphNode(node)
          })
            .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surface)
      .id('graphCover')
      ComfortTintLayer()
    }
    .width('100%')
    .height('100%')
  }

  /**
   * MD-22: a note opens with its graph shown, other items in their viewers, and a link to a note
   * that doesn't exist yet makes that note first, like tapping the link.
   */
  private openGraphNode(node: GraphNode): void {
    if (node.depth === 0) {
      return;
    }
    this.graphCover = false;
    this.infoSheet = false;
    if (node.kind === 'missing') {
      AppStorage.setOrCreate<boolean>(GRAPH_FOLLOWS, true);
      this.openTarget(node.path);
    } else {
      if (node.kind === 'note') {
        AppStorage.setOrCreate<boolean>(GRAPH_FOLLOWS, true);
      }
      this.openPath(node.path);
    }
  }

  // Text and styling

  /** Re-reads spans and properties, then restyles the editor or reloads the reading view. */
  private refresh(fromLoad: boolean): void {
    const text = this.session.text;
    this.spans = markdownSpans(text);
    this.readProps(text);
    this.outlineEntries = outlineOf(text, this.spans);
    this.infoStats = noteStats(text, this.spans, this.props);
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    if (this.mode === 'reading') {
      this.loadReading();
    } else if (this.richReady) {
      const caret = fromLoad ? this.initialCaret() : this.caretText();
      this.applyStyledText(caret);
    }
  }

  private initialCaret(): number {
    if (this.initialLine < 0) {
      return 0;
    }
    const text = this.session.text;
    let offset = 0;
    for (let i = 0; i < this.initialLine; i++) {
      const next = text.indexOf('\n', offset);
      if (next < 0) {
        break;
      }
      offset = next + 1;
    }
    return offset;
  }

  private applyStyledText(caret: number): void {
    if (!this.richReady) {
      return;
    }
    const text = this.session.text;
    const c = Math.max(0, Math.min(text.length, caret));
    // Simple (#184): no line is active, so the marks are hidden on every line.
    this.active = this.editorMode === 'simple' ? NO_ACTIVE_LINE : activeRangeAt(text, c, this.spans);
    const runs = styleRuns(text, this.spans, this.mode as EditorMode, this.active);
    const styles: StyleOptions[] = [];
    let at = 0;
    for (const run of runs) {
      if (run.start > at) {
        styles.push(this.fontStyle(at, run.start, new RunStyle()));
      }
      styles.push(this.fontStyle(run.start, run.end, run.style));
      if (run.style.strike) {
        styles.push({
          start: run.start,
          length: run.end - run.start,
          styledKey: StyledStringKey.DECORATION,
          styledValue: new DecorationStyle({ type: TextDecorationType.LineThrough, color: this.c().onSurfaceMuted })
        });
      }
      if (run.style.action.length > 0) {
        styles.push(this.actionStyle(run));
      }
      at = run.end;
    }
    if (at < text.length) {
      styles.push(this.fontStyle(at, text.length, new RunStyle()));
    }
    this.pushParagraphStyles(text, styles);
    this.applying = true;
    try {
      const ms = new MutableStyledString(text, styles);
      for (const st of this.live.codeStyles(text, this.isDark(), 0)) {
        ms.setStyle({ start: st.start ?? 0, length: st.length ?? 0, styledKey: st.styledKey, styledValue: st.styledValue });
      }
      if (this.mode === 'live') {
        this.live.plan(text, this.spans, c);
        this.live.applyFolds(ms);
      } else {
        this.live.map = new OffsetMap([]);
      }
      this.rich.setStyledString(ms);
      this.rich.setCaretOffset(this.live.map.toDisplay(c));
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'setStyledString failed: %{public}s', errorText(e));
    }
    this.applying = false;
    this.updateCaretState(c);
    this.peerCaretsSoon();
    if (this.mode === 'live') {
      this.requestPictures();
    }
  }

  // Rich blocks in the live view (MD-13 to MD-19)

  private isDark(): boolean {
    return isDarkMode(this.colorMode);
  }

  /** The caret as an offset in the note's text (the editor may show blocks as pictures). */
  private caretText(): number {
    return this.live.map.toText(this.rich.getCaretOffset());
  }

  private selectionText(): number[] {
    const caret = this.rich.getCaretOffset();
    const sel = this.rich.getSelection();
    return [this.live.map.toText(sel.start ?? caret), this.live.map.toText(sel.end ?? caret)];
  }

  private onEditorWidth(width: number): void {
    const w = Math.max(200, Math.min(READABLE_WIDTH, width) - Spacing.s6 * 2);
    if (Math.abs(w - this.live.width) < 8) {
      return;
    }
    this.live.width = w;
    this.live.reset();
    if (this.richReady && this.mode === 'live') {
      this.applyStyledText(this.caretText());
    }
  }

  /** Starts drawing the pictures still missing; formulas and diagrams come back through onRendered. */
  private requestPictures(): void {
    const jobs = this.live.requestMissing(this.session.text, this.spans, this.c());
    for (const j of jobs) {
      this.pictureJobs.push(j);
    }
    this.snapshotNext();
  }

  private snapshotNext(): void {
    if (this.snapshotting || this.pictureJobs.length === 0) {
      return;
    }
    const job = this.pictureJobs.shift() as PictureJob;
    this.snapshotting = true;
    const ui = this.getUIContext();
    try {
      ui.getComponentSnapshot().createFromBuilder(() => {
        blockPicture(job.data)
      }, 50, job.data.kind === 'inkblock').then((pixels: image.PixelMap) => {
        const info = pixels.getImageInfoSync();
        this.live.store(job.key, new RenderedPicture(pixels, ui.px2vp(info.size.width), ui.px2vp(info.size.height)));
        this.snapshotting = false;
        this.scheduleRefold();
        this.snapshotNext();
      }).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'block picture failed: %{public}s', e.message);
        this.live.failed(job.key);
        this.snapshotting = false;
        this.snapshotNext();
      });
    } catch (e) {
      this.live.failed(job.key);
      this.snapshotting = false;
    }
  }

  private onRendered(key: string): void {
    if (this.mode === 'reading') {
      clearTimeout(this.readingTimer);
      this.readingTimer = setTimeout(() => this.loadReading(), 250);
      return;
    }
    if (this.mode === 'live') {
      this.scheduleRefold();
    }
  }

  /** Shows newly drawn pictures, unless the person is typing (the restyle after typing will). */
  private scheduleRefold(): void {
    clearTimeout(this.refoldTimer);
    this.refoldTimer = setTimeout(() => {
      if (this.richReady && this.mode === 'live' && !this.applying) {
        const caret = this.caretText();
        if (this.live.signature(this.session.text, this.spans, caret) !== this.live.currentSignature()) {
          this.applyStyledText(caret);
        }
      }
    }, REFOLD_DELAY_MS);
  }

  /** The library file of the image embedded at `caret`, or '' (M9). */
  private imageFileAt(text: string, caret: number): string {
    const embed = imageEmbedAt(text, caret);
    if (embed === undefined || libraryRootPath().length === 0) {
      return '';
    }
    try {
      const resolved = appLibrary(getContext(this)).resolveLink(embed.target, this.session.path);
      return resolved ? `${libraryRootPath()}/${resolved}` : '';
    } catch (e) {
      return '';
    }
  }

  /** Which caret-dependent buttons the format bar shows. */
  private updateCaretState(caret: number): void {
    const text = this.session.text;
    const block = this.live.codeAt(text, caret);
    this.caretInCode = block !== undefined;
    this.caretBase = block !== undefined && block.kind === 'dataview' ? dataviewBase(blockSource(text, block)) : '';
    const b = lineBounds(text, caret);
    this.caretTask = parseTaskLine(text.substring(b[0], b[1])) !== undefined;
    this.headingLevel = headingLevelOf(text.substring(b[0], b[1]));
    this.caretImage = this.imageFileAt(text, caret);
    this.simpleStyle = currentTextStyle(text, caret);
    if (this.pendingDate !== undefined && lineOfOffset(text, caret) !== this.pendingDateLine) {
      this.pendingDate = undefined;
      this.dateHint = '';
    }
  }

  private fontStyle(start: number, end: number, style: RunStyle): StyleOptions {
    const c = this.c();
    let size = TypeSize.mdBody;
    let weight = style.bold ? FontWeights.title + 100 : FontWeights.mdBody;
    if (style.heading === 1) {
      size = TypeSize.mdH1;
    } else if (style.heading === 2) {
      size = TypeSize.mdH2;
    } else if (style.heading === 3) {
      size = TypeSize.mdH3;
    }
    if (style.heading > 0) {
      weight = Math.max(weight, FontWeights.mdH1);
    }
    if (style.code) {
      size = TypeSize.code;
    }
    let color = c.onSurface;
    if (style.tone === 'accent') {
      color = c.accent;
    } else if (style.tone === 'muted') {
      color = c.onSurfaceMuted;
    } else if (style.tone === 'highlight') {
      color = c.warning;
    }
    if (style.hidden) {
      return {
        start: start,
        length: end - start,
        styledKey: StyledStringKey.FONT,
        styledValue: new TextStyle({ fontColor: HIDDEN_COLOR, fontSize: LengthMetrics.fp(1) })
      };
    }
    return {
      start: start,
      length: end - start,
      styledKey: StyledStringKey.FONT,
      styledValue: new TextStyle({
        fontColor: color,
        fontSize: LengthMetrics.fp(size),
        fontWeight: weight,
        fontStyle: style.italic ? FontStyle.Italic : FontStyle.Normal,
        fontFamily: style.code ? 'monospace' : this.bodyFamily(weight, style.italic === true)
      })
    };
  }

  private actionStyle(run: StyleRun): StyleOptions {
    const kind = run.style.action;
    const s = run.style.actionStart;
    const e = run.style.actionEnd;
    return {
      start: run.start,
      length: run.end - run.start,
      styledKey: StyledStringKey.GESTURE,
      styledValue: new GestureStyle({
        onClick: () => this.runAction(kind, s, e)
      })
    };
  }

  /** UI-08: a paragraph whose first strong character runs against the layout aligns to its own side. */
  private pushParagraphStyles(text: string, styles: StyleOptions[]): void {
    let start = 0;
    while (start < text.length) {
      let end = text.indexOf('\n', start);
      if (end < 0) {
        end = text.length;
      }
      const line = text.substring(start, end);
      if (line.trim().length > 0 && firstStrongIsRtl(line) !== this.layoutRtl) {
        styles.push({
          start: start,
          length: end - start,
          styledKey: StyledStringKey.PARAGRAPH_STYLE,
          styledValue: new ParagraphStyle({ textAlign: TextAlign.End })
        });
      }
      start = end + 1;
    }
  }

  private loadReading(): void {
    if (!this.webReady) {
      return;
    }
    setStubCodeTheme(this.isDark());
    const theme = this.isDark() ? 'dark' : 'light';
    const service = RenderService.shared();
    const raw = markdownHtml(this.session.text, this.session.path);
    const body = fillRendered(raw, theme, (key: string) => {
      const r = service.output(key);
      return r === undefined ? '' : r.output;
    });
    const colors = this.c();
    const mt = mermaidTheme(colors.surface, colors.onSurface, colors.outline, colors.accentContainer,
      colors.surfaceSunken);
    for (const job of collectJobs(body, theme)) {
      service.request(job.kind, job.source, job.display, this.isDark(), '{}', mt, 0, false);
    }
    this.codeNumbers = settingBool(appLibrary(getContext(this)), KnowledgeKeys.MD_LINE_NUMBERS, false);
    const html = readingDocument(body, this.c(), AppSettings.languageTag(), this.layoutRtl, katexCss(),
      this.codeNumbers);
    const root = libraryRootPath();
    const folder = folderOf(this.session.path);
    const base = root.length > 0 ? `file://${root}/${folder.length > 0 ? folder + '/' : ''}` : '';
    try {
      this.web.loadData(html, 'text/html', 'UTF-8', base.length > 0 ? base : undefined);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'reading view load failed: %{public}s', errorText(e));
    }
  }

  // Edits

  /**
   * Another device edited this note. The edits go into the text where they belong, and the
   * cursor (or selection) stays on the same text: it moves only by what was inserted or removed
   * before it.
   */
  // M8: other people's cursors (SYN-26)

  /** Places the other people's cursors again once the editor laid out what just changed. */
  private peerCaretsSoon(): void {
    if (!this.caretsOn) {
      return;
    }
    clearTimeout(this.caretSoon);
    this.caretSoon = setTimeout(() => {
      this.caretSoon = -1;
      this.drawPeerCarets();
    }, 16);
  }

  private drawPeerCarets(): void {
    if (!this.caretsOn || !this.caretLayerReady || this.caretLayerW <= 0) {
      return;
    }
    let marks: PeerMark[] = [];
    let carets: PeerCaret[] = [];
    if (this.loaded && this.richReady && this.mode !== 'reading') {
      carets = caretsOf(CollabCenter.peers(), this.session.path, this.session.text.length,
        (offset: number): number => this.live.map.toDisplay(offset));
      if (carets.length > 0) {
        marks = this.peerMarks(carets);
      }
    }
    this.watchPeerCarets(carets.length > 0);
    const key = marksKey(marks);
    if (key === this.caretKey) {
      return;
    }
    this.caretKey = key;
    paintMarks(this.caretLayer, marks, this.caretLayerW, this.caretLayerH);
  }

  /**
   * While someone's cursor is in this note, places the marks again now and then: the editor
   * scrolls inside itself without telling, and people who left are noticed only by asking.
   */
  private watchPeerCarets(on: boolean): void {
    if (!on) {
      clearInterval(this.caretTimer);
      this.caretTimer = -1;
      return;
    }
    if (this.caretTimer >= 0) {
      return;
    }
    this.peersCheckedAt = Date.now();
    this.caretTimer = setInterval(() => {
      if (Date.now() - this.peersCheckedAt >= PEERS_CHECK_MS) {
        this.peersCheckedAt = Date.now();
        CollabCenter.checkPeers();
      }
      this.drawPeerCarets();
    }, PEER_CARETS_TICK_MS);
  }

  /** The marks for these cursors from the editor's text layout; none when it can't place them. */
  private peerMarks(carets: PeerCaret[]): PeerMark[] {
    try {
      const layout = this.rich.getLayoutManager();
      if (typeof layout.getRectsForRange !== 'function') {
        return [];
      }
      const rects = (start: number, end: number): Box[] =>
        layout.getRectsForRange({ start: start, end: end }, graphicsText.RectWidthStyle.TIGHT,
          graphicsText.RectHeightStyle.MAX).map((b: graphicsText.TextBox) => new Box(b.rect.left, b.rect.top, b.rect.right, b.rect.bottom));
      const note = this.session.text;
      const map = this.live.map;
      const length = map.toDisplay(note.length);
      const isBreak = (offset: number): boolean => note.charCodeAt(map.toText(offset)) === 10;
      const isSurrogate = (offset: number): boolean => {
        const c = note.charCodeAt(map.toText(offset));
        return c >= 0xD800 && c <= 0xDBFF;
      };
      const caretAt = (head: number): Box | null => caretBox(head, length, isBreak, rects, isSurrogate);
      const origin = this.layoutOrigin(layout, caretAt);
      if (origin === null) {
        return [];
      }
      return marksOf(carets, caretAt, rects, origin, this.getUIContext().vp2px(1), this.caretLayerH);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'peer carets: %{public}s', errorText(e));
      return [];
    }
  }

  /**
   * Where the text layout sits in the editor (px): from where the editor draws this device's own
   * caret (API 18), or at the padding when the text is too short to scroll. Null otherwise, and
   * then no marks are drawn rather than wrong ones.
   */
  private layoutOrigin(layout: LayoutManager, caretAt: (head: number) => Box | null): LayoutOrigin | null {
    const ui = this.getUIContext();
    const density = ui.vp2px(1);
    if (deviceInfo.sdkApiVersion >= CARET_RECT_API) {
      const own = caretAt(this.rich.getCaretOffset());
      const r = this.rich.getCaretRect();
      if (own !== null && r !== undefined && r.height > 0) {
        const k = caretRectInVp(r.height, own.height, density) ? density : 1;
        return originFrom(new Box(r.x * k, r.y * k, r.x * k, (r.y + r.height) * k), own);
      }
    }
    const lines = layout.getLineCount();
    const lastLine = lines > 0 ? layout.getLineMetrics(lines - 1) : undefined;
    const bottom = lastLine !== undefined ? lastLine.topHeight + lastLine.height : 0;
    return originWithoutScroll(ui.vp2px(Spacing.s6), ui.vp2px(Spacing.s4), bottom,
      ui.vp2px(this.caretLayerH - Spacing.s4 * 2));
  }

  /** While following someone in this note: their first visible place, at the caret (this editor
   * has no other way to scroll to a text offset). */
  onFollow(): void {
    this.peerCaretsSoon();
    const t = CollabCenter.followTarget();
    if (t === null || t.item !== this.notePath || t.top === null) {
      this.followedTop = -1;
      return;
    }
    if (t.top === this.followedTop || !this.richReady || this.mode === 'reading') {
      return;
    }
    this.followedTop = t.top;
    this.rich.setCaretOffset(this.live.map.toDisplay(Math.min(t.top, this.session.text.length)));
  }

  private onRemoteChange(path: string): void {
    this.authorsVersion++;
    if (!this.loaded || !concerns(path, this.session.path)) {
      return;
    }
    const edits = this.session.takeRemoteEdits();
    if (edits.length === 0) {
      return;
    }
    if (this.mode === 'reading' || !this.richReady) {
      this.refresh(false);
      return;
    }
    const caret = this.caretText();
    const sel = this.selectionText();
    const selStart = sel[0];
    const selEnd = sel[1];
    const text = this.session.text;
    this.spans = markdownSpans(text);
    this.readProps(text);
    this.outlineEntries = outlineOf(text, this.spans);
    this.infoStats = noteStats(text, this.spans, this.props);
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    this.applyStyledText(shiftCaret(caret, edits));
    if (selStart !== selEnd) {
      try {
        this.rich.setSelection(this.live.map.toDisplay(shiftCaret(selStart, edits)),
          this.live.map.toDisplay(shiftCaret(selEnd, edits)));
      } catch (e) {
        // The caret is already in place; losing the selection is acceptable.
      }
    }
  }

  private onWillChange(value: StyledStringChangeValue): boolean {
    if (this.applying) {
      return true;
    }
    // The next edit ends Copy to notes' Undo: the note's undo no longer takes back only the copy.
    if (this.copyUndoText.length > 0) {
      this.hideCopyUndo();
    }
    const ds = value.range.start ?? 0;
    const de = value.range.end ?? ds;
    const start = this.live.map.toText(Math.min(ds, de));
    const end = this.live.map.toText(Math.max(ds, de));
    const insert = value.replacementString.getString();
    // Flow 3 M9: "/" at a line start (Advanced) opens Insert once it is in.
    this.slashAt = this.editorMode === 'advanced' && insert === '/' && start === end &&
      (start === 0 || this.session.text.charAt(start - 1) === '\n') ? start : -1;
    this.session.replace(start, end - start, insert);
    this.live.shift(start, end - start, insert.length);
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    return true;
  }

  private onDidChange(after: TextRange): void {
    if (this.applying) {
      return;
    }
    const caret = this.live.map.toText(after.end ?? this.rich.getCaretOffset());
    if (this.slashAt >= 0) {
      this.slashMenuShown = true;
    }
    this.peerCaretsSoon();
    this.updateLinkQuery(caret);
    this.suggestDate(caret);
    clearTimeout(this.restyleTimer);
    this.restyleTimer = setTimeout(() => this.restyleAfterTyping(), RESTYLE_DELAY_MS);
  }

  private restyleAfterTyping(): void {
    if (!this.richReady) {
      return;
    }
    // The editor is what the person sees; if the note drifted (input method quirks), follow it.
    const shown = this.rich.getStyledString().getString();
    const rebuilt = this.live.map.isEmpty() ? shown : this.live.map.textFrom(shown, this.session.text);
    if (rebuilt !== undefined && rebuilt !== this.session.text) {
      this.session.setText(rebuilt);
    }
    this.refresh(false);
  }

  private onCaretMoved(caret: number): void {
    if (this.applying) {
      return;
    }
    this.updateCaretState(caret);
    if (this.mode !== 'live') {
      return;
    }
    const ink = this.live.inkBlockAt(caret);
    if (ink !== undefined && InkBlockHost.editor !== null && !this.inkSheet) {
      // MD-18: a tap on a handwriting block opens it for drawing instead of showing its embed line.
      this.inkWrapped = InkBlockHost.editor as WrappedBuilder<[InkBlockRequest]>;
      this.inkRequest = new InkBlockRequest(this.session.path, ink.svgPath, ink.inkjPath, this.live.width);
      this.inkSheet = true;
      return;
    }
    const next = this.editorMode === 'simple' ? NO_ACTIVE_LINE : activeRangeAt(this.session.text, caret, this.spans);
    const refold = this.live.signature(this.session.text, this.spans, caret) !== this.live.currentSignature();
    if (refold || next.start !== this.active.start || next.end !== this.active.end) {
      clearTimeout(this.restyleTimer);
      this.restyleTimer = setTimeout(() => this.applyStyledText(this.caretText()), 30);
    }
  }

  /** One edit through the core, then the editor shows the note's text again. */
  /** The "/" that opened Insert goes before the block comes in its place (flow 3 M9). */
  private dropSlash(): void {
    const at = this.slashAt;
    this.slashAt = -1;
    if (at >= 0 && this.session.text.charAt(at) === '/') {
      this.applyEdit(new LineEdit(at, 1, '', at));
    }
  }

  private applyEdit(edit: LineEdit): void {
    this.session.replace(edit.start, edit.len, edit.insert);
    this.spans = markdownSpans(this.session.text);
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    this.applyStyledText(edit.caret);
    clearTimeout(this.restyleTimer);
    this.restyleTimer = setTimeout(() => this.refresh(false), RESTYLE_DELAY_MS);
  }

  // DOC-16: Refresh from the web

  /** Under a note saved from the web (f4-m12 "Web page as a note"): Refresh from the web, and how the page was kept. */
  @Builder
  webNoteBar() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(Spacing.s3), cross: LengthMetrics.vp(Spacing.s2) } }) {
      InkButton({
        label: $r('app.string.web_note_refresh'),
        variant: InkButtonVariant.SECONDARY,
        available: !this.webRefreshing,
        controlId: 'webRefresh',
        onTap: () => this.refreshFromWeb()
      })
      if (this.webRefreshing) {
        LoadingProgress()
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .color(this.c().accent)
          .accessibilityText($r('app.string.web_import_saving'))
      }
      Text($r('app.string.web_note_kept_as'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .flexShrink(1)
    }
    .width('100%')
    .constraintSize({ maxWidth: READABLE_WIDTH })
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s2, Spacing.s2))
    .id('webNoteBar')
  }

  /** "The page changed" (f4-m12 "Refresh from the web"): what differs, Keep mine or Update the note. */
  @Builder
  webChangesContent() {
    Column({ space: Spacing.s3 }) {
      Scroll() {
        Column({ space: Spacing.s3 }) {
          Text(this.webSavedOn.length > 0 ?
            $r('app.plural.web_note_changed_on', this.webDiffer, this.webDiffer, this.webSavedOn) :
            $r('app.plural.web_note_changed', this.webDiffer, this.webDiffer))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .width('100%')
          ForEach(this.webRows, (row: ParagraphChange) => {
            Column({ space: Spacing.s1 }) {
              if (sideText(row.old).length > 0) {
                Text(`− ${sideText(row.old)}`)
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().danger)
                  .width('100%')
                  .accessibilityText($r('app.string.web_note_was', sideText(row.old)))
              }
              if (sideText(row.new).length > 0) {
                Text(`+ ${sideText(row.new)}`)
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().success)
                  .width('100%')
                  .accessibilityText($r('app.string.web_note_now', sideText(row.new)))
              }
            }
            .width('100%')
          }, (row: ParagraphChange, i: number) => `${i}:${row.kind}`)
          if (moreChanges(this.webDiffer, this.webRows.length) > 0) {
            Text($r('app.plural.web_note_more', moreChanges(this.webDiffer, this.webRows.length),
              moreChanges(this.webDiffer, this.webRows.length)))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .width('100%')
              .id('webMoreChanges')
          }
          Text($r('app.string.web_note_changed_note'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.None)

      Row({ space: Spacing.s3 }) {
        Column() {
          InkButton({
            label: $r('app.string.web_note_keep_mine'),
            variant: InkButtonVariant.SECONDARY,
            fill: true,
            controlId: 'webKeepMine',
            onTap: () => {
              this.webChangesSheet = false;
            }
          })
        }
        .layoutWeight(1)
        Column() {
          InkButton({
            label: $r('app.string.web_note_update'),
            variant: InkButtonVariant.PRIMARY,
            fill: true,
            controlId: 'webUpdateNote',
            onTap: () => this.updateFromWeb()
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(edges(Spacing.s6, Spacing.s6, Spacing.s2, Spacing.s4))
    .id('webChanges')
  }

  /**
   * "Refresh from the web": the page fetched again (the person's own tap) and merged by the core into the note's
   * text, only the paragraphs the page changed; nothing changes until "Update the note".
   */
  private refreshFromWeb(): void {
    if (this.webRefreshing || !this.loaded) {
      return;
    }
    this.webRefreshing = true;
    // The core reads the note from its file.
    this.session.saveNow();
    const saved = this.session.text;
    const path = this.session.path;
    WebNoteSaver.merged(appLibrary(getContext(this)), path).then((result: WebRefresh) => {
      this.webRefreshing = false;
      if (path !== this.session.path) {
        return;
      }
      if (result.paragraphsDiffer <= 0) {
        this.toast($r('app.string.web_note_unchanged'));
        return;
      }
      const savedOn = webProperty(saved, 'saved');
      this.webSavedOn = savedOn.length > 0 ? shortDateLabel(savedOn, langOf(AppSettings.languageTag())) : '';
      this.webMerged = result.text;
      this.webDiffer = result.paragraphsDiffer;
      this.webRows = changeRows(result);
      this.webChangesSheet = true;
    }).catch((e: Error) => {
      this.webRefreshing = false;
      const message = errorText(e);
      hilog.warn(0x0000, 'Inkstead', 'mergeWebNote failed: %{public}s', message);
      this.toast(webNoteFailureOf(message) === 'offline' ? $r('app.string.web_note_refresh_offline') :
        $r('app.string.web_import_load_failed'));
    });
  }

  /**
   * "Update the note": the merged text goes in as one step to undo, each changed paragraph its own edit, so the
   * highlights and handwriting in the others stay where they are; the old text becomes a version first.
   */
  private updateFromWeb(): void {
    this.webChangesSheet = false;
    const merged = this.webMerged;
    this.webMerged = '';
    if (merged.length === 0) {
      return;
    }
    // The text as it was becomes a version first (ORG-12), then the new one after the change.
    this.session.saveNow();
    this.checkpoint(this.session.path);
    const caret = this.richReady ? this.caretText() : 0;
    this.session.setTextInParts(merged);
    this.spans = markdownSpans(this.session.text);
    this.refresh(false);
    this.applyStyledText(Math.min(caret, this.session.text.length));
    this.session.saveNow();
    this.checkpoint(this.session.path);
  }

  @Builder
  historySheetContent() {
    if (this.historySheet) {
      HistoryPanel({
        path: this.session.path,
        onRestored: (version: NoteVersion) => this.afterRestore(version)
      })
    }
  }

  /** A version was restored: the core changed the note, so the editor takes its text again. */
  private afterRestore(version: NoteVersion): void {
    this.historySheet = false;
    const caret = this.richReady ? this.caretText() : 0;
    this.session.reload();
    this.spans = markdownSpans(this.session.text);
    this.refresh(false);
    this.applyStyledText(Math.min(caret, this.session.text.length));
    inkToast({
      message: $r('app.string.history_restored_toast', versionMoment(version.timeMs)),
      duration: Motion.toastHold
    });
  }

  /** Closing the note saves a version when it changed (ORG-12). */
  private checkpoint(path: string): void {
    if (path.length === 0) {
      return;
    }
    try {
      new HistoryApi(appLibrary(getContext(this))).checkpointNote(path);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'checkpointNote failed: %{public}s', errorText(e));
    }
  }

  private undoRedo(back: boolean): void {
    const caret = this.richReady ? this.caretText() : 0;
    if (back ? this.session.undo() : this.session.redo()) {
      this.spans = markdownSpans(this.session.text);
      this.refresh(false);
      this.applyStyledText(Math.min(caret, this.session.text.length));
    }
  }

  private format(id: string): void {
    if (!this.richReady) {
      return;
    }
    const text = this.session.text;
    const sel = this.selectionText();
    const caret = this.caretText();
    const s = sel[0];
    const e = sel[1];
    switch (id) {
      case 'heading': {
        // H, then H2, H3 and plain text again, as on the iPad and Android.
        const b = lineBounds(text, caret);
        const level = headingLevelOf(text.substring(b[0], b[1]));
        const marks = level > 0 ? level + 1 : 0;
        const next = level === 0 ? '# ' : (level < 3 ? '#'.repeat(level + 1) + ' ' : '');
        const shift = next.length - marks;
        this.applyEdit(new LineEdit(b[0], marks, next, Math.max(b[0], caret + shift)));
        break;
      }
      case 'h1':
        this.applyEdit(togglePrefix(text, caret, '# '));
        break;
      case 'h2':
        this.applyEdit(togglePrefix(text, caret, '## '));
        break;
      case 'h3':
        this.applyEdit(togglePrefix(text, caret, '### '));
        break;
      case 'bold':
        this.applyEdit(wrapSelection(text, s, e, '**', '**'));
        break;
      case 'italic':
        this.applyEdit(wrapSelection(text, s, e, '*', '*'));
        break;
      case 'strike':
        this.applyEdit(wrapSelection(text, s, e, '~~', '~~'));
        break;
      case 'highlight':
        this.applyEdit(wrapSelection(text, s, e, '==', '=='));
        break;
      case 'code':
        this.applyEdit(wrapSelection(text, s, e, '`', '`'));
        break;
      case 'wikilink':
        this.applyEdit(wrapSelection(text, s, e, '[[', ']]'));
        this.updateLinkQuery(this.caretText());
        break;
      case 'link':
        this.applyEdit(wrapSelection(text, s, e, '[', '](https://)'));
        break;
      case 'task':
        this.applyEdit(togglePrefix(text, caret, '- [ ] '));
        break;
      case 'bullet':
        this.applyEdit(togglePrefix(text, caret, '- '));
        break;
      case 'numbered':
        this.applyEdit(togglePrefix(text, caret, '1. '));
        break;
      default:
        this.applyEdit(togglePrefix(text, caret, '> '));
    }
  }

  // Links

  private updateLinkQuery(caret: number): void {
    const q = openLinkQuery(this.session.text, caret);
    this.linkQuery = q;
    if (q === undefined) {
      this.pickerOpen = false;
      this.pickerDismissedAt = -1;
      return;
    }
    if (q.start === this.pickerDismissedAt) {
      return;
    }
    this.pickerQuery = q.query;
    try {
      this.pickerItems = LibraryApi.of(getContext(this)).quickSwitch(q.query, PICKER_LIMIT)
        .filter((i: LibraryItem) => i.kind === 'note' || i.kind === 'notebook' || i.kind === 'file')
        .filter((i: LibraryItem) => i.path !== this.session.path);
    } catch (e) {
      this.pickerItems = [];
    }
    this.pickerOpen = true;
  }

  /** Completes "[[query" with the chosen name and closes the brackets. */
  private pickLink(name: string): void {
    const q = this.linkQuery;
    this.pickerOpen = false;
    if (q === undefined) {
      return;
    }
    const text = this.session.text;
    const end = q.start + q.query.length;
    const closed = text.substring(end, end + 2) === ']]';
    const insert = closed ? name : `${name}]]`;
    this.applyEdit(new LineEdit(q.start, q.query.length, insert, q.start + name.length + 2));
    this.linkQuery = undefined;
  }

  private runAction(kind: string, start: number, end: number): void {
    const raw = this.session.text.substring(start, end);
    switch (kind) {
      case 'taskopen':
      case 'taskdone':
        this.toggleTask(start, kind === 'taskopen');
        break;
      case 'wikilink':
      case 'embed':
        this.openTarget(wikiTarget(raw));
        break;
      case 'tag':
        this.onOpenTag(raw.replace(/^#/, ''));
        break;
      case 'link':
        this.openUrlOrNote(linkUrl(raw));
        break;
      default:
        this.openUrlOrNote(raw);
    }
  }

  private followReadingLink(link: ReadingLink): void {
    switch (link.action) {
      case 'create':
        this.openTarget(link.value);
        break;
      case 'tag':
        this.onOpenTag(link.value);
        break;
      case 'external':
        this.openExternal(link.value);
        break;
      default: {
        const api = LibraryApi.of(getContext(this));
        if (api.find(link.value) !== undefined) {
          this.openPath(link.value);
        } else {
          this.openTarget(link.value);
        }
      }
    }
  }

  private openUrlOrNote(url: string): void {
    if (/^[a-z][a-z0-9+.-]*:/i.test(url)) {
      this.openExternal(url);
      return;
    }
    const decoded = decodeURIComponent(url.split('#')[0]);
    const folder = folderOf(this.session.path);
    const relative = folder.length > 0 ? `${folder}/${decoded}` : decoded;
    const api = LibraryApi.of(getContext(this));
    if (api.find(relative) !== undefined) {
      this.openPath(relative);
    } else {
      this.openTarget(decoded.replace(/\.md$/i, ''));
    }
  }

  /** MD-05: open the note a link points to, or create it next to this note when it is missing. */
  private openTarget(target: string): void {
    const name = target.split('#')[0].split('|')[0].trim();
    if (name.length === 0) {
      return;
    }
    const api = LibraryApi.of(getContext(this));
    try {
      const found = api.resolve(name, this.session.path);
      if (found.length > 0) {
        this.openPath(found);
        return;
      }
      const leaf = name.substring(name.lastIndexOf('/') + 1);
      const created = api.createNote(folderOf(this.session.path), leaf);
      bumpLibrary();
      this.openPath(created.path);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'open link failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private openPath(path: string): void {
    if (path === this.session.path) {
      return;
    }
    this.session.saveNow();
    this.onOpenNote(path, -1);
  }

  private openExternal(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'openLink failed: %{public}s', e.message);
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'openLink failed: %{public}s', errorText(e));
    }
  }

  // M6 actions: blocks, templates, tasks, slides

  private insertAtLine(snippet: string, caretInSnippet: number): void {
    const text = this.session.text;
    const caret = this.caretText();
    const b = lineBounds(text, caret);
    const lineEmpty = text.substring(b[0], b[1]).trim().length === 0;
    const at = lineEmpty ? b[0] : b[1];
    const lead = lineEmpty ? '' : '\n';
    const insert = `${lead}${snippet}`;
    this.applyEdit(new LineEdit(at, lineEmpty ? b[1] - b[0] : 0, insert, at + lead.length + caretInSnippet));
  }

  // M9: drops from the other side of a split view or another app

  /**
   * Text goes in at the caret; an image, or a lasso selection drawn as a picture, is copied
   * into the note's folder and embedded on its own line.
   */
  private dropHere(event: DragEvent): void {
    const content = readDrop(event);
    if (content.isEmpty() || !this.loaded) {
      event.setResult(DragResult.DROP_DISABLED);
      return;
    }
    if (content.inkj.length > 0 || content.images.length > 0) {
      this.embedDropped(content);
    } else {
      const at = this.caretText();
      this.applyEdit(new LineEdit(at, 0, content.text, at + content.text.length));
    }
    event.setResult(DragResult.DRAG_SUCCESSFUL);
  }

  private async embedDropped(content: DropContent): Promise<void> {
    const dir = getContext(this).cacheDir;
    const name = `Drop ${Date.now()}`;
    let file = '';
    if (content.inkj.length > 0) {
      file = await svgToPng(fragmentSvg(content.inkj), dir, name);
    }
    if (file.length === 0 && content.images.length > 0) {
      file = copyDropped(content.images[0], dir, name);
    }
    if (file.length === 0) {
      return;
    }
    this.embedFile(file);
  }

  /** Copies an image file next to the note and embeds it on a line of its own. */
  private embedFile(file: string): void {
    try {
      const item = LibraryApi.of(getContext(this)).importFile(file, folderOf(this.session.path));
      const slash = item.path.lastIndexOf('/');
      const embed = `![[${slash < 0 ? item.path : item.path.substring(slash + 1)}]]`;
      this.insertAtLine(embed, embed.length);
      bumpLibrary();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'drop into note failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private insertCallout(type: string): void {
    const snippet = calloutSnippet(type, '', this.calloutFoldable);
    this.insertAtLine(snippet, snippet.length);
  }

  private insertBlock(id: string): void {
    switch (id) {
      case 'table':
        this.insertAtLine('| Column | Column |\n| --- | --- |\n|  |  |', 36);
        break;
      case 'math':
        this.insertAtLine('$$\n\n$$', 3);
        break;
      case 'mermaid':
        this.insertAtLine('```mermaid\ngraph TD\n  A --> B\n```', 19);
        break;
      case 'codeblock':
        this.insertAtLine('```\n\n```', 3);
        break;
      case 'columns':
        this.insertAtLine(':::: columns\n::: column\n\n:::\n::: column\n\n:::\n::::', 24);
        break;
      case 'template':
        this.templateSheet = true;
        break;
      case 'embed':
        // The note picker opens at `![[`; the name chosen closes it as ![[Name]] (notes, notebooks and files).
        this.insertAtLine(EMBED_START, EMBED_START.length);
        break;
      case 'date': {
        const today = isoOfMs(Date.now());
        const caret = this.caretText();
        this.applyEdit(new LineEdit(caret, 0, today, caret + today.length));
        break;
      }
      case 'ink':
        this.insertInkBlock();
        break;
      default:
        break;
    }
  }

  private insertInkBlock(): void {
    const create = InkBlockHost.create;
    if (create === null) {
      return;
    }
    this.session.saveNow();
    try {
      const embed = create(this.session.path);
      this.insertAtLine(embed, embed.length);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'ink block failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private openAi(mode: string): void {
    this.session.saveNow();
    this.aiMode = mode;
    this.aiSheet = true;
  }

  /** "Insert" (AUD-16): after the front matter and title, as one undoable edit. */
  private insertSummary(markdown: string): void {
    const text = this.session.text;
    const at = insertOffset(text);
    const block = insertBlock(markdown, text, at);
    this.applyEdit(new LineEdit(at, 0, block, at + block.length));
  }

  /** A source card: a line of this note moves the cursor there; anything else opens in the app. */
  private openAiSource(p: AiPassage): void {
    this.aiSheet = false;
    const t: SourceTarget = targetOf(p);
    if (t.path === this.session.path && t.line >= 0) {
      this.jumpTo(offsetOfLine(this.session.text, t.line));
      return;
    }
    this.onOpenNote(t.path, t.page >= 0 ? t.page : t.line);
  }

  private insertTemplateResult(result: TemplateResult): void {
    this.templateSheet = false;
    if (result.warning !== undefined && result.warning !== null && result.warning.length > 0) {
      this.toast(result.warning);
    }
    const caret = this.caretText();
    const cur = result.cursor;
    const inside = cur === undefined || cur === null ? result.text.length : cur;
    this.applyEdit(new LineEdit(caret, 0, result.text, caret + inside));
  }

  /** MD-12: a note in the daily notes folder, or named like a date. */
  private isDaily(): boolean {
    const folder = settingString(appLibrary(getContext(this)), KnowledgeKeys.DAILY_FOLDER, 'Daily notes');
    return (folder.length > 0 && this.session.path.startsWith(`${folder}/`)) || /^\d{4}-\d{2}-\d{2}/.test(this.title);
  }

  private openAdjacentDaily(step: number): void {
    const item = Knowledge.of(getContext(this)).adjacentDaily(this.session.path, step);
    if (item === undefined) {
      this.toast(step < 0 ? $r('app.string.kn_no_earlier_daily') : $r('app.string.kn_no_later_daily'));
      return;
    }
    this.openPath(item.path);
  }

  /**
   * Present (MD-20): a note with `---` lines at once. One without asks where its slides end (flow 3
   * `3:md-present-split`), unless its headings make no difference: then it is one slide that scrolls.
   */
  private present(): void {
    this.session.saveNow();
    const text = this.session.text;
    if (asksSlideSplit(text)) {
      this.splitSheet = true;
      return;
    }
    this.startPresenting(text, !hasSlideBreaks(text));
  }

  private startPresenting(text: string, whole: boolean): void {
    this.presentText = text;
    this.presentWhole = whole;
    this.presenting = true;
  }

  /** Block options › Line numbers in code: the setting of every code block; only the reading view draws them. */
  private setCodeNumbers(on: boolean): void {
    if (on === this.codeNumbers) {
      return;
    }
    this.codeNumbers = on;
    setSettingBool(appLibrary(getContext(this)), KnowledgeKeys.MD_LINE_NUMBERS, on);
    if (on) {
      this.toast($r('app.string.okr3_numbers_reading'));
    }
  }

  /** Block options › Make a base instead: the query as a base next to the note, embedded in its place (one undo). */
  private makeBase(): void {
    const text = this.session.text;
    const block = this.live.codeAt(text, this.caretText());
    const yaml = block !== undefined && block.kind === 'dataview' ? dataviewBase(blockSource(text, block)) : '';
    if (block === undefined || yaml.length === 0) {
      return;
    }
    try {
      const k = Knowledge.of(getContext(this));
      const item = k.newBase(folderOf(this.session.path), this.title, 'all');
      const base = k.openText(item.path);
      base.setText(yaml);
      base.save();
      const embed = `![[${lastSegment(item.path)}]]`;
      const end = text.substring(block.start, block.end).endsWith('\n') ? '\n' : '';
      this.applyEdit(new LineEdit(block.start, block.end - block.start, `${embed}${end}`, block.start + embed.length));
      this.session.saveNow();
      bumpLibrary();
      this.toast($r('app.string.okr3_made_base'));
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'make a base failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private copyCode(): void {
    const text = this.session.text;
    const b = this.live.codeAt(text, this.caretText());
    if (b === undefined) {
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, blockSource(text, b));
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.toast($r('app.string.kn_copied'));
      }).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'copy failed: %{public}s', e.message);
      });
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
  }

  private plainDates(): boolean {
    return settingString(appLibrary(getContext(this)), KnowledgeKeys.TASKS_SYNTAX, 'tasks') === PLAIN_DATES;
  }

  private dataviewTasks(): boolean {
    return settingString(appLibrary(getContext(this)), KnowledgeKeys.TASKS_SYNTAX, 'tasks') === 'dataview';
  }

  /** LRN-01/02: a checklist moves checked items down; a task with fields gets ✅ and its next repeat. */
  private toggleTask(start: number, check: boolean): void {
    const text = this.session.text;
    const caret = this.caretText();
    const lineNo = lineOfOffset(text, start);
    let next = text;
    const lib = appLibrary(getContext(this));
    if (isChecklist(text)) {
      next = toggleChecklistLine(text, lineNo, settingBool(lib, KnowledgeKeys.CHECKLIST_MOVE, true));
    } else {
      const b = lineBounds(text, start);
      const line = text.substring(b[0], b[1]);
      const parsed: ParsedTask | undefined = parseTaskLine(line);
      const hasFields = parsed !== undefined && formatFields(parsed.fields, '', false).length > 0;
      if (hasFields) {
        const lines = toggleTaskLine(line, isoOfMs(Date.now()), this.dataviewTasks());
        next = text.substring(0, b[0]) + lines.join('\n') + text.substring(b[1]);
      } else {
        next = text.substring(0, start + 1) + (check ? 'x' : ' ') + text.substring(start + 2);
      }
    }
    if (next === text) {
      return;
    }
    const change: TextChange = diffText(text, next);
    this.applyEdit(new LineEdit(change.start, change.removed, change.insert, Math.min(caret, next.length)));
  }

  private openDateSheet(): void {
    const text = this.session.text;
    const b = lineBounds(text, this.caretText());
    const t = parseTaskLine(text.substring(b[0], b[1]));
    if (t === undefined) {
      return;
    }
    this.dateFields = t.fields;
    this.dateSheet = true;
  }

  private applyTaskFields(fields: TaskFields): void {
    this.dateSheet = false;
    const text = this.session.text;
    const caret = this.caretText();
    const b = lineBounds(text, caret);
    const line = text.substring(b[0], b[1]);
    const next = rewriteTaskLine(line, fields, this.dataviewTasks());
    if (next !== line) {
      this.applyEdit(new LineEdit(b[0], b[1] - b[0], next, b[0] + next.length));
    }
  }

  /** LRN-02 step 3: a date typed in words on a task line becomes a suggestion chip. */
  private suggestDate(caret: number): void {
    const text = this.session.text;
    const b = lineBounds(text, caret);
    const line = text.substring(b[0], b[1]);
    const t = parseTaskLine(line);
    if (t === undefined || !settingBool(appLibrary(getContext(this)), KnowledgeKeys.TASKS_NATURAL, true)) {
      this.pendingDate = undefined;
      this.dateHint = '';
      return;
    }
    const lang = langOf(AppSettings.languageTag());
    const found = parseNaturalDate(line.substring(0, caret - b[0]), lang, Date.now());
    if (found === undefined || found.end !== caret - b[0]) {
      this.pendingDate = undefined;
      this.dateHint = '';
      return;
    }
    this.pendingDate = {
      start: found.start + b[0],
      end: found.end + b[0],
      date: found.date,
      time: found.time,
      recurrence: found.recurrence
    };
    this.pendingDateLine = lineOfOffset(text, caret);
    const time = found.time !== undefined && found.time !== null ? ` ${found.time}` : '';
    this.dateHint = `${shortDateLabel(found.date, lang)}${time}`;
  }

  private acceptDateHint(): void {
    const d = this.pendingDate;
    this.pendingDate = undefined;
    this.dateHint = '';
    if (d === undefined) {
      return;
    }
    const time = d.time !== undefined && d.time !== null ? d.time : '';
    // Settings › Markdown › Write dates as: Plain date: the date as text, no field.
    if (this.plainDates()) {
      const plain = plainDateText(d.date, time);
      this.applyEdit(new LineEdit(d.start, d.end - d.start, plain, d.start + plain.length));
      return;
    }
    const fields: TaskFields = {
      due: d.date,
      recurrence: d.recurrence,
      reminder: time.length > 0 ? `${d.date} ${time}` : null,
      priority: 0
    };
    const insert = formatFields(fields, '', this.dataviewTasks());
    this.applyEdit(new LineEdit(d.start, d.end - d.start, insert, d.start + insert.length));
  }

  // Other actions

  private setMode(mode: NoteView): void {
    if (this.editorMode === 'simple' && mode !== 'live') {
      // Source or Reading asked for in Simple (Note info › Edit as YAML): this note goes to
      // Advanced, which has them (#184).
      AppSettings.editorModes().choose('advanced', this.session.path, false);
      this.editorMode = 'advanced';
      this.readProps(this.session.text);
    }
    if (mode === this.mode) {
      return;
    }
    this.session.saveNow();
    if (this.richReady) {
      this.resumeCaret = this.caretText();
    }
    this.richReady = false;
    this.webReady = false;
    this.pickerOpen = false;
    this.mode = mode;
    AppSettings.setViewFor(this.session.path, mode);
  }

  /** The choice from the mode sheet (#184); Advanced comes back in the view last used for this note. */
  private setEditorMode(mode: MdEditorMode, forEveryNote: boolean): void {
    AppSettings.editorModes().choose(mode, this.session.path, forEveryNote);
    if (mode === this.editorMode) {
      return;
    }
    this.editorMode = mode;
    this.readProps(this.session.text);
    const view: NoteView = mode === 'simple' ? 'live' : AppSettings.viewFor(this.session.path);
    if (view !== this.mode) {
      this.setMode(view);
    } else if (this.richReady) {
      this.applyStyledText(this.caretText());
    }
  }

  /** The Simple bar's Bold, List, Checklist, Link, Photo and Handwriting. */
  private simpleAction(id: string): void {
    switch (id) {
      case 'bold':
        this.format('bold');
        break;
      case 'list':
        this.format('bullet');
        break;
      case 'checklist':
        this.format('task');
        break;
      case 'link':
        this.format('wikilink');
        break;
      case 'photo':
        this.pickImage();
        break;
      case 'handwriting':
        this.insertInkBlock();
        break;
      default:
        break;
    }
  }

  private modeIcon(): string {
    switch (this.mode) {
      case 'source':
        return IconPaths.source;
      case 'reading':
        return IconPaths.reading;
      default:
        return IconPaths.text;
    }
  }

  /** A phone: the views under More, Insert at the end of the format bar (flow 3 M2, M3). */
  private onPhone(): boolean {
    return Breakpoints.isPhone(this.bp());
  }

  private toggleInfo(): void {
    this.setSide(toggleSide(this.side(), SIDE_INFO, this.usesSidePanel()));
  }

  /** AUD-23: the note's views; the note is saved first, so a view is made from what is on screen. */
  private toggleViews(): void {
    if (!this.viewsOpen) {
      this.session.saveNow();
    }
    this.setSide(toggleSide(this.side(), SIDE_VIEWS, this.usesSidePanel()));
  }

  private side(): NoteSide {
    const panel = this.infoOpen ? SIDE_INFO : this.viewsOpen ? SIDE_VIEWS : this.listenOpen ? SIDE_LISTEN :
      this.cardsOpen ? SIDE_CARDS : '';
    const sheet = this.listenSheet ? SIDE_LISTEN : this.viewsSheet ? SIDE_VIEWS : this.cardsSheet ? SIDE_CARDS :
      this.infoSheet ? SIDE_INFO : '';
    return NoteSide.of(panel, sheet);
  }

  private setSide(s: NoteSide): void {
    this.infoOpen = s.panel === SIDE_INFO;
    this.viewsOpen = s.panel === SIDE_VIEWS;
    this.listenOpen = s.panel === SIDE_LISTEN;
    this.cardsOpen = s.panel === SIDE_CARDS;
    this.infoSheet = s.sheet === SIDE_INFO;
    this.viewsSheet = s.sheet === SIDE_VIEWS;
    this.listenSheet = s.sheet === SIDE_LISTEN;
    this.cardsSheet = s.sheet === SIDE_CARDS;
  }

  /**
   * Make cards from this note, or from one of its views (`source`, the view's file): the decks as Study lists them,
   * the one named like the note's folder first.
   */
  private openCardsFromNote(source: string = ''): void {
    this.session.saveNow();
    this.cardsSource = source.length > 0 ? source : this.session.path;
    const names = new Map<string, string>();
    this.cardsDecks = deckFilesOf(getContext(this), names);
    this.cardsNames = names;
    this.cardsDeck = deckForFolder(folderOfPath(this.session.path), this.cardsDecks, names);
    this.setSide(openSide(this.side(), SIDE_CARDS, this.usesSidePanel()));
  }

  /** LRN-16: the drafts of this note's cards; Study now goes to Study (Apple #873, provisional). */
  @Builder
  cardsBody() {
    if (this.cardsOpen || this.cardsSheet) {
      Column() {
        CardsFromNoteSheet({
          phone: this.onPhone(),
          decks: this.cardsDecks,
          deckNames: this.cardsNames,
          firstDeck: this.cardsDeck,
          fixedNote: this.cardsSource,
          onStudy: (deckFile: string, deckName: string) => {
            this.setSide(closeSide(this.side(), SIDE_CARDS));
            const study = this.onOpenStudy;
            if (study !== undefined) {
              study();
            }
          },
          onClose: () => {
            this.setSide(closeSide(this.side(), SIDE_CARDS));
          }
        })
      }
      .id('cardsFromThisNote')
    }
  }

  /** "Key points copied to the note." with Undo, for a few seconds or until the next edit. */
  private showCopyUndo(viewName: string): void {
    try {
      this.copyUndoText = getContext(this).resourceManager.getStringByNameSync('ai_views_copied_note', viewName);
    } catch (e) {
      return;
    }
    clearTimeout(this.copyUndoTimer);
    this.copyUndoTimer = setTimeout(() => {
      this.hideCopyUndo();
    }, COPY_UNDO_MS);
  }

  private hideCopyUndo(): void {
    clearTimeout(this.copyUndoTimer);
    this.copyUndoText = '';
  }

  private closeViews(): void {
    this.setSide(closeSide(this.side(), SIDE_VIEWS));
  }

  /** Listen reads aloud with the device's voices; it is not an AI feature, but the core's script needs its assistant. */
  private listenShows(): boolean {
    const ai = aiOf(appLibrary(getContext(this)));
    return this.session.path.length > 0 && ai !== undefined && typeof ai.listenScript === 'function';
  }

  /**
   * Listen to the note (More › Listen: beside the text, or a sheet) or to a view (`markdown` and its name, from the
   * Views panel: a sheet over it, as on Apple and Android). The note is saved first, so it reads what is on screen.
   */
  private openListen(markdown: string, viewName: string): void {
    this.session.saveNow();
    this.listenMarkdown = markdown;
    this.listenView = viewName;
    this.listenCount++;
    this.setSide(markdown.length > 0 ? sheetOver(this.side(), SIDE_LISTEN) :
      openSide(this.side(), SIDE_LISTEN, this.usesSidePanel()));
  }

  /** AUD-26: Listen to the note, or to the view chosen in the Views panel; Save as recording keeps it next to it. */
  @Builder
  listenBody() {
    ListenPanel({
      path: this.session.path,
      title: this.title,
      notebookId: '',
      markdown: this.listenMarkdown,
      viewName: this.listenView,
      openCount: this.listenCount,
      onClose: () => {
        this.setSide(closeSide(this.side(), SIDE_LISTEN));
      },
      onSaved: () => bumpLibrary()
    })
  }

  /** Note views (AUD-23, flow 14 S5 and S6): the note's views as tabs, beside the text or in a sheet. */
  @Builder
  viewsPanel() {
    Column() {
      NoteViewsPanel({
        paneBreakpoint: this.paneBreakpoint,
        path: this.session.path,
        onListen: (markdown: string, viewName: string) => this.openListen(markdown, viewName),
        onClose: () => this.closeViews(),
        onOpenSource: (path: string, pageId: string) => {
          // A source in this note stays here; another note or notebook opens.
          if (path !== this.session.path) {
            this.closeViews();
            this.openPath(path);
          }
        },
        ownsCopyNotice: true,
        onMakeCards: this.onOpenStudy !== undefined ? (viewPath: string) => this.openCardsFromNote(viewPath) :
          undefined,
        onCopied: (copy: AiViewCopy | null, viewName: string) => {
          // The core put the view at the end of this note (one undo step): the editor takes it in.
          if (copy === null) {
            this.onRemoteChange(this.session.path);
            this.showCopyUndo(viewName);
          }
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  private jumpTo(offset: number): void {
    this.infoSheet = false;
    if (this.mode === 'reading') {
      this.resumeCaret = offset;
      this.setMode('live');
      return;
    }
    if (this.richReady) {
      this.rich.setCaretOffset(this.live.map.toDisplay(offset));
    }
  }

  private rename(name: string): void {
    this.renaming = false;
    if (name === this.title) {
      return;
    }
    this.session.saveNow();
    try {
      const api = LibraryApi.of(getContext(this));
      // Flow 3 M11: the core updates the links to the note; the toast says how many (counted before the rename).
      let links: LinkRef[] = [];
      try {
        links = api.backlinks(this.session.path);
      } catch (e) {
        links = [];
      }
      const item = api.rename(this.session.path, name);
      this.session.movedTo(item.path, item.name);
      this.title = item.name;
      bumpLibrary();
      this.onRenamed(item.path);
      if (links.length > 0) {
        const notes = new Set<string>(links.map((r: LinkRef) => r.sourcePath)).size;
        const tag = AppSettings.localeTag();
        this.toast($r('app.string.f3_renamed_links', links.length.toLocaleString(tag), notes.toLocaleString(tag)));
      }
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'rename failed: %{public}s', errorText(e));
      this.toast($r('app.string.name_taken', name));
    }
  }

  /** Flow 3: the note as a template, in the templates folder; the gallery offers it from now on. */
  private saveNoteAsTemplate(): void {
    this.session.saveNow();
    try {
      const folder = Knowledge.of(getContext(this)).templatesFolder();
      const item = saveAsTemplate(LibraryApi.of(getContext(this)), folder, templateName(this.title, 'Template'),
        this.session.text);
      bumpLibrary();
      this.toast($r('app.string.okr3_saved_template', item.name));
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'save as template failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private trashNote(): void {
    this.session.saveNow();
    try {
      LibraryApi.of(getContext(this)).trash(this.session.path);
      bumpLibrary();
      this.toast($r('app.string.toast_moved_to_trash'));
      this.onClose();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'trash note failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private close(): void {
    this.session.saveNow();
    this.onClose();
  }

  /** A new note that kept its "Untitled" name takes its first heading as its name when it closes. */
  private nameFromHeading(path: string): void {
    try {
      const untitled = getContext(this).resourceManager.getStringSync($r('app.string.untitled_note').id);
      const renamed = appLibrary(getContext(this)).titleFromHeading(path, untitled);
      if (renamed !== null && renamed !== undefined) {
        bumpLibrary();
        // M9: a tab of the note follows the new name.
        this.onRenamed(renamed.path);
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'name from heading: %{public}s', errorText(e));
    }
  }

  private usesSidePanel(): boolean {
    return this.bp() === Breakpoints.LG;
  }

  /** HDS sizes: note info and the views stay open across a fold, rotation or divider, as a side panel or a sheet. */
  private keepInfo(): void {
    this.setSide(keepSide(this.side(), this.usesSidePanel()));
  }

  /** The wide title bar (the views on a track); while a fold splits the editor, the compact one with a menu. */
  private wideTitleBar(): boolean {
    return this.usesSidePanel() && !FoldState.parse(this.foldsJson).splits(this.editorBox);
  }

  /** How far the floating format bar moves to sit wholly in one half of a split window; 0 on a flat screen. */
  private formatBarFoldShift(): number {
    if (this.formatBarW <= 0) {
      return 0;
    }
    const center = (this.formatRowBox.left + this.formatRowBox.right) / 2;
    const box: FoldRect = {
      left: center - this.formatBarW / 2, top: this.formatRowBox.top,
      right: center + this.formatBarW / 2, bottom: this.formatRowBox.bottom
    };
    return FoldState.parse(this.foldsJson).shift(box);
  }

  // Flow 3: the property chips, Note info's additions and the image button

  /** Reads the note's properties and the chips the live view draws under the title. */
  private readProps(text: string): void {
    this.props = noteProperties(text);
    this.webSource = webNoteSource(text);
    this.noteFont = noteFontOf(this.props);
    this.chipItems = propertyChips(this.props);
    const dark = this.isDark();
    // #184: Simple has no chips; the properties stay in Note info.
    this.live.setChips(this.editorMode === 'simple' ? [] : this.chipItems.map((chip: PropChip): LineChip => {
      const colors = this.chipColors(chip);
      return new LineChip(this.chipLabel(chip), colors[0], colors[1], dark);
    }));
  }

  /** "#lab" for a tag, "Oct 25, 2026" for a date, the value for others. */
  private chipLabel(chip: PropChip): string {
    if (chip.kind === 'tag') {
      return isolate(`#${chip.value}`);
    }
    if (chip.kind === 'date') {
      const ms = msOf(parseDate(chip.value), '');
      return Number.isNaN(ms) ? chip.value : formatMoment('MMM D, YYYY', ms, langOf(AppSettings.languageTag()));
    }
    return isolate(chip.value);
  }

  /** [background, text]: a status on its tone (as the bases draw it), tags on the accent. */
  private chipColors(chip: PropChip): string[] {
    const c = this.c();
    if (chip.kind === 'status') {
      const tones = statusColors(chip.value, c);
      return tones.length > 0 ? [tones[0], tones[1]] : [c.surfaceSunken, c.onSurfaceMuted];
    }
    if (chip.kind === 'tag') {
      return [c.accentContainer, c.onAccentContainer];
    }
    return [c.surfaceSunken, c.onSurface];
  }

  /** A tap on chip i: a tag opens its notes, any other chip Note info. */
  private tapChip(index: number): void {
    if (index < 0 || index >= this.chipItems.length) {
      return;
    }
    const chip = this.chipItems[index];
    // Flow 3 M1 (Ali, 26 Nov 2026): a tag chip opens its notes; every other chip opens Note info (status cycles only in
    // the bases' tables).
    if (chip.kind === 'tag') {
      this.onOpenTag(chip.value);
      return;
    }
    this.toggleInfo();
  }

  /** The whole text as one undoable edit; the caret keeps its place in the text after the change. */
  private setNoteText(next: string): void {
    const text = this.session.text;
    if (next === text) {
      return;
    }
    const ch = diffText(text, next);
    const caret = this.richReady && this.mode !== 'reading' ? this.caretText() : 0;
    const at = caret > ch.start ? Math.max(ch.start, caret + ch.insert.length - ch.removed) : caret;
    this.applyEdit(new LineEdit(ch.start, ch.removed, ch.insert, at));
  }

  /** Note info's "Add property". */
  private addProperty(key: string, value: string): void {
    const text = this.session.text;
    this.setNoteText(value.length > 0 ? setFrontmatterValue(text, key, value) : setFrontmatterLine(text, key, `${key}: ""`));
  }

  /** Note info's "Add tag": the tag joins the `tags` list. */
  private addTag(raw: string): void {
    const tag = cleanTag(raw);
    if (tag.length > 0) {
      this.setNoteText(withTag(this.session.text, this.props, tag));
    }
  }

  /** The formatting bar's image: the photo picker, then the image copied next to the note and embedded. */
  private async pickImage(): Promise<void> {
    let uri = '';
    try {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      const result = await new photoAccessHelper.PhotoViewPicker().select(options);
      if (result.photoUris.length === 0) {
        return;
      }
      uri = result.photoUris[0];
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'photo picker failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
      return;
    }
    const file = copyDropped(uri, getContext(this).cacheDir, pickedName(uri));
    if (file.length === 0) {
      this.toast($r('app.string.toast_failed'));
      return;
    }
    this.embedFile(file);
  }

  private fmt(r: Resource, ...args: string[]): string {
    try {
      return getContext(this).resourceManager.getStringSync(r.id, ...args);
    } catch (e) {
      return '';
    }
  }

  // UI-28: Look up, Translate and Search the web from the text menu (f3-m12 "Text selection: translate").

  /** The text the editor shows between two offsets (folded blocks are pictures there, not Markdown). */
  private shownText(start: number, end: number): string {
    if (!this.richReady || end <= start) {
      return '';
    }
    return this.rich.getStyledString().getString().substring(start, end);
  }

  private shownSelection(): string {
    if (!this.richReady) {
      return '';
    }
    const caret = this.rich.getCaretOffset();
    const sel = this.rich.getSelection();
    const a = sel.start ?? caret;
    const b = sel.end ?? caret;
    return this.shownText(Math.min(a, b), Math.max(a, b));
  }

  private selectionTool(tool: SelectionTool, text: string): void {
    new SelectionToolsPresenter(getContext(this) as common.UIAbilityContext, this.c().accent,
      (message: ResourceStr) => this.toast(message)).run(tool, text);
  }

  private toast(message: ResourceStr): void {
    try {
      inkToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'toast failed');
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
