// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from '../design/SheetStyle';
import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { KeyCode } from '@kit.InputKit';
import { display, promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { print } from '@kit.BasicServicesKit';
import { CanvasIcons } from '../canvas/CanvasIcons';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { folderOf } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { readingFontCss } from '../design/ReadingFontCss';
import { FontWeights, Size, Spacing, TypeSize, Motion } from '../design/Tokens';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { KnowledgeKeys, settingNumber } from '../knowledge/KnowledgeSettings';
import { Slide, SlideDeck } from 'libinkstead_ohos.so';
import { richBlocksCss } from '../markdown/ReadingPage';
import { fillRendered } from '../markdown/RenderJobs';
import { RenderService } from '../markdown/RenderService';
import { AudienceDisplay } from './AudienceDisplay';
import {
  elapsedText, fitSlide, scrollByScript, SlideFrame, slideAfterSwipe, slidesDocument, stepForKey
} from './SlideLogic';
import { InkToolbarButton } from 'inkdesign';

/** createPdf counts in inches; 13.333 x 7.5 is a 16:9 page at 96 dpi for 1280 px. */
const PDF_WIDTH_IN = 13.333;
const PRINT_API = 14;
const INK_COLOR = '#E5484D'; // ink-content: the presentation stage: black with light text in every theme (a projector)

class InkPoint2 {
  x: number;
  y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

class TempStroke {
  points: InkPoint2[] = [];
  /** When the pen lifted, 0 while drawing. */
  endedAt: number = 0;
}

/** A point of the laser trail and when it was there; a gap separates two touches. */
class LaserPoint {
  x: number;
  y: number;
  at: number;
  gap: boolean;

  constructor(x: number, y: number, at: number, gap: boolean) {
    this.x = x;
    this.y = y;
    this.at = at;
    this.gap = gap;
  }
}

/** The laser trail fades after this long (LRN-11). */
const LASER_FADE_MS = 1500;

function keyName(code: number): string {
  switch (code) {
    case KeyCode.KEYCODE_PAGE_DOWN:
      return 'PageDown';
    case KeyCode.KEYCODE_PAGE_UP:
      return 'PageUp';
    case KeyCode.KEYCODE_DPAD_RIGHT:
      return 'ArrowRight';
    case KeyCode.KEYCODE_DPAD_LEFT:
      return 'ArrowLeft';
    case KeyCode.KEYCODE_DPAD_DOWN:
      return 'ArrowDown';
    case KeyCode.KEYCODE_DPAD_UP:
      return 'ArrowUp';
    case KeyCode.KEYCODE_SPACE:
      return 'Space';
    case KeyCode.KEYCODE_ENTER:
      return 'Enter';
    case KeyCode.KEYCODE_DEL:
      return 'Backspace';
    case KeyCode.KEYCODE_N:
      return 'N';
    case KeyCode.KEYCODE_P:
      return 'P';
    case KeyCode.KEYCODE_ESCAPE:
      return 'Escape';
    default:
      return '';
  }
}

/**
 * Slides from a note (MD-20, LRN-12) in the presentation host (LRN-11): one slide at a time,
 * auto-fitted, with swipes (right goes forward in a right-to-left deck), keys and clickers
 * (Page Up/Down); temporary ink that fades; a laser pointer whose trail fades after 1.5 s; the presenter view (current and next slide, notes,
 * timer) when a second display is connected, with the slide alone on that display; notes hidden
 * while the screen is captured or cast; and the PDF export, one page per slide.
 */
@Component
export struct PresentationView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop notePath: string = '';
  @Prop noteText: string = '';
  /** The whole note as one slide that scrolls (MD-20: a note without slide breaks). */
  @Prop wholeNote: boolean = false;
  onClose: () => void = () => {
  };

  @State deck: SlideDeck = { aspect: '16:9', theme: 'default', rtl: false, slides: [] };
  @State index: number = 0;
  @State frame: SlideFrame = new SlideFrame(0, 0);
  @State nextFrame: SlideFrame = new SlideFrame(0, 0);
  @State presenter: boolean = false;
  @State external: boolean = false;
  @State captured: boolean = false;
  @State inkOn: boolean = false;
  @State laserOn: boolean = false;
  @State controls: boolean = true;
  @State elapsed: string = '0:00';
  @State exporting: boolean = false;
  private web: webview.WebviewController = new webview.WebviewController();
  private nextWeb: webview.WebviewController = new webview.WebviewController();
  private exportWeb: webview.WebviewController = new webview.WebviewController();
  private webReady: boolean = false;
  private nextReady: boolean = false;
  private startedAt: number = 0;
  private clock: number = -1;
  private fadeTimer: number = -1;
  private strokes: TempStroke[] = [];
  private laser: LaserPoint[] = [];
  private laserDown: boolean = false;
  private fadeMs: number = 3000;
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvas: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);
  private audience: AudienceDisplay = new AudienceDisplay();
  private box: number[] = [0, 0];
  /** Where the finger was at the last scroll of the slide. */
  private panY: number = 0;

  aboutToAppear(): void {
    const k = Knowledge.of(getContext(this));
    try {
      this.deck = k.slides(this.notePath, this.noteText);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'slides failed: %{public}s', errorText(e));
    }
    this.fadeMs = settingNumber(k.library(), KnowledgeKeys.SLIDES_FADE, 3) * 1000;
    this.startedAt = Date.now();
    this.clock = setInterval(() => {
      this.elapsed = elapsedText(Date.now() - this.startedAt);
    }, 1000);
    this.watchCapture();
    this.connectExternal();
  }

  aboutToDisappear(): void {
    clearInterval(this.clock);
    clearInterval(this.fadeTimer);
    this.audience.close();
    try {
      display.off('captureStatusChange');
      display.off('add');
      display.off('remove');
    } catch (e) {
      // Listeners were never set.
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.presenter || this.external) {
        this.presenterLayout()
      } else {
        this.slideStage()
      }
      if (this.controls) {
        this.controlBar()
      }
      // The PDF export prints a page with every slide; it is never seen.
      if (this.exporting) {
        Web({ src: '', controller: this.exportWeb })
          .width(1280)
          .height(720)
          .opacity(0)
          .hitTestBehavior(HitTestMode.None)
          .javaScriptAccess(false)
          .onControllerAttached(() => this.loadExport())
          .onPageEnd(() => this.printExport())
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000') // ink-content: the presentation stage: black with light text in every theme (a projector)
    .onKeyEvent((event: KeyEvent) => this.onKey(event))
    .focusable(true)
    .defaultFocus(true)
    .id('presentation')
  }

  @Builder
  slideStage() {
    Stack() {
      Web({ src: '', controller: this.web })
        .width(this.frame.width)
        .height(this.frame.height)
        .javaScriptAccess(true)
        .domStorageAccess(false)
        .fileAccess(true)
        .onlineImageAccess(false)
        .hitTestBehavior(HitTestMode.None)
        .onControllerAttached(() => {
          this.webReady = true;
          this.show();
        })
      Canvas(this.canvas)
        .width(this.frame.width)
        .height(this.frame.height)
        .hitTestBehavior(this.inkOn || this.laserOn ? HitTestMode.Default : HitTestMode.None)
        .onTouch((event: TouchEvent) => this.onInk(event))
    }
    .width('100%')
    .height('100%')
    .onAreaChange((o: Area, n: Area) => this.layout(Number(n.width), Number(n.height)))
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        PanGesture({ direction: PanDirection.Horizontal, distance: 20 })
          .onActionEnd((e: GestureEvent) => {
            if (!this.inkOn && !this.laserOn) {
              this.go(slideAfterSwipe(this.index, this.deck.slides.length, e.offsetX, this.deck.rtl) - this.index);
            }
          }),
        // A slide longer than its frame scrolls: a whole note, or text that doesn't fit at its smallest size.
        PanGesture({ direction: PanDirection.Vertical, distance: 8 })
          .onActionStart(() => {
            this.panY = 0;
          })
          .onActionUpdate((e: GestureEvent) => {
            if (!this.inkOn && !this.laserOn) {
              this.scrollSlide(this.panY - e.offsetY);
              this.panY = e.offsetY;
            }
          }),
        TapGesture()
          .onAction(() => {
            this.controls = !this.controls;
          })
      )
    )
  }

  @Builder
  presenterLayout() {
    Row({ space: Spacing.s4 }) {
      Column({ space: Spacing.s2 }) {
        this.slideStage()
      }
      .layoutWeight(3)
      .height('100%')
      Column({ space: Spacing.s3 }) {
        Text(this.elapsed)
          .fontSize(TypeSize.largeTitle)
          .fontWeight(FontWeights.largeTitle)
          .fontColor('#FFFFFF') // ink-content: the presentation stage: black with light text in every theme (a projector)
          .direction(Direction.Ltr)
        Text(`${this.index + 1} / ${this.deck.slides.length}`)
          .fontSize(TypeSize.subhead)
          .fontColor('#B0B8B9') // ink-content: the presentation stage: black with light text in every theme (a projector)
        Text($r('app.string.kn_next_slide'))
          .fontSize(TypeSize.footnote)
          .fontColor('#B0B8B9') // ink-content: the presentation stage: black with light text in every theme (a projector)
          .width('100%')
        Web({ src: '', controller: this.nextWeb })
          .width('100%')
          .aspectRatio(16 / 9)
          .javaScriptAccess(true)
          .hitTestBehavior(HitTestMode.None)
          .onControllerAttached(() => {
            this.nextReady = true;
            this.show();
          })
        Text($r('app.string.kn_speaker_notes'))
          .fontSize(TypeSize.footnote)
          .fontColor('#B0B8B9') // ink-content: the presentation stage: black with light text in every theme (a projector)
          .width('100%')
        Scroll() {
          Text(this.captured && !this.external ? $r('app.string.kn_notes_hidden') : this.currentNotes())
            .fontSize(TypeSize.body)
            .fontColor('#FFFFFF') // ink-content: the presentation stage: black with light text in every theme (a projector)
            .width('100%')
        }
        .layoutWeight(1)
        .align(Alignment.TopStart)
      }
      .layoutWeight(2)
      .height('100%')
      .padding(Spacing.s4)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  controlBar() {
    Row({ space: Spacing.s2 }) {
      this.barButton(KIcons.cross, $r('app.string.kn_close'), () => this.close())
      this.barButton(KIcons.prev, $r('app.string.kn_previous_slide'), () => this.go(-1), true)
      Text(`${this.index + 1} / ${this.deck.slides.length}`)
        .fontSize(TypeSize.subhead)
        .fontColor('#FFFFFF') // ink-content: the presentation stage: black with light text in every theme (a projector)
        .direction(Direction.Ltr)
      this.barButton(KIcons.next, $r('app.string.kn_next_slide'), () => this.go(1), true)
      Blank()
      this.barButton(KIcons.ink, $r('app.string.kn_temporary_ink'), () => {
        this.inkOn = !this.inkOn;
        if (this.inkOn) {
          this.laserOn = false;
        }
      })
      this.barButton(CanvasIcons.laser, $r('app.string.tool_laser'), () => {
        this.laserOn = !this.laserOn;
        if (this.laserOn) {
          this.inkOn = false;
        }
      })
      if (!this.external) {
        this.barButton(KIcons.present, $r('app.string.kn_presenter_view'), () => {
          this.presenter = !this.presenter;
        })
      }
      this.barButton(KIcons.archive, $r('app.string.kn_export_pdf'), () => this.startExport())
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .backgroundColor('#99000000') // ink-content: the presentation stage: black with light text in every theme (a projector)
  }

  @Builder
  barButton(icon: string, label: Resource, action: () => void, directional: boolean = false) {
    // The stage is always dark, so the bar uses the dark theme; ink, laser and the presenter view
    // are on while they are.
    InkToolbarButton({
      icon: icon,
      label: label,
      directional: directional,
      on: this.barOn(icon),
      theme: 'dark',
      onTap: action
    })
  }

  /** Ink, laser and presenter view are toggles; the other bar buttons are actions. */
  private barOn(icon: string): boolean | undefined {
    if (icon === KIcons.ink) {
      return this.inkOn;
    }
    if (icon === CanvasIcons.laser) {
      return this.laserOn;
    }
    return icon === KIcons.present ? this.presenter : undefined;
  }

  // Slides

  private layout(w: number, h: number): void {
    this.box = [w, h];
    this.frame = fitSlide(w, h, this.deck.aspect);
    this.clearInk();
  }

  private slideHtml(slides: Slide[], forPrint: boolean): string {
    const service = RenderService.shared();
    const theme = this.deck.theme === 'dark' ? 'dark' : 'light';
    const filled = slides.map((s: Slide): Slide => {
      return {
        start: s.start,
        end: s.end,
        notes: s.notes,
        html: fillRendered(s.html, theme, (key: string) => {
          const r = service.output(key);
          return r === undefined ? '' : r.output;
        })
      };
    });
    const css = `${readingFontCss()}\n${richBlocksCss(inkColors(this.colorMode))}`;
    return slidesDocument(filled, this.deck.theme, this.deck.aspect, this.deck.rtl, AppSettings.languageTag(), css,
      forPrint, this.wholeNote);
  }

  private show(): void {
    const slides = this.deck.slides;
    if (slides.length === 0) {
      return;
    }
    const i = Math.max(0, Math.min(slides.length - 1, this.index));
    const doc = this.slideHtml([slides[i]], false);
    if (this.webReady) {
      try {
        this.web.loadData(doc, 'text/html', 'UTF-8', undefined, undefined);
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'slide load failed: %{public}s', errorText(e));
      }
    }
    if (this.nextReady && (this.presenter || this.external)) {
      const next = i + 1 < slides.length ? this.slideHtml([slides[i + 1]], false) :
        '<html><body style="background:#000"></body></html>';
      try {
        this.nextWeb.loadData(next, 'text/html', 'UTF-8', undefined, undefined);
      } catch (e) {
        // The preview is a nicety.
      }
    }
    this.audience.show(doc);
  }

  private go(step: number): void {
    const next = Math.max(0, Math.min(this.deck.slides.length - 1, this.index + step));
    if (next !== this.index) {
      this.index = next;
      this.clearInk();
      this.show();
    }
  }

  /** Scrolls the slide here and on the second display; a slide that fits stays. */
  private scrollSlide(dy: number): void {
    try {
      this.web.runJavaScript(scrollByScript(dy)).then((at: string) => {
        this.audience.scrollTo(Number(at));
      }).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'slide scroll failed: %{public}s', e.message);
      });
    } catch (e) {
      // The web view is not ready yet.
    }
  }

  private currentNotes(): string {
    const s = this.deck.slides;
    return this.index < s.length ? s[this.index].notes : '';
  }

  private onKey(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) {
      return false;
    }
    const name = keyName(event.keyCode);
    if (name === 'Escape') {
      this.close();
      return true;
    }
    const step = stepForKey(name);
    if (step !== 0) {
      if (this.wholeNote) {
        // One slide: the keys and clickers go down and up in it, most of a frame at a time.
        this.scrollSlide(step * this.frame.height * 0.8);
      } else {
        this.go(step);
      }
      return true;
    }
    return false;
  }

  private close(): void {
    this.audience.close();
    this.onClose();
  }

  // Temporary ink (LRN-12): strokes fade a few seconds after the pen lifts and go with the slide.

  private onInk(event: TouchEvent): void {
    if (this.laserOn) {
      this.onLaser(event);
      return;
    }
    if (!this.inkOn || event.touches.length === 0) {
      return;
    }
    const t = event.touches[0];
    if (event.type === TouchType.Down) {
      const s = new TempStroke();
      s.points.push(new InkPoint2(t.x, t.y));
      this.strokes.push(s);
      this.startFade();
    } else if (event.type === TouchType.Move && this.strokes.length > 0) {
      this.strokes[this.strokes.length - 1].points.push(new InkPoint2(t.x, t.y));
      this.drawInk();
    } else if ((event.type === TouchType.Up || event.type === TouchType.Cancel) && this.strokes.length > 0) {
      this.strokes[this.strokes.length - 1].endedAt = Date.now();
    }
  }

  /** The laser (LRN-11): a red dot while touching and a trail that fades; nothing is kept. */
  private onLaser(event: TouchEvent): void {
    if (event.touches.length === 0) {
      return;
    }
    const t = event.touches[0];
    const now = Date.now();
    if (event.type === TouchType.Down) {
      this.laserDown = true;
      this.laser.push(new LaserPoint(t.x, t.y, now, true));
      this.startFade();
    } else if (event.type === TouchType.Move) {
      this.laser.push(new LaserPoint(t.x, t.y, now, false));
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.laserDown = false;
    }
  }

  private startFade(): void {
    clearInterval(this.fadeTimer);
    this.fadeTimer = setInterval(() => {
      const now = Date.now();
      this.strokes = this.strokes.filter((s: TempStroke) => s.endedAt === 0 || now - s.endedAt < this.fadeMs);
      this.laser = this.laser.filter((p: LaserPoint) => now - p.at < LASER_FADE_MS);
      this.drawInk();
      if (this.strokes.length === 0 && this.laser.length === 0 && !this.laserDown) {
        clearInterval(this.fadeTimer);
      }
    }, 30);
  }

  private drawInk(): void {
    const ctx = this.canvas;
    const now = Date.now();
    ctx.clearRect(0, 0, this.frame.width, this.frame.height);
    ctx.lineWidth = 4;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.strokeStyle = INK_COLOR;
    for (const s of this.strokes) {
      if (s.points.length === 0) {
        continue;
      }
      const left = s.endedAt === 0 ? 1 : Math.max(0, 1 - (now - s.endedAt) / this.fadeMs);
      ctx.globalAlpha = Math.min(1, left * 1.5);
      ctx.beginPath();
      ctx.moveTo(s.points[0].x, s.points[0].y);
      for (const p of s.points) {
        ctx.lineTo(p.x, p.y);
      }
      ctx.stroke();
    }
    this.drawLaser(ctx, now);
    ctx.globalAlpha = 1;
  }

  private drawLaser(ctx: CanvasRenderingContext2D, now: number): void {
    ctx.lineWidth = 4;
    for (let i = 1; i < this.laser.length; i++) {
      const a = this.laser[i - 1];
      const b = this.laser[i];
      if (b.gap) {
        continue;
      }
      ctx.globalAlpha = Math.max(0, 1 - (now - b.at) / LASER_FADE_MS) * 0.8;
      ctx.beginPath();
      ctx.moveTo(a.x, a.y);
      ctx.lineTo(b.x, b.y);
      ctx.stroke();
    }
    const last = this.laser.length > 0 ? this.laser[this.laser.length - 1] : undefined;
    if (this.laserDown && last !== undefined) {
      ctx.fillStyle = INK_COLOR;
      ctx.globalAlpha = 0.3;
      ctx.beginPath();
      ctx.arc(last.x, last.y, 12, 0, Math.PI * 2);
      ctx.fill();
      ctx.globalAlpha = 1;
      ctx.beginPath();
      ctx.arc(last.x, last.y, 5, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  private clearInk(): void {
    this.strokes = [];
    this.laser = [];
    try {
      this.canvas.clearRect(0, 0, Math.max(1, this.frame.width), Math.max(1, this.frame.height));
    } catch (e) {
      // The canvas is not ready yet.
    }
  }

  // Screen capture (LRN-11) and the second display.

  private watchCapture(): void {
    try {
      this.captured = display.isCaptured();
      display.on('captureStatusChange', (on: boolean) => {
        this.captured = on;
      });
    } catch (e) {
      this.captured = false;
    }
  }

  private connectExternal(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    this.audience.open(ctx).then((ok: boolean) => {
      this.external = ok;
      if (ok) {
        this.show();
      }
    });
    try {
      display.on('add', () => {
        this.audience.open(ctx).then((ok: boolean) => {
          this.external = ok;
          this.show();
        });
      });
      display.on('remove', () => {
        this.audience.close();
        this.external = false;
      });
    } catch (e) {
      // No display events on this device.
    }
  }

  // PDF export (MD-20 step 6): the web view prints every slide, one page each.

  private startExport(): void {
    this.exporting = true;
  }

  private loadExport(): void {
    try {
      this.exportWeb.loadData(this.slideHtml(this.deck.slides, true), 'text/html', 'UTF-8', undefined, undefined);
    } catch (e) {
      this.exportFailed(e);
    }
  }

  private printExport(): void {
    if (deviceInfo.sdkApiVersion >= PRINT_API) {
      const heightIn = PDF_WIDTH_IN / (this.deck.aspect === '4:3' ? 4 / 3 : this.deck.aspect === '16:10' ? 1.6 : 16 / 9);
      const config: webview.PdfConfiguration = {
        width: PDF_WIDTH_IN,
        height: heightIn,
        marginTop: 0,
        marginBottom: 0,
        marginLeft: 0,
        marginRight: 0,
        shouldPrintBackground: true
      };
      try {
        this.exportWeb.createPdf(config).then((data: webview.PdfData) => {
          this.savePdf(data.pdfArrayBuffer());
        }).catch((e: BusinessError) => this.printAdapter());
        return;
      } catch (e) {
        this.printAdapter();
        return;
      }
    }
    this.printAdapter();
  }

  /** Before API 14: the system print dialog, which can save as PDF. */
  private printAdapter(): void {
    try {
      const adapter = this.exportWeb.createWebPrintDocumentAdapter(this.pdfName());
      print.print(this.pdfName(), adapter, {}, getContext(this)).then(() => {
        this.exporting = false;
      }).catch((e: BusinessError) => this.exportFailed(e));
    } catch (e) {
      this.exportFailed(e);
    }
  }

  private pdfName(): string {
    const name = this.notePath.substring(this.notePath.lastIndexOf('/') + 1).replace(/\.md$/i, '');
    return `${name} slides.pdf`;
  }

  private savePdf(bytes: Uint8Array): void {
    const context = getContext(this);
    const dir = `${context.cacheDir}/slides`;
    const tmp = `${dir}/${this.pdfName()}`;
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const file = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
      } finally {
        fs.closeSync(file);
      }
      LibraryApi.of(context).importFile(tmp, folderOf(this.notePath));
      bumpLibrary();
      fs.unlinkSync(tmp);
      inkToast({ message: $r('app.string.kn_pdf_saved', this.pdfName()), duration: Motion.toastHold });
    } catch (e) {
      this.exportFailed(e);
    }
    this.exporting = false;
  }

  private exportFailed(e: Object): void {
    hilog.error(0x0000, 'Inkstead', 'slides PDF failed: %{public}s', errorText(e));
    this.exporting = false;
    try {
      inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    } catch (err) {
      // Nothing more to do.
    }
  }
}
