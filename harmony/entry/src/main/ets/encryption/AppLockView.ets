// SPDX-License-Identifier: GPL-3.0-or-later

import { AppLock, LibraryItem } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { AppLockCenter } from './AppLockCenter';
import { inkToast } from '../design/SheetStyle';
import { APP_LOCK_AFTER, turnedOff, withAfter, withQuickCapture } from './AppLockModel';
import { LockChange } from './LockSetting';
import { autoLockLabel } from './EncryptionSettingsView';
import { Announcer } from '../common/Accessibility';
import { InkButton, InkButtonVariant, InkSwitch, InkToolbarButton } from 'inkdesign';

function text(context: Context, res: Resource): string {
  try {
    return context.resourceManager.getStringSync(res.id);
  } catch (e) {
    return '';
  }
}

/** An item's name, or "Locked notebook" while the core hides a locked notebook's title (PAG-25). */
export function shownName(item: LibraryItem): ResourceStr {
  return item.titleHidden === true ? $r('app.string.applock_locked_notebook') : item.name;
}

/** The same as text, for places that take a string (screen reader labels). */
export function shownNameText(context: Context, item: LibraryItem): string {
  return item.titleHidden === true ? lockedNotebookText(context) : item.name;
}

/** "Locked notebook" as text. */
export function lockedNotebookText(context: Context): string {
  return text(context, $r('app.string.applock_locked_notebook'));
}

/** "Lock after" labels: Immediately, then the encrypted notes' minute labels. */
export function afterLabel(minutes: number): Resource {
  return minutes === 0 ? $r('app.string.applock_immediately') : autoLockLabel(minutes);
}

/** Says so when a change of the lock could not be saved. The screen still shows what is saved, so it can try again. */
export function lockChangeDone(result: LockChange): void {
  if (result === 'failed') {
    inkToast({ message: $r('app.string.applock_not_saved'), duration: Motion.toastHold });
  }
}

/** Where a lock screen is: the page, the layer above it (LockLayer) or the lock's own window (LockPage). */
export enum LockPlace {
  PAGE = 'appLockScreen',
  LAYER = 'appLockLayer',
  WINDOW = 'appLockWindow'
}

/**
 * "Inkstead is locked" over the whole app (UI-26), with the button that asks again. It asks once
 * when it shows. Every touch and pen stroke stops here.
 */
@Component
export struct AppLockScreen {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** Settings › Privacy › Preview lock screen (flow 8): nothing is asked, the button closes it. */
  @Prop preview: boolean = false;
  @Prop place: LockPlace = LockPlace.PAGE;
  @StorageProp('inkstead.appLockState') @Watch('onLockState') appLockState: number = 0;
  /** False while this only covers Inkstead because it was left: then it is empty, and nothing is asked. */
  @State locked: boolean = true;
  onPreviewEnd: () => void = () => {
  };

  aboutToAppear(): void {
    if (this.preview) {
      return;
    }
    // The screen reader hears that the app locked, not only what is under its focus (UI-20).
    if (this.place === LockPlace.PAGE) {
      Announcer.say(text(getContext(this), $r('app.string.a11y_app_locked')));
    }
    this.onLockState();
  }

  /** Once per lock, whichever lock screen comes first: one prompt. After that, only the button asks. */
  onLockState(): void {
    if (this.preview) {
      return;
    }
    this.locked = AppLockCenter.isLocked();
    AppLockCenter.askOnce(text(getContext(this), $r('app.string.applock_check_app')));
  }

