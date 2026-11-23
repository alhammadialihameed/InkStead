// SPDX-License-Identifier: GPL-3.0-or-later

const BARREL: string[] = ['#DFE5E5', '#FFFFFF', '#D7DEDE'];
const METAL: string[] = ['#C3CACB', '#F3F5F5', '#B9C1C2'];
const DARK: string[] = ['#0D1719', '#3B4A4C', '#0B1416'];
const GOLD: string[] = ['#B8A674', '#F1E6C6', '#A8965F'];
const WOOD: string[] = ['#E2C79A', '#F6E7C8', '#D9BC8B'];
const RUBBER: string[] = ['#E9A29A', '#F7C4BD', '#E39990'];
const RING: string = '#B9C1C2';
const SHINE: string = 'rgba(255,255,255,0.9)';

/**
 * Whether the tray draws its tools as the design's objects (flow 2, Writing A2), on tablets and on
 * phones (`e2-phone-write`, #175): along the bottom, so not on a side, and not in e-ink mode, where
 * the line icons read better.
 */
export function drawsTrayObjects(vertical: boolean, eink: boolean): boolean {
  return !vertical && !eink;
}

/** The tools the tray can draw as objects; the others keep their line icon. */
export function hasTrayObject(tool: string): boolean {
  return ['ballpoint', 'fountain', 'pencil', 'highlighter', 'eraser', 'lasso', 'calligraphy', 'brush',
    'softpaint', 'watercolor', 'tape', 'shape', 'text', 'laser', 'measure', 'space', 'ruler'].indexOf(tool) >= 0;
}

/**
 * A tool as the flow 2 prototype draws it in the tray (Writing A2): an object standing in the
 * tray, in the prototype's 34 by 100 grid, its band in the pen's color. The same drawing as the
 * iPad's and Android's tray.
 */
@Component
export struct TrayObject {
  @Prop @Watch('redraw') tool: string = 'ballpoint';
  /** The band and tip color, a CSS color. */
  @Prop @Watch('redraw') color: string = '#1A1A1A';
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private ready: boolean = false;

  build() {
    Canvas(this.ctx)
      .width(34)
      .height(100)
      .direction(Direction.Ltr)
      .onReady(() => {
        this.ready = true;
        this.redraw();
      })
  }

  redraw(): void {
    if (!this.ready) {
      return;
    }
    const c = this.ctx;
    c.clearRect(0, 0, 34, 100);
    this.drawTool(c);
  }

  private across(c: CanvasRenderingContext2D, colors: string[], x: number, w: number): CanvasGradient {
    const g = c.createLinearGradient(x, 0, x + w, 0);
    g.addColorStop(0, colors[0]);
    g.addColorStop(0.5, colors[1]);
    g.addColorStop(1, colors[2]);
    return g;
  }

  private rect(c: CanvasRenderingContext2D, fill: string | CanvasGradient, x: number, y: number, w: number, h: number): void {
    c.fillStyle = fill;
    c.fillRect(x, y, w, h);
  }

  private poly(c: CanvasRenderingContext2D, fill: string | CanvasGradient, pts: number[]): void {
    c.beginPath();
    c.moveTo(pts[0], pts[1]);
    for (let i = 2; i < pts.length; i += 2) {
      c.lineTo(pts[i], pts[i + 1]);
    }
    c.closePath();
    c.fillStyle = fill;
    c.fill();
  }

  private roundRect(c: CanvasRenderingContext2D, fill: string | CanvasGradient, x: number, y: number, w: number, h: number,
    r: number): void {
    c.beginPath();
    c.moveTo(x + r, y);
    c.arcTo(x + w, y, x + w, y + h, r);
    c.arcTo(x + w, y + h, x, y + h, r);
    c.arcTo(x, y + h, x, y, r);
    c.arcTo(x, y, x + w, y, r);
    c.closePath();
    c.fillStyle = fill;
    c.fill();
  }

