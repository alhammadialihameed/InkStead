// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { FontWeights, LineHeight, Radius, Spacing, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { INK_PLAIN_MENU, inkString } from '../InkText';
import { InkSelectedButton, InkSelectedColumn, InkSelectedRow } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import { InkRect } from '../tools/InkCanvasHelpers';
import {
  InkEpubReaderSettingsLook,
  InkExcerptLook,
  InkExtraMarginLook,
  InkKanbanBoardLook,
  InkLocalGraphLook,
  InkLookUpCardLook,
  InkPdfFormFieldLook,
  InkPdfSelectionMenuLook,
  InkPresenterBarLook,
  InkTableViewLook
} from './InkReadingLooks';

/** What a Local graph node is: its shape says it, so color is never alone. */
export enum InkGraphKind {
  NOTE = 'note',
  PAGE = 'page',
  FILE = 'file'
}

/**
 * Local graph (group 6, element 6): drawing helpers for the screen's Canvas (this note in the
 * middle as a filled accent circle, linked notes as circles, handwriting pages as rounded squares,
 * files as diamonds, the link lines and the selected ring), every color from the element's tokens.
 * The screen puts an InkCanvasReaderLayer over it for focus and the screen reader ("Lab 3:
 * springs, note, 2 links") and an InkGraphCard for the selected node.
 */
export class InkGraphDraw {
  static line(ctx: CanvasRenderingContext2D, look: InkLocalGraphLook, x1: number, y1: number, x2: number, y2: number,
    k: number): void {
    ctx.save();
    ctx.strokeStyle = look.line;
    ctx.lineWidth = 1.5 * k;
    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.stroke();
    ctx.restore();
  }

  static node(ctx: CanvasRenderingContext2D, look: InkLocalGraphLook, kind: InkGraphKind, x: number, y: number,
    current: boolean, selected: boolean, label: string, k: number): void {
    const r = (current ? 14 : 10) * k;
    ctx.save();
    ctx.beginPath();
    if (kind === InkGraphKind.PAGE && !current) {
      InkGraphDraw.roundSquare(ctx, new InkRect(x - r, y - r, 2 * r, 2 * r), 3 * k);
    } else if (kind === InkGraphKind.FILE && !current) {
      ctx.moveTo(x, y - r);
      ctx.lineTo(x + r, y);
      ctx.lineTo(x, y + r);
      ctx.lineTo(x - r, y);
      ctx.closePath();
    } else {
      ctx.arc(x, y, r, 0, 2 * Math.PI);
    }
    ctx.fillStyle = current ? look.current : look.node;
    ctx.fill();
    ctx.lineWidth = 1.5 * k;
    ctx.strokeStyle = current ? look.current : look.nodeEdge;
    ctx.stroke();
    if (selected) {
      ctx.beginPath();
      ctx.arc(x, y, r + 5 * k, 0, 2 * Math.PI);
      ctx.lineWidth = 2 * k;
      ctx.strokeStyle = look.ring;
      ctx.stroke();
    }
    if (label.length > 0) {
      ctx.font = `${Math.round((current ? 13 : 12) * k)}px sans-serif`;
      ctx.fillStyle = current ? look.currentLabel : look.label;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'top';
      ctx.fillText(label, x, y + r + 6 * k);
    }
    ctx.restore();
  }

  private static roundSquare(ctx: CanvasRenderingContext2D, r: InkRect, radius: number): void {
    ctx.moveTo(r.x + radius, r.y);
    ctx.arcTo(r.x + r.width, r.y, r.x + r.width, r.y + r.height, radius);
    ctx.arcTo(r.x + r.width, r.y + r.height, r.x, r.y + r.height, radius);
    ctx.arcTo(r.x, r.y + r.height, r.x, r.y, radius);
    ctx.arcTo(r.x, r.y, r.x + r.width, r.y, radius);
    ctx.closePath();
  }
}

