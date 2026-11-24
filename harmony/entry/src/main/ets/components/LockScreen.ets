// SPDX-License-Identifier: GPL-3.0-or-later

import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { IconPaths } from '../design/IconPaths';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';
import { aiTextMenu } from '../ai/AiTextMenu';

/**
 * A generic lock screen: a lock in a circle, a title, a message, a password field and a button,
 * with an optional "forgot" link and Cancel. It knows nothing about what it unlocks; encrypted
 * notes (M8) use it now and the app lock (M9) is meant to reuse it.
 */
@Component
export struct LockScreen {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop title: ResourceStr = '';
  @Prop message: ResourceStr = '';
  @Prop passwordLabel: ResourceStr = '';
  @Prop submitLabel: ResourceStr = '';
  /** The button's text while `busy`. */
  @Prop busyLabel: ResourceStr = '';
  @Prop busy: boolean = false;
  /** Shown under the field in the error colour; '' for none. */
  @Prop error: ResourceStr = '';
  /** The link under the button; '' hides it. */
  @Prop forgotLabel: ResourceStr = '';
  @Prop cancelLabel: ResourceStr = '';
  /** A second way in under the button (fingerprint or face); '' hides it. */
  @Prop altLabel: ResourceStr = '';
  /** Its icon path (IconPaths); '' for none. */
  @Prop altIcon: string = '';
  /** A note above the field in the warning colour (say, why the second way stopped working). */
  @Prop notice: ResourceStr = '';
  /** Lets screens and tests tell the fields of several lock screens apart. */
  @Prop idPrefix: string = 'lock';
  @State password: string = '';
  onSubmit: (password: string) => void = () => {
  };
  onForgot: () => void = () => {
  };
  onAlt: () => void = () => {
  };
  onCancel: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s4 }) {
      Stack() {
        InkIcon({ path: IconPaths.lock, iconSize: 32, color: this.c().onAccentContainer })
      }
      .width(72)
      .height(72)
      .borderRadius(36)
      .backgroundColor(this.c().accentContainer)
      .margin({ top: Spacing.s4 })

      Text(this.title)
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
      Text(this.message)
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
        .textAlign(TextAlign.Center)
      if (this.notice !== '') {
        Text(this.notice)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().warning)
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding(Spacing.s3)
          .borderRadius(Radius.m)
          .backgroundColor(this.c().warningContainer)
          .id(`${this.idPrefix}Notice`)
      }

      Column({ space: Spacing.s1 }) {
        Text(this.passwordLabel)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        TextInput({ text: this.password })
          .editMenuOptions(aiTextMenu())
          .type(InputType.Password)
          .height(Size.hitTarget + 4)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceSunken)
          .borderRadius(Radius.m)
          .enabled(!this.busy)
          .defaultFocus(true)
          .enterKeyType(EnterKeyType.Done)
          .onChange((v: string) => {
            this.password = v;
          })
          .onSubmit(() => this.submit())
          .id(`${this.idPrefix}Password`)
        if (this.error !== '') {
          Text(this.error)
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
            .id(`${this.idPrefix}Error`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Button() {
        if (this.busy) {
          Row({ space: Spacing.s2 }) {
            LoadingProgress().width(24).height(24).color(this.c().onAccent)
            Text(this.busyLabel).fontColor(this.c().onAccent).fontSize(TypeSize.callout)
          }
        } else {
          Text(this.submitLabel)
            .fontColor(this.c().onAccent)
            .fontSize(TypeSize.callout)
            .fontWeight(FontWeights.callout)
        }
      }
      .width('100%')
      .height(Size.hitTarget + 4)
      .backgroundColor(this.c().accent)
      .enabled(!this.busy && this.password.length > 0)
      .opacity(!this.busy && this.password.length === 0 ? 0.5 : 1)
      .onClick(() => this.submit())
      .id(`${this.idPrefix}Submit`)

      if (this.altLabel !== '') {
        Button() {
          Row({ space: Spacing.s2 }) {
            if (this.altIcon !== '') {
              InkIcon({ path: this.altIcon, iconSize: 20, color: this.c().accent })
            }
            Text(this.altLabel)
              .fontColor(this.c().accent)
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
          }
        }
        .width('100%')
        .height(Size.hitTarget + 4)
        .backgroundColor(this.c().accentContainer)
        .enabled(!this.busy)
        .onClick(() => this.onAlt())
        .id(`${this.idPrefix}Alt`)
      }
      if (this.forgotLabel !== '') {
        Text(this.forgotLabel)
          .fontSize(TypeSize.callout)
          .fontColor(this.c().accent)
          .padding(Spacing.s2)
          .enabled(!this.busy)
          .onClick(() => this.onForgot())
          .id(`${this.idPrefix}Forgot`)
      }
      if (this.cancelLabel !== '') {
        Button(this.cancelLabel)
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .height(Size.hitTarget)
          .enabled(!this.busy)
          .onClick(() => this.onCancel())
          .id(`${this.idPrefix}Cancel`)
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 480 })
    .alignItems(HorizontalAlign.Center)
    .padding(Spacing.s6)
  }

  private submit(): void {
    if (!this.busy && this.password.length > 0) {
      this.onSubmit(this.password);
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
