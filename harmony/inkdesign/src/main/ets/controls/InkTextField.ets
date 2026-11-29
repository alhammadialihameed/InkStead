// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { TextFieldTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { INK_PLAIN_MENU, inkString } from '../InkText';

/** The colors of a Text field (design/elements/text-field.json). Pure, for the tests. */
export class InkTextFieldLook {
  edge: string = '';
  /** The underline while typing. */
  focusEdge: string = '';
  label: string = '';
  value: string = '';
  placeholder: string = '';
  caret: string = '';
  clear: string = '';
  hint: string = '';
  error: string = '';
  /** The underline of a disabled field. */
  disabled: string = '';

  static of(c: ThemeColors, enabled: boolean): InkTextFieldLook {
    const look = new InkTextFieldLook();
    const off = TextFieldTokens.disabled(c);
    look.edge = enabled ? TextFieldTokens.edge(c) : off;
    look.focusEdge = TextFieldTokens.focus(c);
    look.label = enabled ? TextFieldTokens.label(c) : off;
    look.value = enabled ? TextFieldTokens.value(c) : off;
    look.placeholder = enabled ? TextFieldTokens.placeholder(c) : off;
    look.caret = TextFieldTokens.caret(c);
    look.clear = TextFieldTokens.clear(c);
    look.hint = enabled ? TextFieldTokens.hint(c) : off;
    look.error = TextFieldTokens.error(c);
    look.disabled = off;
    return look;
  }

  /** The strength bar of a new password: track, and the color of 1 weak, 2 fair, 3 strong. */
  static strengthColor(c: ThemeColors, strength: number, part: number): string {
    if (part > strength) {
      return TextFieldTokens.strengthTrack(c);
    }
    return strength <= 1 ? TextFieldTokens.strengthWeak(c) : strength === 2 ? TextFieldTokens.strengthFair(c) :
      TextFieldTokens.strengthStrong(c);
  }
}

/** What a Text field holds (its variants). */
export enum InkTextFieldKind {
  TEXT = 'text',
  /** Hidden characters with a show button. */
  PASSWORD = 'password',
  /** A new password: with the three-part strength bar and the strength in words. */
  NEW_PASSWORD = 'new-password',
  /** Grows with the text up to six lines, then scrolls. */
  MULTI_LINE = 'multi-line'
}

/**
 * Text field (group 1, element 8). HarmonyOS ladder step: native, ArkUI TextInput with its
 * underline (TextArea for several lines) and a Text label above, which TextInput lacks. Typing,
 * selection, the error under the underline and the screen reader's text input role are the
 * system's. `error` replaces the hint when set: set it when the field is left or the action is
 * tried, not while typing. `optional` adds Optional after the label (a template's question).
 */