/** The selected node's card under the Local graph: its name, where it lives, its links, and Open. */
@Component
export struct InkGraphCard {
  @Prop title: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop openLabel: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};

  build() {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Text(this.title).fontSize(TypeSize.body).fontWeight(FontWeights.headline).fontColor(this.look().cardTitle)
        Text(this.meta).fontSize(TypeSize.footnote).fontColor(this.look().cardMeta)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Text(this.openLabel)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.available ? this.look().openLabel : this.look().disabled)
          .padding({ left: Spacing.s4, right: Spacing.s4 })
      }
      .height(InkTheme.hitTarget(this.mode()))
      .backgroundColor(this.available ? this.look().open : this.look().disabledFill)
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .id(`${this.controlId}Open`)
      .onClick(() => this.onOpen())
    }
    .width('100%')
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().cardEdge })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkLocalGraphLook {
    return InkLocalGraphLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Table view (group 6, element 7), a column header: its name, and for the sorted column the full
 * text color and an arrow ("Due, sorted ascending"). The screen binds the column menu.
 */
@Component
export struct InkTableHeader {
  @Prop label: ResourceStr = '';
  /** 1 ascending, -1 descending, 0 not sorted. */
  @Prop sorted: number = 0;
  @Prop cellWidth: number = 120;
  @Prop spoken: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Row({ space: 4 }) {
      Text(this.label)
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.sorted !== 0 ? this.look().headerSorted : this.look().header)
        .maxLines(1)
      if (this.sorted !== 0) {
        InkIcon({ path: this.sorted > 0 ? 'M 12 5 L 12 19 M 7 10 L 12 5 L 17 10' : 'M 12 5 L 12 19 M 7 14 L 12 19 L 17 14',
          color: this.look().headerSorted, iconSize: 14 })
      }
    }
    .width(this.cellWidth)
    .height(InkTheme.hitTarget(this.mode()))
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(),
      typeof this.spoken === 'string' && this.spoken.length === 0 ? this.label : this.spoken))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkTableViewLook {
    return InkTableViewLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Table view, one row: its cells (`cells`, in `widths`), the first in full text color, the others
 * in the cell color, the selected row's fill and edge, and the row divider. The screen reader reads
 * the row with its header names (`spoken`: "Pendulum, In progress, 14 Nov").
 */
@Component
export struct InkTableRow {
  @Prop cells: string[] = [];
  @Prop widths: number[] = [];
  @Prop spoken: string = '';
  @Prop selected: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Row() {
      ForEach(this.cells, (cell: string, i: number) => {
        Text(cell)
          .fontSize(TypeSize.subhead)
          .fontWeight(i === 0 ? FontWeights.headline : FontWeights.body)
          .fontColor(this.selected ? this.look().selectedText : (i === 0 ? this.look().cell : this.look().meta))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width(i < this.widths.length ? this.widths[i] : 120)
          .padding({ left: Spacing.s2, right: Spacing.s2 })
      }, (cell: string, i: number) => `${i}:${cell}`)
    }
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .backgroundColor(this.selected ? this.look().selectedFill : '#00000000')
    .border(this.selected ? { width: 1.5, color: this.look().selectedEdge } :
      { width: { bottom: 1 }, color: { bottom: this.look().divider } })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(this.spoken.length > 0 ? this.spoken : this.cells.join(', '))
    .attributeModifier(new InkSelectedRow(this.selected))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkTableViewLook {
    return InkTableViewLook.of(InkTheme.colors(this.mode()));
  }
}

/** Kanban board (group 6, element 8), a column's head: its status icon, its value and the count. */
@Component
export struct InkKanbanHeader {
  @Prop icon: string = '';
  @Prop title: ResourceStr = '';
  @Prop count: number = 0;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: this.icon, color: this.look().columnIcon, iconSize: 18 })
      Text(this.title)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().columnTitle)
        .layoutWeight(1)
      Text(`${this.count}`).fontSize(TypeSize.footnote).fontColor(this.look().count)
    }
    .width('100%')
    .padding(Spacing.s2)
    .accessibilityGroup(true)
  }

  private look(): InkKanbanBoardLook {
    return InkKanbanBoardLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Kanban board, a card: the note's name and its tag and date, its edge; `lifted` while it is
 * dragged; `drop` draws the dashed place where it will land with what will change ("Status becomes
 * In progress"). The screen adds the Move to actions. The screen reader says "Exam summary, To do,
 * 2 of 2" (`spoken`).
 */
@Component
export struct InkKanbanCard {
  @Prop title: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop spoken: ResourceStr = '';
  @Prop lifted: boolean = false;
  @Prop drop: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Column({ space: 2 }) {
      Text(this.title)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.drop ? this.look().dropNote : this.look().cardTitle)
      if (typeof this.meta !== 'string' || this.meta.length > 0) {
        Text(this.meta).fontSize(TypeSize.caption).fontColor(this.drop ? this.look().dropNote : this.look().cardMeta)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.drop ? '#00000000' : this.look().card)
    .border({
      width: this.lifted ? 1.5 : 1,
      color: this.drop ? this.look().dropEdge : (this.lifted ? this.look().liftedEdge : this.look().cardEdge),
      style: this.drop ? BorderStyle.Dashed : BorderStyle.Solid
    })
    .shadow(this.lifted && !InkTheme.isEink(this.mode()) ? ShadowStyle.OUTER_DEFAULT_SM : ShadowStyle.OUTER_DEFAULT_XS)
    .focusable(!this.drop)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(),
      typeof this.spoken === 'string' && this.spoken.length === 0 ? this.title : this.spoken))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkKanbanBoardLook {
    return InkKanbanBoardLook.of(InkTheme.colors(this.mode()));
  }
}

