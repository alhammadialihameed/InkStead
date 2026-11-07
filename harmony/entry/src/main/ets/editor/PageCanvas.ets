// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { plural } from '../study/StudyText';
import { LengthMetrics } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { InkPoint, ItemReplay, Peer, PenTool, Rect, ReplaySettings, StrokeView } from 'libinkstead_ohos.so';
import { CanvasObject, LayerInfo, RulerPose, selectionSize, StrokeViewM4, TemplateArt } from '../canvas/CanvasApi';
import { snapRulerAngle } from '../canvas/CanvasBridge';
import { CanvasHandle } from '../canvas/CanvasHandle';
import { CanvasInput, canvasClipboard, CanvasToast, selectionOfChange } from '../canvas/CanvasInput';
import { encodeImage, PickedImage } from '../canvas/EditorKits';
import { imageSize, newImage, newTextWith } from '../canvas/Inserts';
import { drawOrder, objectRect } from '../canvas/CanvasObjects';
import { drawItems, drawTemplateArt, outlinePath, RenderEnv } from '../canvas/CanvasRenderer';
import { handlesOf } from '../canvas/SelectionMath';
import { liveLayers } from '../canvas/LayerModel';
import { ToolSettings } from '../canvas/ToolSettings';
import { CanvasPrefs } from '../canvas/CanvasPrefs';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import {
  fingerAngle,
  laserColor,
  moveRuler,
  RULER_LENGTH_PT,
  rotateRuler,
  rulerCorners,
  rulerTicks,
  shownAngle,
  tapeBandColor,
  tickLabel
} from '../canvas/ToolsMath';
import { DeviceSettings } from '../common/DeviceSettings';
import { strokeOutline } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion, InkPen } from '../design/Motion';
import { hasNativeMath } from '../math/MathModel';
import { drawSearchMarks } from '../search/SearchModel';
import { inkDisplayColor, PagePaint, pagePaint } from './DarkPages';
import { EditorController } from './EditorController';
import { applyAffine, coreColor, predictTail, tiltToAngles } from './InkGeometry';
import { PANEL_COLORS } from './PenState';
import { drawTemplate } from './TemplateRenderer';
import { CollabCenter } from '../collab/CollabCenter';
import { argbCss, followView, rgbaToArgb, viewportOf } from '../collab/CollabModel';
import { dropPoint, PaneDrag, readDrop, selectionDragData } from '../workspace/PaneDrop';
import { Announcer, pageLabel, pageObjectLabel, pageState } from '../common/Accessibility';
import { A11yRect, pageObjectText, readingOrder, spokenText } from '../common/A11yRules';
import { AppSettings } from '../common/AppSettings';
import { jStr, parseJson } from '../canvas/CanvasObjects';
import { recognizeWholePage } from './PageRecognizer';
import { inkMenu } from '../design/SheetStyle';
import { HandwritingQueue } from '../search/HandwritingQueue';

interface ScreenPoint {
  x: number;
  y: number;
}

