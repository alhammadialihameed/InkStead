// SPDX-License-Identifier: GPL-3.0-or-later

import { PenBoxTokens, ToolTrayTokens } from '../ElementTokens';
import { FontWeights, Motion, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkSelectedButton, InkSelectedColumn } from '../InkA11y';
import { InkSliderReport } from '../controls/InkSlider';

/** The colors of the Tool tray (design/elements/tool-tray.json). Pure, for the tests. */
export class InkToolTrayLook {
  fill: string = '';
  edge: string = '';
  barrel: string = '';
  penEdge: string = '';
  lasso: string = '';
  plate: string = '';
  number: string = '';
  swatchRing: string = '';
  chosen: string = '';
  icon: string = '';
  muted: string = '';
  highlight: string = '';
  selectedFill: string = '';
  selectedEdge: string = '';
  selectedIcon: string = '';
  tile: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkToolTrayLook {
    const look = new InkToolTrayLook();
    look.fill = ToolTrayTokens.fill(c);
    look.edge = ToolTrayTokens.edge(c);
    look.barrel = ToolTrayTokens.barrel(c);
    look.penEdge = ToolTrayTokens.penEdge(c);
    look.lasso = ToolTrayTokens.lasso(c);
    look.plate = ToolTrayTokens.plate(c);
    look.number = ToolTrayTokens.number(c);
    look.swatchRing = ToolTrayTokens.swatchRing(c);
    look.chosen = ToolTrayTokens.chosen(c);
    look.icon = ToolTrayTokens.icon(c);
    look.muted = ToolTrayTokens.muted(c);
    look.highlight = ToolTrayTokens.highlight(c);
    look.selectedFill = ToolTrayTokens.selectedFill(c);
    look.selectedEdge = ToolTrayTokens.selectedEdge(c);
    look.selectedIcon = ToolTrayTokens.selectedIcon(c);
    look.tile = ToolTrayTokens.tile(c);
    look.disabled = ToolTrayTokens.disabled(c);
    return look;
  }

  /** How far a pen that isn't chosen sits below the chosen one: 16 vp, the selection mark. */
  static readonly RAISE: number = 16;
}

/**
 * Tool tray (group 5, element 5), the HarmonyOS pen panel: it floats over the page, can be dragged
 * by its handle and collapses to one round button (the tablet pattern). HarmonyOS ladder step:
 * none, our own panel: tool-tray-fill with its 1 vp edge and a shadow (none in e-ink). The screen
 * passes its pens, colors and buttons as `content`; `collapsedIcon` is the pen in hand, shown on the
 * round button. The screen reader says "Collapse pen panel, button" and "Open pen panel, button".
 */
@Component
export struct InkToolTray {
  @Prop collapsed: boolean = false;
  @Prop collapsedIcon: string = '';
  @Prop collapseLabel: ResourceStr = $r('app.string.ink_tray_collapse');
  @Prop openLabel: ResourceStr = $r('app.string.ink_tray_open');
  /** A rail on the leading or trailing edge: the tools stacked. */
  @Prop vertical: boolean = false;
  /** False keeps the panel where the screen puts it (docked bar, rail). */
  @Prop movable: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State dragX: number = 0;
  @State dragY: number = 0;
  private startX: number = 0;
  private startY: number = 0;
  @BuilderParam content: () => void = this.noContent;
  onCollapse: (collapsed: boolean) => void = () => {};

  @Builder
  noContent() {
  }

