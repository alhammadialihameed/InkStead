// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { DateQuickPicksTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';
import { InkSelectedButton } from '../InkA11y';

/** The colors of Date quick picks (design/elements/date-quick-picks.json). Pure, for the tests. */
export class InkDatePicksLook {
  fill: string = '';
  edge: string = '';
  /** 1 vp; 1.5 vp in accent when chosen, the selection mark with the check. */
  edgeWidth: number = 1;
  label: string = '';
  rowLabel: string = '';
  rowIcon: string = '';
  rowValue: string = '';
  divider: string = '';

  static of(c: ThemeColors, chosen: boolean, enabled: boolean): InkDatePicksLook {
    const look = new InkDatePicksLook();
    const T = DateQuickPicksTokens;
    look.fill = chosen && enabled ? T.chosenFill(c) : T.chipFill(c);
    look.edge = !enabled ? T.disabled(c) : chosen ? T.chosenEdge(c) : T.chipEdge(c);
    look.edgeWidth = chosen ? 1.5 : 1;
    look.label = !enabled ? T.disabled(c) : chosen ? T.chosenLabel(c) : T.chipLabel(c);
    look.rowLabel = enabled ? T.rowLabel(c) : T.disabled(c);
    look.rowIcon = enabled ? T.rowIcon(c) : T.disabled(c);
    look.rowValue = T.rowValue(c);
    look.divider = T.divider(c);
    return look;
  }
}

/**
 * Date quick picks (group 1, element 13), the picks: Today, Tomorrow, Next week, Pick a date…, No
 * date as capsules; the chosen one has the check and the accent edge, and the screen reader says
 * "radio, checked". HarmonyOS ladder step: own-style, ArkUI Buttons in the element colors. The
 * picks wrap and never truncate.
 */
@Component
export struct InkDateQuickPicks {
  @Prop picks: ResourceStr[] = [];
  /** The chosen pick, -1 for none (a day chosen in the calendar). */
  @Prop chosen: number = -1;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onPick: (index: number) => void = () => {};

  build() {
    Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
      ForEach(this.picks, (pick: ResourceStr, i: number) => {
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Row({ space: Spacing.s1 }) {
            if (i === this.chosen) {
              Image($r('sys.media.ohos_ic_public_ok'))
                .width(TypeSize.body)
                .height(TypeSize.body)
                .fillColor(this.look(true).label)
                .accessibilityLevel('no')
            }
            Text(pick)
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.callout)
              .fontColor(this.look(i === this.chosen).label)
          }
          .padding({ left: Spacing.s3, right: Spacing.s3 })
        }
        .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
        .backgroundColor(this.look(i === this.chosen).fill)
        .border({ width: this.look(i === this.chosen).edgeWidth, color: this.look(i === this.chosen).edge })
        .enabled(this.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(inkString(this.getUIContext().getHostContext(), pick))
        .attributeModifier(new InkPickRole(i === this.chosen))
        .onClick(() => this.onPick(i))
      }, (pick: ResourceStr, i: number) => `${i}`)
    }
    .width('100%')
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(chosen: boolean): InkDatePicksLook {
    return InkDatePicksLook.of(InkTheme.colors(this.mode()), chosen, this.available);
  }
}

/**
 * A row under the picks: Remind me, Repeat, Priority. The icon, the label, what is set and a
 * chevron; a tap opens its list. When the row can't be used (`reason`, e.g. notifications are off),
 * the reason stands where the value would.
 */
@Component
export struct InkDateRow {
  @Prop icon: ResourceStr = '';
  @Prop label: ResourceStr = '';
  @Prop value: ResourceStr = '';
  @Prop reason: ResourceStr = '';
  @Prop divider: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Column() {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        Row({ space: Spacing.s3 }) {
          Image(this.icon)
            .width(TypeSize.title)
            .height(TypeSize.title)
            .fillColor(this.look().rowIcon)
            .accessibilityLevel('no')
          Text(this.label)
            .fontSize(TypeSize.body)
            .lineHeight(LineHeight.body)
            .fontColor(this.look().rowLabel)
        }
        .flexGrow(1)
        Row({ space: Spacing.s1 }) {
          Text(this.usable() ? this.value : this.reason)
            .fontSize(TypeSize.subhead)
            .fontColor(this.look().rowValue)
          Image($r('sys.media.ohos_ic_public_arrow_right'))
            .width(TypeSize.body)
            .height(TypeSize.body)
            .fillColor(this.look().rowIcon)
            .matchTextDirection(true)
            .accessibilityLevel('no')
        }
      }
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .padding({ top: Spacing.s2, bottom: Spacing.s2 })
      if (this.divider) {
        Divider().color(this.look().divider).strokeWidth(1)
      }
    }
    .width('100%')
    .enabled(this.usable())
    .accessibilityGroup(true)
    .onClick(() => this.onTap())
  }

  private usable(): boolean {
    return typeof this.reason === 'string' && this.reason.length === 0;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkDatePicksLook {
    return InkDatePicksLook.of(InkTheme.colors(this.mode()), false, this.usable());
  }
}

/** A pick is read as a radio: checked from API 13. */
class InkPickRole implements AttributeModifier<ButtonAttribute> {
  chosen: boolean = false;

  constructor(chosen: boolean) {
    this.chosen = chosen;
  }

  applyNormalAttribute(instance: ButtonAttribute): void {
    new InkSelectedButton(this.chosen).applyNormalAttribute(instance);
  }
}
