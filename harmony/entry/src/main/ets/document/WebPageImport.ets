// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { appLibrary, errorText } from '../core/CoreBridge';
import { importWebPage } from '../core/DocumentBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';

// Web page to PDF (DOC-12) through the core's HTML route (Q-DOC-4): a hidden, private web view
// loads the page so scripts can build it, then hands the rendered HTML to the core, which
// writes the PDF into the folder.

/** The page gets this long to load before whatever has loaded is saved. */
const LOAD_LIMIT_MS = 15000;
/** Pages often fill in after the load event; wait a moment before reading them. */
const SETTLE_MS = 800;
const READ_HTML = '(function(){return document.documentElement ? document.documentElement.outerHTML : "";})()';

@Component
export struct WebPageImport {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop url: string = '';
  @Prop parent: string = '';
  onDone: (item: LibraryItem) => void = () => {
  };
  onFail: (message: string) => void = () => {
  };
  onCancel: () => void = () => {
  };
  private controller: webview.WebviewController = new webview.WebviewController();
  private finished: boolean = false;
  private limitTimer: number = -1;
  private settleTimer: number = -1;

  aboutToAppear(): void {
    this.limitTimer = setTimeout(() => this.capture(), LOAD_LIMIT_MS);
  }

  aboutToDisappear(): void {
    this.finished = true;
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
          clearTimeout(this.settleTimer);
          this.settleTimer = setTimeout(() => this.capture(), SETTLE_MS);
        })
        .onErrorReceive((event) => {
          if (event !== undefined && event.request.isMainFrame()) {
            this.fail(event.error.getErrorInfo());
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
        Button($r('app.string.cancel'))
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.finished = true;
            this.onCancel();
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
    this.controller.runJavaScript(READ_HTML).then((result: string) => {
      // The result arrives JSON encoded.
      let html = '';
      try {
        html = JSON.parse(result) as string;
      } catch (e) {
        html = result;
      }
      if (html === undefined || html === null || html.length === 0) {
        this.onFail('empty page');
        return;
      }
      let finalUrl = this.url;
      try {
        finalUrl = this.controller.getUrl();
      } catch (e) {
        // Keep the typed address.
      }
      try {
        this.onDone(importWebPage(appLibrary(getContext(this)), finalUrl, html, this.parent));
      } catch (e) {
        hilog.error(0x0000, 'Inkstead', 'importWebPage failed: %{public}s', errorText(e));
        this.onFail(errorText(e));
      }
    }).catch((e: BusinessError) => {
      this.onFail(e.message);
    });
  }

  private fail(message: string): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.onFail(message);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
