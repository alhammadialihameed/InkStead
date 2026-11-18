// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

import { wordsOf } from './Words';

/** How much a button stands out. */
export enum InkButtonVariant {
  /** The one main action of a screen or sheet ("Add card"): emphasized. */
  Primary,
  /** A second action beside the primary one. */
  Secondary,
  /** A plain action ("Done", "Undo", an icon in a bar): text only. */
  Quiet
}

@Builder
function noIcon() {
}

/**
 * A button. The app passes the label, the variant and whether it is active; the look belongs to
 * the element. With iconOnly the builder given as the trailing closure is shown, and the label is
 * what the screen reader says.
 */
@Component
export struct InkButton {
  @Prop label: ResourceStr = '';
  @Prop variant: InkButtonVariant = InkButtonVariant.Secondary;
  /** False greys the button out. */
  @Prop active: boolean = true;
  @Prop iconOnly: boolean = false;
  @BuilderParam icon: () => void = noIcon;
  onTap: () => void = () => {
  };

  build() {
    if (this.iconOnly) {
      Button({ type: ButtonType.Circle, stateEffect: true, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        this.icon()
      }
      .width(48)
      .height(48)
      .enabled(this.active)
      .accessibilityText(wordsOf(getContext(this), this.label))
      .onClick(() => this.onTap())
    } else {
      Button(wordsOf(getContext(this), this.label), { type: ButtonType.Capsule, stateEffect: true, buttonStyle: this.style() })
        .enabled(this.active)
        .constraintSize({ minHeight: 40 })
        .onClick(() => this.onTap())
    }
  }

  private style(): ButtonStyleMode {
    switch (this.variant) {
      case InkButtonVariant.Primary:
        return ButtonStyleMode.EMPHASIZED;
      case InkButtonVariant.Quiet:
        return ButtonStyleMode.TEXTUAL;
      default:
        return ButtonStyleMode.NORMAL;
    }
  }
}
