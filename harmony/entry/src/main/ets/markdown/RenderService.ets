// SPDX-License-Identifier: GPL-3.0-or-later

import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { Knowledge, svgToPng } from '../knowledge/KnowledgeCore';
import { cachedRenderResult, fallbackRenderPage, jobScript, MermaidTheme, PageJob, parseRenderResult,
  RENDER_ORIGIN, renderKey, RenderResult } from './RenderJobs';

// The render service (Q-MD-3): one hidden ArkWeb page with KaTeX and Mermaid from
// rawfile/render (copied from tools/render-service and the vendor folder by
// harmony/scripts/copy-render-assets.sh), served under RENDER_ORIGIN by RenderHost. Jobs run one
// at a time; output (KaTeX HTML or Mermaid SVG) goes to the core's render cache, and the live
// editor also gets a picture: Mermaid through the core's resvg (svgToPng), formulas through a
// snapshot of the page. The page never reaches the network.

const PAGE = 'render/render.html';
const JOB_TIMEOUT_MS = 8000;
/** Padding around #out in the page, in vp, that the snapshot keeps. */
const PAD = 4;

/** The object the page calls back: `inksteadHost.done(id, json)`. */
export class RenderHostBridge {
  done(id: string, json: string): void {
    RenderService.shared().finish(id, json);
  }
}

class Pending {
  job: PageJob;
  key: string;
  picture: boolean;

  constructor(job: PageJob, key: string, picture: boolean) {
    this.job = job;
    this.key = key;
    this.picture = picture;
  }
}

/** What the editor needs to place a picture. */
export class RenderedPicture {
  pixels: image.PixelMap;
  /** Size in vp. */
  width: number;
  height: number;

  constructor(pixels: image.PixelMap, width: number, height: number) {
    this.pixels = pixels;
    this.width = width;
    this.height = height;
  }
}

export class RenderService {
  private static instance: RenderService | undefined = undefined;

  readonly controller: webview.WebviewController = new webview.WebviewController();
  readonly bridge: RenderHostBridge = new RenderHostBridge();
  private attached: boolean = false;
  private pageReady: boolean = false;
  private triedFallback: boolean = false;
  private queue: Pending[] = [];
  private running: Pending | undefined = undefined;
  private timer: number = -1;
  private nextId: number = 1;
  private knowledge: Knowledge | undefined = undefined;
  private outputs: Map<string, RenderResult> = new Map<string, RenderResult>();
  private pictures: Map<string, RenderedPicture> = new Map<string, RenderedPicture>();
  private failed: Map<string, string> = new Map<string, string>();
  private listeners: Map<number, (key: string) => void> = new Map<number, (key: string) => void>();
  private nextListener: number = 1;

  static shared(): RenderService {
    if (RenderService.instance === undefined) {
      RenderService.instance = new RenderService();
    }
    return RenderService.instance as RenderService;
  }

  static pagePath(): string {
    return PAGE;
  }

  /** The page's URL: tools/render-service/render.html, served by RenderHost. */
  static pageUrl(): string {
    return RENDER_ORIGIN + 'render.html';
  }

  /** The library whose render cache is used (app-private, per library). */
  use(knowledge: Knowledge): void {
    this.knowledge = knowledge;
  }

  addListener(fn: (key: string) => void): number {
    const id = this.nextListener++;
    this.listeners.set(id, fn);
    return id;
  }

  removeListener(id: number): void {
    this.listeners.delete(id);
  }

  // Called by RenderHost.

  onAttached(): void {
    this.attached = true;
  }

  onDetached(): void {
    this.attached = false;
    this.pageReady = false;
    if (this.running !== undefined) {
      this.queue.unshift(this.running);
      this.running = undefined;
    }
    clearTimeout(this.timer);
  }

  onPageReady(): void {
    this.pageReady = true;
    this.pump();
  }

