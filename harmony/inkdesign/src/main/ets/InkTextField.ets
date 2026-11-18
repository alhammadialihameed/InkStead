// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

import { wordsOf } from './Words';

/** What Enter does in a text field. */
export enum InkSubmit {
  /** Goes on to the next field. */
  Next,
  /** Finishes (adds, saves). */
  Done
}

/**
 * A one-line text field with its label above it. Enter runs onSubmit and keeps the keyboard up,
 * so the screen can move the focus (focusControl.requestFocus with fieldId).
 */
@Component
export struct InkTextField {
  @Prop label: ResourceStr = '';
  @Prop placeholder: ResourceStr = '';
  @Prop text: string = '';
  @Prop submit: InkSubmit = InkSubmit.Done;
  /** The id of the field, for focusControl. */
  @Prop fieldId: string = '';
  onChange: (value: string) => void = () => {
  };
  onSubmit: () => void = () => {
  };

  build() {
    Column({ space: 6 }) {
      Text(this.label)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .accessibilityLevel('no')
      TextInput({ text: this.text, placeholder: this.placeholder })
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .enterKeyType(this.submit === InkSubmit.Next ? EnterKeyType.Next : EnterKeyType.Done)
        .accessibilityText(wordsOf(getContext(this), this.label))
        .onChange((value: string) => this.onChange(value))
        .onSubmit((key: EnterKeyType, event: SubmitEvent) => {
          event.keepEditableState();
          this.onSubmit();
        })
        .id(this.fieldId)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
