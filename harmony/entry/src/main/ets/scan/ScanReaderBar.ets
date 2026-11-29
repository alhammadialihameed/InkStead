// SPDX-License-Identifier: GPL-3.0-or-later

import { i18n } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { appLibrary } from '../core/CoreBridge';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { PdfSession } from '../document/PdfSession';
import { canRecognize, recognitionLanguages, ScanOcr } from './ScanOcr';
import { OcrState, SCAN_BAR_SAMPLE, scanBarAsks } from './ScanModel';
import { recognizedMessage } from './ScanSave';
import { InkButton, InkButtonVariant } from 'inkdesign';
import { DocumentPrefs } from '../document/DocumentPrefs';

/** Files whose "Recognize text?" bar was answered Not now, while the app runs. */
const dismissed: Set<string> = new Set();

/**
 * The bar under the reader's title for a scanned PDF (flow 10): "This looks like a scan.
 * Recognize text?" with the languages, Not now and Recognize (Result A1); while the text is
 * recognized, "Recognizing text · page N of M" with Pause (Result A2); a toast when it is done.
 * Shows nothing where the device cannot recognize text. [ask] changes for More › Recognize text.
 */
@Component
export struct ScanReaderBar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop docPath: string = '';
  @Prop page: number = 0;
  @Prop @Watch('onAsk') ask: number = 0;
  session: PdfSession | undefined = undefined;
  /** A page's recognized words are stored: the reader reads its text again. */
  onPageReady: (page: number) => void = () => {
  };
  onMessage: (message: string) => void = () => {
  };
  /** Whether the PDF looks like a scan, for More › Recognize text. */
  onScanLike: (scanLike: boolean) => void = () => {
  };
  @State offer: boolean = false;
  @State state: OcrState | undefined = undefined;
  private watching: boolean = false;
  private listener: (path: string, page: number) => void = (path: string, page: number) => this.heard(path, page);

  aboutToAppear(): void {
    if (!canRecognize()) {
      return;
    }
    ScanOcr.listen(this.listener);
    const now = ScanOcr.state(this.docPath);
    if (ScanOcr.isRunning(this.docPath) && now !== undefined) {
      // A scan just saved with Recognize text on: its pages are being read already.
      this.state = new OcrState(now.done, now.total, now.running, now.paused);
      this.watching = true;
      this.onScanLike(true);
      return;
    }
    this.check();
  }

  aboutToDisappear(): void {
    ScanOcr.unlisten(this.listener);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }

  /** Result A1: the first pages have no text of their own and none was recognized yet. */
  private check(): void {
    const s = this.session;
    if (s === undefined || s.pageCount <= 0) {
      return;
    }
    try {
      const sample = Math.min(SCAN_BAR_SAMPLE, s.pageCount);
      let own = 0;
      for (let p = 0; p < sample; p++) {
        if (s.hasOwnText(p)) {
          own++;
        }
      }
      const done = Number(appLibrary(getContext(this)).ocrProgress(this.docPath, s.pageCount, []).done);
      this.onScanLike(own === 0);
      // Settings › PDF and ePub › Offer to recognize text in scans turns the question off.
      this.offer = DocumentPrefs.load(getContext(this)).offerOcr &&
        scanBarAsks(sample, own, done, dismissed.has(this.docPath));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'scan bar: check failed');
    }
  }

  onAsk(): void {
    if (this.ask > 0 && canRecognize()) {
      this.start();
    }
  }

  private start(): void {
    this.offer = false;
    this.watching = true;
    ScanOcr.startPdf(appLibrary(getContext(this)), this.docPath, this.page).catch(() => {
      hilog.warn(0x0000, 'Inkstead', 'scan bar: recognition stopped');
    });
  }

  private heard(path: string, page: number): void {
    if (path !== this.docPath) {
      return;
    }
    if (page >= 0) {
      this.onPageReady(page);
    }
    const s = ScanOcr.state(path);
    if (s === undefined) {
      return;
    }
    this.state = new OcrState(s.done, s.total, s.running, s.paused);
    if (s.running) {
      this.watching = true;
    } else if (this.watching && !ScanOcr.isRunning(path)) {
      this.watching = false;
      if (s.finished()) {
        this.onMessage(recognizedMessage(getContext(this), s.done));
      } else {
        this.onMessage(this.text($r('app.string.sc_ocr_failed')));
      }
    }
  }

  private text(res: Resource, ...args: (string | number)[]): string {
    try {
      return getContext(this).resourceManager.getStringSync(res.id, ...args);
    } catch (e) {
      return '';
    }
  }

  private plural(res: Resource, n: number): string {
    try {
      return getContext(this).resourceManager.getPluralStringValueSync(res.id, n);
    } catch (e) {
      return String(n);
    }
  }

  /** "English, Arabic": the languages stored with the words. */
  private languageNames(): string {
    const ui = AppSettings.languageTag();
    return recognitionLanguages().map((tag: string) => {
      try {
        return i18n.System.getDisplayLanguage(tag, ui, true);
      } catch (e) {
        return tag;
      }
    }).join(', ');
  }

  private showsProgress(): boolean {
    const s = this.state;
    return s !== undefined && (s.running || s.paused) && !s.finished();
  }

  build() {
    Column() {
      if (this.showsProgress()) {
        this.progressBar(this.state as OcrState)
        Divider().color(this.c().outline)
      } else if (this.offer) {
        this.askBar()
        Divider().color(this.c().outline)
      }
    }
    .width('100%')
  }

  /** Result A2: the page under way, how many are ready, and Pause. */
  @Builder
  progressBar(s: OcrState) {
    Row({ space: Spacing.s3 }) {
      if (!s.paused) {
        LoadingProgress()
          .width(22)
          .height(22)
          .color(this.c().accent)
      }
      Column({ space: 2 }) {
        Text(s.paused ? this.text($r('app.string.sc_ocr_paused'), s.done, s.total) :
          this.text($r('app.string.sc_ocr_title'), s.current(), s.total))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onAccentContainer)
          .id('scanOcrTitle')
        Text(s.done === 0 ? this.text($r('app.string.sc_ocr_first')) : this.plural($r('app.plural.sc_ocr_ready'), s.done))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onAccentContainer)
        Progress({ value: s.fraction() * 100, total: 100, type: ProgressType.Linear })
          .color(this.c().accent)
          .backgroundColor(this.c().surfaceRaised)
          .width('100%')
          .accessibilityText(this.text($r('app.string.sc_ocr_title'), s.current(), s.total))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkButton({
        label: s.paused ? $r('app.string.sc_resume') : $r('app.string.sc_pause'),
        variant: InkButtonVariant.SECONDARY,
        controlId: 'scanOcrPause',
        onTap: () => {
          if (s.paused) {
            ScanOcr.resume(this.docPath);
          } else {
            ScanOcr.pause(this.docPath);
          }
        }
      })
    }
    .width('100%')
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .backgroundColor(this.c().accentContainer)
    .id('scanOcrBar')
  }

  /** Result A1: "This looks like a scan. Recognize text?" */
  @Builder
  askBar() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.scan, color: this.c().onSurface, iconSize: 20 })
      Column({ space: 2 }) {
        Text($r('app.string.sc_bar_title'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text($r('app.string.sc_bar_sub'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(this.languageNames())
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
        .accessibilityText(this.text($r('app.string.sc_languages'), this.languageNames()))
      InkButton({
        label: $r('app.string.sc_not_now'),
        variant: InkButtonVariant.QUIET,
        controlId: 'scanAskNotNow',
        onTap: () => {
          dismissed.add(this.docPath);
          this.offer = false;
          this.onMessage(this.text($r('app.string.sc_later')));
        }
      })
      InkButton({
        label: $r('app.string.sc_bar_recognize'),
        variant: InkButtonVariant.PRIMARY,
        controlId: 'scanAskRecognize',
        onTap: () => this.start()
      })
    }
    .width('100%')
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .backgroundColor(this.c().warningContainer)
    .id('scanAskBar')
  }
}
