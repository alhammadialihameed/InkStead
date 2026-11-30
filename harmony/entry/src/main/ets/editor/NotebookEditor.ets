// SPDX-License-Identifier: GPL-3.0-or-later

import { EDITOR_BUILDS_KEY, EditorBuilds } from './EditorBuilds';
import { WindowSync } from '../common/WindowSync';
import { common, abilityAccessCtrl } from '@kit.AbilityKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import BuildProfile from 'BuildProfile';
import {
  AudioHit,
  InkLibrary,
  LinkRef,
  MadeCard,
  MathCandidate,
  MathRecognition,
  PageMoment,
  DeletedPage,
  PageSummary,
  PenPreset,
  PenTool,
  RecordingInfo,
  Rect,
  SourceHit,
  ReplayMode,
  ReplaySettings,
  StampedItem,
  AiPassage,
  NoteVersion,
  HandwritingHeading,
  PagePaper,
  StrokeView,
  AiChat,
  AiViewCopy,
  RecognizedWord
} from 'libinkstead_ohos.so';
import { paperColorName, plainPaper, withHandwriting } from './Paper';
import { HistoryPanel } from '../history/HistoryPanel';
import { PartVersion } from '../history/HistoryLogic';
import {
  CanvasLibrary, CanvasNotebook, CanvasObject, emptySelection, EraseFilter, LayerInfo, LineStyle, MirrorAxis,
  OutlineItem, PageSummaryM4, Sticker, StickerPack
} from '../canvas/CanvasApi';
import { CanvasHandle } from '../canvas/CanvasHandle';
import { jStr, jStrs, parseJson, tableCellAt } from '../canvas/CanvasObjects';
import { CanvasIcons } from '../canvas/CanvasIcons';
import { copyText, openWebUrl, pickPhoto, PickedImage, pickVideo, savePdf } from '../canvas/EditorKits';
import { imageSize, newCheckbox, newFrame, newImage, newLinkArea, newLinkCard, newSticker, newTable, newTextWith, placeAt,
  TABLE_COL_W, TABLE_ROW_H } from '../canvas/Inserts';
import { LinkSheet, PdfExportSheet, StickerSheet, TablePicker } from '../canvas/InsertSheets';
import { LayersPanel, OutlinePanel, SidebarTabs } from '../canvas/StructurePanels';
import { TextBoxEditor } from '../canvas/TextBoxEditor';
import { SelectionTool, toolOffered } from '../selection/SelectionText';
import { selectionToolsOf } from '../selection/SelectionActions';
import { SelectionToolsPresenter } from '../selection/SelectionTools';
import { readPageForSearch } from './PageRecognizer';
import { LaserPanel, MoreToolsPanel, ShapePanel, TapePanel } from '../canvas/ToolPanels';
import { ToolSettings } from '../canvas/ToolSettings';
import { CanvasPrefs } from '../canvas/CanvasPrefs';
import { AudioPrefs } from '../audio/AudioPrefs';
import { defaultRuler } from '../canvas/ToolsMath';
import { AppSettings } from '../common/AppSettings';
import { Breakpoints } from '../common/Breakpoints';
import { boxOf, clearOfCrease, FoldState } from '../common/Folds';
import { FoldRect } from 'inkdesign';
import { DeviceSettings } from '../common/DeviceSettings';
import { panelAtEnd, popoverSide, PopoverSide, TipId, WritingHand } from '../common/Onboarding';
import { i18n } from '@kit.LocalizationKit';
import { InkIcon } from '../components/InkIcon';
import { NamePrompt } from '../components/Overlays';
import { appLibrary, builtinTemplates } from '../core/CoreBridge';
import { aiIsOn, aiOf, askRecordingShows, askSelectionShows, cardsFromNoteShows, noteViewsShow } from '../ai/AiDevice';
import { NoteViewsPanel } from '../ai/NoteViews';
import { AskSelectionCard } from '../ai/AskSelection';
import { AskRecordingPanel } from '../ai/AskRecordingPanel';
import { keepsInMemory, NotebookPrivacy } from '../ai/AskRecordingModel';
import { PendingQuestionsCenter } from '../ai/PendingQuestionsDisk';
import { DeviceStore } from '../knowledge/DeviceStore';
import { parentOf, SourceTarget, targetOf } from '../ai/AiModel';
import { AiPanel } from '../ai/AiPanel';
import { SyncCenter } from '../core/SyncCenter';
import { CollabCenter } from '../collab/CollabCenter';
import { PeerAvatars } from '../collab/PeerAvatars';
import { concerns, lastChangeFrom } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { STICKY_SIDE, StickyNote } from '../canvas/StickyNote';
import { PageVideo, PickedVideo } from '../canvas/PageVideo';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { InkMotion, InkPen } from '../design/Motion';
import { ReadingFont } from '../design/ReadingFont';
import { InkBlockScratch } from '../inkblock/InkBlockScratch';
import { PlannerCalendarSheet } from '../planner/PlannerCalendar';
import { dayKey } from '../planner/PlannerModel';
import { GraphSheet, MathSheet } from '../math/MathSheets';
import { hasNativeMath, MathPrefs, newFormulaJson, newGraphJson } from '../math/MathModel';
import { readFormula } from '../math/MathReader';
import { takeSearchJump } from '../search/SearchModel';
import { clockOf, FIND_INK, FIND_INK_AND_AUDIO, FindMatch, NotebookFindRules } from '../search/NotebookFind';
import { EditorController, windowKey } from './EditorController';
import { PageOverview, PageStrip, PaperSheet } from './PageOverview';
import { PageOverviewScreen } from './PageOverviewScreen';
import { replayClock, StrokeReplayTimeline } from './StrokeReplay';
import { ScanView } from '../scan/ScanView';
import { canScan, ScanNotebookTarget, SavedScan, savedMessage } from '../scan/ScanSave';
import { PageCanvas } from './PageCanvas';
import {
  DEFAULT_PEN_COLORS,
  DEFAULT_PEN_WIDTHS,
  ERASER_RADII,
  isArtPen,
  isPenTool,
  PEN_TOOLS,
  penIndex
} from './PenState';
import { DisplaySettings } from '../common/DisplaySettings';
import { EraserPanel, PenBox, ToolTray } from './ToolTray';
import { PhoneToolBar } from './PhoneToolBar';
import { hasNativeInkTools } from './InkTools';
import { AudioRecorder } from '../audio/AudioRecorder';
import { convertToAac, hasAudioDecoder, peaksLoader } from '../audio/AudioDecoder';
import { convertedPath, keptAsIs, placeholderBars } from '../audio/AudioDecodeModel';
import { hasSpeech, SpeechCenter, SpeechKeys, SpeechPrefs } from '../speech/SpeechCenter';
import { recordingAudioPath } from '../speech/SpeechModel';
import { AudioPlayer } from '../audio/AudioPlayer';
import { NowPlaying } from '../audio/NowPlaying';
import { RecordingCapsule } from '../audio/RecordingCapsule';
import { AudioPanel } from '../audio/AudioPanel';
import { ListenPanel } from '../listen/ListenPanel';
import { PlayerCapsule } from '../audio/PlayerCapsule';
import { TranscriptView } from '../speech/TranscriptView';
import { AppLockCenter } from '../encryption/AppLockCenter';
import {
  audioTimeLink,
  DEFAULT_BITRATE,
  DEFAULT_LEAD_IN_S,
  defaultReplay,
  followPage,
  leadInMs,
  markTimes,
  mmss,
  shrinkBars,
  silentSpans,
  skipSilenceTarget,
  TimeSpan
} from '../audio/AudioModel';
import { formatDateTime, lastSegment } from '../common/Format';
import { cleanPresetName, folderOf, movePreset, paperSizeName } from './EditorFlow2';
import { templateLabel } from './TemplateRenderer';
import { Announcer } from '../common/Accessibility';
import { FlashcardPanel } from '../study/FlashcardPanel';
import {
  CardDraft, CardPicking, deckNameOf, MadeHereCard, NotebookCards, OcclusionDraft, TapeMade
} from '../study/NotebookCards';
import { ReviewModel, StudyRequest } from '../study/ReviewModel';
import { ReviewSession } from '../study/ReviewSession';
import { OcclusionEditor } from '../study/OcclusionEditor';
import { Study } from '../study/StudyCore';
import { CardsFromNoteSheet } from '../study/CardsFromNoteSheet';
import { deckFilesOf, deckForFolder, folderOfPath } from '../study/CardDecks';
import { plural } from '../study/StudyText';
import { EditorCardsHost } from './EditorCards';
import { FOCUS_KEY, FocusMode } from '../study/FocusMode';
import { ComfortTintLayer, inkCover, inkDialog, inkMenu, inkSheet, lockedDialog } from '../design/SheetStyle';
import { ListMirror } from './ListMirror';
import { canAddPage, canChangePage, canDeletePage, PageMenuActions } from './PageMenuItems';
import { aiTextMenu } from '../ai/AiTextMenu';
import { ZoomWindow } from '../canvas/ZoomWindow';
import { ZOOM_AREA_HEIGHT, ZoomWindowPane } from './ZoomWindowPane';
import {
  InkButton,
  InkButtonVariant,
  InkFindBar,
  InkFlashcardLook,
  InkSettingsRow,
  InkSettingsRowKind,
  InkSidePanelLook,
  InkSlider,
  InkSwitch,
  inkPanelShadow,
  InkTagChip,
  InkTheme,
  InkTip,
  InkStickyPaper,
  InkToastView,
  InkToolbarButton,
  InkToolbarLook
} from 'inkdesign';

const PANEL_WIDTH = 280;
/** Flow 5 R3: the player's lift off the page's bottom edge, clear of the floating pen tray. */
const PLAYER_ABOVE_TRAY = 86 + Spacing.s4;
const STICKER_SIZE_PT = 96;
/** How often the open page looks for strokes from other devices while sync is on. */
const REMOTE_POLL_MS = 1000;
const CHECKBOX_SIZE_PT = 18;
/** The pack that stickers made from a selection go into (PAG-18). */
const MY_STICKERS = 'my-stickers';
/** The audio panel's width in vp, on the right side of the editor. */
const AUDIO_PANEL_WIDTH = 360;
/** Cards from this note beside the page (f6-m12): room for a card's question and its line. */
const CARDS_PANEL_WIDTH = 400;
/** The transcript beside the page (flow 5). */
const TRANSCRIPT_PANEL_WIDTH = 420;
/** Bars on the capsule's waveform, and the finer levels Skip silence reads. */
const WAVE_BARS = 48;
const SILENCE_BARS = 400;
/** The flashcard panel beside the page on a tablet. */
const CARD_PANEL_WIDTH = 340;

/** The title of an imported recording: its file name without the extension (AUD-06). */
function titleOfAudio(name: string): string {
  const i = name.lastIndexOf('.');
  return i > 0 ? name.substring(0, i) : name;
}

/**
 * The notebook editor (flow 2): title bar, the sidebar with pages, outline and layers, the page and the
 * floating pen tray with its panels. All core work goes through EditorController; the M4 canvas tools
 * appear only when the core has them.
 */
/** A dimmed More row, as Material's and HDS's disabled text. */
const MORE_DIMMED: number = 0.38;

/** One row of the note's More (#174, flow 2 `e2-more`). */
interface MoreRow {
  id: string;
  label: ResourceStr;
  icon: string;
  danger: boolean;
  shortcut: string;
  /** A switch's state; undefined for a plain row. */
  isOn?: boolean;
  /** False dims the row (read mode, a locked page; note-menu T5: dim, don't hide). */
  enabled?: boolean;
  action: () => void;
}