  /** The packaged page failed to load: use the built-in page over the vendor copies. */
  onPageMissing(dark: boolean): void {
    if (this.triedFallback) {
      return;
    }
    this.triedFallback = true;
    try {
      this.controller.loadData(fallbackRenderPage(dark), 'text/html', 'UTF-8', RENDER_ORIGIN, undefined);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'render page fallback failed: %{public}s', errorText(e));
    }
  }

  // Asking for output.

  /** The core's key when the library has one (shared with the reading view), else our own. */
  static key(kind: string, source: string, display: boolean, dark: boolean): string {
    const k = RenderService.shared().knowledge;
    if (k !== undefined) {
      const core = k.renderKey(kind === 'mermaid' ? 'mermaid' : display ? 'display' : 'inline', source,
        dark ? 'dark' : 'light');
      if (core.length > 0) {
        return core;
      }
    }
    return renderKey(kind, source, display, dark ? 'dark' : 'light');
  }

  /** The cached output, or undefined while it is still to be rendered. */
  output(key: string): RenderResult | undefined {
    const mem = this.outputs.get(key);
    if (mem !== undefined) {
      return mem;
    }
    const k = this.knowledge;
    if (k === undefined) {
      return undefined;
    }
    const value = k.renderCacheGet(key);
    if (value.length === 0) {
      return undefined;
    }
    const r = cachedRenderResult(value);
    if (r.ok) {
      this.outputs.set(key, r);
      return r;
    }
    return undefined;
  }

  picture(key: string): RenderedPicture | undefined {
    return this.pictures.get(key);
  }

  error(key: string): string {
    return this.failed.get(key) ?? '';
  }

  /**
   * Renders when needed and returns the key. With `picture`, the live editor's bitmap is made as
   * well; listeners hear the key when the output (and picture) is ready.
   */
  request(kind: string, source: string, display: boolean, dark: boolean, macros: string, theme: MermaidTheme,
    width: number, picture: boolean): string {
    const key = RenderService.key(kind, source, display, dark);
    if (this.failed.has(key)) {
      return key;
    }
    const have = this.output(key);
    if (have !== undefined && (!picture || this.pictures.has(key))) {
      return key;
    }
    if (have !== undefined && kind === 'mermaid' && picture && this.pictureFromSvg(key, have)) {
      return key;
    }
    if (this.queue.some((p: Pending) => p.key === key) || (this.running !== undefined && this.running.key === key)) {
      return key;
    }
    const job = new PageJob(`j${this.nextId++}`, kind, source, display, dark, macros, theme, width);
    this.queue.push(new Pending(job, key, picture));
    this.pump();
    return key;
  }

  /** Drops queued jobs nobody waits for any more (the note was closed). */
  clearQueue(): void {
    this.queue = [];
  }

  private pump(): void {
    if (this.running !== undefined || !this.attached || !this.pageReady || this.queue.length === 0) {
      return;
    }
    const next = this.queue.shift() as Pending;
    this.running = next;
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.finish(next.job.id, '{"ok":false,"error":"timeout"}'), JOB_TIMEOUT_MS);
    try {
      this.controller.runJavaScript(jobScript(next.job)).catch((e: Error) => {
        this.finish(next.job.id, JSON.stringify(new RenderResult()));
        hilog.warn(0x0000, 'Inkstead', 'render job failed: %{public}s', e.message);
      });
    } catch (e) {
      this.finish(next.job.id, '{"ok":false,"error":"runJavaScript"}');
    }
  }

  /** The page reports a job (also called on timeout). */
  finish(id: string, json: string): void {
    const p = this.running;
    if (p === undefined || p.job.id !== id) {
      return;
    }
    clearTimeout(this.timer);
    const r = parseRenderResult(json);
    if (!r.ok) {
      this.failed.set(p.key, r.error.length > 0 ? r.error : 'error');
      this.done(p);
      return;
    }
    this.outputs.set(p.key, r);
    const k = this.knowledge;
    if (k !== undefined) {
      // The plain output: the core puts it into the reading view as it is.
      k.renderCachePut(p.key, r.output);
    }
    if (!p.picture) {
      this.done(p);
      return;
    }
    if (p.job.kind === 'mermaid' && this.pictureFromSvg(p.key, r)) {
      this.done(p);
      return;
    }
    this.snapshot(p, r);
  }

  private done(p: Pending): void {
    if (this.running === p) {
      this.running = undefined;
    }
    this.listeners.forEach((fn: (key: string) => void) => {
      try {
        fn(p.key);
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'render listener failed: %{public}s', errorText(e));
      }
    });
    this.pump();
  }

  /** Mermaid SVG to a bitmap through the core (resvg); false when the core has no svgToPng. */
  private pictureFromSvg(key: string, r: RenderResult): boolean {
    const scale = 2;
    const png = svgToPng(r.output, scale);
    if (png === undefined || png.byteLength === 0) {
      return false;
    }
    try {
      const source = image.createImageSource(png);
      const pixels = source.createPixelMapSync();
      const info = pixels.getImageInfoSync();
      this.pictures.set(key, new RenderedPicture(pixels, info.size.width / scale, info.size.height / scale));
      source.release();
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'svg picture failed: %{public}s', errorText(e));
      return false;
    }
  }

  /** The page shows the result in #out at the top left; take that corner. */
  private snapshot(p: Pending, r: RenderResult): void {
    const w = Math.max(1, Math.ceil(r.width) + PAD * 2);
    const h = Math.max(1, Math.ceil(r.height) + PAD * 2);
    try {
      this.controller.webPageSnapshot({ id: p.job.id, size: { width: w, height: h } },
        (error: BusinessError, result: webview.SnapshotResult) => {
          if (error === undefined || error === null || error.code === 0) {
            const pixels = result.imagePixelMap;
            if (pixels !== undefined) {
              this.pictures.set(p.key, new RenderedPicture(pixels, w, h));
            }
          }
          this.done(p);
        });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'render snapshot failed: %{public}s', errorText(e));
      this.done(p);
    }
  }
}
