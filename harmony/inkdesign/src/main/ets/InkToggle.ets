// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308. Its final look comes when #308 is approved.

import { wordsOf } from './Words';

/**
 * A switch with its words ("Use for every note") and, below them, an optional line that says
 * what it does. The whole row is at least 48 vp high and toggles it (HDS).
 */
@Component
export struct InkToggle {
  @Prop label: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  @Prop isOn: boolean = false;
  @Prop toggleId: string = '';
  onChange: (isOn: boolean) => void = () => {
  };

  build() {
    Row({ space: 16 }) {
      Column({ space: 2 }) {
        Text(this.label)
          .fontSize($r('sys.float.ohos_id_text_size_body1'))
          .fontColor($r('sys.color.ohos_id_color_text_primary'))
        if (wordsOf(getContext(this), this.detail).length > 0) {
          Text(this.detail)
            .fontSize($r('sys.float.ohos_id_text_size_body2'))
            .fontColor($r('sys.color.ohos_id_color_text_secondary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .onChange((on: boolean) => {
          if (on !== this.isOn) {
            this.onChange(on);
          }
        })
        .accessibilityText(wordsOf(getContext(this), this.label))
        .id(this.toggleId)
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
  }
}