/** A Presenter bar button: an icon with its name; the pen and laser can be the chosen tool. */
export class InkPresenterButton {
  id: string = '';
  icon: string = '';
  label: ResourceStr = '';
  /** The pen or laser: true or false; undefined for an action. */
  chosen: boolean | undefined = undefined;
  available: boolean = true;

  constructor(id: string, icon: string, label: ResourceStr, chosen: boolean | undefined = undefined,
    available: boolean = true) {
    this.id = id;
    this.icon = icon;
    this.label = label;
    this.chosen = chosen;
    this.available = available;
  }
}

/**
 * Presenter bar (group 6, element 9): the bar over the slide with its 3:1 edge: the buttons, the
 * slide number ("4 of 12"), the worded End, the time in Presenter view, and the notes handle under
 * it. The chosen pen or laser has its fill and 1.5 vp edge. HarmonyOS ladder step: own-style, a Row
 * in the screen's overlay. The screen reader says "Slide 4 of 12" first (`spoken`).
 */
@Component
export struct InkPresenterBar {
  @Prop buttons: InkPresenterButton[] = [];
  @Prop slideNumber: string = '';
  @Prop spoken: ResourceStr = '';
  @Prop endLabel: ResourceStr = '';
  @Prop time: string = '';
  @Prop clock: string = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onButton: (id: string) => void = () => {};
  onEnd: () => void = () => {};

