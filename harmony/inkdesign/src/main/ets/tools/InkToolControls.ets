// SPDX-License-Identifier: GPL-3.0-or-later

import { SwatchTokens, ToolButtonTokens, WidthPickerTokens, WidthSliderTokens } from '../ElementTokens';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkNumber, inkString } from '../InkText';
import { InkSelectedButton } from '../InkA11y';
import { InkSliderReport } from '../controls/InkSlider';

/** A swatch's color, 24 vp; its target is the full hit target. */
const SWATCH_SIZE: number = 24;

/** The colors of a pen Swatch (design/elements/swatch.json). Pure, for the tests. */
export class InkPenSwatchLook {
  ring: string = '';
  selected: string = '';
  highlight: string = '';
  empty: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkPenSwatchLook {
    const look = new InkPenSwatchLook();
    look.ring = SwatchTokens.ring(c);
    look.selected = SwatchTokens.selected(c);
    look.highlight = SwatchTokens.highlight(c);
    look.empty = SwatchTokens.empty(c);
    look.disabled = SwatchTokens.disabled(c);
    return look;
  }
}

/**
 * Swatch (group 5, element 1): one ink or highlighter color in the tray, the pen box, the lasso's
 * Color and the color picker. HarmonyOS ladder step: none, our own swatch: a 24 vp circle (a
 * highlighter: a 24 vp square with 6 vp corners) with its 1 vp ring, in a 48 vp target; the chosen
 * one has the 2 vp accent ring outside a 2 vp gap. With the eraser or the lasso in hand
 * (`available` false) it is an empty ring with a slash. `color` comes from the stored pen palette,
 * the same in every theme; `label` is its name ("Blue"), so the screen reader says "Blue, selected".
 */
@Component
export struct InkPenSwatch {
  @Prop color: string = '#1F5FBF';
  @Prop label: ResourceStr = '';
  @Prop highlighter: boolean = false;
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack() {
        if (this.selected && this.available) {
          // The selection mark: 2 vp accent ring outside a 2 vp gap.
          Column()
            .width(SWATCH_SIZE + 8)
            .height(SWATCH_SIZE + 8)
            .borderRadius(this.highlighter ? Radius.s + 4 : Radius.full)
            .border({ width: 2, color: this.look().selected })
        }
        Column()
          .width(SWATCH_SIZE)
          .height(SWATCH_SIZE)
          .borderRadius(this.highlighter ? Radius.s : Radius.full)
          .backgroundColor(this.available ? this.color : this.look().empty)
          .border({ width: 1, color: this.available ? this.look().ring : this.look().disabled })
        if (!this.available) {
          // The slash of an unavailable color.
          Line()
            .startPoint([0, SWATCH_SIZE])
            .endPoint([SWATCH_SIZE, 0])
            .width(SWATCH_SIZE)
            .height(SWATCH_SIZE)
            .stroke(this.look().disabled)
            .strokeWidth(1.5)
            .strokeLineCap(LineCapStyle.Round)
        }
      }
      .width(SWATCH_SIZE + 8)
      .height(SWATCH_SIZE + 8)
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedButton(this.selected))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPenSwatchLook {
    return InkPenSwatchLook.of(InkTheme.colors(this.mode()));
  }
}

/** The colors of a Width picker (design/elements/width-picker.json), on or off. Pure, for the tests. */
export class InkWidthPickerLook {
  track: string = '';
  pill: string = '';
  dot: string = '';
  dotOnPill: string = '';
  value: string = '';

  static of(c: ThemeColors, available: boolean): InkWidthPickerLook {
    const look = new InkWidthPickerLook();
    look.track = WidthPickerTokens.track(c);
    look.pill = available ? WidthPickerTokens.pill(c) : WidthPickerTokens.disabled(c);
    look.dot = available ? WidthPickerTokens.dot(c) : WidthPickerTokens.disabled(c);
    look.dotOnPill = available ? WidthPickerTokens.dotOnPill(c) : WidthPickerTokens.dotOnPillDisabled(c);
    look.value = available ? WidthPickerTokens.value(c) : WidthPickerTokens.disabled(c);
    return look;
  }

