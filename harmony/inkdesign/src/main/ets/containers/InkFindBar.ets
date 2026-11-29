// SPDX-License-Identifier: GPL-3.0-or-later

import { FindBarTokens } from '../ElementTokens';
import { Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { INK_PLAIN_MENU, inkString } from '../InkText';
import { InkButton, InkButtonVariant } from '../controls/InkButton';

/** The colors of the Find bar (design/elements/find-bar.json). Pure, for the tests. */
export class InkFindBarLook {
  fill: string = '';
  edge: string = '';
  field: string = '';
  icon: string = '';
  query: string = '';
  placeholder: string = '';
  count: string = '';
  step: string = '';
  done: string = '';
  message: string = '';

  static of(c: ThemeColors): InkFindBarLook {
    const look = new InkFindBarLook();
    look.fill = FindBarTokens.fill(c);
    look.edge = FindBarTokens.edge(c);
    look.field = FindBarTokens.field(c);
    look.icon = FindBarTokens.icon(c);
    look.query = FindBarTokens.query(c);
    look.placeholder = FindBarTokens.placeholder(c);
    look.count = FindBarTokens.count(c);
    look.step = FindBarTokens.step(c);
    look.done = FindBarTokens.done(c);
    look.message = FindBarTokens.message(c);
    return look;
  }
}

/**
 * Find bar (group 2, element 13): finds words in the open notebook, note or PDF. HarmonyOS ladder
 * step: own-control, a Row with ArkUI Search (no search button), the count, Previous and Next and
 * Done. `countText` is the count as the screen says it ("2 of 6", "No matches"); Previous and Next
 * are off without matches. `extra` holds what a screen adds before Done (Ink / Ink and audio).
 * Enter goes to the next match; Done closes the bar.
 */
@Component
export struct InkFindBar {
  @Prop query: string = '';
  @Prop placeholder: ResourceStr = '';
  @Prop countText: ResourceStr = '';
  @Prop hasMatches: boolean = false;
  @Prop focusFirst: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  editMenu: EditMenuOptions = INK_PLAIN_MENU;
  @BuilderParam extra: () => void = this.noExtra;
  onQuery: (query: string) => void = () => {};
  onPrevious: () => void = () => {};
  onNext: () => void = () => {};
  onDone: () => void = () => {};

  @Builder
  noExtra() {
  }

  build() {
    Row({ space: Spacing.s2 }) {
      Search({ value: this.query, placeholder: this.placeholder })
        .backgroundColor(this.look().field)
        .borderRadius(Radius.m)
        .fontColor(this.look().query)
        .placeholderColor(this.look().placeholder)
        .textFont({ size: TypeSize.body })
        .placeholderFont({ size: TypeSize.body })
        .searchIcon({ color: this.look().icon })
        .cancelButton({ style: CancelButtonStyle.INPUT, icon: { color: this.look().icon } })
        .caretStyle({ color: this.colors().accent })
        .enterKeyType(EnterKeyType.Search)
        .defaultFocus(this.focusFirst)
        .editMenuOptions(this.editMenu)
        .layoutWeight(1)
        .constraintSize({ minHeight: Spacing.s8 + Spacing.s2 })
        .id(this.controlId)
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.placeholder))
        .onChange((q: string) => this.onQuery(q))
        .onSubmit(() => this.onNext())
      Text(this.countText)
        .fontSize(TypeSize.footnote)
        .fontColor(this.look().count)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      InkButton({
        label: $r('app.string.ink_find_previous'),
        variant: InkButtonVariant.ICON,
        icon: $r('sys.media.ohos_ic_public_arrow_up'),
        available: this.hasMatches,
        theme: this.theme,
        onTap: () => this.onPrevious()
      })
      InkButton({
        label: $r('app.string.ink_find_next'),
        variant: InkButtonVariant.ICON,
        icon: $r('sys.media.ohos_ic_public_arrow_down'),
        available: this.hasMatches,
        theme: this.theme,
        onTap: () => this.onNext()
      })
      this.extra()
      InkButton({
        label: $r('app.string.ink_find_done'),
        variant: InkButtonVariant.QUIET,
        theme: this.theme,
        onTap: () => this.onDone()
      })
    }
    .width('100%')
    .padding({ left: Spacing.s2, right: Spacing.s1, top: Spacing.s1, bottom: Spacing.s1 })
    .backgroundColor(this.look().fill)
    .border({ width: { bottom: 1 }, color: { bottom: this.look().edge } })
  }

  private colors(): ThemeColors {
    return InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
  }

  private look(): InkFindBarLook {
    return InkFindBarLook.of(this.colors());
  }
}