/** PEN-04: finger touches are ignored this long after the pen lifts. */
const PALM_GUARD_MS = 300;
/** PEN-05: a two- or three-finger tap must land and lift within this time and move less. */
const TAP_MAX_MS = 250;
const TAP_MAX_MOVE_VP = 10;
/** A finger held still this long is a long press (the audio menu, AUD-02). */
const LONG_PRESS_MS = 500;
const DOUBLE_TAP_MS = 300;
const MIN_ZOOM = 0.5;
const MAX_ZOOM = 6;
/** PAG-14: a whiteboard zooms from 5 % to 1000 % (pt to vp). */
const BOARD_MIN_SCALE = 0.05;
const BOARD_MAX_SCALE = 10;
/** Space around the page at the fitted zoom. */
const PAGE_MARGIN_VP = 16;
/** The small card beside strokes that became a flashcard. */
const CARD_MARK_EDGE = '#2C8C99';
const CARD_MARK_FILL = '#E6FFFFFF';
const HANDLE_VP = 7;
const TAP_REACH_VP = 8;
const ROTATE_GAP_VP = 28;
/** How often the hold-to-snap and laser timers look. */
const TICK_MS = 40;
/** M8: other people's strokes in progress show at this opacity, their pen as a dot this big (vp). */
const PEER_STROKE_ALPHA = 0.45;
const PEER_DOT_VP = 6;
/** M9: the width of a text box made from dropped text, in pt. */
const DROP_TEXT_W = 240;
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
  @Prop color: string = '#1A1A1AFF';
  @Prop penWidth: number = 2.2;
  @Prop eraserPartial: boolean = false;
  @Prop eraserRadius: number = 8;
  /** Bumped by the editor when settings, layers or the page lock changed: redraw. */
  @Prop @Watch('onRevision') revision: number = 0;
  /** The id of the text box being edited (drawn by the editor overlay instead). */
  @Prop @Watch('onRevision') editingId: string = '';
  onToast: (message: ResourceStr) => void = () => {
  };
  onStateChanged: () => void = () => {
  };
  /** Any touch on the page; the editor closes open tool panels. */
  onPointerDown: () => void = () => {
  };
  /** Open the text editor for a text box or table, with its rectangle in view vp. */
  onOpenObject: (o: CanvasObject, view: Rect) => void = () => {
  };
  onFollowLink: (target: string) => void = () => {
  };
  /** Lasso menu entries the editor handles: 'sticker', 'link', 'math', 'flashcard', 'occlusion', ... */
  onSelectionAction: (action: string) => void = () => {
  };
  /** A finger tap that hit no link, checkbox or tape; the editor does the audio hit test. */
  onAudioTap: (x: number, y: number) => void = () => {
  };
  /** A finger long press; the editor shows the audio menu. */
  onAudioLongPress: (x: number, y: number) => void = () => {
  };
  /** AUD-03: the dry layer replays these while a recording plays. */
  @Prop replayActive: boolean = false;
  @Prop replayRec: string = '';
  @Prop replayMs: number = 0;
  @Prop replaySettings: ReplaySettings = { mode: 'follow', followPage: true, futureOpacity: 0.2, highlightMs: 3000,
    showUntimestamped: true };
  /** Timestamped strokes, shown with a dotted underline while the panel is open (AUD-02). */
  @Prop stampedIds: string[] = [];

  @State private selectionCount: number = 0;
  /** Flow 2, Lasso A3: the count's tag over the selection's top edge, in canvas vp. */
  @State private tagX: number = 0;
  @State private tagY: number = 0;
  @State private tagStrokes: number = 0;
  @State private tagObjects: number = 0;
  /** The lasso's shape, mirrored from the settings for the selection bar. */
  @State private lassoRect: boolean = false;
  @State private pasteAt: number[] = [];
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
  private fitScale: number = 1;
  private ox: number = 0;
  private oy: number = 0;
  private pageW: number = 595.28;
  private pageH: number = 841.89;
  private template: string = 'blank';
  private shownPageId: string = '';
  private art: TemplateArt | undefined = undefined;

  private paths: Map<string, Path2D> = new Map();
  private images: Map<string, image.PixelMap | null> = new Map();

  // Drawing pointer
  private drawId: number = -1;
  private drawStartNs: number = 0;
  private penDown: boolean = false;
  private penUpAt: number = 0;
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
  private lastTwoTapMs: number = 0;
  private twoTapTimer: number = -1;
  /** Fingers on the ruler move and turn it instead of the page (PEN-21). */
  private rulerGesture: boolean = false;
  private rulerStartX: number = 0;
  private rulerStartY: number = 0;
  private rulerStartAngle: number = 0;
  private rulerStartFingers: number = 0;

  aboutToAppear(): void {
    this.lassoRect = this.settings.lassoRect;
    this.unknownLabel = this.text($r('app.string.canvas_unknown_object'));
    const c = this.controller;
    if (c !== undefined) {
      const input = new CanvasInput(c, this.settings);
      input.onToast = (key: CanvasToast, arg: string) => this.showToast(key, arg);
      input.onSelection = () => this.selectionChanged();
      input.onOpenObject = (o: CanvasObject) => this.onOpenObject(o, this.viewRectOf(objectRect(o)));
      input.onFollowLink = (target: string) => this.onFollowLink(target);
      input.onRedrawDry = () => this.redrawDry();
      input.onEmptyTap = (x: number, y: number) => {
        this.pasteAt = canvasClipboard().length > 0 ? [x, y] : [];
      };
      input.onAudioTap = (x: number, y: number) => this.onAudioTap(x, y);
      input.neighborPage = (direction: number) => c.neighborPageId(direction);
      input.onOpenPage = (pageId: string) => {
        c.openPageById(pageId);
      };
      this.input = input;
      this.handle.input = input;
      this.handle.visible = () => this.visibleRect();
      this.handle.redraw = () => {
        this.layerList = liveLayers(c.canvas.layers);
        this.redrawAll();
      };
      this.handle.toView = (x: number, y: number) => {
        return [x * this.viewScale + this.ox, y * this.viewScale + this.oy];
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
    if (this.twoTapTimer >= 0) {
      clearTimeout(this.twoTapTimer);
    }
    this.stopTicks();
    this.images.forEach((pm: image.PixelMap | null) => {
      if (pm !== null) {
        pm.release();
      }
    });
    this.images.clear();
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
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

      Canvas(this.wet)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.wetReady = true;
          this.redrawWet();
        })
        .onTouch((event: TouchEvent) => this.handleTouch(event))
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

      // Recognize this page, for the screen reader on a page without recognized text yet. ArkUI
      // has no named screen reader actions, so it is a button that shows only then.
      if (this.revision >= 0 && this.showsRecognize()) {
        Button($r('app.string.a11y_recognize_page'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().accent)
          .backgroundColor(this.c().surfaceRaised)
          .border({ width: 1, color: this.c().outlineStrong })
          .constraintSize({ minHeight: Size.hitTarget })
          .margin({ top: Spacing.s2 })
          .id('recognizePage')
          .onClick(() => this.recognizeThisPage())
      }

      if (this.selectionCount > 0) {
        this.countTag()
        this.selectionBar()
      }
      if (this.pasteAt.length === 2) {
        Button($r('app.string.canvas_paste'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().accent)
          .backgroundColor(this.c().surfaceRaised)
          .border({ width: 1, color: this.c().outline })
          .height(Size.hitTarget)
          .position({ x: this.pasteAt[0] * this.viewScale + this.ox - 40,
            y: this.pasteAt[1] * this.viewScale + this.oy - Size.hitTarget - 8 })
          .id('canvasPaste')
          .onClick(() => {
            const at = this.pasteAt;
            this.pasteAt = [];
            this.input?.paste(at[0], at[1]);
          })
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

  @Builder
  selectionBar() {
    Column({ space: Spacing.s2 }) {
      Row({ space: 2 }) {
        // M9: hold and drag the grip to take the selection to the other side of a split view.
        Text('⠿')
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .height(Size.hitTarget)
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
        .backgroundColor(this.c().surfaceSunken)
        Divider().vertical(true).height(28).color(this.c().outline).margin({ left: 6, right: 6 })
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
          InkIcon({ path: IconPaths.palette, color: this.c().onSurface, iconSize: 21 })
          Text($r('app.string.canvas_color'))
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
            .maxLines(1)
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
          InkIcon({ path: IconPaths.more, color: this.c().onSurface, iconSize: 21 })
          Text($r('app.string.more'))
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
            .maxLines(1)
        }
        .constraintSize({ minWidth: 58, minHeight: Size.hitTarget })
        .justifyContent(FlexAlign.Center)
        .padding({ left: 6, right: 6, top: 8, bottom: 8 })
        .borderRadius(12)
        .bindMenu(this.selectionMenu(), inkMenu())
        .accessibilityText($r('app.string.more'))
        .id('selectionMore')
      }
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(20)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline })
      .shadow(ShadowStyle.OUTER_DEFAULT_SM)
    }
    // Above the floating tray, as in the prototype.
    .position({ x: '50%', y: '100%' })
    .markAnchor({ x: '50%', y: '100%' })
    .offset({ y: -(86 + Spacing.s6 + Spacing.s4) })
    .constraintSize({ maxWidth: '96%' })
    // The lasso menu fades in once the pen has lifted (design/motion.md).
    .transition(InkMotion.pop())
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
        MenuItem({ content: $r('app.string.math_math') })
          .onClick(() => this.onSelectionAction('math'))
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
    return pageState(getContext(this), c.strokes.length, this.recognized);
  }
  private pageObjects(): PageObjectElement[] {
    const c = this.controller;
    if (c === undefined) {
      return [];
    }
    const context = getContext(this);
    const found: PageObjectElement[] = [];
    for (const o of c.canvas.objects) {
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

  private showsRecognize(): boolean {
    const c = this.controller;
    return !this.recognizing && c !== undefined && c.page !== undefined && c.strokes.length > 0 &&
      this.recognized === undefined && Announcer.readerOn();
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
    const input = this.input;
    if (input !== undefined) {
      input.pageW = this.pageW;
      input.pageH = this.pageH;
    }
    if (page.id !== this.shownPageId) {
      this.shownPageId = page.id;
      this.paths.clear();
      this.cancelPointer();
      input?.clearSelection();
      input?.tape.reset();
      this.pasteAt = [];
      this.loadArt(c, page.id);
      this.fitPage(true);
    } else {
      // Undo or redo may have removed or replaced the selected items.
      input?.refreshSelection();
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
    }
    this.redrawAll();
  }

  onToolChange(): void {
    this.pasteAt = [];
    if (this.tool !== 'lasso') {
      this.input?.clearSelection();
    }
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
    const fit = Math.max(0.05, (this.viewW - 2 * PAGE_MARGIN_VP) / this.pageW);
    const zoom = reset ? 1 : this.viewScale / this.fitScale;
    this.fitScale = fit;
    this.viewScale = fit * (Number.isFinite(zoom) && zoom > 0 ? zoom : 1);
    if (reset) {
      this.ox = (this.viewW - this.pageW * this.viewScale) / 2;
      this.oy = PAGE_MARGIN_VP;
    }
    this.clampView();
  }

  /** Whiteboard: fit everything on it, or 100 % at the origin when it is empty (PAG-14). */
  private fitContent(): void {
    const c = this.controller;
    const b = c?.canvas.contentBounds();
    this.fitScale = 1;
    if (b === undefined || b.width <= 0 || b.height <= 0) {
      this.viewScale = 1;
      this.ox = PAGE_MARGIN_VP;
      this.oy = PAGE_MARGIN_VP;
      return;
    }
    const k = Math.min((this.viewW - 4 * PAGE_MARGIN_VP) / b.width, (this.viewH - 4 * PAGE_MARGIN_VP) / b.height);
    this.viewScale = Math.max(BOARD_MIN_SCALE, Math.min(BOARD_MAX_SCALE, k));
    this.ox = (this.viewW - b.width * this.viewScale) / 2 - b.x * this.viewScale;
    this.oy = (this.viewH - b.height * this.viewScale) / 2 - b.y * this.viewScale;
  }

  /** Keeps the page in view: centered when it is narrower than the view, never dragged off. */
  private clampView(): void {
    if (this.isBoard()) {
      return;
    }
    const w = this.pageW * this.viewScale;
    const h = this.pageH * this.viewScale;
    if (w + 2 * PAGE_MARGIN_VP <= this.viewW) {
      this.ox = (this.viewW - w) / 2;
    } else {
      this.ox = Math.min(PAGE_MARGIN_VP, Math.max(this.viewW - w - PAGE_MARGIN_VP, this.ox));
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

  private toPage(x: number, y: number): ScreenPoint {
    return { x: (x - this.ox) / this.viewScale, y: (y - this.oy) / this.viewScale };
  }

  private viewRectOf(r: Rect): Rect {
    return { x: r.x * this.viewScale + this.ox, y: r.y * this.viewScale + this.oy, width: r.width * this.viewScale,
      height: r.height * this.viewScale };
  }

  /** The visible part of the page, in pt. */
  private visibleRect(): Rect {
    const a = this.toPage(0, 0);
    return { x: a.x, y: a.y, width: this.viewW / this.viewScale, height: this.viewH / this.viewScale };
  }

  // Drawing

  private redrawAll(): void {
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
    ctx.setTransform(this.viewScale, 0, 0, this.viewScale, this.ox, this.oy);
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
    const peers = CollabCenter.peers().filter((p: Peer) => p.page === this.shownPageId);
    if (peers.length === 0) {
      return;
    }
    ctx.setTransform(this.viewScale, 0, 0, this.viewScale, this.ox, this.oy);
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
        ctx.strokeStyle = this.c().surface;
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
    ctx.fillStyle = '#FFFFFF';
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
    env.stamped = new Set<string>(this.stampedIds);
    env.drawImage = (ctx: CanvasRenderingContext2D, src: string, x: number, y: number, w: number, h: number,
      crop: number[]): boolean => this.drawImage(ctx, src, x, y, w, h, crop);
    env.unknownLabel = this.unknownLabel;
    return env;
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
    ctx.setTransform(this.viewScale, 0, 0, this.viewScale, this.ox, this.oy);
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
      drawTemplate(ctx, this.template, this.pageW, this.pageH, paint.templateLine, hair);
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
    drawItems(ctx, drawOrder(strokes, c.canvas.objects, c.canvas.layers), env);
    // The words a search hit found on this page (AUD-14).
    drawSearchMarks(ctx, c.currentPage?.id ?? '', hair);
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
    ctx.setTransform(this.viewScale, 0, 0, this.viewScale, this.ox, this.oy);
    const input = this.input;
    if (input === undefined) {
      return;
    }
    const colors = this.c();
    const hair = 1 / this.viewScale;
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
      case 'connector':
        this.drawConnectorPreview(ctx, input, colors, hair);
        break;
      case 'space':
        this.drawSpacePreview(ctx, input, colors, hair);
        break;
      default:
        break;
    }
    this.drawLaser(ctx, input);
    this.drawCardMarks(ctx, hair);
    this.drawFindMarks(ctx, hair);
    this.drawSelectionBox(ctx, input, colors, hair);
    this.drawRuler(ctx, colors, hair);
  }

  private drawLiveInk(ctx: CanvasRenderingContext2D, input: CanvasInput): void {
    const style = input.style;
    const fit = input.fit;
    const paint = this.paint();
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
    const all: InkPoint[][] = [pts].concat(input.mirroredPoints());
    for (const list of all) {
      const tail = list === pts ? predictTail(list) : undefined;
      const withTail = tail === undefined ? list : list.concat([tail]);
      const outline = strokeOutline({ tool: style.tool as PenTool, color: style.color, width: style.width }, withTail);
      ctx.fillStyle = inkDisplayColor(style.color, this.liveOpacity(style.tool), style.tool, paint, this.c());
      ctx.fill(outlinePath(outline));
    }
  }

  private liveOpacity(tool: string): number {
    if (tool === 'highlighter') {
      return 0.35;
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
      ctx.fillStyle = current ? '#40FFE14D' : '#26FFE14D';
      ctx.fill();
      ctx.lineWidth = (current ? 2 : 1.2) * hair;
      ctx.strokeStyle = current ? colors.accent : '#B38600';
      ctx.stroke();
    }
  }

  private drawCardMarks(ctx: CanvasRenderingContext2D, hair: number): void {
    const marks = this.handle.cardMarks;
    if (marks.length === 0) {
      return;
    }
    const w = 12 * hair;
    const h = 9 * hair;
    ctx.lineWidth = 1.2 * hair;
    ctx.strokeStyle = CARD_MARK_EDGE;
    ctx.fillStyle = CARD_MARK_FILL;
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
    if (input.mode === 'drag') {
      return;
    }
    const r = HANDLE_VP / this.viewScale;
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
    const dark = this.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const color = laserColor(this.settings.laserColor, dark);
    ctx.strokeStyle = color;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.lineWidth = 4 / this.viewScale;
    for (let i = 1; i < trail.points.length; i++) {
      const a = trail.points[i - 1];
      const b = trail.points[i];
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
  private drawRuler(ctx: CanvasRenderingContext2D, colors: ThemeColors, hair: number): void {
    const pose = this.settings.ruler;
    if (pose === undefined) {
      return;
    }
    const corners = rulerCorners(pose);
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
    // Ticks along the long (writing) edge.
    ctx.save();
    ctx.translate(pose.x, pose.y);
    ctx.rotate(pose.angleDeg * Math.PI / 180);
    const half = RULER_LENGTH_PT / 2;
    const edge = pose.kind === 'setsquare' ? RULER_LENGTH_PT / 4 : (corners.length >= 8 ? Math.hypot(
      corners[6] - corners[0], corners[7] - corners[1]) / 2 : 0);
    const ticks = rulerTicks(RULER_LENGTH_PT, this.settings.inches);
    ctx.strokeStyle = colors.onSurface;
    ctx.fillStyle = colors.onSurface;
    ctx.font = `${8}px sans-serif`;
    ctx.textAlign = 'center';
    let cm = 0;
    for (let i = 0; i + 1 < ticks.length; i += 2) {
      const x = -half + ticks[i];
      const size = ticks[i + 1];
      const len = size === 2 ? 10 : (size === 1 ? 7 : 4);
      ctx.beginPath();
      ctx.moveTo(x, edge);
      ctx.lineTo(x, edge - len);
      ctx.stroke();
      if (size === 2) {
        ctx.fillText(tickLabel(cm, this.settings.inches, this.settings.rulerScale, this.settings.easternDigits), x,
          edge - 13);
        cm++;
      }
    }
    ctx.textAlign = 'left';
    ctx.restore();
    this.label(ctx, `${shownAngle(pose.angleDeg)}°`, pose.x, pose.y);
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

  private handleTouch(event: TouchEvent): void {
    if (event.changedTouches.length === 0) {
      return;
    }
    const touch = event.changedTouches[0];
    const isPen = event.sourceTool === SourceTool.Pen;
    const isMouse = event.source === SourceType.Mouse;
    switch (touch.type) {
      case TouchType.Down:
        this.onPointerDown();
        this.pasteAt = [];
        if (isPen) {
          if (DeviceSettings.markPenSeen() && DeviceSettings.fingerDrawing() === 'auto') {
            this.onToast($r('app.string.toast_pen_found'));
          }
          this.abandonFingers();
          this.startDrawing(event, touch, true);
        } else if (isMouse) {
          this.startDrawing(event, touch, false);
        } else {
          this.fingerDown(event, touch);
        }
        break;
      case TouchType.Move:
        if (touch.id === this.drawId || (this.drawId >= 0 && (isPen || isMouse))) {
          this.moveDrawing(event);
        } else {
          this.fingerMove(event);
        }
        break;
      case TouchType.Up:
        if (touch.id === this.drawId) {
          this.endDrawing(false);
        } else {
          this.fingerUp(event, touch);
        }
        break;
      case TouchType.Cancel:
        // Treat a cancelled pen like a lifted one: what was written stays (PEN-01).
        if (touch.id === this.drawId) {
          this.endDrawing(true);
        }
        this.fingers.clear();
        this.rulerGesture = false;
        break;
      default:
        break;
    }
    // Toasts wait while the pen writes (design/motion.md, rule 4).
    InkPen.setDown(this.drawId >= 0);
  }

  private fingerDown(event: TouchEvent, touch: TouchObject): void {
    const now = Date.now();
    // PEN-04: no finger input while the pen is down or just lifted.
    if (this.penDown || now - this.penUpAt < PALM_GUARD_MS) {
      return;
    }
    const p = this.toPage(touch.x, touch.y);
    const input = this.input;
    if (this.fingers.size === 0 && this.drawId < 0 && input !== undefined && input.onRuler(p.x, p.y)) {
      this.rulerGesture = true;
    }
    const drawsWithFinger = DeviceSettings.fingerDraws();
    // One finger draws when finger drawing is on, or moves a lasso selection it lands on.
    if (!this.rulerGesture && this.fingers.size === 0 && this.drawId < 0 &&
      (drawsWithFinger || this.hitsSelection(touch.x, touch.y))) {
      this.startDrawing(event, touch, false);
      return;
    }
    if (this.drawId >= 0 && !this.penDown) {
      // A second finger joins a finger stroke: it was the start of a gesture after all.
      this.cancelPointer();
      this.redrawAll();
    }
    if (this.fingers.size === 0) {
      this.tapStartMs = now;
      this.tapMaxFingers = 0;
      this.tapMoved = false;
    }
    for (const t of event.touches) {
      if (t.id !== this.drawId) {
        this.fingers.set(t.id, { x: t.x, y: t.y });
      }
    }
    this.fingers.set(touch.id, { x: touch.x, y: touch.y });
    this.tapMaxFingers = Math.max(this.tapMaxFingers, this.fingers.size);
    this.beginGesture();
  }

  private beginGesture(): void {
    this.gestureStart = new Map(this.fingers);
    this.gestureScale = this.viewScale;
    this.gestureOx = this.ox;
    this.gestureOy = this.oy;
    const pts = Array.from(this.fingers.values());
    this.gestureMid = this.midpoint(pts);
    this.gestureDist = pts.length >= 2 ? Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y) : 0;
    const pose = this.settings.ruler;
    if (this.rulerGesture && pose !== undefined) {
      this.rulerStartX = pose.x;
      this.rulerStartY = pose.y;
      this.rulerStartAngle = pts.length >= 2 ? fingerAngle(pts[0].x, pts[0].y, pts[1].x, pts[1].y) - pose.angleDeg :
        0;
      this.rulerStartFingers = pts.length;
    }
  }

  private fingerMove(event: TouchEvent): void {
    if (this.fingers.size === 0) {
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
    let k = 1;
    if (pts.length >= 2 && this.gestureDist > 0) {
      k = Math.hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y) / this.gestureDist;
    }
    // Moving the page by hand ends following.
    CollabCenter.unfollow();
    const board = this.isBoard();
    const lo = board ? BOARD_MIN_SCALE : this.fitScale * MIN_ZOOM;
    const hi = board ? BOARD_MAX_SCALE : this.fitScale * MAX_ZOOM;
    const newScale = Math.max(lo, Math.min(hi, this.gestureScale * k));
    const real = newScale / this.gestureScale;
    // Zoom around the starting midpoint, then follow the midpoint (pan).
    this.ox = mid.x - (this.gestureMid.x - this.gestureOx) * real;
    this.oy = mid.y - (this.gestureMid.y - this.gestureOy) * real;
    this.viewScale = newScale;
    this.clampView();
    this.redrawAll();
  }

  /** One finger moves the ruler; two turn it, snapping to the common angles. */
  private moveRulerWith(pts: ScreenPoint[], mid: ScreenPoint): void {
    const pose = this.settings.ruler;
    if (pose === undefined || pts.length !== this.rulerStartFingers) {
      return;
    }
    const dx = (mid.x - this.gestureMid.x) / this.viewScale;
    const dy = (mid.y - this.gestureMid.y) / this.viewScale;
    const start: RulerPose = { kind: pose.kind, x: this.rulerStartX, y: this.rulerStartY, angleDeg: pose.angleDeg,
      scale: pose.scale };
    let next = moveRuler(start, dx, dy, this.visibleRect());
    if (pts.length >= 2) {
      const angle = fingerAngle(pts[0].x, pts[0].y, pts[1].x, pts[1].y) - this.rulerStartAngle;
      next = rotateRuler(next, snapRulerAngle(angle));
    }
    this.settings.ruler = next;
    this.redrawWet();
  }

  private fingerUp(event: TouchEvent, touch: TouchObject): void {
    if (!this.fingers.has(touch.id)) {
      return;
    }
    this.fingers.delete(touch.id);
    if (this.fingers.size > 0) {
      this.beginGesture();
      return;
    }
    if (this.rulerGesture) {
      this.rulerGesture = false;
      return;
    }
    const downMs = Date.now() - this.tapStartMs;
    // Settings › Gestures and keyboard › Tap timeout (flow 8): 250 ms unless changed.
    const quick = downMs <= (AppSettings.tapTimeout() || TAP_MAX_MS) && !this.tapMoved;
    if (this.tapMaxFingers === 1 && !this.tapMoved && downMs >= LONG_PRESS_MS) {
      const p = this.toPage(touch.x, touch.y);
      this.onAudioLongPress(p.x, p.y);
    } else if (quick && this.tapMaxFingers === 1 && this.input !== undefined) {
      const p = this.toPage(touch.x, touch.y);
      this.input.tapReach = TAP_REACH_VP / this.viewScale;
      this.input.fingerTap(p.x, p.y);
    } else if (quick && this.tapMaxFingers === 2) {
      this.twoFingerTap();
    } else if (quick && this.tapMaxFingers === 3 && AppSettings.threeFingerTap() !== 'none') {
      // Settings › Gestures and keyboard › Three-finger tap (flow 8).
      this.controller?.redo();
      this.onStateChanged();
    }
  }

  /** Two-finger tap undoes; a second one right after zooms back to page width (or fits a board). */
  private twoFingerTap(): void {
    const now = Date.now();
    if (this.twoTapTimer >= 0 && now - this.lastTwoTapMs <= DOUBLE_TAP_MS) {
      clearTimeout(this.twoTapTimer);
      this.twoTapTimer = -1;
      this.fitPage(true);
      this.redrawAll();
      return;
    }
    this.lastTwoTapMs = now;
    this.twoTapTimer = setTimeout(() => {
      this.twoTapTimer = -1;
      const c = this.controller;
      // Settings › Gestures and keyboard › Two-finger tap (flow 8); a double tap still fits the page.
      if (c !== undefined && c.canUndo && AppSettings.twoFingerTap() !== 'none') {
        c.undo();
        this.onToast($r('app.string.toast_undone'));
      }
      this.onStateChanged();
    }, DOUBLE_TAP_MS);
  }

  private abandonFingers(): void {
    this.fingers.clear();
    this.gestureStart.clear();
    this.rulerGesture = false;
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
    input.tapReach = TAP_REACH_VP / this.viewScale;
    input.handleReach = HANDLE_VP * 2 / this.viewScale;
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
    this.shareStrokeEnd();
    const input = this.input;
    if (input !== undefined) {
      if (cancelled) {
        input.cancel();
      } else {
        input.up(Date.now());
      }
    }
    if (this.penDown) {
      this.penUpAt = Date.now();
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
      let redraw = input.tick(now);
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
    if (input === undefined || box === undefined || this.tool !== 'lasso' || !input.hasSelection()) {
      return false;
    }
    const p = this.toPage(x, y);
    const pad = (HANDLE_VP * 2 + ROTATE_GAP_VP) / this.viewScale;
    return p.x >= box.x - pad && p.x <= box.x + box.width + pad && p.y >= box.y - pad &&
      p.y <= box.y + box.height + pad;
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
    const force = this.penDown ? Math.max(0, Math.min(1, pressure)) : -1;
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
    return pagePaint(this.c(), this.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK, this.tintedPages);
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
