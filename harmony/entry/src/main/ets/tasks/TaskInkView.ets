// SPDX-License-Identifier: GPL-3.0-or-later

import { TaskInkShape } from './TaskInk';

/** The ink of a task drawn [lineHeight] high, as wide as it is written (at most [maxWidth]). */
@Component
export struct TaskInkView {
  shape: TaskInkShape = new TaskInkShape();
  lineHeight: number = 26;
  maxWidth: number = 360;
  dim: boolean = false;
  label: string = '';
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  private inkScale(): number {
    const b = this.shape.bounds;
    const s = this.lineHeight / Math.max(1, b.height + 4);
    return Math.min(s, this.maxWidth / Math.max(1, b.width + 4));
  }

  build() {
    Canvas(this.ctx)
      .width((this.shape.bounds.width + 4) * this.inkScale())
      .height(this.lineHeight)
      .opacity(this.dim ? 0.5 : 1)
      .accessibilityText(this.label)
      .onReady(() => this.draw())
      .id('taskInk')
  }

  private draw(): void {
    const ctx = this.ctx;
    const b = this.shape.bounds;
    const s = this.inkScale();
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    ctx.setTransform(s, 0, 0, s, (2 - b.x) * s, (2 - b.y) * s + (this.lineHeight - (b.height + 4) * s) / 2);
    for (let i = 0; i < this.shape.outlines.length; i++) {
      const o = this.shape.outlines[i];
      if (o.length < 6) {
        continue;
      }
      ctx.beginPath();
      ctx.moveTo(o[0], o[1]);
      for (let k = 2; k + 1 < o.length; k += 2) {
        ctx.lineTo(o[k], o[k + 1]);
      }
      ctx.closePath();
      ctx.fillStyle = this.shape.colors[i];
      ctx.fill();
    }
  }
}
