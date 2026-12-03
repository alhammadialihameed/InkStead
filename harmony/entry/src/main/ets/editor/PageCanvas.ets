// SPDX-License-Identifier: GPL-3.0-or-later

import { strokeStartsAt } from '../canvas/PageEdge';
import { pinchView } from '../canvas/Pinch';
import { plural } from '../study/StudyText';
import { LengthMetrics } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  FillStroke,
  FingerModifiers,
  InkPoint,
  ItemReplay,
  LiveMathLine,
  LiveMathPage,
  Peer,
  PenTool,
  Rect,
  ReplaySettings,
  PageFlowLayout,
  PageFlowSlot,
  PageSummary,
  StrokeStyle,
  StrokeView,
  TouchMeaning,
  TouchModel,
  TouchPointer,
  TouchRules,
  TouchTapAction,
  TouchZoomLimits
} from 'libinkstead_ohos.so';
import {
  CanvasObject,
  CanvasTool,
  emptySelection,
  LayerInfo,
  PageChangeM4,
  penStyle,
  RulerPose,
  selectionSize,
  StrokeViewM4,
  TemplateArt
} from '../canvas/CanvasApi';
import { rulerOutline, rulerTurned, snapRulerAngle } from '../canvas/CanvasBridge';
import { CanvasHandle } from '../canvas/CanvasHandle';
import {
  CanvasInput,
  canvasClipboard,
  CanvasToast,
  newTextBox,
  selectionOfChange,
  ShapeTarget
} from '../canvas/CanvasInput';
import { encodeImage, PickedImage } from '../canvas/EditorKits';
import { holdEntries, holdEntryIsDanger, holdKindOf } from '../canvas/HoldMenu';
import { imageSize, newImage, newTable, newTextWith } from '../canvas/Inserts';
import { checkboxOf, drawOrder, linkTargetOf, objectRect, tableOf, tapeStart } from '../canvas/CanvasObjects';
import {
  drawItems,
  drawTemplateArt,
  GrainImage,
  outlinePath,
  RenderEnv,
  watercolorDensity,
  WatercolorImage
} from '../canvas/CanvasRenderer';
import { watercolorTile, watercolorTileCellPt } from '../canvas/CanvasBridge';
import { WATERCOLOR_WET_OPACITY } from '../canvas/Watercolor';
import { circleTipDue } from '../canvas/CircleLasso';
import { handlesOf } from '../canvas/SelectionMath';
import { liveLayers } from '../canvas/LayerModel';
import { ToolSettings } from '../canvas/ToolSettings';
import { CanvasPrefs } from '../canvas/CanvasPrefs';
import {
  asksLongPressAgain,
  defaultTouchRules,
  LONG_PRESS_POLL_MS,
  newPageTouchModel,
  palmRadiusFor,
  secondFingerCancelsStroke
} from '../canvas/PageTouch';
import { newFlowLayout, pageSize } from '../canvas/PageFlow';
import { InkIcon } from '../components/InkIcon';
import { PageTurn, TurnPoint } from '../canvas/PageTurn';
import { StickyNote, stickyShownRect } from '../canvas/StickyNote';
import { Glide, GlideTracker, glidesAfter } from '../canvas/Glide';
import { PagePlayback, PageVideo, VideoPlayer, VideoScreenFrame, videoScreenFrame } from '../canvas/PageVideo';
import { CatalogFonts } from '../canvas/CatalogFonts';
import { IconPaths } from '../design/IconPaths';
import {
  easternDigits,
  fingerAngle,
  laserColor,
  moveRuler,
  rulerTicks,
  shownAngle,
  tapeBandColor,
  TapeStrip,
  tapeStrips,
  tickLabel
} from '../canvas/ToolsMath';
import { DeviceSettings } from '../common/DeviceSettings';
import { hasOpenSum } from '../common/TextUtil';
import { LiveStroke, strokeOutline, wetStroke } from '../core/CoreBridge';
import { WetDraw, WetLayer } from '../canvas/WetLayer';
import { DEFAULT_COLOR_MODE, inkColors, isDarkMode } from '../design/Theme';
import { FontWeights, Ink, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion, InkPen } from '../design/Motion';
import { hasNativeMath } from '../math/MathModel';
import { drawSearchMarks } from '../search/SearchModel';
import { inkDisplayColor, PagePaint, pagePaint } from './DarkPages';
import { isDarkPage, paintOnPaper } from './Paper';
import { DisplaySettings } from '../common/DisplaySettings';
import { EditorController } from './EditorController';
import { applyAffine, coreColor, INK_BLACK_CORE, predictTail, tiltToAngles } from './InkGeometry';
import { PANEL_COLORS } from './PenState';
import { drawTemplate } from './TemplateRenderer';
import { CollabCenter } from '../collab/CollabCenter';
import { argbCss, followView, onPeerColor, rgbaToArgb, viewportOf } from '../collab/CollabModel';
import { dropPoint, PaneDrag, readDrop, selectionDragData } from '../workspace/PaneDrop';
import { Announcer, pageLabel, pageObjectLabel, pageState } from '../common/Accessibility';
import { A11yRect, pageObjectText, reachable, readingOrder, spokenText } from '../common/A11yRules';
import { AppSettings } from '../common/AppSettings';
import { jStr, jStrs, parseJson } from '../canvas/CanvasObjects';
import { readPageForSearch, recognizeWholePage } from './PageRecognizer';
import { lassoTools, SelectionTool } from '../selection/SelectionText';
import {
  AnswerBox,
  answerAt,
  answerBoxes,
  answerKey,
  answerStrokes,
  behaviorIcon,
  behaviorLabel,
  defaultFingerModifiers,
  joinNames,
  modifierFor,
  noLiveMath,
  NOTHING,
  ringsPath
} from './InkTools';
import { MathPrefs } from '../math/MathModel';
import { inkMenu } from '../design/SheetStyle';
import { HandwritingQueue } from '../search/HandwritingQueue';
import { PenPressure } from '../common/PenPressure';
import {
  InkButton,
  InkButtonVariant,
  InkCardMarkLook,
  InkEditBarLook,
  InkLiveMathAnswerLook,
  InkSelection,
  InkZoomWindowLook
} from 'inkdesign';
import { ZOOM_HANDLE_VP, ZoomFrame, zoomFrameHit, ZoomWindow } from '../canvas/ZoomWindow';

interface ScreenPoint {
  x: number;
  y: number;
}

/**
 * A page of the flow near the view, shown as its saved picture (PAG-09, #203); vp on screen.
 * Observed: the picture of a page stays the same object while the flow scrolls or zooms and only
 * its place changes, which ForEach (keyed by page) would not pass on to a plain object (#180).
 */
@Observed
class FlowPicture {
  id: string = '';
  uri: string = '';
  x: number = 0;
  y: number = 0;
  w: number = 0;
  h: number = 0;
}

/** One picture of the flow, following its [FlowPicture] as the page moves. */
@Component
struct FlowPictureView {
  @ObjectLink pic: FlowPicture;
  // The page's paper colour; always given by PageCanvas.
  @Prop paper: string = '';

  build() {
    Image(this.pic.uri)
      .position({ x: this.pic.x, y: this.pic.y })
      .width(this.pic.w)
      .height(this.pic.h)
      .objectFit(ImageFit.Fill)
      .backgroundColor(this.paper)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}

/** The page number shows this long after the flow stops moving (PAG-09). */
const FLOW_LABEL_MS = 2000;

/** PEN-05: a two- or three-finger tap must land and lift within this time and move less. */
const TAP_MAX_MS = 250;
const TAP_MAX_MOVE_VP = 10;
/** A finger held still this long is a long press (the audio menu, AUD-02). */
const LONG_PRESS_MS = 500;
/** The smallest screen reader element a finger can reach (vp, the HDS touch target). */
const A11Y_TARGET_VP = 48;
/** A glide moves the page once a frame (about 60 Hz; each frame moves by the time that really passed). */
const GLIDE_FRAME_MS = 16;
/** The second tap of a double tap lands within this time of the first one lifting. */
const DOUBLE_TAP_MS = 300;
/** Space around the page at the fitted zoom. */
const PAGE_MARGIN_VP = 16;
/** The small card beside strokes that became a flashcard. */
const HANDLE_VP = 7;
/** A shape's own handles take a 48 vp region (HDS, PEN-33): 24 vp around their center. */
const SHAPE_HANDLE_REACH_VP = 24;
/** Narrower than this, the canvas is on a phone: the shorter circle to lasso tip (PEN-35). */
const PHONE_MAX_VP = 600;
const TAP_REACH_VP = 8;
const ROTATE_GAP_VP = 28;
/** How often the hold-to-snap and laser timers look. */
const TICK_MS = 40;
/** M8: other people's strokes in progress show at this opacity, their pen as a dot this big (vp). */
const PEER_STROKE_ALPHA = 0.45;
const PEER_DOT_VP = 6;
/** M9: the width of a text box made from dropped text, in pt. */
const DROP_TEXT_W = 240;
/** Live math (AUD-21): read the page this long after the pen lifts, flash this long, card width. */
const LIVE_MATH_DELAY_MS = 1000;
const LIVE_FLASH_MS = 1400;
const LIVE_CARD_W = 360;
const LIVE_CARD_ROOM = 220;

/** Copies text to the clipboard. */
function copyText(text: string): void {
  try {
    pasteboard.getSystemPasteboard().setDataSync(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text));
  } catch (e) {
    // Nothing copied.
  }
}
/** M9: each page canvas gets its own id, so a drop point can be measured in the right one. */
let nextDropId = 0;

/**
 * One page of the notebook on two canvases: the dry layer (paper, template, strokes and objects
 * in drawing order) and the wet layer on top (the live stroke, shape previews, lasso, selection,
 * ruler and laser). Between them, in a shared library, a third layer shows other people on this
 * page: their stroke in progress and a dot with their name where their pen is (M8). Only the wet layer is redrawn while the pen moves. CanvasInput decides what
 * the pen does; this component turns touches into page points, handles fingers (pan, zoom, the
 * ruler, undo taps) and draws.
 */
/** The system player of the video playing in place, as PagePlayback asks of it. */
class SystemVideoPlayer implements VideoPlayer {
  private controller: VideoController;

  constructor(controller: VideoController) {
    this.controller = controller;
  }

  start(): void {
    this.controller.start();
  }

  pause(): void {
    this.controller.pause();
  }

  seekTo(ms: number): void {
    this.controller.setCurrentTime(ms / 1000, SeekMode.Accurate);
  }
}

@Component
export struct PageCanvas {
  @StorageProp('inkstead.colorMode') @Watch('onColorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.tintedPages') @Watch('onColorMode') tintedPages: boolean = false;
  @StorageProp('inkstead.presenceVersion') @Watch('redrawPeers') presenceVersion: number = 0;
  controller: EditorController | undefined = undefined;
  /** The editor's tool settings; the same object, so changes show at once. */
  settings: ToolSettings = new ToolSettings();
  /** Filled in when the canvas appears, so the editor can reach the selection, tape and view. */
  handle: CanvasHandle = new CanvasHandle();
  @Prop @Watch('onToolChange') tool: string = 'ballpoint';
  @Prop color: string = INK_BLACK_CORE;
  @Prop penWidth: number = 2.2;
  @Prop eraserPartial: boolean = false;
  @Prop eraserRadius: number = 8;
  /** "Fill within lines" in the highlighter panel (PEN-32, fill A1). */
  @Prop fillMode: boolean = false;
  /** Bumped by the editor when the page menu's live math switch changed (AUD-21). */
  @Prop @Watch('onLiveMathSwitch') liveMathRevision: number = 0;
  /** Bumped by the editor when settings, layers or the page lock changed: redraw. */
  @Prop @Watch('onRevision') revision: number = 0;
  /** The id of the text box being edited (drawn by the editor overlay instead). */
  @Prop @Watch('onRevision') editingId: string = '';
  /** The live math Off tip is due: a sum ending in "=" was written while live math is off. */
  onLiveMathTip: () => void = () => {
  };
  onToast: (message: ResourceStr) => void = () => {
  };
  onStateChanged: () => void = () => {
  };
  /** Any touch on the page; the editor closes open tool panels. */
  onPointerDown: () => void = () => {
  };
  /** Open the text editor for a text box or a table at `cell`, with its rectangle in view vp. */
  onOpenObject: (o: CanvasObject, view: Rect, cell: string) => void = () => {
  };
  onFollowLink: (target: string) => void = () => {
  };
  /** Lasso menu entries the editor handles: 'sticker', 'link', 'math', 'flashcard', 'occlusion', ... */
  onSelectionAction: (action: string) => void = () => {
  };
  /** A finger tap that hit no link, checkbox or tape; the editor does the audio hit test. */
  onAudioTap: (x: number, y: number) => void = () => {
  };
  /** A finger long press; the editor shows the audio menu and says true when it did. */
  onAudioLongPress: (x: number, y: number) => boolean = () => {
    return false;
  };
  /** "Image" in the long press menu: the editor picks a photo and places it at (x, y) pt. */
  onInsertImageAt: (x: number, y: number) => void = () => {
  };
  /** AUD-03: the dry layer replays these while a recording plays. */
  /** Flow 14 S2: Ask first in the lasso bar (AI on, Ask about a selection on, an engine). */
  @Prop askShown: boolean = false;
  @Prop replayActive: boolean = false;
  @Prop replayRec: string = '';
  @Prop replayMs: number = 0;
  /** Replay strokes (flow 2 `e2-replay`): the strokes not reached yet, hidden while it is on. */
  @Prop strokeReplayOn: boolean = false;
  @Prop @Watch('onStrokeReplay') strokeReplayHidden: string[] = [];
  /** Where the pen is during Replay strokes: [x, y] in page pt, or []. */
  @Prop @Watch('redrawPeers') replayDot: number[] = [];
  @Prop replaySettings: ReplaySettings = { mode: 'follow', followPage: true, futureOpacity: 0.2, highlightMs: 3000,
    showUntimestamped: true };
  /** Timestamped strokes, shown with a dotted underline while the panel is open (AUD-02). */
  @Prop stampedIds: string[] = [];
  /** The zoom window's frame on this page (PEN-26) as x, y, width, height in pt; empty when it is off. */
  @Prop @Watch('onRevision') zoomFrame: number[] = [];
  /** A finger moved or resized the zoom window's frame (x, y, width, height in pt). */
  onZoomFrame: (frame: number[]) => void = () => {
  };

  @State private selectionCount: number = 0;
  /** Flow 2, Lasso A3: the count's tag over the selection's top edge, in canvas vp. */
  @State private tagX: number = 0;
  @State private tagY: number = 0;
  @State private tagStrokes: number = 0;
  @State private tagObjects: number = 0;
  /** The lasso's shape, mirrored from the settings for the selection bar. */
  @State private lassoRect: boolean = false;
  @State private pasteAt: number[] = [];
  /** The video playing in place (PAG-27) and its player. */
  @State private playingVideo: string = '';
  private videoController: VideoController = new VideoController();
  /** Start, pause on leaving the app and errors of the video playing in place (#468 on Android). */
  private playback: PagePlayback | undefined = undefined;
  /** The app went to the background: a playing video pauses. */
  @StorageProp('inkstead.backgroundAt') @Watch('leftTheApp') backgroundAt: number = 0;
  /** Where a long press on an empty spot opened its menu (page pt); empty when closed. */
  @State private menuAt: number[] = [];
  /** Flow 2 `e2-hold-*`: the held object's own menu at the spot (page point), its kind and state. */
  @State private holdAt: number[] = [];
  @State private holdKind: string = '';
  @State private holdChecked: boolean = false;
  private holdId: string = '';
  private longPressTimer: number = -1;
  /** A secondary mouse button went down: its touch draws nothing. */
  private secondaryClick: boolean = false;
  private pointerScrolling: boolean = false;
  private pointerPinching: boolean = false;
  @State private layerList: LayerInfo[] = [];
  private dropId: string = `pageDrop${nextDropId++}`;

  private dry: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private wet: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private dryReady: boolean = false;
  private recognizedKey: string = '';
  private recognized: string | undefined = undefined;
  /** Recognize this page is running; turning it off draws the result. */
  @State private recognizing: boolean = false;
  private wetReady: boolean = false;
  /**
   * Wet ink in two layers (#182): the final pieces of the stroke in progress, drawn once each, and
   * its live end, drawn again on each event. Both are filled opaque and shown together at the
   * stroke's opacity.
   */
  private inkPieces: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private inkLive: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private inkLayersReady: number = 0;
  @State private wetInkOpacity: number = 1;
  /** The wet layers show a stroke now; this frame drew one. */
  private wetInkShown: boolean = false;
  private wetInkDrawn: boolean = false;
  private peerLayer: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private peerReady: boolean = false;
  /** This device's stroke in progress is being reported to the others (M8). */
  private sharingStroke: boolean = false;
  private input: CanvasInput | undefined = undefined;
  private unknownLabel: string = '';

  // View: page pt to canvas vp is (x * viewScale + ox, y * viewScale + oy).
  private viewW: number = 0;
  private viewH: number = 0;
  private viewScale: number = 1;
  /** The zoom of page width, or in the horizontal flow of the whole page, where pages open. */
  private fitScale: number = 1;
  /** The zoom at which the page fills the view's width (the zoom limits count from it). */
  private pageWidthScale: number = 1;
  /**
   * Page flow (PAG-09, #203): the notebook's pages laid out by the core, below each other or side by
   * side. The open page is drawn live where its slot is; the pages near it show their saved picture.
   */
  private flow: PageFlowLayout | undefined = undefined;
  private flowKey: string = '';
  /** Flow slot -> page index (whiteboards are not in the flow). */
  private flowIndex: number[] = [];
  /** The open page's slot; -1 without a flow. */
  private flowSlot: number = -1;
  private horizontal: boolean = false;
  /** The glide after a finger scroll (#192 on Android): the fingers' speed, the glide and its frame timer. */
  private glideTracker: GlideTracker = new GlideTracker();
  private glide: Glide | undefined = undefined;
  private glideTimer: number = -1;
  private glideLastMs: number = 0;
  /** The zoom when the first finger landed: a pinch doesn't glide. */
  private touchStartScale: number = 1;
  /** Opening the page the view came to rest on: keep the view where it is. */
  private keepFlowView: boolean = false;
  private keptOrigin: ScreenPoint = { x: 0, y: 0 };
  private flowUris: Map<string, string> = new Map();
  /** Along the horizontal flow: where the view started at the last move (pt) and how fast (views/s). */
  private flowStart: number = 0;
  private flowStartMs: number = 0;
  private flowSpeed: number = 0;
  @State private flowPages: FlowPicture[] = [];
  @State private flowLabel: string = '';
  private flowLabelTimer: number = -1;
  private ox: number = 0;
  private oy: number = 0;
  private pageW: number = 595.28;
  private pageH: number = 841.89;
  /** A pen or finger stroke that landed on the grey around the page: it writes nothing until it lifts. */
  private offPageId: number = -1;
  /** How the page is shown (PAG-28): drawn through its turn, touches mapped back through it. */
  private turn: PageTurn = new PageTurn(0, 595.28, 841.89);
  /** The page as shown: width and height swap at 90 and 270. Layout and zoom use these. */
  private shownW: number = 595.28;
  private shownH: number = 841.89;
  private template: string = 'blank';
  private shownPageId: string = '';
  private art: TemplateArt | undefined = undefined;

  private paths: Map<string, Path2D> = new Map();
  /** The pencil's grain images, by stroke id and color (pencil T3). */
  private grains: Map<string, GrainImage> = new Map();
  /** Watercolor strokes drawn once in their layers (PEN-34), dropped with the stroke or the page. */
  private watercolors: Map<string, WatercolorImage> = new Map();
  private watercolorsMade: string = '';
  private images: Map<string, image.PixelMap | null> = new Map();

  // Drawing pointer
  private drawId: number = -1;
  private drawStartNs: number = 0;
  private penDown: boolean = false;
  // M10: the held finger (PEN-31), the fill (PEN-32) and live math (AUD-21).
  /** What each touch is: the core's touch model (ADR 0001, #203). */
  private touches: TouchModel = newPageTouchModel();
  /** The pointer of each touch that is down, and where (page pt) it landed. */
  private pointerOf: Map<number, TouchPointer> = new Map();
  private landedAt: Map<number, ScreenPoint> = new Map();
  private modifierFinger: number = -1;
  private fingerSettings: FingerModifiers = defaultFingerModifiers();
  private fillGapMm: number = 2;
  @State private chipBehavior: string = '';
  /** A polyline, closed polyline or curve is being made tap by tap: its hint shows (PEN-33 T10). */
  @State private pointHint: boolean = false;
  @State private chipX: number = 0;
  @State private chipY: number = 0;
  @State private liveMath: LiveMathPage = noLiveMath();
  private offTipTimer: number = -1;
  /** The page whose live math could not be read, told once (until a read works again). */
  private liveReadWarned: string = '';
  /** A tape strip opened or closed: its screen reader element says Covered or Revealed. */
  @State private tapeTick: number = 0;
  @State private liveCard: LiveMathLine | null = null;
  @State private liveCardX: number = 0;
  @State private liveCardY: number = 0;
  @State private liveCardAbove: boolean = false;
  private liveHidden: string[] = [];
  private liveFlashLines: number[] = [];
  private liveFlashNames: string[] = [];
  private liveFlashUntil: number = 0;
  private liveTimer: number = -1;
  private liveRun: number = 0;
  private livePageId: string = '';
  private tickTimer: number = -1;

  // Fingers
  private fingers: Map<number, ScreenPoint> = new Map();
  private gestureStart: Map<number, ScreenPoint> = new Map();
  private gestureScale: number = 1;
  private gestureOx: number = 0;
  private gestureOy: number = 0;
  private gestureDist: number = 0;
  private gestureMid: ScreenPoint = { x: 0, y: 0 };
  private tapStartMs: number = 0;
  private tapMaxFingers: number = 0;
  private tapMoved: boolean = false;
  /** The last finger tap, for a double tap: its finger count, start and end (ms). */
  private lastTapFingers: number = 0;
  private lastTapStartMs: number = 0;
  private lastTapEndMs: number = 0;
  private twoTapTimer: number = -1;
  /**
   * While fingers scroll or zoom, the dry page is a picture of itself moved and scaled, not drawn
   * again per event (#203); it is drawn sharp when the fingers lift.
   */
  private gestureSnap: image.PixelMap | null = null;
  private snapOx: number = 0;
  private snapOy: number = 0;
  private snapScale: number = 1;
  /** Fingers on the ruler move and turn it instead of the page (PEN-21). */
  private rulerGesture: boolean = false;
  /** A finger moves ('move') or resizes ('resize') the zoom window's frame (PEN-26). */
  private zoomGesture: string = '';
  private zoomStart: number[] = [];
  private rulerStartX: number = 0;
  private rulerStartY: number = 0;
  private rulerStartAngle: number = 0;
  private rulerStartAngleDeg: number = 0;
  private rulerStartFingers: number = 0;

