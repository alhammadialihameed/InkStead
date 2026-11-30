// SPDX-License-Identifier: GPL-3.0-or-later

import { InkButton, InkButtonVariant } from 'inkdesign';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { inkToast } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { AppLockCenter } from './AppLockCenter';
import { PrivateState, PrivateView } from './PrivateView';

/**
 * Shows a recovery code or a locked notebook only while PrivateView lets it: hidden in the task view and screenshots,
 * or after the person's choice. What was already open stays in place under the cover or a later warning, so nothing
 * typed or drawn is lost. AppLockCenter also covers the whole window, with the sheets above this, while it isn't
 * active.
 */
@Component
export struct PrivateGate {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.windowPrivacy') @Watch('update') windowPrivacy: number = 0;
  /** What a screenshot or recent apps may show. */
  @Prop warning: ResourceStr = '';
  /** The content takes the height it needs, as in a sheet; else all of it. */
  @Prop fits: boolean = false;
  @State state: PrivateState = 'wait';
  /** The content was there once, and stays. */
  @State opened: boolean = false;
  @BuilderParam content: () => void = this.nothing;
  onBack: () => void = () => {
  };
  private view: PrivateView = new PrivateView();

  aboutToAppear(): void {
    this.update();
  }

  update(): void {
    const now = AppLockCenter.privacyOf(getContext(this));
    if (this.view.takeWorksNow(now)) {
      inkToast({ message: $r('app.string.private_works_now'), duration: Motion.toastHold });
    }
    this.state = this.view.state(now);
    this.opened = this.opened || this.state === 'show';
  }

  @Builder
  nothing() {
  }

  build() {
    Stack() {
      if (this.opened) {
        Column() {
          this.content()
        }
        .width('100%')
        .height(this.fits ? undefined : '100%')
        .visibility(this.state === 'show' ? Visibility.Visible : Visibility.Hidden)
        .enabled(this.state === 'show')
      }
      if (this.state === 'ask') {
        this.ask()
      }
    }
    .width('100%')
    .height(this.fits ? undefined : '100%')
  }

  @Builder
  ask() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.alert, iconSize: 28, color: this.c().warning })
      Text($r('app.string.private_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
      Text(this.warning)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
      InkButton({
        label: $r('app.string.back'),
        variant: InkButtonVariant.PRIMARY,
        fill: true,
        controlId: 'privateBack',
        onTap: () => this.onBack()
      })
        .width('100%')
      InkButton({
        label: $r('app.string.private_show'),
        variant: InkButtonVariant.SECONDARY,
        fill: true,
        controlId: 'privateShow',
        onTap: () => {
          this.view.agree();
          this.update();
        }
      })
        .width('100%')
    }
    .constraintSize({ maxWidth: 400 })
    .width('100%')
    .padding(Spacing.s6)
    .id('privateWarning')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
