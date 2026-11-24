// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { BiometricResult, biometricToggle, BiometricToggle } from './BiometricUnlock';
import { EncryptionCenter } from './EncryptionCenter';
import { AUTO_LOCK_CHOICES, EncryptionView, LockState } from './EncryptionModel';
import { Announcer } from '../common/Accessibility';
import { inkDialog } from '../design/SheetStyle';
import { InkSwitch } from 'inkdesign';

/** "Lock after" choice labels. */
export function autoLockLabel(minutes: number): Resource {
  switch (minutes) {
    case 1:
      return $r('app.string.enc_lock_1');
    case 5:
      return $r('app.string.enc_lock_5');
    case 15:
      return $r('app.string.enc_lock_15');
    case 60:
      return $r('app.string.enc_lock_60');
    default:
      return $r('app.string.enc_lock_leave');
  }
}

/** Off, Locked or Unlocked, for the Settings row and the Status section. */
export function lockStateText(state: LockState): Resource {
  switch (state) {
    case 'locked':
      return $r('app.string.enc_state_locked');
    case 'unlocked':
      return $r('app.string.enc_state_unlocked');
    default:
      return $r('app.string.enc_state_off');
  }
}

/**
 * Settings › Encrypted notes (SYN-23): choose a password while it is off; once set up, the
 * status with Unlock or Lock now, unlock with fingerprint or face, "Lock after", Change password, the recovery code, and what is
 * encrypted. The sheets come from EncryptionCenter.ask, which Index shows.
 */
