// SPDX-License-Identifier: GPL-3.0-or-later

// Videos on the page (PAG-27, docs/spec/tools/videos.md). The canvas API hands videos over as objects of an
// unknown kind with their JSON: the file and its first image in the notebook's assets, the length and the
// title. The frame shows the first image, a play button and the length; a tap plays it in place. Videos
// never play by themselves (UI-23).

import { InkMediaFrame } from 'inkdesign';
import { CanvasObject, Rect } from 'libinkstead_ohos.so';
import { canvasColor } from '../editor/InkGeometry';
import { jNum, jStr, parseJson } from './CanvasObjects';
import { PageTurn, TurnPoint } from './PageTurn';

/** The largest video copied into a notebook: 500 MB; the width of a new frame, pt (the core's). */
export const VIDEO_MAX_BYTES: number = 500 * 1024 * 1024;
export const VIDEO_WIDTH: number = 320;

export class PageVideo {
  id: string = '';
  src: string = '';
  poster: string = '';
  duration: number = 0;
  title: string = '';

  static of(o: CanvasObject): PageVideo | undefined {
    const json = parseJson(o.json);
    if (jStr(json, 'type', '') !== 'video') {
      return undefined;
    }
    const v = new PageVideo();
    v.id = o.id;
    v.src = jStr(json, 'src', '');
    v.poster = jStr(json, 'poster', '');
    v.duration = Math.max(0, jNum(json, 'duration', 0));
    v.title = jStr(json, 'title', '');
    return v;
  }

  /** `0:07`, `12:14`, `1:02:03`: the core's duration_label. */
  static label(seconds: number): string {
    const total = Number.isFinite(seconds) ? Math.round(Math.max(0, seconds)) : 0;
    const h = Math.floor(total / 3600);
    const m = Math.floor(total / 60) % 60;
    const s = total % 60;
    const two = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return h > 0 ? `${h}:${two(m)}:${two(s)}` : `${m}:${two(s)}`;
  }

  /** A new frame for a video of width × height px: 320 pt wide, the video's shape (16:9 when unknown). */
  static frameSize(width: number, height: number): number[] {
    const ratio = width > 0 && height > 0 ? height / width : 9 / 16;
    return [VIDEO_WIDTH, Math.min(Math.max(VIDEO_WIDTH * ratio, 40), 4 * VIDEO_WIDTH)];
  }

  static newJson(x: number, y: number, size: number[], src: string, poster: string, duration: number,
    title: string): string {
    const body: Record<string, Object> = {
      'type': 'video', 'x': x, 'y': y, 'w': size[0], 'h': size[1], 'rot': 0, 'src': src, 'poster': poster,
      'duration': duration, 'title': title
    };
    return JSON.stringify(body);
  }
}

/**
 * Draws a video's frame (flow 2 `Video on the page`): the first image, a play button and the length.
 * False for other objects. `drawImage` draws an asset; a video playing in place is drawn by its player.
 */
export function drawVideoFrame(ctx: CanvasRenderingContext2D, o: CanvasObject,
  drawImage: (src: string, x: number, y: number, w: number, h: number) => boolean): boolean {
  const v = PageVideo.of(o);
  if (v === undefined) {
    return false;
  }
  ctx.save();
  ctx.fillStyle = canvasColor(InkMediaFrame.background, 1);
  ctx.fillRect(o.x, o.y, o.w, o.h);
  if (v.poster.length > 0) {
    drawImage(v.poster, o.x, o.y, o.w, o.h);
  }
  const side = Math.min(56, Math.min(o.w, o.h) * 0.4);
  const cx = o.x + o.w / 2;
  const cy = o.y + o.h / 2;
  ctx.fillStyle = canvasColor(InkMediaFrame.scrim, 1);
  ctx.beginPath();
  ctx.arc(cx, cy, side / 2, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = canvasColor(InkMediaFrame.onScrim, 1);
  ctx.beginPath();
  ctx.moveTo(cx - side * 0.1, cy - side * 0.2);
  ctx.lineTo(cx + side * 0.22, cy);
  ctx.lineTo(cx - side * 0.1, cy + side * 0.2);
  ctx.closePath();
  ctx.fill();
  ctx.font = '11px sans-serif';
  ctx.textAlign = 'right';
  ctx.textBaseline = 'bottom';
  ctx.fillText(PageVideo.label(v.duration), o.x + o.w - 10, o.y + o.h - 8);
  ctx.restore();
  return true;
}

/** A picked video for Insert › Video: its bytes, first image, size in pixels, length and name. */
export class PickedVideo {
  bytes: Uint8Array = new Uint8Array(0);
  ext: string = 'mp4';
  poster: Uint8Array | undefined = undefined;
  width: number = 0;
  height: number = 0;
  seconds: number = 0;
  title: string = '';
}

/** Where the video playing in place goes on the screen: its frame's own size around its center, turned by `angle` degrees. */
export interface VideoScreenFrame {
  x: number;
  y: number;
  width: number;
  height: number;
  angle: number;
}

/**
 * The player over a video frame on a page shown at `scale` and moved by (`ox`, `oy`), turned by `turn` (PAG-28): the
 * frame's own size around its turned middle, so the video keeps its shape and turns with the page (#476 on Android).
 */
export function videoScreenFrame(r: Rect, turn: PageTurn, scale: number, ox: number, oy: number): VideoScreenFrame {
  const mid: TurnPoint = turn.viewPoint(r.x + r.width / 2, r.y + r.height / 2);
  const width = r.width * scale;
  const height = r.height * scale;
  return { x: mid.x * scale + ox - width / 2, y: mid.y * scale + oy - height / 2, width: width, height: height,
    angle: turn.rotation };
}

/** What PagePlayback asks of the system player. */
export interface VideoPlayer {
  start(): void;
  pause(): void;
  seekTo(ms: number): void;
}

/**
 * The video playing in place (#468 on Android): it starts once the player is prepared, from its start time or a time
 * asked for before then; leaving the app pauses it; an error is reported once and the video is left alone.
 */
export class PagePlayback {
  private player: VideoPlayer;
  private onError: () => void;
  private startAt: number;
  private ready: boolean = false;
  private playing: boolean = false;
  private broken: boolean = false;

  constructor(player: VideoPlayer, startAtMs: number, onError: () => void) {
    this.player = player;
    this.startAt = startAtMs;
    this.onError = onError;
  }

  get hasFailed(): boolean {
    return this.broken;
  }

  /** The player is prepared: it starts, from the time asked for if any. */
  prepared(): void {
    this.ready = true;
    if (this.broken) {
      return;
    }
    if (this.startAt >= 0) {
      this.player.seekTo(this.startAt);
    }
    this.player.start();
  }

  /** The player says it plays. */
  started(): void {
    this.playing = true;
  }

  /** The player says it paused or reached the end. */
  paused(): void {
    this.playing = false;
  }

  /** Plays from `ms`; before the player is prepared, from there once it is. */
  playFrom(ms: number): void {
    if (this.broken) {
      return;
    }
    if (!this.ready) {
      this.startAt = ms;
      return;
    }
    this.player.seekTo(ms);
    this.player.start();
  }

  /** The app leaves the screen: a playing video pauses. */
  leave(): void {
    if (this.playing && !this.broken) {
      this.player.pause();
      this.playing = false;
    }
  }

  /** The player failed: said once, then nothing more is asked of it. */
  failed(): void {
    if (!this.broken) {
      this.broken = true;
      this.playing = false;
      this.onError();
    }
  }
}
