// SPDX-License-Identifier: GPL-3.0-or-later

import { CardTokens } from '../ElementTokens';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';

/** The colors of a Card (design/elements/card.json). Pure, for the tests. */
export class InkCardLook {
  fill: string = '';
  edge: string = '';
  title: string = '';
  text: string = '';
  icon: string = '';
  status: string = '';
  action: string = '';

  /** `action`: the whole card is a button (a quick action), so its edge reaches 3:1. */
  static of(c: ThemeColors, action: boolean, enabled: boolean): InkCardLook {
    const look = new InkCardLook();
    look.fill = CardTokens.fill(c);
    look.edge = !enabled ? CardTokens.disabled(c) : action ? CardTokens.actionEdge(c) : CardTokens.edge(c);
    look.title = enabled ? CardTokens.title(c) : CardTokens.disabled(c);
    look.text = enabled ? CardTokens.text(c) : CardTokens.disabled(c);
    look.icon = enabled ? CardTokens.icon(c) : CardTokens.disabled(c);
    look.status = CardTokens.status(c);
    look.action = CardTokens.action(c);
    return look;
  }
}

/**
 * Card (group 2, element 15): a raised block that groups one thing to know or do (the sync status,
 * the library ready note, today's study plan, info rows). HarmonyOS ladder step: own-control, a
 * Column with the element's fill, corners and hairline edge; the screen reader reads its words as
 * one group, then its own buttons. `title` and `line` are optional; `content` holds the rest (rows,
 * buttons). With `onTap` the whole card is a Quick action card: a button with the 3:1 edge.
 */
@Component
export struct InkCard {
  @Prop title: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  /** A quick action card: the whole card is the button. */
  @Prop action: boolean = false;
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State private pressed: boolean = false;
  @BuilderParam content: () => void = this.noContent;
  onTap: () => void = () => {};

  @Builder
  noContent() {
  }

  build() {
    Column({ space: Spacing.s2 }) {
      if (InkCard.isSet(this.title)) {
        Text(this.title)
          .fontSize(TypeSize.headline)
          .lineHeight(LineHeight.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().title)
      }
      if (InkCard.isSet(this.line)) {
        Text(this.line)
          .fontSize(TypeSize.subhead)
          .lineHeight(LineHeight.subhead)
          .fontColor(this.look().text)
      }
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .backgroundColor(this.look().fill)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.l)
    .id(this.controlId)
    .focusable(this.action && this.available)
    .focusBox(InkTheme.focusBox(this.colors()))
    .accessibilityGroup(this.action)
    .accessibilityText(this.action ? this.spoken() : '')
    // A pressed quick action card scales to 0.97 (not in e-ink mode, which has no motion).
    .scale(this.pressed && this.action && !InkTheme.isEink(this.mode()) ? { x: 0.97, y: 0.97 } : { x: 1, y: 1 })
    .animation({ duration: InkTheme.duration(120, this.mode()) })
    .onTouch((e: TouchEvent) => {
      if (this.action) {
        this.pressed = e.type === TouchType.Down;
      }
    })
    .onClick(() => {
      if (this.action && this.available) {
        this.onTap();
      }
    })
  }

  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    return [this.title, this.line].filter((s: ResourceStr) => InkCard.isSet(s))
      .map((s: ResourceStr) => inkString(ctx, s)).join(', ');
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

  private look(): InkCardLook {
    return InkCardLook.of(this.colors(), this.action, this.available);
  }
}