  private circle(c: CanvasRenderingContext2D, cx: number, cy: number, r: number): void {
    c.beginPath();
    c.arc(cx, cy, r, 0, Math.PI * 2);
  }

  private line(c: CanvasRenderingContext2D, pts: number[], width: number, color: string): void {
    c.beginPath();
    c.moveTo(pts[0], pts[1]);
    for (let i = 2; i < pts.length; i += 2) {
      c.lineTo(pts[i], pts[i + 1]);
    }
    c.lineWidth = width;
    c.strokeStyle = color;
    c.stroke();
  }

  private drawTool(c: CanvasRenderingContext2D): void {
    const ink = this.color;
    switch (this.tool) {
      case 'ballpoint':
        this.rect(c, this.across(c, BARREL, 10, 14), 10, 27, 14, 74);
        this.poly(c, this.across(c, METAL, 10, 14), [10.5, 27.5, 16, 6.5, 18, 6.5, 23.5, 27.5]);
        this.poly(c, ink, [15.8, 8, 17, 2.6, 18.2, 8]);
        this.rect(c, RING, 10, 26, 14, 2);
        this.rect(c, ink, 10, 42, 14, 3);
        this.rect(c, SHINE, 12.4, 30, 1.3, 70);
        break;
      case 'fountain':
      case 'calligraphy':
        this.rect(c, this.across(c, DARK, 10, 14), 10, 30, 14, 71);
        this.rect(c, '#1B2729', 10.8, 24, 12.4, 7);
        if (this.tool === 'fountain') {
          c.beginPath();
          c.moveTo(11.5, 25);
          c.bezierCurveTo(11.5, 16, 14.5, 8, 17, 2);
          c.bezierCurveTo(19.5, 8, 22.5, 16, 22.5, 25);
          c.closePath();
          c.fillStyle = this.across(c, GOLD, 11, 12);
          c.fill();
          this.line(c, [17, 6, 17, 18], 1, ink);
          this.circle(c, 17, 18.5, 1.4);
          c.fillStyle = ink;
          c.fill();
        } else {
          // A broad, flat nib.
          this.poly(c, this.across(c, GOLD, 11, 12), [11, 25, 12, 6, 22, 3, 23, 25]);
          this.line(c, [12, 5.5, 22, 2.5], 1.6, ink);
        }
        this.rect(c, ink, 10, 44, 14, 3);
        break;
      case 'pencil':
        this.rect(c, this.across(c, BARREL, 10, 14), 10, 27, 14, 74);
        this.poly(c, this.across(c, WOOD, 10, 14), [10.5, 27.5, 16, 7, 18, 7, 23.5, 27.5]);
        this.poly(c, ink, [15.4, 9, 17, 2.6, 18.6, 9]);
        this.rect(c, ink, 10, 42, 14, 3);
        this.rect(c, SHINE, 12.4, 30, 1.3, 70);
        break;
      case 'highlighter':
        this.rect(c, this.across(c, BARREL, 8, 18), 8, 30, 18, 71);
        this.rect(c, this.across(c, METAL, 9, 16), 9, 18, 16, 13);
        this.poly(c, ink, [11, 18.5, 11, 9, 23, 4, 23, 18.5]);
        this.rect(c, ink, 8, 44, 18, 3);
        this.rect(c, SHINE, 10.6, 33, 1.3, 66);
        break;
      case 'eraser':
        this.roundRect(c, this.across(c, RUBBER, 10, 14), 10, 5, 14, 27, 4.5);
        this.roundRect(c, this.across(c, BARREL, 9, 16), 9, 25, 16, 76, 3);
        this.rect(c, '#C3CACB', 9, 38, 16, 2);
        this.rect(c, SHINE, 11.6, 29, 1.3, 70);
        break;
      case 'lasso':
        this.rect(c, this.across(c, BARREL, 10, 14), 10, 27, 14, 74);
        this.poly(c, this.across(c, METAL, 10, 14), [10.5, 27.5, 16, 8.5, 18, 8.5, 23.5, 27.5]);
        this.rect(c, RING, 10, 26, 14, 2);
        c.setLineDash([2.4, 2.2]);
        this.circle(c, 17, 11, 6.5);
        c.lineWidth = 1.5;
        c.strokeStyle = ink;
        c.stroke();
        c.setLineDash([]);
        this.rect(c, ink, 10, 42, 14, 3);
        break;
      case 'brush':
      case 'softpaint':
      case 'watercolor':
        this.rect(c, this.across(c, WOOD, 11, 12), 11, 34, 12, 67);
        this.rect(c, this.across(c, METAL, 10, 14), 10, 22, 14, 13);
        c.beginPath();
        c.moveTo(10.5, 22.5);
        c.bezierCurveTo(10, 14, 14, 6, 17, this.tool === 'brush' ? 2 : 5);
        c.bezierCurveTo(20, 6, 24, 14, 23.5, 22.5);
        c.closePath();
        c.globalAlpha = this.tool === 'softpaint' ? 0.7 : this.tool === 'watercolor' ? 0.45 : 1;
        c.fillStyle = ink;
        c.fill();
        c.globalAlpha = 1;
        this.rect(c, ink, 11, 46, 12, 3);
        break;
      case 'tape':
        this.circle(c, 17, 40, 14);
        c.fillStyle = this.across(c, BARREL, 3, 28);
        c.fill();
        c.lineWidth = 5;
        c.strokeStyle = ink;
        c.stroke();
        this.circle(c, 17, 40, 5);
        c.fillStyle = '#C3CACB';
        c.fill();
        this.rect(c, ink, 17, 50, 14, 6);
        break;
      case 'shape':
        this.rect(c, this.across(c, BARREL, 6, 22), 6, 50, 22, 51);
        this.rect(c, ink, 6, 60, 22, 3);
        c.lineWidth = 1.6;
        c.strokeStyle = ink;
        this.circle(c, 12, 26, 7);
        c.stroke();
        c.beginPath();
        c.moveTo(21, 10);
        c.lineTo(29, 24);
        c.lineTo(13, 24);
        c.closePath();
        c.stroke();
        c.strokeRect(17, 32, 11, 11);
        break;
      case 'text':
        this.rect(c, this.across(c, BARREL, 8, 18), 8, 44, 18, 57);
        this.rect(c, ink, 7, 8, 20, 3.2);
        this.rect(c, ink, 15.4, 8, 3.2, 26);
        this.rect(c, ink, 8, 56, 18, 3);
        break;
      case 'laser':
        this.roundRect(c, this.across(c, DARK, 11, 12), 11, 26, 12, 75, 5);
        c.globalAlpha = 0.25;
        this.circle(c, 17, 14, 7);
        c.fillStyle = ink;
        c.fill();
        c.globalAlpha = 1;
        this.circle(c, 17, 14, 3.4);
        c.fill();
        this.rect(c, ink, 15.5, 40, 3, 6);
        break;
      case 'measure':
      case 'ruler':
        this.rect(c, this.across(c, BARREL, 9, 16), 9, 6, 16, 95);
        for (let k = 0; k < 9; k++) {
          const y = 10 + k * 6;
          this.line(c, [9, y, k % 2 === 0 ? 17 : 13, y], 0.9, '#41494B');
        }
        this.rect(c, ink, 9, 64, 16, 3);
        break;
      case 'space':
        this.rect(c, this.across(c, BARREL, 10, 14), 10, 44, 14, 57);
        this.line(c, [4, 6, 30, 6], 1.6, ink);
        this.line(c, [4, 34, 30, 34], 1.6, ink);
        this.line(c, [17, 10, 17, 30], 1.6, ink);
        this.line(c, [13, 14, 17, 9.5, 21, 14], 1.6, ink);
        this.line(c, [13, 26, 17, 30.5, 21, 26], 1.6, ink);
        break;
      default:
        break;
    }
  }
}