  aboutToAppear(): void {
    this.lassoRect = this.settings.lassoRect;
    this.unknownLabel = this.text($r('app.string.canvas_unknown_object'));
    const c = this.controller;
    // Text in a font the library keeps shows in that font (UI-27).
    const lib = c?.libraryHandle;
    if (lib !== undefined && lib.keptFonts !== undefined) {
      CatalogFonts.register(this.getUIContext(), lib.keptFonts());
    }
    if (c !== undefined) {
      const input = new CanvasInput(c, this.settings);
      input.onToast = (key: CanvasToast, arg: string) => this.showToast(key, arg);
      input.onSelection = () => this.selectionChanged();
      input.onOpenObject = (o: CanvasObject, cell: string) =>
        this.onOpenObject(o, this.viewRectOf(objectRect(o)), cell);
      input.onFollowLink = (target: string) => this.onFollowLink(target);
      input.onVideo = (o: CanvasObject, fromMs: number) => this.toggleVideo(o, fromMs);
      input.onRedrawDry = () => this.redrawDry();
      input.tape.onChange = () => {
        this.tapeTick++;
      };
      input.onPointShape = (active: boolean) => {
        this.pointHint = active;
      };
      input.onCircleSelect = () => this.circleSelected();
      input.onEmptyTap = (x: number, y: number) => {
        this.pasteAt = canvasClipboard().length > 0 ? [x, y] : [];
      };
      input.onAudioTap = (x: number, y: number) => this.onAudioTap(x, y);
      input.neighborPage = (direction: number) => c.neighborPageId(direction);
      input.onOpenPage = (pageId: string) => {
        c.openPageById(pageId);
      };
      input.startFillAt = (x: number, y: number) => this.startFill(x, y);
      input.keepFill = (f: FillStroke) => this.keepFill(f);
      this.loadInkToolSettings();
      this.input = input;
      this.handle.input = input;
      this.handle.visible = () => this.visibleRect();
      this.handle.redraw = () => {
        this.layerList = liveLayers(c.canvas.layers);
        // Another shape picked in the panel finishes a point-by-point one (PEN-33 T10).
        input.syncPointShape(this.tool);
        this.redrawAll();
      };
      this.handle.toView = (x: number, y: number) => {
        const v = this.toScreen(x, y);
        return [v.x, v.y];
      };
      this.handle.fitContent = () => {
        this.fitContent();
        this.redrawAll();
      };
      c.onStrokesChanged = () => this.onStrokesChanged();
      // The controller opened its first page before this canvas existed.
      this.onStrokesChanged();
    }
  }

