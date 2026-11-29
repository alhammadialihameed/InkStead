// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { webview } from '@kit.ArkWeb';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, errorText } from '../core/CoreBridge';
import { bytesOf, importPrintedWebPage, importWebPage } from '../core/DocumentBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { decodeScriptResult, WebImportFailure, webImportFailureOf, webPdfFileName, webSavedStamp } from './DocModel';
import { InkButton, InkButtonVariant } from 'inkdesign';

// Web page to PDF (DOC-12). A hidden, private web view loads the page so scripts can build it.
// Two routes:
// - Text (the default, Q-DOC-4): the rendered HTML goes to the core, which lays the readable
//   text out in Inkstead Text (Arabic shaped) and writes `<title>.pdf` into the folder, with
//   source-url and saved in its front matter. The core writes this PDF itself, without PDFium,
//   so it works on HarmonyOS.
// - Full page: the web view prints the page to PDF (ArkWeb createPdf, API 14 and later), the
//   PDF is imported like a file and the core gets source-url and saved with setDocumentMeta.
//   When printing is not available or fails, the text route saves the page instead.

/** The page gets this long to load before whatever has loaded is saved. */
const LOAD_LIMIT_MS = 15000;
/** Pages often fill in after the load event; wait a moment before reading them. */
const SETTLE_MS = 800;
const READ_HTML = '(function(){return document.documentElement ? document.documentElement.outerHTML : "";})()';
const READ_TEXT_LENGTH = '(function(){return document.body ? document.body.innerText.trim().length : 0;})()';
/** createPdf counts in inches: A4 with 1 cm margins. */
const A4_WIDTH_IN = 8.27;
const A4_HEIGHT_IN = 11.69;
const MARGIN_IN = 0.39;
/** ArkWeb createPdf needs API 14. */
const PRINT_API = 14;

@Component
export struct WebPageImport {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop url: string = '';
  @Prop parent: string = '';
  /** Print the page as it looks (images, layout) instead of the core's text PDF. */
  @Prop fullPage: boolean = false;
  onDone: (item: LibraryItem) => void = () => {
  };
  onFail: (reason: WebImportFailure, message: string) => void = () => {
  };
  onCancel: () => void = () => {
  };
  private controller: webview.WebviewController = new webview.WebviewController();
  private finished: boolean = false;
  private pageEnded: boolean = false;
  /** Cancelled, or taken off the screen: late results are dropped. */
  private gone: boolean = false;
  private limitTimer: number = -1;
  private settleTimer: number = -1;

  aboutToAppear(): void {
    this.limitTimer = setTimeout(() => this.capture(), LOAD_LIMIT_MS);
  }

  aboutToDisappear(): void {
    this.finished = true;
    this.gone = true;
    clearTimeout(this.limitTimer);
    clearTimeout(this.settleTimer);
  }

  build() {
    Stack() {
      // Laid out at a desktop-like width so the page picks its normal layout; never seen.
      Web({ src: this.url, controller: this.controller, incognitoMode: true })
        .width(1024)
        .height(1366)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(false)
        .opacity(0)
        .hitTestBehavior(HitTestMode.None)
        .position({ x: 0, y: 0 })
        .onPageEnd(() => {
          this.pageEnded = true;
          clearTimeout(this.settleTimer);
          this.settleTimer = setTimeout(() => this.capture(), SETTLE_MS);
        })
        .onErrorReceive((event) => {
          if (event !== undefined && event.request.isMainFrame()) {
            this.fail('load', event.error.getErrorInfo());
          }
        })

      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)

      Column({ space: Spacing.s4 }) {
        LoadingProgress()
          .width(40)
          .height(40)
          .color(this.c().accent)
        Text($r('app.string.web_import_saving'))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text(this.url)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        InkButton({
          label: $r('app.string.cancel'),
          variant: InkButtonVariant.QUIET,
          onTap: () => {
            this.finished = true;
            this.gone = true;
            this.onCancel();
          }
        })
      }
      .width('80%')
      .constraintSize({ maxWidth: 420 })
      .padding(Spacing.s6)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .height('100%')
    .clip(true)
  }

