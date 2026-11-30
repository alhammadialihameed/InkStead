// SPDX-License-Identifier: GPL-3.0-or-later

import { webview } from '@kit.ArkWeb';
import { AUDIENCE_SLIDE_KEY } from './AudienceDisplay';

/** What the second display shows during a presentation: the current slide, nothing else. */
@Entry
@Component
struct AudiencePage {
  @StorageProp(AUDIENCE_SLIDE_KEY) @Watch('onSlide') slide: string = '';
  /** Inkstead is locked, or its lock is on and it was left: every window locks together, this one too (UI-26). */
  @StorageProp('inkstead.appCovered') covered: boolean = true;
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

  build() {
    Stack() {
      Web({ src: '', controller: this.controller })
        .width('100%')
        .height('100%')
        .javaScriptAccess(true)
        .fileAccess(true)
        .onlineImageAccess(false)
        .hitTestBehavior(HitTestMode.None)
        .visibility(this.covered ? Visibility.Hidden : Visibility.Visible)
        .onControllerAttached(() => {
          this.ready = true;
          this.onSlide();
        })
      if (this.covered) {
        // Nothing of the slide, from the first frame.
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#000000') // ink-content: the presentation stage is black on the audience screen
          .id('audienceCovered')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000') // ink-content: the presentation stage is black on the audience screen
  }
}