  build() {
    Stack() {
      if (this.collapsed) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: this.collapsedIcon, color: this.look().icon })
        }
        .width(InkTheme.hitTarget(this.mode()) + Spacing.s2)
        .height(InkTheme.hitTarget(this.mode()) + Spacing.s2)
        .backgroundColor(this.look().fill)
        .border({ width: 1, color: this.look().edge })
        .shadow(this.panelShadow())
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.openLabel))
        .id(`${this.controlId}Open`)
        .onClick(() => this.onCollapse(false))
      } else {
        Flex({
          direction: this.vertical ? FlexDirection.Column : FlexDirection.Row,
          alignItems: this.vertical ? ItemAlign.Center : ItemAlign.End
        }) {
          this.content()
          this.handle()
        }
        .padding(Spacing.s2)
        .borderRadius(Radius.xl)
        .backgroundColor(this.look().fill)
        .border({ width: 1, color: this.look().edge })
        .shadow(this.panelShadow())
      }
    }
    .translate({ x: this.dragX, y: this.dragY })
    .id(this.controlId)
  }

  /** The grip at the end of the panel: tap to collapse, drag to move. */
  @Builder
  handle() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Column()
        .width(this.vertical ? 20 : 4)
        .height(this.vertical ? 4 : 20)
        .borderRadius(Radius.full)
        .backgroundColor(this.look().muted)
    }
    .width(this.vertical ? InkTheme.hitTarget(this.mode()) : Spacing.s8)
    .height(this.vertical ? Spacing.s8 : InkTheme.hitTarget(this.mode()))
    .borderRadius(Radius.m)
    .backgroundColor('#00000000')
    .alignSelf(ItemAlign.Center)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.collapseLabel))
    .id(`${this.controlId}Collapse`)
    .onClick(() => this.onCollapse(true))
    .gesture(
      PanGesture({ distance: 4 })
        .onActionStart(() => {
          this.startX = this.dragX;
          this.startY = this.dragY;
        })
        .onActionUpdate((event: GestureEvent) => {
          if (this.movable) {
            this.dragX = this.startX + event.offsetX;
            this.dragY = this.startY + event.offsetY;
          }
        })
    )
  }

  private panelShadow(): ShadowOptions {
    if (InkTheme.isEink(this.mode())) {
      return { radius: 0 };
    }
    return { radius: 16, color: '#29000000', offsetY: 4 };
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkToolTrayLook {
    return InkToolTrayLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * One pen standing in the tray: the screen draws the pen itself (`pen`, its barrel in
 * tool-tray-barrel with its tool-tray-pen-edge and the ink on its tip); this slot gives it the
 * target, the 16 vp rise of the chosen pen (the selection mark, at once in e-ink), the
 * width plate of a highlighter (`widthMm`), and the screen reader's "Ballpoint pen, black,
 * selected".
 */
@Component
export struct InkTrayPenSlot {
  @Prop label: ResourceStr = '';
  @Prop inkName: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  /** A highlighter's width on its plate, "5"; empty for none. */
  @Prop widthMm: string = '';
  @Prop slotWidth: number = 34;
  @Prop slotHeight: number = 84;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam pen: () => void = this.noPen;
  onTap: () => void = () => {};

  @Builder
  noPen() {
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          this.pen()
        }
        .translate({ y: this.selected ? 0 : InkToolTrayLook.RAISE })
        .animation({ duration: InkTheme.duration(Motion.short, this.mode()), curve: Curve.EaseOut })
        if (this.widthMm.length > 0) {
          Text(this.widthMm)
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.headline)
            .fontColor(this.available ? this.look().number : this.look().disabled)
            .backgroundColor(this.look().plate)
            .borderRadius(Radius.s)
            .padding({ left: 3, right: 3 })
            .margin({ top: this.slotHeight / 2 + (this.selected ? 0 : InkToolTrayLook.RAISE) })
            .accessibilityLevel('no')
        }
      }
      .width(this.slotWidth)
      .height(this.slotHeight)
      .clip(true)
      .opacity(this.available ? 1 : 0.38)
    }
    // 48 vp to tap (it was 40); the chosen pen also has an accent edge under it, not only its height (contrast audit,
    // selected = fill + accent edge).
    .width(Math.max(this.slotWidth, InkTheme.hitTarget(this.mode())))
    .height(this.slotHeight)
    .borderRadius({ topLeft: Radius.s, topRight: Radius.s })
    .border({ width: { bottom: this.selected ? 3 : 0 }, color: InkTheme.colors(this.mode()).accent })
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(this.spoken())
    .attributeModifier(new InkSelectedButton(this.selected))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    const parts: string[] = [inkString(ctx, this.label)];
    const ink = inkString(ctx, this.inkName);
    if (ink.length > 0) {
      parts.push(ink);
    }
    return parts.join(', ');
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkToolTrayLook {
    return InkToolTrayLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * A pen standing in the tray, drawn flat as on the Tool tray page (the owner chose the design over
 * the prototype's pictures, 2026-11-24): the barrel in tool-tray-barrel (the page color) with its
 * tool-tray-pen-edge, and the pen's `ink` on its tip and band. `tool` picks the shape: a pen
 * (ballpoint, fountain, pencil, art pens), the highlighter's broad chisel, the eraser's block, the
 * lasso with its dashed loop in tool-tray-lasso, the ruler with its marks. Decoration: the slot
 * around it (InkTrayPenSlot) is the button and says its name.
 */
@Component
export struct InkTrayPen {
  @Prop tool: string = 'ballpoint';
  @Prop ink: string = '#1A1A1A';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Stack({ alignContent: Alignment.Top }) {
      if (this.tool === 'ruler') {
        Column() {
          ForEach([0, 1, 2, 3, 4, 5, 6, 7], (i: number) => {
            Column()
              .width(i % 2 === 0 ? 8 : 5)
              .height(1)
              .backgroundColor(this.look().penEdge)
              .margin({ top: 7 })
          }, (i: number) => `${i}`)
        }
        .width(22)
        .height(76)
        .margin({ top: 8 })
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 2 })
        .borderRadius({ topLeft: 3, topRight: 3 })
        .backgroundColor(this.look().barrel)
        .border({ width: 1, color: this.look().penEdge })
      } else if (this.tool === 'eraser') {
        Column() {
          Column().width('100%').height(14).backgroundColor(this.look().tile)
            .border({ width: { bottom: 1 }, color: { bottom: this.look().penEdge } })
        }
        .width(20)
        .height(72)
        .margin({ top: 12 })
        .borderRadius({ topLeft: 4, topRight: 4 })
        .backgroundColor(this.look().barrel)
        .border({ width: 1, color: this.look().penEdge })
        .clip(true)
      } else {
        // The tip: a point for a pen, a broad chisel for the highlighter.
        Path()
          .commands(this.tool === 'highlighter' ?
            `M ${vp2px(9)} ${vp2px(18)} L ${vp2px(9)} ${vp2px(8)} L ${vp2px(25)} ${vp2px(4)} L ${vp2px(25)} ${vp2px(18)} Z` :
            `M ${vp2px(11)} ${vp2px(20)} L ${vp2px(17)} ${vp2px(4)} L ${vp2px(23)} ${vp2px(20)} Z`)
          .fill(this.tool === 'lasso' ? this.look().barrel : this.ink)
          .stroke(this.look().penEdge)
          .strokeWidth(1)
          .width(34)
          .height(22)
        Column() {
          // The band in the pen's ink, under the tip.
          Column()
            .width('100%')
            .height(4)
            .margin({ top: 4 })
            .backgroundColor(this.tool === 'lasso' ? this.look().lasso : this.ink)
          if (this.tool === 'lasso') {
            Column()
              .width(10)
              .height(10)
              .margin({ top: 6 })
              .borderRadius(Radius.full)
              .border({ width: 1.5, color: this.look().lasso, style: BorderStyle.Dashed })
          }
        }
        .width(this.tool === 'highlighter' ? 18 : 14)
        .height(66)
        .margin({ top: 18 })
        .borderRadius({ topLeft: 2, topRight: 2 })
        .backgroundColor(this.look().barrel)
        .border({ width: 1, color: this.look().penEdge })
      }
    }
    .width(34)
    .height(84)
    .accessibilityLevel('no')
  }

  private look(): InkToolTrayLook {
    return InkToolTrayLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** The wheel's colors: decoration, the same in every theme. */
const WHEEL: Array<[ResourceColor, number]> = [['#D62828', 0], ['#F07F1A', 0.17], ['#FFE14D', 0.34],
  ['#2A9D4B', 0.5], ['#3FA7E0', 0.67], ['#7B3FB8', 0.84], ['#D62828', 1]];

/**
 * The color wheel after the tray's colors: it opens the Color picker. Its colors are decoration;
 * its ring in tool-tray-swatch-ring carries it. The screen reader says its `label` ("More colors").
 */
@Component
export struct InkTrayColorWheel {
  @Prop label: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack() {
        Column()
          .width(28)
          .height(28)
          .borderRadius(Radius.full)
          .sweepGradient({ center: [14, 14], colors: WHEEL })
          .border({ width: 1, color: this.available ? this.look().swatchRing : this.look().disabled })
          .opacity(this.available ? 1 : 0.38)
        Circle({ width: 10, height: 10 }).fill(this.look().fill)
      }
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkToolTrayLook {
    return InkToolTrayLook.of(InkTheme.colors(this.mode()));
  }
}

/** The colors of the Pen box (design/elements/pen-box.json). Pure, for the tests. */
export class InkPenBoxLook {
  label: string = '';
  tile: string = '';
  tileEdge: string = '';
  name: string = '';
  kind: string = '';
  selectedFill: string = '';
  selectedEdge: string = '';
  selectedText: string = '';
  add: string = '';
  track: string = '';
  fill: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkPenBoxLook {
    const look = new InkPenBoxLook();
    look.label = PenBoxTokens.label(c);
    look.tile = PenBoxTokens.tile(c);
    look.tileEdge = PenBoxTokens.tileEdge(c);
    look.name = PenBoxTokens.nameColor(c);
    look.kind = PenBoxTokens.kind(c);
    look.selectedFill = PenBoxTokens.selectedFill(c);
    look.selectedEdge = PenBoxTokens.selectedEdge(c);
    look.selectedText = PenBoxTokens.selectedText(c);
    look.add = PenBoxTokens.add(c);
    look.track = PenBoxTokens.track(c);
    look.fill = PenBoxTokens.fill(c);
    look.disabled = PenBoxTokens.disabled(c);
    return look;
  }

  /** A stroke sample's width in vp, from the pen's width in mm: at least 1, at most 12. */
  static sampleWidth(mm: number): number {
    return Math.min(12, Math.max(1, mm * 72 / 25.4));
  }
}

/** A group's name above its tiles in the Pen box ("Ink", "Brushes"). */
@Component
export struct InkPenBoxLabel {
  @Prop text: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Text(this.text)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(InkPenBoxLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))).label)
      .width('100%')
      .padding({ top: Spacing.s2, bottom: Spacing.s1 })
  }
}