@Component
export struct InkTextField {
  @Prop label: ResourceStr = '';
  @Prop value: string = '';
  @Prop placeholder: ResourceStr = '';
  @Prop hint: ResourceStr = '';
  @Prop error: ResourceStr = '';
  @Prop kind: InkTextFieldKind = InkTextFieldKind.TEXT;
  /** A new password's strength, 0 to 3, and its words ("Fair"). */
  @Prop strength: number = 0;
  @Prop strengthText: ResourceStr = '';
  @Prop optional: boolean = false;
  /** Shows the clear button while there is text. */
  @Prop clearable: boolean = true;
  /** Takes the focus when it appears. */
  @Prop focusFirst: boolean = false;
  /** What the keyboard offers: an address, an e-mail, a number. Password kinds set their own. */
  @Prop inputType: InputType = InputType.Normal;
  /** Selects the whole value when the field opens (Rename). */
  @Prop selectAll: boolean = false;
  @Prop enterKey: EnterKeyType = EnterKeyType.Done;
  /** A value written left to right in any language (an address, a key, a code). */
  @Prop ltr: boolean = false;
  /** The longest value; 0 for no limit. */
  @Prop maxLength: number = 0;
  /** The screen reader's name for a field without a visible label, when the placeholder isn't it. */
  @Prop spoken: ResourceStr = '';
  /** Monospaced, for codes read character by character (a recovery code). */
  @Prop mono: boolean = false;
  /** The text menu (the app's own, with its AI items); the system's by default. */
  editMenu: EditMenuOptions = INK_PLAIN_MENU;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  /** The id of the control inside, for tests (a custom component's own id is not the control's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onValue: (value: string) => void = () => {};
  onDone: (value: string) => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      if (InkTextField.isSet(this.label)) {
        Row({ space: Spacing.s1 }) {
          Text(this.label)
            .fontSize(TypeSize.subhead)
            .lineHeight(LineHeight.subhead)
            .fontWeight(FontWeights.callout)
            .fontColor(this.look().label)
            .accessibilityLevel('no')
          if (this.optional) {
            Text($r('app.string.ink_text_field_optional'))
              .fontSize(TypeSize.subhead)
              .lineHeight(LineHeight.subhead)
              .fontColor(this.look().hint)
              .accessibilityLevel('no')
          }
        }
      }

      if (this.kind === InkTextFieldKind.MULTI_LINE) {
        TextArea({ text: this.value, placeholder: this.placeholder })
          .fontSize(TypeSize.body)
          .fontColor(this.look().value)
          .placeholderColor(this.look().placeholder)
          .caretColor(this.look().caret)
          .backgroundColor('#00000000')
          .borderRadius(0)
          .padding({ left: 0, right: 0, top: Spacing.s2, bottom: Spacing.s2 })
          .border({ width: { bottom: this.hasError() ? 2 : 1 },
            color: { bottom: this.hasError() ? this.look().error : this.look().edge } })
          .constraintSize({ maxHeight: LineHeight.body * 6 + Spacing.s4 })
          .enabled(this.available)
          .id(this.controlId)
          .defaultFocus(this.focusFirst)
          .editMenuOptions(this.editMenu)
          .maxLength(this.maxLength > 0 ? this.maxLength : 100000)
          .attributeModifier(new InkMonoArea(this.mono))
          .accessibilityText(this.spokenLabel())
          .onChange((v: string) => this.onValue(v))
      } else {
        TextInput({ text: this.value, placeholder: this.placeholder })
          .type(this.isPassword() ? InputType.Password : this.inputType)
          .selectAll(this.selectAll)
          .enterKeyType(this.enterKey)
          .direction(this.isLtr() ? Direction.Ltr : Direction.Auto)
          .showPasswordIcon(this.isPassword())
          .fontSize(TypeSize.body)
          .fontColor(this.look().value)
          .placeholderColor(this.look().placeholder)
          .caretColor(this.look().caret)
          .backgroundColor('#00000000')
          .borderRadius(0)
          .padding({ left: 0, right: 0 })
          .showUnderline(true)
          .underlineColor({
            normal: this.look().edge,
            typing: this.look().focusEdge,
            error: this.look().error,
            disable: this.look().disabled
          })
          .showError(this.hasError() ? this.error : undefined)
          .cancelButton({
            style: this.clearable && !this.isPassword() ? CancelButtonStyle.INPUT : CancelButtonStyle.INVISIBLE,
            icon: { color: this.look().clear }
          })
          .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
          .enabled(this.available)
          .id(this.controlId)
          .defaultFocus(this.focusFirst)
          .editMenuOptions(this.editMenu)
          .maxLength(this.maxLength > 0 ? this.maxLength : 100000)
          .attributeModifier(new InkMonoInput(this.mono))
          .accessibilityText(this.spokenLabel())
          .onChange((v: string) => this.onValue(v))
          .onSubmit(() => this.onDone(this.value))
      }

      if (this.kind === InkTextFieldKind.NEW_PASSWORD) {
        Row({ space: Spacing.s1 }) {
          ForEach([1, 2, 3], (part: number) => {
            Row()
              .layoutWeight(1)
              .height(Spacing.s1)
              .borderRadius(Spacing.s1 / 2)
              .backgroundColor(InkTextFieldLook.strengthColor(this.colors(), this.strength, part))
          }, (part: number) => `${part}`)
          Text(this.strengthText)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().hint)
            .margin({ left: Spacing.s2 })
        }
        .width('100%')
      }
      // TextInput shows the error itself under its underline; the hint stands in its place otherwise.
      if (!this.hasError() && InkTextField.isSet(this.hint)) {
        Text(this.hint)
          .fontSize(TypeSize.footnote)
          .lineHeight(LineHeight.footnote)
          .fontColor(this.look().hint)
      }
      if (this.hasError() && this.kind === InkTextFieldKind.MULTI_LINE) {
        Text(this.error)
          .fontSize(TypeSize.footnote)
          .lineHeight(LineHeight.footnote)
          .fontColor(this.look().error)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private spokenLabel(): string {
    const ctx = this.getUIContext().getHostContext();
    const label = inkString(ctx, InkTextField.isSet(this.label) ? this.label :
      InkTextField.isSet(this.spoken) ? this.spoken : this.placeholder);
    return this.optional ? `${label}, ${inkString(ctx, $r('app.string.ink_text_field_optional'))}` : label;
  }

  /** Addresses, e-mail and passwords stay left to right in Arabic too (the element's RTL rule). */
  private isLtr(): boolean {
    return this.ltr || this.isPassword() || this.inputType === InputType.URL || this.inputType === InputType.Email;
  }

  private isPassword(): boolean {
    return this.kind === InkTextFieldKind.PASSWORD || this.kind === InkTextFieldKind.NEW_PASSWORD ||
      this.inputType === InputType.Password;
  }

  private hasError(): boolean {
    return InkTextField.isSet(this.error);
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

  private look(): InkTextFieldLook {
    return InkTextFieldLook.of(this.colors(), this.available);
  }
}

/** A monospaced field only when asked; otherwise the system's font. */
class InkMonoInput implements AttributeModifier<TextInputAttribute> {
  mono: boolean = false;

  constructor(mono: boolean) {
    this.mono = mono;
  }

  applyNormalAttribute(instance: TextInputAttribute): void {
    if (this.mono) {
      instance.fontFamily('monospace');
    }
  }
}

class InkMonoArea implements AttributeModifier<TextAreaAttribute> {
  mono: boolean = false;

  constructor(mono: boolean) {
    this.mono = mono;
  }

  applyNormalAttribute(instance: TextAreaAttribute): void {
    if (this.mono) {
      instance.fontFamily('monospace');
    }
  }
}
