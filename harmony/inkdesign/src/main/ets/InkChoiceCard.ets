// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308. Its final look comes when #308 is approved.

import { wordsOf } from './Words';

/**
 * One of a few choices drawn as a card: a title, a line that explains it, and a radio mark when
 * it is the chosen one. A tap chooses it.
 */
@Component
export struct InkChoiceCard {
  @Prop title: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop cardId: string = '';
  onTap: () => void = () => {
  };

  build() {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(this.title)
          .fontSize($r('sys.float.ohos_id_text_size_headline9'))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.ohos_id_color_text_primary'))
        Text(this.detail)
          .fontSize($r('sys.float.ohos_id_text_size_body2'))
          .fontColor($r('sys.color.ohos_id_color_text_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      // The card does the choosing, so the mark only shows the state.
      Radio({ value: wordsOf(getContext(this), this.title), group: 'inkChoiceCard' })
        .checked(this.selected)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding(16)
    .borderRadius(12)
    .backgroundColor($r('sys.color.ohos_id_color_card_bg'))
    .border({
      width: this.selected ? 2 : 1,
      color: this.selected ? $r('sys.color.ohos_id_color_emphasize') : $r('sys.color.ohos_id_color_list_separator'),
      radius: 12
    })
    .accessibilityGroup(true)
    .accessibilityText(`${wordsOf(getContext(this), this.title)}, ${wordsOf(getContext(this), this.detail)}`)
    .onClick(() => this.onTap())
    .id(this.cardId)
  }
}