  /** A width's dot, from its share of the thickest (0 to 1): 4 vp to 16 vp. */
  static dotSize(share: number): number {
    return Math.round(4 + 12 * Math.min(1, Math.max(0, share)));
  }
}

/**
 * Width picker (group 5, element 2): the pen's three saved widths, thin to thick, as dots at their
 * relative size, and the current width in millimeters after them. HarmonyOS ladder step: the page
 * asks for SegmentButton with image items, but its images can't take the theme's dot colors, so
 * this is step 3: our own capsule with the accent pill behind the chosen width. `widths` are in mm;
 * the screen reader says "Width, 0.5 millimeters, selected". The arrow keys move between widths.
 */
@Component
export struct InkWidthPicker {
  @Prop widths: number[] = [0.3, 0.5, 1.0];
  @Prop selected: number = 0;
  @Prop available: boolean = true;
  /** Shows the chosen width in millimeters after the picker. */
  @Prop showValue: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onSelect: (index: number) => void = () => {};

  build() {
    Row({ space: Spacing.s2 }) {
      Row({ space: 2 }) {
        ForEach(this.widths, (mm: number, i: number) => {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Circle({ width: this.dot(i), height: this.dot(i) })
              .fill(i === this.selected ? this.look().dotOnPill : this.look().dot)
          }
          .layoutWeight(1)
          .height(InkTheme.hitTarget(this.mode()) - Spacing.s2)
          // 48 vp to tap around the 40 vp segment (contrast audit).
          .responseRegion({ x: 0, y: -Spacing.s1, width: '100%', height: InkTheme.hitTarget(this.mode()) })
          .backgroundColor(i === this.selected ? this.look().pill : '#00000000')
          .enabled(this.available)
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .accessibilityText(this.spoken(mm))
          .attributeModifier(new InkSelectedButton(i === this.selected))
          .id(`${this.controlId}-${i}`)
          .onClick(() => {
            if (i !== this.selected) {
              this.onSelect(i);
            }
          })
        }, (mm: number, i: number) => `${i}:${mm}`)
      }
      .width(56 * Math.max(1, this.widths.length))
      .padding(2)
      .borderRadius(Radius.full)
      .backgroundColor(this.look().track)
      if (this.showValue && this.selected >= 0 && this.selected < this.widths.length) {
        Text(InkWidthScale.shown(this.widths[this.selected]))
          .fontSize(TypeSize.footnote)
          .fontColor(this.look().value)
          .accessibilityLevel('no')
      }
    }
    .id(this.controlId)
  }

  private dot(i: number): number {
    let thickest = 0;
    for (const w of this.widths) {
      thickest = Math.max(thickest, w);
    }
    return InkWidthPickerLook.dotSize(thickest > 0 ? this.widths[i] / thickest : 0);
  }

  private spoken(mm: number): string {
    const ctx = this.getUIContext().getHostContext();
    return `${inkString(ctx, $r('app.string.ink_width'))}, ${inkString(ctx,
      $r('app.string.ink_mm_spoken', InkWidthScale.number(mm)))}`;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkWidthPickerLook {
    return InkWidthPickerLook.of(InkTheme.colors(this.mode()), this.available);
  }
}

/**
 * The Width slider's scale: a ruler from 0.2 mm to 20 mm that gives each decade the same room, so
 * 0.5, 1, 2, 5, 10 and 20 mm (the major ticks) all have space. Pure, for the tests.
 */
export class InkWidthScale {
  static readonly MIN_MM: number = 0.2;
  static readonly MAX_MM: number = 20;

  /** The slider position (0 to 100) of a width, on a ruler from `min` to `max` mm. */
  static position(mm: number, min: number = InkWidthScale.MIN_MM, max: number = InkWidthScale.MAX_MM): number {
    const clamped = Math.min(max, Math.max(min, mm));
    return 100 * Math.log(clamped / min) / Math.log(max / min);
  }

