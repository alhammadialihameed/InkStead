// SPDX-License-Identifier: GPL-3.0-or-later

import { RENDER_ORIGIN, renderAssetPath, renderMime } from './RenderJobs';
import { RenderService } from './RenderService';

/** Only the packaged page, its vendor files and inline data may load in the render page. */
function allowed(url: string): boolean {
  return url.startsWith(RENDER_ORIGIN) || url.startsWith('data:') || url.startsWith('about:') ||
    url.startsWith('blob:');
}

function failed(code: number, reason: string): WebResourceResponse {
  const r = new WebResourceResponse();
  r.setResponseCode(code);
  r.setReasonMessage(reason);
  r.setResponseMimeType('text/plain');
  r.setResponseEncoding('utf-8');
  r.setResponseData('');
  r.setResponseIsReady(true);
  return r;
}

/**
 * The hidden web view of the render service. Put one in each screen that renders formulas or
 * diagrams (the Markdown editor holds one for the live and reading views and for slides). It
 * takes no input and is never seen: it sits behind the content at zero opacity.
 */
@Component
export struct RenderHost {
  @Prop dark: boolean = false;
  private service: RenderService = RenderService.shared();

  aboutToDisappear(): void {
    this.service.onDetached();
  }

  /** A file of rawfile/render, for a request under RENDER_ORIGIN. */
  private serve(path: string): WebResourceResponse {
    try {
      const bytes: Uint8Array = getContext(this).resourceManager.getRawFileContentSync(path);
      const r = new WebResourceResponse();
      r.setResponseData(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer);
      r.setResponseMimeType(renderMime(path));
      r.setResponseEncoding('utf-8');
      r.setResponseCode(200);
      r.setReasonMessage('OK');
      r.setResponseIsReady(true);
      return r;
    } catch (e) {
      return failed(404, 'Not Found');
    }
  }

  build() {
    Web({ src: RenderService.pageUrl(), controller: this.service.controller })
      .width(1200)
      .height(1600)
      .opacity(0)
      .hitTestBehavior(HitTestMode.None)
      .focusable(false)
      .accessibilityLevel('no-hide-descendants')
      .javaScriptAccess(true)
      .domStorageAccess(false)
      .fileAccess(false)
      .onlineImageAccess(false)
      .geolocationAccess(false)
      .javaScriptProxy({
        object: this.service.bridge,
        name: 'inksteadHost',
        methodList: ['done'],
        controller: this.service.controller
      })
      .onControllerAttached(() => this.service.onAttached())
      .onPageEnd(() => this.service.onPageReady())
      .onErrorReceive((event: OnErrorReceiveEvent) => {
        if (event.request.isMainFrame()) {
          this.service.onPageMissing(this.dark);
        }
      })
      .onHttpErrorReceive((event: OnHttpErrorReceiveEvent) => {
        if (event.request.isMainFrame()) {
          this.service.onPageMissing(this.dark);
        }
      })
      .onLoadIntercept((event: OnLoadInterceptEvent) => !allowed(event.data.getRequestUrl()))
      .onInterceptRequest((event: OnInterceptRequestEvent) => {
        const url = event.request.getRequestUrl();
        const path = renderAssetPath(url);
        if (path.length > 0) {
          return this.serve(path);
        }
        if (url.startsWith(RENDER_ORIGIN)) {
          return failed(404, 'Not Found');
        }
        if (allowed(url)) {
          return null;
        }
        return failed(403, 'Blocked');
      })
      .id('renderHost')
  }
}