  build() {
    Column({ space: 4 }) {
      Row({ space: 2 }) {
        Text(this.slideNumber)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().number)
          .padding({ left: Spacing.s3, right: Spacing.s2 })
          .accessibilityText(inkString(this.getUIContext().getHostContext(), this.spoken))
        ForEach(this.buttons, (b: InkPresenterButton) => {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            InkIcon({ path: b.icon, color: this.iconColor(b), iconSize: 22 })
          }
          .width(InkTheme.hitTarget(this.mode()))
          .height(InkTheme.hitTarget(this.mode()))
          .backgroundColor(b.chosen === true ? this.look().tool : '#00000000')
          .border(b.chosen === true ? { width: 1.5, color: this.look().toolEdge } : { width: 0 })
          .enabled(b.available)
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .accessibilityText(inkString(this.getUIContext().getHostContext(), b.label))
          .attributeModifier(new InkSelectedButton(b.chosen))
          .id(`${this.controlId}-${b.id}`)
          .onClick(() => this.onButton(b.id))
        }, (b: InkPresenterButton) => `${b.id}:${b.chosen}:${b.available}`)
        if (this.time.length > 0) {
          Text(this.time).fontSize(TypeSize.subhead).fontColor(this.look().time).padding({ left: Spacing.s2 })
          Text(this.clock).fontSize(TypeSize.footnote).fontColor(this.look().clock).padding({ left: Spacing.s1 })
        }
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.endLabel)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().end)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}End`)
        .onClick(() => this.onEnd())
      }
      .padding(4)
      .borderRadius(Radius.full)
      .backgroundColor(this.look().bar)
      .border({ width: 1, color: this.look().edge })
      // The notes handle: swipe up for this slide's notes.
      Column().width(36).height(4).borderRadius(Radius.full).backgroundColor(this.look().handle)
        .accessibilityLevel('no')
    }
    .id(this.controlId)
  }

  private iconColor(b: InkPresenterButton): string {
    if (!b.available) {
      return this.look().disabled;
    }
    return b.chosen === true ? this.look().toolIcon : this.look().icon;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPresenterBarLook {
    return InkPresenterBarLook.of(InkTheme.colors(this.mode()));
  }
}

/** A PDF selection menu action: its label, or More (`more`), and whether this document allows it. */
export class InkSelectionAction {
  id: string = '';
  label: ResourceStr = '';
  available: boolean = true;

  constructor(id: string, label: ResourceStr, available: boolean = true) {
    this.id = id;
    this.label = label;
    this.available = available;
  }
}

/**
 * PDF selection menu (group 6, element 10): the highlight colors as 44 vp dots with their edges
 * ("Yellow highlight"), the divider, the actions in words (Copy, Add note, Look up), and More with
 * its fill and edge while its menu is open. HarmonyOS ladder step: own-control, the builder of the
 * ePub's bindSelectionMenu and the bar over the PDF Kit view.
 */
@Component
export struct InkSelectionMenu {
  @Prop colors: string[] = [];
  @Prop colorNames: ResourceStr[] = [];
  @Prop actions: InkSelectionAction[] = [];
  @Prop moreLabel: ResourceStr = '';
  @Prop moreOpen: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onColor: (index: number) => void = () => {};
  onAction: (id: string) => void = () => {};
  onMore: () => void = () => {};

  build() {
    Row({ space: 2 }) {
      ForEach(this.colors, (color: string, i: number) => {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Circle({ width: 22, height: 22 }).fill(color).stroke(this.look().colorEdge).strokeWidth(1)
        }
        .width(InkTheme.hitTarget(this.mode()))
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(i < this.colorNames.length ?
          inkString(this.getUIContext().getHostContext(), this.colorNames[i]) : '')
        .id(`${this.controlId}-color-${i}`)
        .onClick(() => this.onColor(i))
      }, (color: string, i: number) => `${i}:${color}`)
      Column().width(1).height(24).backgroundColor(this.look().divider).margin({ left: 4, right: 4 })
        .accessibilityLevel('no')
      ForEach(this.actions, (a: InkSelectionAction) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(a.label).fontSize(TypeSize.subhead).fontColor(a.available ? this.look().label : this.look().disabled)
        }
        .height(InkTheme.hitTarget(this.mode()))
        .padding({ left: Spacing.s2, right: Spacing.s2 })
        .borderRadius(Radius.m)
        .backgroundColor('#00000000')
        .enabled(a.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}-${a.id}`)
        .onClick(() => this.onAction(a.id))
      }, (a: InkSelectionAction) => `${a.id}:${a.available}`)
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        InkIcon({ path: InkGlyphs.more, color: this.moreOpen ? this.look().openLabel : this.look().label, iconSize: 20 })
      }
      .width(InkTheme.hitTarget(this.mode()))
      .height(InkTheme.hitTarget(this.mode()))
      .borderRadius(Radius.m)
      .backgroundColor(this.moreOpen ? this.look().open : '#00000000')
      .border(this.moreOpen ? { width: 1.5, color: this.look().openEdge } : { width: 0 })
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.moreLabel))
      .attributeModifier(new InkSelectedButton(this.moreOpen))
      .id(`${this.controlId}More`)
      .onClick(() => this.onMore())
    }
    .padding(4)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().bar)
    .border({ width: 1, color: this.look().edge })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPdfSelectionMenuLook {
    return InkPdfSelectionMenuLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Extra margin (group 6, element 12): the pull handle at the margin's outer edge with its grip,
 * read as "Extra margin, 40 percent, adjustable"; the arrow keys step 5 % at a time. While pulling
 * the screen shows `widthLabel`. Off in read mode. The margin paper and its join line are drawn by
 * InkMarginDraw.
 */
@Component
export struct InkMarginHandle {
  @Prop percent: number = 0;
  @Prop label: ResourceStr = '';
  @Prop widthLabel: string = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onStep: (direction: number) => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      Column({ space: 3 }) {
        Column().width(2).height(16).backgroundColor(this.available ? this.look().grip : this.look().disabled)
        Column().width(2).height(16).backgroundColor(this.available ? this.look().grip : this.look().disabled)
      }
      .justifyContent(FlexAlign.Center)
      .width(20)
      .height(InkTheme.hitTarget(this.mode()) + Spacing.s4)
      .borderRadius(Radius.m)
      .backgroundColor(this.look().handle)
      .border({ width: 1, color: this.available ? this.look().handleEdge : this.look().disabled })
      if (this.widthLabel.length > 0) {
        Text(this.widthLabel).fontSize(TypeSize.caption).fontColor(this.look().label).accessibilityLevel('no')
      }
    }
    .responseRegion({ x: -14, y: 0, width: 48, height: '100%' })
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(`${inkString(this.getUIContext().getHostContext(), this.label)}, ${Math.round(this.percent)} %`)
    .onKeyEvent((event: KeyEvent) => {
      if (event.type !== KeyType.Down) {
        return;
      }
      if (event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT || event.keyCode === KeyCode.KEYCODE_DPAD_UP) {
        this.onStep(1);
        event.stopPropagation();
      } else if (event.keyCode === KeyCode.KEYCODE_DPAD_LEFT || event.keyCode === KeyCode.KEYCODE_DPAD_DOWN) {
        this.onStep(-1);
        event.stopPropagation();
      }
    })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkExtraMarginLook {
    return InkExtraMarginLook.of(InkTheme.colors(this.mode()));
  }
}