  /** The width at a slider position, rounded to 0.1 mm (to 0.5 mm from 5 mm up), within `min` to `max`. */
  static mm(position: number, min: number = InkWidthScale.MIN_MM, max: number = InkWidthScale.MAX_MM): number {
    const p = Math.min(100, Math.max(0, position));
    const raw = min * Math.pow(max / min, p / 100);
    const rounded = raw >= 5 ? Math.round(raw * 2) / 2 : Math.round(raw * 10) / 10;
    return Math.min(max, Math.max(min, rounded));
  }

  /** "0.7" in the app's language. */
  static number(mm: number): string {
    return inkNumber(mm, { maximumFractionDigits: 1, minimumFractionDigits: mm < 10 ? 1 : 0 });
  }

  /** "0.7 mm". */
  static shown(mm: number): string {
    return `${InkWidthScale.number(mm)} mm`;
  }
}

/** The colors of a Width slider (design/elements/width-slider.json). Pure, for the tests. */
export class InkWidthSliderLook {
  label: string = '';
  value: string = '';
  track: string = '';
  tick: string = '';
  thumb: string = '';
  halo: string = '';
  preview: string = '';
  previewEdge: string = '';

  static of(c: ThemeColors, available: boolean): InkWidthSliderLook {
    const look = new InkWidthSliderLook();
    look.label = available ? WidthSliderTokens.label(c) : WidthSliderTokens.disabled(c);
    look.value = available ? WidthSliderTokens.value(c) : WidthSliderTokens.disabled(c);
    look.track = WidthSliderTokens.track(c);
    look.tick = available ? WidthSliderTokens.tick(c) : WidthSliderTokens.disabled(c);
    look.thumb = available ? WidthSliderTokens.thumb(c) : WidthSliderTokens.disabled(c);
    look.halo = WidthSliderTokens.halo(c);
    look.preview = WidthSliderTokens.preview(c);
    look.previewEdge = WidthSliderTokens.previewEdge(c);
    return look;
  }
}

/**
 * Width slider (group 5, element 3): any width from 0.2 to 20 mm, with "Width", the live value and
 * a preview stroke in the pen's own `ink`. HarmonyOS ladder step: native, the ArkUI Slider with its
 * steps shown as the ruler's ticks, no fill (the ruler shows none) and the accent thumb with its
 * raised halo. `onValue` while dragging (in e-ink when the finger lifts), `onValueEnd` once. A pen
 * with a fixed width (the laser pointer) passes `available` false. The screen reader says "Width,
 * 0.7 millimeters, slider".
 */
@Component
export struct InkWidthSlider {
  @Prop mm: number = 0.7;
  @Prop ink: string = '#1F5FBF';
  @Prop available: boolean = true;
  @Prop showPreview: boolean = true;
  /** The pen's range: 0.1 to 20 mm for pens, 1 to 30 for the highlighter, 3 to 30 for tape (width-steps.md). */
  @Prop minMm: number = InkWidthScale.MIN_MM;
  @Prop maxMm: number = InkWidthScale.MAX_MM;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onValue: (mm: number) => void = () => {};
  onValueEnd: (mm: number) => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.showPreview) {
        Stack() {
          Path()
            .commands('M 12 30 C 60 6 110 54 170 22')
            .stroke(this.ink)
            .strokeWidth(Math.max(1, vp2px(this.mm * 72 / 25.4)))
            .strokeLineCap(LineCapStyle.Round)
            .fill('#00000000')
            .width(184)
            .height(40)
        }
        .width('100%')
        .height(48)
        .borderRadius(Radius.m)
        .backgroundColor(this.look().preview)
        .border({ width: 1, color: this.look().previewEdge })
        .accessibilityLevel('no')
      }
      Row() {
        Text($r('app.string.ink_width'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().label)
          .layoutWeight(1)
        Text(InkWidthScale.shown(this.mm))
          .fontSize(TypeSize.subhead)
          .fontColor(this.look().value)
      }
      .width('100%')
      .accessibilityLevel('no')
      Slider({ value: InkWidthScale.position(this.mm, this.minMm, this.maxMm), min: 0, max: 100, step: 5,
        style: SliderStyle.OutSet })
        .trackColor(this.look().track)
        // The ruler shows no fill.
        .selectedColor(this.look().track)
        .blockColor(this.look().thumb)
        .blockBorderColor(this.look().halo)
        .blockBorderWidth(2)
        .stepColor(this.look().tick)
        .showSteps(true)
        .trackThickness(8)
        .width('100%')
        .enabled(this.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(this.spoken())
        .id(this.controlId)
        .onChange((value: number, mode: SliderChangeMode) => {
          InkSliderReport.deliver(InkWidthScale.mm(value, this.minMm, this.maxMm), mode, InkTheme.isEink(this.mode()),
            (v: number) => this.onValue(v), (v: number) => this.onValueEnd(v));
        })
    }
    .width('100%')
  }

  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    return `${inkString(ctx, $r('app.string.ink_width'))}, ${inkString(ctx,
      $r('app.string.ink_mm_spoken', InkWidthScale.number(this.mm)))}`;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkWidthSliderLook {
    return InkWidthSliderLook.of(InkTheme.colors(this.mode()), this.available);
  }
}