/**
 * Pen box (group 5, element 6), one saved pen: a short stroke in its ink and width, its name and its
 * type with the width ("Fountain · 0.7"). The pen in hand has the accent container fill and its 1.5
 * vp edge. `add` makes it the + tile at the end of a group (dashed edge), off while the pen in hand
 * is already saved. HarmonyOS ladder step: none, our tiles; the screen puts them in a Grid with
 * drag to reorder and binds the long press menu. The screen reader says "Blue, fountain pen, 0.7
 * millimeters, selected" (`spoken`).
 */
@Component
export struct InkPenTile {
  @Prop name: ResourceStr = '';
  @Prop kind: ResourceStr = '';
  @Prop spoken: ResourceStr = '';
  @Prop ink: string = '#1F5FBF';
  @Prop mm: number = 0.7;
  /** A highlighter's broad, see-through stroke. */
  @Prop highlighter: boolean = false;
  @Prop selected: boolean = false;
  @Prop add: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      if (this.add) {
        Text('+')
          .fontSize(TypeSize.title)
          .fontColor(this.available ? this.look().add : this.look().disabled)
          .height(28)
      } else {
        Path()
          .commands('M 6 20 C 22 4 40 30 58 10')
          .stroke(this.ink)
          .strokeOpacity(this.highlighter ? 0.5 : 1)
          .strokeWidth(vp2px(PenTileWidth.of(this.mm, this.highlighter)))
          .strokeLineCap(this.highlighter ? LineCapStyle.Square : LineCapStyle.Round)
          .fill('#00000000')
          .width(64)
          .height(28)
          .accessibilityLevel('no')
        Text(this.name)
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.headline)
          .fontColor(this.selected ? this.look().selectedText : this.look().name)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.kind)
          .fontSize(TypeSize.caption)
          .fontColor(this.selected ? this.look().selectedText : this.look().kind)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 88 })
    .justifyContent(FlexAlign.Center)
    .padding(Spacing.s2)
    .borderRadius(Radius.m)
    .backgroundColor(this.selected ? this.look().selectedFill : this.look().tile)
    .border(this.edge())
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(this.words())
    .attributeModifier(new InkSelectedColumn(this.add ? undefined : this.selected))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private edge(): BorderOptions {
    if (this.selected) {
      return { width: 1.5, color: this.look().selectedEdge };
    }
    return {
      width: 1,
      color: this.available ? this.look().tileEdge : this.look().disabled,
      style: this.add ? BorderStyle.Dashed : BorderStyle.Solid
    };
  }

  private words(): string {
    const ctx = this.getUIContext().getHostContext();
    const spoken = inkString(ctx, this.spoken);
    return spoken.length > 0 ? spoken : inkString(ctx, this.name);
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPenBoxLook {
    return InkPenBoxLook.of(InkTheme.colors(this.mode()));
  }
}