@Component
export struct NotebookEditor {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') @Watch('keepPanels') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  /**
   * HDS component-level breakpoint from the workspace: the pane's own (each side of a split view, sm in the floating
   * window). '' outside a split, where the window's holds. Read both through bp().
   */
  @Prop @Watch('keepPanels') paneBreakpoint: string = '';
  // Folds (docs/design-system/folds.md): the creases that split the window, in window vp.
  @StorageProp('inkstead.folds') foldsJson: string = '';
  @StorageProp('inkstead.toolbar') toolbarJson: string = '';
  // M8: Follow (SYN-26): turn to the page the person followed has open; PageCanvas shows the part
  // of it they see.
  @StorageProp('inkstead.presenceVersion') @Watch('onFollow') presenceVersion: number = 0;
  @StorageProp('inkstead.backgroundAt') @Watch('onBackground') backgroundAt: number = 0;
  @StorageProp('inkstead.settingsVersion') @Watch('reloadPresets') settingsVersion: number = 0;
  @Prop notebookId: string = '';
  /** Library path of the notebook, for sync positions, links and remote changes; '' when unknown. */
  @Prop notebookPath: string = '';
  /** Page to open first ("Continue where you left off"), '' for the first page. */
  @Prop initialPageId: string = '';
  onClose: () => void = () => {
  };
  /** Study now after Make cards from this note (LRN-16, Apple #873): the editor's tab gives way to Study. */
  onOpenStudy: () => void = () => {
  };
  /**
   * Opens another library item from a link (PAG-12): a notebook at a page, a note or a document. Without it
   * such links only say where they go.
   */
  onOpenPath: ((path: string, pageId: string) => void) | undefined = undefined;

  // Tools
  @State @Watch('onToolChanged') tool: string = 'ballpoint';
  /** The tool the screen reader last heard of; undefined while the editor opens (UI-20 item 11). */
  private spokenTool: string | undefined = undefined;
  @State penColors: string[] = DEFAULT_PEN_COLORS.slice();
  @State penWidths: number[] = DEFAULT_PEN_WIDTHS.slice();
  @State eraserPartial: boolean = false;
  @State eraserRadius: number = ERASER_RADII[1];
  @State presets: PenPreset[] = [];
  @State activePreset: string = '';
  @State penBoxOpen: boolean = false;
  // M10: the highlighter's "Fill within lines" (PEN-32) and the page menu's live math switch (AUD-21).
  @State fillMode: boolean = false;
  @State fillGapMm: number = 2;
  @State liveMathMode: string = 'off';
  @State liveMathRevision: number = 0;
  @State eraserOpen: boolean = false;
  /** shapes, tape, laser or tools: the M4 panel above the tray. */
  @State toolPanel: string = '';
  @State artPen: string = 'calligraphy';
  @State rulerOn: boolean = false;
  @State nibAngle: number = 30;
  @State watercolorWetness: number = 0.5;
  @State nibRatio: number = 6;
  @State lineStyle: string = 'solid';
  @State eraseFilter: EraseFilter = { ink: false, highlights: false, shapes: false, tape: false };
  @State scribble: boolean = true;
  @State matchCount: number = 0;

  // Document
  @State title: string = '';
  @State pages: PageSummary[] = [];
  /** Deleted pages, kept 30 days (PAG-08). */
  @State deletedPages: DeletedPage[] = [];
  /** Flow 2: headings found in the handwriting, the paper the sheet starts with, Notebook settings. */
  @State headings: HandwritingHeading[] = [];
  private pagesMirror: ListMirror<PageSummary> = new ListMirror<PageSummary>();
  private deletedMirror: ListMirror<DeletedPage> = new ListMirror<DeletedPage>();
  private headingsMirror: ListMirror<HandwritingHeading> = new ListMirror<HandwritingHeading>();
  @State paperDefaultsMode: boolean = false;
  @State paperStart: PagePaper = plainPaper();
  @State notebookSettingsSheet: boolean = false;
  @State settingsDefaults: PagePaper | null = null;
  @State settingsDirection: string = 'ltr';
  @State settingsLiveMath: boolean = false;
  @State @Watch('onZoomPage') pageIndex: number = 0;
  @StorageProp(EDITOR_BUILDS_KEY) debugBuilds: string = '';
  @State canUndo: boolean = false;
  @State canRedo: boolean = false;
  @State loaded: boolean = false;
  /** Flashcards from the lasso and occlusion cards (LRN-06, LRN-07). */
  @State cards: NotebookCards | undefined = undefined;
  /** "Lasso picks cards" (flow 6, Make A1): each lasso goes straight to the card panel. */
  @State cardPicking: boolean = false;
  /** "Peel all" on the tape card: every strip on the page is peeled. */
  @State tapePeeled: boolean = false;
  /** Flow 5: Find in this notebook, its query, Ink or Ink and audio, the matches and the one shown. */
  @State findOpen: boolean = false;
  @State findQuery: string = '';
  @State findScope: string = FIND_INK_AND_AUDIO;
  @State findMatches: FindMatch[] = [];
  @State findIndex: number = 0;
  /** The count of matches on each page, in the strip's order. */
  @State findCounts: number[] = [];
  private findTimer: number = -1;
  /** The tool the Tape pill goes back to when the tape is put away (flow 6, Main). */
  private beforeTape: string = 'ballpoint';
  @State occlusionShown: boolean = false;
  /** Flow 6, Tape A3: "Study them now", a session of just the cards the tape made. */
  @State tapeSessionShown: boolean = false;
  @State tapeSession: ReviewModel | undefined = undefined;
  /** The pictures of the "Made here" cards, written once each to the cache. */
  private madeHereUris: Map<string, string> = new Map<string, string>();
  /** Focus mode (LRN-10): the title bar and the page panel go away; the pens stay. */
  @StorageProp(FOCUS_KEY) focus: boolean = false;
  @State canvasTools: boolean = false;
  @State readMode: boolean = false;
  /** Whether one finger draws on this device now (PEN-04): the bar's switch shows it. */
  @State fingerDraws: boolean = DeviceSettings.fingerDraws();
  /** PAG-09: how this notebook's pages follow each other. */
  @State pageFlow: string = 'vertical';
  @State pageLocked: boolean = false;
  @State isBoard: boolean = false;
  @State plannerDate: string = '';
  /** Bumped when settings, layers, the outline or the page lock changed. */
  @State canvasRev: number = 0;
  /** "Back to page N" after following a link inside the notebook, or -1. */
  @State backIndex: number = -1;

  // Panels and sheets
  @State panelOpen: boolean = false;
  /** The note's More: a popup on a tablet, a sheet on a phone (#174). */
  @State moreOpen: boolean = false;
  @State moreSheet: boolean = false;
  // Flow 11: the writing hand moves the panel and the pop-ups; tips; the first-open hint.
  @StorageProp('inkstead.writingHand') hand: WritingHand = DeviceSettings.writingHand();
  @State tip: string = '';
  @State firstHint: boolean = false;
  private hintStrokes: number = 0;
  private hintTimer: number = -1;
  /** Flow 2: Notebook info, as a sheet. */
  @State infoSheet: boolean = false;
  private firstHintShown: boolean = false;
  /** Strokes on the page, for the first notebook's "Saved as" when it closes (flow 11). */
  private strokesNow: number = 0;
  @State sideTab: string = 'pages';
  @State overviewSheet: boolean = false;
  /** The page overview, every page full screen (PAG-08, `e2-overview`). */
  @State overviewShown: boolean = false;
  // Replay strokes (flow 2 `e2-replay`).
  @State replayOn: boolean = false;
  @State replayTime: number = 0;
  @State replayPlaying: boolean = false;
  @State replaySpeed: number = 1;
  @State replayHidden: string[] = [];
  @State replayDot: number[] = [];
  private replayTimeline: StrokeReplayTimeline | undefined = undefined;
  private replayTimer: number = -1;
  @State paperSheet: boolean = false;
  @State historySheet: boolean = false;
  @State paperAdding: boolean = true;
  @State paperTemplate: string = 'lined';
  /** sticker, link, linkedFrom, pdf, table or calendar */
  @State sheet: string = '';
  @State sheetOpen: boolean = false;
  // M5 formulas and graphs (AUD-18, AUD-19): what the math and graph sheets open on.
  @State mathInitial: string = '';
  @State mathEditId: string = '';
  @State mathReading: boolean = false;
  @State mathCandidates: string[] = [];
  @State mathFromText: boolean = false;
  @State mathNotRead: boolean = false;
  /** The outlines of the handwriting the sheet reads (#171). */
  @State mathInk: number[][] = [];
  @State graphId: string = '';
  @State graphJson: string = '';
  // A graph made for the graph sheet; it goes away again when the sheet closes without Save.
  private graphIsNew: boolean = false;
  private mathStrokes: string[] = [];
  private mathAt: number[] = [];
  /** M5: the AI panel (AUD-16, AUD-17), 'summary' or 'ask'. */
  @State aiSheet: boolean = false;
  /** Flow 14 S2-S4: Ask in the lasso bar, its card, and the chat Continue in Ask carries on. */
  @State askShown: boolean = false;
  @State askOpen: boolean = false;
  @State viewsShown: boolean = false;
  @State viewsOpen: boolean = false;
  private askText: string = '';
  private askChat: AiChat | undefined = undefined;
  /** AUD-25: Ask in the recording card, "Ask during the recording" beside the page (a sheet on a phone). */
  @State askRecShown: boolean = false;
  @State askRecOpen: boolean = false;
  /** The recording the panel asks about; its chat stays while the panel is closed. */
  private askRecId: string = '';
  private askRecChat: AiChat | undefined = undefined;
  private askRecPrivate: boolean = true;
  @StorageProp('inkstead.aiSwitched') @Watch('readAsk') aiSwitched: number = 0;
  @State aiMode: string = 'summary';
  @State backlinks: LinkRef[] = [];
  /** layer, outline, outlineAdd or sticker: the name prompt that is open. */
  @State prompt: string = '';
  @State promptInitial: string = '';
  @State scratchOpen: boolean = false;
  // Flow 10, Capture A3: a scan whose pages go into this notebook.
  @State scanOpen: boolean = false;
  private scanTarget: ScanNotebookTarget | undefined = undefined;

  // Text box editing
  @State editingId: string = '';
  @State editCell: string = '';
  @State editX: number = 0;
  @State editY: number = 0;
  @State editW: number = 240;
  @State viewW: number = 400;
  /** The page area in window vp, and the width of a centered tray: where the folds are measured from. */
  @State pageBox: FoldRect = { left: 0, top: 0, right: 0, bottom: 0 };
  /** The title bar's box, to keep it clear of a crease. */
  @State titleBox: FoldRect = { left: 0, top: 0, right: 0, bottom: 0 };
  @State centeredTrayW: number = 0;
  @State centeredTrayTop: number = 0;
  @State centeredTrayH: number = 0;

  // Audio (M5, AUD-01 to AUD-06)
  @State audioPanelOpen: boolean = false;
  /** LRN-16 (f6-m12 "Cards from this note", Apple #873): beside the page from md up, a sheet on a phone. */
  @State cardsNoteOpen: boolean = false;
  private cardsNoteDecks: string[] = [];
  private cardsNoteNames: Map<string, string> = new Map<string, string>();
  private cardsNoteDeck: string = '';
  /** What the cards are made from: this notebook, or one of its views (LRN-16 from a note view). */
  @State cardsNoteSource: string = '';
  /** AUD-26 Listen (f5-m12): beside the page from md up, a sheet on a phone; one flag, as the audio panel. */
  @State listenOpen: boolean = false;
  /** A note view's Markdown and name for Listen from the Views panel; empty for the notebook. */
  @State listenMarkdown: string = '';
  @State listenView: string = '';
  /** Bumped each time Listen opens, so it starts over with what it reads now. */
  @State listenCount: number = 0;
  @State recordings: RecordingInfo[] = [];
  @State selectedRec: string = '';
  @State audioPlaying: boolean = false;
  @State audioPositionMs: number = 0;
  @State audioDurationMs: number = 0;
  @State audioSpeed: number = 1;
  @State replay: ReplaySettings = defaultReplay();
  @State recording: boolean = false;
  @State recordingPaused: boolean = false;
  @State recordingElapsed: number = 0;
  @State recordingLevel: number = 0;
  /** The marks of the running recording, for the recording card's timeline (flow 5). */
  @State recordingMarks: number[] = [];
  /** Stamped strokes, shown with a dotted underline while the panel is open. */
  @State stampedIds: string[] = [];
  /** The zoom window's frame on the current page (PEN-26), x, y, width, height in pt; empty when off. */
  @State zoomFrame: number[] = [];
  /** PEN-26: each page keeps its own frame while the notebook is open. */
  private zoomFrames: Map<string, number[]> = new Map();
  private zoomPageId: string = '';
  /** The audio long-press menu: the hit and where to show it (view vp). */
  @State audioMenuHit: AudioHit | undefined = undefined;
  @State audioMenuX: number = 0;
  @State audioMenuY: number = 0;
  @State audioMenuOpen: boolean = false;
  /** Lead-in before a tapped stroke, in seconds (AUD-02). */
  @State leadInS: number = DEFAULT_LEAD_IN_S;
  /** Bumped when the recorder or player refreshes, to re-render the audio UI. */
  @State audioRev: number = 0;
  /** Flow 5: the audio capsule under the title bar, or its pill when hidden. */
  @State playerShown: boolean = true;
  /** A lasso selection with its bar is showing: the player tucks into its pill at the top (flow 5 R3). */
  @State selectionShown: boolean = false;
  /** Tools the phone's tray left out (HDS sizes): More shows them first. */
  @State trayHidden: string[] = [];
  /** Flow 5: the transcript beside the page. */
  @State transcriptOpen: boolean = false;
  /** Skip silence in the player's options (flow 5, Main). */
  @State skipSilence: boolean = false;
  /** The selected recording's waveform: its real levels once read, placeholders until then. */
  @State waveBars: number[] = [];
  private waveRec: string = '';
  private silences: TimeSpan[] = [];

  private paperPageId: string = '';
  /** More pages that get the paper of [paperPageId] (the overview's Paper). */
  private paperMorePageIds: string[] = [];
  private templates: string[] = builtinTemplates();
  private settings: ToolSettings = new ToolSettings();
  private handle: CanvasHandle = new CanvasHandle();
  private promptLayer: LayerInfo | undefined = undefined;
  private promptOutline: OutlineItem | undefined = undefined;
  private recorder: AudioRecorder | undefined = undefined;
  private player: AudioPlayer | undefined = undefined;
  private moments: PageMoment[] = [];
  private askingMic: boolean = false;
  private audioPromptRec: string = '';

  private library: InkLibrary | undefined = undefined;
  private controller: EditorController | undefined = undefined;
  private remoteListener: number = -1;
  private windowListener: number = -1;
  private windowTimer: number = -1;
  private remotePoll: number = -1;
  private reportedPage: string = '';

  /** The breakpoint this editor lays itself out by: its pane's, or its window's. */
  private bp(): string {
    return Breakpoints.effective(this.paneBreakpoint, this.breakpoint);
  }

  aboutToAppear(): void {
    const context = getContext(this);
    this.library = appLibrary(context);
    this.readAsk();
    MathPrefs.load(context);
    // Settings › Pen and canvas and › Audio, speech and AI, kept on this tablet.
    CanvasPrefs.load(context);
    CanvasPrefs.applyTo(this.settings);
    this.scribble = this.settings.scribble;
    this.watercolorWetness = this.settings.watercolorWetness;
    AudioPrefs.load(context);
    this.leadInS = AudioPrefs.leadInS();
    const c = new EditorController(this.library, context.cacheDir);
    c.onStateChanged = () => this.syncState();
    c.onError = (message: string) => this.toast(message);
    c.onSaved = () => Announcer.saved(getContext(this));
    this.controller = c;
    this.cards = new NotebookCards(Study.of(context), new EditorCardsHost(c, this.handle, this.notebookId));
    // Opened from a search hit (AUD-14): its page, or its recording once audio is ready.
    const jump = takeSearchJump(this.notebookPath);
    const jumpPage = jump !== undefined && jump.pageId.length > 0 ? jump.pageId : undefined;
    this.loaded = c.open(this.notebookId, this.initialPageId.length > 0 ? this.initialPageId : jumpPage);
    this.title = c.title;
    this.canvasTools = c.canvas.available;
    if (this.canvasTools) {
      // The headings group the pages in the panel (flow 2, Pages A1).
      c.canvas.reloadOutline();
    }
    // Without an outline, headings found in the handwriting group them (flow 2, Pages A4).
    c.refreshHeadings();
    this.syncState();
    this.reloadPresets();
    this.initAudio();
    // Flow 2: "Write on the page. Tap the active pen again for its settings." as a tip, once.
    if (!this.firstHint && !this.readMode) {
      this.hintStrokes = c.strokes.length;
      this.offerTip('writeHint');
      if (this.tip === 'writeHint') {
        this.hintTimer = setTimeout(() => {
          if (this.tip === 'writeHint') {
            this.dismissTip();
          }
        }, 4200);
      }
    }
    // Flow 6: "Make cards" on the Study overview opens the notebook with the lasso picking cards.
    if (CardPicking.take(this.notebookPath)) {
      this.pickCards(true);
    }
    if (jump !== undefined && jump.rec.length > 0) {
      this.toggleAudioPanel();
      this.openRecording(jump.rec, jump.atMs);
    }
    // M9: the same notebook drawn in in another window; redrawn once its edits pause.
    this.windowListener = WindowSync.add((key: string, from: number) => {
      const c = this.controller;
      if (c === undefined || from === c.token || key !== windowKey(c.notebookId)) {
        return;
      }
      clearTimeout(this.windowTimer);
      this.windowTimer = setTimeout(() => {
        this.windowTimer = -1;
        this.controller?.followOtherWindow();
        this.canvasRev++;
      }, 150);
    });
    this.remoteListener = SyncCenter.addDocumentListener((path: string) => {
      if (concerns(path, this.notebookPath)) {
        if ((this.controller?.pullRemote() ?? 0) > 0) {
          this.announceNewContent();
        }
        this.title = this.controller?.title ?? this.title;
        // A picture's file may have arrived: the page draws it instead of the gray box.
        this.canvasRev++;
      }
    });
    // While sync is on, strokes from other devices also show without a document event (a missed
    // event left the page stale until it was opened again).
    this.remotePoll = setInterval(() => {
      if (SyncCenter.isOn() && (this.controller?.pullRemoteStrokes() ?? 0) > 0) {
        this.announceNewContent();
      }
    }, REMOTE_POLL_MS);
    // From here on a new tool is news for the screen reader.
    this.spokenTool = this.tool;
  }

  /** The screen reader hears the tool when it changes, not when the editor opens (UI-20 item 11). */
  private onToolChanged(): void {
    Announcer.tool(getContext(this), this.spokenTool, this.tool);
    if (this.spokenTool !== undefined) {
      this.spokenTool = this.tool;
    }
  }

  /** "New content from Galaxy Tab" when another device's strokes land on the page on screen (UI-20). */
  private announceNewContent(): void {
    Announcer.remoteContent(getContext(this), async (): Promise<string> => {
      const from = lastChangeFrom(SyncCenter.refreshStatus(), SyncCenter.devices());
      return from === undefined ? '' : from.name.trim();
    });
  }

  aboutToDisappear(): void {
    DeviceSettings.tips.dismiss();
    // Flow 11: the first notebook, left with ink, tells the library where it went, once.
    const first = AppStorage.get<string>('inkstead.firstNotebookPath') ?? '';
    if (first.length > 0 && first === this.notebookPath) {
      AppStorage.setOrCreate<string>('inkstead.firstNotebookPath', '');
      if (this.strokesNow > 0) {
        AppStorage.setOrCreate<string>('inkstead.firstNotebookLeft', first);
      }
    }
    SyncCenter.removeDocumentListener(this.remoteListener);
    WindowSync.remove(this.windowListener);
    clearTimeout(this.windowTimer);
    clearInterval(this.remotePoll);
    // M8: others no longer see this device in the notebook.
    CollabCenter.view(null, null);
    // A recording keeps going with the continuous task; the notebook closing only releases the
    // editor-side player, not the recorder (it may be bound to a recovered notebook elsewhere).
    // Flow 5 R11: a recording that plays goes on, with the library's mini player.
    const player = this.player;
    if (player !== undefined && player.playing && AudioPrefs.keepPlaying()) {
      NowPlaying.keep(player, this.notebookPath, this.selectedTitle());
    } else {
      player?.close();
    }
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

  // Audio (M5)

  private initAudio(): void {
    const context = getContext(this) as common.UIAbilityContext;
    const library = this.library;
    if (library === undefined) {
      return;
    }
    const recorder = new AudioRecorder(library, context);
    recorder.onState = () => {
      this.recording = recorder.isRecording();
      this.recordingPaused = recorder.paused;
      this.recordingElapsed = recorder.elapsedMs;
      this.recordingLevel = recorder.level;
      this.audioRev++;
    };
    recorder.onStopped = (info: RecordingInfo) => {
      // AUD-25: questions asked during it go into its transcript once that is made.
      if (this.notebookPath.length > 0) {
        PendingQuestionsCenter.store(context).recordingSaved(info.id, recordingAudioPath(this.notebookPath, info.file));
      }
      this.reloadRecordings();
      this.toast($r('app.string.audio_stopped'));
      this.transcribeRecording(info);
    };
    recorder.onError = (message: string) => this.toast(message);
    this.recorder = recorder;

    // Flow 5 R11: back in the notebook whose recording played on, its player comes back.
    const kept = NowPlaying.take(this.notebookPath);
    const player = kept ?? new AudioPlayer();
    player.onEnded = () => {
    };
    player.onState = () => this.onPlayerState();
    player.onError = (message: string) => this.toast(message);
    if (kept === undefined) {
      player.setSpeed(AudioPrefs.speed());
    }
    this.skipSilence = AudioPrefs.skipSilence();
    this.player = player;
    if (kept !== undefined) {
      this.selectedRec = kept.currentRec;
      this.onPlayerState();
    }

    this.reloadRecordings();
    this.reloadReplay();
  }

  private reloadReplay(): void {
    try {
      const r = this.controller?.notebook?.audioReplay();
      if (r !== undefined) {
        this.replay = r;
      }
    } catch (e) {
      // Keep the defaults.
    }
  }

  private reloadRecordings(): void {
    const book = this.controller?.notebook;
    if (book === undefined) {
      this.recordings = [];
      return;
    }
    try {
      this.recordings = book.recordings();
    } catch (e) {
      this.recordings = [];
    }
    if (this.selectedRec.length === 0 && this.recordings.length > 0) {
      this.selectedRec = this.recordings[0].id;
    }
    this.loadWave();
  }

  private onPlayerState(): void {
    const p = this.player;
    if (p === undefined) {
      return;
    }
    this.audioPlaying = p.playing;
    this.audioPositionMs = p.positionMs;
    this.audioDurationMs = p.durationMs;
    this.audioSpeed = p.speed;
    // Skip silence: past a silent stretch the waveform's levels show (flow 5).
    if (p.playing && this.skipSilence && this.silences.length > 0) {
      const to = skipSilenceTarget(this.silences, p.positionMs);
      if (to >= 0) {
        p.seek(to);
      }
    }
    // The dry layer follows the position while a recording plays (AUD-03).
    if (p.playing && p.currentRec.length > 0 && this.replay.mode !== 'off') {
      this.canvasRev++;
    }
    // "Follow page" turns to the page of the current moment.
    if (p.playing && this.replay.followPage && this.moments.length > 0) {
      const pageId = followPage(this.moments, p.positionMs);
      if (pageId !== null && pageId.length > 0 && pageId !== this.currentPageId()) {
        this.controller?.openPageById(pageId);
      }
    }
    this.audioRev++;
  }

  /** The microphone button: asks for permission the first time, then starts the recording. */
  private async onMicPress(): Promise<void> {
    const recorder = this.recorder;
    if (recorder === undefined || recorder.isRecording()) {
      return;
    }
    if (!await this.ensureMicPermission()) {
      return;
    }
    if (!DeviceSettings.micNoticeShown()) {
      DeviceSettings.markMicNoticeShown();
      this.toast($r('app.string.audio_let_others_know'));
    }
    const title = this.defaultTitle();
    // AUD-25: with Ask during a recording on, the live transcript runs when Settings › Speech has it on.
    const prefs = SpeechPrefs.load(getContext(this));
    const liveLang = this.askRecShown && prefs.liveTranscript ? prefs.language : null;
    const ok = await recorder.start(this.notebookId, title, AudioPrefs.bitrate(), this.currentPageId(), liveLang);
    if (ok) {
      this.recording = true;
      this.recordingMarks = [];
      this.reloadRecordings();
    }
  }

  private async ensureMicPermission(): Promise<boolean> {
    if (this.askingMic) {
      return false;
    }
    this.askingMic = true;
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(getContext(this) as common.UIAbilityContext,
        ['ohos.permission.MICROPHONE']);
      const granted = result.authResults.length > 0 && result.authResults[0] === 0;
      if (!granted) {
        this.toast($r('app.string.audio_permission_denied'));
      }
      return granted;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'mic permission: %{public}s', (e as Error).message);
      return false;
    } finally {
      this.askingMic = false;
    }
  }

  private defaultTitle(): string {
    const when = formatDateTime(Date.now(), AppSettings.localeTag());
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.audio_default_title').id, when);
    } catch (e) {
      return `Recording ${when}`;
    }
  }

  private togglePause(): void {
    const recorder = this.recorder;
    if (recorder === undefined) {
      return;
    }
    if (recorder.paused) {
      recorder.resume();
    } else {
      recorder.pause();
    }
  }

  private markMoment(): void {
    this.recorder?.mark('');
    this.recordingMarks = this.recordingMarks.concat([this.recordingElapsed]);
  }

  private async stopRecording(): Promise<void> {
    await this.recorder?.stop();
    this.recording = false;
  }

  /** Transcribes a finished recording on this device unless the settings say only when asked (AUD-08). */
  private transcribeRecording(info: RecordingInfo): void {
    const library = this.library;
    if (library === undefined || !hasSpeech(library) || !hasAudioDecoder() || this.notebookPath.length === 0) {
      return;
    }
    const context = getContext(this);
    const path = recordingAudioPath(this.notebookPath, info.file);
    const when = SpeechPrefs.load(context).whenToRun;
    if (when === 'always') {
      SpeechCenter.queue(context, library, path, false, false, '');
    } else if (when === 'ask') {
      // Flow 5 R2: Ask offers it after Stop (HarmonyOS toasts carry no buttons, so a short question).
      lockedDialog(inkDialog({
        title: $r('app.string.speech_ask_title'),
        message: $r('app.string.speech_ask_line'),
        buttons: [
          { text: $r('app.string.speech_ask_not_now'), color: this.c().accent },
          { text: $r('app.string.speech_ask_transcribe'), color: this.c().accent }
        ]
      })).then((r: promptAction.ShowDialogSuccessResponse) => {
        if (r.index === 1) {
          SpeechCenter.queue(context, library, path, false, true, '');
        }
      }).catch(() => {
      });
    }
  }

  /** A page turn while recording logs a `page` event (AUD-01 step 5). */
  private reportPageTurn(): void {
    this.recorder?.pageTurned(this.currentPageId());
  }

  /** A finger tap with the panel open: find a stamped stroke and play from its moment (AUD-02). */
  private onAudioTap(x: number, y: number): void {
    if (!this.audioActive() || this.controller === undefined) {
      return;
    }
    const hit = this.audioHitAt(x, y);
    if (hit !== null) {
      this.playAt(hit);
    }
  }

  /** A finger long press: show the "Play from here / Copy time link" menu; true when it did. */
  private onAudioLongPress(x: number, y: number): boolean {
    if (!this.audioActive() || this.controller === undefined) {
      return false;
    }
    const hit = this.audioHitAt(x, y);
    if (hit === null) {
      return false;
    }
    this.audioMenuHit = hit;
    // The long-press arrives in page points; the menu is positioned in the canvas view.
    const view = this.canvasViewOf(x, y);
    this.audioMenuX = view[0];
    this.audioMenuY = view[1];
    this.audioMenuOpen = true;
    return true;
  }

  private audioHitAt(x: number, y: number): AudioHit | null {
    const page = this.controller?.page;
    if (page === undefined) {
      return null;
    }
    try {
      return page.audioHit(x, y, leadInMs(this.leadInS));
    } catch (e) {
      return null;
    }
  }

  /** The page point as view vp, using the canvas's current fit. */
  private canvasViewOf(x: number, y: number): number[] {
    return this.handle.toView(x, y);
  }

  private playAt(hit: AudioHit): void {
    if (this.controller === undefined) {
      return;
    }
    if (this.selectedRec === hit.rec) {
      this.player?.seek(hit.playFromMs);
      this.player?.play();
      return;
    }
    this.openRecording(hit.rec, hit.playFromMs);
  }

  /** Loads a recording into the player and plays from `atMs` ('' keeps the position). */
  private openRecording(rec: string, atMs: number): void {
    const book = this.controller?.notebook;
    const context = getContext(this) as common.UIAbilityContext;
    if (book === undefined || this.player === undefined) {
      return;
    }
    const info = this.recordings.find((r: RecordingInfo) => r.id === rec);
    if (info === undefined) {
      return;
    }
    try {
      const path = book.audioPath(rec);
      this.selectedRec = rec;
      this.loadWave();
      this.moments = book.recordingMoments(rec);
      this.player.open(path, rec, info.title, context).then(() => {
        this.player?.seek(atMs);
        this.player?.play();
      });
    } catch (e) {
      this.toast($r('app.string.audio_fetching'));
    }
  }

  private togglePlay(): void {
    if (this.player?.playing) {
      this.savePosition();
    }
    this.player?.toggle();
  }

  private skip(deltaMs: number): void {
    this.player?.skip(deltaMs);
    this.savePosition();
  }

  private setSpeed(speed: number): void {
    this.player?.setSpeed(speed);
  }

  private seek(ms: number): void {
    this.player?.seek(ms);
    this.savePosition();
  }

  /** Remembers where the selected recording left off, synced through the settings (AUD-05). */
  private savePosition(): void {
    const rec = this.selectedRec;
    const position = this.player?.positionMs;
    if (rec.length > 0 && position !== undefined) {
      try {
        this.library?.setPlaybackPosition(rec, position);
      } catch (e) {
        // The position is best effort.
      }
    }
  }

  /** The position the recording last reached on any device, or null. */
  private lastPosition(rec: string): number | null {
    try {
      return this.library?.playbackPosition(rec) ?? null;
    } catch (e) {
      return null;
    }
  }

  /** Copies a time link to the pasteboard (AUD-02 step 8). */
  private copyTimeLink(): void {
    const hit = this.audioMenuHit;
    if (hit === undefined) {
      return;
    }
    const info = this.recordings.find((r: RecordingInfo) => r.id === hit.rec);
    const ext = info !== undefined && info.file.endsWith('.aac') ? 'aac' : 'm4a';
    const link = audioTimeLink(this.notebookPath, hit.rec, ext, hit.atMs);
    this.closeAudioMenu();
    if (copyText(link)) {
      this.toast($r('app.string.audio_link_copied'));
    } else {
      this.toast($r('app.string.toast_failed'));
    }
  }

  private closeAudioMenu(): void {
    this.audioMenuOpen = false;
    this.audioMenuHit = undefined;
  }

  private setReplayMode(mode: ReplayMode): void {
    const next: ReplaySettings = {
      mode: mode,
      followPage: this.replay.followPage,
      futureOpacity: this.replay.futureOpacity,
      highlightMs: this.replay.highlightMs,
      showUntimestamped: this.replay.showUntimestamped
    };
    this.replay = next;
    try {
      this.controller?.notebook?.setAudioReplay(next);
    } catch (e) {
      // Keep the local choice.
    }
  }

  private setFollowPage(on: boolean): void {
    const next: ReplaySettings = {
      mode: this.replay.mode,
      followPage: on,
      futureOpacity: this.replay.futureOpacity,
      highlightMs: this.replay.highlightMs,
      showUntimestamped: this.replay.showUntimestamped
    };
    this.replay = next;
    try {
      this.controller?.notebook?.setAudioReplay(next);
    } catch (e) {
      // Keep the local choice.
    }
  }

  private importAudio(): void {
    const context = getContext(this) as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['m4a', 'aac', 'mp4', 'mp3', 'wav', 'flac', 'ogg', 'opus'];
    const documentPicker = new picker.DocumentViewPicker(context);
    documentPicker.select(options).then((uris: string[]) => {
      if (uris.length === 0) {
        return;
      }
      const uri = uris[0];
      const name = decodeURIComponent(lastSegment(uri));
      const tmp = `${context.cacheDir}/import-${Date.now()}`;
      this.importPicked(uri, name, tmp).then((info: RecordingInfo | undefined) => {
        if (info !== undefined) {
          this.reloadRecordings();
          this.selectedRec = info.id;
          this.toast($r('app.string.audio_imported'));
        }
      }).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'import audio: %{public}s', e.message);
        this.toast($r('app.string.audio_import_unsupported'));
      }).finally(() => {
        for (const path of [tmp, convertedPath(tmp)]) {
          try {
            fs.unlinkSync(path);
          } catch (e) {
            // Not written.
          }
        }
      });
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'import audio cancelled: %{public}s', e.message);
    });
  }

  /**
   * Copies a picked file in and imports it: as it is when the core takes it, else converted to
   * AAC by the system codecs, as Android does.
   */
  private async importPicked(uri: string, name: string, tmp: string): Promise<RecordingInfo | undefined> {
    const library = this.library;
    if (library === undefined) {
      return undefined;
    }
    const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    try {
      fs.copyFileSync(file.fd, tmp);
    } finally {
      fs.closeSync(file);
    }
    const title = titleOfAudio(name);
    if (keptAsIs(name) || !hasAudioDecoder()) {
      try {
        return library.importRecording(this.notebookId, tmp, title);
      } catch (e) {
        if (!hasAudioDecoder()) {
          throw e as Error;
        }
      }
    }
    this.toast($r('app.string.audio_converting'));
    const converted = convertedPath(tmp);
    await convertToAac(tmp, converted, DEFAULT_BITRATE);
    return library.importRecording(this.notebookId, converted, title);
  }

  private renameRecording(rec: string): void {
    const info = this.recordings.find((r: RecordingInfo) => r.id === rec);
    if (info === undefined) {
      return;
    }
    this.audioPromptRec = rec;
    this.startPrompt('audioRename', info.title);
  }

  private deleteRecording(rec: string): void {
    const info = this.recordings.find((r: RecordingInfo) => r.id === rec);
    if (info === undefined) {
      return;
    }
    try {
      this.library?.deleteRecording(this.notebookId, rec, false);
      this.reloadRecordings();
      if (this.selectedRec === rec) {
        this.selectedRec = this.recordings.length > 0 ? this.recordings[0].id : '';
        if (this.selectedRec.length === 0) {
          this.player?.close();
        }
      }
      this.toast($r('app.string.audio_deleted'));
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
  }

  private selectRecording(rec: string): void {
    if (rec === this.selectedRec) {
      return;
    }
    const book = this.controller?.notebook;
    const info = this.recordings.find((r: RecordingInfo) => r.id === rec);
    const context = getContext(this) as common.UIAbilityContext;
    if (book === undefined || info === undefined || this.player === undefined) {
      return;
    }
    try {
      const path = book.audioPath(rec);
      this.selectedRec = rec;
      this.loadWave();
      this.moments = book.recordingMoments(rec);
      this.player.open(path, rec, info.title, context).then(() => {
        const saved = this.lastPosition(rec);
        if (saved !== null && saved > 0) {
          this.player?.seek(saved);
        }
      });
    } catch (e) {
      this.toast($r('app.string.audio_fetching'));
    }
  }

  private toggleAudioPanel(): void {
    this.audioPanelOpen = !this.audioPanelOpen;
    if (this.audioPanelOpen) {
      this.onePanel('audio');
      this.reloadRecordings();
      this.refreshStamped();
    } else if (!this.audioActive()) {
      this.stampedIds = [];
      this.closeAudioMenu();
    }
  }

  /** Taps on recorded ink play it while the recordings panel or the capsule is out (flow 5). */
  private audioActive(): boolean {
    return this.audioPanelOpen || (this.playerShown && this.recordings.length > 0 && !this.recording);
  }

  /** Reads the selected recording's levels once, for the waveform and Skip silence. */
  private loadWave(): void {
    const rec = this.recordings.find((r: RecordingInfo) => r.id === this.selectedRec);
    if (rec === undefined || this.waveRec === rec.id) {
      return;
    }
    this.waveRec = rec.id;
    this.waveBars = placeholderBars(rec.id, WAVE_BARS);
    this.silences = [];
    const loader = peaksLoader();
    if (loader === null || this.notebookPath.length === 0) {
      return;
    }
    const id = rec.id;
    const duration = rec.durationMs;
    let path = '';
    try {
      path = this.controller?.notebook?.audioPath(id) ?? '';
    } catch (e) {
      path = '';
    }
    if (path.length === 0) {
      return;
    }
    loader(path, SILENCE_BARS).then((levels: number[]) => {
      if (this.waveRec !== id || levels.length === 0) {
        return;
      }
      this.waveBars = shrinkBars(levels, WAVE_BARS);
      this.silences = silentSpans(levels, duration);
    }).catch(() => {
      // The placeholders stay; Skip silence has nothing to skip.
    });
  }

  private setSkipSilence(on: boolean): void {
    this.skipSilence = on;
    AudioPrefs.set('audio.skipSilence', on ? 1 : 0);
  }

  /** Flow 5 R3: playback in the title bar's capsule (tablets) while the player is tucked away; a tap brings it back. */
  @Builder
  playbackCapsule() {
    Row({ space: 6 }) {
      InkIcon({ path: IconPaths.pause, color: this.c().accent, iconSize: 14 })
      Text(mmss(this.audioPositionMs))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.subhead)
        .fontColor(this.c().onSurface)
    }
    .height(36)
    .padding({ start: LengthMetrics.vp(10), end: LengthMetrics.vp(12) })
    .borderRadius(18)
    .backgroundColor(this.c().accentContainer) // selected-edge: not a state; the capsule is the player's
    .border({ width: 1, color: this.c().accent })
    .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
    .accessibilityText(`${this.selectedTitle()}, ${mmss(this.audioPositionMs)}`)
    .onClick(() => {
      this.playerShown = true;
    })
    .id('playbackCapsule')
  }

  @Builder
  audioPanelBody() {
    AudioPanel({
      recordings: this.recordings,
      selectedRec: this.selectedRec,
      notebookPath: this.notebookPath,
      playing: this.audioPlaying,
      positionMs: this.audioPositionMs,
      durationMs: this.audioDurationMs,
      speed: this.audioSpeed,
      skipMs: AudioPrefs.skipMs(),
      replay: this.replay,
      onSelect: (rec: string) => this.selectRecording(rec),
      onTogglePlay: () => this.togglePlay(),
      onSkip: (deltaMs: number) => this.skip(deltaMs),
      onSpeed: (speed: number) => this.setSpeed(speed),
      onSeek: (ms: number) => this.seek(ms),
      onImport: () => this.importAudio(),
      onRename: (rec: string) => this.renameRecording(rec),
      onDelete: (rec: string) => this.deleteRecording(rec),
      onReplayMode: (mode: ReplayMode) => this.setReplayMode(mode),
      onFollowPage: (on: boolean) => this.setFollowPage(on),
      onClose: () => this.toggleAudioPanel()
    })
  }

  /** AUD-26: Listen to the notebook, or to the note view chosen in the Views panel. */
  @Builder
  listenBody() {
    ListenPanel({
      path: this.notebookPath,
      title: this.title,
      notebookId: this.notebookId,
      markdown: this.listenMarkdown,
      viewName: this.listenView,
      openCount: this.listenCount,
      onClose: () => {
        this.listenOpen = false;
      },
      onSaved: () => this.reloadRecordings()
    })
  }

  /** Listen reads aloud with the device's voices; it is not an AI feature, but the core's script needs its assistant. */
  private listenShows(): boolean {
    const ai = aiOf(this.library);
    return this.notebookPath.length > 0 && ai !== undefined && typeof ai.listenScript === 'function';
  }

  /** Listen to the notebook (More › Listen) or to a view (`markdown` and its name, from the Views panel). */
  private openListen(markdown: string, viewName: string): void {
    this.controller?.saveNow();
    this.listenMarkdown = markdown;
    this.listenView = viewName;
    this.listenCount++;
    this.listenOpen = true;
    this.onePanel('listen');
  }

  /** The audio capsule above the pen tray, or the pill that shows it again (flow 5 R3). */
  @Builder
  playerOverlay() {
    if (this.playerShown && !this.selectionShown) {
      PlayerCapsule({
        title: this.selectedTitle(),
        playing: this.audioPlaying,
        positionMs: this.audioPositionMs,
        durationMs: this.audioDurationMs > 0 ? this.audioDurationMs : this.selectedDuration(),
        speed: this.audioSpeed,
        skipMs: AudioPrefs.skipMs(),
        bars: this.waveBars,
        marks: this.selectedMarks(),
        replay: this.replay,
        skipSilence: this.skipSilence,
        onTogglePlay: () => this.capsulePlay(),
        onSkip: (deltaMs: number) => this.skip(deltaMs),
        onSeek: (ms: number) => this.capsuleSeek(ms),
        onSpeed: (speed: number) => this.setSpeed(speed),
        onTitle: () => this.toggleAudioPanel(),
        onHide: () => {
          this.playerShown = false;
          this.stampedIds = this.audioPanelOpen ? this.stampedIds : [];
        },
        onReplayMode: (mode: ReplayMode) => this.setReplayMode(mode),
        onFollowPage: (on: boolean) => this.setFollowPage(on),
        onSkipSilence: (on: boolean) => this.setSkipSilence(on)
      })
    } else {
      Row({ space: 8 }) {
        Stack() {
          InkIcon({ path: this.audioPlaying ? IconPaths.pause : IconPaths.play, color: this.c().accent, iconSize: 14 })
        }
        .width(26)
        .height(26)
        .borderRadius(13)
        .backgroundColor(this.c().accentContainer)
        Text(`${this.selectedTitle()} · ${mmss(this.audioPositionMs)} / ${mmss(this.selectedDuration())}`)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 360 })
      }
      .height(36)
      .padding({ start: LengthMetrics.vp(6), end: LengthMetrics.vp(14) })
      .responseRegion([{ x: 0, y: -6, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(18)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outlineStrong })
      .accessibilityText($r('app.string.audio_show_player'))
      .id('showPlayer')
      .onClick(() => {
        this.playerShown = true;
        this.refreshStamped();
      })
    }
  }

  /** Play or pause; the first press loads the selected recording where it left off. */
  private capsulePlay(): void {
    if (this.player !== undefined && this.player.isLoaded()) {
      this.togglePlay();
      return;
    }
    const rec = this.selectedRec;
    if (rec.length > 0) {
      const saved = this.lastPosition(rec);
      this.openRecording(rec, saved !== null && saved > 0 ? saved : 0);
    }
  }

  private capsuleSeek(ms: number): void {
    if (this.player !== undefined && this.player.isLoaded()) {
      this.seek(ms);
    } else if (this.selectedRec.length > 0) {
      this.openRecording(this.selectedRec, ms);
    }
  }

  private selectedInfo(): RecordingInfo | undefined {
    return this.recordings.find((r: RecordingInfo) => r.id === this.selectedRec);
  }

  private selectedTitle(): string {
    const r = this.selectedInfo();
    return r === undefined ? '' : r.title;
  }

  private selectedDuration(): number {
    const r = this.selectedInfo();
    return r === undefined ? 0 : r.durationMs;
  }

  private selectedMarks(): number[] {
    const r = this.selectedInfo();
    return r === undefined ? [] : markTimes(r.events);
  }

  /** The transcript beside the page (flow 5, Transcript A1): header, speakers, passages. */
  @Builder
  transcriptPanel() {
    Scroll() {
      TranscriptView({
        audioPath: this.selectedInfo() === undefined || this.notebookPath.length === 0 ? '' :
          recordingAudioPath(this.notebookPath, (this.selectedInfo() as RecordingInfo).file),
        positionMs: this.audioPositionMs,
        playing: this.audioPlaying,
        panel: true,
        marks: this.selectedMarks(),
        onSeek: (ms: number) => this.capsuleSeek(ms),
        onClose: () => {
          this.transcriptOpen = false;
        }
      })
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s4 })
    }
    .width(TRANSCRIPT_PANEL_WIDTH)
    .height('100%')
    .align(Alignment.Top)
    .backgroundColor(this.c().surface)
    .id('transcriptPanel')
  }

  private refreshStamped(): void {
    try {
      const items = this.controller?.page?.stampedItems();
      this.stampedIds = items === undefined ? [] : items.map((i: StampedItem) => i.id);
    } catch (e) {
      this.stampedIds = [];
    }
  }

  onBackground(): void {
    this.controller?.saveNow();
  }

  build() {
    Stack() {
      // Debug builds: what the editor's parts took in, for the device tests (EditorBuilds).
      if (EditorBuilds.on) {
        Text(this.debugBuilds)
          .id('editorBuilds')
          .opacity(0)
          .width(1)
          .height(1)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }
      Column() {
        if (!this.focus) {
          this.titleBar()
          Divider().color(this.c().outline)
          if (this.findOpen) {
            this.findBar()
            Divider().color(this.c().outline)
          }
          // M8: who else has this notebook open.
          PeerAvatars({ item: this.notebookPath })
        }


        Row() {
          if (!this.panelAtEnd()) {
            this.sidePanel()
          }

          Stack({ alignContent: Alignment.Bottom }) {
            if (this.loaded) {
              PageCanvas({
                controller: this.controller,
                settings: this.settings,
                handle: this.handle,
                tool: this.tool,
                color: this.currentColor(),
                penWidth: this.currentWidth(),
                eraserPartial: this.eraserPartial,
                eraserRadius: this.eraserRadius,
                fillMode: this.fillMode && this.tool === 'highlighter',
                liveMathRevision: this.liveMathRevision,
                revision: this.canvasRev,
                editingId: this.editingId,
                onToast: (message: ResourceStr) => {
                  // The first pen turns automatic finger drawing off: the bar's switch follows.
                  this.fingerDraws = DeviceSettings.fingerDraws();
                  this.toast(message);
                },
                onStateChanged: () => this.syncState(),
                onPointerDown: () => this.closePanels(),
                onOpenObject: (o: CanvasObject, view: Rect, cell: string) => this.openObject(o, view, cell),
                onFollowLink: (target: string) => this.followLink(target),
                onSelectionAction: (action: string) => this.selectionAction(action),
                askShown: this.askShown,
                onAudioTap: (x: number, y: number) => this.onAudioTap(x, y),
                onAudioLongPress: (x: number, y: number): boolean => this.onAudioLongPress(x, y),
                onLiveMathTip: () => this.offerTip('liveMathOff'),
                onInsertImageAt: (x: number, y: number) => this.insertImage([x, y]),
                replayActive: this.audioPlaying && this.selectedRec.length > 0 && this.replay.mode !== 'off',
                replayRec: this.selectedRec,
                replayMs: this.audioPositionMs,
                replaySettings: this.replay,
                stampedIds: this.audioActive() ? this.stampedIds : [],
                zoomFrame: this.zoomFrame,
                onZoomFrame: (frame: number[]) => this.setZoomFrame(frame),
                strokeReplayOn: this.replayOn,
                strokeReplayHidden: this.replayHidden,
                replayDot: this.replayDot
              })
              if (this.replayOn) {
                // Tools are off while it plays: the touches stop here.
                Column()
                  .width('100%')
                  .height('100%')
                  .hitTestBehavior(HitTestMode.Block)
                  .onTouch((e: TouchEvent) => e.stopPropagation())
                  .id('replayOverlay')
              }
            } else {
              Text($r('app.string.notebook_open_failed'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurfaceMuted)
                .width('100%')
                .height('100%')
                .textAlign(TextAlign.Center)
            }

            if (this.editingId.length > 0 && this.controller !== undefined) {
              TextBoxEditor({
                session: this.controller.canvas,
                objectId: this.editingId,
                cell: this.editCell,
                boxX: this.editX,
                boxY: this.editY,
                boxW: this.editW,
                viewW: this.viewW,
                onDone: () => {
                  this.editingId = '';
                  this.editCell = '';
                  this.canvasRev++;
                },
                onCell: (cell: string) => {
                  this.editCell = cell;
                },
                onToast: (message: ResourceStr) => this.toast(message),
                toolsFor: (text: string) => selectionToolsOf(this.library, this.notebookPath, text, 'text-box'),
                onSelectionTool: (tool: SelectionTool, text: string) => this.selectionTools().run(tool, text)
              })
            }

            if (this.backIndex >= 0) {
              InkButton({
                label: $r('app.string.canvas_back_to_page', this.backIndex + 1),
                variant: InkButtonVariant.SECONDARY,
                controlId: 'backToPage',
                onTap: () => {
                  const i = this.backIndex;
                  this.backIndex = -1;
                  this.controller?.openPageAt(i);
                }
              })
                .position({ x: Spacing.s4, y: Spacing.s4 })
            }

            // Flow 5 R3 (Ali 2026-11-27): the player at the bottom of the page, above the pen tray.
            if (this.hasAudio() && this.recordings.length > 0 && !this.recording && !this.focus && !this.readMode) {
              Column() {
                this.playerOverlay()
              }
              .width('100%')
              .alignItems(HorizontalAlign.Center)
              // While the lasso bar shows above the tray, the player waits as its pill at the top.
              .padding({ left: Spacing.s4, right: Spacing.s4, top: this.selectionShown ? 8 : 0,
                bottom: this.selectionShown ? 0 : 8 })
              .position({ x: 0, y: this.selectionShown ? 0 : '100%' })
              .markAnchor({ x: 0, y: this.selectionShown ? 0 : '100%' })
              .offset({ y: this.selectionShown ? 0 : -PLAYER_ABOVE_TRAY })
              .zIndex(3)
            }

            // Flow 6, Tape A2: with the tape out, the page's strips and what to do with them; Tape
            // A3 once they are cards, with "Study them now".
            if (this.cards !== undefined && this.tool === 'tape' && !this.readMode && !this.focus &&
              this.bp() !== Breakpoints.SM && (this.cards.tapeStrips() > 0 || this.cards.tapeMade !== undefined)) {
              if (this.cards.tapeMade !== undefined) {
                this.tapeMadeCard(this.cards.tapeMade as TapeMade)
              } else {
                this.tapeCard(this.cards.tapeStrips())
              }
            }

            // Flow 6, Make A2: quick mode is a pill over the page with the cards made here.
            if (this.cards !== undefined && this.cards.draft !== undefined && (this.cards.draft as CardDraft).quick &&
              !this.readMode) {
              this.quickModeBar(this.cards as NotebookCards, this.cards.draft as CardDraft)
            }

            if (this.cards !== undefined && this.cards.draft !== undefined && !(this.cards.draft as CardDraft).quick &&
              this.bp() === Breakpoints.SM) {
              Column() {
                this.flashcardPanel(this.cards as NotebookCards, this.cards.draft as CardDraft)
              }
              .width('100%')
              .height('55%')
              .padding(Spacing.s2)
              .zIndex(2)
            }

            // Flow 11: the first new notebook says where to write, until its first stroke.
            if (this.firstHint && !this.focus && !this.readMode) {
              this.firstNotebookHint()
            }
            if (!this.readMode) {
              Column({ space: Spacing.s3 }) {
                if (this.tip === 'writeHint' && !this.penBoxOpen) {
                  this.writeHintPill()
                } else if (this.tip.length > 0 && this.tip !== 'writeHint') {
                  this.tipBubble()
                }
                this.toolPanels()
                if (this.zoomFrame.length === 4 && !this.replayOn) {
                  this.zoomPane()
                }
                if (this.replayOn) {
                  this.replayBar()
                } else if (this.trayPosition() === 'floating') {
                  Column() {
                    this.tray(false)
                  }
                  .onAreaChange((o: Area, n: Area) => this.measureCenteredTray(n))
                  .translate({ x: this.trayFoldShift() })
                }
              }
              .alignItems(HorizontalAlign.Center)
              .margin({ bottom: Spacing.s6, left: Spacing.s3, right: Spacing.s3 })

              // M9: the toolbar docked along the top or on a side.
              if (this.trayPosition() !== 'floating' && !this.replayOn) {
                Column() {
                  this.tray(this.trayPosition() !== 'top')
                }
                .position({
                  x: this.trayPosition() === 'left' ? Spacing.s3 : this.trayPosition() === 'right' ? '100%' : '50%',
                  y: this.trayPosition() === 'top' ? Spacing.s3 : '50%'
                })
                .markAnchor({
                  x: this.trayPosition() === 'left' ? 0 : this.trayPosition() === 'right' ? '100%' : '50%',
                  y: this.trayPosition() === 'top' ? 0 : '50%'
                })
                .margin({ right: this.trayPosition() === 'right' ? Spacing.s3 : 0 }) // physical: the side the person put the tray on
                .constraintSize({ maxHeight: '90%', maxWidth: '96%' })
                .onAreaChange((o: Area, n: Area) => {
                  if (this.trayPosition() === 'top') {
                    this.measureCenteredTray(n);
                  }
                })
                .translate({ x: this.trayPosition() === 'top' ? this.trayFoldShift() : 0 })
              }
            }
          }
          .layoutWeight(1)
          .height('100%')
          .onAreaChange((oldArea: Area, newArea: Area) => {
            this.viewW = newArea.width as number;
            this.pageBox = boxOf(newArea);
            // PEN-26: the zoom window comes back on when the notebook opens with it on.
            if (this.settings.zoomWindow && this.zoomFrame.length === 0) {
              this.setZoomWindow(true);
            }
          })

          if (this.transcriptOpen && this.recordings.length > 0 && this.bp() !== Breakpoints.SM) {
            Divider().vertical(true).color(this.c().outline)
            this.transcriptPanel()
          }

          // AUD-25: Ask during the recording beside the page from md up; a phone gets it as a sheet.
          if (this.askRecOpen && this.bp() !== Breakpoints.SM) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.askRecordingBody(false)
            }
            .width(TRANSCRIPT_PANEL_WIDTH)
            .height('100%')
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }

          // HDS sizes: beside the page from md up; a phone gets the same panel as a sheet (one flag, so a fold keeps it open).
          if (this.audioPanelOpen && this.bp() !== Breakpoints.SM) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.audioPanelBody()
            }
            .width(AUDIO_PANEL_WIDTH)
            .height('100%')
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }

          // AUD-26 (f5-m12 "Listen to a note"): Listen beside the page from md up; a phone gets it as a sheet.
          if (this.listenOpen && this.bp() !== Breakpoints.SM) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.listenBody()
            }
            .width(AUDIO_PANEL_WIDTH)
            .height('100%')
            .backgroundColor(this.c().surface)
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }

          // LRN-16 (Apple #873): Cards from this note beside the page from md up; a phone gets it as a sheet.
          if (this.cardsNoteOpen && this.bp() !== Breakpoints.SM) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.cardsNoteBody()
            }
            .width(CARDS_PANEL_WIDTH)
            .height('100%')
            .backgroundColor(this.c().surface)
            .transition(InkMotion.slide(TransitionEdge.END, Motion.panel))
          }

          if (this.cards !== undefined && this.cards.draft !== undefined && !(this.cards.draft as CardDraft).quick &&
            this.bp() !== Breakpoints.SM) {
            Column() {
              this.flashcardPanel(this.cards as NotebookCards, this.cards.draft as CardDraft)
            }
            .width(CARD_PANEL_WIDTH)
            .height('100%')
            .padding(Spacing.s2)
          }
          if (this.panelAtEnd()) {
            this.sidePanel()
          }
        }
        .layoutWeight(1)
        .width('100%')
        .bindSheet($$this.overviewSheet, this.overviewSheetContent(), inkSheet({
          height: SheetSize.LARGE,
          dragBar: true,
          onDisappear: () => {
            this.overviewSheet = false;
          }
        }))
        // Flow 5 R1 (Ali 2026-11-27): on a phone, the recording bar above the home bar; also when a
        // crease narrows the title bar (half-folded), kept wholly in one half.
        if (this.recording && this.compactBar()) {
          Column() {
            RecordingCapsule({
              phoneBar: true,
              elapsedMs: this.recordingElapsed,
              level: this.recordingLevel,
              paused: this.recordingPaused,
              marks: this.recordingMarks,
              askShown: this.askRecShown,
              onAsk: () => this.openAskRecording(),
              onMark: () => this.markMoment(),
              onTogglePause: () => this.togglePause(),
              onStop: () => {
                this.stopRecording();
              }
            })
          }
          .width('100%')
          .constraintSize({ maxWidth: clearOfCrease(this.foldsJson, this.viewW)[1] })
          .offset({ x: clearOfCrease(this.foldsJson, this.viewW)[0] })
          .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
          .transition(InkMotion.slide(TransitionEdge.BOTTOM))
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surface)
      .bindSheet($$this.paperSheet, this.paperSheetContent(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.paperSheet = false;
        }
      }))
      .bindSheet($$this.notebookSettingsSheet, this.notebookSettingsContent(), inkSheet({
        height: SheetSize.MEDIUM,
        dragBar: true,
        title: { title: $r('app.string.notebook_settings') },
        onDisappear: () => {
          this.notebookSettingsSheet = false;
        }
      }))
      .bindSheet($$this.infoSheet, this.infoSheetContent(), inkSheet({
        height: SheetSize.MEDIUM,
        dragBar: true,
        title: { title: $r('app.string.notebook_info') },
        onDisappear: () => {
          this.infoSheet = false;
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

      if (this.prompt.length > 0) {
        NamePrompt({
          heading: this.promptHeading(),
          initial: this.promptInitial,
          confirmLabel: this.prompt === 'outlineAdd' || this.prompt === 'sticker' ? $r('app.string.create') :
            $r('app.string.rename'),
          onDone: (name: string) => this.finishPrompt(name),
          onCancel: () => {
            this.prompt = '';
          }
        })
      }

      if (this.scanOpen) {
        ScanView({
          folder: parentOf(this.notebookPath),
          target: this.scanTarget,
          onSaved: (saved: SavedScan, folder: string) => this.scanSaved(saved, folder),
          onClose: () => {
            this.scanOpen = false;
            this.scanTarget = undefined;
          }
        })
      }

      if (this.scratchOpen) {
        InkBlockScratch({
          onClose: () => {
            this.scratchOpen = false;
          }
        })
      }

      if (this.audioMenuOpen) {
        // An invisible anchor for the audio menu at the place that was held.
        Column()
          .width(1)
          .height(1)
          .position({ x: this.audioMenuX, y: this.audioMenuY })
          .bindMenu(true, this.audioMenu(), inkMenu({
            onDisappear: () => {
              this.audioMenuOpen = false;
            }
          }))
      }
    }
    .width('100%')
    .height('100%')
    .keyboardShortcut('f', [ModifierKey.CTRL, ModifierKey.SHIFT], () => FocusMode.toggle())
    .bindSheet($$this.sheetOpen, this.canvasSheet(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.sheetOpen = false;
        this.sheet = '';
      }
    }))
    .bindContentCover($$this.overviewShown, this.overviewCover(), inkCover({
      modalTransition: ModalTransition.DEFAULT,
      onDisappear: () => {
        this.overviewShown = false;
      }
    }))
    .bindContentCover($$this.tapeSessionShown, this.tapeSessionCover(), inkCover({
      modalTransition: ModalTransition.DEFAULT,
      onDisappear: () => {
        this.tapeSessionShown = false;
        this.tapeSession = undefined;
        this.refreshCardMarks();
      }
    }))
    .bindContentCover($$this.occlusionShown, this.occlusionCover(), inkCover({
      modalTransition: ModalTransition.DEFAULT,
      onDisappear: () => {
        if (this.cards !== undefined) {
          this.cards.occlusion = undefined;
        }
      }
    }))
    .bindSheet($$this.aiSheet, this.aiSheetContent(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.aiSheet = false;
      }
    }))
    .bindSheet(this.audioPanelOpen && this.bp() === Breakpoints.SM, this.audioPanelBody(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        // A swipe down on the phone closes it; a fold to md keeps it open beside the page.
        if (this.bp() === Breakpoints.SM && this.audioPanelOpen) {
          this.toggleAudioPanel();
        }
      }
    }))
    .bindSheet(this.listenOpen && this.bp() === Breakpoints.SM, this.listenBody(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        // A swipe down on the phone closes it; a fold to md keeps it open beside the page.
        if (this.bp() === Breakpoints.SM) {
          this.listenOpen = false;
        }
      }
    }))
    .bindSheet(this.cardsNoteOpen && this.bp() === Breakpoints.SM, this.cardsNoteBody(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        // A swipe down on the phone drops the drafts; a fold to md keeps the panel beside the page.
        if (this.bp() === Breakpoints.SM) {
          this.cardsNoteOpen = false;
        }
      }
    }))
    .bindSheet($$this.viewsOpen, this.viewsContent(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.viewsOpen = false;
      }
    }))
    .bindSheet($$this.askOpen, this.askContent(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.askOpen = false;
      }
    }))
    .bindSheet(this.askRecOpen && this.bp() === Breakpoints.SM, this.askRecordingBody(true), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        // A swipe down on the phone closes it; a fold to md keeps it open beside the page.
        if (this.bp() === Breakpoints.SM) {
          this.askRecOpen = false;
        }
      }
    }))
  }

  @Builder
  flashcardPanel(cards: NotebookCards, draft: CardDraft) {
    FlashcardPanel({
      cards: cards,
      draft: draft,
      onClose: (made: number) => {
        if (made > 0) {
          this.toast(plural(getContext(this), $r('app.plural.study_cards_made'), made));
        }
        this.applyCardMarks();
      },
      onSaved: () => {
        this.toast($r('app.string.study_saved'));
        this.applyCardMarks();
      }
    })
  }

  /** "Lasso picks cards": a pill in the title bar, tinted while the lasso picks cards. */
  @Builder
  lassoPicksButton() {
    // A chip that is on or off (Tag chip, group 1): read as selected while the lasso picks cards.
    InkTagChip({
      label: $r('app.string.study_lasso_picks'),
      selected: this.cardPicking,
      controlId: 'lassoPicksCards',
      onTap: () => this.pickCards(!this.cardPicking)
    })
  }

  /** The find bar under the title bar (flow 5, Main and Search A3), as on Android. */
  @Builder
  findBar() {
    Column({ space: Spacing.s1 }) {
      InkFindBar({
        query: this.findQuery,
        placeholder: $r('app.string.r2_find'),
        countText: this.findMatches.length > 0 ?
          $r('app.string.r2_find_position', this.findIndex + 1, this.findMatches.length) :
          (this.findQuery.trim().length > 0 ? $r('app.string.r2_find_none') : ''),
        hasMatches: this.findMatches.length > 0,
        controlId: 'findField',
        editMenu: aiTextMenu(),
        onQuery: (v: string) => {
          this.findQuery = v;
          this.scheduleFind();
        },
        onPrevious: () => this.stepFind(-1),
        onNext: () => this.stepFind(1),
        onDone: () => this.closeFind()
      }) {
        if (this.hasAudio()) {
          Row({ space: 2 }) {
            this.findScopeChip(FIND_INK, $r('app.string.r2_find_ink'))
            this.findScopeChip(FIND_INK_AND_AUDIO, $r('app.string.r2_find_audio'))
          }
          .padding(2)
          .borderRadius(12)
          .backgroundColor(this.c().surfaceSunken)
        }
      }
      if (this.currentFindUnplaced()) {
        Text($r('app.string.r2_find_unplaced'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .id('findUnplaced')
      }
      if (this.currentFind() !== undefined && (this.currentFind() as FindMatch).source === 'transcript' &&
        (this.currentFind() as FindMatch).atMs >= 0) {
        Text($r('app.string.r2_find_said', clockOf((this.currentFind() as FindMatch).atMs)))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().accent)
          .id('findSaidAt')
      }
    }
    .width('100%')
    .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
    .backgroundColor(this.c().surfaceRaised)
    .id('findBar')
  }

  @Builder
  findScopeChip(scope: string, label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(this.findScope === scope ? FontWeights.headline : FontWeights.body)
      .fontColor(this.findScope === scope ? this.c().onAccent : this.c().onSurface)
      .constraintSize({ minHeight: 36 })
      .padding({ left: 10, right: 10 })
      .responseRegion([{ x: 0, y: -6, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(10)
      .backgroundColor(this.findScope === scope ? this.c().accent : Color.Transparent)
      .accessibilityRole(AccessibilityRoleType.RADIO)
      .accessibilityChecked(this.findScope === scope)
      .onClick(() => {
        this.findScope = scope;
        this.runFind();
      })
      .id('findScope-' + scope)
  }

  private currentFind(): FindMatch | undefined {
    return this.findMatches[this.findIndex];
  }

  /** A handwriting hit whose words have no place on the page is not boxed; the bar says so. */
  private currentFindUnplaced(): boolean {
    const m = this.currentFind();
    return m !== undefined && m.source !== 'transcript' && m.boxes.length === 0;
  }

  private toggleFind(): void {
    if (this.findOpen) {
      this.closeFind();
      return;
    }
    this.findOpen = true;
  }

  private closeFind(): void {
    this.findOpen = false;
    this.findQuery = '';
    this.findMatches = [];
    this.findCounts = [];
    this.findIndex = 0;
    this.applyFindMarks();
  }

  private scheduleFind(): void {
    if (this.findTimer >= 0) {
      clearTimeout(this.findTimer);
    }
    this.findTimer = setTimeout(() => {
      this.findTimer = -1;
      this.runFind();
    }, 150);
  }

  /** The core's hits in this notebook, in page order (searchIn). */
  private runFind(): void {
    const q = this.findQuery.trim();
    const library = this.library;
    const pageIds = this.pages.map((p: PageSummary) => p.id);
    if (q.length === 0 || library === undefined) {
      this.findMatches = [];
      this.findCounts = [];
      this.applyFindMarks();
      return;
    }
    let hits: SourceHit[] = [];
    try {
      hits = library.searchIn(this.notebookPath, q, 200).hits;
    } catch (e) {
      hits = [];
    }
    this.findMatches = NotebookFindRules.matches(hits, pageIds, this.findScope);
    const counts = NotebookFindRules.perPage(this.findMatches);
    this.findCounts = pageIds.map((id: string) => counts.get(id) ?? 0);
    this.findIndex = NotebookFindRules.startAt(this.findMatches, pageIds, this.pageIndex);
    this.showFind();
  }

  private stepFind(by: number): void {
    if (this.findMatches.length === 0) {
      return;
    }
    this.findIndex = NotebookFindRules.wrap(this.findIndex + by, this.findMatches.length);
    this.showFind();
  }

  /** Opens the current match's page; its words are boxed there. */
  private showFind(): void {
    const m = this.currentFind();
    if (m !== undefined) {
      const i = this.pages.findIndex((p: PageSummary) => p.id === m.pageId);
      if (i >= 0 && i !== this.pageIndex) {
        this.controller?.openPageAt(i);
      }
    }
    this.applyFindMarks();
  }

  /** Hands the boxes on the page now open to the canvas, the current match first. */
  private applyFindMarks(): void {
    const m = this.currentFind();
    const page = this.pages[this.pageIndex];
    if (!this.findOpen || m === undefined || page === undefined || m.pageId !== page.id) {
      this.handle.findBoxes = [];
      this.handle.findCurrent = 0;
    } else {
      this.handle.findBoxes = NotebookFindRules.boxesOn(this.findMatches, this.findIndex);
      this.handle.findCurrent = m.boxes.length;
    }
    this.handle.redraw();
  }

  /** The Tape pill in the title bar (flow 6, Main): takes the tape out and puts it away again. */
  @Builder
  tapePill() {
    InkTagChip({
      label: $r('app.string.r2_tape_pill'),
      selected: this.tool === 'tape',
      controlId: 'tapePill',
      onTap: () => {
        if (this.tool === 'tape') {
          this.pickTool(this.beforeTape);
        } else {
          this.beforeTape = this.tool;
          this.pickTool('tape');
        }
      }
    })
  }

  /**
   * The card beside the page while the tape tool is out (flow 6 "Tape" A2): how many strips the
   * page has, what they are for, "Make N occlusion cards" and "Peel all".
   */
  @Builder
  tapeCard(strips: number) {
    Row({ space: 14 }) {
      Stack() {
        InkIcon({ path: KIcons.cards, color: this.c().onSurface, iconSize: 18 })
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor(this.c().warningContainer)

      Column({ space: Spacing.s3 }) {
        Column({ space: 4 }) {
          Text(plural(getContext(this), $r('app.plural.study_tape_strips'), strips))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
          Text($r('app.string.study_tape_line'))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)

        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkButton({
            label: plural(getContext(this), $r('app.plural.study_make_occlusion'), strips),
            variant: InkButtonVariant.PRIMARY,
            controlId: 'tapeMakeCards',
            onTap: () => this.cardsFromTape()
          })

          InkButton({
            label: $r('app.string.study_peel_all'),
            variant: InkButtonVariant.SECONDARY,
            controlId: 'tapePeelAll',
            onTap: () => {
              // Peels every strip, or covers them all again once they are all peeled.
              this.tapePeeled = !this.tapePeeled;
              this.setAllTape(this.tapePeeled);
            }
          })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .alignItems(VerticalAlign.Top)
    .width(380)
    .padding(Spacing.s4)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.l }) // outline-ok: a panel container
    .shadow(inkPanelShadow(InkTheme.isEink(this.colorMode), 10))
    // On the trailing edge: the right, or the left in right to left.
    .position({ x: AppSettings.isRtl() ? Spacing.s4 : '100%', y: 0 })
    .markAnchor({ x: AppSettings.isRtl() ? 0 : '100%', y: 0 })
    .margin({ top: Spacing.s4, right: AppSettings.isRtl() ? 0 : Spacing.s4 }) // physical: mirrored by hand above
    .zIndex(2)
    .id('tapeCard')
  }

  /** Tape A3 after the cards are made: how many, where, and "Study them now". */
  @Builder
  tapeMadeCard(made: TapeMade) {
    Row({ space: 14 }) {
      Stack() {
        InkIcon({ path: IconPaths.check, color: this.c().onAccentContainer, iconSize: 18 })
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor(this.c().accentContainer)

      Column({ space: Spacing.s3 }) {
        Column({ space: 4 }) {
          Text(getContext(this).resourceManager.getStringByNameSync('cg_in_deck',
            plural(getContext(this), $r('app.plural.cg_cards'), made.count),
            deckNameOf(made.deckFile).length > 0 ? deckNameOf(made.deckFile) : this.title))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
          Text($r('app.string.cg_tape_made_line'))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)

        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkButton({
            label: $r('app.string.cg_study_them_now'),
            variant: InkButtonVariant.PRIMARY,
            controlId: 'tapeStudyNow',
            onTap: () => this.studyTapeCards(made)
          })

          InkButton({
            label: $r('app.string.cg_not_now'),
            variant: InkButtonVariant.SECONDARY,
            controlId: 'tapeNotNow',
            onTap: () => {
              if (this.cards !== undefined) {
                this.cards.tapeMade = undefined;
              }
            }
          })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .alignItems(VerticalAlign.Top)
    .width(380)
    .padding(Spacing.s4)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.l }) // outline-ok: a panel container
    .shadow(inkPanelShadow(InkTheme.isEink(this.colorMode), 10))
    // On the trailing edge: the right, or the left in right to left.
    .position({ x: AppSettings.isRtl() ? Spacing.s4 : '100%', y: 0 })
    .markAnchor({ x: AppSettings.isRtl() ? 0 : '100%', y: 0 })
    .margin({ top: Spacing.s4, right: AppSettings.isRtl() ? 0 : Spacing.s4 }) // physical: mirrored by hand above
    .zIndex(2)
    .id('tapeMade')
  }

  /** A session of only the cards the tape made, rated as usual. */
  private studyTapeCards(made: TapeMade): void {
    if (this.cards !== undefined) {
      this.cards.tapeMade = undefined;
    }
    const deck = deckNameOf(made.deckFile);
    const only: MadeCard = { deckFile: made.deckFile, block: made.block, line: 0 };
    const m = new ReviewModel(Study.of(getContext(this)), new StudyRequest('', deck.length > 0 ? deck : this.title, false,
      undefined, only), () => Date.now());
    m.start();
    this.tapeSession = m;
    this.tapeSessionShown = true;
  }

  @Builder
  tapeSessionCover() {
    Stack() {
      if (this.tapeSession !== undefined) {
        ReviewSession({
          model: this.tapeSession as ReviewModel,
          onClose: () => {
            this.tapeSessionShown = false;
          },
          onOpen: (path: string, line: number) => {
            this.tapeSessionShown = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  /**
   * Quick mode over the page (flow 6, Make A2): the cards made here in a strip, then the pill with
   * what to lasso next, the count and Done. The side panel stays closed in quick mode.
   */
  @Builder
  quickModeBar(cards: NotebookCards, draft: CardDraft) {
    Column({ space: Spacing.s3 }) {
      if (cards.madeHere.length > 0) {
        Scroll() {
          Row({ space: Spacing.s3 }) {
            Column() {
              Text($r('app.string.cg_made_here'))
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurface)
                .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
              Text($r('app.string.cg_made_here_from', this.title))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .constraintSize({ maxWidth: 140 })
            ForEach(cards.madeHere, (card: MadeHereCard, i: number) => {
              Column() {
                if (card.question.length > 0) {
                  Image(this.madeHereUri(card.question))
                    .width('100%')
                    .height(40)
                    .objectFit(ImageFit.Contain)
                }
                Divider().color(this.c().outline).margin({ top: 8, bottom: 8 })
                if (card.answer.length > 0) {
                  Image(this.madeHereUri(card.answer))
                    .width('100%')
                    .height(28)
                    .objectFit(ImageFit.Contain)
                }
              }
              .width(196)
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              // A flashcard's face (group 7) with its edge.
              .backgroundColor(InkFlashcardLook.of(this.c()).face)
              .border({ width: 1, color: InkFlashcardLook.of(this.c()).edge, radius: 14 })
              .shadow(inkPanelShadow(InkTheme.isEink(this.colorMode), 2))
              .accessibilityGroup(true)
              .accessibilityText(getContext(this).resourceManager.getStringByNameSync('cg_card_both'))
            }, (card: MadeHereCard, i: number) => `${cards.madeHere.length - i}`)
          }
          .padding({ left: Spacing.s4, right: Spacing.s4 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .id('madeHere')
      }
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.lasso, color: this.c().accent, iconSize: 20 })
        Text($r('app.string.study_quick_mode'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(draft.question === undefined ? $r('app.string.cg_quick_line') : $r('app.string.study_now_answer'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        Text(plural(getContext(this), $r('app.plural.cg_cards'), cards.quickMade))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onAccentContainer)
          .backgroundColor(this.c().accentContainer)
          .borderRadius(16)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .id('quickCount')
        InkButton({
          label: $r('app.string.study_done'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'quickDone',
          onTap: () => {
            const made = cards.end();
            if (made > 0) {
              this.toast(plural(getContext(this), $r('app.plural.study_cards_made'), made));
            }
            this.applyCardMarks();
          }
        })
      }
      .padding({ start: LengthMetrics.vp(18), end: LengthMetrics.vp(8), top: LengthMetrics.vp(6), bottom: LengthMetrics.vp(6) })
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline, radius: 24 }) // outline-ok: a bar container
      .shadow(inkPanelShadow(InkTheme.isEink(this.colorMode), 10))
      .id('quickPill')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .position({ x: 0, y: '100%' })
    .markAnchor({ x: 0, y: '100%' })
    .padding({ bottom: 120 })
    .hitTestBehavior(HitTestMode.Transparent)
    .zIndex(3)
    .id('quickModeBar')
  }

  /** A "Made here" picture as a file in the cache, written once. */
  private madeHereUri(svg: string): string {
    const known = this.madeHereUris.get(svg);
    if (known !== undefined) {
      return known;
    }
    const path = `${getContext(this).cacheDir}/made-here-${this.madeHereUris.size % 64}.svg`;
    try {
      const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, svg);
      fs.closeSync(f);
    } catch (e) {
      return '';
    }
    const uri = `file://${path}?v=${this.madeHereUris.size}`;
    this.madeHereUris.set(svg, uri);
    return uri;
  }

  @Builder
  occlusionCover() {
    Stack() {
      if (this.cards !== undefined && this.cards.occlusion !== undefined) {
        OcclusionEditor({
          cards: this.cards as NotebookCards,
          draft: this.cards.occlusion as OcclusionDraft,
          onClose: () => {
            this.occlusionShown = false;
          },
          onSaved: (made: number) => {
            this.occlusionShown = false;
            this.toast(plural(getContext(this), $r('app.plural.study_occlusion_saved'), made));
            this.applyCardMarks();
          }
        })
      }
      ComfortTintLayer()
    }
    .width('100%')
    .height('100%')
  }

  // Flashcards from the page (LRN-06, LRN-07)

  /** "Lasso picks cards" on or off; on, the lasso is picked and says so. */
  private pickCards(on: boolean): void {
    this.cardPicking = on;
    if (this.cards !== undefined) {
      this.cards.picking = on;
    }
    if (on) {
      if (this.tool !== 'lasso') {
        this.pickTool('lasso');
      }
      this.toast($r('app.string.study_lasso_on'));
    }
  }

  /**
   * A lasso made while the flashcard panel waits for one: the answer, or in quick mode a question;
   * with "Lasso picks cards" on, a lasso without the panel is a new card's question.
   */
  private lassoForCard(): void {
    const cards = this.cards;
    const input = this.handle.input;
    if (cards === undefined || input === undefined || !input.hasSelection()) {
      return;
    }
    if (cards.draft === undefined) {
      if (this.cardPicking && cards.startFlashcard()) {
        this.applyCardMarks();
      }
      return;
    }
    if (cards.lassoForCard()) {
      const failed = cards.save([]);
      if (failed.length > 0) {
        this.toast(failed);
      }
      this.applyCardMarks();
    }
  }

  private refreshCardMarks(): void {
    this.cards?.refreshMarks();
    this.applyCardMarks();
  }

  /** Hands the page's card marks to the canvas. */
  private applyCardMarks(): void {
    this.handle.cardMarks = this.cards === undefined ? [] : this.cards.markBoxes();
    this.handle.redraw();
  }

  private cardsFromTape(): void {
    const cards = this.cards;
    if (cards === undefined) {
      return;
    }
    const n = cards.tapeStrips();
    const failed = cards.occlusionFromTape();
    if (failed.length > 0) {
      this.toast(failed);
      return;
    }
    this.toast(plural(getContext(this), $r('app.plural.study_occlusion_saved'), n));
    this.applyCardMarks();
  }

  @Builder
  aiSheetContent() {
    Scroll() {
      AiPanel({
        mode: this.aiMode,
        startChat: this.askChat,
        path: this.notebookPath,
        folder: parentOf(this.notebookPath),
        canInsert: false,
        onOpen: (p: AiPassage) => {
          this.aiSheet = false;
          const t: SourceTarget = targetOf(p);
          this.openPath(t.path, t.pageId);
        },
        onClose: () => {
          this.aiSheet = false;
        }
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }

  private openAi(mode: string): void {
    this.controller?.saveNow();
    this.askChat = undefined;
    this.aiMode = mode;
    this.aiSheet = true;
  }

  /** The Ask card about the lasso's selection (flow 14 S3, S4). */
  @Builder
  askContent() {
    Column() {
      AskSelectionCard({
        path: this.notebookPath,
        text: this.askText,
        onPut: (answer: string) => this.putAnswer(answer),
        onContinue: (chat: AiChat) => {
          this.askOpen = false;
          this.controller?.saveNow();
          this.askChat = chat;
          this.aiMode = 'ask';
          this.aiSheet = true;
        },
        onClose: () => {
          this.askOpen = false;
        }
      })
    }
    .width('100%')
    .padding(Spacing.s2)
  }

  /** AUD-25: "Ask during the recording", beside the page or in a phone's sheet. */
  @Builder
  askRecordingBody(inSheet: boolean) {
    AskRecordingPanel({
      recording: this.recording,
      inSheet: inSheet,
      notebookPath: this.notebookPath,
      recordingId: this.askRecId,
      isPrivate: this.askRecPrivate,
      chat: this.askRecChat,
      offsetMs: () => this.recorder?.liveOffsetMs ?? 0,
      onTurnOnLive: () => this.turnOnLiveTranscript(),
      onPlay: (ms: number) => this.playAskMoment(ms),
      onClose: () => {
        this.askRecOpen = false;
      }
    })
  }

  /** Ask in the recording card: the panel about this recording; its chat goes on where it was. */
  private openAskRecording(): void {
    const recorder = this.recorder;
    if (recorder === undefined || !recorder.isRecording() || !this.askRecShown) {
      return;
    }
    const id = recorder.recordingId();
    if (id !== this.askRecId || this.askRecChat === undefined) {
      this.askRecId = id;
      this.askRecChat = aiOf(this.library)?.newChat();
    }
    this.askRecPrivate = keepsInMemory(this.notebookPrivacy());
    this.controller?.saveNow();
    this.askRecOpen = true;
    this.onePanel('askRec');
  }

  /** Whether the notebook is encrypted (itself or a folder above it) or locked; unknown counts as private. */
  private notebookPrivacy(): NotebookPrivacy {
    const p = new NotebookPrivacy();
    const lib = this.library;
    if (lib === undefined || this.notebookPath.length === 0) {
      return p;
    }
    try {
      const item = lib.item(this.notebookPath);
      p.known = true;
      p.encrypted = item.encrypted === true;
      p.locked = item.locked === true || AppLockCenter.lockedPaths().indexOf(this.notebookPath) >= 0;
      let folder = parentOf(this.notebookPath);
      while (!p.encrypted && folder.length > 0) {
        p.encrypted = lib.item(folder).encrypted === true;
        folder = parentOf(folder);
      }
    } catch (e) {
      p.known = false;
    }
    return p;
  }

  /** "Turn on live transcript": Settings › Speech on, and the live transcript for this recording from now. */
  private turnOnLiveTranscript(): boolean {
    const context = getContext(this);
    DeviceStore.put(context, SpeechKeys.LIVE, 'true');
    const recorder = this.recorder;
    return recorder !== undefined && recorder.startLive(SpeechPrefs.load(context).language);
  }

  /** After Stop: an answer's moment plays the recording from there. */
  private playAskMoment(ms: number): void {
    const rec = this.askRecId;
    if (rec.length === 0) {
      return;
    }
    if (this.bp() === Breakpoints.SM) {
      this.askRecOpen = false;
    }
    if (this.recordings.find((r: RecordingInfo) => r.id === rec) === undefined) {
      this.reloadRecordings();
    }
    if (this.selectedRec === rec && this.player !== undefined && this.player.currentRec === rec) {
      this.player.seek(ms);
      this.player.play();
      return;
    }
    this.openRecording(rec, ms);
  }

  private readAsk(): void {
    this.askShown = askSelectionShows(aiOf(this.library));
    this.viewsShown = noteViewsShow(aiOf(this.library));
    this.askRecShown = askRecordingShows(aiOf(this.library));
    if (!this.askRecShown) {
      // Off means gone (AUD-22).
      this.askRecOpen = false;
    }
  }

  /** Note views (flow 14 S5, S6): the note's views as tabs, in a sheet. */
  @Builder
  viewsContent() {
    Column() {
      NoteViewsPanel({
        paneBreakpoint: this.paneBreakpoint,
        path: this.notebookPath,
        pageId: this.currentPageId(),
        onClose: () => {
          this.viewsOpen = false;
        },
        onOpenSource: (path: string, pageId: string) => {
          this.viewsOpen = false;
          this.openPath(path, pageId);
        },
        onCopied: (copy: AiViewCopy | null) => {
          if (copy !== null) {
            this.controller?.applyViewCopy(copy);
          }
        },
        onListen: (markdown: string, viewName: string) => {
          this.viewsOpen = false;
          this.openListen(markdown, viewName);
        },
        onMakeCards: (viewPath: string) => {
          this.viewsOpen = false;
          this.openCardsFromNote(viewPath);
        }
      })
    }
    .width('100%')
    .height('100%')
  }

  /** Ask on the lasso: the words read in the selection's strokes, in reading order. */
  private openAsk(): void {
    // Nothing read yet: the card asks about the selection without its words.
    this.askText = this.selectedWords();
    this.askOpen = true;
  }

  /** The words the page's recognition read in the lasso's strokes, in reading order ('' when none). */
  private selectedWords(): string {
    const ids = new Set<string>(this.handle.input?.selection.strokes ?? []);
    let text = '';
    try {
      const read = this.controller?.page?.recognizedText(true);
      if (read !== undefined && read !== null) {
        let line = -1;
        read.words.filter((w: RecognizedWord) => w.strokes.some((id: string) => ids.has(id)))
          .forEach((w: RecognizedWord) => {
            text += text.length === 0 ? w.text : (w.line !== line ? '\n' : ' ') + w.text;
            line = w.line;
          });
      }
    } catch (e) {
      return '';
    }
    return text;
  }

  /**
   * UI-28: Look up, Translate or Search the web with the lassoed handwriting, read on the device first (Core Vision
   * Kit, as Recognize this page and search read it). The core says what the words offer (as 'handwriting': no
   * Replace, recognized handwriting isn't typed text) and gives the text handed over.
   */
  private handwritingTool(tool: SelectionTool): void {
    const page = this.controller?.page;
    if (page === undefined || (this.handle.input?.selection.strokes.length ?? 0) === 0) {
      this.toast($r('app.string.selection_no_handwriting'));
      return;
    }
    readPageForSearch(page).catch(() => false).then(() => {
      const tools = selectionToolsOf(this.library, this.notebookPath, this.selectedWords(), 'handwriting');
      if (tools === undefined || !(tools.lookUp || tools.translate || tools.searchWeb)) {
        this.toast($r('app.string.selection_no_handwriting'));
        return;
      }
      if (!toolOffered(tools, tool)) {
        // Look up takes a word or a short phrase (the core's rule).
        this.toast(tool === 'lookUp' ? $r('app.string.selection_look_up_short') :
          $r('app.string.selection_no_handwriting'));
        return;
      }
      this.selectionTools().run(tool, tools.text);
    });
  }

  /** Look up, Translate and Search the web over this editor (UI-28). */
  private selectionTools(): SelectionToolsPresenter {
    return new SelectionToolsPresenter(getContext(this) as common.UIAbilityContext, this.c().accent,
      (message: ResourceStr) => this.toast(message));
  }

  /** Put on page (S4): the answer on an open blue sticky note beside the selection; Undo takes it off. */
  private putAnswer(answer: string): void {
    this.askOpen = false;
    const c = this.controller;
    if (c === undefined || answer.trim().length === 0) {
      return;
    }
    const size = this.currentPageSize();
    const box = this.handle.input?.box;
    let x = box !== undefined ? box.x + box.width + 12 : this.placeFor(STICKY_SIDE, STICKY_SIDE)[0];
    let y = box !== undefined ? box.y : this.placeFor(STICKY_SIDE, STICKY_SIDE)[1];
    if (!this.isBoard) {
      if (x + STICKY_SIDE > size[0]) {
        // No room on the right: under the selection, or where the view is.
        x = box !== undefined ? Math.max(0, Math.min(size[0] - STICKY_SIDE, box.x)) : x;
        y = box !== undefined ? box.y + box.height + 12 : y;
      }
      y = Math.max(0, Math.min(size[1] - STICKY_SIDE, y));
    }
    c.canvas.addObject(StickyNote.newJson(x, y, InkStickyPaper.colors[2], false, answer.trim()));
    this.toast($r('app.string.ask_put_done'));
  }

  // Title bar: back, sidebar, context line and title; undo, redo, bookmark, insert, add page, more.

  @Builder
  titleBar() {
    Row({ space: Spacing.s1 }) {
      this.barButton(IconPaths.back, $r('app.string.back'), 'editorBack', () => this.close())
      // e2-phone-write: a phone's bar is Back, Pages, the title, Undo, Redo and More; the rest is in More.
      this.barButton(IconPaths.pages, $r('app.string.pages'), 'togglePages', () => this.togglePages())

      // Half-folded (a crease across the bar): the title ends before the crease and the rest waits
      // past it, so nothing sits across the crease.
      if (this.titleRoom() > 0) {
        Column() {
          Text(folderOf(this.notebookPath).length > 0 ?
            $r('app.string.page_of_folder', folderOf(this.notebookPath), this.pageIndex + 1, Math.max(1, this.pages.length)) :
            $r('app.string.page_of', this.pageIndex + 1, Math.max(1, this.pages.length)))
            .fontSize(TypeSize.caption)
            .fontColor(InkToolbarLook.of(this.c()).context)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .id('pageCounter')
          Text(this.title)
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontFamily(ReadingFont.family(FontWeights.headline, false))
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .width(this.titleRoom())
        .margin({ start: LengthMetrics.vp(Spacing.s2) })
        Blank().layoutWeight(1)
      } else {
        Column() {
          Text(folderOf(this.notebookPath).length > 0 ?
            $r('app.string.page_of_folder', folderOf(this.notebookPath), this.pageIndex + 1, Math.max(1, this.pages.length)) :
            $r('app.string.page_of', this.pageIndex + 1, Math.max(1, this.pages.length)))
            .fontSize(TypeSize.caption)
            .fontColor(InkToolbarLook.of(this.c()).context)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .id('pageCounter')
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
      }

      if (this.canvasTools && !this.compactBar()) {
        this.barButton(CanvasIcons.read, $r('app.string.canvas_read_mode'), 'readMode', () => this.toggleReadMode())
      }
      if (this.canvasTools && !this.compactBar()) {
        // Draw with finger, at once and on this device only (#203, as on the iPad); a narrow bar keeps it
        // in the menu and in Settings.
        this.barButton(CanvasIcons.fingerDraw, $r('app.string.settings_draw_finger'), 'fingerDrawing',
          () => this.toggleFingerDrawing())
      }
      if (this.plannerDate.length > 0) {
        this.barButton(IconPaths.today, $r('app.string.planner_today'), 'plannerToday', () => this.plannerToday())
      }
      if (this.cards !== undefined && !this.compactBar() && !this.readMode) {
        this.lassoPicksButton()
        if (this.canvasTools) {
          this.tapePill()
        }
      }
      this.barButton(IconPaths.undo, $r('app.string.undo'), 'undo', () => this.undo())
      this.barButton(IconPaths.redo, $r('app.string.redo'), 'redo', () => this.redo())
      // What goes onto the page on a sunken track (flow 2, Writing): text box, shapes and image
      // with the canvas, then the microphone. The bookmark and Add page are in More.
      if (((this.canvasTools && !this.readMode) || this.hasAudio()) && !this.compactBar()) {
        Divider().vertical(true).height(24).color(this.c().outline).margin({ left: Spacing.s1, right: Spacing.s1 })
        // 38 vp buttons 10 vp apart: each gets a full 48 vp target without overlapping the next.
        Row({ space: 10 }) {
          if (this.canvasTools && !this.readMode) {
            this.insertButton(IconPaths.text, $r('app.string.tool_text'), 'insertText', () => this.pickTool('text'))
            this.insertButton(CanvasIcons.shapes, $r('app.string.tool_shapes'), 'insertShapes', () => {
              this.pickTool('shape');
              this.toolPanel = 'shapes';
            })
            this.insertButton(IconPaths.image, $r('app.string.canvas_insert_image'), 'insertImage', () => this.insertImage())
          }
          // Flow 5 R5 (Ali, 26 Nov 2026): the microphone stays in the insert group, hidden while this notebook records
          // (the recording card or bar has the controls then).
          if (this.hasAudio() && !this.recording) {
            this.insertButton(IconPaths.mic, $r('app.string.audio_record'), 'audioRecord', () => {
              this.onMicPress();
            })
          }
        }
        .padding(3)
        .borderRadius(12)
        .backgroundColor(this.c().surfaceSunken)
        // Flow 5 R1, R3 (Ali 2026-11-27): on tablets one capsule in the title bar, for recording (its
        // card opens under it) and for playback while the player is tucked away; phones have the bar.
        if (this.recording && !this.compactBar()) {
          RecordingCapsule({
            elapsedMs: this.recordingElapsed,
            level: this.recordingLevel,
            paused: this.recordingPaused,
            marks: this.recordingMarks,
            askShown: this.askRecShown,
            onAsk: () => this.openAskRecording(),
            onMark: () => this.markMoment(),
            onTogglePause: () => this.togglePause(),
            onStop: () => {
              this.stopRecording();
            }
          })
        } else if (this.bp() !== Breakpoints.SM && this.audioPlaying && !this.playerShown) {
          this.playbackCapsule()
        }
        if (this.hasAudio()) {
          this.barButton(IconPaths.waveform, $r('app.string.audio_panel_title'), 'audioPanel', () => this.toggleAudioPanel())
        }
        // Flow 5: the transcript opens beside the page from the title bar, as on Android.
        if (this.hasAudio() && this.recordings.length > 0 && this.bp() !== Breakpoints.SM) {
          this.barButton(IconPaths.transcript, $r('app.string.transcript_title'), 'transcriptButton', () => {
            this.transcriptOpen = !this.transcriptOpen;
            if (this.transcriptOpen) {
              this.onePanel('transcript');
            }
          })
        }
        Divider().vertical(true).height(24).color(this.c().outline).margin({ left: Spacing.s1, right: Spacing.s1 })
      }
      if (this.canvasTools && !this.readMode && !this.compactBar()) {
        InkToolbarButton({
          icon: IconPaths.plus,
          label: $r('app.string.canvas_insert'),
          controlId: 'editorInsert',
          hasMenu: true,
          menu: (): void => this.insertMenu()
        })
      }
      // Flow 14 S6: Views while AI features and Note views are on, in read mode too.
      if (this.viewsShown && this.notebookPath.length > 0 && !this.compactBar()) {
        this.barButton(IconPaths.sparkle, $r('app.string.ai_views'), 'viewsButton', () => {
          this.controller?.saveNow();
          this.viewsOpen = true;
        })
      }
      // Notebook info, then More (flow 2, Writing).
      if (!this.compactBar() && this.library !== undefined) {
        this.barButton(IconPaths.search, $r('app.string.r2_find'), 'findButton', () => this.toggleFind())
      }
      if (!this.compactBar()) {
        this.barButton(IconPaths.info, $r('app.string.notebook_info'), 'notebookInfo', () => {
          this.infoSheet = true;
        })
      }
      Column() {
        InkToolbarButton({
          icon: IconPaths.more,
          label: $r('app.string.more'),
          controlId: 'editorMore',
          onTap: () => {
            if (this.bp() === Breakpoints.SM) {
              this.moreSheet = true;
            } else {
              this.moreOpen = !this.moreOpen;
            }
          }
        })
      }
      .bindPopup(this.moreOpen, {
        builder: this.morePopup(),
        placement: Placement.BottomRight,
        enableArrow: false,
        popupColor: this.c().surfaceRaised,
        onStateChange: (e) => {
          if (!e.isVisible) {
            this.moreOpen = false;
          }
        }
      })
      .bindSheet($$this.moreSheet, this.moreSheetContent(), inkSheet({
        height: SheetSize.LARGE,
        detents: [SheetSize.MEDIUM, SheetSize.LARGE],
        dragBar: true,
        title: { title: $r('app.string.more') },
        onDisappear: () => {
          this.moreSheet = false;
        }
      }))
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .onAreaChange((_old: Area, area: Area) => {
      this.titleBox = boxOf(area);
    })
    .backgroundColor(InkToolbarLook.of(this.c()).bar)
    .border({ width: { bottom: 1 }, color: InkToolbarLook.of(this.c()).edge })
  }

  // Builder parameters are passed by value and do not update, so the button's state is read from
  // the component's own state through barActive and barEnabled.
  @Builder
  barButton(icon: string, label: Resource, id: string, action: () => void) {
    // Toolbar (group 2): on state with its fill, edge and icon; unavailable in on-surface-disabled.
    InkToolbarButton({
      icon: icon,
      label: label,
      // Toggles say on or off; plain actions say neither.
      on: this.barToggle(id) ? this.barActive(id) : undefined,
      available: this.barEnabled(id),
      // Back, Undo and Redo point the other way in right to left, as on Android (HDS bidirectional icons).
      directional: id === 'editorBack' || id === 'undo' || id === 'redo',
      controlId: id,
      onTap: action
    })
  }

  /** A 38 vp button of the insert group, on the accent container while its tool or the recording is on. */
  @Builder
  insertButton(icon: string, label: Resource, id: string, action: () => void) {
    Column() {
      InkIcon({
        path: icon,
        color: this.insertActive(id) ? (id === 'audioRecord' ? this.c().danger : this.c().onAccentContainer) : this.c().onSurface
      })
    }
    .justifyContent(FlexAlign.Center)
    .width(38)
    .height(38)
    .borderRadius(10)
    .backgroundColor(this.insertActive(id) ? (id === 'audioRecord' ? this.c().dangerContainer : this.c().accentContainer) :
      Color.Transparent)
    // A 48 vp touch target around the smaller visual (design/accessibility.md).
    .responseRegion({ x: -5, y: -5, width: 48, height: 48 })
    .accessibilityText(label)
    .id(id)
    .onClick(action)
  }

  private insertActive(id: string): boolean {
    if (id === 'audioRecord') {
      return this.recording;
    }
    return (id === 'insertText' && this.tool === 'text') || (id === 'insertShapes' && this.tool === 'shape');
  }

  private hasAudio(): boolean {
    return this.controller !== undefined && this.library !== undefined;
  }

  /** Insert (flow 6): text, shapes, image, sticker, table, checkbox, frame and link. */
  @Builder
  insertMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.tool_text') })
        .onClick(() => this.pickTool('text'))
      MenuItem({ content: $r('app.string.tool_shapes') })
        .onClick(() => {
          this.pickTool('shape');
          this.toolPanel = 'shapes';
        })
      // PAG-26 (`Insert: sticky note and video`).
      MenuItem({ content: $r('app.string.m12_insert_sticky') })
        .onClick(() => this.insertStickyNote())
      MenuItem({ content: $r('app.string.m12_insert_video') })
        .onClick(() => this.insertVideo())
      MenuItem({ content: $r('app.string.canvas_insert_image') })
        .onClick(() => this.insertImage())
      MenuItem({ content: $r('app.string.insert_sticker') })
        .onClick(() => this.openSheet('sticker'))
      MenuItem({ content: $r('app.string.canvas_insert_table') })
        .onClick(() => this.openSheet('table'))
      MenuItem({ content: $r('app.string.canvas_insert_checkbox') })
        .onClick(() => this.insertCheckbox())
      if (this.isBoard) {
        MenuItem({ content: $r('app.string.canvas_insert_frame') })
          .onClick(() => this.insertFrame())
      }
      MenuItem({ content: $r('app.string.link_title') })
        .onClick(() => this.openSheet('link'))
      if (hasNativeMath()) {
        MenuItem({ content: $r('app.string.math_insert_formula') })
          .onClick(() => this.openFormula())
        MenuItem({ content: $r('app.string.math_insert_graph') })
          .onClick(() => this.insertGraph([]))
      }
      MenuItem({ content: $r('app.string.add_page') })
        .onClick(() => this.openAddPage())
      if (canScan()) {
        MenuItem({ content: $r('app.string.sc_scan_pages') })
          .onClick(() => this.startScan())
          .id('insertScan')
      }
      MenuItem({ content: $r('app.string.canvas_add_whiteboard_page') })
        .onClick(() => this.addWhiteboardPage())
    }
  }

  @Builder
  historySheetContent() {
    if (this.historySheet && this.controller !== undefined) {
      HistoryPanel({
        source: this.controller.versionSource(),
        onRestored: (version: NoteVersion) => {
          this.historySheet = false;
          this.controller?.pageRestored((version as PartVersion).pageId);
        }
      })
    }
  }

  /**
   * The note's More (#174, flow 2 `e2-more`, `e2-phone-more`): the page, how you work, the notebook,
   * and Delete page last in the danger color. Rows are 48 vp (HDS: 48 vp recommended, 40 vp the
   * minimum), in two columns on a large window; on a phone a half-modal sheet of cards. The page's
   * own settings (lock, read mode, Linked from, live math, tape) are in the page menu.
   */
  private moreGroups(): MoreRow[][] {
    const phone = this.bp() === Breakpoints.SM;
    // The bar's narrow form (a phone, or a crease across it): what left the bar is here.
    const narrowBar = this.compactBar();
    const page: MoreRow[] = [];
    if (this.library !== undefined) {
      page.push({ id: 'moreFind', label: $r('app.string.more_find'), icon: IconPaths.search, danger: false,
        shortcut: 'Ctrl+F', action: () => this.toggleFind() });
    }
    page.push({ id: 'bookmark', label: this.isBookmarked() ? $r('app.string.remove_bookmark') : $r('app.string.bookmark_page'),
      icon: IconPaths.bookmark, danger: false, shortcut: '', action: () => this.toggleBookmark() });
    page.push({ id: 'addPage', label: $r('app.string.add_page'), icon: IconPaths.plus, danger: false, shortcut: '',
      enabled: canAddPage(this.readMode), action: () => this.openAddPage() });
    page.push({ id: 'pageOverview', label: $r('app.string.more_page_overview'), icon: IconPaths.grid, danger: false,
      shortcut: '', action: () => this.openOverview() });
    page.push({ id: 'changePaper', label: $r('app.string.more_change_paper'), icon: IconPaths.pages, danger: false,
      shortcut: '', enabled: canChangePage(this.readMode, this.pageLocked),
      action: () => this.openChangePaper(this.currentPageId()) });
    if (this.plannerDate.length > 0) {
      page.push({ id: 'plannerCalendar', label: $r('app.string.planner_calendar'), icon: IconPaths.today, danger: false,
        shortcut: '', action: () => this.openSheet('calendar') });
    }

    const work: MoreRow[] = [];
    if (narrowBar && this.canvasTools && !this.readMode) {
      // The phone's bar has no Insert (e2-phone-write): what goes onto the page is here.
      work.push({ id: 'moreText', label: $r('app.string.tool_text'), icon: IconPaths.text, danger: false,
        shortcut: '', action: () => this.pickTool('text') });
      work.push({ id: 'moreShapes', label: $r('app.string.tool_shapes'), icon: CanvasIcons.shapes, danger: false,
        shortcut: '', action: () => {
          this.pickTool('shape');
          this.toolPanel = 'shapes';
        } });
      work.push({ id: 'moreImage', label: $r('app.string.canvas_insert_image'), icon: IconPaths.image, danger: false,
        shortcut: '', action: () => this.insertImage() });
      work.push({ id: 'moreSticky', label: $r('app.string.m12_insert_sticky'), icon: IconPaths.note, danger: false,
        shortcut: '', action: () => this.insertStickyNote() });
    }
    if (narrowBar && this.hasAudio()) {
      // HDS sizes: the phone's bar has no room for these, so More holds them.
      if (!this.recording) {
        work.push({ id: 'moreRecord', label: $r('app.string.audio_record'), icon: IconPaths.mic, danger: false,
          shortcut: '', action: () => this.onMicPress() });
      }
      work.push({ id: 'moreRecordings', label: $r('app.string.audio_panel_title'), icon: IconPaths.waveform,
        danger: false, shortcut: '', action: () => this.toggleAudioPanel() });
    }
    if (narrowBar && this.viewsShown && this.notebookPath.length > 0) {
      work.push({ id: 'moreViews', label: $r('app.string.ai_views'), icon: IconPaths.sparkle, danger: false,
        shortcut: '', action: () => {
          this.controller?.saveNow();
          this.viewsOpen = true;
        } });
    }
    // AUD-26 (f5-m12): the notebook read aloud with the device's voices; "As a conversation" is inside, behind AI.
    if (this.listenShows()) {
      work.push({ id: 'moreListen', label: $r('app.string.listen_title'), icon: IconPaths.speaker, danger: false,
        shortcut: '', action: () => this.openListen('', '') });
    }
    // LRN-16 (f6-m12, Apple #873): drafts from this notebook, beside the page; behind AI and its card switch.
    if (this.notebookPath.length > 0 && cardsFromNoteShows(aiOf(this.library))) {
      work.push({ id: 'moreCardsFromNote', label: $r('app.string.study_cards_from_this_note'), icon: IconPaths.study,
        danger: false, shortcut: '', action: () => this.openCardsFromNote() });
    }
    // Between Recordings and Read mode, as `e2-more` has it.
    work.push({ id: 'replayStrokes', label: $r('app.string.replay_strokes'), icon: IconPaths.play, danger: false,
      shortcut: '', action: () => this.startReplay() });
    if (this.canvasTools) {
      work.push({ id: 'moreReadMode', label: $r('app.string.canvas_read_mode'), icon: IconPaths.reading, danger: false,
        shortcut: '', action: () => this.toggleReadMode() });
      // PAG-09: one page at a time like a book, or the pages below each other (#203).
      work.push({ id: 'pageFlow', label: $r('app.string.page_flow_horizontal'), icon: IconPaths.pages, danger: false,
        shortcut: '', isOn: this.pageFlow === 'horizontal', action: () => {
          this.controller?.canvas.setPageFlow(this.pageFlow === 'horizontal' ? 'vertical' : 'horizontal');
          this.pageFlow = this.controller?.canvas.pageFlow() ?? 'vertical';
          this.canvasRev++;
        } });
    }
    if (this.notebookPath.length > 0 && aiIsOn(aiOf(this.library))) {
      work.push({ id: 'aiSummarize', label: $r('app.string.ai_summarize'), icon: IconPaths.sparkle, danger: false,
        shortcut: '', action: () => this.openAi('summary') });
      work.push({ id: 'aiAsk', label: $r('app.string.ai_ask_notebook'), icon: IconPaths.sparkle, danger: false,
        shortcut: '', action: () => this.openAi('ask') });
    }
    if (!phone) {
      // Focus mode and Draw with finger need the tablet (e2-phone-more).
      work.push({ id: 'editorFocus', label: $r('app.string.focus_mode'), icon: IconPaths.expand, danger: false,
        shortcut: '', action: () => FocusMode.request(true) });
      // After Focus mode, as `e2-more` has it: choose what opens beside this notebook.
      work.push({ id: 'openSideBySide', label: $r('app.string.more_side_by_side'), icon: IconPaths.pages, danger: false,
        shortcut: '', action: () => AppStorage.setOrCreate('inkstead.openBeside', `${this.notebookPath}|${Date.now()}`) });
      work.push({ id: 'moreFingerDrawing', label: $r('app.string.settings_draw_finger'), icon: IconPaths.ballpoint,
        danger: false, shortcut: '', isOn: this.fingerDraws, action: () => this.toggleFingerDrawing() });
    }
    if (phone && this.canvasTools && this.cards !== undefined) {
      // On a phone the study pills of the bar live here (flow 6).
      work.push({ id: 'lassoPicksCards', label: $r('app.string.study_lasso_picks'), icon: IconPaths.lasso, danger: false,
        shortcut: '', isOn: this.cardPicking, action: () => this.pickCards(!this.cardPicking) });
      if (this.cards.tapeStrips() > 0) {
        work.push({ id: 'cardsFromTape', label: plural(getContext(this), $r('app.plural.study_from_tape'), this.cards.tapeStrips()),
          icon: IconPaths.study, danger: false, shortcut: '', action: () => this.cardsFromTape() });
      }
    }

    const notebook: MoreRow[] = [];
    if (this.controller !== undefined && this.controller.hasPaper) {
      notebook.push({ id: 'notebookSettings', label: $r('app.string.notebook_settings'), icon: IconPaths.settings,
        danger: false, shortcut: '', action: () => this.openNotebookSettings() });
    }
    notebook.push({ id: 'moreNotebookInfo', label: $r('app.string.more_info'), icon: IconPaths.info, danger: false,
      shortcut: '', action: () => {
        this.infoSheet = true;
      } });
    notebook.push({ id: 'versionHistory', label: $r('app.string.history_menu'), icon: IconPaths.restore, danger: false,
      shortcut: '', action: () => {
        this.controller?.saveNow();
        this.historySheet = true;
      } });
    if (this.canvasTools) {
      notebook.push({ id: 'exportPdf', label: $r('app.string.more_export'), icon: IconPaths.importFile, danger: false,
        shortcut: '', action: () => this.openSheet('pdf') });
    }
    // M9: "Lock now" in a locked notebook (PAG-25); it closes and asks again next time.
    if (AppLockCenter.lockedPaths().indexOf(this.notebookPath) >= 0) {
      notebook.push({ id: 'lockNow', label: $r('app.string.applock_lock_now'), icon: IconPaths.lockShield, danger: false,
        shortcut: '', action: () => {
          this.controller?.saveNow();
          AppLockCenter.lockNow();
          Announcer.say(getContext(this).resourceManager.getStringSync($r('app.string.a11y_notebook_locked').id));
        } });
    }
    if (BuildProfile.DEBUG) {
      notebook.push({ id: 'inkBlockTest', label: $r('app.string.ink_block_test'), icon: IconPaths.note, danger: false,
        shortcut: '', action: () => {
          this.scratchOpen = true;
        } });
    }
    const groups: MoreRow[][] = [page, work, notebook].filter((g: MoreRow[]) => g.length > 0);
    groups.push([{ id: 'deletePage', label: $r('app.string.delete_page'), icon: IconPaths.trash, danger: true,
      shortcut: '', enabled: canDeletePage(this.pages.length, this.readMode, this.pageLocked),
      action: () => this.deletePage(this.currentPageId()) }]);
    return groups;
  }

  /** The page menu's canvas rows act on the open page, so a held page opens first (#174). */
  private pageSetting(index: number, what: string): void {
    if (index !== this.pageIndex) {
      this.controller?.openPageAt(index);
    }
    if (what === 'lock') {
      this.togglePageLock();
    } else if (what === 'read') {
      this.toggleReadMode();
    } else if (what === 'linkedFrom') {
      this.openSheet('linkedFrom');
    } else if (what === 'tapeShow') {
      this.setAllTape(true);
    } else if (what === 'tapeHide') {
      this.setAllTape(false);
    } else if (what.startsWith('liveMath:')) {
      this.setLiveMathMode(what.substring('liveMath:'.length));
    }
  }

  /** A row closes the menu before it acts; a switch acts and leaves it open. */
  private pickMore(row: MoreRow): void {
    if (row.enabled === false) {
      return;
    }
    if (row.isOn === undefined) {
      this.moreOpen = false;
      this.moreSheet = false;
    }
    row.action();
  }

  private moreColumn(column: number): MoreRow[] {
    const rows: MoreRow[] = [];
    this.moreGroups().forEach((g: MoreRow[]) => g.forEach((r: MoreRow) => rows.push(r)));
    const half = Math.floor(rows.length / 2);
    return column === 0 ? rows.slice(0, half) : rows.slice(half);
  }

  @Builder
  moreRow(row: MoreRow) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: row.icon, iconSize: 20, color: row.danger ? this.c().danger : this.c().onSurfaceMuted })
      Text(row.label)
        .fontSize(TypeSize.body)
        .fontColor(row.danger ? this.c().danger : this.c().onSurface)
        .layoutWeight(1)
      if (row.shortcut.length > 0) {
        Text(row.shortcut).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      }
      if (row.isOn !== undefined) {
        InkSwitch({
          isOn: row.isOn,
          label: row.label
        })
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .borderRadius(10)
    .accessibilityGroup(true)
    .enabled(row.enabled ?? true)
    .opacity((row.enabled ?? true) ? 1 : MORE_DIMMED)
    .onClick(() => this.pickMore(row))
    .id(row.id)
  }

  @Builder
  morePopup() {
    if (this.bp() === Breakpoints.LG) {
      // The rows fill the first column, then the second, so Delete page ends the second (e2-more).
      Row({ space: Spacing.s1 }) {
        Column() {
          ForEach(this.moreColumn(0), (row: MoreRow) => {
            this.moreRow(row)
          }, (row: MoreRow) => row.id)
        }
        .width(270)
        Column() {
          ForEach(this.moreColumn(1), (row: MoreRow) => {
            this.moreRow(row)
          }, (row: MoreRow) => row.id)
        }
        .width(270)
      }
      .alignItems(VerticalAlign.Top)
      .padding(Spacing.s2)
      .id('moreMenu')
    } else {
      Column() {
        ForEach(this.moreGroups(), (group: MoreRow[], i: number) => {
          if (i > 0) {
            Divider().color(this.c().outline).margin({ top: Spacing.s1, bottom: Spacing.s1 })
          }
          ForEach(group, (row: MoreRow) => {
            this.moreRow(row)
          }, (row: MoreRow) => row.id)
        }, (group: MoreRow[], i: number) => `${i}-${group.length}`)
      }
      .width(300)
      .padding(Spacing.s2)
      .id('moreMenu')
    }
  }

  @Builder
  moreSheetContent() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        ForEach(this.moreGroups(), (group: MoreRow[]) => {
          Column() {
            ForEach(group, (row: MoreRow) => {
              this.moreRow(row)
            }, (row: MoreRow) => row.id)
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.c().surfaceRaised)
        }, (group: MoreRow[], i: number) => `${i}-${group.length}`)
      }
      .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s4 })
    }
    .id('moreSheet')
  }

  // The audio long-press menu (AUD-02 step 7): "Play from here" and "Copy time link".

  @Builder
  audioMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.audio_play_from_here') })
        .onClick(() => {
          const hit = this.audioMenuHit;
          this.closeAudioMenu();
          if (hit !== undefined) {
            this.playAt(hit);
          }
        })
      MenuItem({ content: $r('app.string.audio_copy_time_link') })
        .onClick(() => this.copyTimeLink())
    }
  }

  // Sidebar: pages, outline and layers (PAG-11, PEN-20).

  @Builder
  sidebar(columns: number) {
    Column() {
      if (this.canvasTools) {
        SidebarTabs({
          selected: this.sideTab,
          onSelect: (tab: string) => {
            this.sideTab = tab;
            this.controller?.refreshHeadings();
          }
        })
      }
      if (!this.canvasTools || this.sideTab === 'pages') {
        this.overview(columns)
      } else if (this.sideTab === 'outline' && this.controller !== undefined) {
        OutlinePanel({
          session: this.controller.canvas,
          revision: this.canvasRev,
          onOpen: (item: OutlineItem) => {
            this.controller?.openPageById(item.pageId);
            if (!this.usesPanel()) {
              this.overviewSheet = false;
            }
          },
          onAdd: () => this.startPrompt('outlineAdd', ''),
          onRename: (item: OutlineItem) => {
            this.promptOutline = item;
            this.startPrompt('outline', item.title);
          },
          found: this.headings,
          currentPageId: this.pages[this.pageIndex] !== undefined ? this.pages[this.pageIndex].id : '',
          onFound: (h: HandwritingHeading) => {
            this.controller?.openPageById(h.pageId);
            if (!this.usesPanel()) {
              this.overviewSheet = false;
            }
          }
        })
      } else if (this.controller !== undefined) {
        LayersPanel({
          session: this.controller.canvas,
          revision: this.canvasRev,
          onRename: (layer: LayerInfo) => {
            this.promptLayer = layer;
            this.startPrompt('layer', layer.name);
          },
          onChanged: () => this.canvasChanged()
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  overview(columns: number) {
    PageOverview({
      controller: this.controller,
      pages: this.pages,
      currentIndex: this.pageIndex,
      columns: columns,
      headings: withHandwriting(this.canvasTools && this.canvasRev >= 0 && this.controller !== undefined ?
        this.controller.canvas.outline : [], this.headings),
      onOpen: (i: number) => {
        this.controller?.openPageAt(i);
        if (!this.usesPanel()) {
          this.overviewSheet = false;
        }
      },
      onAdd: () => this.openAddPage(),
      onDuplicate: (id: string) => this.controller?.duplicatePage(id),
      onDelete: (id: string) => this.deletePage(id),
      onMove: (from: number, to: number) => this.controller?.movePage(from, to),
      onBookmark: (id: string, on: boolean) => this.controller?.setBookmark(id, on),
      onChangePaper: (id: string) => this.openChangePaper(id),
      canvasTools: this.canvasTools,
      hasLiveMath: this.canvasTools && hasNativeInkTools(),
      liveMathMode: this.liveMathMode,
      pageLocked: this.pageLocked,
      readMode: this.readMode,
      onPageSetting: (i: number, what: string) => this.pageSetting(i, what),
      phone: Breakpoints.isPhone(this.bp()),
      deletedPages: this.deletedPages,
      onRestore: (id: string) => this.controller?.restorePage(id),
      onOverview: () => this.openOverview()
    })
  }

  @Builder
  overviewCover() {
    PageOverviewScreen({
      controller: this.controller,
      title: this.title,
      pages: this.pages,
      currentIndex: this.pageIndex,
      deletedPages: this.deletedPages,
      columns: this.usesPanel() ? 6 : 3,
      canExport: this.canvasTools,
      phone: Breakpoints.isPhone(this.bp()),
      canvasTools: this.canvasTools,
      hasLiveMath: this.canvasTools && hasNativeInkTools(),
      liveMathMode: this.liveMathMode,
      pageLocked: this.pageLocked,
      readMode: this.readMode,
      menuActions: this.pageMenuActions(true),
      onOpen: (i: number) => {
        this.controller?.openPageAt(i);
        this.overviewShown = false;
      },
      onClose: () => {
        this.overviewShown = false;
      },
      onRotate: (ids: string[], quarters: number) => this.rotatePages(ids, quarters),
      onDuplicate: (ids: string[]) => this.controller?.duplicatePages(ids),
      onPaper: (ids: string[]) => {
        this.overviewShown = false;
        if (ids.length > 0) {
          this.openChangePaper(ids[0]);
          this.paperMorePageIds = ids.slice(1);
        }
      },
      onBookmark: (ids: string[], on: boolean) => this.controller?.setBookmarks(ids, on),
      onExport: (ids: string[]) => this.exportPagesPdf(ids),
      onDelete: (ids: string[]) => {
        this.controller?.deletePages(ids);
        // HDS toasts carry no button: the toast says where the pages went (#274).
        this.toast(ids.length === 1 ? $r('app.string.page_moved_to_deleted') :
          getContext(this).resourceManager.getStringSync($r('app.string.ov_pages_moved').id, ids.length));
      },
      onRestore: (id: string) => this.controller?.restorePage(id),
      moveTargets: this.controller !== undefined ? this.controller.otherNotebooks() : [],
      onMoveTo: (ids: string[], to: string, title: string) => {
        if (this.controller?.movePages(ids, to)) {
          // HDS toasts carry no button: the pages wait in Deleted pages here (#274).
          this.toast(getContext(this).resourceManager.getStringSync($r('app.string.ov_moved_to').id, title));
        }
      },
      onMoveToNew: (ids: string[], name: string) => {
        const title = this.controller?.movePagesToNew(ids, name.trim().length > 0 ? name.trim() :
          getContext(this).resourceManager.getStringSync($r('app.string.untitled_notebook').id)) ?? '';
        if (title.length > 0) {
          this.toast(getContext(this).resourceManager.getStringSync($r('app.string.ov_moved_to').id, title));
        }
      }
    })
  }

  @Builder
  overviewSheetContent() {
    Column() {
      this.sidebar(3)
    }
    .width('100%')
    .height('100%')
  }

  /**
   * Notebook settings (flow 2, More → Notebook settings): the paper new pages get, the reading
   * direction and live math for every page. The boards have no drawing of it; it is built from the
   * Add page sheet's parts (group titles, radios, chips, switch).
   */
  @Builder
  notebookSettingsContent() {
    Scroll() {
      Column({ space: Spacing.s6 }) {
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.new_pages_get'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
          this.settingsRadio($r('app.string.paper_of_page_before'), this.settingsDefaults === null, 'newPagesBefore', () => {
            this.controller?.setPageDefaults(null);
            this.settingsDefaults = null;
          })
          this.settingsRadio($r('app.string.this_notebooks_paper'), this.settingsDefaults !== null, 'newPagesNotebook',
            () => this.openPaperDefaults())
          if (this.settingsDefaults !== null) {
            Row({ space: Spacing.s3 }) {
              Text(this.paperLine(this.settingsDefaults))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
                .id('notebookPaperSummary')
              InkButton({
                label: $r('app.string.paper_change'),
                variant: InkButtonVariant.QUIET,
                controlId: 'notebookPaperChange',
                onTap: () => this.openPaperDefaults()
              })
                .constraintSize({ minHeight: Size.hitTarget })
            }
            .width('100%')
            .padding({ start: LengthMetrics.vp(28) })
          }
          Text($r('app.string.notebook_paper_hint'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.reading_direction'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
          Row({ space: 6 }) {
            this.settingsChip($r('app.string.left_to_right'), this.settingsDirection === 'ltr', 'direction-ltr', 'ltr')
            this.settingsChip($r('app.string.right_to_left'), this.settingsDirection === 'rtl', 'direction-rtl', 'rtl')
          }
          Text($r('app.string.reading_direction_hint'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        if (this.canvasTools && hasNativeInkTools()) {
          Column({ space: Spacing.s2 }) {
            Text($r('app.string.live_math_group'))
              .fontSize(TypeSize.footnote)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurfaceMuted)
            Row() {
              Text($r('app.string.live_math_every_page'))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              InkSwitch({
                isOn: this.settingsLiveMath,
                label: $r('app.string.live_math_every_page')
              })
                .hitTestBehavior(HitTestMode.None)
            }
            .width('100%')
            .constraintSize({ minHeight: Size.hitTarget })
            .accessibilityGroup(true)
            .accessibilityText($r('app.string.live_math_every_page'))
            .accessibilityChecked(this.settingsLiveMath)
            .onClick(() => {
              this.setLiveMathMode(this.settingsLiveMath ? 'off' : 'notebook');
              this.settingsLiveMath = this.readLiveMathMode() === 'notebook';
            })
            .id('notebookLiveMath')
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
        }
      }
      .padding({ left: Spacing.s6, right: Spacing.s6, top: Spacing.s4, bottom: Spacing.s6 })
      .width('100%')
    }
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  settingsRadio(label: Resource, on: boolean, id: string, pick: () => void) {
    InkSettingsRow({
      kind: InkSettingsRowKind.CHOICE,
      title: label,
      on: on,
      group: 'newPages',
      divider: false,
      controlId: id,
      onTap: () => pick()
    })
  }

  @Builder
  settingsChip(label: Resource, on: boolean, id: string, direction: string) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(on ? this.c().surface : this.c().onSurface)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .constraintSize({ minHeight: 36 })
      .responseRegion([{ x: 0, y: -6, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(Radius.full)
      .backgroundColor(on ? this.c().onSurface : this.c().surfaceRaised)
      .border({ width: 1, color: on ? Color.Transparent : this.c().outlineStrong, radius: Radius.full })
      .accessibilitySelected(on)
      .onClick(() => {
        this.controller?.setRightToLeft(direction === 'rtl');
        this.settingsDirection = this.controller !== undefined ? this.controller.direction : direction;
      })
      .id(id)
  }

  /** "Lined, cream, A4 portrait". */
  private paperLine(p: PagePaper): string {
    const rm = getContext(this).resourceManager;
    const tpl = templateLabel(p.template);
    const name = paperColorName(p.color);
    const color = rm.getStringSync((name === 'cream' ? $r('app.string.paper_color_cream') : name === 'gray' ?
      $r('app.string.paper_color_gray') : name === 'dark' ? $r('app.string.paper_color_dark') :
      $r('app.string.paper_color_white')).id);
    const size = p.size === 'endless-v' ? rm.getStringSync($r('app.string.paper_size_endless').id) :
      `${p.size} ${rm.getStringSync((p.orientation === 'landscape' ? $r('app.string.paper_landscape') :
        $r('app.string.paper_portrait')).id)}`;
    return rm.getStringSync($r('app.string.paper_summary_full').id, tpl, color, size);
  }

  /** Notebook info (flow 2, Writing): what the app knows about the notebook. */
  @Builder
  infoSheetContent() {
    Scroll() {
      Column({ space: Spacing.s2 }) {
        Text($r('app.string.info_properties'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
        Column() {
          this.infoRow($r('app.string.info_folder'), folderOf(this.notebookPath).length > 0 ?
            folderOf(this.notebookPath) : getContext(this).resourceManager.getStringSync($r('app.string.all_notes').id))
          this.infoRow($r('app.string.info_paper'), this.paperLabel())
        }
        .padding({ left: 14, right: 14, top: 4, bottom: 4 })
        .borderRadius(14)
        .backgroundColor(this.c().surfaceRaised)
        Text($r('app.string.nb_info_details'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .margin({ top: Spacing.s3 })
        Column() {
          this.infoRow($r('app.string.info_pages'), `${this.pages.length}`)
          this.infoRow($r('app.string.info_bookmarks'), `${this.pages.filter((p: PageSummary) => p.bookmarked).length}`)
          if (this.hasAudio()) {
            this.infoRow($r('app.string.info_recordings'), `${this.recordings.length}`)
          }
          if (this.lastModified() > 0) {
            this.infoRow($r('app.string.info_modified'), formatDateTime(this.lastModified(), AppSettings.localeTag()))
          }
        }
        .padding({ left: 14, right: 14, top: 4, bottom: 4 })
        .borderRadius(14)
        .backgroundColor(this.c().surfaceRaised)
        Text(this.notebookPath)
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .margin({ top: Spacing.s2 })
      }
      .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s6 })
    }
    .id('notebookInfoSheet')
  }

  @Builder
  infoRow(label: Resource, value: string) {
    Row() {
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
      Text(value)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
    }
    .width('100%')
    .constraintSize({ minHeight: 40 })
  }

  /** "Lined, A4" for the page on screen. */
  private paperLabel(): string {
    const page = this.pages[this.pageIndex];
    if (page === undefined) {
      return '';
    }
    const size = paperSizeName(page.width, page.height);
    return size.length > 0 ? `${templateLabel(page.template)}, ${size}` : templateLabel(page.template);
  }

  private lastModified(): number {
    let ms = 0;
    this.pages.forEach((p: PageSummary) => {
      ms = Math.max(ms, p.modifiedMs);
    });
    return ms;
  }

  @Builder
  paperSheetContent() {
    PaperSheet({
      templates: this.templates,
      selected: this.paperTemplate,
      adding: this.paperAdding,
      defaults: this.paperDefaultsMode,
      startColor: this.paperStart.color,
      startSize: this.paperStart.size,
      startOrientation: this.paperStart.orientation,
      onConfirmPaper: (paper: PagePaper, atEnd: boolean, useForNew: boolean) => this.confirmPaperWith(paper, atEnd,
        useForNew),
      pageWidth: this.pages[this.pageIndex] !== undefined ? this.pages[this.pageIndex].width : 595.28,
      pageHeight: this.pages[this.pageIndex] !== undefined ? this.pages[this.pageIndex].height : 841.89,
      onPick: (t: string) => {
        this.paperTemplate = t;
      },
      canScan: this.paperAdding && canScan(),
      onScan: () => this.startScan(),
      onCancel: () => {
        this.paperSheet = false;
      }
    })
  }

  // Tool panels above the tray

  @Builder
  toolPanels() {
    if (this.penBoxOpen && this.popover() === 'center') {
      this.penBox()
    } else if (this.penBoxOpen) {
      // Flow 11 (UI-06): the pen box on the side away from the writing hand.
      Row() {
        this.penBox()
      }
      .width('100%')
      .direction(Direction.Ltr)
      .justifyContent(this.popover() === 'left' ? FlexAlign.Start : FlexAlign.End)
    }
    this.otherToolPanels()
  }

  /** The page's live math mode, as the page menu shows it. */
  private readLiveMathMode(): string {
    const book = this.controller?.notebook;
    try {
      return book !== undefined && typeof book.liveMathMode === 'function' ? book.liveMathMode(this.currentPageId()) :
        'off';
    } catch (e) {
      return 'off';
    }
  }

  private setLiveMathMode(mode: string): void {
    const book = this.controller?.notebook;
    try {
      if (book !== undefined && typeof book.setLiveMathMode === 'function') {
        book.setLiveMathMode(this.currentPageId(), mode);
      }
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
    this.liveMathMode = this.readLiveMathMode();
    this.liveMathRevision++;
  }

  @Builder
  penBox() {
    Column() {
      PenBox({
        // Never wider than the window (split screen, floating window): HDS sizes.
        panelWidth: Math.max(240, Math.min(this.bp() === Breakpoints.SM ? 328 : 620, this.viewW - 24)),
        tool: this.penToolForBox(),
        color: this.currentColor(),
        penWidth: this.currentWidth(),
        presets: this.presets,
        activePreset: this.activePreset,
        canvasTools: this.canvasTools,
        nibAngle: this.nibAngle,
        ratio: this.nibRatio,
        lineStyle: this.lineStyle,
        canFill: this.canvasTools && hasNativeInkTools(),
        fillMode: this.fillMode,
        fillGapMm: this.fillGapMm,
        wetness: this.watercolorWetness,
        onWetness: (w: number) => {
          // Kept on this device: the pen box's saved pens carry tool, color and width only (PEN-34).
          this.watercolorWetness = w;
          this.settings.watercolorWetness = w;
          CanvasPrefs.set('watercolorWetness', w);
        },
        onFillMode: (fill: boolean) => {
          this.fillMode = fill;
        },
        onFillGapMm: (mm: number) => {
          this.fillGapMm = mm;
          const lib = this.controller?.libraryHandle;
          try {
            if (lib !== undefined && typeof lib.setFillGapMm === 'function') {
              lib.setFillGapMm(mm);
            }
          } catch (e) {
            // Kept for this session.
          }
        },
        onPreset: (p: PenPreset) => this.applyPreset(p),
        onTool: (t: string) => {
          this.tool = t;
          this.activePreset = '';
          if (isArtPen(t)) {
            this.artPen = t;
          }
        },
        onWidth: (w: number) => this.setWidth(w),
        onColor: (color: string) => this.setColor(color),
        onSavePreset: () => this.savePreset(),
        onDeletePreset: (id: string) => this.storePresets(this.presets.filter((p: PenPreset) => p.id !== id)),
        onMovePreset: (from: number, to: number) => this.storePresets(movePreset(this.presets, from, to)),
        onRenamePreset: (id: string, name: string) => {
          const clean = cleanPresetName(name);
          if (clean.length > 0) {
            this.storePresets(this.presets.map((p: PenPreset): PenPreset => {
              const named: PenPreset = { id: p.id, name: p.id === id ? clean : p.name, style: p.style };
              return named;
            }));
          }
        },
        onClose: () => {
          this.penBoxOpen = false;
        },
        onNib: (angle: number, ratio: number) => {
          this.nibAngle = angle;
          this.nibRatio = ratio;
          this.settings.nibAngle = angle;
          this.settings.ratio = ratio;
        },
        onLineStyle: (style: LineStyle) => {
          this.lineStyle = style;
          this.settings.lineStyle = style;
        }
      })
    }
    .direction(Direction.Auto)
  }

  @Builder
  otherToolPanels() {
    if (this.eraserOpen) {
      EraserPanel({
        partial: this.eraserPartial,
        radius: this.eraserRadius,
        canvasTools: this.canvasTools,
        filter: this.eraseFilter,
        scribble: this.scribble,
        matchCount: this.matchCount,
        onPartial: (partial: boolean) => {
          this.eraserPartial = partial;
        },
        onRadius: (r: number) => {
          this.eraserRadius = r;
        },
        onFilter: (kind: string) => this.toggleEraseKind(kind),
        onScribble: (on: boolean) => {
          this.scribble = on;
          this.settings.scribble = on;
          CanvasPrefs.set('scribble', on);
        },
        onEraseAll: () => this.eraseAll()
      })
    }
    if (this.toolPanel.length > 0) {
      Column() {
        if (this.toolPanel === 'shapes') {
          ShapePanel({ settings: this.settings, onChanged: () => this.canvasChanged() })
        } else if (this.toolPanel === 'tape') {
          TapePanel({
            settings: this.settings,
            onChanged: () => this.canvasChanged(),
            onShowAll: (open: boolean) => this.setAllTape(open)
          })
        } else if (this.toolPanel === 'laser') {
          LaserPanel({ settings: this.settings, onChanged: () => this.canvasChanged() })
        } else {
          MoreToolsPanel({
            settings: this.settings,
            tool: this.tool,
            trayHidden: this.trayHidden,
            pageW: this.currentPageSize()[0],
            pageH: this.currentPageSize()[1],
            onPick: (t: string) => {
              if (this.trayHidden.indexOf(t) >= 0) {
                // A pen from the tray's overflow: picked as on the tray (its colour and width come along).
                this.toolPanel = '';
                this.pickTool(t);
                return;
              }
              this.tool = t;
              this.toolPanel = t === 'tape' || t === 'laser' ? t : '';
            },
            onRuler: (kind: string) => this.setRuler(kind),
            onMirror: (axis: MirrorAxis | undefined) => {
              this.settings.mirror = axis;
              this.canvasChanged();
            },
            onZoomWindow: (on: boolean) => this.setZoomWindow(on),
            onChanged: () => this.canvasChanged()
          })
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: this.bp() === Breakpoints.SM ? 328 : 400, maxHeight: 420 })
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline }) // outline-ok: a popover container
    }
  }

  // Sheets: stickers, links, PDF export, table size and the planner calendar.

  @Builder
  canvasSheet() {
    Column() {
      if (this.sheet === 'sticker') {
        StickerSheet({
          library: this.canvasLib(),
          onPick: (pack: StickerPack, sticker: Sticker) => this.placeSticker(pack, sticker),
          onClose: () => this.closeSheet()
        })
      } else if (this.sheet === 'link' || this.sheet === 'selectionLink' || this.sheet === 'linkedFrom') {
        LinkSheet({
          pages: this.pages,
          currentPage: this.currentPageId(),
          notebookPath: this.notebookPath,
          backlinks: this.backlinks,
          canLink: this.sheet !== 'linkedFrom',
          onLink: (target: string) => this.addLink(target),
          onOpenBacklink: (ref: LinkRef) => {
            this.closeSheet();
            this.openPath(ref.sourcePath, '');
          },
          onClose: () => this.closeSheet()
        })
      } else if (this.sheet === 'pdf' && this.controller !== undefined) {
        PdfExportSheet({
          layers: this.controller.canvas.layers,
          pageCount: this.pages.length,
          onExport: (allPages: boolean, layerIds: string[], tape: boolean) => this.exportPdf(allPages, layerIds, tape),
          onClose: () => this.closeSheet()
        })
      } else if (this.sheet === 'table') {
        TablePicker({ onPick: (rows: number, cols: number) => this.insertTable(rows, cols) })
      } else if (this.sheet === 'calendar') {
        PlannerCalendarSheet({
          plannerDate: this.plannerDate,
          onPut: (text: string) => this.putOnPage(text),
          onClose: () => this.closeSheet()
        })
      } else if (this.sheet === 'math') {
        MathSheet({
          initial: this.mathInitial,
          editing: this.mathEditId.length > 0,
          reading: this.mathReading,
          candidates: this.mathCandidates,
          fromText: this.mathFromText,
          notRead: this.mathNotRead,
          handwriting: this.mathInk,
          onInsert: (latex: string) => this.insertFormula(latex),
          onGraph: (formula: string) => this.insertGraph([formula]),
          onCopy: (latex: string) => this.copied(copyText(latex)),
          onClose: () => this.closeSheet()
        })
      } else if (this.sheet === 'graph') {
        GraphSheet({
          objectJson: this.graphJson,
          onSave: (patch: string) => {
            this.controller?.canvas.updateObject(this.graphId, patch);
            this.graphIsNew = false;
            this.closeSheet();
          },
          onClose: () => this.closeSheet()
        })
      }
    }
    .width('100%')
  }

  // Formulas and graphs (AUD-18, AUD-19)

  /** Insert › Formula: the math sheet on an empty formula. */
  private openFormula(): void {
    this.mathStrokes = [];
    this.mathInk = [];
    this.mathAt = [];
    this.mathEditId = '';
    this.mathInitial = '';
    this.mathReading = false;
    this.mathCandidates = [];
    this.mathFromText = false;
    this.mathNotRead = false;
    this.openSheet('math');
  }

  /**
   * "Math" on the lasso menu: a selected formula or graph opens to edit; strokes are read as a
   * formula through Core Vision Kit and the core (there is no math model yet).
   */
  private mathForSelection(): void {
    const c = this.controller;
    const input = this.handle.input;
    if (c === undefined || input === undefined) {
      return;
    }
    const sel = input.selection;
    if (sel.strokes.length === 0 && sel.objects.length === 1) {
      const o = c.canvas.objectById(sel.objects[0]);
      const type = o === undefined ? '' : jStr(parseJson(o.json), 'type', '');
      if (o !== undefined && type === 'graph') {
        this.openGraph(o.id, o.json);
        return;
      }
      if (o !== undefined && type === 'math') {
        this.openFormula();
        this.mathEditId = o.id;
        this.mathInitial = jStr(parseJson(o.json), 'latex', '');
        // The strokes it was read from, while they are still on the page (Formula T1, as on iPad).
        this.mathInk = this.inkOf(jStrs(parseJson(o.json), 'fromStrokes'));
        return;
      }
    }
    if (sel.strokes.length === 0) {
      return;
    }
    this.openFormula();
    this.mathStrokes = sel.strokes.slice();
    this.mathInk = this.inkOf(this.mathStrokes);
    const box = input.box;
    this.mathAt = box === undefined ? [] : [box.x, box.y + box.height + 8];
    const page = c.page;
    if (page === undefined) {
      this.mathNotRead = true;
      return;
    }
    this.mathReading = true;
    readFormula(page, this.mathStrokes).then((r: MathRecognition | undefined) => {
      this.mathReading = false;
      if (r === undefined || r.candidates.length === 0) {
        this.mathNotRead = true;
        return;
      }
      this.mathFromText = r.fromText;
      this.mathCandidates = r.candidates.map((m: MathCandidate) => m.latex);
      this.mathInitial = r.candidates[0].latex;
    }).catch(() => {
      this.mathReading = false;
      this.mathNotRead = true;
    });
  }

  /**
   * "Back to handwriting" (Formula T6, as on iPad and Android): the formula goes, and the strokes it was read from,
   * which stayed on the page, are selected. One undo brings the formula back.
   */
  private formulaBackToInk(): void {
    const c = this.controller;
    const input = this.handle.input;
    if (c === undefined || input === undefined || input.selection.objects.length !== 1) {
      return;
    }
    const o = c.canvas.objectById(input.selection.objects[0]);
    if (o === undefined) {
      return;
    }
    const strokes = c.strokesById(jStrs(parseJson(o.json), 'fromStrokes')).map((s: StrokeView) => s.id);
    if (strokes.length === 0) {
      return;
    }
    input.deleteSelection();
    const sel = emptySelection();
    sel.strokes = strokes;
    input.setSelection(sel);
  }

  /** The outlines of these strokes on the open page, in page pt. */
  private inkOf(ids: string[]): number[][] {
    const c = this.controller;
    return c === undefined ? [] : c.strokesById(ids).map((s: StrokeView) => s.outline.slice());
  }

  private insertFormula(latex: string): void {
    const c = this.controller;
    this.closeSheet();
    if (c === undefined) {
      return;
    }
    if (this.mathEditId.length > 0) {
      const patch: Record<string, string> = { 'latex': latex };
      c.canvas.updateObject(this.mathEditId, JSON.stringify(patch));
      return;
    }
    const at = this.mathAt.length === 2 ? this.mathAt : this.placeFor(160, 40);
    c.canvas.addObject(newFormulaJson(latex, at[0], at[1], this.mathStrokes));
  }

  /** A graph with these functions in view, then the graph sheet on it. */
  private insertGraph(exprs: string[]): void {
    const c = this.controller;
    this.closeSheet();
    if (c === undefined) {
      return;
    }
    const at = this.placeFor(440, 360);
    const o = c.canvas.addObject(newGraphJson(exprs.filter((e: string) => e.trim().length > 0), at[0], at[1]));
    if (o !== undefined) {
      // The sheet closes first, so the next one opens fresh.
      setTimeout(() => this.openGraph(o.id, o.json, true), 0);
    }
  }

  private openGraph(id: string, json: string, isNew: boolean = false): void {
    this.graphId = id;
    this.graphIsNew = isNew;
    this.graphJson = json;
    this.openSheet('graph');
  }

  // Replay strokes (flow 2 `e2-replay`, `e2-phone-replay`)

  private startReplay(): void {
    const page = this.controller?.page;
    const strokes = page !== undefined ? page.strokes() : [];
    if (strokes.length === 0) {
      this.toast($r('app.string.replay_nothing'));
      return;
    }
    this.replayTimeline = new StrokeReplayTimeline(strokes);
    this.replaySpeed = 1;
    this.replayTime = 0;
    this.replayOn = true;
    this.applyReplay();
    this.setReplayPlaying(true);
  }

  private stopReplay(): void {
    this.setReplayPlaying(false);
    this.replayOn = false;
    this.replayHidden = [];
    this.replayDot = [];
    this.replayTimeline = undefined;
  }

  private setReplayPlaying(on: boolean): void {
    if (this.replayTimer >= 0) {
      clearInterval(this.replayTimer);
      this.replayTimer = -1;
    }
    this.replayPlaying = on;
    if (!on) {
      return;
    }
    let last = Date.now();
    this.replayTimer = setInterval(() => {
      const now = Date.now();
      const total = this.replayTimeline !== undefined ? this.replayTimeline.total() : 0;
      this.replayTime = Math.min(total, this.replayTime + (now - last) / 1000 * this.replaySpeed);
      last = now;
      this.applyReplay();
      if (this.replayTime >= total) {
        this.setReplayPlaying(false);
      }
    }, 33);
  }

  private seekReplay(t: number): void {
    this.replayTime = t;
    this.applyReplay();
  }

  private applyReplay(): void {
    const timeline = this.replayTimeline;
    if (timeline === undefined) {
      return;
    }
    const hidden = timeline.hidden(this.replayTime);
    if (hidden.length !== this.replayHidden.length) {
      this.replayHidden = hidden;
    }
    this.replayDot = this.replayTime > 0 ? timeline.dot(this.replayTime) : [];
  }

  @Builder
  replayBar() {
    Row({ space: Spacing.s2 }) {
      this.replayButton(this.replayPlaying ? IconPaths.pause : IconPaths.play,
        this.replayPlaying ? $r('app.string.replay_pause') : $r('app.string.replay_play'), 'replayPlay', () => {
          const total = this.replayTimeline !== undefined ? this.replayTimeline.total() : 0;
          if (!this.replayPlaying && this.replayTime >= total) {
            this.replayTime = 0;
          }
          this.setReplayPlaying(!this.replayPlaying);
        })
      if (this.bp() !== Breakpoints.SM) {
        Text(replayClock(this.replayTime))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      InkSlider({
        value: this.replayTime,
        min: 0,
        max: Math.max(this.replayTimeline !== undefined ? this.replayTimeline.total() : 0, 0.01),
        step: 0.01,
        label: $r('app.string.replay_timeline'),
        controlId: 'replayTimeline',
        onValue: (v: number) => this.seekReplay(v)
      })
        .layoutWeight(1)
      if (this.bp() !== Breakpoints.SM) {
        Text(replayClock(this.replayTimeline !== undefined ? this.replayTimeline.total() : 0))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      Text(`${this.replaySpeed}×`)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
        .constraintSize({ minWidth: 48, minHeight: 48 })
        .accessibilityText($r('app.string.replay_speed'))
        .onClick(() => {
          this.replaySpeed = this.replaySpeed >= 8 ? 1 : this.replaySpeed * 2;
        })
        .id('replaySpeed')
      this.replayButton(IconPaths.close, $r('app.string.close'), 'replayClose', () => this.stopReplay())
    }
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .width('100%')
    .constraintSize({ maxWidth: 640 })
    // Phase 5 RTL (Ali 2026-11-27): a media timeline runs left to right in every language.
    .direction(Direction.Ltr)
    .borderRadius(30)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: the replay bar container
    .shadow(inkPanelShadow(InkTheme.isEink(this.colorMode), 12))
    .transition(TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: 300, curve: Curve.EaseOut }))
    .id('replayBar')
  }

  @Builder
  replayButton(icon: string, label: Resource, id: string, action: () => void) {
    Stack() {
      InkIcon({ path: icon, color: this.c().onSurface, iconSize: 20 })
    }
    .width(48)
    .height(48)
    .accessibilityText(label)
    .onClick(action)
    .id(id)
  }

  // Tools

  @Builder
  tray(vertical: boolean) {
    if (this.bp() === Breakpoints.SM && !vertical) {
      // A phone (and a folded foldable) never shows the many-pen tray (e2-phone-write): the phone bar.
      PhoneToolBar({
        tool: this.tool,
        penColors: this.penColors,
        canvasTools: this.canvasTools,
        fingerOn: this.fingerDraws,
        room: Math.max(0, this.viewW - 24),
        onPick: (t: string) => this.pickTool(t),
        onColor: (color: string) => this.setColor(color),
        onTools: () => this.togglePanel('tools'),
        onOpenPenBox: () => {
          this.penBoxOpen = !this.penBoxOpen;
          this.eraserOpen = false;
          this.toolPanel = '';
        },
        onFinger: () => this.toggleFingerDrawing(),
        onHidden: (tools: string[]) => {
          this.trayHidden = tools;
        }
      })
    } else {
      ToolTray({
        tool: this.tool,
        penColors: this.penColors,
        // A fold splits the page: each half holds the phone tray (docs/design-system/folds.md).
        compact: this.bp() === Breakpoints.SM || this.foldSplitsPage(),
        // HDS sizes: the page's width less the tray's margins; what doesn't fit goes into More.
        // Half-folded: the larger half, so the tray sits wholly beside the crease.
        room: Math.max(0, (this.foldSplitsPage() ? FoldState.parse(this.foldsJson).largerHalf(this.pageBox) : this.viewW) - 24),
        onHidden: (tools: string[]) => {
          this.trayHidden = tools;
        },
        canvasTools: this.canvasTools,
        artPen: this.artPen,
        rulerOn: this.rulerOn,
        vertical: vertical,
        onPick: (t: string) => this.pickTool(t),
        onColor: (color: string) => this.setColor(color),
        onRuler: () => this.toggleRuler(),
        onTools: () => this.togglePanel('tools'),
        onOpenPenBox: () => {
          this.penBoxOpen = !this.penBoxOpen;
          this.eraserOpen = false;
          this.toolPanel = '';
        }
      })
    }
  }

  /** The title bar's narrow form: a phone, or a crease across the bar (half-folded). */
  private compactBar(): boolean {
    return this.bp() === Breakpoints.SM || FoldState.parse(this.foldsJson).splits(this.titleBox);
  }

  /**
   * Half-folded with a crease across the title bar: the width the title may take so it ends before
   * the crease (Back and Pages come first); 0 without a crease, and the title takes what is left.
   */
  private titleRoom(): number {
    const state = FoldState.parse(this.foldsJson);
    if (!state.splits(this.titleBox)) {
      return 0;
    }
    const before = 2 * Size.hitTarget + 2 * Spacing.s1 + Spacing.s2 + Spacing.s2 + Spacing.s2;
    for (const f of state.folds) {
      if (f.left > this.titleBox.left && f.right < this.titleBox.right) {
        return Math.max(48, f.left - this.titleBox.left - before);
      }
    }
    return 0;
  }

  /** Whether a fold splits the page area: the tray then takes its phone form. */
  private foldSplitsPage(): boolean {
    return FoldState.parse(this.foldsJson).splits(this.pageBox);
  }

  /** A centered tray's width, top and height; its sides come from the page's center, so moving it changes nothing. */
  private measureCenteredTray(area: Area): void {
    this.centeredTrayW = area.width as number;
    this.centeredTrayTop = area.globalPosition.y as number;
    this.centeredTrayH = area.height as number;
  }

  /** How far the centered tray moves to sit wholly in one half of a split window; 0 on a flat screen. */
  private trayFoldShift(): number {
    const center = (this.pageBox.left + this.pageBox.right) / 2;
    const box: FoldRect = {
      left: center - this.centeredTrayW / 2, top: this.centeredTrayTop,
      right: center + this.centeredTrayW / 2, bottom: this.centeredTrayTop + this.centeredTrayH
    };
    return this.centeredTrayW > 0 ? FoldState.parse(this.foldsJson).shift(box) : 0;
  }

  /** Where this device keeps the toolbar (M9); phones keep the floating tray. */
  private trayPosition(): string {
    return Breakpoints.toolbarPosition(this.bp(), DisplaySettings.parseToolbar(this.toolbarJson).position);
  }

  private pickTool(t: string): void {
    if (t === this.tool && isPenTool(t)) {
      this.penBoxOpen = !this.penBoxOpen;
      this.eraserOpen = false;
      this.toolPanel = '';
      return;
    }
    if (t === this.tool && t === 'eraser') {
      this.eraserOpen = !this.eraserOpen;
      this.penBoxOpen = false;
      this.toolPanel = '';
      this.countMatches();
      return;
    }
    if (t === this.tool && (t === 'shape' || t === 'tape' || t === 'laser')) {
      this.togglePanel(t === 'shape' ? 'shapes' : t);
      return;
    }
    this.tool = t;
    if (isArtPen(t)) {
      this.artPen = t;
    }
    this.penBoxOpen = false;
    this.eraserOpen = false;
    this.toolPanel = '';
    if (t === 'lasso') {
      this.offerTip('lassoDrag');
    }
  }

  private togglePanel(panel: string): void {
    this.toolPanel = this.toolPanel === panel ? '' : panel;
    this.penBoxOpen = false;
    this.eraserOpen = false;
  }

  private toggleRuler(): void {
    this.setRuler(this.rulerOn ? '' : 'ruler');
  }

  private setRuler(kind: string): void {
    this.settings.ruler = kind.length === 0 ? undefined : defaultRuler(kind, this.handle.visible());
    this.rulerOn = kind.length > 0;
    this.canvasChanged();
  }

  private toggleEraseKind(kind: string): void {
    const f = this.eraseFilter;
    const layer = this.controller?.canvas.activeLayer ?? '';
    const hasLayer = f.layer !== undefined && f.layer !== null && f.layer.length > 0;
    const next: EraseFilter = {
      ink: kind === 'ink' ? !f.ink : f.ink,
      highlights: kind === 'highlights' ? !f.highlights : f.highlights,
      shapes: kind === 'shapes' ? !f.shapes : f.shapes,
      tape: kind === 'tape' ? !f.tape : f.tape,
      color: f.color,
      layer: kind === 'layer' ? (hasLayer ? undefined : layer) : f.layer
    };
    this.eraseFilter = next;
    this.settings.eraseFilter = next;
    this.countMatches();
  }

  private countMatches(): void {
    this.matchCount = this.controller?.canvas.countMatching(this.eraseFilter) ?? 0;
  }

  private eraseAll(): void {
    this.controller?.canvas.eraseAll(this.eraseFilter);
    this.countMatches();
  }

  private setAllTape(open: boolean): void {
    this.handle.input?.tape.setAll(open);
    this.handle.redraw();
  }

  /** Colors go to the active pen, or to the ballpoint when another tool is active. */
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

  /** Keeps the saved pens (flow 2: delete, hold to reorder, rename); the chosen one stays chosen while it exists. */
  private storePresets(list: PenPreset[]): void {
    try {
      this.library?.setPenPresets(list);
      this.presets = list;
      if (list.find((p: PenPreset) => p.id === this.activePreset) === undefined) {
        this.activePreset = '';
      }
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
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

  // Inserts

  /** Flow 10, Capture A3: scan paper into this notebook, after the open page unless the save sheet says otherwise. */
  private startScan(): void {
    const c = this.controller;
    const book = c?.notebook;
    if (c === undefined || book === undefined) {
      return;
    }
    c.saveNow();
    this.paperSheet = false;
    this.scanTarget = new ScanNotebookTarget(book, this.notebookPath, c.title, c.pages.length, c.pageIndex,
      (firstPageId: string) => {
        c.refreshPages();
        c.openPageById(firstPageId);
      });
    this.scanOpen = true;
  }

  /** The pages went in (the first of them opens), or the scan became a PDF or a note attachment, which opens. */
  private scanSaved(saved: SavedScan, folder: string): void {
    const target = this.scanTarget;
    this.scanOpen = false;
    this.scanTarget = undefined;
    const context = getContext(this);
    if (saved.kind === 'pages') {
      target?.onInserted(saved.firstPageId);
    } else {
      const open = saved.kind === 'note' ? saved.note : saved.item;
      if (open !== undefined && this.onOpenPath !== undefined) {
        this.onOpenPath(open.path, '');
      }
    }
    const message = savedMessage(context, saved, folder);
    if (message.length > 0) {
      this.toast(message);
    }
    saved.recognized?.then((pages: number) => {
      if (pages > 0 && saved.kind !== 'pdf') {
        this.toast(getContext(this).resourceManager.getPluralStringValueSync($r('app.plural.sc_ocr_done').id, pages));
      }
    }).catch(() => {
      hilog.warn(0x0000, 'Inkstead', 'scan recognition failed');
    });
  }

  /** at: where it goes (page pt, its top left), from the long press menu; else the visible area. */
  private insertImage(at: number[] = []): void {
    pickPhoto(this.settings.optimizeImages).then((picked: PickedImage | undefined) => {
      const c = this.controller;
      if (picked === undefined || c === undefined) {
        return;
      }
      const src = c.canvas.addAsset(picked.bytes, picked.ext);
      if (src.length === 0) {
        this.toast($r('app.string.toast_failed'));
        return;
      }
      const size = imageSize(picked.width, picked.height, this.currentPageSize()[0]);
      const place = at.length === 2 ? at : this.placeFor(size[0], size[1]);
      c.canvas.addObject(newImage(src, place[0], place[1], size[0], size[1], ''));
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'insert image: %{public}s', e.message);
      this.toast($r('app.string.toast_failed'));
    });
  }

  private placeSticker(pack: StickerPack, sticker: Sticker): void {
    this.closeSheet();
    const book = this.controller?.canvas.book;
    if (book === undefined) {
      return;
    }
    try {
      const src = book.placeSticker(pack.id, sticker.id);
      const at = this.placeFor(STICKER_SIZE_PT, STICKER_SIZE_PT);
      this.controller?.canvas.addObject(newSticker(src, pack.id, sticker.id, at[0], at[1], STICKER_SIZE_PT));
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
  }

  private insertTable(rows: number, cols: number): void {
    this.closeSheet();
    const at = this.placeFor(cols * TABLE_COL_W, rows * TABLE_ROW_H);
    const rtl = AppSettings.isRtl();
    const o = this.controller?.canvas.addObject(newTable(rows, cols, at[0], at[1], rtl));
    if (o !== undefined) {
      this.pickTool('text');
    }
  }

  /** Insert › Video (PAG-27): a video copied into the notebook with its first image, its frame in the view. */
  private insertVideo(): void {
    pickVideo(() => this.toast($r('app.string.m12_video_too_big'))).then((picked: PickedVideo | undefined) => {
      const c = this.controller;
      if (picked === undefined || c === undefined) {
        return;
      }
      const src = c.canvas.addAsset(picked.bytes, picked.ext);
      if (src.length === 0) {
        this.toast($r('app.string.toast_failed'));
        return;
      }
      const poster = picked.poster !== undefined ? c.canvas.addAsset(picked.poster, 'jpg') : '';
      const size = PageVideo.frameSize(picked.width, picked.height);
      const at = this.placeFor(size[0], size[1]);
      c.canvas.addObject(PageVideo.newJson(at[0], at[1], size, src, poster, Math.round(picked.seconds * 10) / 10,
        picked.title));
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'insert video: %{public}s', e.message);
      this.toast($r('app.string.toast_failed'));
    });
  }

  /** The color of the next sticky note: the last one used (PAG-26). */
  private stickyColor: string = '';

  /** Insert › Sticky note: a 60 mm note in the middle of the view (PAG-26). */
  private insertStickyNote(): void {
    const at = this.placeFor(STICKY_SIDE, STICKY_SIDE);
    this.controller?.canvas.addObject(StickyNote.newJson(at[0], at[1], this.stickyColor, false));
  }

  private insertCheckbox(): void {
    const at = this.placeFor(CHECKBOX_SIZE_PT, CHECKBOX_SIZE_PT);
    this.controller?.canvas.addObject(newCheckbox(at[0], at[1], CHECKBOX_SIZE_PT));
  }

  private insertFrame(): void {
    const v = this.handle.visible();
    const r: Rect = { x: v.x + v.width * 0.15, y: v.y + v.height * 0.15, width: v.width * 0.7,
      height: v.height * 0.7 };
    this.controller?.canvas.addObject(newFrame(r, this.text($r('app.string.canvas_frame_name'), 'Frame')));
  }

  /** "Put on page" from the planner calendar: the event as a text line in the visible area. */
  private putOnPage(text: string): void {
    this.closeSheet();
    const at = this.placeFor(220, 24);
    this.controller?.canvas.addObject(newTextWith(at[0], at[1], 220, text));
  }

  private placeFor(w: number, h: number): number[] {
    const size = this.currentPageSize();
    return placeAt(this.handle.visible(), size[0], size[1], w, h, this.isBoard);
  }

  private currentPageSize(): number[] {
    const page = this.pages[this.pageIndex];
    return page === undefined ? [595.28, 841.89] : [page.width, page.height];
  }

  private addWhiteboardPage(): void {
    const c = this.controller;
    const book = this.canvasBook();
    if (c === undefined || book === undefined) {
      return;
    }
    try {
      const page = book.addWhiteboardPage(this.pageIndex + 1);
      c.refreshPages();
      c.openPageById(page.id);
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
  }

  // Links (PAG-12)

  private addLink(target: string): void {
    const sheet = this.sheet;
    this.closeSheet();
    const c = this.controller;
    const input = this.handle.input;
    if (c === undefined) {
      return;
    }
    if (sheet === 'selectionLink' && input !== undefined && input.box !== undefined) {
      c.canvas.addObject(newLinkArea(input.box, target));
      return;
    }
    const at = this.placeFor(240, 64);
    c.canvas.addObject(newLinkCard(target, target.replace(/^\[\[/, '').replace(/\]\]$/, ''), at[0], at[1]));
  }

  private followLink(target: string): void {
    const t = target.trim();
    const lib = this.canvasLib();
    if (/^[a-z][a-z0-9+.-]*:\/\//i.test(t) || lib === undefined) {
      if (/^https?:\/\//i.test(t)) {
        openWebUrl(getContext(this) as common.UIAbilityContext, t);
      }
      return;
    }
    try {
      const link = lib.resolveInkLink(t, this.notebookPath);
      switch (link.kind) {
        case 'web':
          openWebUrl(getContext(this) as common.UIAbilityContext, link.url ?? t);
          break;
        case 'page':
          this.openPath(link.path, link.pageId ?? '');
          break;
        case 'note':
        case 'document':
          this.openPath(link.path, '');
          break;
        default:
          this.toast($r('app.string.canvas_link_missing'));
      }
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
  }

  /** A page of this notebook opens here with "Back to page N"; anything else goes to the host. */
  private openPath(path: string, pageId: string): void {
    const c = this.controller;
    if (c !== undefined && (path === this.notebookPath || path.length === 0) && pageId.length > 0) {
      const from = this.pageIndex;
      if (c.openPageById(pageId)) {
        this.backIndex = from;
      }
      return;
    }
    const open = this.onOpenPath;
    if (open !== undefined) {
      c?.saveNow();
      open(path, pageId);
    } else {
      this.toast($r('app.string.canvas_link_elsewhere', path));
    }
  }

  // Selection actions from the lasso menu

  private selectionAction(action: string): void {
    const c = this.controller;
    const input = this.handle.input;
    if (c === undefined || input === undefined) {
      return;
    }
    switch (action) {
      case 'ask':
        this.openAsk();
        break;
      case 'lookUp':
        this.handwritingTool('lookUp');
        break;
      case 'translate':
        this.handwritingTool('translate');
        break;
      case 'searchWeb':
        this.handwritingTool('searchWeb');
        break;
      case 'sticker':
        this.startPrompt('sticker', '');
        break;
      case 'link':
        this.openSheet('selectionLink');
        break;
      case 'svg':
        this.copied(copyText(c.canvas.fragmentSvg(c.canvas.copy(input.selection))));
        break;
      case 'mermaid':
        this.copied(copyText(c.canvas.mermaid(input.selection)));
        break;
      case 'math':
        this.mathForSelection();
        break;
      case 'backToInk':
        this.formulaBackToInk();
        break;
      case 'flashcard':
        if (this.cards !== undefined && !this.cards.startFlashcard()) {
          this.toast($r('app.string.study_nothing_selected'));
        }
        break;
      case 'occlusion':
        if (this.cards !== undefined && this.cards.startOcclusion()) {
          this.occlusionShown = true;
        } else {
          this.toast($r('app.string.study_nothing_selected'));
        }
        break;
      default:
        break;
    }
  }

  private copied(ok: boolean): void {
    this.toast(ok ? $r('app.string.canvas_toast_copied') : $r('app.string.toast_failed'));
  }

  // Text boxes

  /** A text box, or a table at the cell tapped (#173: '0:0' was no cell, so typing went nowhere). */
  private openObject(o: CanvasObject, view: Rect, cell: string): void {
    this.editingId = o.id;
    this.editCell = o.kind !== 'table' ? '' : (cell.length > 0 ? cell : tableCellAt(o, o.x, o.y));
    this.editX = view.x;
    this.editY = view.y;
    this.editW = Math.max(160, view.width);
  }

  // Sheets and prompts

  private openSheet(sheet: string): void {
    if (sheet === 'linkedFrom') {
      const lib = this.canvasLib();
      try {
        this.backlinks = lib === undefined ? [] : lib.pageBacklinks(this.notebookPath, this.currentPageId());
      } catch (e) {
        this.backlinks = [];
      }
    }
    this.sheet = sheet;
    this.sheetOpen = true;
  }

  private closeSheet(): void {
    this.sheetOpen = false;
    this.sheet = '';
    this.dropNewGraph();
  }

  /** Cancel on a new graph: no empty graph stays on the page. Not on a swipe down, whose
   * onDisappear can come after the next sheet already opened. */
  private dropNewGraph(): void {
    if (!this.graphIsNew) {
      return;
    }
    this.graphIsNew = false;
    // The core's delete takes object ids as well as stroke ids.
    this.controller?.deleteStrokes([this.graphId]);
  }

  private startPrompt(mode: string, initial: string): void {
    this.promptInitial = initial;
    this.prompt = mode;
  }

  private promptHeading(): ResourceStr {
    switch (this.prompt) {
      case 'layer':
        return $r('app.string.canvas_rename_layer');
      case 'outlineAdd':
        return $r('app.string.outline_add');
      case 'sticker':
        return $r('app.string.canvas_save_sticker');
      case 'audioRename':
        return $r('app.string.audio_rename_title');
      default:
        return $r('app.string.rename');
    }
  }

  private finishPrompt(name: string): void {
    const mode = this.prompt;
    this.prompt = '';
    const c = this.controller;
    const title = name.trim();
    if (c === undefined || title.length === 0) {
      return;
    }
    if (mode === 'layer' && this.promptLayer !== undefined) {
      const l = this.promptLayer;
      const info: LayerInfo = {
        id: l.id, name: title, order: l.order, visible: l.visible, locked: l.locked, opacity: l.opacity,
        hiddenOnPage: l.hiddenOnPage, deletedAtMs: l.deletedAtMs
      };
      c.canvas.layerAction('rename layer', (b: CanvasNotebook) => b.updateLayer(info));
      this.canvasChanged();
    } else if (mode === 'outline' && this.promptOutline !== undefined) {
      const o = this.promptOutline;
      const item: OutlineItem = {
        id: o.id, title: title, pageId: o.pageId, y: o.y, parent: o.parent, order: o.order, pageDeleted: o.pageDeleted
      };
      c.canvas.outlineAction('rename outline', (b: CanvasNotebook) => b.updateOutline(item));
      this.canvasRev++;
    } else if (mode === 'outlineAdd') {
      const y = Math.max(0, this.handle.visible().y);
      const pageId = this.currentPageId();
      c.canvas.outlineAction('add outline', (b: CanvasNotebook) => {
        b.addOutline(title, pageId, y, '');
      });
      this.canvasRev++;
    } else if (mode === 'sticker') {
      this.saveSticker(title);
    } else if (mode === 'audioRename' && this.audioPromptRec.length > 0) {
      const rec = this.audioPromptRec;
      this.audioPromptRec = '';
      try {
        this.controller?.notebook?.renameRecording(rec, title);
        this.reloadRecordings();
      } catch (e) {
        this.toast($r('app.string.toast_failed'));
      }
    }
  }

  private saveSticker(name: string): void {
    const lib = this.canvasLib();
    const input = this.handle.input;
    if (lib === undefined || input === undefined) {
      return;
    }
    try {
      lib.stickerFromSelection(this.notebookId, this.currentPageId(), input.selection, name, MY_STICKERS);
      this.toast($r('app.string.canvas_toast_sticker_saved'));
    } catch (e) {
      this.toast($r('app.string.toast_failed'));
    }
  }

  /** The overview's Export: the chosen pages as a PDF, with the visible layers and the tape. */
  private exportPagesPdf(pageIds: string[]): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    const layers = c.canvas.layers.filter((l: LayerInfo) => l.visible && (l.deletedAtMs === undefined || l.deletedAtMs === null)).map((l: LayerInfo) => l.id);
    this.exportPdfOf(pageIds, layers, true);
  }

  private exportPdf(allPages: boolean, layerIds: string[], tape: boolean): void {
    this.closeSheet();
    this.exportPdfOf(allPages ? this.pages.map((p: PageSummary) => p.id) : [this.currentPageId()], layerIds, tape);
  }

  private exportPdfOf(pageIds: string[], layerIds: string[], tape: boolean): void {
    const book = this.canvasBook();
    if (book === undefined) {
      return;
    }
    this.controller?.saveNow();
    savePdf(getContext(this) as common.UIAbilityContext, this.title.length > 0 ? this.title : 'Notebook',
      (path: string) => book.exportPdf(path, pageIds, layerIds, tape)).then((saved: boolean) => {
      if (saved) {
        this.toast($r('app.string.canvas_toast_exported'));
      }
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'export pdf: %{public}s', e.message);
      this.toast($r('app.string.toast_failed'));
    });
  }

  // Read mode, lock and planners

  /** The bar's switch: always or never, so it stays as chosen even after a pen is seen. */
  private toggleFingerDrawing(): void {
    DeviceSettings.setFingerDrawing(DeviceSettings.fingerDraws() ? 'never' : 'always');
    this.fingerDraws = DeviceSettings.fingerDraws();
  }

  private toggleReadMode(): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    c.canvas.readMode = !c.canvas.readMode;
    this.readMode = c.canvas.readMode;
    this.closePanels();
    this.toast(this.readMode ? $r('app.string.canvas_toast_read_on') : $r('app.string.canvas_toast_read_off'));
    this.canvasChanged();
  }

  private togglePageLock(): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    c.canvas.setPageLocked(!c.canvas.pageLocked);
    c.refreshPages();
    this.canvasChanged();
  }

  private opensInRead(): boolean {
    const book = this.canvasBook();
    try {
      return book !== undefined && book.openInRead();
    } catch (e) {
      return false;
    }
  }

  /** "Today" on a planner (PAG-22): the day page, else the month. */
  private plannerToday(): void {
    const book = this.canvasBook();
    const c = this.controller;
    if (book === undefined || c === undefined) {
      return;
    }
    const today = new Date();
    const keys = [dayKey(today), dayKey(today).substring(0, 7), `${today.getFullYear()}`];
    try {
      for (const k of keys) {
        const id = book.plannerPage(k);
        if (id !== undefined && id !== null && id.length > 0) {
          c.openPageById(id);
          return;
        }
      }
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'planner today: %{public}s', (e as Error).message);
    }
    this.toast($r('app.string.planner_no_today'));
  }

  // Pages

  /** The overview covers the screen; on a phone the Pages sheet goes first. */
  private openOverview(): void {
    this.overviewSheet = false;
    this.overviewShown = true;
  }

  /**
   * HDS sizes: below lg (a 600–840 vp window, a split screen) one side panel at a time, so the
   * page keeps its room; lg holds them side by side.
   */
  private onePanel(keep: string): void {
    if (this.bp() === Breakpoints.LG) {
      return;
    }
    if (keep !== 'pages') {
      this.panelOpen = false;
    }
    if (keep !== 'transcript') {
      this.transcriptOpen = false;
    }
    if (keep !== 'audio' && this.audioPanelOpen) {
      this.audioPanelOpen = false;
    }
    if (keep !== 'listen' && this.listenOpen) {
      this.listenOpen = false;
    }
    if (keep !== 'cardsNote' && this.cardsNoteOpen) {
      this.cardsNoteOpen = false;
    }
    if (keep !== 'askRec') {
      this.askRecOpen = false;
    }
  }

  /**
   * Make cards from this note, or from one of its views (`source`, the view's file): the decks as Study lists them,
   * the one named like the notebook's folder first.
   */
  private openCardsFromNote(source: string = ''): void {
    this.controller?.saveNow();
    this.cardsNoteSource = source.length > 0 ? source : this.notebookPath;
    const names = new Map<string, string>();
    this.cardsNoteDecks = deckFilesOf(getContext(this), names);
    this.cardsNoteNames = names;
    this.cardsNoteDeck = deckForFolder(folderOfPath(this.notebookPath), this.cardsNoteDecks, names);
    this.cardsNoteOpen = true;
    this.onePanel('cardsNote');
  }

  /** LRN-16: the drafts of this notebook's cards; Study now goes to Study (Apple #873, provisional). */
  @Builder
  cardsNoteBody() {
    if (this.cardsNoteOpen) {
      Column() {
        // A new source (the notebook, or one of its views) makes a new sheet: it reads its note when it appears.
        ForEach([this.cardsNoteSource], (source: string) => {
          CardsFromNoteSheet({
            phone: this.bp() === Breakpoints.SM,
            decks: this.cardsNoteDecks,
            deckNames: this.cardsNoteNames,
            firstDeck: this.cardsNoteDeck,
            fixedNote: source,
            onStudy: (deckFile: string, deckName: string) => {
              this.cardsNoteOpen = false;
              this.onOpenStudy();
            },
            onClose: () => {
              this.cardsNoteOpen = false;
            }
          })
        }, (source: string) => source)
      }
      .id('cardsFromThisNote')
    }
  }

  private togglePages(): void {
    if (this.usesPanel()) {
      this.panelOpen = !this.panelOpen;
      if (this.panelOpen) {
        this.onePanel('pages');
      }
    } else {
      this.overviewSheet = true;
    }
  }

  private openAddPage(): void {
    const page = this.pages[this.pageIndex];
    // New pages get the notebook's paper, or the page before (PAG-04).
    this.paperStart = this.controller !== undefined ? this.controller.newPagePaper(this.pageIndex + 1) :
      plainPaper(page === undefined ? 'lined' : page.template);
    this.paperTemplate = this.paperStart.template;
    this.paperAdding = true;
    this.paperDefaultsMode = false;
    this.overviewSheet = false;
    this.paperSheet = true;
  }

  private openChangePaper(pageId: string): void {
    const page = this.pages.find((p: PageSummary) => p.id === pageId);
    this.paperPageId = pageId;
    this.paperStart = this.controller !== undefined ? this.controller.paperOf(pageId) :
      plainPaper(page === undefined ? 'lined' : page.template);
    this.paperTemplate = this.paperStart.template;
    this.paperAdding = false;
    this.paperDefaultsMode = false;
    this.overviewSheet = false;
    this.paperSheet = true;
  }

  /** Notebook settings → This notebook's paper: the sheet sets the paper for new pages. */
  private openPaperDefaults(): void {
    const c = this.controller;
    this.paperStart = c === undefined ? plainPaper() : (c.pageDefaults() ?? c.newPagePaper(this.pageIndex + 1));
    this.paperTemplate = this.paperStart.template;
    this.paperAdding = false;
    this.paperDefaultsMode = true;
    this.notebookSettingsSheet = false;
    this.paperSheet = true;
  }

  private confirmPaperWith(paper: PagePaper, atEnd: boolean, useForNew: boolean): void {
    this.paperSheet = false;
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    if (this.paperDefaultsMode) {
      c.setPageDefaults(paper);
    } else if (this.paperAdding) {
      c.addPageWith(atEnd ? this.pages.length : this.pageIndex + 1, paper, useForNew);
      this.toast($r('app.string.toast_page_added', c.pageIndex + 1));
    } else if (this.paperPageId.length > 0) {
      c.setPaper(this.paperPageId, paper.template, paper.color);
      for (const id of this.paperMorePageIds) {
        c.setPaper(id, paper.template, paper.color);
      }
    }
    this.paperMorePageIds = [];
  }

  private openNotebookSettings(): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    this.settingsDefaults = c.pageDefaults();
    this.settingsDirection = c.direction;
    this.settingsLiveMath = this.readLiveMathMode() === 'notebook';
    this.notebookSettingsSheet = true;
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

  onFollow(): void {
    const t = CollabCenter.followTarget();
    if (t === null || t.item !== this.notebookPath || t.page === null || t.page === this.currentPageId()) {
      return;
    }
    if (this.pages.some((p: PageSummary) => p.id === t.page)) {
      this.controller?.openPageById(t.page);
    }
  }

  /**
   * Delete page asks nothing: the page goes to Deleted pages for 30 days. HDS toasts carry no
   * button, so the toast says where it went and the page comes back from there (#274).
   */
  /**
   * What the page menu's rows do from the strip or the page overview (note-menu T2). From the overview, a row that
   * opens a sheet of the editor (Change paper, Linked from) closes the overview first, so the sheet shows.
   */
  private pageMenuActions(fromOverview: boolean): PageMenuActions {
    const a = new PageMenuActions();
    a.duplicate = (id: string) => this.controller?.duplicatePage(id);
    a.changePaper = (id: string) => {
      if (fromOverview) {
        this.overviewShown = false;
      }
      this.openChangePaper(id);
    };
    a.move = (from: number, to: number) => this.controller?.movePage(from, to);
    a.bookmark = (id: string, on: boolean) => this.controller?.setBookmark(id, on);
    a.setting = (i: number, what: string) => {
      if (fromOverview && what === 'linkedFrom') {
        this.overviewShown = false;
      }
      this.pageSetting(i, what);
    };
    a.remove = (id: string) => this.deletePage(id);
    return a;
  }

  private deletePage(pageId: string): void {
    const before = this.controller?.deletedPages.length ?? 0;
    this.controller?.deletePage(pageId);
    if ((this.controller?.deletedPages.length ?? 0) > before) {
      this.toast($r('app.string.page_moved_to_deleted'));
    }
  }

  private currentPageId(): string {
    const page = this.pages[this.pageIndex];
    return page === undefined ? '' : page.id;
  }

  private barToggle(id: string): boolean {
    return ['togglePages', 'readMode', 'fingerDrawing', 'audioRecord', 'audioPanel', 'transcriptButton', 'bookmark']
      .indexOf(id) >= 0;
  }

  private barActive(id: string): boolean {
    if (id === 'togglePages') {
      return this.panelOpen && this.usesPanel();
    }
    if (id === 'readMode') {
      return this.readMode;
    }
    if (id === 'fingerDrawing') {
      return this.fingerDraws;
    }
    if (id === 'audioRecord') {
      return this.recording;
    }
    if (id === 'audioPanel') {
      return this.audioPanelOpen;
    }
    if (id === 'transcriptButton') {
      return this.transcriptOpen;
    }
    return id === 'bookmark' && this.isBookmarked();
  }

  private barEnabled(id: string): boolean {
    if (id === 'undo') {
      return this.canUndo && !this.readMode;
    }
    if (id === 'redo') {
      return this.canRedo && !this.readMode;
    }
    return true;
  }

  private closePanels(): void {
    this.penBoxOpen = false;
    this.eraserOpen = false;
    this.toolPanel = '';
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

  /** Settings, layers or the lock changed: redraw the page and refresh the panels. */
  private canvasChanged(): void {
    this.canvasRev++;
    this.handle.redraw();
  }

  /** The zoom window (PEN-26) on or off: it starts at the top margin of the writing side. */
  private setZoomWindow(on: boolean): void {
    this.settings.zoomWindow = on;
    if (!on) {
      this.zoomFrame = [];
      this.zoomFrames.clear();
      this.zoomPageId = '';
      this.canvasChanged();
      return;
    }
    const size = this.currentPageSize();
    const areaW = Math.max(320, this.viewW - 2 * Spacing.s3);
    const viewScale = areaW / Math.max(1, size[0]);
    const rtl = this.controller?.direction === 'rtl';
    const z = ZoomWindow.start(size[0], size[1], areaW, ZOOM_AREA_HEIGHT, viewScale, this.settings.magnify, rtl);
    this.setZoomFrame([z.frame.x, z.frame.y, z.frame.width, z.frame.height]);
  }

  /** The frame on the current page, kept for that page. */
  private setZoomFrame(frame: number[]): void {
    this.zoomPageId = this.zoomPage();
    this.zoomFrames.set(this.zoomPageId, frame);
    this.zoomFrame = frame;
    this.canvasChanged();
  }

  private zoomPage(): string {
    const page = this.pages[this.pageIndex];
    return page !== undefined ? page.id : '';
  }

  /** Another page: its own frame, or a new one at its top margin. */
  onZoomPage(): void {
    if (this.zoomFrame.length !== 4 || this.zoomPage() === this.zoomPageId) {
      return;
    }
    const kept = this.zoomFrames.get(this.zoomPage());
    if (kept !== undefined) {
      this.setZoomFrame(kept);
    } else {
      this.setZoomWindow(true);
    }
  }

  /** The zoom window docked above the tray: its writing area writes into the frame on the page. */
  @Builder
  zoomPane() {
    ZoomWindowPane({
      controller: this.controller,
      fx: this.zoomFrame[0],
      fy: this.zoomFrame[1],
      fw: this.zoomFrame[2],
      fh: this.zoomFrame[3],
      pageW: this.currentPageSize()[0],
      pageH: this.currentPageSize()[1],
      rtl: this.controller?.direction === 'rtl',
      autoAdvance: this.settings.autoAdvance,
      tool: this.tool,
      color: this.currentColor(),
      penWidth: this.currentWidth(),
      revision: this.canvasRev,
      onZoom: (z: ZoomWindow) => {
        this.setZoomFrame([z.frame.x, z.frame.y, z.frame.width, z.frame.height]);
      },
      // PEN-26: on the last line the app offers a new page.
      onLastLine: () => this.toast($r('app.string.zoom_last_line')),
      onStroke: () => this.canvasChanged(),
      onClose: () => this.setZoomWindow(false)
    })
  }

  /** Flow 11 (UI-06): the panel sits on the side away from the writing hand. */
  private panelAtEnd(): boolean {
    let rtl = false;
    try {
      rtl = i18n.isRTL(i18n.System.getAppPreferredLanguage());
    } catch (e) {
      rtl = false;
    }
    return panelAtEnd(this.hand, rtl);
  }

  private popover(): PopoverSide {
    return popoverSide(this.hand);
  }

  @Builder
  sidePanel() {
    if (this.usesPanel() && this.panelOpen && !this.focus) {
      if (this.panelAtEnd()) {
        Divider().vertical(true).color(InkSidePanelLook.of(this.c()).edge)
      }
      Column() {
        this.sidebar(1)
      }
      .width(PANEL_WIDTH)
      .height('100%')
      .backgroundColor(InkSidePanelLook.of(this.c()).pane)
      .transition(InkMotion.slide(this.panelAtEnd() ? TransitionEdge.END : TransitionEdge.START, Motion.panel))
      if (!this.panelAtEnd()) {
        Divider().vertical(true).color(InkSidePanelLook.of(this.c()).edge)
      }
    } else if (this.usesPanel() && !this.focus && !this.readMode) {
      if (this.panelAtEnd()) {
        Divider().vertical(true).color(InkSidePanelLook.of(this.c()).edge)
      }
      // The page strip stands in for the closed panel (flow 2, Writing A3).
      PageStrip({
        controller: this.controller,
        pages: this.pages,
        currentIndex: this.pageIndex,
        onOpen: (i: number) => this.controller?.openPageAt(i),
        onAdd: () => this.openAddPage(),
        hitCounts: this.findOpen ? this.findCounts : [],
        canvasTools: this.canvasTools,
        hasLiveMath: this.canvasTools && hasNativeInkTools(),
        liveMathMode: this.liveMathMode,
        pageLocked: this.pageLocked,
        readMode: this.readMode,
        menuActions: this.pageMenuActions(false)
      })
        .transition(InkMotion.fade(Motion.panel))
      if (!this.panelAtEnd()) {
        Divider().vertical(true).color(InkSidePanelLook.of(this.c()).edge)
      }
    }
  }

  private offerTip(id: TipId): void {
    if (DeviceSettings.tips.offer(id)) {
      this.tip = id;
    }
  }

  private dismissTip(): void {
    DeviceSettings.tips.dismiss();
    this.tip = '';
  }

  /** "Write anywhere on the page." while the first new notebook has no stroke yet. */
  private updateFirstHint(pages: number, strokes: number): void {
    this.strokesNow = strokes;
    if (this.firstHintShown && strokes > 0) {
      DeviceSettings.finishFirstNotebookHint();
      this.firstHint = false;
      return;
    }
    const show = DeviceSettings.firstNotebookHint() && DeviceSettings.tips.on() && pages === 1 && strokes === 0;
    if (show) {
      this.firstHintShown = true;
    }
    this.firstHint = show;
  }

  @Builder
  firstNotebookHint() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: IconPaths.pencil, iconSize: 16, color: this.c().onSurfaceMuted })
      Text($r('app.string.first_notebook_hint'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
    }
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .borderRadius(20)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a hint, not tappable
    .backgroundColor(this.c().surfaceRaised)
    .shadow(inkPanelShadow(InkTheme.isEink(this.colorMode), 6))
    .position({ x: '50%', y: 48 })
    .markAnchor({ x: '50%', y: 0 })
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('yes')
    .id('firstNotebookHint')
  }

  /** Flow 2's first-use hint above the tray: a Toast (group 3) in the inverse surface; a tap hides it. */
  @Builder
  writeHintPill() {
    Column() {
      InkToastView({ text: $r('app.string.tip_write_hint'), announce: false })
    }
    .accessibilityLevel('yes')
    .accessibilityText($r('app.string.tip_write_hint'))
    .id('writeHint')
    .onClick(() => this.dismissTip())
  }

  /** A contextual tip (flow 11): the Tip element (group 3) with Got it and Turn off tips, over the tray. */
  @Builder
  tipBubble() {
    InkTip({
      title: this.tip === 'liveMathOff' ? $r('app.string.live_math_tip_title') :
        this.tip === 'lassoDrag' ? $r('app.string.tip_lasso_title') : $r('app.string.tip_undo_title'),
      text: this.tip === 'liveMathOff' ? $r('app.string.live_math_tip_line') :
        this.tip === 'lassoDrag' ? $r('app.string.tip_lasso_line') : $r('app.string.tip_undo_line'),
      // The live math Off tip's main action turns it on for this page (owner, 27 Nov 2026).
      gotIt: this.tip === 'liveMathOff' ? $r('app.string.live_math_tip_turn_on') : $r('app.string.tip_got_it'),
      turnOff: $r('app.string.tip_turn_off'),
      closeLabel: $r('app.string.tip_dismiss'),
      controlId: 'tip-' + this.tip,
      onGotIt: () => {
        if (this.tip === 'liveMathOff') {
          this.setLiveMathMode('page');
        }
        this.dismissTip();
      },
      onClose: () => this.dismissTip(),
      onTurnOff: () => {
        DeviceSettings.tips.setOn(false);
        this.tip = '';
        this.toast($r('app.string.toast_tips_off_bubble'));
      }
    })
  }

  private syncState(): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    this.selectionShown = this.handle.input?.hasSelection() ?? false;
    // Only lists the controller replaced: a stroke changes none, and a new list builds the Pages panel again.
    if (this.pagesMirror.changed(c.pages)) {
      this.pages = c.pages.slice();
    }
    if (this.deletedMirror.changed(c.deletedPages)) {
      this.deletedPages = c.deletedPages.slice();
    }
    if (this.headingsMirror.changed(c.headings)) {
      this.headings = c.headings.slice();
    }
    const turned = this.pageIndex !== c.pageIndex;
    this.pageIndex = c.pageIndex;
    // Another page ends a replay of this one.
    if (turned && this.replayOn) {
      this.stopReplay();
    }
    if (turned && this.findOpen) {
      this.applyFindMarks();
    }
    // Flow 11: after the first eraser stroke a two-finger tap undoes; an undo ends that tip.
    if (this.tool === 'eraser' && c.canUndo && !this.canUndo && AppSettings.twoFingerTap() === 'undo') {
      this.offerTip('twoFingerUndo');
    }
    if (this.tip === 'twoFingerUndo' && c.canRedo) {
      this.dismissTip();
    }
    this.canUndo = c.canUndo;
    this.canRedo = c.canRedo;
    this.updateFirstHint(c.pages.length, c.strokes.length);
    EditorBuilds.set('pageStrokes', c.strokes.length);
    if (this.tip === 'writeHint' && c.strokes.length !== this.hintStrokes) {
      this.dismissTip();
    }
    this.readMode = c.canvas.readMode;
    this.pageFlow = c.canvas.pageFlow();
    this.pageLocked = c.canvas.pageLocked;
    this.isBoard = c.canvas.pageKind === 'whiteboard';
    const page = c.currentPage;
    const m4 = page as PageSummaryM4 | undefined;
    this.plannerDate = m4 !== undefined && typeof m4.plannerDate === 'string' ? m4.plannerDate : '';
    this.lassoForCard();
    if (page !== undefined && page.id !== this.reportedPage) {
      this.reportedPage = page.id;
      this.refreshCardMarks();
      SyncCenter.setPosition(this.notebookPath, page.id);
      // M8: other people in a shared library see who is on which page.
      CollabCenter.view(this.notebookPath, page.id);
      this.reportPageTurn();
      if (this.audioActive()) {
        this.refreshStamped();
      }
      if (this.backIndex === this.pageIndex) {
        this.backIndex = -1;
      }
    }
  }

  private canvasLib(): CanvasLibrary | undefined {
    return this.library;
  }

  private canvasBook(): CanvasNotebook | undefined {
    return this.controller?.canvas.book;
  }

  private usesPanel(): boolean {
    return this.bp() !== Breakpoints.SM;
  }

  /**
   * HDS sizes: a fold, unfold or rotation keeps what was open. The pages panel and its sheet, and
   * More's popover and sheet, are the same thing in two forms; the open one changes form.
   */
  private keepPanels(): void {
    if (!this.usesPanel() && this.panelOpen) {
      this.panelOpen = false;
      this.overviewSheet = true;
    } else if (this.usesPanel() && this.overviewSheet) {
      this.overviewSheet = false;
      this.panelOpen = true;
    }
    const phone = this.bp() === Breakpoints.SM;
    if (phone && this.moreOpen) {
      this.moreOpen = false;
      this.moreSheet = true;
    } else if (!phone && this.moreSheet) {
      this.moreSheet = false;
      this.moreOpen = true;
    }
  }

  private text(res: Resource, fallback: string): string {
    try {
      return getContext(this).resourceManager.getStringSync(res.id);
    } catch (e) {
      return fallback;
    }
  }

  /**
   * Rotate left and Rotate right (PAG-28). HDS toasts carry no button: the toast says what turned, and
   * turning the other way undoes it.
   */
  private rotatePages(ids: string[], quarters: number): void {
    const turned = this.controller?.rotatePages(ids, quarters) ?? [];
    if (turned.length === 0) {
      return;
    }
    const rm = getContext(this).resourceManager;
    const index = (this.controller?.pages ?? []).findIndex((p: PageSummary) => p.id === turned[0]);
    this.toast(turned.length === 1 ? rm.getStringSync($r('app.string.m12_page_turned').id, index + 1) :
      rm.getStringSync($r('app.string.m12_pages_turned').id, turned.length));
  }

  private toast(message: ResourceStr): void {
    try {
      // Waits while the pen writes (design/motion.md, rule 4).
      InkPen.toast(message);
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
