// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { SwitchTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';

/**
 * The colors of a Switch in one state (design/elements/switch.json, its element tokens). Pure, so
 * the local tests check every theme and state.
 */
export class InkSwitchLook {
  /** switch-track-on, -off, -disabled-on or -disabled. */
  track: string = '';
  /** The edge of the off track (switch-edge-off, -disabled). The native switch can't draw it. */
  edge: string = '';
  knob: string = '';
  label: string = '';
  hint: string = '';

  static of(c: ThemeColors, isOn: boolean, enabled: boolean): InkSwitchLook {
    const look = new InkSwitchLook();
    if (enabled) {
      look.track = isOn ? SwitchTokens.trackOn(c) : SwitchTokens.trackOff(c);
      look.edge = SwitchTokens.edgeOff(c);
      look.knob = isOn ? SwitchTokens.knobOn(c) : SwitchTokens.knobOff(c);
      look.label = SwitchTokens.label(c);
      look.hint = SwitchTokens.hint(c);
    } else {
      look.track = isOn ? SwitchTokens.trackDisabledOn(c) : SwitchTokens.trackDisabled(c);
      look.edge = SwitchTokens.edgeDisabled(c);
      look.knob = isOn ? SwitchTokens.knobDisabledOn(c) : SwitchTokens.knobDisabledOff(c);
      look.label = SwitchTokens.labelDisabled(c);
      look.hint = SwitchTokens.labelDisabled(c);
    }
    return look;
  }
}

/**
 * Switch (group 1, element 1): turns one setting on or off at once. HarmonyOS ladder step: native,
 * the ArkUI Toggle in its switch shape with our colors; press effect, haptic and the screen
 * reader's switch role are the system's. `label` and `hint` are what the screen reader says
 * ("Show streak, On the Study screen, switch, off"); in a row use InkSwitchRow, which shows them.
 */
@Component
export struct InkSwitch {
  @Prop @Watch('follow') isOn: boolean = false;
  /** What the control shows: follows `isOn`, and goes back to it when the screen doesn't take a tap. */
  @State shown: boolean = false;
  /** false: shown and read out as unavailable. */
  @Prop available: boolean = true;
  @Prop label: ResourceStr = '';
  @Prop hint: ResourceStr = '';
  /** '' follows the app's theme; the gallery passes one of InkTheme.IDS. */
  @Prop theme: string = '';
  /** The id of the control inside, for tests (a custom component's own id is not the control's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: (isOn: boolean) => void = () => {};

  build() {
    Toggle({ type: ToggleType.Switch, isOn: this.shown })
      // The track colors of both sides, so the native slide crossfades to the right one.
      .selectedColor(this.lookWhen(true).track)
      .switchStyle({ unselectedColor: this.lookWhen(false).track, pointColor: this.lookWhen(this.shown).knob })
      // switch-edge-off (outlineStrong, 3.8:1): the native switch draws no edge, so the off track got lost on its
      // surface (sunken on surface 1.1:1). A capsule border on the switch draws it; the margin stays outside it.
      .border({
        width: this.shown ? 0 : 1.5,
        color: this.lookWhen(false).edge,
        radius: Radius.full
      })
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(this.colors()))
      .id(this.controlId)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
      .accessibilityDescription(inkString(this.getUIContext().getHostContext(), this.hint))
      .onChange((isOn: boolean) => {
        if (isOn === this.shown) {
          return;
        }
        this.shown = isOn;
        if (isOn !== this.isOn) {
          this.onToggle(isOn);
        }
        // The screen decides: once it has drawn again, show what it holds (it may say no, or ask first).
        setTimeout(() => this.follow(), InkTheme.RESYNC_MS);
      })
  }

  aboutToAppear(): void {
    this.shown = this.isOn;
  }

  private follow(): void {
    if (this.shown !== this.isOn) {
      this.shown = this.isOn;
    }
  }

  private colors(): ThemeColors {
    return InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
  }

  private lookWhen(isOn: boolean): InkSwitchLook {
    return InkSwitchLook.of(this.colors(), isOn, this.available);
  }
}

/**
 * The Switch in a settings row (its first variant): title and optional hint, the switch at the
 * trailing end, the whole row the tap target. The row grows with the text; the switch keeps its
 * size and stays on the first line. The screen reader stops once, on the switch.
 */
@Component
export struct InkSwitchRow {
  @Prop title: ResourceStr = '';
  @Prop hint: ResourceStr = '';
  @Prop isOn: boolean = false;
  /** false: shown and read out as unavailable. */
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: (isOn: boolean) => void = () => {};

  build() {
    Row({ space: Spacing.s3 }) {
      Column({ space: Spacing.s1 / 2 }) {
        Text(this.title)
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontWeight(FontWeights.body)
          .fontColor(this.look().label)
          .accessibilityLevel('no')
        if (this.hasHint()) {
          Text(this.hint)
            .fontSize(TypeSize.subhead)
            .lineHeight(LineHeight.subhead)
            .fontColor(this.look().hint)
            .accessibilityLevel('no')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      // The switch keeps its size, centered on the first line of the title.
      Row() {
        InkSwitch({
          controlId: this.controlId,
          isOn: this.isOn,
          available: this.available,
          label: this.title,
          hint: this.hint,
          theme: this.theme,
          onToggle: (isOn: boolean) => this.onToggle(isOn)
        })
      }
      .height(LineHeight.body)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .padding({ top: Spacing.s3, bottom: Spacing.s3 })
    .alignItems(VerticalAlign.Top)
    .accessibilityLevel('no')
    .onClick(() => {
      if (this.available) {
        this.onToggle(!this.isOn);
      }
    })
  }

  private hasHint(): boolean {
    return typeof this.hint !== 'string' || this.hint.length > 0;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSwitchLook {
    return InkSwitchLook.of(InkTheme.colors(this.mode()), this.isOn, this.available);
  }
}