  aboutToDisappear(): void {
    if (this.glideTimer >= 0) {
      clearTimeout(this.glideTimer);
      this.glideTimer = -1;
    }
    if (this.twoTapTimer >= 0) {
      clearTimeout(this.twoTapTimer);
    }
    if (this.liveTimer >= 0) {
      clearTimeout(this.liveTimer);
    }
    this.stopTicks();
    this.cancelLongPressCheck();
    if (this.flowLabelTimer >= 0) {
      clearTimeout(this.flowLabelTimer);
    }
    this.gestureSnap?.release();
    this.gestureSnap = null;
    this.images.forEach((pm: image.PixelMap | null) => {
      if (pm !== null) {
        pm.release();
      }
    });
    this.images.clear();
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // The pages of the flow near the view, under the live page (PAG-09, #203).
      ForEach(this.flowPages, (f: FlowPicture) => {
        FlowPictureView({ pic: f, paper: this.paint().page })
      }, (f: FlowPicture) => `${f.id}:${f.uri}`)

      Canvas(this.dry)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.dryReady = true;
          this.redrawAll();
        })

      Canvas(this.peerLayer)
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
        .onReady(() => {
          this.peerReady = true;
          this.redrawPeers();
        })

      // The wet stroke's layers (#182), under the wet canvas that takes the touches.
      Stack() {
        Canvas(this.inkPieces)
          .width('100%')
          .height('100%')
          .onReady(() => {
            this.inkLayersReady++;
          })
        Canvas(this.inkLive)
          .width('100%')
          .height('100%')
          .onReady(() => {
            this.inkLayersReady++;
          })
      }
      .width('100%')
      .height('100%')
      .opacity(this.wetInkOpacity)
      .hitTestBehavior(HitTestMode.None)

      Canvas(this.wet)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.wetReady = true;
          this.redrawWet();
        })
        .onTouch((event: TouchEvent) => this.handleTouch(event))
        .onMouse((event: MouseEvent) => this.mouseButton(event))
        // A mouse wheel or two fingers on a trackpad scroll, a trackpad pinch zooms (#203, as on the
        // iPad and the Mac); touches on the screen go through handleTouch only.
        .parallelGesture(GestureGroup(GestureMode.Parallel,
          PanGesture({ fingers: 1, distance: 1 })
            .onActionStart((event: GestureEvent) => this.pointerScrollStart(event))
            .onActionUpdate((event: GestureEvent) => this.pointerScroll(event))
            .onActionEnd(() => this.pointerGestureEnd()),
          PinchGesture({ fingers: 2 })
            .onActionStart((event: GestureEvent) => this.pointerPinchStart(event))
            .onActionUpdate((event: GestureEvent) => this.pointerPinch(event))
            .onActionEnd(() => this.pointerGestureEnd())))
        // The page for the screen reader (UI-20): its number, and the handwriting the core recognized.
        .accessibilityText(this.revision >= 0 ? this.pageLabelText() : '')
        .accessibilityDescription(this.revision >= 0 ? this.pageStateText() : '')
        .id('pageCanvas')

      // Text boxes and images as their own elements after the page (UI-20 item 8). They take no
      // touches: the pen and fingers still reach the canvas under them.
      ForEach(this.revision >= 0 ? this.pageObjects() : [], (o: PageObjectElement) => {
        Column()
          .position({ x: o.x, y: o.y })
          .width(o.width)
          .height(o.height)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('yes')
          .accessibilityText(o.label)
      }, (o: PageObjectElement) => `${o.id}:${o.label}:${o.x}:${o.y}:${o.width}:${o.height}`)

      // Live math answers for the screen reader (AUD-21, #491 on the iPad): "Answer 11", and activating one
      // opens its card as a tap does. They take no touches; a finger still reaches the page under them.
      ForEach(this.revision >= 0 ? this.answerElements() : [], (o: PageObjectElement) => {
        Column()
          .position({ x: o.x, y: o.y })
          .width(o.width)
          .height(o.height)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('yes')
          .accessibilityText(o.label)
          .onClick(() => this.liveMathTap(o.x + o.width / 2, o.y + o.height / 2))
          .id(`liveMathAnswer-${o.id}`)
      }, (o: PageObjectElement) => `${o.id}:${o.label}:${o.x}:${o.y}:${o.width}:${o.height}`)

      // Tape strips for the screen reader (PEN-22): "Tape", Covered or Revealed; activating one opens or closes it.
      ForEach(this.revision >= 0 && this.tapeTick >= 0 ? this.tapeElements() : [], (o: PageObjectElement) => {
        Column()
          .position({ x: o.x, y: o.y })
          .width(o.width)
          .height(o.height)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('yes')
          .accessibilityText($r('app.string.kind_tape'))
          .accessibilityDescription(o.label)
          .onClick(() => {
            this.input?.tape.toggle(o.id);
            this.redrawDry();
          })
          .id(`pageTape-${o.id}`)
      }, (o: PageObjectElement) => `${o.id}:${o.label}:${o.x}:${o.y}:${o.width}:${o.height}`)

      // The ruler, set square or protractor for the screen reader (PEN-21): its name, and its
      // angle as the description. It takes no touches, so fingers still move and turn it.
      if (this.revision >= 0 && this.settings.ruler !== undefined) {
        Column()
          .position({ x: this.rulerBox()[0], y: this.rulerBox()[1] })
          .width(this.rulerBox()[2])
          .height(this.rulerBox()[3])
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('yes')
          .accessibilityText(this.rulerName())
          .accessibilityDescription(`${shownAngle(this.settings.ruler.angleDeg)}°`)
          .id('pageRuler')
      }

      // Recognize this page, for the screen reader on a page without recognized text yet. ArkUI
      // has no named screen reader actions, so it is a button that shows only then.
      if (this.revision >= 0 && this.showsRecognize()) {
        InkButton({
          label: $r('app.string.a11y_recognize_page'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'recognizePage',
          onTap: () => this.recognizeThisPage()
        })
          .constraintSize({ minHeight: Size.hitTarget })
          .margin({ top: Spacing.s2 })
      }

      if (this.selectionCount > 0) {
        this.countTag()
        this.selectionBar()
      }
      if (this.pasteAt.length === 2) {
        InkButton({
          label: $r('app.string.canvas_paste'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'canvasPaste',
          onTap: () => {
            const at = this.pasteAt;
            this.pasteAt = [];
            this.input?.paste(at[0], at[1]);
          }
        })
          .position({ x: this.pasteAt[0] * this.viewScale + this.ox - 40,
            y: this.pasteAt[1] * this.viewScale + this.oy - Size.hitTarget - 8 })
      }
      if (this.menuAt.length === 2) {
        this.longPressMenu()
      }
      if (this.holdAt.length === 2) {
        this.holdMenu()
      }
      if (this.playingVideo.length > 0) {
        this.videoPlayer()
      }
      if (this.flowLabel.length > 0) {
        Text(this.flowLabel)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceRaised)
          .borderRadius(Radius.full)
          .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
          .position(AppSettings.isRtl() ? { x: Spacing.s4, y: this.viewH - 48 } :
            { x: this.viewW - 96, y: this.viewH - 48 })
          .id('flowPageNumber')
      }
      if (this.chipBehavior.length > 0) {
        this.fingerChip()
      }
      if (this.pointHint) {
        this.pointShapeHint()
      }
      if (this.liveCard !== null) {
        this.liveMathCard(this.liveCard)
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .direction(Direction.Ltr) // page content never mirrors (UI-08)
    .backgroundColor(this.c().surfaceSunken)
    .id(this.dropId)
    .onDrop((event: DragEvent) => this.dropHere(event))
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const first = this.viewW <= 0 || this.viewH <= 0;
      this.viewW = newArea.width as number;
      this.viewH = newArea.height as number;
      this.fitPage(first);
      this.redrawAll();
    })
  }

  // The selection bar above the tray (flow 2, Lasso A3) with the More menu (A2): freeform or
  // rectangle, then Cut, Copy, Duplicate, Color, Delete and More, each an icon over its name.
  // The count sits over the bar as a dark tag.

  /** Edit bar (group 2): the lasso bar's colors from its element tokens. */
  private eb(): InkEditBarLook {
    return InkEditBarLook.of(this.c());
  }

  @Builder
  selectionBar() {
    Column({ space: Spacing.s2 }) {
      // A phone (or a narrow pane) can't hold the grip, the mode and six actions in one row:
      // the grip and mode go on top and the actions wrap below, so Delete and More stay in
      // sight at every text size.
      if (this.viewW >= 560) {
        Row({ space: 2 }) {
          this.selectionGripAndMode()
          Divider().vertical(true).height(28).color(this.eb().divider).margin({ left: 6, right: 6 })
          this.selectionActions()
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(20)
        .backgroundColor(this.eb().bar)
        .border({ width: 1, color: this.eb().edge })
        .shadow(ShadowStyle.OUTER_DEFAULT_SM)
      } else {
        Column({ space: 4 }) {
          Row({ space: 2 }) {
            this.selectionGripAndMode()
          }
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
            this.selectionActions()
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(20)
        .backgroundColor(this.eb().bar)
        .border({ width: 1, color: this.eb().edge })
        .shadow(ShadowStyle.OUTER_DEFAULT_SM)
      }
    }
    // Above the floating tray, as in the prototype.
    .position({ x: '50%', y: '100%' })
    .markAnchor({ x: '50%', y: '100%' })
    .offset({ y: -(86 + Spacing.s6 + Spacing.s4) })
    .constraintSize({ maxWidth: '96%' })
    // The lasso menu fades in once the pen has lifted (design/motion.md).
    .transition(InkMotion.pop())
  }

  @Builder
  selectionGripAndMode() {
    // M9: hold and drag the grip to take the selection to the other side of a split view.
    Text('⠿')
      .fontSize(TypeSize.body)
      .fontColor(this.eb().meta)
      .constraintSize({ minHeight: Size.hitTarget })
      .padding({ start: LengthMetrics.vp(Spacing.s1), end: LengthMetrics.vp(Spacing.s1) })
      .accessibilityText($r('app.string.tabs_drag_selection'))
      .id('selectionDrag')
      .onDragStart((event: DragEvent): DragItemInfo => this.startSelectionDrag(event))
      .onDragEnd(() => {
        PaneDrag.sourceId = '';
      })
    Row({ space: 0 }) {
      this.modeItem($r('app.string.canvas_freeform'), false)
      this.modeItem($r('app.string.canvas_rectangle'), true)
    }
    .padding(3)
    .borderRadius(10)
    .backgroundColor(this.eb().highlight)
  }

  @Builder
  selectionActions() {
    // Flow 14 S2 (Ali 2026-11-27): Ask first, with no "New" badge (the card and the More row introduce it).
    if (this.askShown) {
      this.barAction(IconPaths.sparkle, $r('app.string.ai_ask'), 'selectionAsk', () => this.onSelectionAction('ask'))
    }
    // Each action says what it did, in the prototype's words (flow 2, Lasso).
    this.barAction(IconPaths.scissors, $r('app.string.canvas_cut'), 'selectionCut', () => {
      this.input?.cutSelection();
      this.onToast($r('app.string.canvas_toast_cut'));
    })
    this.barAction(IconPaths.copy, $r('app.string.canvas_copy'), 'selectionCopy', () => {
      this.input?.copySelection();
      this.onToast($r('app.string.canvas_toast_copied'));
    })
    this.barAction(IconPaths.duplicate, $r('app.string.canvas_duplicate'), 'selectionDuplicate', () => {
      this.input?.duplicateSelection();
      this.onToast($r('app.string.canvas_toast_duplicated'));
    })
    Column({ space: 3 }) {
      InkIcon({ path: IconPaths.palette, color: this.eb().label, iconSize: 21 })
      Text($r('app.string.canvas_color'))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.callout)
        .fontColor(this.eb().label)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .constraintSize({ minWidth: 58, minHeight: Size.hitTarget })
    .justifyContent(FlexAlign.Center)
    .padding({ left: 6, right: 6, top: 8, bottom: 8 })
    .borderRadius(12)
    .bindMenu(this.colorMenu(), inkMenu())
    .accessibilityText($r('app.string.canvas_color'))
    .id('selectionColor')
    this.barAction(IconPaths.trash, $r('app.string.delete'), 'selectionDelete', () => {
      this.input?.deleteSelection();
      this.onToast($r('app.string.canvas_toast_deleted'));
    }, true)
    Column({ space: 3 }) {
      InkIcon({ path: IconPaths.more, color: this.eb().label, iconSize: 21 })
      Text($r('app.string.more'))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.callout)
        .fontColor(this.eb().label)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .constraintSize({ minWidth: 58, minHeight: Size.hitTarget })
    .justifyContent(FlexAlign.Center)
    .padding({ left: 6, right: 6, top: 8, bottom: 8 })
    .borderRadius(12)
    .bindMenu(this.selectionMenu(), inkMenu())
    .accessibilityText($r('app.string.more'))
    .id('selectionMore')
  }

  /** The count as a dark tag over the selection's top edge (flow 2, Lasso A3). */
  @Builder
  countTag() {
    Text(this.tagObjects === 0 ? plural(getContext(this), $r('app.plural.selection_strokes'), this.tagStrokes) :
      getContext(this).resourceManager.getStringSync($r('app.string.selection_count').id, this.selectionCount))
      .fontSize(TypeSize.caption)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().surface)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(8)
      .backgroundColor(this.c().onSurface)
      .position({ x: this.tagX, y: this.tagY })
      .markAnchor({ x: '50%', y: '100%' })
      .hitTestBehavior(HitTestMode.None)
      .id('selectionCount')
  }

  /** Over the selection, clear of its rotate handle; under it when the top is too near the page's top. */
  private placeCountTag(): void {
    const input = this.input;
    const box = input?.box;
    if (input === undefined || box === undefined) {
      return;
    }
    this.tagStrokes = input.selection.strokes.length;
    this.tagObjects = input.selection.objects.length;
    this.tagX = (box.x + box.width / 2) * this.viewScale + this.ox;
    const top = box.y * this.viewScale + this.oy - 34;
    this.tagY = top > 30 ? top : (box.y + box.height) * this.viewScale + this.oy + 44;
  }

  @Builder
  modeItem(label: Resource, rect: boolean) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(this.lassoRect === rect ? FontWeights.headline : FontWeights.callout)
      .fontColor(this.lassoRect === rect ? this.c().accent : this.c().onSurface)
      .padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .borderRadius(8)
      .backgroundColor(this.lassoRect === rect ? this.c().surfaceRaised : Color.Transparent)
      .border(InkSelection.edge(this.c(), this.lassoRect === rect))
      .accessibilitySelected(this.lassoRect === rect)
      // A 48 vp touch target around the smaller visual (design/accessibility.md).
      .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
      .id(rect ? 'lassoRect' : 'lassoFree')
      .onClick(() => {
        this.lassoRect = rect;
        this.settings.lassoRect = rect;
        CanvasPrefs.set('lassoRect', rect);
      })
  }

  /** An icon over its name, 58 vp wide at least. */
  @Builder
  barAction(icon: string, label: Resource, id: string, action: () => void, danger: boolean = false) {
    Column({ space: 3 }) {
      InkIcon({ path: icon, color: danger ? this.c().danger : this.c().onSurface, iconSize: 21 })
      Text(label)
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.callout)
        .fontColor(danger ? this.c().danger : this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .constraintSize({ minWidth: 58, minHeight: Size.hitTarget })
    .justifyContent(FlexAlign.Center)
    .padding({ left: 6, right: 6, top: 8, bottom: 8 })
    .borderRadius(12)
    .accessibilityText(label)
    .id(id)
    .onClick(action)
  }

  @Builder
  colorMenu() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(PANEL_COLORS, (color: string) => {
        Stack() {
          Circle()
            .width(Size.swatch)
            .height(Size.swatch)
            .fill(color)
            .stroke(this.c().outline)
            .strokeWidth(1)
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .onClick(() => this.input?.setSelectionColor(coreColor(color)))
      }, (color: string) => color)
    }
    .width(Size.hitTarget * 4 + Spacing.s2 * 2)
    .padding(Spacing.s2)
  }

  @Builder
  selectionMenu() {
    Menu() {
      // The prototype's order: Straighten lines, Insert space above, Save as sticker, Add link,
      // Move to layer; then the app's others.
      MenuItem({ content: $r('app.string.canvas_straighten_lines') })
        .onClick(() => {
          this.input?.straightenSelection();
          this.onToast($r('app.string.canvas_toast_straightened'));
        })
        .id('selectionStraighten')
      MenuItem({ content: $r('app.string.canvas_insert_space_above') })
        .onClick(() => {
          // As tall as the selection, 48 to 144 pt.
          const box = this.input?.box;
          this.input?.insertSpaceAbove(box === undefined ? 48 : Math.max(48, Math.min(144, box.height)));
          this.onToast($r('app.string.canvas_toast_space_above'));
        })
      MenuItem({ content: $r('app.string.canvas_save_sticker') })
        .onClick(() => this.onSelectionAction('sticker'))
      MenuItem({ content: $r('app.string.canvas_add_link') })
        .onClick(() => this.onSelectionAction('link'))
      MenuItem({ content: $r('app.string.canvas_move_to_layer'), builder: (): void => this.layerMenu() })
      MenuItem({ content: $r('app.string.study_make_flashcard') })
        .onClick(() => this.onSelectionAction('flashcard'))
        .id('selectionFlashcard')
      MenuItem({ content: $r('app.string.study_occlusion_card') })
        .onClick(() => this.onSelectionAction('occlusion'))
        .id('selectionOcclusion')
      if (hasNativeMath()) {
        // Formula T6: a formula read from handwriting goes back to its strokes, which stayed on the page.
        if (this.formulaHasInk()) {
          MenuItem({ content: $r('app.string.math_back_to_handwriting') })
            .onClick(() => this.onSelectionAction('backToInk'))
            .id('selectionBackToInk')
        }
        MenuItem({ content: $r('app.string.math_math') })
          .onClick(() => this.onSelectionAction('math'))
      }
      // UI-28 (f3-m12 "Text selection: translate"): the handwriting read on the device, looked up, translated or
      // searched on the web (which asks first).
      if (this.lassoToolList().length > 0) {
        MenuItemGroup() {
          ForEach(this.lassoToolList(), (tool: SelectionTool) => {
            MenuItem({ content: this.selectionToolLabel(tool) })
              .onClick(() => this.onSelectionAction(tool))
              .id(`selection-${tool}`)
          }, (tool: SelectionTool) => tool)
        }
      }
      MenuItem({ content: $r('app.string.canvas_arrange'), builder: (): void => this.arrangeMenu() })
      MenuItem({ content: $r('app.string.canvas_align'), builder: (): void => this.alignMenu() })
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.canvas_group') })
          .onClick(() => this.input?.groupSelection())
        MenuItem({ content: $r('app.string.canvas_ungroup') })
          .onClick(() => this.input?.ungroupSelection())
        MenuItem({ content: $r('app.string.canvas_lock') })
          .onClick(() => this.input?.lockSelection(true))
        MenuItem({ content: $r('app.string.canvas_unlock') })
          .onClick(() => this.input?.lockSelection(false))
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.canvas_flip_h') })
          .onClick(() => this.input?.flipSelection(true))
        MenuItem({ content: $r('app.string.canvas_flip_v') })
          .onClick(() => this.input?.flipSelection(false))
        MenuItem({ content: $r('app.string.canvas_tidy') })
          .onClick(() => this.input?.tidySelection(0.6))
        MenuItem({ content: $r('app.string.canvas_restore_original') })
          .onClick(() => this.input?.restoreSelection())
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.canvas_copy_svg') })
          .onClick(() => this.onSelectionAction('svg'))
        if (this.input !== undefined && this.input.selectionHasConnectors()) {
          MenuItem({ content: $r('app.string.canvas_copy_mermaid') })
            .onClick(() => this.onSelectionAction('mermaid'))
        }
      }
    }
  }

  /** Look up, Translate and Search the web while strokes are selected (UI-28). */
  private lassoToolList(): SelectionTool[] {
    return lassoTools(this.input?.selection.strokes.length ?? 0);
  }

  private selectionToolLabel(tool: SelectionTool): Resource {
    if (tool === 'lookUp') {
      return $r('app.string.reader_look_up');
    }
    return tool === 'translate' ? $r('app.string.selection_translate') : $r('app.string.selection_search_web');
  }

  @Builder
  arrangeMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.canvas_bring_front') }).onClick(() => this.input?.arrange('front'))
      MenuItem({ content: $r('app.string.canvas_bring_forward') }).onClick(() => this.input?.arrange('forward'))
      MenuItem({ content: $r('app.string.canvas_send_backward') }).onClick(() => this.input?.arrange('backward'))
      MenuItem({ content: $r('app.string.canvas_send_back') }).onClick(() => this.input?.arrange('back'))
    }
  }

  @Builder
  alignMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.canvas_align_start') }).onClick(() => this.input?.align('left'))
      MenuItem({ content: $r('app.string.canvas_align_center') }).onClick(() => this.input?.align('center'))
      MenuItem({ content: $r('app.string.canvas_align_end') }).onClick(() => this.input?.align('right'))
      MenuItem({ content: $r('app.string.canvas_align_top') }).onClick(() => this.input?.align('top'))
      MenuItem({ content: $r('app.string.canvas_align_middle') }).onClick(() => this.input?.align('middle'))
      MenuItem({ content: $r('app.string.canvas_align_bottom') }).onClick(() => this.input?.align('bottom'))
      MenuItem({ content: $r('app.string.canvas_distribute_h') })
        .onClick(() => this.input?.distribute('horizontal'))
      MenuItem({ content: $r('app.string.canvas_distribute_v') })
        .onClick(() => this.input?.distribute('vertical'))
    }
  }

  @Builder
  layerMenu() {
    Menu() {
      ForEach(this.layerList, (l: LayerInfo) => {
        MenuItem({ content: l.name })
          .enabled(!l.locked)
          .onClick(() => {
            this.input?.moveSelectionToLayer(l.id);
            // "Moved to layer 2": the layer's place from the bottom.
            const n = this.layerList.slice().sort((a: LayerInfo, b: LayerInfo) => a.order < b.order ? -1 : a.order > b.order ? 1 : 0)
              .findIndex((x: LayerInfo) => x.id === l.id) + 1;
            this.onToast($r('app.string.canvas_toast_moved_to_layer', n));
          })
      }, (l: LayerInfo) => l.id)
    }
  }

  // Controller events


  private pageLabelText(): string {
    const c = this.controller;
    return c === undefined ? '' : pageLabel(getContext(this), c.pageIndex + 1, c.pages.length);
  }

  private pageStateText(): string {
    const c = this.controller;
    if (c === undefined) {
      return '';
    }
    // Read again when the page or its stroke count changes, not on every redraw.
    const key = `${c.currentPage?.id ?? ''}:${c.strokes.length}`;
    if (key !== this.recognizedKey) {
      this.recognizedKey = key;
      try {
        const found = c.page?.recognizedText(true);
        this.recognized = found !== undefined && found !== null && found.current ? found.text : undefined;
      } catch (e) {
        this.recognized = undefined;
      }
    }
    // Settings › Accessibility › Read recognized handwriting aloud: off, the page says only how much ink it has.
    return pageState(getContext(this), c.strokes.length, AppSettings.readHandwriting() ? this.recognized : undefined);
  }
  private pageObjects(): PageObjectElement[] {
    const c = this.controller;
    if (c === undefined) {
      return [];
    }
    const context = getContext(this);
    const found: PageObjectElement[] = [];
    for (const o of c.canvas.objects) {
      const video = PageVideo.of(o);
      if (video !== undefined) {
        // "Video, 12:14" (PAG-27).
        const v = this.viewRectOf(objectRect(o));
        const length = PageVideo.label(video.duration);
        found.push({ id: o.id, label: context.resourceManager.getStringSync($r('app.string.m12_video_a11y').id,
          video.title.length > 0 ? `${length}, ${video.title}` : length), x: v.x, y: v.y, width: v.width, height: v.height });
        continue;
      }
      const note = StickyNote.of(o);
      if (note !== undefined) {
        // "Sticky note: <first line>, folded" (PAG-26).
        const rm = context.resourceManager;
        const line = note.firstLine().length > 0 ? note.firstLine() : rm.getStringSync($r('app.string.m12_sticky_empty').id);
        const shown = stickyShownRect(o, note);
        const v = this.viewRectOf({ x: shown[0], y: shown[1], width: shown[2], height: shown[3] });
        found.push({ id: o.id, label: rm.getStringSync(note.folded ? $r('app.string.m12_sticky_folded_a11y').id :
          $r('app.string.m12_sticky_open_a11y').id, line), x: v.x, y: v.y, width: v.width, height: v.height });
        continue;
      }
      const fields = parseJson(o.json);
      const item = pageObjectText(o.kind, jStr(fields, 'md', ''), jStr(fields, 'alt', ''));
      if (item === undefined) {
        continue;
      }
      const r = this.viewRectOf(objectRect(o));
      found.push({ id: o.id, label: pageObjectLabel(context, item), x: r.x, y: r.y, width: r.width, height: r.height });
    }
    const order = readingOrder(found, AppSettings.isRtl());
    return order.map((i: number) => found[i]);
  }

  /** The answers the page shows, where they are on the screen, at least 48 vp to reach (AUD-21). */
  private answerElements(): PageObjectElement[] {
    const rm = getContext(this).resourceManager;
    return answerBoxes(this.liveMath, this.liveHidden).map((b: AnswerBox) => {
      const v = this.viewRectOf({ x: b.x, y: b.y, width: b.width, height: b.height });
      const r = reachable({ x: v.x, y: v.y, width: v.width, height: v.height }, A11Y_TARGET_VP);
      const e: PageObjectElement = { id: `${b.line.line}`,
        label: rm.getStringSync($r('app.string.live_math_answer').id, b.line.answer), x: r.x, y: r.y, width: r.width,
        height: r.height };
      return e;
    });
  }

  /** The tape strips on the page, Covered or Revealed, at least 48 vp to reach (PEN-22). */
  private tapeElements(): PageObjectElement[] {
    const c = this.controller;
    const input = this.input;
    if (c === undefined || input === undefined) {
      return [];
    }
    const rm = getContext(this).resourceManager;
    return tapeStrips(c.strokes, AppSettings.isRtl()).map((t: TapeStrip) => {
      const v = this.viewRectOf({ x: t.x, y: t.y, width: t.width, height: t.height });
      const r = reachable({ x: v.x, y: v.y, width: v.width, height: v.height }, A11Y_TARGET_VP);
      const e: PageObjectElement = { id: t.id, label: rm.getStringSync(input.tape.isOpen(t.id) ?
        $r('app.string.a11y_tape_revealed').id : $r('app.string.a11y_tape_covered').id), x: r.x, y: r.y,
        width: r.width, height: r.height };
      return e;
    });
  }

  private showsRecognize(): boolean {
    const c = this.controller;
    return !this.recognizing && c !== undefined && c.page !== undefined && c.strokes.length > 0 &&
      this.recognized === undefined && Announcer.readerOn() && AppSettings.readHandwriting();
  }

  private recognizeThisPage(): void {
    const c = this.controller;
    const page = c?.page;
    if (c === undefined || page === undefined || this.recognizing) {
      return;
    }
    this.recognizing = true;
    const rm = getContext(this).resourceManager;
    Announcer.say(rm.getStringSync($r('app.string.a11y_recognizing_page').id));
    recognizeWholePage(page).then((text: string | undefined) => {
      // Search takes the page in now, not after a restart.
      HandwritingQueue.shared().pageRead(c.notebookId);
      if (this.controller?.page === page) {
        this.recognized = text;
      }
      this.recognizing = false;
      if (this.controller?.page !== page) {
        return;
      }
      Announcer.say(text === undefined ? rm.getStringSync($r('app.string.a11y_no_handwriting').id) :
        rm.getStringSync($r('app.string.a11y_page_recognized').id, spokenText(text)));
    }).catch(() => {
      this.recognizing = false;
    });
  }

  private onStrokesChanged(): void {
    const c = this.controller;
    const page = c?.currentPage;
    if (c === undefined || page === undefined) {
      this.redrawAll();
      return;
    }
    this.template = page.template;
    this.pageW = page.width > 0 ? page.width : 595.28;
    this.pageH = page.height > 0 ? page.height : 841.89;
    this.turn = new PageTurn(page.kind === 'whiteboard' ? 0 : (page.rotation ?? 0), this.pageW, this.pageH);
    this.shownW = this.turn.width();
    this.shownH = this.turn.height();
    const input = this.input;
    if (input !== undefined) {
      input.pageW = this.pageW;
      input.pageH = this.pageH;
    }
    if (page.id !== this.shownPageId) {
      this.shownPageId = page.id;
      this.paths.clear();
      this.grains.clear();
      this.watercolors.clear();
      this.cancelPointer();
      input?.clearSelection();
      input?.tape.reset();
      this.pasteAt = [];
      this.loadArt(c, page.id);
      this.flowUris.clear();
      this.horizontal = c.canvas.pageFlow() === 'horizontal';
      this.ensureFlow();
      const live = this.liveSlot();
      if (this.keepFlowView && live !== undefined) {
        // The page the view came to rest on: it stays exactly where it was in the flow.
        this.ox = this.keptOrigin.x + live.x * this.viewScale;
        this.oy = this.keptOrigin.y + live.y * this.viewScale;
        this.updateFitScales();
        this.clampView();
      } else {
        this.fitPage(true);
      }
      this.keepFlowView = false;
      // Live math of the page that came on screen (AUD-21).
      this.liveMath = noLiveMath();
      this.liveCard = null;
      this.refreshLiveMath(true);
    } else {
      // Undo or redo may have removed or replaced the selected items.
      input?.refreshSelection();
      this.scheduleLiveMath();
    }
    this.layerList = liveLayers(c.canvas.layers);
    this.redrawAll();
  }

  private loadArt(c: EditorController, pageId: string): void {
    const book = c.canvas.book;
    this.art = undefined;
    if (book !== undefined) {
      try {
        const art = book.templateArt(pageId);
        this.art = art === null ? undefined : art;
      } catch (e) {
        this.art = undefined;
      }
    }
    const input = this.input;
    if (input !== undefined) {
      input.hotspots = this.art === undefined ? [] : this.art.hotspots;
    }
  }

  onColorMode(): void {
    this.redrawAll();
  }

  onRevision(): void {
    const c = this.controller;
    if (c !== undefined) {
      this.layerList = liveLayers(c.canvas.layers);
      // Pages added, moved or resized, or the page flow switched (PAG-09).
      const horizontal = c.canvas.pageFlow() === 'horizontal';
      const switched = horizontal !== this.horizontal;
      this.horizontal = horizontal;
      this.ensureFlow();
      if (switched) {
        this.fitPage(true);
      }
    }
    this.redrawAll();
  }

  onToolChange(): void {
    this.pasteAt = [];
    // A finger held for the old tool lets go: the chip never shows the old tool's behavior (PEN-31).
    if (this.touches.letGoHeldFinger(Date.now()) || this.modifierFinger >= 0) {
      this.endModifier();
    }
    // Switching tools finishes a point-by-point shape at its last point (PEN-33 T10).
    this.input?.syncPointShape(this.tool);
    if (this.tool !== 'lasso') {
      this.input?.clearSelection();
    }
  }

  /**
   * A held loop selected what it holds (PEN-35). The hold-to-shape snap has no haptic on HarmonyOS, so
   * neither has this; the first three times (on this device) a toast says how it works (T15).
   */
  private circleSelected(): void {
    const shown = CanvasPrefs.num('circleTipsShown', 0);
    if (!circleTipDue(DeviceSettings.tips.on(), shown)) {
      return;
    }
    CanvasPrefs.set('circleTipsShown', shown + 1);
    this.onToast(this.viewW < PHONE_MAX_VP ? $r('app.string.circle_tip_phone') : $r('app.string.circle_tip'));
  }

  private selectionChanged(): void {
    const input = this.input;
    this.selectionCount = input === undefined ? 0 : input.selection.strokes.length + input.selection.objects.length;
    this.placeCountTag();
    this.redrawWet();
    this.onStateChanged();
  }

  private showToast(key: CanvasToast, arg: string): void {
    switch (key) {
      case 'layerBlocked':
        this.onToast($r('app.string.canvas_toast_layer_blocked'));
        break;
      case 'pageLocked':
        this.onToast($r('app.string.canvas_toast_page_locked'));
        break;
      case 'scribbled':
        this.onToast($r('app.string.canvas_toast_scribbled'));
        break;
      case 'measured':
        this.onToast(arg);
        break;
      case 'nothingToMeasure':
        this.onToast($r('app.string.canvas_toast_nothing_to_measure'));
        break;
      case 'lockedSkipped':
        this.onToast($r('app.string.canvas_toast_locked_skipped', Number(arg)));
        break;
      case 'pointsThinned':
        this.onToast($r('app.string.canvas_toast_points_thinned'));
        break;
      default:
        break;
    }
  }

  // View

  private isBoard(): boolean {
    return this.controller !== undefined && this.controller.canvas.pageKind === 'whiteboard';
  }

  /** Fit the page width to the view (PEN-05 "zoom back to page width"). */
  private fitPage(reset: boolean): void {
    if (this.viewW <= 0 || this.viewH <= 0) {
      return;
    }
    if (this.isBoard()) {
      if (reset) {
        this.fitContent();
      }
      return;
    }
    const zoom = reset ? 1 : this.viewScale / this.fitScale;
    this.updateFitScales();
    const fit = this.fitScale;
    this.viewScale = fit * (Number.isFinite(zoom) && zoom > 0 ? zoom : 1);
    if (reset) {
      this.ox = (this.viewW - this.shownW * this.viewScale) / 2;
      // A page opens from its top; in the horizontal flow it rests centred, the whole page in view.
      this.oy = this.horizontal ? (this.viewH - this.shownH * this.viewScale) / 2 : PAGE_MARGIN_VP;
    }
    this.clampView();
  }

  /** Page width, and the zoom pages open at: page width, or the whole page in the horizontal flow. */
  private updateFitScales(): void {
    const width = Math.max(0.05, (this.viewW - 2 * PAGE_MARGIN_VP) / this.shownW);
    const whole = Math.max(0.05, Math.min(width, (this.viewH - 2 * PAGE_MARGIN_VP) / this.shownH));
    this.pageWidthScale = width;
    this.fitScale = this.horizontal ? whole : width;
  }

  /** The zoom limits: of page width, with the whole page within reach in the horizontal flow. */
  private zoomLimits(): TouchZoomLimits {
    return this.touches.zoomLimits(this.pageWidthScale, this.horizontal && !this.isBoard() ? this.fitScale : null);
  }

  /** Whiteboard: fit everything on it, or 100 % at the origin when it is empty (PAG-14). */
  private fitContent(): void {
    const c = this.controller;
    const b = c?.canvas.contentBounds();
    this.fitScale = 1;
    this.pageWidthScale = 1;
    if (b === undefined || b.width <= 0 || b.height <= 0) {
      this.viewScale = 1;
      this.ox = PAGE_MARGIN_VP;
      this.oy = PAGE_MARGIN_VP;
      return;
    }
    const k = Math.min((this.viewW - 4 * PAGE_MARGIN_VP) / b.width, (this.viewH - 4 * PAGE_MARGIN_VP) / b.height);
    // 10 % to 800 %: the core's whiteboard limits.
    this.touches.setWhiteboard(true);
    const limits = this.touches.zoomLimits(1, null);
    this.viewScale = Math.max(limits.min, Math.min(limits.max, k));
    this.ox = (this.viewW - b.width * this.viewScale) / 2 - b.x * this.viewScale;
    this.oy = (this.viewH - b.height * this.viewScale) / 2 - b.y * this.viewScale;
  }

  /**
   * Keeps the pages in view: centered when narrower than the view, never dragged off. In a page flow
   * the bounds are the whole flow, so the view scrolls on to the pages around the open one.
   */
  private clampView(): void {
    if (this.isBoard()) {
      return;
    }
    const flow = this.flow;
    const live = this.liveSlot();
    if (flow !== undefined && live !== undefined) {
      const k = this.viewScale;
      this.ox -= live.x * k;
      this.oy -= live.y * k;
      // In the horizontal flow the first and last page can rest centred too.
      const pad = this.horizontal ? Math.max(PAGE_MARGIN_VP, (this.viewW - live.width * k) / 2) : PAGE_MARGIN_VP;
      this.clampBox(flow.width() * k, flow.height() * k, pad);
      this.ox += live.x * k;
      this.oy += live.y * k;
      return;
    }
    this.clampBox(this.shownW * this.viewScale, this.shownH * this.viewScale, PAGE_MARGIN_VP);
  }

  /** Clamps ox, oy for content w by h vp at ox, oy, with padX vp of room left and right. */
  private clampBox(w: number, h: number, padX: number): void {
    if (w + 2 * padX <= this.viewW) {
      this.ox = (this.viewW - w) / 2;
    } else {
      this.ox = Math.min(padX, Math.max(this.viewW - w - padX, this.ox));
    }
    if (h + 2 * PAGE_MARGIN_VP <= this.viewH) {
      this.oy = Math.min(Math.max(this.oy, PAGE_MARGIN_VP), this.viewH - h - PAGE_MARGIN_VP);
    } else {
      this.oy = Math.min(PAGE_MARGIN_VP, Math.max(this.viewH - h - PAGE_MARGIN_VP, this.oy));
    }
  }

  // M9: drag and drop between the sides of a split view

  private startSelectionDrag(event: DragEvent): DragItemInfo {
    const input = this.input;
    const session = this.controller?.canvas;
    const info: DragItemInfo = { extraInfo: 'selection' };
    if (input === undefined || session === undefined || !input.hasSelection()) {
      return info;
    }
    const fragment = session.copy(input.selection);
    if (fragment.length === 0) {
      return info;
    }
    PaneDrag.sourceId = this.dropId;
    event.setData(selectionDragData(fragment, session.fragmentSvg(fragment), getContext(this).cacheDir));
    return info;
  }

  /**
   * Something dropped on the page: a lasso selection from another page is pasted with its top
   * left corner at the drop point, an image becomes an image object, text becomes a text box.
   */
  private dropHere(event: DragEvent): void {
    const content = readDrop(event);
    const at = dropPoint(event, this.getUIContext(), this.dropId);
    const session = this.controller?.canvas;
    if (content.isEmpty() || at === undefined || session === undefined || !session.available) {
      event.setResult(DragResult.DROP_DISABLED);
      return;
    }
    const p = this.toPage(at[0], at[1]);
    if (content.inkj.length > 0) {
      if (PaneDrag.sourceId === this.dropId) {
        // Back on its own page: moving is the lasso's job.
        event.setResult(DragResult.DRAG_CANCELED);
        return;
      }
      const sel = selectionOfChange(session.paste(content.inkj, p.x, p.y));
      if (selectionSize(sel) > 0) {
        this.input?.setSelection(sel);
      }
    } else if (content.images.length > 0) {
      encodeImage(content.images[0], this.settings.optimizeImages).then((picked: PickedImage | undefined) => {
        if (picked === undefined) {
          return;
        }
        const src = session.addAsset(picked.bytes, picked.ext);
        if (src.length === 0) {
          this.onToast($r('app.string.toast_failed'));
          return;
        }
        const size = imageSize(picked.width, picked.height, this.pageW);
        session.addObject(newImage(src, p.x - size[0] / 2, p.y - size[1] / 2, size[0], size[1], ''));
      }).catch(() => {
        this.onToast($r('app.string.toast_failed'));
      });
    } else {
      session.addObject(newTextWith(p.x, p.y, DROP_TEXT_W, content.text));
    }
    event.setResult(DragResult.DRAG_SUCCESSFUL);
  }

  /** A tap on a video frame plays it in place or stops it; `fromMs` >= 0 plays it from there (PAG-27). */
  private toggleVideo(o: CanvasObject, fromMs: number): void {
    if (this.playingVideo === o.id && fromMs < 0) {
      this.stopVideo();
      return;
    }
    if (this.playingVideo === o.id && this.playback !== undefined) {
      this.playback.playFrom(fromMs);
      return;
    }
    this.playback = new PagePlayback(new SystemVideoPlayer(this.videoController), fromMs, () => this.videoFailed());
    this.playingVideo = o.id;
  }

  private stopVideo(): void {
    this.playingVideo = '';
    this.playback = undefined;
    this.controller?.canvas.setVideoPlaying(null, 0);
  }

  /** The video can't play (a damaged or unsupported file): said once, and the frame shows again. */
  private videoFailed(): void {
    this.onToast($r('app.string.m12_video_cannot_play'));
    this.stopVideo();
  }

  /** The app went to the background: the video playing in place pauses. */
  private leftTheApp(): void {
    this.playback?.leave();
  }

  /** The player over a video frame: its own shape, turned with the page (#476 on Android). */
  private videoFrameOf(o: CanvasObject): VideoScreenFrame {
    return videoScreenFrame(objectRect(o), this.turn, this.viewScale, this.ox, this.oy);
  }

  /** The video playing in place over its frame: the system's controls; never starts by itself (UI-23). */
  @Builder
  videoPlayer() {
    if (this.controller !== undefined) {
      this.videoPlayerFor(this.controller.canvas.objects.find((o: CanvasObject) => o.id === this.playingVideo))
    }
  }

  @Builder
  videoPlayerFor(o: CanvasObject | undefined) {
    if (o !== undefined) {
      Video({
        src: 'file://' + (this.controller?.canvas.assetPath(PageVideo.of(o)?.src ?? '') ?? ''),
        controller: this.videoController
      })
        // PagePlayback starts it once it is prepared, from the time asked for.
        .autoPlay(false)
        .controls(true)
        .objectFit(ImageFit.Contain)
        .position({ x: this.videoFrameOf(o).x, y: this.videoFrameOf(o).y })
        .width(this.videoFrameOf(o).width)
        .height(this.videoFrameOf(o).height)
        .rotate({ angle: this.videoFrameOf(o).angle })
        .id('videoPlayer')
        .onPrepared(() => this.playback?.prepared())
        .onStart(() => this.playback?.started())
        .onUpdate((e: PlaybackInfo) => {
          // Where the video is: ink written meanwhile is tied to that time.
          this.controller?.canvas.setVideoPlaying(this.playingVideo, e.time * 1000);
        })
        .onPause(() => {
          this.playback?.paused();
          this.controller?.canvas.setVideoPlaying(null, 0);
        })
        .onFinish(() => {
          this.playback?.paused();
          this.controller?.canvas.setVideoPlaying(null, 0);
        })
        .onError(() => this.playback?.failed())
    }
  }

  /** A view point on the page, back through the page's turn (PAG-28). */
  private toPage(x: number, y: number): ScreenPoint {
    const shown: ScreenPoint = { x: (x - this.ox) / this.viewScale, y: (y - this.oy) / this.viewScale };
    if (!this.turn.isTurned()) {
      return shown;
    }
    const p = this.turn.pagePoint(shown.x, shown.y);
    return { x: p.x, y: p.y };
  }

  /** The view transform of the page: zoom and scroll, then the page's turn. */
  private setPageTransform(ctx: CanvasRenderingContext2D): void {
    ctx.setTransform(this.viewScale, 0, 0, this.viewScale, this.ox, this.oy);
    if (this.turn.isTurned()) {
      const m = this.turn.toView();
      ctx.transform(m.a, m.b, m.c, m.d, m.tx, m.ty);
    }
  }

  private viewRectOf(r: Rect): Rect {
    const corners = [[r.x, r.y], [r.x + r.width, r.y], [r.x, r.y + r.height], [r.x + r.width, r.y + r.height]]
      .map((c: number[]) => this.turn.viewPoint(c[0], c[1]));
    const xs = corners.map((c: TurnPoint) => c.x);
    const ys = corners.map((c: TurnPoint) => c.y);
    const x0 = Math.min(...xs);
    const y0 = Math.min(...ys);
    return { x: x0 * this.viewScale + this.ox, y: y0 * this.viewScale + this.oy,
      width: (Math.max(...xs) - x0) * this.viewScale, height: (Math.max(...ys) - y0) * this.viewScale };
  }

  /** The visible part of the page, in pt. */
  private visibleRect(): Rect {
    const corners = [this.toPage(0, 0), this.toPage(this.viewW, 0), this.toPage(0, this.viewH),
      this.toPage(this.viewW, this.viewH)];
    const xs = corners.map((c: ScreenPoint) => c.x);
    const ys = corners.map((c: ScreenPoint) => c.y);
    const x0 = Math.min(...xs);
    const y0 = Math.min(...ys);
    return { x: x0, y: y0, width: Math.max(...xs) - x0, height: Math.max(...ys) - y0 };
  }

  // Drawing

  private redrawAll(): void {
    this.placeFlow();
    this.redrawDry();
    this.redrawPeers();
    this.redrawWet();
    // Follow (SYN-26): who follows this person sees the same part of the page.
    CollabCenter.viewport(viewportOf(this.viewScale, this.ox, this.oy, this.viewW, this.viewH));
  }

  /** The view of the person followed was applied for this; set again only when it changes. */
  private followKey: string = '';

  /** While following: the part of this page the other person sees. */
  private applyFollow(): void {
    const t = CollabCenter.followTarget();
    if (t === null || t.page !== this.shownPageId || t.viewport === null) {
      this.followKey = '';
      return;
    }
    const r = t.viewport;
    const key = `${r.x}|${r.y}|${r.width}|${r.height}|${this.viewW}|${this.viewH}`;
    const v = followView(r, this.viewW, this.viewH);
    if (key === this.followKey || v === null) {
      return;
    }
    this.followKey = key;
    this.viewScale = v.scale;
    this.ox = v.offsetX;
    this.oy = v.offsetY;
    this.clampView();
    this.redrawDry();
    this.redrawWet();
  }

  /** "Show authors": each stroke whose author is known, again in that person's color. */
  private drawAuthors(ctx: CanvasRenderingContext2D): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    const colors = CollabCenter.strokeAuthorColors(this.shownPageId, this.revision);
    if (colors.size === 0) {
      return;
    }
    this.setPageTransform(ctx);
    for (const s of c.strokes) {
      const argb = colors.get(s.id);
      if (argb === undefined || s.outline.length < 6) {
        continue;
      }
      ctx.fillStyle = argbCss(argb);
      ctx.fill(outlinePath(s.outline));
    }
  }

  /** Other people on this page (M8): strokes in progress, semi-transparent, and their pen. */
  redrawPeers(): void {
    if (!this.peerReady || this.viewW <= 0) {
      return;
    }
    const ctx = this.peerLayer;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    if (this.shownPageId.length === 0) {
      return;
    }
    this.applyFollow();
    this.drawAuthors(ctx);
    if (this.replayDot.length === 2) {
      this.setPageTransform(ctx);
      const k = 1 / this.viewScale;
      ctx.fillStyle = this.c().accent;
      ctx.beginPath();
      ctx.arc(this.replayDot[0], this.replayDot[1], 5 * k, 0, Math.PI * 2);
      ctx.fill();
      ctx.strokeStyle = this.c().onAccent;
      ctx.lineWidth = 2 * k;
      ctx.stroke();
      ctx.setTransform(1, 0, 0, 1, 0, 0);
    }
    const peers = CollabCenter.peers().filter((p: Peer) => p.page === this.shownPageId);
    if (peers.length === 0) {
      return;
    }
    this.setPageTransform(ctx);
    const k = 1 / this.viewScale;
    for (const p of peers) {
      const stroke = p.stroke;
      if (stroke !== null && stroke.points.length >= 3) {
        const pts = stroke.points;
        ctx.strokeStyle = argbCss(stroke.color, PEER_STROKE_ALPHA);
        ctx.lineWidth = Math.max(stroke.width, k);
        ctx.lineCap = 'round';
        ctx.lineJoin = 'round';
        ctx.beginPath();
        ctx.moveTo(pts[0], pts[1]);
        for (let i = 3; i + 1 < pts.length; i += 3) {
          ctx.lineTo(pts[i], pts[i + 1]);
        }
        if (pts.length < 6) {
          // A single sample: a dot.
          ctx.lineTo(pts[0] + 0.01, pts[1]);
        }
        ctx.stroke();
      }
      const at = p.pointer;
      if (at !== null) {
        ctx.fillStyle = argbCss(p.color);
        ctx.beginPath();
        ctx.arc(at.x, at.y, PEER_DOT_VP * k, 0, Math.PI * 2);
        ctx.fill();
        ctx.strokeStyle = onPeerColor(p.color);
        ctx.lineWidth = 2 * k;
        ctx.stroke();
        this.peerLabel(ctx, p.name, p.color, at.x + (PEER_DOT_VP + 4) * k, at.y - (PEER_DOT_VP + 4) * k);
      }
    }
  }

  /** The name next to another person's pen, on their color. */
  private peerLabel(ctx: CanvasRenderingContext2D, text: string, color: number, x: number, y: number): void {
    if (text.length === 0) {
      return;
    }
    const k = 1 / this.viewScale;
    ctx.font = `${12 * k}px sans-serif`;
    const w = ctx.measureText(text).width + 12 * k;
    const h = 20 * k;
    ctx.fillStyle = argbCss(color);
    ctx.fillRect(x, y - h, w, h);
    ctx.fillStyle = onPeerColor(color);
    ctx.textAlign = 'left';
    ctx.fillText(text, x + 6 * k, y - 6 * k);
  }

  // M8: this device's pen for the others; the core rates what it sends, so every sample may go.

  private shareStrokeBegin(input: CanvasInput, p: InkPoint): void {
    CollabCenter.pointer(p.x, p.y, this.tool);
    if (input.mode !== 'ink') {
      return;
    }
    this.sharingStroke = true;
    CollabCenter.strokeBegin(rgbaToArgb(input.style.color), input.style.width);
    CollabCenter.strokePoints([p.x, p.y, p.pressure < 0 ? 0.5 : p.pressure]);
  }

  private shareStrokeMove(points: InkPoint[]): void {
    if (points.length === 0) {
      return;
    }
    const last = points[points.length - 1];
    CollabCenter.pointer(last.x, last.y, this.tool);
    if (!this.sharingStroke) {
      return;
    }
    const flat: number[] = [];
    for (const p of points) {
      flat.push(p.x, p.y, p.pressure < 0 ? 0.5 : p.pressure);
    }
    CollabCenter.strokePoints(flat);
  }

  private shareStrokeEnd(): void {
    if (this.sharingStroke) {
      this.sharingStroke = false;
      CollabCenter.strokeEnd();
    }
    CollabCenter.clearPointer();
  }

  private env(): RenderEnv {
    const env = new RenderEnv(this.paint(), this.c());
    env.scale = this.viewScale;
    env.paths = this.paths;
    env.grains = this.grains;
    // Watercolor (PEN-34): the core's paint per stroke, asked for when its image is made.
    const dark = isDarkPage(this.paint().page);
    const eInk = DisplaySettings.eink();
    env.watercolors = this.watercolors;
    env.watercolorTile = watercolorTile();
    env.watercolorCellPt = watercolorTileCellPt();
    env.watercolorDensity = watercolorDensity(this.viewScale, vp2px(1));
    env.watercolorSurface = `${dark ? 'dark' : 'light'}${eInk ? '-eink' : ''}`;
    const made = `${env.watercolorSurface}|${env.watercolorDensity}`;
    if (made !== this.watercolorsMade) {
      // Another page color, screen or zoom step: the images are made again as strokes are drawn.
      this.watercolors.clear();
      this.watercolorsMade = made;
    }
    env.watercolorPaint = (s: StrokeViewM4) => this.controller?.canvas.watercolorPaint(s.id, dark, eInk);
    const c = this.controller;
    if (c !== undefined) {
      env.layers = c.canvas.layers;
    }
    const input = this.input;
    if (input !== undefined) {
      env.hidden = input.hidden;
      env.tape = input.tape;
    }
    env.editing = this.editingId;
    if (this.replayActive && this.replayRec.length > 0 && c !== undefined && c.page !== undefined) {
      try {
        const items: ItemReplay[] = c.page.audioReplay(this.replayRec, this.replayMs, this.replaySettings);
        const map = new Map<string, ItemReplay>();
        for (const r of items) {
          map.set(r.id, r);
        }
        env.replay = map;
      } catch (e) {
        env.replay = new Map<string, ItemReplay>();
      }
    }
    if (this.strokeReplayOn) {
      const hidden = new Map<string, ItemReplay>();
      for (const id of this.strokeReplayHidden) {
        hidden.set(id, { id: id, visible: false, opacity: 1, highlight: 0, outline: false, points: null });
      }
      env.replay = hidden;
    }
    env.stamped = new Set<string>(this.stampedIds);
    env.drawImage = (ctx: CanvasRenderingContext2D, src: string, x: number, y: number, w: number, h: number,
      crop: number[]): boolean => this.drawImage(ctx, src, x, y, w, h, crop);
    env.unknownLabel = this.unknownLabel;
    return env;
  }

  onStrokeReplay(): void {
    this.redrawDry();
  }

  private redrawDry(): void {
    if (!this.dryReady || this.viewW <= 0) {
      return;
    }
    const ctx = this.dry;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    const c = this.controller;
    if (c === undefined || c.currentPage === undefined) {
      return;
    }
    const paint = this.paint();
    const env = this.env();
    const hair = env.hair();
    const board = this.isBoard();
    if (board) {
      ctx.fillStyle = paint.page;
      ctx.fillRect(0, 0, this.viewW, this.viewH);
    }
    this.setPageTransform(ctx);
    if (!board) {
      // Paper with a hairline edge.
      ctx.fillStyle = paint.page;
      ctx.fillRect(0, 0, this.pageW, this.pageH);
      ctx.strokeStyle = paint.edge;
      ctx.lineWidth = hair;
      ctx.strokeRect(0, 0, this.pageW, this.pageH);
      ctx.save();
      ctx.beginPath();
      ctx.rect(0, 0, this.pageW, this.pageH);
      ctx.clip();
      drawTemplate(ctx, this.template, this.pageW, this.pageH, paint.templateLine, hair,
        this.controller?.direction === 'rtl');
    } else {
      ctx.save();
      const v = this.visibleRect();
      drawTemplate(ctx, this.template === 'blank' ? 'dotted' : this.template, v.x + v.width, v.y + v.height,
        paint.templateLine, hair);
    }
    const art = this.art;
    if (art !== undefined) {
      drawTemplateArt(ctx, art, env, env.fontFamily);
    }
    const strokes = c.strokes.map((s: StrokeView) => s as StrokeViewM4);
    const items = drawOrder(strokes, c.canvas.objects, c.canvas.layers);
    const tapeFrom = tapeStart(items);
    drawItems(ctx, items.slice(0, tapeFrom), env);
    // The words a search hit found on this page (AUD-14).
    drawSearchMarks(ctx, c.currentPage?.id ?? '', hair);
    // Live math answers and highlights (AUD-21): drawn, never written into the page, and under the
    // tape, so a closed strip covers an answer too (Ali's beta notes 2026-11-27).
    this.drawLiveMath(ctx);
    if (tapeFrom < items.length) {
      drawItems(ctx, items.slice(tapeFrom), env);
    }
    ctx.restore();
    this.dropStalePaths(strokes);
  }

  private dropStalePaths(strokes: StrokeViewM4[]): void {
    const live = new Set<string>();
    strokes.forEach((s: StrokeViewM4) => live.add(s.id));
    const stale: string[] = [];
    this.paths.forEach((_: Path2D, id: string) => {
      if (!live.has(id)) {
        stale.push(id);
      }
    });
    stale.forEach((id: string) => this.paths.delete(id));
    const staleGrains: string[] = [];
    this.grains.forEach((_: GrainImage, key: string) => {
      if (!live.has(key.substring(0, key.indexOf('|')))) {
        staleGrains.push(key);
      }
    });
    staleGrains.forEach((key: string) => this.grains.delete(key));
    const staleWatercolors: string[] = [];
    this.watercolors.forEach((_: WatercolorImage, key: string) => {
      if (!live.has(key.substring(0, key.indexOf('|')))) {
        staleWatercolors.push(key);
      }
    });
    staleWatercolors.forEach((key: string) => this.watercolors.delete(key));
  }

  /** Draws a decoded image, or starts decoding it and draws nothing yet. */
  private drawImage(ctx: CanvasRenderingContext2D, src: string, x: number, y: number, w: number, h: number,
    crop: number[]): boolean {
    const pm = this.images.get(src);
    if (pm === undefined) {
      this.images.set(src, null);
      this.decode(src);
      return false;
    }
    if (pm === null) {
      return false;
    }
    if (crop.length === 4) {
      // The crop is in fractions of the image (ink-format.md).
      const size = pm.getImageInfoSync().size;
      ctx.drawImage(pm, crop[0] * size.width, crop[1] * size.height, crop[2] * size.width, crop[3] * size.height,
        x, y, w, h);
    } else {
      ctx.drawImage(pm, x, y, w, h);
    }
    return true;
  }

  private decode(src: string): void {
    const c = this.controller;
    const path = c === undefined ? '' : c.canvas.assetPath(src);
    if (path.length === 0) {
      return;
    }
    try {
      const source = image.createImageSource(path);
      source.createPixelMap().then((pm: image.PixelMap) => {
        this.images.set(src, pm);
        source.release();
        this.redrawDry();
      }).catch(() => {
        source.release();
        // Not there (yet): a picture placed on another device arrives with sync, so the
        // next draw looks again.
        this.images.delete(src);
      });
    } catch (e) {
      // The box shows the alt text instead, until a later draw finds the file.
      this.images.delete(src);
    }
  }

  private redrawWet(): void {
    if (!this.wetReady || this.viewW <= 0) {
      return;
    }
    const ctx = this.wet;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    this.setPageTransform(ctx);
    const input = this.input;
    if (input === undefined) {
      if (this.wetInkShown) {
        this.clearWetLayers();
      }
      return;
    }
    const colors = this.c();
    const hair = 1 / this.viewScale;
    this.wetInkDrawn = false;
    this.drawMirrorAxis(ctx, colors, hair);
    switch (input.mode) {
      case 'ink':
      case 'panel':
        this.drawLiveInk(ctx, input);
        break;
      case 'erase':
        this.drawEraserTrail(ctx, input, colors, hair);
        break;
      case 'lasso':
        this.drawLasso(ctx, input, colors, hair);
        break;
      case 'drag':
        this.drawDragPreview(ctx, input);
        break;
      case 'shapeHandle':
        this.drawShapeHandleDrag(ctx, input);
        break;
      case 'connector':
        this.drawConnectorPreview(ctx, input, colors, hair);
        break;
      case 'space':
        this.drawSpacePreview(ctx, input, colors, hair);
        break;
      default:
        break;
    }
    if (this.wetInkShown && !this.wetInkDrawn) {
      this.clearWetLayers();
    }
    this.drawPointShape(ctx, input, colors, hair);
    this.drawLaser(ctx, input);
    this.drawCardMarks(ctx, hair);
    this.drawZoomFrame(ctx, hair);
    this.drawFindMarks(ctx, hair);
    this.drawSelectionBox(ctx, input, colors, hair);
    this.drawRuler(ctx, colors, hair);
  }

  private drawLiveInk(ctx: CanvasRenderingContext2D, input: CanvasInput): void {
    const style = input.style;
    const fit = input.fit;
    const paint = this.paint();
    if (input.fill !== undefined && input.fillOutline.length >= 6) {
      // The wet fill, with a dashed ring at the pen tip that shows the brush (PEN-32, fill A1).
      ctx.save();
      ctx.globalAlpha = 0.45;
      ctx.fillStyle = inkDisplayColor(style.color, 1, 'highlighter', paint, this.c());
      ctx.fill(ringsPath(input.fillOutline), 'nonzero');
      ctx.restore();
      const last = input.points[input.points.length - 1];
      if (last !== undefined) {
        ctx.save();
        ctx.strokeStyle = this.c().accent;
        ctx.lineWidth = 1.5 / this.viewScale;
        ctx.setLineDash([4 / this.viewScale, 4 / this.viewScale]);
        ctx.beginPath();
        ctx.arc(last.x, last.y, style.width / 2, 0, Math.PI * 2);
        ctx.stroke();
        ctx.restore();
      }
      return;
    }
    if (fit !== undefined) {
      // The snapped shape replaces the ink while the pen stays down.
      const fill = style.fill;
      if (fill !== undefined && fill !== null && fit.outline.length >= 6) {
        ctx.fillStyle = inkDisplayColor(fill, 1, 'fill', paint, this.c());
        ctx.fill(outlinePath(fit.outline));
      }
      ctx.strokeStyle = inkDisplayColor(style.color, 1, style.tool, paint, this.c());
      ctx.lineWidth = Math.max(style.width, 1 / this.viewScale);
      ctx.lineJoin = 'round';
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(fit.outline[0], fit.outline[1]);
      for (let i = 2; i + 1 < fit.outline.length; i += 2) {
        ctx.lineTo(fit.outline[i], fit.outline[i + 1]);
      }
      ctx.stroke();
      return;
    }
    const pts = input.livePoints();
    if (pts.length === 0) {
      return;
    }
    if (style.tool === 'tape') {
      const a = pts[0];
      const b = pts[pts.length - 1];
      ctx.strokeStyle = tapeBandColor(style.color);
      ctx.lineWidth = style.width;
      ctx.lineCap = 'butt';
      ctx.beginPath();
      ctx.moveTo(a.x, a.y);
      if (pts.length > 2) {
        for (const p of pts) {
          ctx.lineTo(p.x, p.y);
        }
      } else {
        ctx.lineTo(b.x + 0.01, b.y);
      }
      ctx.stroke();
      return;
    }
    const mirrored = input.mirroredPoints();
    if (this.settings.coreWetInk && mirrored.length === 0 && input.straightFrom < 0 &&
      this.settings.ruler === undefined && this.inkLayersReady >= 2) {
      // Only this event's new points go to the core, and only its new piece and the live end are
      // drawn: each event costs the same however long the stroke is (#190, #182).
      const draw = this.wetDraw({ tool: style.tool as PenTool, color: style.color, width: style.width }, pts);
      this.drawWetLayers(draw, inkDisplayColor(style.color, 1, style.tool, paint, this.c()), this.liveOpacity(style.tool));
      return;
    }
    this.liveStroke = null;
    const all: InkPoint[][] = [pts].concat(mirrored);
    for (const list of all) {
      const tail = list === pts ? predictTail(list) : undefined;
      const withTail = tail === undefined ? list : list.concat([tail]);
      const outline = strokeOutline({ tool: style.tool as PenTool, color: style.color, width: style.width }, withTail);
      ctx.fillStyle = inkDisplayColor(style.color, this.liveOpacity(style.tool), style.tool, paint, this.c());
      ctx.fill(outlinePath(outline));
    }
  }

  /** The core's wet stroke of the stroke in progress (#182); null when none is started. */
  private liveStroke: LiveStroke | null = null;
  /** The stroke it belongs to, by its first point, and how many of its points it has. */
  private liveFirst: InkPoint | null = null;
  private liveSent: number = 0;
  private wetLayer: WetLayer = new WetLayer();

  /** What this event draws: only the points since the last event go to the core. */
  private wetDraw(style: StrokeStyle, pts: InkPoint[]): WetDraw {
    if (this.liveStroke === null || this.liveFirst !== pts[0] || this.liveSent > pts.length) {
      this.liveStroke = wetStroke(style);
      this.liveFirst = pts[0];
      this.liveSent = 0;
      this.wetLayer.reset();
    }
    const tail = predictTail(pts);
    const update = this.liveStroke.add(pts.slice(this.liveSent), tail === undefined ? [] : [tail]);
    this.liveSent = pts.length;
    const turn = this.turn.isTurned() ? this.turn.toView() : undefined;
    const view = `${this.viewScale}:${this.ox}:${this.oy}:${turn === undefined ? '' : `${turn.a},${turn.b}`}`;
    return this.wetLayer.apply(update.restart, update.piece, update.live, view);
  }

  /** Adds this event's piece to the pieces layer and draws the live end alone on its layer. */
  private drawWetLayers(d: WetDraw, color: string, opacity: number): void {
    const pieces = this.inkPieces;
    if (d.clear) {
      pieces.setTransform(1, 0, 0, 1, 0, 0);
      pieces.clearRect(0, 0, this.viewW, this.viewH);
    }
    if (d.pieces.length > 0) {
      this.setPageTransform(pieces);
      pieces.fillStyle = color;
      for (const p of d.pieces) {
        pieces.fill(outlinePath(p));
      }
    }
    const live = this.inkLive;
    live.setTransform(1, 0, 0, 1, 0, 0);
    live.clearRect(0, 0, this.viewW, this.viewH);
    if (d.live.length > 0) {
      this.setPageTransform(live);
      live.fillStyle = color;
      live.fill(outlinePath(d.live));
    }
    if (this.wetInkOpacity !== opacity) {
      this.wetInkOpacity = opacity;
    }
    this.wetInkShown = true;
    this.wetInkDrawn = true;
  }

  /** The stroke ended or is drawn another way: the wet layers go blank. */
  private clearWetLayers(): void {
    for (const layer of [this.inkPieces, this.inkLive]) {
      layer.setTransform(1, 0, 0, 1, 0, 0);
      layer.clearRect(0, 0, this.viewW, this.viewH);
    }
    this.wetInkShown = false;
    this.liveStroke = null;
    this.liveFirst = null;
    this.wetLayer.reset();
  }

  private liveOpacity(tool: string): number {
    if (tool === 'highlighter') {
      return 0.35;
    }
    if (tool === 'watercolor') {
      // While the pen is down a watercolor stroke is its plain see-through body (PEN-34 T6).
      return WATERCOLOR_WET_OPACITY;
    }
    return tool === 'pencil' ? 0.9 : 1;
  }

  private drawEraserTrail(ctx: CanvasRenderingContext2D, input: CanvasInput, colors: ThemeColors,
    hair: number): void {
    const pts = input.points;
    const n = pts.length;
    if (n === 0) {
      return;
    }
    const r = this.eraserRadius;
    if (this.eraserPartial) {
      // Preview the cut by painting the trail in the paper color; the core decides on pen-up.
      ctx.strokeStyle = this.paint().page;
      ctx.lineWidth = r * 2;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      ctx.moveTo(pts[0].x, pts[0].y);
      for (let i = 1; i < n; i++) {
        ctx.lineTo(pts[i].x, pts[i].y);
      }
      if (n === 1) {
        ctx.lineTo(pts[0].x + 0.01, pts[0].y);
      }
      ctx.stroke();
    }
    const last = pts[n - 1];
    ctx.strokeStyle = colors.outlineStrong;
    ctx.lineWidth = hair;
    ctx.beginPath();
    ctx.arc(last.x, last.y, r, 0, Math.PI * 2);
    ctx.stroke();
  }

  private drawLasso(ctx: CanvasRenderingContext2D, input: CanvasInput, colors: ThemeColors, hair: number): void {
    ctx.strokeStyle = colors.lasso;
    ctx.lineWidth = hair * 1.5;
    ctx.setLineDash([6 * hair, 4 * hair]);
    const r = input.lassoRect;
    if (r !== undefined) {
      ctx.strokeRect(r.x, r.y, r.width, r.height);
    } else if (input.lassoPoly.length >= 4) {
      const poly = input.lassoPoly;
      ctx.beginPath();
      ctx.moveTo(poly[0], poly[1]);
      for (let i = 2; i + 1 < poly.length; i += 2) {
        ctx.lineTo(poly[i], poly[i + 1]);
      }
      ctx.closePath();
      ctx.stroke();
    }
    ctx.setLineDash([]);
  }

  private drawDragPreview(ctx: CanvasRenderingContext2D, input: CanvasInput): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    const m = input.dragMatrix;
    const env = this.env();
    env.hidden = new Set<string>();
    ctx.save();
    ctx.transform(m.a, m.b, m.c, m.d, m.tx, m.ty);
    const strokes = c.strokesById(input.selection.strokes).map((s: StrokeView) => s as StrokeViewM4);
    const objects = c.canvas.objects.filter((o: CanvasObject) => input.selection.objects.indexOf(o.id) >= 0);
    drawItems(ctx, drawOrder(strokes, objects, c.canvas.layers), env);
    ctx.restore();
    if (input.handle === 'rotate' && input.box !== undefined) {
      const b = input.box;
      this.label(ctx, `${Math.round(input.rotationDeg)}°`, b.x + b.width / 2, b.y - ROTATE_GAP_VP * 2 / this.viewScale);
    }
  }

  /**
   * A selected shape's own handles (PEN-33 T11, T12): small accent dots inside the box, where they
   * sit on the page (the shape's coordinates moved by how far the stroke was moved).
   */
  private drawShapeHandles(ctx: CanvasRenderingContext2D, t: ShapeTarget, colors: ThemeColors, hair: number): void {
    const r = HANDLE_VP * 0.8 / this.viewScale;
    ctx.save();
    ctx.setLineDash([]);
    ctx.fillStyle = colors.accent;
    ctx.strokeStyle = colors.surfaceRaised;
    ctx.lineWidth = hair * 1.5;
    for (const h of t.handles) {
      ctx.beginPath();
      ctx.arc(h.x + t.dx, h.y + t.dy, r, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    }
    ctx.restore();
  }

  /** A handle drag: the shape as it will be, and the pie's share or the corner radius by the pen. */
  private drawShapeHandleDrag(ctx: CanvasRenderingContext2D, input: CanvasInput): void {
    const t = input.handleTarget;
    const c = this.controller;
    if (t === undefined || c === undefined) {
      return;
    }
    const drag = input.handleDrag;
    const view = c.strokesById([t.strokeId]).map((s: StrokeView) => s as StrokeViewM4);
    if (drag === undefined || view.length === 0) {
      // Not moved yet: the stroke as it is.
      if (view.length > 0) {
        const env = this.env();
        env.hidden = new Set<string>();
        drawItems(ctx, drawOrder(view, [], c.canvas.layers), env);
      }
      return;
    }
    const style = view[0].style;
    const outline = drag.fit.outline;
    ctx.save();
    ctx.translate(t.dx, t.dy);
    const fill = view[0].fillColor;
    if (fill !== undefined && fill !== null && outline.length >= 6) {
      ctx.fillStyle = inkDisplayColor(fill, 1, 'fill', this.paint(), this.c());
      ctx.fill(outlinePath(outline));
    }
    ctx.strokeStyle = inkDisplayColor(style.color, 1, style.tool, this.paint(), this.c());
    ctx.lineWidth = Math.max(style.width, 1 / this.viewScale);
    ctx.lineJoin = 'round';
    ctx.lineCap = 'round';
    ctx.beginPath();
    if (outline.length >= 2) {
      ctx.moveTo(outline[0], outline[1]);
      for (let i = 2; i + 1 < outline.length; i += 2) {
        ctx.lineTo(outline[i], outline[i + 1]);
      }
    }
    ctx.stroke();
    ctx.restore();
    const at = input.handlePenAt();
    const label = this.handleValueLabel(drag.valueKind, drag.value);
    if (label.length > 0 && at.length === 2) {
      this.label(ctx, label, at[0], at[1] - 36 / this.viewScale);
    }
  }

  /** "60 % · 40 %" for a pie, "Corner 40" for a corner; nothing for other handles. */
  private handleValueLabel(kind: string, value: number): string {
    if (kind === 'percent') {
      const sign = this.text($r('app.string.shape_percent_sign'));
      const v = Math.round(value);
      return `${v} ${sign} · ${100 - v} ${sign}`;
    }
    if (kind === 'cornerRadius') {
      try {
        return getContext(this).resourceManager.getStringSync($r('app.string.shape_corner').id, Math.round(value));
      } catch (e) {
        return `${Math.round(value)}`;
      }
    }
    return '';
  }

  /**
   * The polyline, closed polyline or curve being made (PEN-33 T10): the shape so far in the pen's
   * style, a dot on each point and a ring on the first one, which closes the shape when tapped.
   */
  private drawPointShape(ctx: CanvasRenderingContext2D, input: CanvasInput, colors: ThemeColors, hair: number): void {
    const pts = input.shapePoints;
    if (pts.length === 0) {
      return;
    }
    const style = input.pointShapeStyle();
    const fit = input.pointPreview();
    if (fit !== undefined && fit.outline.length >= 4) {
      ctx.strokeStyle = inkDisplayColor(style.color, 1, style.tool, this.paint(), colors);
      ctx.lineWidth = Math.max(style.width, 1 / this.viewScale);
      ctx.lineJoin = 'round';
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(fit.outline[0], fit.outline[1]);
      for (let i = 2; i + 1 < fit.outline.length; i += 2) {
        ctx.lineTo(fit.outline[i], fit.outline[i + 1]);
      }
      ctx.stroke();
    }
    const r = HANDLE_VP * 0.6 / this.viewScale;
    ctx.save();
    ctx.setLineDash([]);
    ctx.fillStyle = colors.accent;
    for (let i = 0; i + 1 < pts.length; i += 2) {
      ctx.beginPath();
      ctx.arc(pts[i], pts[i + 1], r, 0, Math.PI * 2);
      ctx.fill();
    }
    if (pts.length >= 6) {
      ctx.strokeStyle = colors.accent;
      ctx.lineWidth = hair * 1.5;
      ctx.beginPath();
      ctx.arc(pts[0], pts[1], r * 2.5, 0, Math.PI * 2);
      ctx.stroke();
    }
    ctx.restore();
  }

  /** A small card at the top right corner of the strokes of each flashcard made from this page. */
  /** Flow 5: the words find matched, boxed; the current match in the accent, the others quieter. */
  private drawFindMarks(ctx: CanvasRenderingContext2D, hair: number): void {
    const boxes = this.handle.findBoxes;
    if (boxes.length === 0) {
      return;
    }
    const colors = this.c();
    for (let i = 0; i < boxes.length; i++) {
      const b = boxes[i];
      const current = i < this.handle.findCurrent;
      const pad = 3 * hair;
      ctx.beginPath();
      ctx.rect(b.x - pad, b.y - pad, b.width + 2 * pad, b.height + 2 * pad);
      // The find marks the ink it hit in the highlighter yellow, drawn faint so the ink shows through.
      ctx.globalAlpha = current ? 0.25 : 0.15;
      ctx.fillStyle = Ink.hlYellow;
      ctx.fill();
      ctx.globalAlpha = 1;
      ctx.lineWidth = (current ? 2 : 1.2) * hair;
      ctx.strokeStyle = current ? colors.accent : colors.warning;
      ctx.stroke();
    }
  }

  /** The zoom window's frame (PEN-26): the 1.5 vp dashed box in lasso on its page-colored halo. */
  private drawZoomFrame(ctx: CanvasRenderingContext2D, hair: number): void {
    const f = this.zoomFrame;
    if (f.length !== 4) {
      return;
    }
    const look = InkZoomWindowLook.of(this.c());
    ctx.save();
    ctx.lineWidth = 4 * hair;
    ctx.strokeStyle = look.halo;
    ctx.strokeRect(f[0], f[1], f[2], f[3]);
    ctx.lineWidth = 1.5 * hair;
    ctx.setLineDash([5 * hair, 4 * hair]);
    ctx.strokeStyle = look.box;
    ctx.strokeRect(f[0], f[1], f[2], f[3]);
    // The corner handle that resizes it.
    ctx.setLineDash([]);
    ctx.beginPath();
    ctx.arc(f[0] + f[2], f[1] + f[3], 6 * hair, 0, 2 * Math.PI);
    ctx.fillStyle = look.halo;
    ctx.fill();
    ctx.lineWidth = 1.5 * hair;
    ctx.strokeStyle = look.box;
    ctx.stroke();
    ctx.restore();
  }

  private drawCardMarks(ctx: CanvasRenderingContext2D, hair: number): void {
    const marks = this.handle.cardMarks;
    if (marks.length === 0) {
      return;
    }
    const w = 12 * hair;
    const h = 9 * hair;
    ctx.lineWidth = 1.2 * hair;
    // Card mark (group 7): its icon color as the edge, on its fill.
    const look = InkCardMarkLook.of(this.c());
    ctx.strokeStyle = look.icon;
    ctx.fillStyle = look.fill;
    for (const b of marks) {
      const x = b.x + b.width + 6 * hair;
      const y = b.y - 6 * hair;
      for (const d of [2 * hair, 0]) {
        ctx.beginPath();
        ctx.rect(x + d, y - d, w, h);
        ctx.fill();
        ctx.stroke();
      }
    }
  }

  private drawSelectionBox(ctx: CanvasRenderingContext2D, input: CanvasInput, colors: ThemeColors,
    hair: number): void {
    const box = input.box;
    if (box === undefined || !input.hasSelection()) {
      return;
    }
    const m = input.dragMatrix;
    // The corners go along with the drag, so a rotation shows as a turned box (A4).
    const corners: number[] = [];
    const pts: number[] = [box.x, box.y, box.x + box.width, box.y, box.x + box.width, box.y + box.height, box.x,
      box.y + box.height];
    for (let i = 0; i < pts.length; i += 2) {
      const p = applyAffine(m, pts[i], pts[i + 1]);
      corners.push(p[0], p[1]);
    }
    ctx.strokeStyle = colors.lasso;
    ctx.lineWidth = hair * 1.5;
    ctx.setLineDash([6 * hair, 4 * hair]);
    ctx.beginPath();
    ctx.moveTo(corners[0], corners[1]);
    for (let i = 2; i < corners.length; i += 2) {
      ctx.lineTo(corners[i], corners[i + 1]);
    }
    ctx.closePath();
    ctx.stroke();
    ctx.setLineDash([]);
    if (input.mode === 'drag' || input.mode === 'shapeHandle') {
      return;
    }
    const r = HANDLE_VP / this.viewScale;
    const target = input.shapeTarget();
    if (target !== undefined) {
      this.drawShapeHandles(ctx, target, colors, hair);
    }
    ctx.fillStyle = colors.surfaceRaised;
    for (const h of handlesOf(box, ROTATE_GAP_VP / this.viewScale)) {
      if (h.id === 'rotate') {
        ctx.beginPath();
        ctx.moveTo(box.x + box.width / 2, box.y);
        ctx.lineTo(h.x, h.y);
        ctx.stroke();
      }
      ctx.beginPath();
      ctx.arc(h.x, h.y, h.id === 'rotate' ? r * 1.2 : r, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
    }
  }

  private drawConnectorPreview(ctx: CanvasRenderingContext2D, input: CanvasInput, colors: ThemeColors,
    hair: number): void {
    if (input.connectorTo.length < 2) {
      return;
    }
    ctx.strokeStyle = colors.accent;
    ctx.lineWidth = hair * 2;
    ctx.setLineDash([5 * hair, 3 * hair]);
    ctx.beginPath();
    ctx.moveTo(Number(input.connectorFrom[1]), Number(input.connectorFrom[2]));
    ctx.lineTo(input.connectorTo[0], input.connectorTo[1]);
    ctx.stroke();
    ctx.setLineDash([]);
    const hit = input.anchorAt(input.connectorTo[0], input.connectorTo[1]);
    if (hit.length > 0) {
      ctx.fillStyle = colors.accent;
      ctx.beginPath();
      ctx.arc(Number(hit[2]), Number(hit[3]), HANDLE_VP / this.viewScale, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  private drawSpacePreview(ctx: CanvasRenderingContext2D, input: CanvasInput, colors: ThemeColors,
    hair: number): void {
    const y0 = input.spaceY0;
    const y1 = input.spaceY1;
    const left = this.isBoard() ? this.visibleRect().x : 0;
    const width = this.isBoard() ? this.visibleRect().width : this.pageW;
    ctx.fillStyle = y1 >= y0 ? 'rgba(0,104,122,0.10)' : 'rgba(186,26,26,0.10)';
    ctx.fillRect(left, Math.min(y0, y1), width, Math.abs(y1 - y0));
    ctx.strokeStyle = colors.accent;
    ctx.lineWidth = hair * 1.5;
    ctx.beginPath();
    ctx.moveTo(left, y0);
    ctx.lineTo(left + width, y0);
    ctx.stroke();
    const mm = Math.round(Math.abs(y1 - y0) / (72 / 25.4));
    this.label(ctx, `${y1 >= y0 ? '+' : '−'}${mm} mm`, left + width / 2, y1);
  }

  private drawLaser(ctx: CanvasRenderingContext2D, input: CanvasInput): void {
    const trail = input.laser;
    if (trail.points.length === 0) {
      return;
    }
    const now = Date.now();
    // Lighter on a dark page, by the page's own color: a white page in the dark theme keeps the color (T7).
    const color = laserColor(this.settings.laserColor, isDarkPage(this.paint().page));
    ctx.strokeStyle = color;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.lineWidth = 4 / this.viewScale;
    for (const piece of trail.segments()) {
      const a = piece[0];
      const b = piece[1];
      ctx.globalAlpha = trail.alpha(b, now);
      ctx.beginPath();
      ctx.moveTo(a.x, a.y);
      ctx.lineTo(b.x, b.y);
      ctx.stroke();
    }
    const last = trail.points[trail.points.length - 1];
    ctx.globalAlpha = trail.alpha(last, now);
    ctx.fillStyle = color;
    ctx.beginPath();
    ctx.arc(last.x, last.y, 6 / this.viewScale, 0, Math.PI * 2);
    ctx.fill();
    ctx.globalAlpha = 1;
  }

  private drawMirrorAxis(ctx: CanvasRenderingContext2D, colors: ThemeColors, hair: number): void {
    const axis = this.settings.mirror;
    if (axis === undefined) {
      return;
    }
    ctx.strokeStyle = colors.accent;
    ctx.lineWidth = hair;
    ctx.setLineDash([4 * hair, 4 * hair]);
    const a = axis.angleDeg * Math.PI / 180;
    const far = Math.max(this.pageW, this.pageH) * 2;
    if (axis.kind === 'vertical' || axis.kind === 'both') {
      ctx.beginPath();
      ctx.moveTo(axis.x + Math.sin(a) * far, axis.y - Math.cos(a) * far);
      ctx.lineTo(axis.x - Math.sin(a) * far, axis.y + Math.cos(a) * far);
      ctx.stroke();
    }
    if (axis.kind === 'horizontal' || axis.kind === 'both') {
      ctx.beginPath();
      ctx.moveTo(axis.x - Math.cos(a) * far, axis.y - Math.sin(a) * far);
      ctx.lineTo(axis.x + Math.cos(a) * far, axis.y + Math.sin(a) * far);
      ctx.stroke();
    }
    ctx.setLineDash([]);
  }

  /** The ruler, set square or protractor overlay with its ticks and angle (PEN-21). */
  /** The ruler's bounds on the view, [x, y, width, height], for its screen reader element. */
  private rulerBox(): number[] {
    const pose = this.settings.ruler;
    if (pose === undefined) {
      return [0, 0, 0, 0];
    }
    const corners = rulerOutline(pose);
    let l = Number.MAX_VALUE;
    let t = Number.MAX_VALUE;
    let r = -Number.MAX_VALUE;
    let b = -Number.MAX_VALUE;
    for (let i = 0; i + 1 < corners.length; i += 2) {
      const v = this.toScreen(corners[i], corners[i + 1]);
      const x = v.x;
      const y = v.y;
      l = Math.min(l, x);
      r = Math.max(r, x);
      t = Math.min(t, y);
      b = Math.max(b, y);
    }
    // The part on the view: the ruler reaches past its edges.
    l = Math.max(l, 0);
    t = Math.max(t, 0);
    r = Math.min(r, this.viewW);
    b = Math.min(b, this.viewH);
    return [l, t, Math.max(0, r - l), Math.max(0, b - t)];
  }

  private rulerName(): Resource {
    const kind = this.settings.ruler?.kind ?? 'ruler';
    return kind === 'setsquare' ? $r('app.string.ruler_setsquare') :
      kind === 'protractor' ? $r('app.string.ruler_protractor') : $r('app.string.ruler_ruler');
  }

  private drawRuler(ctx: CanvasRenderingContext2D, colors: ThemeColors, hair: number): void {
    const pose = this.settings.ruler;
    if (pose === undefined) {
      return;
    }
    const corners = rulerOutline(pose);
    ctx.fillStyle = 'rgba(200,214,216,0.55)';
    ctx.strokeStyle = colors.outlineStrong;
    ctx.lineWidth = hair;
    ctx.beginPath();
    ctx.moveTo(corners[0], corners[1]);
    for (let i = 2; i < corners.length; i += 2) {
      ctx.lineTo(corners[i], corners[i + 1]);
    }
    ctx.closePath();
    ctx.fill();
    ctx.stroke();
    // Ticks along the measuring edge, from the zero mark at the pose into the body (#168).
    ctx.save();
    ctx.translate(pose.x, pose.y);
    ctx.rotate(pose.angleDeg * Math.PI / 180);
    ctx.strokeStyle = colors.onSurface;
    ctx.fillStyle = colors.onSurface;
    ctx.font = `${8}px sans-serif`;
    ctx.textAlign = 'center';
    const edge = corners.length >= 4 ? Math.hypot(corners[2] - corners[0], corners[3] - corners[1]) : 0;
    if (pose.kind === 'protractor') {
      const r = edge / 2;
      for (let deg = 0; deg <= 180; deg += 5) {
        const a = Math.PI - deg * Math.PI / 180;
        const len = deg % 10 === 0 ? 10 : 5;
        ctx.beginPath();
        ctx.moveTo(Math.cos(a) * r, Math.sin(a) * r);
        ctx.lineTo(Math.cos(a) * (r - len), Math.sin(a) * (r - len));
        ctx.stroke();
        if (deg % 30 === 0) {
          const text = `${deg}°`;
          ctx.fillText(this.settings.easternDigits ? easternDigits(text) : text, Math.cos(a) * (r - 18),
            Math.sin(a) * (r - 18));
        }
      }
    } else {
      const ticks = rulerTicks(edge, this.settings.inches);
      let cm = 0;
      for (let i = 0; i + 1 < ticks.length; i += 2) {
        const x = ticks[i];
        const size = ticks[i + 1];
        const len = size === 2 ? 10 : (size === 1 ? 7 : 4);
        ctx.beginPath();
        ctx.moveTo(x, 0);
        ctx.lineTo(x, len);
        ctx.stroke();
        if (size === 2) {
          ctx.fillText(tickLabel(cm, this.settings.inches, this.settings.rulerScale, this.settings.easternDigits), x,
            len + 9);
          cm++;
        }
      }
    }
    ctx.textAlign = 'left';
    ctx.restore();
    let mx = 0;
    let my = 0;
    for (let i = 0; i + 1 < corners.length; i += 2) {
      mx += corners[i];
      my += corners[i + 1];
    }
    const n = Math.max(1, corners.length / 2);
    this.label(ctx, `${shownAngle(pose.angleDeg)}°`, mx / n, my / n);
  }

  /** One formula selected whose strokes are still on the page (Formula T6). */
  private formulaHasInk(): boolean {
    const c = this.controller;
    const sel = this.input?.selection;
    if (c === undefined || sel === undefined || sel.strokes.length > 0 || sel.objects.length !== 1) {
      return false;
    }
    const o = c.canvas.objectById(sel.objects[0]);
    if (o === undefined) {
      return false;
    }
    const json = parseJson(o.json);
    return jStr(json, 'type', '') === 'math' && c.strokesById(jStrs(json, 'fromStrokes')).length > 0;
  }

  /**
   * Flow 2 `e2-hold-*`: a held object's menu at the spot. Text box: Edit text, Copy, Duplicate; table: Add row, Add
   * column, Copy; link: Open, Edit link…, Copy link, Remove link; checkbox: Check or Uncheck; sticker: Copy,
   * Duplicate, Bring to front; image: Cut, Copy, Duplicate, Add link, Bring to front. Delete last, in red.
   */
  @Builder
  holdMenu() {
    Column() {
      ForEach(holdEntries(this.holdKind, this.holdChecked), (id: string, i: number) => {
        if (id === '-') {
          Divider().color(this.c().outline).margin({ top: Spacing.s1, bottom: Spacing.s1 })
        } else {
          Row({ space: Spacing.s3 }) {
            Text(this.holdLabel(id))
              .fontSize(TypeSize.callout)
              .fontColor(holdEntryIsDanger(id) ? this.c().danger : this.c().onSurface)
              .layoutWeight(1)
          }
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding({ left: Spacing.s3, right: Spacing.s3 })
          .borderRadius(Radius.s)
          .onClick(() => this.holdAction(id))
          .accessibilityText(this.holdLabel(id))
          .id(`hold-${id}`)
        }
      }, (id: string, i: number) => `${i}|${id}`)
    }
    .width(230)
    .padding(Spacing.s1)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.m }) // outline-ok: a menu container
    .position({ x: Math.max(8, Math.min(this.viewW - 238, this.holdAt[0] * this.viewScale + this.ox - 115)),
      y: Math.max(8, this.holdAt[1] * this.viewScale + this.oy + 24) })
    .accessibilityText($r('app.string.canvas_hold_menu'))
    .id('holdMenu')
  }

  private holdLabel(id: string): Resource {
    switch (id) {
      case 'editText':
        return $r('app.string.canvas_hold_edit_text');
      case 'copy':
        return $r('app.string.canvas_copy');
      case 'cut':
        return $r('app.string.canvas_cut');
      case 'duplicate':
        return $r('app.string.canvas_duplicate');
      case 'addRow':
        return $r('app.string.canvas_hold_add_row');
      case 'addColumn':
        return $r('app.string.canvas_hold_add_column');
      case 'open':
        return $r('app.string.canvas_hold_open');
      case 'editLink':
        return $r('app.string.canvas_hold_edit_link');
      case 'copyLink':
        return $r('app.string.canvas_hold_copy_link');
      case 'removeLink':
        return $r('app.string.canvas_hold_remove_link');
      case 'check':
        return $r('app.string.canvas_hold_check');
      case 'uncheck':
        return $r('app.string.canvas_hold_uncheck');
      case 'bringFront':
        return $r('app.string.canvas_bring_front');
      case 'addLink':
        return $r('app.string.canvas_add_link');
      default:
        return $r('app.string.delete');
    }
  }

  /** What a held object's menu entry does; the selection is that object. */
  private holdAction(id: string): void {
    this.holdAt = [];
    const c = this.controller;
    const input = this.input;
    if (c === undefined || input === undefined) {
      return;
    }
    const o = c.canvas.objects.find((x: CanvasObject) => x.id === this.holdId);
    if (o === undefined) {
      return;
    }
    switch (id) {
      case 'editText':
        this.onOpenObject(o, this.viewRectOf(objectRect(o)), '');
        break;
      case 'copy':
        input.copySelection();
        break;
      case 'cut':
        input.cutSelection();
        break;
      case 'duplicate':
        input.duplicateSelection();
        break;
      case 'addRow':
      case 'addColumn': {
        // One at the end, then the table opens for typing in it.
        const t = tableOf(parseJson(o.json));
        const row = id === 'addRow';
        c.canvas.tableEdit(o.id, row ? 'insertRow' : 'insertCol', row ? t.rows.length : t.cols.length, 0);
        const fresh = c.canvas.objects.find((x: CanvasObject) => x.id === o.id);
        if (fresh !== undefined) {
          const ft = tableOf(parseJson(fresh.json));
          if (ft.rows.length > 0 && ft.cols.length > 0) {
            this.onOpenObject(fresh, this.viewRectOf(objectRect(fresh)),
              row ? ft.cellKey(ft.rows.length - 1, 0) : ft.cellKey(0, ft.cols.length - 1));
          }
        }
        break;
      }
      case 'open': {
        const target = linkTargetOf(o, parseJson(o.json));
        if (target.length > 0) {
          this.onFollowLink(target);
        }
        break;
      }
      case 'editLink':
      case 'addLink':
        this.onSelectionAction('link');
        break;
      case 'copyLink':
        copyText(linkTargetOf(o, parseJson(o.json)));
        break;
      case 'check':
      case 'uncheck':
        c.canvas.toggleCheckbox(o.id);
        break;
      case 'bringFront':
        input.arrange('front');
        break;
      default:
        // Delete, and Remove link (the link goes; the words stay as ink).
        input.deleteSelection();
        break;
    }
    this.onStateChanged();
    this.redrawAll();
  }

  /** A long press on an empty spot: Paste (when there is something), Text box, Image, Table (#203). */
  @Builder
  longPressMenu() {
    Row({ space: Spacing.s1 }) {
      if (canvasClipboard().length > 0) {
        this.menuButton($r('app.string.canvas_paste'), 'longPressPaste', 'paste')
      }
      this.menuButton($r('app.string.canvas_menu_text_box'), 'longPressText', 'text')
      this.menuButton($r('app.string.canvas_menu_image'), 'longPressImage', 'image')
      this.menuButton($r('app.string.canvas_insert_table'), 'longPressTable', 'table')
    }
    .padding(Spacing.s1)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.m }) // outline-ok: a menu container
    .position({ x: Math.max(8, this.menuAt[0] * this.viewScale + this.ox - 120),
      y: Math.max(8, this.menuAt[1] * this.viewScale + this.oy - Size.hitTarget - 16) })
    .id('longPressMenu')
  }

  @Builder
  menuButton(label: Resource, id: string, kind: string) {
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET,
      controlId: id,
      onTap: () => this.insertFromMenu(kind)
    })
  }

  /** A small pill with text, centered on a point. */
  private label(ctx: CanvasRenderingContext2D, text: string, x: number, y: number): void {
    const k = 1 / this.viewScale;
    ctx.font = `${12 * k}px sans-serif`;
    const w = ctx.measureText(text).width + 12 * k;
    const h = 20 * k;
    ctx.fillStyle = this.c().onSurface;
    ctx.fillRect(x - w / 2, y - h / 2, w, h);
    ctx.fillStyle = this.c().surface;
    ctx.textAlign = 'center';
    ctx.fillText(text, x, y + 4 * k);
    ctx.textAlign = 'left';
  }

  // Input

  /**
   * Every touch goes through the core's touch model first (ADR 0001, #203): it says whether the touch
   * draws, scrolls, is a palm or the held finger, and the page acts on that.
   */
  private handleTouch(event: TouchEvent): void {
    if (event.changedTouches.length === 0) {
      return;
    }
    const touch = event.changedTouches[0];
    const isPen = event.sourceTool === SourceTool.Pen;
    const isMouse = event.source === SourceType.Mouse;
    const now = Date.now();
    let p = this.toPage(touch.x, touch.y);
    switch (touch.type) {
      case TouchType.Down: {
        // A touch stops the glide where it is.
        this.stopGlide();
        this.onPointerDown();
        this.pasteAt = [];
        this.menuAt = [];
        // A tap elsewhere closes the held object's menu and keeps the selection.
        this.holdAt = [];
        if (this.pointerOf.size === 0) {
          // A new hand on the page: the settings as they are now (a change applies at once).
          this.applyTouchRules();
        }
        const pointer: TouchPointer = isPen ? 'pen' : isMouse ? 'mouse' : 'finger';
        if (isMouse && this.secondaryClick) {
          // A right click: no stroke, nothing selected.
          break;
        }
        if (this.drawId < 0 && this.touches.wouldDraw(pointer, this.radiusPt(touch), now)) {
          // A drawing touch on a page shown as a picture: that page opens and the touch writes on it.
          const slot = this.flowSlotAt(touch.x, touch.y);
          if (slot >= 0) {
            this.makeLive(slot);
            p = this.toPage(touch.x, touch.y);
          }
        }
        this.pointerOf.set(touch.id, pointer);
        // The touch model gets points on the glass (vp), not on the page: its move, tap and palm limits
        // are sizes under the finger at every zoom, as with window points on iPad and dp on Android.
        this.landedAt.set(touch.id, { x: touch.x, y: touch.y });
        const onObject = this.input?.hasTapTarget(p.x, p.y) === true;
        const meaning = this.touches.touch(touch.id, pointer, 'down', touch.x, touch.y, this.radiusPt(touch), now,
          onObject);
        this.touchLanded(event, touch, meaning, isPen);
        break;
      }
      case TouchType.Move:
        this.reportMoves(event, now);
        if (touch.id === this.offPageId) {
          break;
        }
        if (touch.id === this.drawId || (this.drawId >= 0 && (isPen || isMouse))) {
          this.moveDrawing(event);
        } else if (touch.id !== this.modifierFinger) {
          this.fingerMove(event, now);
        }
        break;
      case TouchType.Up: {
        if (isMouse) {
          this.secondaryClick = false;
        }
        const lifted = this.touches.touch(touch.id, this.pointerOf.get(touch.id) ?? 'finger', 'up', touch.x, touch.y,
          this.radiusPt(touch), now, false);
        this.pointerOf.delete(touch.id);
        this.landedAt.delete(touch.id);
        if (touch.id === this.drawId) {
          this.endDrawing(false);
          this.scheduleLiveMath();
        } else if (touch.id === this.offPageId) {
          this.offPageId = -1;
        } else if (touch.id === this.modifierFinger) {
          this.endModifier();
        } else {
          this.fingerUp(event, touch, now, lifted === 'objectTap');
        }
        break;
      }
      case TouchType.Cancel:
        // Treat a cancelled pen like a lifted one: what was written stays (PEN-01).
        if (touch.id === this.drawId) {
          this.endDrawing(true);
        }
        this.offPageId = -1;
        this.touches.reset();
        this.pointerOf.clear();
        this.landedAt.clear();
        this.endModifier();
        this.fingers.clear();
        this.rulerGesture = false;
        this.zoomGesture = '';
        this.endGesture();
        break;
      default:
        break;
    }
    // Toasts wait while the pen writes (design/motion.md, rule 4).
    InkPen.setDown(this.drawId >= 0);
  }

  /** What a touch that landed does, as the touch model said. */
  private touchLanded(event: TouchEvent, touch: TouchObject, meaning: TouchMeaning, isPen: boolean): void {
    if (meaning === 'palm') {
      return;
    }
    if (meaning === 'heldFinger') {
      // A still finger while the pen writes changes the pen's stroke (PEN-31).
      if (this.modifierFinger < 0) {
        this.modifierFinger = touch.id;
        this.startModifier(touch.x, touch.y);
      }
      return;
    }
    if (!this.tapeUnder(touch.x, touch.y) && this.liveMathTap(touch.x, touch.y)) {
      // A live math answer: its card opens or closes (AUD-21, card A1). Tape over it takes the tap.
      return;
    }
    if (meaning === 'drawingStroke') {
      if (isPen) {
        if (DeviceSettings.markPenSeen() && DeviceSettings.fingerDrawing() === 'auto') {
          this.onToast($r('app.string.toast_pen_found'));
        }
        this.abandonFingers();
      } else if (this.fingers.size > 0 || this.drawId >= 0) {
        // One finger draws at a time; the core already counts this one as the drawing stroke.
        return;
      }
      // The page alone takes ink and canvas objects: on the grey below it (a phone) or beside it
      // (a tablet) the stroke writes nothing (#387, as on iPad and Android). A selection's handles
      // may reach past the edge.
      const at = this.toPage(touch.x, touch.y);
      if (!strokeStartsAt(at.x, at.y, this.pageW, this.pageH, this.input?.tool ?? '', this.isBoard()) &&
        !this.hitsSelection(touch.x, touch.y)) {
        this.offPageId = touch.id;
        return;
      }
      this.startDrawing(event, touch, isPen);
      if (isPen) {
        this.pickUpHeldFinger();
      } else if (this.pointerOf.get(touch.id) === 'finger') {
        // A finger that draws may rest still instead: the long press menu.
        this.armLongPressCheck(touch.x, touch.y);
      }
      return;
    }
    this.fingerDown(event, touch);
  }

  /** The settings the touch rules read, as they are now. */
  private applyTouchRules(): void {
    const rules: TouchRules = defaultTouchRules();
    rules.fingerDrawing = DeviceSettings.fingerDraws();
    rules.undoTap = AppSettings.twoFingerTap() !== 'none';
    rules.redoTap = AppSettings.threeFingerTap() !== 'none';
    rules.readMode = this.controller?.canvas.readMode === true;
    rules.holdToShape = this.settings.holdToShape;
    rules.palmRadiusPt = palmRadiusFor(DeviceSettings.palmSize());
    // A finger in the palm area next to the pen is the writing hand's palm (UI-06); with no hand set the area
    // covers both sides of the pen.
    const hand = DeviceSettings.writingHand();
    if (hand === 'left' || hand === 'right') {
      rules.writingHand = hand;
    }
    this.touches.setRules(rules);
    this.touches.setWhiteboard(this.isBoard());
  }

  /** The pen landed while a finger rested still: the core made that finger the held finger. */
  private pickUpHeldFinger(): void {
    const held = this.touches.heldFinger();
    if (held.length !== 2 || this.modifierFinger >= 0) {
      return;
    }
    this.landedAt.forEach((at: ScreenPoint, id: number) => {
      if (this.modifierFinger < 0 && id !== this.drawId && at.x === held[0] && at.y === held[1]) {
        this.modifierFinger = id;
      }
    });
    if (this.modifierFinger >= 0) {
      this.fingers.delete(this.modifierFinger);
      // The model's points are on the glass already.
      this.startModifier(held[0], held[1]);
    }
  }

  /** Every touch that moved, to the touch model; the held finger lets go past 10 pt. */
  private reportMoves(event: TouchEvent, now: number): void {
    for (const t of event.touches) {
      const pointer = this.pointerOf.get(t.id);
      if (pointer === undefined) {
        continue;
      }
      const meaning = this.touches.touch(t.id, pointer, 'move', t.x, t.y, this.radiusPt(t), now, false);
      if (meaning === 'palm' && t.id === this.modifierFinger) {
        // It moved: the pen goes back to its own behavior, and the finger never scrolls.
        this.input?.dropBehavior();
        this.endModifier();
        this.redrawWet();
      } else if (meaning === 'palm' && this.fingers.has(t.id)) {
        // It grew to palm size: it leaves the scroll or pinch.
        this.fingers.delete(t.id);
        this.beginGesture();
      }
    }
  }

  /** A secondary click never draws (#203): it ends a mouse stroke it started. */
  private mouseButton(event: MouseEvent): void {
    if (event.button !== MouseButton.Right) {
      return;
    }
    if (event.action === MouseAction.Release) {
      this.secondaryClick = false;
      return;
    }
    if (event.action !== MouseAction.Press) {
      return;
    }
    this.secondaryClick = true;
    if (this.drawId >= 0 && !this.penDown) {
      this.cancelPointer();
      this.redrawAll();
    }
  }

  /** A wheel or a trackpad, not a finger on the screen. */
  private isPointerGesture(event: GestureEvent): boolean {
    return event.source === SourceType.Mouse || event.sourceTool === SourceTool.TOUCHPAD;
  }

  private pointerScrollStart(event: GestureEvent): void {
    // Only the wheel and a trackpad's two-finger scroll; a mouse drag draws.
    const axis = (event.axisVertical ?? 0) !== 0 || (event.axisHorizontal ?? 0) !== 0;
    this.pointerScrolling = this.isPointerGesture(event) && axis && this.drawId < 0;
    if (this.pointerScrolling) {
      CollabCenter.unfollow();
      this.takeGestureSnap();
      this.gestureOx = this.ox;
      this.gestureOy = this.oy;
    }
  }

  private pointerScroll(event: GestureEvent): void {
    if (!this.pointerScrolling) {
      return;
    }
    this.ox = this.gestureOx + event.offsetX;
    this.oy = this.gestureOy + event.offsetY;
    this.clampView();
    this.redrawDuringGesture();
  }

  private pointerPinchStart(event: GestureEvent): void {
    this.pointerPinching = this.isPointerGesture(event) && this.drawId < 0;
    if (this.pointerPinching) {
      CollabCenter.unfollow();
      this.takeGestureSnap();
      this.gestureScale = this.viewScale;
      this.gestureOx = this.ox;
      this.gestureOy = this.oy;
      this.gestureMid = { x: event.pinchCenterX, y: event.pinchCenterY };
    }
  }

  private pointerPinch(event: GestureEvent): void {
    if (!this.pointerPinching) {
      return;
    }
    const limits = this.zoomLimits();
    const next = Math.max(limits.min, Math.min(limits.max, this.gestureScale * event.scale));
    const real = next / this.gestureScale;
    this.ox = this.gestureMid.x - (this.gestureMid.x - this.gestureOx) * real;
    this.oy = this.gestureMid.y - (this.gestureMid.y - this.gestureOy) * real;
    this.viewScale = next;
    this.clampView();
    this.redrawDuringGesture();
  }

  private pointerGestureEnd(): void {
    if (this.pointerScrolling || this.pointerPinching) {
      this.pointerScrolling = false;
      this.pointerPinching = false;
      this.endGesture();
      this.settleFlow();
    }
  }

  /** A page point on the view, through the page's turn (PAG-28). */
  private toScreen(x: number, y: number): ScreenPoint {
    const p = this.turn.viewPoint(x, y);
    return { x: p.x * this.viewScale + this.ox, y: p.y * this.viewScale + this.oy };
  }

  // M10: finger modifiers (PEN-31), fill within lines (PEN-32) and live math (AUD-21)

  private loadInkToolSettings(): void {
    const c = this.controller;
    if (c === undefined) {
      return;
    }
    const lib = c.libraryHandle;
    try {
      if (typeof lib.fingerModifiers === 'function') {
        this.fingerSettings = lib.fingerModifiers();
      }
      if (typeof lib.fillGapMm === 'function') {
        this.fillGapMm = lib.fillGapMm();
      }
    } catch (e) {
      // The defaults.
    }
  }

  /**
   * A touch's contact radius (vp), for the palm rule and the palm size (PEN-04): half the larger side
   * of the area pressed, which HarmonyOS reports from API 15. Unknown before; the core then keeps
   * palms out by the pen guard alone.
   */
  private radiusPt(touch: TouchObject): number | null {
    const w = touch.width ?? 0;
    const h = touch.height ?? 0;
    const side = Math.max(w, h);
    return side > 0 ? side / 2 : null;
  }

  /** The finger is held: the stroke takes the tool's second behavior, and the chip shows it. */
  private startModifier(sx: number, sy: number): void {
    const input = this.input;
    if (input === undefined || this.drawId < 0) {
      return;
    }
    if (input.mode === 'shapeHandle') {
      // A held finger while a corner is dragged: every corner takes the radius (PEN-33 T12).
      input.holdAllCorners();
      this.redrawWet();
      return;
    }
    // The shape panel keeps proportions or grows from the center; its lines don't take the finger.
    const tool = input.mode === 'erase' ? 'eraser' : input.mode === 'lasso' ? 'lasso' :
      input.mode === 'ink' ? this.tool : input.mode === 'panel' ? 'shapes' : '';
    if (tool.length === 0 || !input.takesFinger()) {
      return;
    }
    const reading = this.controller?.canvas.readMode === true;
    const b = modifierFor(this.fingerSettings, tool, DeviceSettings.fingerDraws(), reading);
    if (b === NOTHING) {
      return;
    }
    input.applyBehavior(b);
    this.chipBehavior = b;
    this.chipX = sx;
    this.chipY = sy;
    this.redrawWet();
  }

  private endModifier(): void {
    this.modifierFinger = -1;
    this.chipBehavior = '';
  }

  /** Starts a fill at the stroke's first point, looking at what is on screen. */
  private startFill(x: number, y: number): FillStroke | undefined {
    const page = this.controller?.page;
    if (page === undefined || typeof page.beginFill !== 'function') {
      return undefined;
    }
    try {
      const widthMm = Math.max(1, this.penWidth / (72 / 25.4));
      return page.beginFill(x, y, this.visibleRect(), widthMm, this.fillGapMm, null);
    } catch (e) {
      return undefined;
    }
  }

  /** Keeps a fill as one object under the ink, in the highlighter's color (one undo step). */
  private keepFill(f: FillStroke): void {
    const c = this.controller;
    const page = c?.page;
    if (c === undefined || page === undefined) {
      return;
    }
    try {
      const alpha = this.color.length >= 9 ? parseInt(this.color.substring(7, 9), 16) / 255 : 1;
      const o = page.commitFill(f, this.color.substring(0, 7), 0.6 * alpha);
      if (o !== null) {
        const change: PageChangeM4 = { added: [], removed: [], addedObjects: [o as CanvasObject], removedObjects: [] };
        c.canvas.mergeObjects(change);
        c.canvas.onChange(change);
      }
    } catch (e) {
      this.onToast($r('app.string.toast_failed'));
    }
  }

  onLiveMathSwitch(): void {
    this.refreshLiveMath(true);
  }

  /** Reads the page's live math again about a second after the pen lifts (AUD-21). */
  private scheduleLiveMath(): void {
    if (!this.liveMath.on) {
      this.scheduleOffTip();
      return;
    }
    if (this.liveTimer >= 0) {
      clearTimeout(this.liveTimer);
    }
    this.liveTimer = setTimeout(() => {
      this.liveTimer = -1;
      this.refreshLiveMath(true);
    }, LIVE_MATH_DELAY_MS);
  }

  /**
   * The live math Off tip (live-math-answer "Off tip", owner 27 Nov 2026): with live math off, the first sum ending
   * in "=" offers to turn it on, once per device and not with tips off. The page is read only while the tip can
   * still show.
   */
  private scheduleOffTip(): void {
    if (!DeviceSettings.tips.canShow('liveMathOff')) {
      return;
    }
    if (this.offTipTimer >= 0) {
      clearTimeout(this.offTipTimer);
    }
    this.offTipTimer = setTimeout(() => {
      this.offTipTimer = -1;
      const page = this.controller?.page;
      if (page === undefined || this.liveMath.on || !DeviceSettings.tips.canShow('liveMathOff')) {
        return;
      }
      readPageForSearch(page).then((ok: boolean) => {
        if (!ok || this.controller?.page !== page || this.liveMath.on) {
          return;
        }
        let text = '';
        try {
          const stored = page.recognizedText(true);
          text = stored === null ? '' : stored.text;
        } catch (e) {
          text = '';
        }
        if (hasOpenSum(text)) {
          this.onLiveMathTip();
        }
      }).catch(() => {
        // No tip this time.
      });
    }, LIVE_MATH_DELAY_MS);
  }

  /** Reads the page's handwriting (when [recognize]) and works out its live math. */
  private refreshLiveMath(recognize: boolean): void {
    const c = this.controller;
    const page = c?.page;
    const book = c?.notebook;
    const id = c?.currentPage?.id ?? '';
    if (c === undefined || page === undefined || typeof page.liveMath !== 'function') {
      return;
    }
    const run = ++this.liveRun;
    let on = false;
    try {
      on = book !== undefined && typeof book.liveMathMode === 'function' && book.liveMathMode(id) !== 'off';
    } catch (e) {
      on = false;
    }
    const read: Promise<boolean> = on && recognize ? readPageForSearch(page) : Promise.resolve(true);
    read.then((readOk: boolean) => {
      if (run !== this.liveRun || this.controller?.page !== page) {
        return;
      }
      // The kit could not read the page: say so once for this page instead of keeping quiet (the next pen-up tries
      // again). The live-math-answer element has no state for this yet, so it is the toast.
      if (!readOk && this.liveReadWarned !== id) {
        this.liveReadWarned = id;
        this.onToast($r('app.string.live_math_not_read'));
      } else if (readOk && this.liveReadWarned === id) {
        this.liveReadWarned = '';
      }
      let result = noLiveMath();
      try {
        result = page.liveMath(MathPrefs.settings());
      } catch (e) {
        result = noLiveMath();
      }
      const samePage = this.livePageId === id;
      this.livePageId = id;
      this.liveMath = result;
      const open = this.liveCard;
      if (open !== null) {
        const still = result.lines.find((l: LiveMathLine) => l.line === open.line && l.answer.length > 0);
        this.liveCard = still === undefined ? null : still;
      }
      if (samePage && result.changed.length > 0 && result.updated.length > 0) {
        // The changed names and the updated answers flash once; the toast says what changed.
        this.liveFlashLines = result.updated;
        this.liveFlashNames = result.changed;
        this.liveFlashUntil = Date.now() + LIVE_FLASH_MS;
        this.onToast($r('app.plural.live_math_changed', result.updated.length, result.changed.join(', '),
          result.updated.length));
      }
      this.redrawDry();
    }).catch(() => {
      // The page stays as it was.
    });
  }

  /** The soft highlights on declared names, and the answers after the =, in page coordinates. */
  private drawLiveMath(ctx: CanvasRenderingContext2D): void {
    const p = this.liveMath;
    if (!p.on) {
      return;
    }
    const colors = this.c();
    const flash = Math.max(0, (this.liveFlashUntil - Date.now()) / LIVE_FLASH_MS);
    for (const l of p.lines) {
      const span = l.nameSpan;
      if (span !== null && span !== undefined && span.bbox.length === 4 && l.active) {
        const pad = 3;
        ctx.fillStyle = 'rgba(0,104,122,0.13)';
        ctx.fillRect(span.bbox[0] - pad, span.bbox[1] - pad / 2, span.bbox[2] - span.bbox[0] + pad * 2,
          span.bbox[3] - span.bbox[1] + pad);
        if (flash > 0 && this.liveFlashNames.indexOf(l.name ?? '') >= 0) {
          ctx.fillStyle = `rgba(255,214,51,${0.55 * flash})`;
          ctx.fillRect(span.bbox[0] - pad, span.bbox[1] - pad / 2, span.bbox[2] - span.bbox[0] + pad * 2,
            span.bbox[3] - span.bbox[1] + pad);
        }
      }
      if (l.answer.length === 0 || this.liveHidden.indexOf(answerKey(l)) >= 0 || l.bbox.length !== 4 ||
        l.answerAt.length !== 2) {
        continue;
      }
      const h = Math.max(12, l.bbox[3] - l.bbox[1]);
      const size = h * 0.8;
      const error = l.status !== 'ok';
      ctx.font = `${error ? 'bold ' : ''}${size}px sans-serif`;
      const x = l.answerAt[0];
      const base = l.answerAt[1] + h * 0.8;
      const w = ctx.measureText(l.answer).width;
      if (flash > 0 && this.liveFlashLines.indexOf(l.line) >= 0) {
        ctx.fillStyle = `rgba(255,214,51,${0.35 * flash})`;
        ctx.fillRect(x - 3, base - size, w + 6, size * 1.3);
      }
      if (this.liveCard !== null && this.liveCard.line === l.line) {
        ctx.fillStyle = 'rgba(0,104,122,0.10)';
        ctx.fillRect(x - 5, base - size - 2, w + 10, size * 1.35);
        ctx.strokeStyle = colors.accent;
        ctx.lineWidth = 2 / this.viewScale;
        ctx.strokeRect(x - 5, base - size - 2, w + 10, size * 1.35);
      }
      // Ali's decision 5: the answer in ink blue (live-math-answer-answer), in the UI font (the system sans).
      ctx.fillStyle = error ? colors.warning : InkLiveMathAnswerLook.of(colors).answer;
      ctx.fillText(l.answer, x, base);
      if (error) {
        // Errors A1: a dotted underline in the warning color.
        ctx.save();
        ctx.strokeStyle = colors.warning;
        ctx.lineWidth = 2 / this.viewScale;
        ctx.setLineDash([3 / this.viewScale, 4 / this.viewScale]);
        ctx.beginPath();
        ctx.moveTo(x, base + 4);
        ctx.lineTo(x + w, base + 4);
        ctx.stroke();
        ctx.restore();
      }
    }
    if (flash > 0) {
      setTimeout(() => this.redrawDry(), 60);
    }
  }

  /** A tap on an answer opens or closes its card; a tap elsewhere closes it. True when used. */
  /** Tape under screen point (sx, sy): a tap there opens or closes the tape, not an answer under it. */
  private tapeUnder(sx: number, sy: number): boolean {
    const input = this.input;
    if (input === undefined) {
      return false;
    }
    const p = this.toPage(sx, sy);
    return input.tapeAt(p.x, p.y) !== '';
  }

  private liveMathTap(sx: number, sy: number): boolean {
    const p = this.toPage(sx, sy);
    const hit = answerAt(this.liveMath, this.liveHidden, p.x, p.y);
    if (hit === undefined) {
      if (this.liveCard !== null) {
        this.liveCard = null;
        this.redrawDry();
      }
      return false;
    }
    this.liveCard = this.liveCard !== null && this.liveCard.line === hit.line ? null : hit;
    const top = hit.bbox[1] * this.viewScale + this.oy;
    const bottom = hit.bbox[3] * this.viewScale + this.oy;
    this.liveCardX = Math.max(8, Math.min(this.viewW - LIVE_CARD_W - 8, hit.answerAt[0] * this.viewScale + this.ox));
    this.liveCardAbove = bottom + LIVE_CARD_ROOM > this.viewH;
    this.liveCardY = this.liveCardAbove ? top - 8 : bottom + 8;
    this.redrawDry();
    return true;
  }

  /** "Keep as ink": the answer becomes normal strokes in the current pen, after the = (AUD-21). */
  private keepAnswer(l: LiveMathLine): void {
    const c = this.controller;
    if (c === undefined || l.bbox.length !== 4) {
      return;
    }
    const h = Math.max(12, l.bbox[3] - l.bbox[1]) * 0.7;
    const top = l.answerAt[1] + (l.bbox[3] - l.bbox[1]) * 0.15;
    const tool: CanvasTool = this.tool === 'highlighter' || this.tool === 'shape' ? 'ballpoint' : this.tool as CanvasTool;
    const style = penStyle(tool, this.color, this.penWidth);
    for (const flat of answerStrokes(l.answer, l.answerAt[0], top, h)) {
      const pts: InkPoint[] = [];
      for (let k = 0; k + 1 < flat.length; k += 2) {
        const pt: InkPoint = { x: flat[k], y: flat[k + 1], pressure: 0.5, altitude: -1, azimuth: -1, tMs: k * 8 };
        pts.push(pt);
      }
      c.canvas.commit(style, pts, { scribble: false, mirror: null, ruler: null });
    }
    this.liveCard = null;
    this.scheduleLiveMath();
  }

  private errorTitle(l: LiveMathLine): string {
    const rm = getContext(this).resourceManager;
    const and = rm.getStringSync($r('app.string.live_math_and_word').id);
    switch (l.status) {
      case 'missing':
        return rm.getStringSync($r('app.string.live_math_missing_title').id, joinNames(l.missing, and));
      case 'loop':
        return rm.getStringSync($r('app.string.live_math_loop_title').id);
      case 'undefined':
        return rm.getStringSync($r('app.string.live_math_undefined_title').id);
      default:
        return rm.getStringSync($r('app.string.live_math_syntax_title').id);
    }
  }

  private errorBody(l: LiveMathLine): string {
    const rm = getContext(this).resourceManager;
    const and = rm.getStringSync($r('app.string.live_math_and_word').id);
    switch (l.status) {
      case 'missing':
        return rm.getStringSync($r('app.string.live_math_missing_body').id, l.missing.length > 0 ? l.missing[0] : '');
      case 'loop':
        return rm.getStringSync($r('app.string.live_math_loop_body').id,
          joinNames(l.loopLines.map((n: number) => `${n + 1}`), and));
      case 'undefined':
        return rm.getStringSync($r('app.string.live_math_undefined_body').id);
      default:
        return l.detail.length > 0 ? l.detail : rm.getStringSync($r('app.string.live_math_syntax_body').id);
    }
  }

  private usesText(l: LiveMathLine): string {
    const rm = getContext(this).resourceManager;
    const and = rm.getStringSync($r('app.string.live_math_and_word').id);
    return rm.getStringSync($r('app.string.live_math_uses').id, joinNames(l.uses, and));
  }

  /** Above the page while a polyline, closed polyline or curve is made tap by tap (PEN-33 T10). */
  @Builder
  pointShapeHint() {
    Row({ space: Spacing.s2 }) {
      Text($r('app.string.shape_point_hint'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
    }
    .padding({ left: 14, right: 14, top: 8, bottom: 8 })
    .backgroundColor(this.c().surfaceRaised)
    .borderRadius(Radius.full)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a hint, not tappable
    .margin({ top: Spacing.s3 })
    .hitTestBehavior(HitTestMode.Transparent)
    .accessibilityLevel('yes')
    .transition(InkMotion.fade())
    .id('pointShapeHint')
  }

  /** The chip above the held finger (chip A1): the behavior's icon in the accent color and its name. */
  @Builder
  fingerChip() {
    Row({ space: 6 }) {
      InkIcon({ path: behaviorIcon(this.chipBehavior), iconSize: 18, color: this.c().accent })
      Text(behaviorLabel(this.chipBehavior))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
    }
    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
    .backgroundColor(this.c().surfaceRaised)
    .borderRadius(999)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a hint, not tappable
    .shadow({ radius: 12, color: 'rgba(16,32,34,0.14)', offsetY: 4 })
    .position({ x: Math.max(8, Math.min(this.viewW - 188, this.chipX - 90)), y: Math.max(8, this.chipY - 64) })
    .hitTestBehavior(HitTestMode.None)
    .transition(InkMotion.fade())
    .id('fingerChip')
  }

  /** The card of a tapped answer (card A1), or what is wrong with it (errors A1). */
  @Builder
  liveMathCard(l: LiveMathLine) {
    Column({ space: 8 }) {
      if (l.status !== 'ok') {
        Row({ space: 12 }) {
          InkIcon({ path: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .9-1 1.6V14M12 17.5v.01',
            iconSize: 22, color: this.c().warning })
          Column({ space: 4 }) {
            Text(this.errorTitle(l)).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurface)
            Text(this.errorBody(l)).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .alignItems(VerticalAlign.Top)
      } else {
        Text(`${l.filled.endsWith(' =') ? l.filled.substring(0, l.filled.length - 2) : l.filled} = ${l.answer}`)
          .fontSize(TypeSize.title)
          .fontColor(this.c().onSurface)
          .textDirection(TextDirection.LTR)
        Row({ space: 8 }) {
          Text($r('app.string.live_math_read_as')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
          Text(l.latex).fontSize(TypeSize.caption).fontColor(this.c().onSurface).textDirection(TextDirection.LTR)
        }
        if (l.uses.length > 0) {
          Text(this.usesText(l)).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
        }
        Row({ space: 4 }) {
          InkButton({
            label: $r('app.string.live_math_keep'),
            variant: InkButtonVariant.QUIET,
            controlId: 'liveMathKeep',
            onTap: () => this.keepAnswer(l)
          })
          InkButton({
            label: $r('app.string.live_math_copy'),
            variant: InkButtonVariant.QUIET,
            controlId: 'liveMathCopy',
            onTap: () => {
              copyText(l.answer);
              this.liveCard = null;
              this.redrawDry();
            }
          })
          InkButton({
            label: $r('app.string.live_math_hide'),
            variant: InkButtonVariant.QUIET,
            controlId: 'liveMathHide',
            onTap: () => {
              this.liveHidden.push(answerKey(l));
              this.liveCard = null;
              this.redrawDry();
            }
          })
        }
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width(LIVE_CARD_W)
    .padding(16)
    .backgroundColor(this.c().surfaceRaised)
    .borderRadius(14)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a card container
    .shadow({ radius: 16, color: 'rgba(16,32,34,0.16)', offsetY: 6 })
    .position({ x: this.liveCardX, y: this.liveCardY })
    .translate({ y: this.liveCardAbove ? '-100%' : 0 })
    .id('liveMathCard')
  }

  /** A finger that scrolls (the touch model said so): a scroll, pinch or finger tap begins. */
  private fingerDown(event: TouchEvent, touch: TouchObject): void {
    const now = Date.now();
    const p = this.toPage(touch.x, touch.y);
    const input = this.input;
    if (this.fingers.size === 0 && this.drawId < 0 && input !== undefined && input.onRuler(p.x, p.y)) {
      this.rulerGesture = true;
    } else if (this.fingers.size === 0 && this.drawId < 0) {
      // PEN-26: one finger on the zoom window's frame moves it; on its corner handle it resizes it.
      this.zoomGesture = zoomFrameHit(this.zoomFrame, p.x, p.y, ZOOM_HANDLE_VP / Math.max(0.01, this.viewScale));
      this.zoomStart = this.zoomFrame.slice();
    }
    // One finger moves a lasso selection it lands on.
    if (!this.handGesture() && this.fingers.size === 0 && this.drawId < 0 && this.hitsSelection(touch.x, touch.y)) {
      this.startDrawing(event, touch, false);
      return;
    }
    const first = this.fingers.size === 0;
    const drawingFinger = this.drawId;
    if (drawingFinger >= 0 && !this.penDown) {
      // A second finger joins a finger stroke: it was the start of a two-finger scroll after all.
      // Soon after the stroke began, the stroke is taken back so the scroll leaves no mark.
      if (secondFingerCancelsStroke(true, true, (event.timestamp - this.drawStartNs) / 1e6)) {
        this.discardPointer();
      } else {
        this.cancelPointer();
      }
      this.redrawAll();
      for (const t of event.touches) {
        if (t.id === drawingFinger) {
          this.fingers.set(t.id, { x: t.x, y: t.y });
        }
      }
    }
    if (first) {
      this.tapStartMs = now;
      this.tapMaxFingers = 0;
      this.tapMoved = false;
      this.touchStartScale = this.viewScale;
    }
    // Only fingers the touch model counts as scrolling take part; palms and the held finger don't.
    for (const t of event.touches) {
      if (this.fingers.has(t.id)) {
        this.fingers.set(t.id, { x: t.x, y: t.y });
      }
    }
    this.fingers.set(touch.id, { x: touch.x, y: touch.y });
    this.tapMaxFingers = Math.max(this.tapMaxFingers, this.fingers.size);
    if (this.fingers.size === 1 && !this.handGesture() && this.pointerOf.get(touch.id) === 'finger') {
      this.armLongPressCheck(touch.x, touch.y);
    } else {
      this.cancelLongPressCheck();
    }
    this.beginGesture();
  }

  private beginGesture(): void {
    if (this.fingers.size > 0 && !this.handGesture()) {
      this.takeGestureSnap();
    }
    this.gestureStart = new Map(this.fingers);
    this.gestureScale = this.viewScale;
    this.gestureOx = this.ox;
    this.gestureOy = this.oy;
    const pts = Array.from(this.fingers.values());
    this.gestureMid = this.midpoint(pts);
    // A finger joined or left: the speed counts from here.
    this.glideTracker.reset();
    this.glideTracker.add(this.gestureMid.x, this.gestureMid.y, Date.now());
    this.gestureDist = pts.length >= 2 ? Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y) : 0;
    const pose = this.settings.ruler;
    if (this.rulerGesture && pose !== undefined) {
      this.rulerStartX = pose.x;
      this.rulerStartY = pose.y;
      this.rulerStartAngleDeg = pose.angleDeg;
      this.rulerStartAngle = pts.length >= 2 ? fingerAngle(pts[0].x, pts[0].y, pts[1].x, pts[1].y) - pose.angleDeg :
        0;
      this.rulerStartFingers = pts.length;
    }
  }

  private fingerMove(event: TouchEvent, now: number): void {
    if (this.fingers.size === 0) {
      return;
    }
    if (this.touches.scrollBlocked(now)) {
      // The pen writes or just lifted, or a palm rests: the view waits, and goes on from here after.
      for (const t of event.touches) {
        if (this.fingers.has(t.id)) {
          this.fingers.set(t.id, { x: t.x, y: t.y });
        }
      }
      this.beginGesture();
      return;
    }
    for (const t of event.touches) {
      if (this.fingers.has(t.id)) {
        const start = this.gestureStart.get(t.id);
        if (start !== undefined && Math.hypot(t.x - start.x, t.y - start.y) > TAP_MAX_MOVE_VP) {
          this.tapMoved = true;
        }
        this.fingers.set(t.id, { x: t.x, y: t.y });
      }
    }
    const pts = Array.from(this.fingers.values());
    const mid = this.midpoint(pts);
    if (this.rulerGesture) {
      this.moveRulerWith(pts, mid);
      return;
    }
    if (this.zoomGesture.length > 0) {
      this.moveZoomWith(mid);
      return;
    }
    let k = 1;
    if (pts.length >= 2 && this.gestureDist > 0) {
      k = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y) / this.gestureDist;
    }
    // Moving the page by hand ends following.
    CollabCenter.unfollow();
    // 50 % to 400 % of page width, 10 % to 800 % on a whiteboard: the core's limits (#203).
    const limits = this.zoomLimits();
    // Zoom around the starting midpoint, then follow the midpoint (pan).
    const v = pinchView(this.gestureScale, this.gestureOx, this.gestureOy, this.gestureMid.x, this.gestureMid.y,
      mid.x, mid.y, k, limits.min, limits.max);
    this.ox = v.ox;
    this.oy = v.oy;
    this.viewScale = v.scale;
    this.clampView();
    this.glideTracker.add(mid.x, mid.y, now);
    this.redrawDuringGesture();
  }

  /** A picture of the dry page for this scroll or pinch, taken once when it starts. */
  private takeGestureSnap(): void {
    if (this.gestureSnap !== null || !this.dryReady || this.viewW <= 0 || this.viewH <= 0) {
      return;
    }
    try {
      this.gestureSnap = this.dry.getPixelMap(0, 0, this.viewW, this.viewH);
      this.snapOx = this.ox;
      this.snapOy = this.oy;
      this.snapScale = this.viewScale;
    } catch (e) {
      this.gestureSnap = null;
    }
  }

  /**
   * The view moved under the fingers: the dry page is its picture moved and scaled (one image, not
   * every stroke again); the overlays follow. Without a picture it is drawn as usual.
   */
  private redrawDuringGesture(): void {
    const snap = this.gestureSnap;
    if (snap === null || !this.dryReady) {
      this.redrawAll();
      this.flowMoved();
      return;
    }
    const ctx = this.dry;
    const k = this.viewScale / this.snapScale;
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    if (this.isBoard()) {
      ctx.fillStyle = this.paint().page;
      ctx.fillRect(0, 0, this.viewW, this.viewH);
    }
    // A point at s on the picture is at s * k + (o - o0 * k) now.
    ctx.drawImage(snap, this.ox - this.snapOx * k, this.oy - this.snapOy * k, this.viewW * k, this.viewH * k);
    this.placeFlow();
    this.flowMoved();
    this.redrawPeers();
    this.redrawWet();
  }

  // Page flow (PAG-09, #203)

  /** Lays out the notebook's pages again when they or the page flow changed. */
  private ensureFlow(): void {
    const c = this.controller;
    if (c === undefined || this.isBoard()) {
      this.flow = undefined;
      this.flowSlot = -1;
      return;
    }
    const index: number[] = [];
    const sizes: PageFlowSlot[] = [];
    c.pages.forEach((p: PageSummary, i: number) => {
      if (p.kind !== 'whiteboard') {
        index.push(i);
        // A turned page takes its turned outline in the flow (PAG-28).
        const shown = new PageTurn(p.rotation ?? 0, p.width > 0 ? p.width : 595.28, p.height > 0 ? p.height : 841.89);
        sizes.push(pageSize(shown.width(), shown.height()));
      }
    });
    const key = `${this.horizontal}|${c.direction}|${index.join(',')}|` +
      sizes.map((z: PageFlowSlot) => `${z.width}x${z.height}`).join(',');
    if (key !== this.flowKey || this.flow === undefined) {
      this.flow = newFlowLayout(sizes, this.horizontal, c.direction === 'rtl');
      this.flowKey = key;
      this.flowIndex = index;
    }
    this.flowSlot = this.flowIndex.indexOf(c.pageIndex);
  }

  /** The open page's place in the flow (pt). */
  private liveSlot(): PageFlowSlot | undefined {
    const flow = this.flow;
    if (flow === undefined || this.flowSlot < 0) {
      return undefined;
    }
    const slots = flow.slots();
    return this.flowSlot < slots.length ? slots[this.flowSlot] : undefined;
  }

  /** Where the flow's top left is on screen (vp). */
  private flowOrigin(): ScreenPoint {
    const live = this.liveSlot();
    if (live === undefined) {
      return { x: this.ox, y: this.oy };
    }
    return { x: this.ox - live.x * this.viewScale, y: this.oy - live.y * this.viewScale };
  }

  /** The view along the flow (pt): its start and length. */
  private flowView(): number[] {
    const o = this.flowOrigin();
    const k = this.viewScale;
    return this.horizontal ? [-o.x / k, this.viewW / k] : [-o.y / k, this.viewH / k];
  }

  /** The pages near the view, other than the open one, as their pictures. */
  private placeFlow(): void {
    const flow = this.flow;
    const c = this.controller;
    if (flow === undefined || c === undefined || this.flowSlot < 0) {
      if (this.flowPages.length > 0) {
        this.flowPages = [];
      }
      return;
    }
    const view = this.flowView();
    const near = flow.near(view[0], view[1], view[1]);
    const slots = flow.slots();
    const o = this.flowOrigin();
    const k = this.viewScale;
    // The pictures already shown move in place; the list changes only when pages come or go.
    const shown = new Map<string, FlowPicture>();
    this.flowPages.forEach((f: FlowPicture) => shown.set(`${f.id}:${f.uri}`, f));
    const list: FlowPicture[] = [];
    for (let i = near.start; i < near.end && i < slots.length; i++) {
      const page = c.pages[this.flowIndex[i]];
      if (i === this.flowSlot || page === undefined) {
        continue;
      }
      let uri = this.flowUris.get(page.id);
      if (uri === undefined) {
        uri = c.thumbnailUri(page.id);
        this.flowUris.set(page.id, uri);
      }
      let f = shown.get(`${page.id}:${uri}`);
      if (f === undefined) {
        f = new FlowPicture();
        f.id = page.id;
        f.uri = uri;
      }
      f.x = o.x + slots[i].x * k;
      f.y = o.y + slots[i].y * k;
      f.w = slots[i].width * k;
      f.h = slots[i].height * k;
      list.push(f);
    }
    const same = list.length === this.flowPages.length && list.every((f: FlowPicture, i: number) => f === this.flowPages[i]);
    if (!same) {
      this.flowPages = list;
    }
  }

  /** While the flow moves: the page number, and how fast it goes along a horizontal flow. */
  private flowMoved(): void {
    const flow = this.flow;
    const c = this.controller;
    if (flow === undefined || c === undefined || this.flowSlot < 0) {
      return;
    }
    const view = this.flowView();
    const now = Date.now();
    const dt = now - this.flowStartMs;
    if (this.flowStartMs > 0 && dt > 0 && dt < 200 && view[1] > 0) {
      // Views per second, smoothed a little.
      const speed = (view[0] - this.flowStart) / view[1] / (dt / 1000);
      this.flowSpeed = 0.5 * this.flowSpeed + 0.5 * speed;
    } else {
      this.flowSpeed = 0;
    }
    this.flowStart = view[0];
    this.flowStartMs = now;
    const at = flow.pageAt(view[0], view[1]);
    const index = at < this.flowIndex.length ? this.flowIndex[at] : c.pageIndex;
    this.flowLabel = `${index + 1} / ${c.pages.length}`;
    if (this.flowLabelTimer >= 0) {
      clearTimeout(this.flowLabelTimer);
    }
    this.flowLabelTimer = setTimeout(() => {
      this.flowLabelTimer = -1;
      this.flowLabel = '';
    }, FLOW_LABEL_MS);
  }

  /**
   * The scroll came to rest: the page under the view's middle becomes the open page. In the
   * horizontal flow a swipe turns one page at a time, or scrolls a zoomed page to its edge (the
   * core's settle).
   */
  private settleFlow(): void {
    const flow = this.flow;
    if (flow === undefined || this.flowSlot < 0 || this.drawId >= 0) {
      return;
    }
    const view = this.flowView();
    let page = flow.pageAt(view[0], view[1]);
    if (this.horizontal) {
      const speed = Date.now() - this.flowStartMs < 120 ? this.flowSpeed : 0;
      const projected = view[0] + speed * view[1] * 0.3;
      const rest = flow.settle(this.flowSlot, view[0], projected, view[1], speed);
      // Move along the row to where it rests.
      this.ox += (view[0] - rest.start) * this.viewScale;
      this.clampView();
      page = rest.page;
    }
    this.flowStartMs = 0;
    this.flowSpeed = 0;
    if (page !== this.flowSlot) {
      this.makeLive(page);
    } else {
      this.redrawAll();
    }
  }

  /** Opens the page in flow slot `slot` where it is, without moving the view. */
  private makeLive(slot: number): void {
    const c = this.controller;
    if (c === undefined || slot < 0 || slot >= this.flowIndex.length) {
      return;
    }
    this.keptOrigin = this.flowOrigin();
    this.keepFlowView = true;
    c.openPageAt(this.flowIndex[slot]);
    this.keepFlowView = false;
  }

  /** The flow slot under a screen point that is not the open page; -1 elsewhere. */
  private flowSlotAt(sx: number, sy: number): number {
    const flow = this.flow;
    if (flow === undefined || this.flowSlot < 0) {
      return -1;
    }
    const o = this.flowOrigin();
    const x = (sx - o.x) / this.viewScale;
    const y = (sy - o.y) / this.viewScale;
    const slots = flow.slots();
    for (let i = 0; i < slots.length; i++) {
      const r = slots[i];
      if (i !== this.flowSlot && x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height) {
        return i;
      }
    }
    return -1;
  }

  /** The fingers lifted: the page is drawn sharp at the new view. */
  private endGesture(): void {
    const snap = this.gestureSnap;
    if (snap === null) {
      return;
    }
    this.gestureSnap = null;
    snap.release();
    this.redrawAll();
  }

  /** One finger moves the ruler; two turn it, snapping to the common angles. */
  /** A finger gesture that moves a tool on the page (the ruler, the zoom window's frame), not the view. */
  private handGesture(): boolean {
    return this.rulerGesture || this.zoomGesture.length > 0;
  }

  /** The zoom window's frame follows the finger: moved, or resized from its corner (PEN-26). */
  private moveZoomWith(mid: ScreenPoint): void {
    const f = this.zoomStart;
    if (f.length !== 4) {
      return;
    }
    const dx = (mid.x - this.gestureMid.x) / Math.max(0.01, this.viewScale);
    const dy = (mid.y - this.gestureMid.y) / Math.max(0.01, this.viewScale);
    const z = new ZoomWindow(new ZoomFrame(f[0], f[1], f[2], f[3]), this.pageW, this.pageH);
    const next = this.zoomGesture === 'resize' ? z.resize(f[2] + dx, f[2] / Math.max(1, f[3])) :
      z.moveTo(f[0] + dx, f[1] + dy);
    this.onZoomFrame([next.frame.x, next.frame.y, next.frame.width, next.frame.height]);
  }

  private moveRulerWith(pts: ScreenPoint[], mid: ScreenPoint): void {
    const pose = this.settings.ruler;
    if (pose === undefined || pts.length !== this.rulerStartFingers) {
      return;
    }
    const dx = (mid.x - this.gestureMid.x) / this.viewScale;
    const dy = (mid.y - this.gestureMid.y) / this.viewScale;
    const start: RulerPose = { kind: pose.kind, x: this.rulerStartX, y: this.rulerStartY,
      angleDeg: this.rulerStartAngleDeg, scale: pose.scale };
    let next = moveRuler(start, dx, dy, this.visibleRect());
    if (pts.length >= 2) {
      // Turned around its middle, so it stays under the fingers.
      const angle = fingerAngle(pts[0].x, pts[0].y, pts[1].x, pts[1].y) - this.rulerStartAngle;
      next = rulerTurned(next, snapRulerAngle(angle));
    }
    this.settings.ruler = next;
    this.redrawWet();
  }

  private fingerUp(event: TouchEvent, touch: TouchObject, now: number, objectTap: boolean): void {
    if (!this.fingers.has(touch.id)) {
      return;
    }
    this.cancelLongPressCheck();
    this.fingers.delete(touch.id);
    if (this.fingers.size > 0) {
      this.beginGesture();
      return;
    }
    if (this.rulerGesture || this.zoomGesture.length > 0) {
      this.endGesture();
      this.rulerGesture = false;
      this.zoomGesture = '';
      return;
    }
    // A scroll glides on and ends there; otherwise the page rests where the fingers left it.
    if (!(this.tapMoved && this.startGlide(now))) {
      this.endGesture();
      if (this.tapMoved) {
        this.settleFlow();
      }
    }
    const downMs = now - this.tapStartMs;
    // Settings › Gestures and keyboard › Tap timeout (flow 8): 250 ms unless changed.
    const quick = downMs <= (AppSettings.tapTimeout() || TAP_MAX_MS) && !this.tapMoved;
    // A finger tap on an object may take a little longer (the core's rule, #203).
    if (quick || (objectTap && this.tapMaxFingers === 1)) {
      this.fingersTapped(this.tapMaxFingers, touch.x, touch.y, this.tapStartMs, now);
    }
  }

  /**
   * The fingers of a scroll lifted at `now`: the page glides on at their speed and slows down (as on the iPad and
   * Android). Not after a pinch, while the pen writes or a palm rests, or in the side-by-side flow, which turns pages.
   */
  private startGlide(now: number): boolean {
    if (this.horizontal || this.drawId >= 0 || this.touches.scrollBlocked(now) ||
      !glidesAfter(true, this.touchStartScale, this.viewScale)) {
      return false;
    }
    const g = Glide.start(this.glideTracker.velocity(now));
    if (g === undefined) {
      return false;
    }
    this.glide = g;
    this.glideLastMs = Date.now();
    this.glideTimer = setTimeout(() => this.glideFrame(), GLIDE_FRAME_MS);
    return true;
  }

  private glideFrame(): void {
    this.glideTimer = -1;
    const g = this.glide;
    if (g === undefined) {
      return;
    }
    const now = Date.now();
    const d = g.step(now - this.glideLastMs);
    this.glideLastMs = now;
    const ox = this.ox;
    const oy = this.oy;
    this.ox += d[0];
    this.oy += d[1];
    this.clampView();
    this.redrawDuringGesture();
    const moved = Math.abs(this.ox - ox) > 0.01 || Math.abs(this.oy - oy) > 0.01;
    if (moved && g.moving) {
      this.glideTimer = setTimeout(() => this.glideFrame(), GLIDE_FRAME_MS);
    } else {
      // Slowed to a stop, or reached an end of the notebook.
      this.stopGlide();
    }
  }

  /** The glide ends: the page is drawn sharp and, in a flow, the page in the middle becomes the open page. */
  private stopGlide(): void {
    if (this.glideTimer >= 0) {
      clearTimeout(this.glideTimer);
      this.glideTimer = -1;
    }
    if (this.glide === undefined) {
      return;
    }
    this.glide = undefined;
    this.endGesture();
    this.settleFlow();
  }

  /** One finger resting: ask the core when it could have become a long press (#203). */
  private armLongPressCheck(sx: number, sy: number): void {
    this.cancelLongPressCheck();
    const downMs = Date.now();
    const ask = (): void => {
      this.longPressTimer = -1;
      const now = Date.now();
      if (this.touches.longPress(now)) {
        this.longPressed(sx, sy);
      } else if (asksLongPressAgain(now - downMs)) {
        // The model may not agree yet: the finger still settling (#247) or the pen just lifted.
        this.longPressTimer = setTimeout(ask, LONG_PRESS_POLL_MS);
      }
    };
    this.longPressTimer = setTimeout(ask, LONG_PRESS_MS + 20);
  }

  private cancelLongPressCheck(): void {
    if (this.longPressTimer >= 0) {
      clearTimeout(this.longPressTimer);
      this.longPressTimer = -1;
    }
  }

  /**
   * A finger rested still: on an object or selection its menu, on an empty spot Paste, Text box,
   * Image and Table there (#203, as on the iPad). It never scrolls or draws; the audio panel's
   * "Play from here" comes first when it has a recording there.
   */
  private longPressed(sx: number, sy: number): void {
    if (this.drawId >= 0 && !this.penDown) {
      // With finger drawing on, the finger was drawing: no stroke after all.
      this.cancelPointer();
    }
    this.fingers.clear();
    this.gestureStart.clear();
    this.endGesture();
    this.redrawAll();
    const p = this.toPage(sx, sy);
    if (this.onAudioLongPress(p.x, p.y)) {
      return;
    }
    const c = this.controller;
    const input = this.input;
    if (c === undefined || input === undefined) {
      return;
    }
    const objects = c.canvas.objectsAt(p.x, p.y);
    const top = objects.length > 0 ? objects[0] : undefined;
    if (top !== undefined && !top.locked && !c.canvas.readMode) {
      const sel = emptySelection();
      sel.objects = [top.id];
      input.setSelection(sel);
      this.redrawWet();
      // Flow 2 (decision 9): its own menu at the spot, per kind; the object stays selected.
      const kind = holdKindOf(top.kind);
      if (kind.length > 0) {
        this.holdId = top.id;
        this.holdKind = kind;
        this.holdChecked = top.kind === 'checkbox' && checkboxOf(parseJson(top.json)).checked;
        this.holdAt = [p.x, p.y];
      }
      return;
    }
    if (input.hasSelection() && this.hitsSelection(sx, sy)) {
      return;
    }
    if (c.canvas.readMode || c.canvas.pageLocked) {
      return;
    }
    this.pasteAt = [];
    this.menuAt = [p.x, p.y];
  }

  /** The long press menu on an empty spot: what it inserts there. */
  private insertFromMenu(kind: string): void {
    const at = this.menuAt;
    this.menuAt = [];
    const c = this.controller;
    if (at.length !== 2 || c === undefined) {
      return;
    }
    if (kind === 'paste') {
      this.input?.paste(at[0], at[1]);
    } else if (kind === 'text') {
      const o = c.canvas.addObject(newTextBox(at[0], at[1]));
      if (o !== undefined) {
        this.onOpenObject(o, this.viewRectOf(objectRect(o)), '');
      }
    } else if (kind === 'table') {
      c.canvas.addObject(newTable(3, 3, at[0], at[1], AppSettings.isRtl()));
    } else {
      this.onInsertImageAt(at[0], at[1]);
    }
    this.onStateChanged();
  }

  /**
   * A tap with fingers: the core says whether it undoes, redoes or is a double tap (PEN-05, #203).
   * A double tap takes one finger, or two while finger drawing is on.
   */
  private fingersTapped(fingers: number, sx: number, sy: number, startMs: number, endMs: number): void {
    const doubleFingers = this.touches.doubleTapFingers();
    if (fingers === doubleFingers && this.lastTapFingers === fingers &&
      startMs - this.lastTapEndMs <= DOUBLE_TAP_MS) {
      if (this.twoTapTimer >= 0) {
        clearTimeout(this.twoTapTimer);
        this.twoTapTimer = -1;
      }
      this.lastTapFingers = 0;
      this.runTap(this.touches.tap(fingers, 2, this.lastTapStartMs, endMs), sx, sy);
      return;
    }
    this.lastTapFingers = fingers;
    this.lastTapStartMs = startMs;
    this.lastTapEndMs = endMs;
    if (fingers === 1) {
      // A finger tap acts on what is under it at once; a second tap on an empty spot makes it a double tap.
      const input = this.input;
      if (input !== undefined) {
        const p = this.toPage(sx, sy);
        input.tapReach = TAP_REACH_VP / this.viewScale;
        input.fingerTap(p.x, p.y);
      }
      return;
    }
    const single = this.touches.tap(fingers, 1, startMs, endMs);
    if (fingers === doubleFingers) {
      // Two fingers while finger drawing is on: wait whether a second tap makes it a double tap.
      this.twoTapTimer = setTimeout(() => {
        this.twoTapTimer = -1;
        this.lastTapFingers = 0;
        this.runTap(single, sx, sy);
      }, DOUBLE_TAP_MS);
      return;
    }
    this.runTap(single, sx, sy);
  }

  private runTap(action: TouchTapAction, sx: number, sy: number): void {
    const c = this.controller;
    switch (action) {
      case 'undo':
        if (c !== undefined && c.canUndo) {
          c.undo();
          this.onToast($r('app.string.toast_undone'));
        }
        this.onStateChanged();
        break;
      case 'redo':
        c?.redo();
        this.onStateChanged();
        break;
      case 'switchZoom':
        this.switchZoomAt(sx, sy);
        break;
      case 'fitEverything':
        this.fitContent();
        this.redrawAll();
        break;
      default:
        break;
    }
  }

  /** Page width, or back to the zoom before it, around the point tapped. */
  private switchZoomAt(sx: number, sy: number): void {
    if (this.pageWidthScale <= 0) {
      return;
    }
    const p = this.toPage(sx, sy);
    const next = this.touches.switchZoom(this.viewScale, this.pageWidthScale);
    this.viewScale = next;
    this.ox = sx - p.x * next;
    this.oy = sy - p.y * next;
    this.clampView();
    this.redrawAll();
  }

  private abandonFingers(): void {
    this.cancelLongPressCheck();
    this.fingers.clear();
    this.endGesture();
    this.gestureStart.clear();
    this.rulerGesture = false;
    this.zoomGesture = '';
  }

  private midpoint(pts: ScreenPoint[]): ScreenPoint {
    if (pts.length === 0) {
      return { x: 0, y: 0 };
    }
    let x = 0;
    let y = 0;
    for (const p of pts) {
      x += p.x;
      y += p.y;
    }
    return { x: x / pts.length, y: y / pts.length };
  }

  private startDrawing(event: TouchEvent, touch: TouchObject, isPen: boolean): void {
    const input = this.input;
    if (this.drawId >= 0 || input === undefined) {
      return;
    }
    this.drawId = touch.id;
    this.penDown = isPen;
    this.drawStartNs = event.timestamp;
    this.configureInput(input);
    const first = this.inkPoint(event, touch.x, touch.y, event.timestamp, event.pressure);
    input.down(first, Date.now());
    this.shareStrokeBegin(input, first);
    this.startTicks();
    this.redrawWet();
  }

  private configureInput(input: CanvasInput): void {
    input.tool = this.tool;
    input.color = this.color;
    input.width = this.penWidth;
    input.eraserPartial = this.eraserPartial;
    input.eraserRadius = this.eraserRadius;
    input.fillMode = this.fillMode;
    input.tapReach = TAP_REACH_VP / this.viewScale;
    input.handleReach = HANDLE_VP * 2 / this.viewScale;
    input.shapeHandleReach = SHAPE_HANDLE_REACH_VP / this.viewScale;
    input.rotateGap = ROTATE_GAP_VP / this.viewScale;
  }

  private moveDrawing(event: TouchEvent): void {
    const input = this.input;
    if (this.drawId < 0 || input === undefined) {
      return;
    }
    // Every sample counts (PEN-01): the batched historical points first, then the current one.
    const now = Date.now();
    const shared: InkPoint[] = [];
    const history = event.getHistoricalPoints();
    for (const h of history) {
      if (h.touchObject.id === this.drawId) {
        const p = this.inkPoint(event, h.touchObject.x, h.touchObject.y, h.timestamp, h.force);
        input.move(p, now);
        shared.push(p);
      }
    }
    let current: TouchObject | undefined = undefined;
    for (const t of event.touches) {
      if (t.id === this.drawId) {
        current = t;
      }
    }
    if (current === undefined && event.changedTouches.length > 0) {
      current = event.changedTouches[0];
    }
    if (current !== undefined) {
      const p = this.inkPoint(event, current.x, current.y, event.timestamp, event.pressure);
      input.move(p, now);
      shared.push(p);
    }
    this.shareStrokeMove(shared);
    this.redrawWet();
  }

  private endDrawing(cancelled: boolean): void {
    this.cancelLongPressCheck();
    this.shareStrokeEnd();
    const input = this.input;
    if (input !== undefined) {
      if (cancelled) {
        input.cancel();
      } else {
        input.up(Date.now());
      }
    }
    this.drawId = -1;
    this.penDown = false;
    if (input === undefined || input.laser.points.length === 0) {
      this.stopTicks();
    }
    this.redrawAll();
    this.onStateChanged();
  }

  /** Hold-to-snap and the laser's fade run on a short timer while needed. */
  private startTicks(): void {
    if (this.tickTimer >= 0) {
      return;
    }
    this.tickTimer = setInterval(() => {
      const input = this.input;
      if (input === undefined) {
        this.stopTicks();
        return;
      }
      const now = Date.now();
      // Hold to shape: the core says when the drawing stroke has rested long enough (#203). Not
      // while a held finger changes the stroke (PEN-31): its straight line keeps the 15° snap, as on
      // Android, even when a busy main thread makes the pen rest.
      const holdToShape = this.drawId >= 0 && this.modifierFinger < 0 && this.touches.shapeHoldIn(now) === 0;
      let redraw = input.tick(now, holdToShape);
      if (input.laser.points.length > 0) {
        input.laser.prune(now);
        redraw = true;
      }
      if (redraw) {
        this.redrawWet();
      }
      if (this.drawId < 0 && input.laser.points.length === 0) {
        this.stopTicks();
      }
    }, TICK_MS);
  }

  private stopTicks(): void {
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
  }

  private hitsSelection(x: number, y: number): boolean {
    const input = this.input;
    const box = input?.box;
    if (input === undefined || box === undefined || (this.tool !== 'lasso' && !input.circleSelected) ||
      !input.hasSelection()) {
      return false;
    }
    const p = this.toPage(x, y);
    const pad = (HANDLE_VP * 2 + ROTATE_GAP_VP) / this.viewScale;
    return p.x >= box.x - pad && p.x <= box.x + box.width + pad && p.y >= box.y - pad &&
      p.y <= box.y + box.height + pad;
  }

  /** Like cancelPointer, but the stroke in progress is dropped, not written. */
  private discardPointer(): void {
    if (this.drawId >= 0) {
      this.shareStrokeEnd();
    }
    const input = this.input;
    if (input !== undefined && input.mode !== 'none') {
      input.discard();
    }
    this.drawId = -1;
    this.penDown = false;
  }

  private cancelPointer(): void {
    if (this.drawId >= 0) {
      this.shareStrokeEnd();
    }
    const input = this.input;
    if (input !== undefined && input.mode !== 'none') {
      input.cancel();
    }
    this.drawId = -1;
    this.penDown = false;
  }

  private inkPoint(event: TouchEvent, x: number, y: number, timestampNs: number, pressure: number): InkPoint {
    const p = this.toPage(x, y);
    const angles = this.penDown ? tiltToAngles(event.tiltX ?? 0, event.tiltY ?? 0) : [Math.PI / 2, 0];
    // Fingers and mice have no pressure: -1 tells the core to simulate it from speed (PEN-03).
    // A pen's pressure goes through this tablet's pressure curve.
    const force = this.penDown ? PenPressure.map(Math.max(0, Math.min(1, pressure))) : -1;
    return {
      x: p.x,
      y: p.y,
      pressure: force,
      altitude: angles[0],
      azimuth: angles[1],
      tMs: Math.max(0, Math.round((timestampNs - this.drawStartNs) / 1e6))
    };
  }

  private text(r: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(r.id);
    } catch (e) {
      return '';
    }
  }

  /** Page, template lines and edge; dark gray with Tinted pages in the dark theme (PAG-23). */
  private paint(): PagePaint {
    const base = pagePaint(this.c(), isDarkMode(this.colorMode), this.tintedPages);
    // The page's own paper color (flow 2, Templates A1).
    const c = this.controller;
    const page = c?.currentPage;
    return c === undefined || page === undefined ? base : paintOnPaper(base, c.paperOf(page.id).color);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** A text box or an image as its own screen reader element, in vp on the canvas. */
interface PageObjectElement extends A11yRect {
  id: string;
  label: string;
}
