// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { StepperTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString, inkLocale } from '../InkText';

/** The colors of a Stepper (design/elements/stepper.json). Pure, for the tests. */
export class InkStepperLook {
  fill: string = '';
  edge: string = '';
  divider: string = '';
  /** The − or + of a button that can still step. */
  symbol: string = '';
  /** The − or + at the limit, or of a disabled stepper. */
  symbolDisabled: string = '';
  value: string = '';
  label: string = '';
  hint: string = '';

  static of(c: ThemeColors, enabled: boolean): InkStepperLook {
    const look = new InkStepperLook();
    look.fill = StepperTokens.fill(c);
    look.divider = StepperTokens.divider(c);
    look.symbolDisabled = StepperTokens.symbolDisabled(c);
    if (enabled) {
      look.edge = StepperTokens.edge(c);
      look.symbol = StepperTokens.symbol(c);
      look.value = StepperTokens.value(c);
      look.label = StepperTokens.label(c);
      look.hint = StepperTokens.hint(c);
    } else {
      look.edge = StepperTokens.edgeDisabled(c);
      look.symbol = StepperTokens.symbolDisabled(c);
      look.value = StepperTokens.symbolDisabled(c);
      look.label = StepperTokens.labelDisabled(c);
      look.hint = StepperTokens.labelDisabled(c);
    }
    return look;
  }

  /** The value after one step, kept in [min, max]. */
  static stepped(value: number, by: number, min: number, max: number): number {
    return Math.min(max, Math.max(min, value + by));
  }
}

/** How fast holding a button repeats: every 400 ms, every 100 ms after a second. */
export class InkStepperRepeat {
  static readonly SLOW_MS: number = 400;
  static readonly FAST_MS: number = 100;
  static readonly FAST_AFTER_MS: number = 1000;

  static intervalAfter(heldMs: number): number {
    return heldMs >= InkStepperRepeat.FAST_AFTER_MS ? InkStepperRepeat.FAST_MS : InkStepperRepeat.SLOW_MS;
  }
}

/**
 * Stepper (group 1, element 7): a whole number changed a step at a time. HarmonyOS ladder step:
 * own-control in the shape of the Counter (which takes no colors but its background): two circle
 * Buttons, − at the leading side, + at the trailing side, the value between them. The buttons keep
 * the press effect and the button role; the screen reader says the label and value, then "Fewer"
 * and "More" (unavailable at the limit). Holding a button repeats the step, faster after a second;
 * in e-ink mode one step per tap only.
 */
@Component
export struct InkStepper {
  @Prop value: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  @Prop label: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onValue: (value: number) => void = () => {};
  private repeatTimer: number = -1;
  private heldSince: number = 0;

  aboutToDisappear(): void {
    this.stopRepeat();
  }

  build() {
    Row() {
      this.stepButton(-1)
      Divider().vertical(true).height(Spacing.s6).color(this.look().divider).strokeWidth(1)
      Text(this.shownValue())
        .fontSize(TypeSize.body)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().value)
        .constraintSize({ minWidth: Spacing.s8 })
        .textAlign(TextAlign.Center)
        .padding({ left: Spacing.s2, right: Spacing.s2 })
        .accessibilityText(`${inkString(this.getUIContext().getHostContext(), this.label)}, ${this.shownValue()}`)
      Divider().vertical(true).height(Spacing.s6).color(this.look().divider).strokeWidth(1)
      this.stepButton(1)
    }
    .backgroundColor(this.look().fill)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.full)
    .focusBox(InkTheme.focusBox(this.colors()))
    .enabled(this.available)
  }

  @Builder
  stepButton(direction: number) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image(direction < 0 ? $r('sys.media.ohos_ic_public_minus') : $r('sys.media.ohos_ic_public_add'))
        .width(Spacing.s6)
        .height(Spacing.s6)
        .fillColor(this.canStep(direction) ? this.look().symbol : this.look().symbolDisabled)
        .accessibilityLevel('no')
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .enabled(this.available && this.canStep(direction))
    .accessibilityText(direction < 0 ? $r('app.string.ink_stepper_fewer') : $r('app.string.ink_stepper_more'))
    .onClick(() => this.stepBy(direction))
    .gesture(LongPressGesture({ repeat: false, duration: 500 })
      .onAction(() => this.startRepeat(direction))
      .onActionEnd(() => this.stopRepeat())
      .onActionCancel(() => this.stopRepeat()))
  }

  private canStep(direction: number): boolean {
    return direction < 0 ? this.value > this.min : this.value < this.max;
  }

  private stepBy(direction: number): void {
    const next = InkStepperLook.stepped(this.value, direction * this.step, this.min, this.max);
    if (next !== this.value) {
      this.value = next;
      this.onValue(next);
    }
  }

  private startRepeat(direction: number): void {
    if (InkTheme.isEink(this.mode())) {
      return;
    }
    this.stopRepeat();
    this.heldSince = Date.now();
    const tick = () => {
      if (!this.canStep(direction)) {
        this.stopRepeat();
        return;
      }
      this.stepBy(direction);
      this.repeatTimer = setTimeout(tick, InkStepperRepeat.intervalAfter(Date.now() - this.heldSince));
    };
    tick();
  }

  private stopRepeat(): void {
    if (this.repeatTimer >= 0) {
      clearTimeout(this.repeatTimer);
      this.repeatTimer = -1;
    }
  }

  private shownValue(): string {
    return new Intl.NumberFormat(inkLocale()).format(this.value);
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private colors(): ThemeColors {
    return InkTheme.colors(this.mode());
  }

  private look(): InkStepperLook {
    return InkStepperLook.of(this.colors(), this.available);
  }
}

/**
 * The Stepper in a settings row: label and hint at the leading end, the stepper at the trailing
 * end; when they no longer fit side by side (large text), the stepper moves under the label.
 */
@Component
export struct InkStepperRow {
  @Prop label: ResourceStr = '';
  @Prop hint: ResourceStr = '';
  @Prop value: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onValue: (value: number) => void = () => {};

  build() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
      Column({ space: Spacing.s1 / 2 }) {
        Text(this.label)
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontColor(this.look().label)
          .accessibilityLevel('no')
        if (typeof this.hint !== 'string' || this.hint.length > 0) {
          Text(this.hint)
            .fontSize(TypeSize.subhead)
            .lineHeight(LineHeight.subhead)
            .fontColor(this.look().hint)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .flexShrink(1)
      .margin({ right: Spacing.s3 })

      InkStepper({
        value: this.value,
        min: this.min,
        max: this.max,
        step: this.step,
        label: this.label,
        available: this.available,
        theme: this.theme,
        onValue: (v: number) => this.onValue(v)
      })
        .margin({ top: Spacing.s1, bottom: Spacing.s1 })
    }
    .width('100%')
    .padding({ top: Spacing.s2, bottom: Spacing.s2 })
  }

  private look(): InkStepperLook {
    return InkStepperLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.available);
  }
}