  private capture(): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    clearTimeout(this.limitTimer);
    clearTimeout(this.settleTimer);
    this.readPage().then((html: string) => {
      if (this.isGone()) {
        return;
      }
      if (html.length === 0) {
        // Nothing arrived before the time limit: the page did not load; else it is empty.
        this.onFail(this.pageEnded ? 'empty' : 'load', 'empty page');
        return;
      }
      const finalUrl = this.currentUrl();
      if (this.fullPage && printingAvailable()) {
        this.printPage(finalUrl, html);
      } else {
        this.saveText(finalUrl, html);
      }
    }).catch((e: BusinessError) => {
      if (this.isGone()) {
        return;
      }
      hilog.error(0x0000, 'Inkstead', 'web import: reading the page failed: %{public}s', e.message);
      this.onFail(this.pageEnded ? 'save' : 'load', e.message);
    });
  }

  /** The page's HTML, or '' when it shows no text (the full-page route keeps any page). */
  private async readPage(): Promise<string> {
    const html = decodeScriptResult(await this.controller.runJavaScript(READ_HTML));
    if (html.length === 0 || this.fullPage) {
      return html;
    }
    const textLength = Number(decodeScriptResult(await this.controller.runJavaScript(READ_TEXT_LENGTH)));
    return isNaN(textLength) || textLength > 0 ? html : '';
  }

  /** The core's text PDF. */
  private saveText(url: string, html: string): void {
    if (this.isGone()) {
      return;
    }
    try {
      this.onDone(importWebPage(appLibrary(getContext(this)), url, html, this.parent));
    } catch (e) {
      const message = errorText(e);
      hilog.error(0x0000, 'Inkstead', 'importWebPage failed: %{public}s', message);
      this.onFail(webImportFailureOf(message), message);
    }
  }

  /** The web view's own PDF of the page; the text route when printing fails. */
  private printPage(url: string, html: string): void {
    const config: webview.PdfConfiguration = {
      width: A4_WIDTH_IN,
      height: A4_HEIGHT_IN,
      marginTop: MARGIN_IN,
      marginBottom: MARGIN_IN,
      marginLeft: MARGIN_IN,
      marginRight: MARGIN_IN,
      shouldPrintBackground: true
    };
    let title = '';
    try {
      title = this.controller.getTitle();
    } catch (e) {
      // The host stands in for a missing title.
    }
    let printing: Promise<webview.PdfData>;
    try {
      printing = this.controller.createPdf(config);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'web import: createPdf unavailable, saving the text: %{public}s', errorText(e));
      this.saveText(url, html);
      return;
    }
    printing.then((data: webview.PdfData) => {
      if (this.isGone()) {
        return;
      }
      const bytes = bytesOf(data === undefined || data === null ? null : data.pdfArrayBuffer());
      if (bytes.byteLength === 0) {
        hilog.warn(0x0000, 'Inkstead', 'web import: the printed PDF is empty, saving the text');
        this.saveText(url, html);
        return;
      }
      this.importPrinted(url, title, bytes, html);
    }).catch((e: BusinessError) => {
      if (this.isGone()) {
        return;
      }
      hilog.warn(0x0000, 'Inkstead', 'web import: createPdf failed (%{public}d), saving the text', e.code);
      this.saveText(url, html);
    });
  }

  private importPrinted(url: string, title: string, bytes: ArrayBuffer, html: string): void {
    const context = getContext(this);
    const dir = `${context.cacheDir}/webpdf`;
    const tmp = `${dir}/${webPdfFileName(title, url)}`;
    let written = false;
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const file = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, bytes);
      } finally {
        fs.closeSync(file);
      }
      written = true;
      this.onDone(importPrintedWebPage(appLibrary(context), tmp, this.parent, url, webSavedStamp(Date.now())));
    } catch (e) {
      const message = errorText(e);
      hilog.error(0x0000, 'Inkstead', 'web import: saving the printed PDF failed: %{public}s', message);
      if (written) {
        this.onFail('save', message);
      } else {
        this.saveText(url, html);
      }
    }
    try {
      fs.unlinkSync(tmp);
    } catch (e) {
      // Never written, or already gone.
    }
  }

  private currentUrl(): string {
    try {
      const u = this.controller.getUrl();
      return u !== undefined && u !== null && u.length > 0 ? u : this.url;
    } catch (e) {
      // Keep the typed address.
      return this.url;
    }
  }

  /** Cancelled or closed while the page was being read or printed. */
  private isGone(): boolean {
    return this.gone;
  }

  private fail(reason: WebImportFailure, message: string): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    clearTimeout(this.limitTimer);
    clearTimeout(this.settleTimer);
    this.onFail(reason, message);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** ArkWeb prints pages to PDF from API 14 on; the app still runs on API 12. */
function printingAvailable(): boolean {
  try {
    return deviceInfo.sdkApiVersion >= PRINT_API;
  } catch (e) {
    return false;
  }
}