/** The Extra margin's paper and its join line, for the screen's Canvas beside the PDF page. */
export class InkMarginDraw {
  /** The margin strip in the page color with its ruled lines every `gap` px, and the join line at `joinX`. */
  static paper(ctx: CanvasRenderingContext2D, look: InkExtraMarginLook, r: InkRect, gap: number, joinX: number,
    k: number): void {
    ctx.save();
    ctx.fillStyle = look.paper;
    ctx.fillRect(r.x, r.y, r.width, r.height);
    ctx.strokeStyle = look.lines;
    ctx.lineWidth = 1 * k;
    for (let y = r.y + gap; y < r.y + r.height; y += gap) {
      ctx.beginPath();
      ctx.moveTo(r.x, y);
      ctx.lineTo(r.x + r.width, y);
      ctx.stroke();
    }
    ctx.strokeStyle = look.join;
    ctx.beginPath();
    ctx.moveTo(joinX, r.y);
    ctx.lineTo(joinX, r.y + r.height);
    ctx.stroke();
    ctx.restore();
  }
}

/**
 * Excerpt (group 6, element 13), its footer: the source's icon, name and page as a link ("Mechanics,
 * page 112, link"), or the missing source in words. The clipping above it is the screen's image;
 * `content` holds it. The selection outline on the page is the canvas's (InkCanvasDraw.dashedFrame in
 * InkExcerptLook.select on its halo).
 */
@Component
export struct InkExcerpt {
  @Prop icon: string = '';
  @Prop source: ResourceStr = '';
  @Prop missing: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam content: () => void = this.noContent;
  onSource: () => void = () => {};

  @Builder
  noContent() {
  }

