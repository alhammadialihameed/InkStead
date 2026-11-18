// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Pop-up menu, with Button / Text field / Segmented control). Its final look
// comes when #308 is approved.

import { wordsOf } from './Words';

/** A pop-up menu that picks one of a list ("Deck"), by index. */
@Component
export struct InkPicker {
  @Prop titles: string[] = [];
  @Prop selected: number = 0;
  /** What the screen reader says before the choice. */
  @Prop label: ResourceStr = '';
  onSelect: (index: number) => void = () => {
  };

  build() {
    Select(this.titles.map((t: string): SelectOption => {
      return { value: t };
    }))
      .selected(this.selected)
      .value(this.selected < this.titles.length ? this.titles[this.selected] : '')
      .constraintSize({ minHeight: 40 })
      .accessibilityText(wordsOf(getContext(this), this.label))
      .onSelect((index: number) => this.onSelect(index))
  }
}