@Component
export struct EncryptionSettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.encryptionVersion') @Watch('reload') encryptionVersion: number = 0;
  @State available: boolean = false;
  @State view: EncryptionView = new EncryptionView();
  /** "Unlock with fingerprint or face". */
  @State bio: BiometricToggle = new BiometricToggle();
  @State bioBusy: boolean = false;
  /** The switch, two-way bound so a cancelled prompt flips it back. */
  @State bioOn: boolean = false;
  onBack: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.available = EncryptionCenter.available();
    this.view = EncryptionCenter.view();
    this.bio = this.view.setUp ?
      biometricToggle(EncryptionCenter.biometricsOffered(), EncryptionCenter.biometricsOn(), this.view.unlocked) :
      new BiometricToggle();
    this.bioOn = this.bio.on;
  }

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.back'))
        .onClick(() => this.onBack())
        .id('encryptionBack')
        Text($r('app.string.enc_settings_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding(edges(Spacing.s2, Spacing.s4, 0, 0))

      Scroll() {
        Column() {
          if (!this.available) {
            Text($r('app.string.enc_needs_core'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurfaceMuted)
              .padding(Spacing.s4)
          } else if (!this.view.setUp) {
            this.offContent()
          } else {
            this.setUpContent()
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

  @Builder
  offContent() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.lock, iconSize: 32, color: this.c().accent })
      Text($r('app.string.enc_settings_intro'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      this.primary($r('app.string.enc_setup_title'), 'encChoosePassword',
        () => EncryptionCenter.ask('setup', 'settings'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .margin({ top: Spacing.s4 })
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  setUpContent() {
    // Status
    this.groupTitle($r('app.string.enc_status_section'))
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: this.view.unlocked ? IconPaths.lockOpen : IconPaths.lock, color: this.c().onSurface })
        Text(lockStateText(this.view.state()))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .id('encStatus')
      }
      .width('100%')
      if (this.view.unlocked) {
        this.secondary($r('app.string.enc_lock_now'), 'encLockNow', () => this.lockNow())
      } else {
        this.primary($r('app.string.enc_unlock'), 'encUnlockNow', () => EncryptionCenter.ask('unlock', 'settings'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    if (this.bio.visible) {
      this.biometricSection()
    }

    // Lock after, and the password
    this.groupTitle($r('app.string.enc_lock_after'))
    Column() {
      ForEach(AUTO_LOCK_CHOICES, (m: number, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        Row() {
          Text(autoLockLabel(m))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          if (this.view.autoLockMinutes === m) {
            InkIcon({ path: IconPaths.check, color: this.c().accent })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .onClick(() => this.setAutoLock(m))
        .id(`encLockAfter-${m}`)
      }, (m: number) => `${m}`)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    this.footer($r('app.string.enc_lock_after_footer'))

    if (EncryptionCenter.titlesOffered()) {
      // M9: locked notebooks show "Locked notebook" until they are opened (PAG-25).
      Column() {
        Row({ space: Spacing.s3 }) {
          Text($r('app.string.applock_show_titles'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          InkSwitch({
            isOn: this.view.showLockedTitles,
            label: $r('app.string.applock_show_titles'),
            controlId: 'encShowLockedTitles',
            onToggle: (on: boolean) => this.setShowLockedTitles(on)
          })
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      }
      .width('100%')
      .margin({ top: Spacing.s4 })
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      this.footer($r('app.string.applock_show_titles_footer'))
    }

    Column() {
      this.linkRow($r('app.string.enc_change_password'), 'encChangePassword',
        () => EncryptionCenter.ask('change', 'settings'))
    }
    .width('100%')
    .margin({ top: Spacing.s4 })
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    // Recovery code
    this.groupTitle($r('app.string.enc_recovery_section'))
    Column() {
      Row() {
        Text($r('app.string.enc_recovery_code'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text(this.view.hasRecoveryCode ? $r('app.string.enc_on') : $r('app.string.enc_state_off'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .id('encRecoveryState')
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      Divider().color(this.c().outline)
      this.linkRow($r('app.string.enc_new_code'), 'encNewCode',
        () => EncryptionCenter.whenUnlocked('settings', () => EncryptionCenter.ask('code', 'settings')))
      if (this.view.hasRecoveryCode) {
        Divider().color(this.c().outline)
        Text($r('app.string.enc_remove_code'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().danger)
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
          .onClick(() => this.confirmRemoveCode())
          .id('encRemoveCode')
      }
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    this.footer($r('app.string.enc_recovery_footer'))

    // What is encrypted
    this.groupTitle($r('app.string.enc_encrypted_section'))
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.note, color: this.c().onSurfaceMuted })
        Text($r('app.plural.enc_notes_count', this.view.notes.length, this.view.notes.length))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .id('encNoteCount')
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      ForEach(this.view.folderNames(), (name: string) => {
        Divider().color(this.c().outline)
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.folder, color: this.c().onSurfaceMuted })
          Text(name)
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          InkIcon({ path: IconPaths.lock, iconSize: 16, color: this.c().onSurfaceMuted })
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      }, (name: string, i: number) => `${i}-${name}`)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    this.footer($r('app.string.enc_encrypted_footer'))
  }

  /** Unlock with fingerprint or face: needs unlocked to turn on; off deletes the kept key. */
  @Builder
  biometricSection() {
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.fingerprint, color: this.c().onSurface })
        Text($r('app.string.enc_bio_toggle'))
          .fontSize(TypeSize.body)
          .fontColor(this.bio.enabled ? this.c().onSurface : this.c().onSurfaceMuted)
          .layoutWeight(1)
        if (this.bioBusy) {
          LoadingProgress().width(24).height(24).color(this.c().accent)
        }
        InkSwitch({
          isOn: this.bioOn,
          available: this.bio.enabled && !this.bioBusy,
          label: $r('app.string.enc_bio_toggle'),
          controlId: 'encBiometrics',
          onToggle: (on: boolean) => {
            this.bioOn = on; // as the old two-way binding did
            this.setBiometrics(on);
          }
        })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    }
    .width('100%')
    .margin({ top: Spacing.s4 })
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    this.footer(this.bio.footer === 'unlockFirst' ? $r('app.string.enc_bio_unlock_first') :
      $r('app.string.enc_bio_footer'))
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

  @Builder
  linkRow(label: Resource, rowId: string, action: () => void) {
    Row() {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(() => action())
    .id(rowId)
  }

  @Builder
  primary(label: Resource, buttonId: string, action: () => void) {
    Button(label)
      .fontColor(this.c().onAccent)
      .fontSize(TypeSize.callout)
      .fontWeight(FontWeights.callout)
      .backgroundColor(this.c().accent)
      .width('100%')
      .height(Size.hitTarget + 4)
      .onClick(() => action())
      .id(buttonId)
  }

  @Builder
  secondary(label: Resource, buttonId: string, action: () => void) {
    Button(label)
      .fontColor(this.c().accent)
      .fontSize(TypeSize.callout)
      .fontWeight(FontWeights.callout)
      .backgroundColor(this.c().accentContainer)
      .width('100%')
      .height(Size.hitTarget + 4)
      .onClick(() => action())
      .id(buttonId)
  }

  private setBiometrics(on: boolean): void {
    if (on === this.bio.on || this.bioBusy) {
      return;
    }
    if (!on) {
      EncryptionCenter.turnOffBiometrics();
      this.reload();
      return;
    }
    this.bioBusy = true;
    EncryptionCenter.turnOnBiometrics().then((result: BiometricResult) => {
      this.bioBusy = false;
      if (result === 'failed') {
        this.failed('turnOnBiometrics', new Error('not saved'));
      }
      this.reload();
    }).catch((e: Error) => {
      this.bioBusy = false;
      this.failed('turnOnBiometrics', e);
    });
  }

  private lockNow(): void {
    try {
      EncryptionCenter.lockNow();
      Announcer.say(getContext(this).resourceManager.getStringSync($r('app.string.a11y_encryption_locked').id));
    } catch (e) {
      this.failed('lockEncryption', e);
    }
  }

  private setShowLockedTitles(on: boolean): void {
    if (this.view.showLockedTitles === on) {
      return;
    }
    try {
      EncryptionCenter.setShowLockedTitles(on);
    } catch (e) {
      this.failed('setShowLockedTitles', e);
    }
  }

  private setAutoLock(minutes: number): void {
    if (this.view.autoLockMinutes === minutes) {
      return;
    }
    try {
      EncryptionCenter.setAutoLock(minutes);
    } catch (e) {
      this.failed('setEncryptionAutoLock', e);
    }
  }

  private confirmRemoveCode(): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.enc_remove_code_title'),
      message: $r('app.string.enc_remove_code_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.enc_remove_code'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        try {
          EncryptionCenter.removeRecoveryCode();
        } catch (e) {
          this.failed('removeEncryptionRecoveryCode', e);
        }
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private failed(call: string, e: Object): void {
    hilog.warn(0x0000, 'Inkstead', 'encryption: %{public}s failed: %{public}s', call, errorText(e));
    try {
      promptAction.showToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    } catch (err) {
      hilog.warn(0x0000, 'Inkstead', 'toast failed');
    }
    this.reload();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
