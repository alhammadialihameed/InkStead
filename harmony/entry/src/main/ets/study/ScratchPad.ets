// SPDX-License-Identifier: GPL-3.0-or-later

import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { ThemeColors } from '../design/Tokens';

/** What was written on the scratch area; the session clears it on each card. */
@Observed
export class ScratchModel {
  strokes: number[][] = [];
  revision: number = 0;

  clear(): void {
    this.strokes = [];
    this.revision++;
  }

  isEmpty(): boolean {
    return this.strokes.length === 0;
  }
}

/**
 * A lined area to write the answer before turning the card (flow 6 "Review" A1), or a card side in the New flashcard
 * sheet (F9). Plain strokes with a finger or the pen; the owner decides what is kept.
 */
@Component
export struct ScratchPad {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @ObjectLink @Watch('redraw') model: ScratchModel;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  /** A stroke ended. */
  onWritten: () => void = () => {
  };
  /** A finger or the pen is down (true) or up (false): a scroll around the pad holds still meanwhile. */
  onDrawing: (down: boolean) => void = () => {
  };
  padHeight: number = 190;
  padId: string = 'studyScratch';
  /** What a screen reader calls the area; '' for none. */
  spokenName: ResourceStr = '';
  private current: number[] = [];

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(this.padHeight)
      .onReady(() => this.redraw())
      .onTouch((e: TouchEvent) => {
        const t = e.touches[0];
        if (t === undefined) {
          return;
        }
        if (e.type === TouchType.Down) {
          this.current = [t.x, t.y];
          this.model.strokes.push(this.current);
          this.onDrawing(true);
        } else if (e.type === TouchType.Move) {
          const n = this.current.length;
          this.current.push(t.x, t.y);
          this.ctx.beginPath();
          this.ctx.moveTo(this.current[n - 2], this.current[n - 1]);
          this.ctx.lineTo(t.x, t.y);
          this.ctx.stroke();
        } else if (e.type === TouchType.Up) {
          this.model.revision++;
          this.onDrawing(false);
          this.onWritten();
        } else if (e.type === TouchType.Cancel) {
          this.onDrawing(false);
        }
      })
      .accessibilityText(this.spoken())
      .id(this.padId)
  }

  /** The area's name for a screen reader, as text (a Canvas takes no resource here). */
  private spoken(): string {
    const name = this.spokenName;
    if (typeof name === 'string') {
      return name;
    }
    try {
      return getContext(this).resourceManager.getStringSync((name as Resource).id);
    } catch (e) {
      return '';
    }
  }

  redraw(): void {
    const w = this.ctx.width;
    const h = this.ctx.height;
    this.ctx.clearRect(0, 0, w, h);
    this.ctx.strokeStyle = this.c().outline;
    this.ctx.lineWidth = 1;
    for (let y = 36; y < h; y += 36) {
      this.ctx.beginPath();
      this.ctx.moveTo(16, y);
      this.ctx.lineTo(w - 16, y);
      this.ctx.stroke();
    }
    this.ctx.strokeStyle = this.c().onSurface;
    this.ctx.lineWidth = 2.2;
    this.ctx.lineCap = 'round';
    this.ctx.lineJoin = 'round';
    for (const s of this.model.strokes) {
      if (s.length < 4) {
        continue;
      }
      this.ctx.beginPath();
      this.ctx.moveTo(s[0], s[1]);
      for (let i = 2; i + 1 < s.length; i += 2) {
        this.ctx.lineTo(s[i], s[i + 1]);
      }
      this.ctx.stroke();
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
