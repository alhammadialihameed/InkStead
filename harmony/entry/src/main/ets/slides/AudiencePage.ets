// SPDX-License-Identifier: GPL-3.0-or-later

import { webview } from '@kit.ArkWeb';
import { AUDIENCE_SCROLL_KEY, AUDIENCE_SLIDE_KEY } from './AudienceDisplay';
import { scrollToScript } from './SlideLogic';

/** What the second display shows during a presentation: the current slide, nothing else. */
@Entry
@Component
struct AudiencePage {
  @StorageProp(AUDIENCE_SLIDE_KEY) @Watch('onSlide') slide: string = '';
  @StorageProp(AUDIENCE_SCROLL_KEY) @Watch('onSlideScroll') slideScroll: number = 0;
  private controller: webview.WebviewController = new webview.WebviewController();
  private ready: boolean = false;

  onSlide(): void {
    if (this.ready && this.slide.length > 0) {
      try {
        this.controller.loadData(this.slide, 'text/html', 'UTF-8', undefined, undefined);
      } catch (e) {
        // The next slide tries again.
      }
    }
  }

  onSlideScroll(): void {
    if (!this.ready) {
      return;
    }
    try {
      this.controller.runJavaScript(scrollToScript(this.slideScroll)).catch(() => {
        // The next scroll tries again.
      });
    } catch (e) {
      // The web view is going away.
    }
  }

  build() {
    Stack() {
      Web({ src: '', controller: this.controller })
        .width('100%')
        .height('100%')
        .javaScriptAccess(true)
        .fileAccess(true)
        .onlineImageAccess(false)
        .hitTestBehavior(HitTestMode.None)
        .onControllerAttached(() => {
          this.ready = true;
          this.onSlide();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000') // ink-content: the presentation stage is black on the audience screen
  }
}