/** A tile's sample stroke width: the pen's own, a highlighter's broad. Pure, for the tests. */
export class PenTileWidth {
  static of(mm: number, highlighter: boolean): number {
    return highlighter ? Math.max(8, InkPenBoxLook.sampleWidth(mm)) : InkPenBoxLook.sampleWidth(mm);
  }
}

/**
 * A Watercolor setting in the Pen box (Width, Wetness, Paper texture): its name, its value and a
 * track in pen-box-track filled in pen-box-fill up to the value. HarmonyOS ladder step: native, the
 * ArkUI Slider in these colors; the screen reader says "Wetness, 60 percent, slider".
 */
@Component
export struct InkPenBoxSetting {
  @Prop label: ResourceStr = '';
  @Prop valueText: string = '';
  @Prop value: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onValue: (value: number) => void = () => {};
  onValueEnd: (value: number) => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      Row() {
        Text(this.label)
          .fontSize(TypeSize.subhead)
          .fontColor(this.available ? this.look().name : this.look().disabled)
          .layoutWeight(1)
        Text(this.valueText)
          .fontSize(TypeSize.subhead)
          .fontColor(this.available ? this.look().kind : this.look().disabled)
      }
      .width('100%')
      .accessibilityLevel('no')
      Slider({ value: this.value, min: this.min, max: this.max, step: this.step, style: SliderStyle.OutSet })
        .trackColor(this.look().track)
        .selectedColor(this.available ? this.look().fill : this.look().disabled)
        .blockColor(this.available ? this.look().fill : this.look().disabled)
        .width('100%')
        .enabled(this.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(`${inkString(this.getUIContext().getHostContext(), this.label)}, ${this.valueText}`)
        .id(this.controlId)
        .onChange((value: number, mode: SliderChangeMode) => {
          InkSliderReport.deliver(value, mode, InkTheme.isEink(this.mode()), (v: number) => this.onValue(v),
            (v: number) => this.onValueEnd(v));
        })
    }
    .width('100%')
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPenBoxLook {
    return InkPenBoxLook.of(InkTheme.colors(this.mode()));
  }
}