/** The colors of a Tool button (design/elements/tool-button.json). Pure, for the tests. */
export class InkToolButtonLook {
  icon: string = '';
  inkEdge: string = '';
  highlight: string = '';
  selectedFill: string = '';
  selectedEdge: string = '';
  selectedIcon: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkToolButtonLook {
    const look = new InkToolButtonLook();
    look.icon = ToolButtonTokens.icon(c);
    look.inkEdge = ToolButtonTokens.inkEdge(c);
    look.highlight = ToolButtonTokens.highlight(c);
    look.selectedFill = ToolButtonTokens.selectedFill(c);
    look.selectedEdge = ToolButtonTokens.selectedEdge(c);
    look.selectedIcon = ToolButtonTokens.selectedIcon(c);
    look.disabled = ToolButtonTokens.disabled(c);
    return look;
  }
}

/**
 * Tool button (group 5, element 4): one tool in the side rail, the docked bar or the iPhone-style
 * floating bar: its line icon (a path) and, for pens and highlighters, the current `ink` as a short
 * bar under it. The chosen tool has the accent container fill and its 1.5 vp edge. Draw with finger
 * passes `on` (true or false) instead of `selected`, so it says on or off. HarmonyOS ladder step:
 * native, a Button (Normal) in our colors. The screen reader says "Pen, blue, selected" (`label`
 * and `inkName`).
 */
@Component
export struct InkToolButton {
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  /** The pen's ink, "#RRGGBB"; empty for a tool without ink (eraser, lasso, ruler). */
  @Prop ink: string = '';
  @Prop inkName: ResourceStr = '';
  @Prop selected: boolean = false;
  /** Draw with finger: true or false; undefined for a tool. */
  @Prop on: boolean | undefined = undefined;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Column({ space: 3 }) {
        InkIcon({ path: this.icon, color: this.iconColor() })
        if (this.ink.length > 0) {
          Column()
            .width(16)
            .height(4)
            .borderRadius(Radius.full)
            .backgroundColor(this.available ? this.ink : this.look().disabled)
            .border({ width: 1, color: this.available ? this.look().inkEdge : this.look().disabled })
        }
      }
      .justifyContent(FlexAlign.Center)
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .borderRadius(Radius.m)
    .backgroundColor(this.marked() ? this.look().selectedFill : '#00000000')
    .border(this.marked() ? { width: 1.5, color: this.look().selectedEdge } : { width: 0 })
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(this.spoken())
    .attributeModifier(new InkSelectedButton(this.on !== undefined ? this.on : this.selected))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private marked(): boolean {
    return this.on !== undefined ? this.on === true : this.selected;
  }

  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    const name = inkString(ctx, this.label);
    const ink = inkString(ctx, this.inkName);
    return ink.length > 0 ? `${name}, ${ink}` : name;
  }

  private iconColor(): string {
    if (!this.available) {
      return this.look().disabled;
    }
    return this.marked() ? this.look().selectedIcon : this.look().icon;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkToolButtonLook {
    return InkToolButtonLook.of(InkTheme.colors(this.mode()));
  }
}
