// SPDX-License-Identifier: GPL-3.0-or-later

import { InkTheme } from '../InkTheme';
import { InkSelectedColumn } from '../InkA11y';
import {
  InkConnectorLook,
  InkFingerChipLook,
  InkFormulaGraphLook,
  InkGuideLineLook,
  InkLaserPointerLook,
  InkLassoSelectionLook,
  InkLinkChipLook,
  InkLiveMathAnswerLook,
  InkPresenceCursorLook,
  InkRulerLook,
  InkStickyNoteLook,
  InkTableLook,
  InkTapeStripLook,
  InkTextBoxLook,
  InkVideoOnPageLook,
  InkWhiteboardMinimapLook
} from './InkToolLooks';

/** A rectangle on the page, in the canvas's px. */
export class InkRect {
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;

  constructor(x: number, y: number, width: number, height: number) {
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
  }
}

/**
 * The group 5 things the canvas draws on the page (Lasso selection, Ruler, Guide line, Laser
 * pointer, Finger chip, Text box, Table, Link chip, Whiteboard minimap, Connector, Tape strip,
 * Presence cursor, Sticky note, Video on the page, Live math answer, Formula and graph): drawing
 * helpers the canvas renderer calls with its CanvasRenderingContext2D, every color from the
 * element's tokens (its Look). Sizes are in px; `k` is the canvas's vp-to-px factor. Marks on the
 * page get a halo in the page color under them so they read on a tinted page. The screen reader
 * reaches them through InkCanvasReaderLayer.
 */
export class InkCanvasDraw {
  // Shared pieces.

  /** A line with its halo under it: `halo` 2 px wider each side. */
  static haloLine(ctx: CanvasRenderingContext2D, points: number[], color: string, halo: string, width: number,
    dash: number[]): void {
    if (points.length < 4) {
      return;
    }
    ctx.save();
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.setLineDash([]);
    ctx.strokeStyle = halo;
    ctx.lineWidth = width + 4;
    InkCanvasDraw.polyline(ctx, points);
    ctx.stroke();
    ctx.setLineDash(dash);
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    InkCanvasDraw.polyline(ctx, points);
    ctx.stroke();
    ctx.restore();
  }

  /** A dashed frame with its halo (Lasso selection, a placed sticker, the zoom box). */
  static dashedFrame(ctx: CanvasRenderingContext2D, r: InkRect, color: string, halo: string, k: number): void {
    InkCanvasDraw.haloLine(ctx, [r.x, r.y, r.x + r.width, r.y, r.x + r.width, r.y + r.height, r.x, r.y + r.height,
      r.x, r.y], color, halo, 1.5 * k, [5 * k, 4 * k]);
  }

  /** A round handle: its fill and 1.5 vp edge. */
  static handle(ctx: CanvasRenderingContext2D, x: number, y: number, fill: string, edge: string, k: number): void {
    ctx.save();
    ctx.beginPath();
    ctx.arc(x, y, 6 * k, 0, 2 * Math.PI);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.lineWidth = 1.5 * k;
    ctx.strokeStyle = edge;
    ctx.stroke();
    ctx.restore();
  }

  /** The four corner handles of a frame. */
  static corners(ctx: CanvasRenderingContext2D, r: InkRect, fill: string, edge: string, k: number): void {
    InkCanvasDraw.handle(ctx, r.x, r.y, fill, edge, k);
    InkCanvasDraw.handle(ctx, r.x + r.width, r.y, fill, edge, k);
    InkCanvasDraw.handle(ctx, r.x, r.y + r.height, fill, edge, k);
    InkCanvasDraw.handle(ctx, r.x + r.width, r.y + r.height, fill, edge, k);
  }

