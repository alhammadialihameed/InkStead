// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LockScreen } from '../components/LockScreen';
import { InkIcon } from '../components/InkIcon';
import { passwordStrength } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { copySecret, ltr } from '../sync/SyncPanels';
import { AppLockCenter } from './AppLockCenter';
import { PrivateGate } from './PrivateGate';
import { BiometricLockState, BiometricUnlockResult } from './BiometricUnlock';
import { EncryptionCenter, EncryptionPurpose, EncryptionSheetMode } from './EncryptionCenter';
import {
  clampStrength,
  encryptionErrorKind,
  newPasswordProblem,
  PasswordProblem,
  recoveryCodeLines,
  StrengthLabel,
  strengthLabel
} from './EncryptionModel';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkSwitch, InkTextField, InkTextFieldKind } from 'inkdesign';

/** The label under the strength bar. */
export function strengthText(label: StrengthLabel): Resource {
  switch (label) {
    case 'weak':
      return $r('app.string.enc_strength_weak');
    case 'fair':
      return $r('app.string.enc_strength_fair');
    case 'good':
      return $r('app.string.enc_strength_good');
    case 'strong':
      return $r('app.string.enc_strength_strong');
    default:
      return $r('app.string.enc_strength_very_weak');
  }
}

/** The text for an error from the core: the known ones translated, the rest as they come. */
export function encryptionErrorText(message: string): ResourceStr {
  switch (encryptionErrorKind(message)) {
    case 'wrongPassword':
      return $r('app.string.enc_wrong_password');
    case 'weakPassword':
      return $r('app.string.enc_weak_error');
    case 'locked':
      return $r('app.string.enc_unlock_title');
    default:
      return message;
  }
}

/**
 * The sheet for encrypted notes that Index shows when a screen asks EncryptionCenter:
 * - 'setup': "Choose a password" with the strength bar, the recovery code switch and the warning,
 *   then "Your recovery code" when one was made;
 * - 'unlock': the lock screen, and the recovery form behind "Forgot your password?";
 * - 'change': current, new and repeated password;
 * - 'code': makes a new recovery code and shows it.
 * onDone(true) lets the asking screen go on; onDone(false) is Cancel.
 */
