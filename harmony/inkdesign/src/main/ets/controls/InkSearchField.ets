// SPDX-License-Identifier: GPL-3.0-or-later

import { Radius, ThemeColors, TypeSize } from '../Tokens';
import { SearchFieldTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { INK_PLAIN_MENU, inkString } from '../InkText';

/** The colors of a Search field (design/elements/search-field.json). Pure, for the tests. */
export class InkSearchFieldLook {
  fill: string = '';
  edge: string = '';
  icon: string = '';
  placeholder: string = '';
  value: string = '';
  caret: string = '';
  clear: string = '';
  action: string = '';

  static of(c: ThemeColors, enabled: boolean): InkSearchFieldLook {
    const look = new InkSearchFieldLook();
    look.fill = SearchFieldTokens.fill(c);
    look.caret = SearchFieldTokens.caret(c);
    look.clear = SearchFieldTokens.clear(c);
    if (enabled) {
      look.edge = SearchFieldTokens.edge(c);
      look.icon = SearchFieldTokens.icon(c);
      look.placeholder = SearchFieldTokens.placeholder(c);
      look.value = SearchFieldTokens.value(c);
      look.action = SearchFieldTokens.action(c);
    } else {
      const off = SearchFieldTokens.disabled(c);
      look.edge = off;
      look.icon = off;
      look.placeholder = off;
      look.value = off;
      look.action = off;
    }
    return look;
  }
}

/**
 * Search field (group 1, element 9). HarmonyOS ladder step: native, ArkUI Search with the
 * magnifier, the clear button and, when `action` is set, its Search button, in our colors; typing
 * and the screen reader's search role are the system's. `onQuery` runs as the person types (a
 * sheet's list filters at once); `onSearch` on the Search button or Enter.
 */
@Component
export struct InkSearchField {
  @Prop value: string = '';
  @Prop placeholder: ResourceStr = '';
  /** The Search button's word; '' for none. */
  @Prop action: string = '';
  /** What the screen reader calls the field; '' uses the placeholder. */
  @Prop label: ResourceStr = '';
  /** Takes the focus when it appears (a search screen). */
  @Prop focusFirst: boolean = false;
  /** The text menu (the app's own, with its AI items); the system's by default. */
  editMenu: EditMenuOptions = INK_PLAIN_MENU;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  /** The id of the control inside, for tests (a custom component's own id is not the control's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onQuery: (query: string) => void = () => {};
  onSearch: (query: string) => void = () => {};
  private controller: SearchController = new SearchController();

  build() {
    Search({ value: this.value, placeholder: this.placeholder, controller: this.controller })
      .searchButton(this.action, { fontColor: this.look().action, fontSize: TypeSize.body })
      .backgroundColor(this.look().fill)
      .border({ width: 1, color: this.look().edge })
      .borderRadius(Radius.full)
      .fontColor(this.look().value)
      .placeholderColor(this.look().placeholder)
      .textFont({ size: TypeSize.body })
      .placeholderFont({ size: TypeSize.body })
      .searchIcon({ color: this.look().icon })
      .cancelButton({ style: CancelButtonStyle.INPUT, icon: { color: this.look().clear } })
      .caretStyle({ color: this.look().caret })
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .enabled(this.available)
      .id(this.controlId)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .defaultFocus(this.focusFirst)
      .editMenuOptions(this.editMenu)
      .accessibilityText(inkString(this.getUIContext().getHostContext(),
        typeof this.label !== 'string' || this.label.length > 0 ? this.label : this.placeholder))
      .onChange((q: string) => this.onQuery(q))
      .onSubmit((q: string) => this.onSearch(q))
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSearchFieldLook {
    return InkSearchFieldLook.of(InkTheme.colors(this.mode()), this.available);
  }
}