  /** A pill with words, centred on (x, y): the measure chips, a link chip, the answer chip. */
  static chip(ctx: CanvasRenderingContext2D, text: string, x: number, y: number, fill: string, label: string,
    k: number): InkRect {
    ctx.save();
    ctx.font = `${Math.round(12 * k)}px sans-serif`;
    const w = ctx.measureText(text).width + 16 * k;
    const h = 22 * k;
    const r = new InkRect(x - w / 2, y - h / 2, w, h);
    InkCanvasDraw.roundRect(ctx, r, h / 2);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.fillStyle = label;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, x, y);
    ctx.restore();
    return r;
  }

  /** A rounded rectangle path. */
  static roundRect(ctx: CanvasRenderingContext2D, r: InkRect, radius: number): void {
    const rr = Math.min(radius, r.width / 2, r.height / 2);
    ctx.beginPath();
    ctx.moveTo(r.x + rr, r.y);
    ctx.lineTo(r.x + r.width - rr, r.y);
    ctx.arcTo(r.x + r.width, r.y, r.x + r.width, r.y + rr, rr);
    ctx.lineTo(r.x + r.width, r.y + r.height - rr);
    ctx.arcTo(r.x + r.width, r.y + r.height, r.x + r.width - rr, r.y + r.height, rr);
    ctx.lineTo(r.x + rr, r.y + r.height);
    ctx.arcTo(r.x, r.y + r.height, r.x, r.y + r.height - rr, rr);
    ctx.lineTo(r.x, r.y + rr);
    ctx.arcTo(r.x, r.y, r.x + rr, r.y, rr);
    ctx.closePath();
  }

  private static polyline(ctx: CanvasRenderingContext2D, points: number[]): void {
    ctx.beginPath();
    ctx.moveTo(points[0], points[1]);
    for (let i = 2; i + 1 < points.length; i += 2) {
      ctx.lineTo(points[i], points[i + 1]);
    }
  }

  // The elements.

  /** Lasso selection: the dashed frame, its handles, and the chip with what is chosen ("3 strokes"). */
  static lasso(ctx: CanvasRenderingContext2D, look: InkLassoSelectionLook, r: InkRect, chip: string, active: boolean,
    k: number): void {
    InkCanvasDraw.dashedFrame(ctx, r, look.line, look.halo, k);
    InkCanvasDraw.corners(ctx, r, active ? look.handleActive : look.handle, look.handleEdge, k);
    if (chip.length > 0) {
      InkCanvasDraw.chip(ctx, chip, r.x + r.width / 2, r.y - 18 * k, look.chip, look.chipLabel, k);
    }
  }

  /** Ruler: its body along the angle, a mark every 5 mm (`mm` px), and the angle chip ("30°"). */
  static ruler(ctx: CanvasRenderingContext2D, look: InkRulerLook, x: number, y: number, length: number,
    degrees: number, mm: number, chip: string, k: number): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(degrees * Math.PI / 180);
    const body = new InkRect(0, 0, length, 56 * k);
    InkCanvasDraw.roundRect(ctx, body, 8 * k);
    ctx.fillStyle = look.body;
    ctx.globalAlpha = 0.92;
    ctx.fill();
    ctx.globalAlpha = 1;
    ctx.strokeStyle = look.mark;
    ctx.lineWidth = 1 * k;
    for (let i = 0; i * mm <= length; i++) {
      const tall = i % 2 === 0 ? 14 * k : 8 * k;
      ctx.beginPath();
      ctx.moveTo(i * mm, 0);
      ctx.lineTo(i * mm, tall);
      ctx.stroke();
    }
    ctx.restore();
    if (chip.length > 0) {
      InkCanvasDraw.chip(ctx, chip, x, y - 20 * k, look.chip, look.chipLabel, k);
    }
  }

  /** Guide line: across the page with its halo, a handle at each end and its chip ("Horizontal"). */
  static guideLine(ctx: CanvasRenderingContext2D, look: InkGuideLineLook, x1: number, y1: number, x2: number,
    y2: number, chip: string, k: number): void {
    InkCanvasDraw.haloLine(ctx, [x1, y1, x2, y2], look.line, look.halo, 1 * k, [6 * k, 4 * k]);
    InkCanvasDraw.handle(ctx, x1, y1, look.handle, look.handleIcon, k);
    InkCanvasDraw.handle(ctx, x2, y2, look.handle, look.handleIcon, k);
    if (chip.length > 0) {
      InkCanvasDraw.chip(ctx, chip, (x1 + x2) / 2, (y1 + y2) / 2 - 16 * k, look.chip, look.chipLabel, k);
    }
  }

  /** Laser pointer: the fading trail in the pen's `ink` on its halo; `fade` 0 to 1 along the trail. */
  static laser(ctx: CanvasRenderingContext2D, look: InkLaserPointerLook, ink: string, points: number[], k: number,
    colorMode: number): void {
    if (points.length < 2) {
      return;
    }
    ctx.save();
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.strokeStyle = look.halo;
    ctx.lineWidth = 10 * k;
    // E-ink: no glow, the trail and its halo only.
    ctx.globalAlpha = InkTheme.isEink(colorMode) ? 1 : 0.5;
    InkCanvasDraw.polyline(ctx, points);
    ctx.stroke();
    ctx.globalAlpha = 1;
    ctx.strokeStyle = ink;
    ctx.lineWidth = 4 * k;
    InkCanvasDraw.polyline(ctx, points);
    ctx.stroke();
    ctx.restore();
  }

  /** Finger chip: the pill near the finger that says what a finger does now ("Finger draws"). */
  static fingerChip(ctx: CanvasRenderingContext2D, look: InkFingerChipLook, text: string, x: number, y: number,
    k: number): void {
    ctx.save();
    ctx.font = `${Math.round(13 * k)}px sans-serif`;
    const w = ctx.measureText(text).width + 24 * k;
    const r = new InkRect(x - w / 2, y - 16 * k, w, 32 * k);
    InkCanvasDraw.roundRect(ctx, r, 16 * k);
    ctx.lineWidth = 4 * k;
    ctx.strokeStyle = look.halo;
    ctx.stroke();
    ctx.fillStyle = look.pill;
    ctx.fill();
    ctx.lineWidth = 1 * k;
    ctx.strokeStyle = look.ring;
    ctx.stroke();
    ctx.fillStyle = look.label;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(text, x, y);
    ctx.restore();
  }

  /** Text box: its frame while it is edited, the handles, and the cursor at (cx, cy) of height ch. */
  static textBox(ctx: CanvasRenderingContext2D, look: InkTextBoxLook, r: InkRect, editing: boolean, cx: number,
    cy: number, ch: number, k: number): void {
    ctx.save();
    ctx.strokeStyle = look.frame;
    ctx.lineWidth = 1 * k;
    ctx.setLineDash(editing ? [] : [4 * k, 3 * k]);
    ctx.strokeRect(r.x, r.y, r.width, r.height);
    ctx.restore();
    if (editing) {
      InkCanvasDraw.handle(ctx, r.x + r.width, r.y + r.height / 2, look.handle, look.frame, k);
      ctx.save();
      ctx.fillStyle = look.cursor;
      ctx.fillRect(cx, cy, 2 * k, ch);
      ctx.restore();
    }
  }

  /** Table: the chosen cells' frame and the + to add a row or a column at their ends. */
  static table(ctx: CanvasRenderingContext2D, look: InkTableLook, chosen: InkRect, addRowAt: InkRect | undefined,
    addColumnAt: InkRect | undefined, k: number): void {
    ctx.save();
    ctx.strokeStyle = look.selected;
    ctx.lineWidth = 2 * k;
    ctx.strokeRect(chosen.x, chosen.y, chosen.width, chosen.height);
    ctx.restore();
    if (addRowAt !== undefined) {
      InkCanvasDraw.plus(ctx, addRowAt, look.add, look.addIcon, k);
    }
    if (addColumnAt !== undefined) {
      InkCanvasDraw.plus(ctx, addColumnAt, look.add, look.addIcon, k);
    }
  }

  private static plus(ctx: CanvasRenderingContext2D, r: InkRect, fill: string, icon: string, k: number): void {
    ctx.save();
    ctx.beginPath();
    ctx.arc(r.x + r.width / 2, r.y + r.height / 2, Math.min(r.width, r.height) / 2, 0, 2 * Math.PI);
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.strokeStyle = icon;
    ctx.lineWidth = 1.5 * k;
    const cx = r.x + r.width / 2;
    const cy = r.y + r.height / 2;
    ctx.beginPath();
    ctx.moveTo(cx - 5 * k, cy);
    ctx.lineTo(cx + 5 * k, cy);
    ctx.moveTo(cx, cy - 5 * k);
    ctx.lineTo(cx, cy + 5 * k);
    ctx.stroke();
    ctx.restore();
  }

  /** Link chip: the page link as a chip with its edge; pressed while the finger is on it. */
  static linkChip(ctx: CanvasRenderingContext2D, look: InkLinkChipLook, text: string, x: number, y: number,
    pressed: boolean, k: number): InkRect {
    const r = InkCanvasDraw.chip(ctx, text, x, y, pressed ? look.pressedFill : look.fill,
      pressed ? look.pressedText : look.text, k);
    ctx.save();
    InkCanvasDraw.roundRect(ctx, r, r.height / 2);
    ctx.strokeStyle = look.edge;
    ctx.lineWidth = 1 * k;
    ctx.stroke();
    ctx.restore();
    return r;
  }

  /** Whiteboard minimap: its card, the board's content as dots (`content`), and the visible frame. */
  static minimap(ctx: CanvasRenderingContext2D, look: InkWhiteboardMinimapLook, card: InkRect, content: number[],
    view: InkRect, k: number): void {
    ctx.save();
    InkCanvasDraw.roundRect(ctx, card, 8 * k);
    ctx.fillStyle = look.fill;
    ctx.fill();
    ctx.strokeStyle = look.edge;
    ctx.lineWidth = 1 * k;
    ctx.stroke();
    ctx.fillStyle = look.content;
    for (let i = 0; i + 1 < content.length; i += 2) {
      ctx.fillRect(content[i], content[i + 1], 2 * k, 2 * k);
    }
    ctx.strokeStyle = look.frame;
    ctx.lineWidth = 1.5 * k;
    ctx.strokeRect(view.x, view.y, view.width, view.height);
    ctx.restore();
  }

  /** Connector: its points (the active one filled) and its label on a plate at (lx, ly). */
  static connector(ctx: CanvasRenderingContext2D, look: InkConnectorLook, points: number[], active: number,
    label: string, lx: number, ly: number, k: number): void {
    for (let i = 0; i + 1 < points.length; i += 2) {
      InkCanvasDraw.handle(ctx, points[i], points[i + 1], i / 2 === active ? look.pointActive : look.pointFill,
        look.point, k);
    }
    if (label.length > 0) {
      ctx.save();
      ctx.font = `${Math.round(12 * k)}px sans-serif`;
      const w = ctx.measureText(label).width + 12 * k;
      InkCanvasDraw.roundRect(ctx, new InkRect(lx - w / 2, ly - 10 * k, w, 20 * k), 4 * k);
      ctx.fillStyle = look.labelPlate;
      ctx.fill();
      ctx.restore();
    }
  }

  /** Tape strip: the cover over what it hides and its number on a plate; `peeled` shows the edge only. */
  static tape(ctx: CanvasRenderingContext2D, look: InkTapeStripLook, r: InkRect, cover: string, numberText: string,
    peeled: boolean, k: number): void {
    ctx.save();
    if (peeled) {
      ctx.strokeStyle = look.peeledEdge;
      ctx.lineWidth = 1 * k;
      ctx.setLineDash([4 * k, 3 * k]);
      ctx.strokeRect(r.x, r.y, r.width, r.height);
    } else {
      ctx.fillStyle = cover.length > 0 ? cover : look.cover;
      ctx.fillRect(r.x, r.y, r.width, r.height);
      if (numberText.length > 0) {
        InkCanvasDraw.chip(ctx, numberText, r.x + 14 * k, r.y + r.height / 2, look.numberPlate, look.number, k);
      }
    }
    ctx.restore();
  }

  /** Presence cursor: someone's pointer in their `color` with its edge, and the tag with their name. */
  static presenceCursor(ctx: CanvasRenderingContext2D, look: InkPresenceCursorLook, color: string, name: string,
    x: number, y: number, k: number): void {
    ctx.save();
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.lineTo(x, y + 18 * k);
    ctx.lineTo(x + 5 * k, y + 13 * k);
    ctx.lineTo(x + 12 * k, y + 13 * k);
    ctx.closePath();
    ctx.fillStyle = color;
    ctx.fill();
    ctx.strokeStyle = look.pointerEdge;
    ctx.lineWidth = 1.5 * k;
    ctx.stroke();
    ctx.restore();
    if (name.length > 0) {
      ctx.save();
      ctx.font = `${Math.round(12 * k)}px sans-serif`;
      const w = ctx.measureText(name).width + 12 * k;
      const tag = new InkRect(x + 10 * k, y + 16 * k, w, 20 * k);
      InkCanvasDraw.roundRect(ctx, tag, 6 * k);
      ctx.fillStyle = color;
      ctx.fill();
      ctx.fillStyle = look.tag;
      ctx.textBaseline = 'middle';
      ctx.fillText(name, tag.x + 6 * k, tag.y + tag.height / 2);
      ctx.restore();
    }
  }

  /** Sticky note: its move handle with the ring while it is chosen. */
  static stickyHandle(ctx: CanvasRenderingContext2D, look: InkStickyNoteLook, x: number, y: number, chosen: boolean,
    k: number): void {
    InkCanvasDraw.handle(ctx, x, y, look.handle, chosen ? look.handleRing : look.handle, k);
  }

  /** Video on the page: the time plate and the progress (played up to `share`, 0 to 1). */
  static videoBar(ctx: CanvasRenderingContext2D, look: InkVideoOnPageLook, r: InkRect, time: string, share: number,
    k: number): void {
    ctx.save();
    ctx.fillStyle = look.track;
    ctx.fillRect(r.x, r.y + r.height - 4 * k, r.width, 4 * k);
    ctx.fillStyle = look.played;
    ctx.fillRect(r.x, r.y + r.height - 4 * k, r.width * Math.min(1, Math.max(0, share)), 4 * k);
    ctx.restore();
    if (time.length > 0) {
      InkCanvasDraw.chip(ctx, time, r.x + r.width - 30 * k, r.y + r.height - 18 * k, look.plate, look.time, k);
    }
  }

  /** Live math answer: the answer written after "=" in its color, with the ring while it is focused. */
  static mathAnswer(ctx: CanvasRenderingContext2D, look: InkLiveMathAnswerLook, answer: string, x: number, y: number,
    size: number, focused: boolean, k: number): void {
    ctx.save();
    ctx.font = `${Math.round(size)}px sans-serif`;
    ctx.fillStyle = look.answer;
    ctx.textBaseline = 'alphabetic';
    ctx.fillText(answer, x, y);
    if (focused) {
      const w = ctx.measureText(answer).width;
      ctx.strokeStyle = look.ring;
      ctx.lineWidth = 2 * k;
      ctx.strokeRect(x - 4 * k, y - size, w + 8 * k, size + 8 * k);
    }
    ctx.restore();
  }

  /** Formula and graph: the grid every `step` px inside the plot and the handle at (hx, hy). */
  static graphGrid(ctx: CanvasRenderingContext2D, look: InkFormulaGraphLook, plot: InkRect, step: number, hx: number,
    hy: number, k: number): void {
    ctx.save();
    ctx.strokeStyle = look.grid;
    ctx.lineWidth = 1 * k;
    for (let x = plot.x; x <= plot.x + plot.width; x += step) {
      ctx.beginPath();
      ctx.moveTo(x, plot.y);
      ctx.lineTo(x, plot.y + plot.height);
      ctx.stroke();
    }
    for (let y = plot.y; y <= plot.y + plot.height; y += step) {
      ctx.beginPath();
      ctx.moveTo(plot.x, y);
      ctx.lineTo(plot.x + plot.width, y);
      ctx.stroke();
    }
    ctx.restore();
    InkCanvasDraw.handle(ctx, hx, hy, look.handle, look.handleRing, k);
  }
}