  build() {
    Column() {
      Column() {
        this.content()
      }
      .width('100%')
      .backgroundColor(this.look().clip)
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: this.icon, color: this.missing ? this.look().disabled : this.look().source, iconSize: 16 })
        Text(this.source)
          .fontSize(TypeSize.footnote)
          .fontColor(this.missing ? this.look().disabled : this.look().source)
          .decoration({ type: this.missing ? TextDecorationType.None : TextDecorationType.Underline })
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) - Spacing.s2 })
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .backgroundColor(this.look().footer)
      .enabled(!this.missing)
      .focusable(!this.missing)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .accessibilityGroup(true)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.source))
      .id(`${this.controlId}Source`)
      .onClick(() => this.onSource())
    }
    .width('100%')
    .clip(true)
    .borderRadius(Radius.m)
    .border({ width: 1, color: this.look().edge })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkExcerptLook {
    return InkExcerptLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * PDF form field (group 6, element 14): the edge of a field over the PDF page while Highlight
 * fields is on, the 2 vp focused edge with its 2 vp ring, and a signature field's dashed edge
 * (unavailable). The value, mark and caret are the field's own (TextInput, Checkbox, Radio in
 * InkPdfFormFieldLook's colors); `content` holds it.
 */
@Component
export struct InkFormFieldFrame {
  @Prop focused: boolean = false;
  @Prop signature: boolean = false;
  @Prop shown: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam content: () => void = this.noContent;

  @Builder
  noContent() {
  }

  build() {
    Stack() {
      this.content()
    }
    .width('100%')
    .height('100%')
    .borderRadius(2)
    .border(this.edge())
    .outline(this.focused ? { width: 2, color: this.look().focus, radius: 4 } : { width: 0 })
  }

  private edge(): BorderOptions {
    if (!this.shown && !this.focused) {
      return { width: 0 };
    }
    if (this.signature) {
      return { width: 1, color: this.look().disabled, style: BorderStyle.Dashed };
    }
    return { width: this.focused ? 2 : 1, color: this.look().edge };
  }

  private look(): InkPdfFormFieldLook {
    return InkPdfFormFieldLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * PDF form field (group 6, element 14), a checkbox: the system Checkbox at the size of the PDF's box,
 * its check in the element's mark color. `onFocusChange` lets the frame draw the focused edge.
 */
@Component
export struct InkFormFieldCheck {
  @Prop on: boolean = false;
  /** The field's name in the PDF, the Checkbox's name. */
  @Prop name: string = '';
  @Prop boxSize: number = 0;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  /** The id of the control inside, for Next and tests. */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onFocusChange: (focused: boolean) => void = () => {};
  onToggle: (on: boolean) => void = () => {};

  build() {
    Checkbox({ name: this.name, group: '' })
      .select(this.on)
      .selectedColor(this.look().mark)
      .width(this.boxSize)
      .height(this.boxSize)
      .enabled(this.available)
      .onFocus(() => this.onFocusChange(true))
      .onBlur(() => this.onFocusChange(false))
      .onChange((on: boolean) => this.onToggle(on))
      .id(this.controlId)
  }

  private look(): InkPdfFormFieldLook {
    return InkPdfFormFieldLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * PDF form field (group 6, element 14), a radio button: the system Radio at the size of the PDF's
 * box, its dot in the element's mark color; the buttons of one PDF field share `group`.
 */
@Component
export struct InkFormFieldRadio {
  @Prop checked: boolean = false;
  /** This button's export value. */
  @Prop value: string = '';
  @Prop group: string = '';
  @Prop boxSize: number = 0;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onFocusChange: (focused: boolean) => void = () => {};
  /** Only when it is turned on; a radio button is never turned off by a tap. */
  onChecked: () => void = () => {};

  build() {
    Radio({ value: this.value, group: this.group })
      .checked(this.checked)
      .radioStyle({ checkedBackgroundColor: this.look().mark })
      .width(this.boxSize)
      .height(this.boxSize)
      .enabled(this.available)
      .onFocus(() => this.onFocusChange(true))
      .onBlur(() => this.onFocusChange(false))
      .onChange((checked: boolean) => {
        if (checked) {
          this.onChecked();
        }
      })
      .id(this.controlId)
  }

  private look(): InkPdfFormFieldLook {
    return InkPdfFormFieldLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * PDF form field (group 6, element 14), a text field: the system TextInput filling the PDF's box at
 * the box's font size, the caret in the element's caret color. The typed text sits on the PDF's
 * paper, so the screen gives its color (`textColor`). Next goes on with `onNext`; `onEditChange`
 * tells the frame and saves the value when you leave.
 */
@Component
export struct InkFormFieldText {
  @Prop value: string = '';
  @Prop textSize: number = 12;
  @Prop textColor: string = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  editMenu: EditMenuOptions = INK_PLAIN_MENU;
  onValue: (value: string) => void = () => {};
  onNext: () => void = () => {};
  onEditChange: (editing: boolean) => void = () => {};

  build() {
    TextInput({ text: this.value })
      .editMenuOptions(this.editMenu)
      .width('100%')
      .height('100%')
      .fontSize(this.textSize)
      .fontColor(this.textColor)
      .caretColor(this.look().caret)
      .padding({ left: 2, right: 2, top: 0, bottom: 0 })
      .borderRadius(2)
      .backgroundColor('#00000000')
      .enabled(this.available)
      .enterKeyType(EnterKeyType.Next)
      .onChange((v: string) => this.onValue(v))
      .onSubmit(() => this.onNext())
      .onEditChange((editing: boolean) => this.onEditChange(editing))
      .id(this.controlId)
  }

  private look(): InkPdfFormFieldLook {
    return InkPdfFormFieldLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * ePub reader settings (group 6, element 15), a page color: the color with its Aa sample in the
 * reading text color, its edge, and the 2.5 vp accent ring around the chosen one. The screen reader
 * says "Sepia, page color, selected" (`label`). The panel's slider and segments are group 1's.
 */
@Component
export struct InkPageColorOption {
  @Prop page: string = '#FFFFFF';
  @Prop ink: string = '#1A1A1A';
  @Prop label: ResourceStr = '';
  @Prop chosen: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Column({ space: 4 }) {
      Text('Aa')
        .fontSize(TypeSize.headline)
        .fontColor(this.ink)
        .textAlign(TextAlign.Center)
        .width(56)
        .height(56)
        .borderRadius(Radius.m)
        .backgroundColor(this.page)
        .border({ width: 1, color: this.look().swatchEdge })
        .outline(this.chosen ? { width: 2.5, color: this.look().chosen, radius: Radius.m + 2 } : { width: 0 })
      Text(this.label).fontSize(TypeSize.caption).fontColor(this.available ? this.look().text : this.look().disabled)
    }
    .padding(4)
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedColumn(this.chosen))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkEpubReaderSettingsLook {
    return InkEpubReaderSettingsLook.of(InkTheme.colors(this.mode()));
  }
}

/** A Look up card action: its icon, label (with a count: "Search this book, 6 results") and whether it works now. */
export class InkLookUpAction {
  id: string = '';
  icon: string = '';
  label: ResourceStr = '';
  available: boolean = true;

  constructor(id: string, icon: string, label: ResourceStr, available: boolean = true) {
    this.id = id;
    this.icon = icon;
    this.label = label;
    this.available = available;
  }
}

/**
 * Look up card (group 6, element 16): the looked-up words, the kind of word, the meaning or
 * translation (a translation into Arabic runs right to left on its own), the actions with their
 * edges, and a worded link (Change language). HarmonyOS ladder step: own-style, the builder of the
 * screen's bindPopup at the selection (bindSheet on phones).
 */
@Component
export struct InkLookUpCard {
  @Prop word: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop text: string = '';
  @Prop textRtl: boolean = false;
  @Prop actions: InkLookUpAction[] = [];
  @Prop linkLabel: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: (id: string) => void = () => {};
  onLink: () => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.word).fontSize(TypeSize.headline).fontWeight(FontWeights.headline).fontColor(this.look().word)
      if (typeof this.meta !== 'string' || this.meta.length > 0) {
        Text(this.meta).fontSize(TypeSize.footnote).fontColor(this.look().meta)
      }
      Text(this.text)
        .fontSize(TypeSize.body)
        .lineHeight(LineHeight.body)
        .fontColor(this.look().text)
        .direction(this.textRtl ? Direction.Rtl : Direction.Auto)
        .textAlign(TextAlign.Start)
        .width('100%')
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
        ForEach(this.actions, (a: InkLookUpAction) => {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 4 }) {
              InkIcon({ path: a.icon, color: a.available ? this.look().action : this.look().disabled, iconSize: 16 })
              Text(a.label).fontSize(TypeSize.footnote).fontColor(a.available ? this.look().action : this.look().disabled)
            }
            .padding({ left: Spacing.s3, right: Spacing.s3 })
          }
          .height(InkTheme.hitTarget(this.mode()) - Spacing.s1)
          .backgroundColor('#00000000')
          .border({ width: 1, color: a.available ? this.look().actionEdge : this.look().disabled })
          .enabled(a.available)
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .accessibilityText(inkString(this.getUIContext().getHostContext(), a.label))
          .id(`${this.controlId}-${a.id}`)
          .onClick(() => this.onAction(a.id))
        }, (a: InkLookUpAction) => `${a.id}:${a.available}`)
      }
      if (typeof this.linkLabel !== 'string' || this.linkLabel.length > 0) {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(this.linkLabel).fontSize(TypeSize.footnote).fontColor(this.look().link)
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}Link`)
        .onClick(() => this.onLink())
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().edge })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkLookUpCardLook {
    return InkLookUpCardLook.of(InkTheme.colors(this.mode()));
  }
}