@Component
export struct EncryptionSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop mode: EncryptionSheetMode = 'setup';
  @Prop purpose: EncryptionPurpose = 'settings';
  /** 'form', 'recover' (unlock with the recovery code) or 'code' (the code is shown). */
  @State @Watch('onStep') step: string = 'form';
  /** The recovery code is on screen: the recent-apps snapshot hides the app meanwhile. */
  private secretShown: boolean = false;
  @State current: string = '';
  @State password: string = '';
  @State repeat: string = '';
  @State recoveryCode: string = '';
  @State score: number = 0;
  @State makeCode: boolean = false;
  @State busy: boolean = false;
  @State error: ResourceStr = '';
  @State code: string = '';
  @State hasRecoveryCode: boolean = false;
  /** Unlock with fingerprint or face: the button, and the notice once it stopped working. */
  @State bioButton: boolean = false;
  @State bioNotice: boolean = false;
  private bio: BiometricLockState = new BiometricLockState(false);
  onDone: (ok: boolean) => void = () => {
  };

  onStep(): void {
    const shown = this.step === 'code';
    if (shown !== this.secretShown) {
      this.secretShown = shown;
      AppLockCenter.showingSecret(shown, getContext(this));
    }
  }

  aboutToDisappear(): void {
    if (this.secretShown) {
      this.secretShown = false;
      AppLockCenter.showingSecret(false, getContext(this));
    }
  }

  aboutToAppear(): void {
    this.hasRecoveryCode = EncryptionCenter.view().hasRecoveryCode;
    if (this.mode === 'code') {
      this.makeNewCode();
    }
    if (this.mode === 'unlock') {
      this.bio = new BiometricLockState(EncryptionCenter.biometricsOn());
      this.showBio();
      if (this.bio.autoAsk()) {
        // After the sheet is up, so the system prompt shows over it.
        setTimeout(() => this.useBiometrics(), 300);
      }
    }
  }

  build() {
    Scroll() {
      Column() {
        if (this.step === 'code') {
          // Back leaves the code unseen. "New recovery code" in the settings of encrypted notes makes another one.
          PrivateGate({ warning: $r('app.string.private_code'), fits: true, onBack: () => this.onDone(true) }) {
            this.codeScreen()
          }
        } else if (this.mode === 'unlock' && this.step === 'form') {
          LockScreen({
            title: $r('app.string.enc_unlock_title'),
            message: $r('app.string.enc_unlock_message'),
            passwordLabel: $r('app.string.enc_password'),
            submitLabel: $r('app.string.enc_unlock'),
            busyLabel: $r('app.string.enc_unlocking'),
            busy: this.busy,
            error: this.error,
            forgotLabel: this.hasRecoveryCode ? $r('app.string.enc_forgot') : '',
            cancelLabel: $r('app.string.cancel'),
            altLabel: this.bioButton ? $r('app.string.enc_bio_use') : '',
            altIcon: IconPaths.fingerprint,
            notice: this.bioNotice ? $r('app.string.enc_bio_invalidated') : '',
            idPrefix: 'encUnlock',
            onSubmit: (password: string) => this.unlock(password),
            onForgot: () => {
              this.error = '';
              this.step = 'recover';
            },
            onAlt: () => this.useBiometrics(),
            onCancel: () => this.onDone(false)
          })
        } else if (this.mode === 'unlock') {
          this.recoverForm()
        } else if (this.mode === 'change') {
          this.changeForm()
        } else if (this.mode === 'code') {
          this.makingCode()
        } else {
          this.setupForm()
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .backgroundColor(this.c().surface)
  }

  // Set up

  @Builder
  setupForm() {
    Column({ space: Spacing.s4 }) {
      this.header($r('app.string.enc_setup_title'))
      Text($r('app.string.enc_setup_intro'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      this.newPasswordFields($r('app.string.enc_password'), $r('app.string.enc_repeat_password'), 'encSetup')

      Column({ space: Spacing.s1 }) {
        Row({ space: Spacing.s3 }) {
          Text($r('app.string.enc_make_recovery'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          InkSwitch({
            isOn: this.makeCode,
            available: !this.busy,
            label: $r('app.string.enc_make_recovery'),
            controlId: 'encSetupRecovery',
            onToggle: (on: boolean) => {
              this.makeCode = on;
            }
          })
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        Text($r('app.string.enc_make_recovery_footer'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(edgesAll(Spacing.s4, Spacing.s2))
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.lock, iconSize: 18, color: this.c().warning })
        Text($r('app.string.enc_warning'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().warning)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding(Spacing.s3)
      .borderRadius(Radius.m)
      .backgroundColor(this.c().warningContainer)
      .id('encSetupWarning')

      this.errorLine()
      this.primary(this.purpose === 'encrypt' ? $r('app.string.enc_encrypt') : $r('app.string.enc_save'),
        this.purpose === 'encrypt' ? $r('app.string.enc_encrypting') : $r('app.string.enc_saving'),
        this.problem() === 'none', 'encSetupSubmit', () => this.setUp())
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
  }

  // Unlock with the recovery code

  @Builder
  recoverForm() {
    Column({ space: Spacing.s4 }) {
      this.header($r('app.string.enc_forgot'))
      Text($r('app.string.enc_recovery_code'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      InkTextField({
        value: this.recoveryCode,
        placeholder: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
        available: !this.busy,
        mono: true,
        controlId: 'encRecoverCode',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.recoveryCode = v;
        }
      })
      this.newPasswordFields($r('app.string.enc_new_password'), $r('app.string.enc_repeat_new_password'), 'encRecover')
      this.errorLine()
      this.primary($r('app.string.enc_recover_button'), $r('app.string.enc_unlocking'),
        this.recoveryCode.trim().length > 0 && this.problem() === 'none', 'encRecoverSubmit', () => this.recover())
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
  }

  // Change the password

  @Builder
  changeForm() {
    Column({ space: Spacing.s4 }) {
      this.header($r('app.string.enc_change_password'))
      this.secureField($r('app.string.enc_current_password'), this.current, 'encChangeCurrent', (v: string) => {
        this.current = v;
      })
      this.newPasswordFields($r('app.string.enc_new_password'), $r('app.string.enc_repeat_new_password'), 'encChange')
      this.errorLine()
      this.primary($r('app.string.enc_change'), $r('app.string.enc_saving'),
        this.current.length > 0 && this.problem() === 'none', 'encChangeSubmit', () => this.change())
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
  }

  // The recovery code

  @Builder
  makingCode() {
    Column({ space: Spacing.s4 }) {
      this.header($r('app.string.enc_code_title'))
      if (this.busy) {
        Row({ space: Spacing.s3 }) {
          LoadingProgress().width(28).height(28).color(this.c().accent)
          Text($r('app.string.enc_making_code'))
            .fontSize(TypeSize.callout)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      this.errorLine()
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
  }

  @Builder
  codeScreen() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.key, iconSize: 32, color: this.c().accent })
      Text($r('app.string.enc_code_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Column({ space: Spacing.s2 }) {
        ForEach(recoveryCodeLines(this.code), (line: string) => {
          Text(ltr(line))
            .fontSize(TypeSize.mdH3)
            .fontFamily('monospace')
            .fontColor(this.c().onSurface)
            // Copy goes through the button, which clears the clipboard again.
            .copyOption(CopyOptions.None)
        }, (line: string) => line)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceSunken)
      .id('encCode')
      Text($r('app.string.enc_code_body'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s3 }) {
        InkButton({
          label: $r('app.string.enc_copy'),
          variant: InkButtonVariant.SECONDARY,
          fill: true,
          controlId: 'encCodeCopy',
          onTap: () => copySecret(this.code, $r('app.string.recovery_copied_clears'))
        })
          .layoutWeight(1)
        InkButton({
          label: $r('app.string.enc_done'),
          variant: InkButtonVariant.PRIMARY,
          fill: true,
          controlId: 'encCodeDone',
          onTap: () => this.onDone(true)
        })
          .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
  }

  // Parts

  @Builder
  header(title: Resource) {
    Row({ space: Spacing.s2 }) {
      Text(title)
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkButton({
        label: $r('app.string.cancel'),
        variant: InkButtonVariant.QUIET,
        available: !this.busy,
        controlId: 'encSheetCancel',
        onTap: () => this.onDone(false)
      })
    }
    .width('100%')
  }

  @Builder
  secureField(label: Resource, value: string, fieldId: string, onValue: (v: string) => void) {
    Column({ space: Spacing.s1 }) {
      Text(label)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      InkTextField({
        value: value,
        kind: InkTextFieldKind.PASSWORD,
        available: !this.busy,
        controlId: fieldId,
        editMenu: aiTextMenu(),
        onValue: (v: string) => onValue(v)
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** New password with the strength bar, its repeat, and the hint or mismatch line. */
  @Builder
  newPasswordFields(label: Resource, repeatLabel: Resource, idPrefix: string) {
    this.secureField(label, this.password, `${idPrefix}Password`, (v: string) => {
      this.password = v;
      this.score = clampStrength(passwordStrength(v));
      this.error = '';
    })
    if (this.password.length > 0) {
      Column({ space: Spacing.s1 }) {
        Row({ space: 4 }) {
          ForEach([0, 1, 2, 3, 4], (i: number) => {
            Column()
              .height(4)
              .layoutWeight(1)
              .borderRadius(2)
              .backgroundColor(i <= this.score ? this.strengthColor() : this.c().surfaceSunken)
          }, (i: number) => `${i}`)
        }
        .width('100%')
        .id(`${idPrefix}Strength`)
        Text(strengthText(strengthLabel(this.score)))
          .fontSize(TypeSize.footnote)
          .fontColor(this.strengthColor())
          .id(`${idPrefix}StrengthLabel`)
        if (this.problem() === 'weak') {
          Text($r('app.string.enc_weak_hint'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    this.secureField(repeatLabel, this.repeat, `${idPrefix}Repeat`, (v: string) => {
      this.repeat = v;
      this.error = '';
    })
    if (this.problem() === 'mismatch') {
      Text($r('app.string.enc_mismatch'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().danger)
        .id(`${idPrefix}Mismatch`)
    }
  }

  @Builder
  errorLine() {
    if (this.error !== '') {
      Text(this.error)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().danger)
        .id('encSheetError')
    }
  }

  @Builder
  primary(label: Resource, busyLabel: Resource, ready: boolean, buttonId: string, action: () => void) {
    InkButton({
      label: this.busy ? busyLabel : label,
      variant: InkButtonVariant.PRIMARY,
      available: !this.busy && ready,
      fill: true,
      controlId: buttonId,
      onTap: () => action()
    })
  }

  // Actions

  private problem(): PasswordProblem {
    return newPasswordProblem(this.password, this.repeat, this.score);
  }

  private strengthColor(): string {
    if (this.score >= 3) {
      return this.c().success;
    }
    return this.score === 2 ? this.c().warning : this.c().danger;
  }

  private setUp(): void {
    this.busy = true;
    this.error = '';
    EncryptionCenter.setUp(this.password, this.makeCode).then((code: string | null) => {
      this.busy = false;
      if (code !== null) {
        this.code = code;
        this.step = 'code';
      } else {
        this.onDone(true);
      }
    }).catch((e: Error) => this.failed('setUpEncryption', e));
  }

  private unlock(password: string): void {
    this.busy = true;
    this.error = '';
    EncryptionCenter.unlock(password).then(() => {
      this.busy = false;
      this.onDone(true);
    }).catch((e: Error) => this.failed('unlockEncryption', e));
  }

  /** Asks for the fingerprint or face; Cancel or a failure leaves the password field. */
  private useBiometrics(): void {
    if (this.busy || !this.bio.button) {
      return;
    }
    this.busy = true;
    this.error = '';
    EncryptionCenter.unlockWithBiometrics().then((result: BiometricUnlockResult) => {
      this.busy = false;
      const done = this.bio.apply(result);
      this.showBio();
      if (done) {
        this.onDone(true);
      }
    }).catch((e: Error) => {
      this.busy = false;
      this.bio.apply('failed');
      this.showBio();
      hilog.warn(0x0000, 'Inkstead', 'encryption: biometric unlock failed: %{public}s', e.message);
    });
  }

  private showBio(): void {
    this.bioButton = this.bio.button;
    this.bioNotice = this.bio.notice;
  }

  private recover(): void {
    this.busy = true;
    this.error = '';
    EncryptionCenter.recover(this.recoveryCode, this.password).then(() => {
      this.busy = false;
      this.onDone(true);
    }).catch((e: Error) => this.failed('recoverEncryption', e));
  }

  private change(): void {
    this.busy = true;
    this.error = '';
    EncryptionCenter.changePassword(this.current, this.password).then(() => {
      this.busy = false;
      this.onDone(true);
    }).catch((e: Error) => this.failed('changeEncryptionPassword', e));
  }

  private makeNewCode(): void {
    this.busy = true;
    this.error = '';
    EncryptionCenter.newRecoveryCode().then((code: string) => {
      this.busy = false;
      this.code = code;
      this.step = 'code';
    }).catch((e: Error) => this.failed('newEncryptionRecoveryCode', e));
  }

  private failed(call: string, e: Error): void {
    this.busy = false;
    // Never log what was typed; the core's messages don't contain it.
    hilog.warn(0x0000, 'Inkstead', 'encryption: %{public}s failed: %{public}s', call, e.message);
    this.error = encryptionErrorText(e.message);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

function edgesAll(horizontal: number, vertical: number): Padding {
  const p: Padding = { left: horizontal, right: horizontal, top: vertical, bottom: vertical };
  return p;
}
