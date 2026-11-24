// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { SliderTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString, inkLocale } from '../InkText';

/** The colors of a Slider (design/elements/slider.json). Pure, for the tests. */
export class InkSliderLook {
  track: string = '';
  fill: string = '';
  thumb: string = '';
  thumbEdge: string = '';
  label: string = '';
  value: string = '';
  hint: string = '';

  static of(c: ThemeColors, enabled: boolean): InkSliderLook {
    const look = new InkSliderLook();
    look.thumb = SliderTokens.thumb(c);
    if (enabled) {
      look.track = SliderTokens.track(c);
      look.fill = SliderTokens.fill(c);
      look.thumbEdge = SliderTokens.thumbEdge(c);
      look.label = SliderTokens.label(c);
      look.value = SliderTokens.value(c);
      look.hint = SliderTokens.hint(c);
    } else {
      look.track = SliderTokens.trackDisabled(c);
      look.fill = SliderTokens.fillDisabled(c);
      look.thumbEdge = SliderTokens.thumbEdgeDisabled(c);
      look.label = SliderTokens.labelDisabled(c);
      look.value = SliderTokens.labelDisabled(c);
      look.hint = SliderTokens.labelDisabled(c);
    }
    return look;
  }
}

/** Which callbacks a slider change reaches. Pure, for the tests. */
export class InkSliderReport {
  /** onValue: while dragging; in e-ink mode only when the finger lifts. */
  live: boolean = false;
  /** onValueEnd: once, when the finger lifts or the track is tapped. */
  end: boolean = false;

  static of(mode: SliderChangeMode, eink: boolean): InkSliderReport {
    const r = new InkSliderReport();
    r.end = mode === SliderChangeMode.End || mode === SliderChangeMode.Click;
    r.live = r.end || (!eink && mode === SliderChangeMode.Moving);
    return r;
  }

  /**
   * Hands one change to the callbacks, always with the change's own value: onValueEnd gets the
   * value the finger lifted at, never one kept from an earlier change.
   */
  static deliver(value: number, mode: SliderChangeMode, eink: boolean, onValue: (v: number) => void,
    onValueEnd: (v: number) => void): void {
    const report = InkSliderReport.of(mode, eink);
    if (report.live) {
      onValue(value);
    }
    if (report.end) {
      onValueEnd(value);
    }
  }
}

/**
 * Slider (group 1, element 6): a value in a range. HarmonyOS ladder step: native, the ArkUI Slider
 * in our colors: drag, press effect, the screen reader's slider role and adjust, the haptic at
 * stops. `step` above 0 with `stops` snaps to each stop. `onValue` follows the drag (in e-ink mode
 * only when the finger lifts); `onValueEnd` comes once when the finger lifts or the track is tapped,
 * for a screen that saves or applies only then. The same names on iPad, iPhone and Android. `label` is what the screen reader says ("Target retention, slider, 90").
 */
@Component
export struct InkSlider {
  @Prop value: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  @Prop stops: boolean = false;
  @Prop label: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  /** The id of the control inside, for tests (a custom component's own id is not the control's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onValue: (value: number) => void = () => {};
  onValueEnd: (value: number) => void = () => {};

  build() {
    Slider({ value: this.value, min: this.min, max: this.max, step: this.step, style: SliderStyle.OutSet })
      .selectedColor(this.look().fill)
      .trackColor(this.look().track)
      .blockColor(this.look().thumb)
      .blockBorderColor(this.look().thumbEdge)
      .blockBorderWidth(1.5)
      .showSteps(this.stops)
      .width('100%')
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .id(this.controlId)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
      .onChange((value: number, mode: SliderChangeMode) => {
        InkSliderReport.deliver(value, mode, InkTheme.isEink(this.mode()), (v: number) => this.onValue(v),
          (v: number) => this.onValueEnd(v));
      })
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSliderLook {
    return InkSliderLook.of(InkTheme.colors(this.mode()), this.available);
  }
}

/**
 * The Slider with its label and value above and a hint in words below (Continuous with a value);
 * with `stops`, the With stops variant. The value is written in the person's own digits; pass
 * `valueText` for a unit ("90 %").
 */
@Component
export struct InkSliderRow {
  @Prop label: ResourceStr = '';
  @Prop hint: ResourceStr = '';
  @Prop valueText: ResourceStr = '';
  @Prop value: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  @Prop stops: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onValue: (value: number) => void = () => {};
  onValueEnd: (value: number) => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      // Label and value share a line while they fit; then the value goes under the label.
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Baseline }) {
        Text(this.label)
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontWeight(FontWeights.body)
          .fontColor(this.look().label)
          .accessibilityLevel('no')
        Text(this.shownValue())
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontColor(this.look().value)
          .accessibilityLevel('no')
      }
      InkSlider({
          controlId: this.controlId,
        value: this.value,
        min: this.min,
        max: this.max,
        step: this.step,
        stops: this.stops,
        label: this.label,
        available: this.available,
        theme: this.theme,
        onValue: (v: number) => this.onValue(v),
        onValueEnd: (v: number) => this.onValueEnd(v)
      })
      if (typeof this.hint !== 'string' || this.hint.length > 0) {
        Text(this.hint)
          .fontSize(TypeSize.subhead)
          .lineHeight(LineHeight.subhead)
          .fontColor(this.look().hint)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: Spacing.s3, bottom: Spacing.s3 })
  }

  private shownValue(): ResourceStr {
    if (typeof this.valueText !== 'string' || this.valueText.length > 0) {
      return this.valueText;
    }
    return new Intl.NumberFormat(inkLocale()).format(this.value);
  }

  private look(): InkSliderLook {
    return InkSliderLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.available);
  }
}