/**
 * One thing on the canvas for the screen reader: where it is (vp, relative to the canvas), what it
 * says ("Lasso selection, 3 strokes"), whether it is selected (undefined: not selectable) and
 * whether a double tap does something.
 */
export class InkCanvasNode {
  id: string = '';
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;
  label: string = '';
  selected: boolean | undefined = undefined;
  actionable: boolean = true;

  constructor(id: string, x: number, y: number, width: number, height: number, label: string,
    selected: boolean | undefined = undefined, actionable: boolean = true) {
    this.id = id;
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
    this.label = label;
    this.selected = selected;
    this.actionable = actionable;
  }
}

/**
 * The canvas's things for the screen reader: ArkUI's Canvas has no virtual nodes, so this lays an
 * invisible, focusable box over each one in reading order, which the screen reader and the
 * keyboard reach. It draws nothing and lets touches through to the canvas except on a box the
 * screen reader activates (`onActivate`). Put it in a Stack over the Canvas, the same size.
 */
@Component
export struct InkCanvasReaderLayer {
  @Prop nodes: InkCanvasNode[] = [];
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onActivate: (id: string) => void = () => {};

  build() {
    Stack() {
      ForEach(this.nodes, (node: InkCanvasNode) => {
        Column()
          .position({ x: node.x, y: node.y })
          .width(node.width)
          .height(node.height)
          // Touches go to the canvas; the screen reader's activation comes to the box itself.
          .hitTestBehavior(HitTestMode.None)
          .focusable(node.actionable)
          .focusBox(InkTheme.focusBox(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))))
          .accessibilityLevel('yes')
          .accessibilityText(node.label)
          .attributeModifier(new InkSelectedColumn(node.selected))
          .id(`canvas-node-${node.id}`)
          .onClick(() => {
            if (node.actionable) {
              this.onActivate(node.id);
            }
          })
      }, (node: InkCanvasNode) => `${node.id}:${node.x}:${node.y}:${node.label}:${node.selected}`)
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }
}