  build() {
    Column() {
      if (this.locked || this.preview) {
        this.content()
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.c().surface)
    .hitTestBehavior(HitTestMode.Block)
    .id(this.place)
  }

  @Builder
  content() {
    Column({ space: Spacing.s4 }) {
      Column() {
        InkIcon({ path: IconPaths.lock, iconSize: 28, color: this.c().accent })
      }
      .width(72)
      .height(72)
      .borderRadius(36)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.c().accentContainer)
      .accessibilityLevel('no')
      Text($r('app.string.applock_locked_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .accessibilityLevel('yes')
      Text($r('app.string.applock_locked_message'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
        .textAlign(TextAlign.Center)
      InkButton({
        label: $r('app.string.enc_unlock'),
        variant: InkButtonVariant.PRIMARY,
        fill: true,
        controlId: `${this.place}Unlock`,
        onTap: () => this.ask()
      })
        .width('100%')
    }
    .constraintSize({ maxWidth: 400 })
    .padding(Spacing.s8)
    .width('100%')
  }

  private ask(): void {
    if (this.preview) {
      this.onPreviewEnd();
      return;
    }
    AppLockCenter.unlock(text(getContext(this), $r('app.string.applock_check_app')));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Settings › App lock: the switch, "Lock after" and quick capture while locked. */
@Component
export struct AppLockSettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.appLockSetting') @Watch('reload') appLockSetting: number = 0;
  @State lock: AppLock = AppLockCenter.value();
  @State available: boolean = false;
  onBack: () => void = () => {
  };

  aboutToDisappear(): void {
    // A change still waiting for the system's prompt ends unchanged, so later changes don't wait for it.
    AppLockCenter.settingScreenGone(this);
  }

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.lock = AppLockCenter.value();
    this.available = AppLockCenter.available();
  }

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        InkToolbarButton({
          icon: IconPaths.back,
          label: $r('app.string.back'),
          directional: true,
          controlId: 'appLockBack',
          onTap: () => this.onBack()
        })
        Text($r('app.string.applock_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding(edges(Spacing.s2, Spacing.s4, 0, 0))

      Scroll() {
        Column() {
          Row({ space: Spacing.s3 }) {
            InkIcon({ path: IconPaths.lock, color: this.c().onSurface })
            Text($r('app.string.applock_toggle'))
              .fontSize(TypeSize.body)
              .fontColor(this.available || this.lock.on ? this.c().onSurface : this.c().onSurfaceMuted)
              .layoutWeight(1)
            InkSwitch({
              isOn: this.lock.on,
              available: this.available || this.lock.on,
              label: $r('app.string.applock_toggle'),
              controlId: 'appLockToggle',
              // It shows the new choice once that is saved.
              onToggle: (on: boolean) => this.setOn(on)
            })
          }
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)
          .margin({ top: Spacing.s4 })
          this.footer(this.available ? $r('app.string.applock_footer') : $r('app.string.applock_no_screen_lock'))

          if (this.lock.on) {
            this.groupTitle($r('app.string.enc_lock_after'))
            Column() {
              ForEach(APP_LOCK_AFTER, (m: number, i: number) => {
                if (i > 0) {
                  Divider().color(this.c().outline)
                }
                Row() {
                  Text(afterLabel(m))
                    .fontSize(TypeSize.body)
                    .fontColor(this.c().onSurface)
                    .layoutWeight(1)
                  if (this.lock.afterMinutes === m) {
                    InkIcon({ path: IconPaths.check, color: this.c().accent })
                  }
                }
                .width('100%')
                .constraintSize({ minHeight: Size.hitTarget })
                .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
                .onClick(() => this.change((now: AppLock) => withAfter(now, m)))
                .id(`appLockAfter-${m}`)
              }, (m: number) => `${m}`)
            }
            .width('100%')
            .borderRadius(Radius.l)
            .backgroundColor(this.c().surfaceRaised)
            this.footer($r('app.string.applock_after_footer'))

            Row({ space: Spacing.s3 }) {
              Text($r('app.string.applock_quick_capture'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              InkSwitch({
                isOn: this.lock.quickCapture,
                label: $r('app.string.applock_quick_capture'),
                controlId: 'appLockQuickCapture',
                onToggle: (on: boolean) => this.change((now: AppLock) => withQuickCapture(now, on))
              })
            }
            .width('100%')
            .constraintSize({ minHeight: Size.hitTarget })
            .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
            .borderRadius(Radius.l)
            .backgroundColor(this.c().surfaceRaised)
            .margin({ top: Spacing.s6 })
            this.footer($r('app.string.applock_quick_capture_footer'))
          }
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: 640 })
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  private setOn(on: boolean): void {
    if (!on) {
      // Turning the lock off asks for the device's unlock first.
      this.change((now: AppLock) => turnedOff(now));
      return;
    }
    // One check first, so nobody locks themselves out.
    AppLockCenter.turnOn(text(getContext(this), $r('app.string.applock_check_turn_on')), this).then((r: LockChange) => {
      lockChangeDone(r);
      this.reload();
    });
  }

  /** A weaker lock (off, later, quick capture while locked) asks for the device's unlock first. */
  private change(edit: (now: AppLock) => AppLock): void {
    AppLockCenter.change(edit, text(getContext(this), $r('app.string.applock_check_change')), this).then((r: LockChange) => {
      lockChangeDone(r);
      this.reload();
    });
  }

  @Builder
  groupTitle(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s4, 0, Spacing.s6, Spacing.s2))
  }

  @Builder
  footer(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, 0))
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
