// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { ChoiceCardTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';
import { InkRadioCard } from '../InkA11y';

/** The colors of a Choice card (design/elements/choice-card.json). Pure, for the tests. */
export class InkChoiceCardLook {
  fill: string = '';
  edge: string = '';
  /** 1 vp; 2 vp in accent when chosen, the selection mark with the radio dot. */
  edgeWidth: number = 1;
  mark: string = '';
  markCheck: string = '';
  title: string = '';
  text: string = '';
  badgeFill: string = '';
  badgeLabel: string = '';
  pillFill: string = '';
  pillLabel: string = '';

  /** `available` false: a choice that can't be taken yet; its words stay readable, a pill says why. */
  static of(c: ThemeColors, selected: boolean, available: boolean): InkChoiceCardLook {
    const look = new InkChoiceCardLook();
    const chosen = selected && available;
    const T = ChoiceCardTokens;
    look.fill = chosen ? T.selectedFill(c) : T.fill(c);
    look.edge = !available ? T.disabled(c) : chosen ? T.selectedEdge(c) : T.edge(c);
    look.edgeWidth = chosen ? 2 : 1;
    look.mark = !available ? T.disabled(c) : chosen ? T.selectedMark(c) : T.mark(c);
    look.markCheck = T.markCheck(c);
    look.title = chosen ? T.selectedTitle(c) : T.title(c);
    look.text = T.text(c);
    look.badgeFill = T.badgeFill(c);
    look.badgeLabel = T.badgeLabel(c);
    look.pillFill = T.pillFill(c);
    look.pillLabel = T.pillLabel(c);
    return look;
  }
}

/**
 * Choice card (group 1, element 12): one of a few choices with a line on what it means (where
 * notes live, how to sync, the theme, the hand, an export format). HarmonyOS ladder step: none,
 * our own card with an ArkUI Radio at the trailing end in the group `group`: the chosen card has the
 * accent edge and the filled radio; its accent container fill is decoration. `badge` marks the
 * recommended card; `notYet` says why a card can't be chosen (its words stay readable). `preview`
 * shows a small page, a hand or a format above the words.
 */
@Component
export struct InkChoiceCard {
  @Prop title: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop badge: ResourceStr = '';
  @Prop notYet: ResourceStr = '';
  @Prop selected: boolean = false;
  /** false: a choice that can't be taken now; with `notYet` the card says why. */
  @Prop available: boolean = true;
  /** The id of the card, for tests. */
  @Prop controlId: string = '';
  @Prop group: string = 'ink-choice';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam preview: () => void = this.noPreview;
  onChoose: () => void = () => {};

  @Builder
  noPreview() {
  }

  build() {
    Column({ space: Spacing.s2 }) {
      this.preview()
      Row({ space: Spacing.s3 }) {
        Column({ space: Spacing.s1 }) {
          if (InkChoiceCard.isSet(this.badge)) {
            Text(this.badge)
              .fontSize(TypeSize.caption)
              .fontWeight(FontWeights.caption)
              .fontColor(this.look().badgeLabel)
              .backgroundColor(this.look().badgeFill)
              .borderRadius(Radius.full)
              .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
          }
          Text(this.title)
            .fontSize(TypeSize.headline)
            .lineHeight(LineHeight.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().title)
          if (InkChoiceCard.isSet(this.line)) {
            Text(this.line)
              .fontSize(TypeSize.subhead)
              .lineHeight(LineHeight.subhead)
              .fontColor(this.look().text)
          }
          if (InkChoiceCard.isSet(this.notYet)) {
            Text(this.notYet)
              .fontSize(TypeSize.footnote)
              .fontColor(this.look().pillLabel)
              .backgroundColor(this.look().pillFill)
              .borderRadius(Radius.full)
              .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        // The mark at the trailing end, on the title's first line.
        Radio({ value: inkString(this.getUIContext().getHostContext(), this.title), group: this.group })
          .checked(this.selected && this.canChoose())
          .radioStyle({
            checkedBackgroundColor: this.look().mark,
            uncheckedBorderColor: this.look().mark,
            indicatorColor: this.look().markCheck
          })
          .enabled(this.canChoose())
          .margin({ top: InkChoiceCard.isSet(this.badge) ? LineHeight.caption + Spacing.s1 + 4 : 0 })
          .accessibilityLevel('no')
          .onChange((on: boolean) => {
            if (on && !this.selected) {
              this.onChoose();
            }
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .padding(Spacing.s4)
    .backgroundColor(this.look().fill)
    .border({ width: this.look().edgeWidth, color: this.look().edge })
    .borderRadius(Radius.l)
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .focusable(this.canChoose())
    .focusBox(InkTheme.focusBox(this.colors()))
    .accessibilityGroup(true)
    .id(this.controlId)
    .accessibilityText(this.spoken())
    .attributeModifier(new InkRadioCard(this.selected))
    .animation({ duration: InkTheme.duration(200, this.mode()), curve: Curve.EaseOut })
    .onClick(() => {
      if (this.canChoose() && !this.selected) {
        this.onChoose();
      }
    })
  }

  private canChoose(): boolean {
    return this.available && !InkChoiceCard.isSet(this.notYet);
  }

  /** "On this device, Recommended, Your notes stay here." The radio's role and state follow. */
  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    return [this.title, this.badge, this.line, this.notYet]
      .filter((s: ResourceStr) => InkChoiceCard.isSet(s))
      .map((s: ResourceStr) => inkString(ctx, s))
      .join(', ');
  }

  private static isSet(s: ResourceStr): boolean {
    return typeof s !== 'string' || s.length > 0;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private colors(): ThemeColors {
    return InkTheme.colors(this.mode());
  }

  private look(): InkChoiceCardLook {
    return InkChoiceCardLook.of(this.colors(), this.selected, this.canChoose());
  }
}
