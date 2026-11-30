// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from '../design/SheetStyle';
import { addDeviceWay } from './AddDeviceWay';
import { providerName } from '../core/LanModel';
import { bundleManager } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { generateBarcode, scanCore } from '@kit.ScanKit';
import { DeviceInfo, PairingOffer, PairingRequest } from 'libinkstead_ohos.so';
import { DeviceSettings } from '../common/DeviceSettings';
import { edges } from '../common/Format';
import { isolate } from '../common/TextUtil';
import { InkIcon } from '../components/InkIcon';
import { coreVersion, errorText } from '../core/CoreBridge';
import { diagnosticsText, SyncCenter } from '../core/SyncCenter';
import { codeRows, spacedCode, SyncView } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { countdown, relativeTime, stateLabel } from './SyncText';
import { BrandMark } from '../components/FirstRunView';
import { platformLabel } from '../core/SyncModel';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { PrivateGate } from '../encryption/PrivateGate';
import { ringFraction } from './SyncChoice';
import { InkButton, InkButtonVariant } from 'inkdesign';

// The sheets of Sync and devices: the recovery code, "Add a device" with the QR code, and
// diagnostics.

/** Pixels of the generated QR image; it is shown at QR_VP. */
const QR_PX = 600;
const QR_VP = 240;

/** Left-to-right isolate, so codes and digits keep their order in Arabic (SYN-06 edge cases). */
export function ltr(value: string): string {
  return `⁦${value}⁩`;
}

export function copyText(value: string, done: ResourceStr): void {
  try {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      inkToast({ message: done, duration: Motion.toastHold });
    }).catch((err: BusinessError) => {
      hilog.warn(0x0000, 'Inkstead', 'copy failed: %{public}d', err.code);
    });
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'copy failed: %{public}s', errorText(e));
  }
}

/** How long a copied recovery code stays on the clipboard. */
const SECRET_CLIPBOARD_MS = 60000;
let secretClearTimer: number = -1;
let secretWatch: (() => void) | undefined = undefined;

function stopSecretWatch(): void {
  if (secretClearTimer >= 0) {
    clearTimeout(secretClearTimer);
    secretClearTimer = -1;
  }
  const w = secretWatch;
  secretWatch = undefined;
  if (w !== undefined) {
    try {
      pasteboard.getSystemPasteboard().off('update', w);
    } catch (e) {
      // Already off.
    }
  }
}

/**
 * Copies a secret (the recovery code): on this device only (not to other devices' clipboards), and cleared after
 * 60 s unless something else was copied meanwhile (security check, 27 Nov 2026).
 */
export function copySecret(value: string, done: ResourceStr): void {
  stopSecretWatch();
  try {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
    const props = data.getProperty();
    props.shareOption = pasteboard.ShareOption.LOCALDEVICE;
    data.setProperty(props);
    const board = pasteboard.getSystemPasteboard();
    board.setData(data).then(() => {
      inkToast({ message: done, duration: Motion.toastHold });
      // Something else copied after it: leave the clipboard alone.
      const watch = (): void => stopSecretWatch();
      secretWatch = watch;
      try {
        board.on('update', watch);
      } catch (e) {
        secretWatch = undefined;
      }
      secretClearTimer = setTimeout(() => {
        secretClearTimer = -1;
        stopSecretWatch();
        try {
          board.clearDataSync();
        } catch (e) {
          hilog.warn(0x0000, 'Inkstead', 'clipboard clear failed: %{public}s', errorText(e));
        }
      }, SECRET_CLIPBOARD_MS);
    }).catch((err: BusinessError) => {
      hilog.warn(0x0000, 'Inkstead', 'copy failed: %{public}d', err.code);
    });
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'copy failed: %{public}s', errorText(e));
  }
}

/**
 * The recovery code (SYN-08), shown once after sync is turned on and again from Options.
 * "I saved it" closes the sheet.
 */
@Component
export struct RecoveryCodePanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop code: string = '';
  onSaved: () => void = () => {
  };
  /** The person chose not to show it; it shows again from Options. */
  onBack: () => void = () => {
  };

  aboutToAppear(): void {
    // The recent-apps snapshot and screenshots hide the code while it is shown.
    AppLockCenter.showingSecret(true, getContext(this));
  }

  aboutToDisappear(): void {
    AppLockCenter.showingSecret(false, getContext(this));
  }

  build() {
    PrivateGate({ warning: $r('app.string.private_code'), fits: true, onBack: () => this.onBack() }) {
      this.panel()
    }
  }

  @Builder
  panel() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.key, iconSize: 32, color: this.c().accent })
      Text($r('app.string.recovery_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Text($r('app.string.recovery_body'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      // What the code gives away, said plainly (security check, 27 Nov 2026).
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.alert, iconSize: 18, color: this.c().warning })
        Text($r('app.string.recovery_warning'))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .id('recoveryWarning')

      Column({ space: Spacing.s2 }) {
        ForEach(codeRows(this.code, 3), (row: string) => {
          Text(ltr(row))
            .fontSize(TypeSize.headline)
            .fontFamily('monospace')
            .fontColor(this.c().onSurface)
            // Copy goes through the button, which clears the clipboard again.
            .copyOption(CopyOptions.None)
        }, (row: string) => row)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceSunken)
      .id('recoveryCode')

      Row({ space: Spacing.s3 }) {
        InkButton({
          label: $r('app.string.recovery_copy'),
          variant: InkButtonVariant.SECONDARY,
          fill: true,
          controlId: 'recoveryCopy',
          onTap: () => copySecret(this.code, $r('app.string.recovery_copied_clears'))
        })
          .layoutWeight(1)
        InkButton({
          label: $r('app.string.recovery_saved'),
          variant: InkButtonVariant.PRIMARY,
          fill: true,
          controlId: 'recoverySaved',
          onTap: () => this.onSaved()
        })
          .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s6)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** One numbered step of the pairing instructions. */
class Step {
  n: number;
  title: Resource;
  body: Resource;

  constructor(n: number, title: Resource, body: Resource) {
    this.n = n;
    this.title = title;
    this.body = body;
  }
}

// The six words sit on the QR code's white card in every theme.
// ink-content-begin: the QR card: dark on white in every theme so a camera reads it
const WORD_TILE: string = '#EEF2F2';
const WORD_TEXT: string = '#152022';
const WORD_NUMBER: string = '#5B6B6E';
// ink-content-end

const PAIR_STEPS: Step[] = [
  new Step(1, $r('app.string.pair_step1'), $r('app.string.pair_step1_body')),
  new Step(2, $r('app.string.pair_step2'), $r('app.string.pair_step2_body')),
  new Step(3, $r('app.string.pair_step3'), $r('app.string.pair_step3_body'))
];

/** The steps while the six words show instead of the QR code (flow 7 Pair A3). */
const PAIR_STEPS_WORDS: Step[] = [
  PAIR_STEPS[0],
  PAIR_STEPS[1],
  new Step(3, $r('app.string.pair_step3_words'), $r('app.string.pair_step3_words_body'))
];

/**
 * "Add a device" (SYN-06): a QR code, or six words for a tablet without a camera (step 10), valid for
 * five minutes and once. When it runs out, "Get a new code" asks the core for another. When a new
 * device answers, "Add <name>?" shows the code both screens have (step 7); only "Add" sends it
 * the keys, "Don't add" ends the offer.
 *
 * With answersOnly it makes no offer and only asks about the device that is waiting: one that
 * asks through the own cloud folder (SYN-29) while Add a device is closed. The app frame shows it.
 */
@Component
export struct PairingPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.syncVersion') @Watch('checkRequest') syncVersion: number = 0;
  @State qr: image.PixelMap | undefined = undefined;
  @State code: string = '';
  /** The offer's six words; empty without a server (over the LAN only the QR code works). */
  @State words: string[] = [];
  @State showWords: boolean = false;
  @State remainingMs: number = 0;
  @State failure: string = '';
  /** The new device waiting for "Add" or "Don't add". */
  @State request: PairingRequest | undefined = undefined;
  @State answerFailure: string = '';
  /** Name of the device just added, or turned away; '' while the offer is open. */
  @State addedName: string = '';
  @State declinedName: string = '';
  @Prop answersOnly: boolean = false;
  /** A library that syncs only through a cloud folder: the cloud a device joins through ('' = the code). */
  @State cloud: string = '';
  /** "Same Wi-Fi? Scan a code instead" was chosen. */
  @State usesCode: boolean = false;
  onDone: () => void = () => {
  };
  private expiresMs: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    if (this.answersOnly) {
      this.checkRequest();
      return;
    }
    SyncCenter.addDeviceOpen = true;
    // Without a server the code works over the same Wi-Fi only: with only a cloud folder, its steps.
    this.cloud = addDeviceWay(SyncCenter.status().transports);
    if (this.cloud.length > 0) {
      this.checkRequest();
      return;
    }
    this.newOffer();
  }

  aboutToDisappear(): void {
    clearInterval(this.timer);
    if (!this.answersOnly) {
      SyncCenter.addDeviceOpen = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        Text($r('app.string.pair_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)

        if (this.request !== undefined) {
          this.requestCard()
        } else if (this.addedName.length > 0) {
          this.endCard(IconPaths.check, this.c().success, $r('app.string.pair_added_title', isolate(this.addedName)),
            $r('app.string.pair_added_body'), false)
        } else if (this.declinedName.length > 0) {
          this.endCard(IconPaths.close, this.c().onSurfaceMuted,
            $r('app.string.pair_declined', isolate(this.declinedName)),
            this.answersOnly ? $r('app.string.pair_not_added_body') : $r('app.string.pair_declined_body'),
            !this.answersOnly)
        } else if (!this.answersOnly && this.cloud.length > 0 && !this.usesCode) {
          this.cloudBody()
        } else if (!this.answersOnly) {
          this.offerBody()
        }

        InkButton({
          label: $r('app.string.done'),
          variant: InkButtonVariant.SECONDARY,
          fill: true,
          controlId: 'pairDone',
          onTap: () => this.onDone()
        })
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s6)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }

  /**
   * Through your own cloud (design/sync.md, provisional): the provider named, three steps, and the
   * code as a choice for the same Wi-Fi. The new device's request comes in here (checkRequest).
   */
  @Builder
  cloudBody() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.sync_add_cloud_title', providerName(this.cloud)))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .id('addDeviceCloudTitle')
      Text($r('app.string.sync_add_cloud_line', providerName(this.cloud)))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      this.cloudStep(1, $r('app.string.sync_add_cloud_step1', providerName(this.cloud)),
        $r('app.string.sync_add_cloud_step1_body'))
      this.cloudStep(2, $r('app.string.sync_add_cloud_step2'),
        $r('app.string.sync_add_cloud_step2_body', providerName(this.cloud)))
      this.cloudStep(3, $r('app.string.sync_add_cloud_step3'), $r('app.string.sync_add_cloud_step3_body'))
      InkButton({
        label: $r('app.string.sync_add_cloud_same_wifi'),
        variant: InkButtonVariant.QUIET,
        controlId: 'addDeviceSameWifi',
        onTap: () => {
          this.usesCode = true;
          this.newOffer();
        }
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  cloudStep(n: number, title: Resource, body: Resource) {
    Row({ space: Spacing.s3 }) {
      Text(`${n}`)
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().onAccentContainer)
        .textAlign(TextAlign.Center)
        .width(24)
        .height(24)
        .borderRadius(12)
        .backgroundColor(this.c().accentContainer)
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onSurface)
        Text(body)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .accessibilityGroup(true)
  }

  /**
   * Flow 7, Pair A1: the QR code with the mark in its middle and the countdown ring beside the
   * heading and the three steps; side by side where there is room.
   */
  @Builder
  offerBody() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.Center }) {
      Column({ space: Spacing.s3 }) {
        this.codeColumn()
      }
      .constraintSize({ minWidth: 280 })
      .flexGrow(1)
      .flexBasis(0)
      .padding(Spacing.s2)
      Column({ space: Spacing.s3 }) {
        Text($r('app.string.pair_scan_body'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text($r('app.string.pair_scan_sub'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().onSurfaceMuted)
        ForEach(this.showWords ? PAIR_STEPS_WORDS : PAIR_STEPS, (step: Step) => {
          Row({ space: Spacing.s3 }) {
            Text(`${step.n}`)
              .fontSize(TypeSize.footnote)
              .fontWeight(FontWeights.callout)
              .fontColor(this.c().onAccentContainer)
              .textAlign(TextAlign.Center)
              .width(24)
              .height(24)
              .borderRadius(12)
              .backgroundColor(this.c().accentContainer)
            Column({ space: 2 }) {
              Text(step.title)
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.callout)
                .fontColor(this.c().onSurface)
              Text(step.body)
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .accessibilityGroup(true)
        }, (step: Step) => `${step.n}-${this.showWords}`)
      }
      .constraintSize({ minWidth: 280 })
      .flexGrow(1)
      .flexBasis(0)
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s2)
    }
    .width('100%')
  }

  /** Flow 7 Pair A3: the six words, numbered in two columns, always left to right. */
  @Builder
  wordsGrid() {
    Row({ space: Spacing.s2 }) {
      ForEach([0, 1], (column: number) => {
        Column({ space: Spacing.s2 }) {
          ForEach([0, 1, 2], (row: number) => {
            Row({ space: Spacing.s2 }) {
              Text(`${column * 3 + row + 1}`)
                .fontSize(TypeSize.caption)
                .fontColor(WORD_NUMBER)
                .width(14)
                .textAlign(TextAlign.End)
              Text(this.words[column * 3 + row] ?? '')
                .fontSize(TypeSize.headline)
                .fontWeight(FontWeights.headline)
                .fontColor(WORD_TEXT)
                .maxLines(1)
            }
            .width('100%')
            .height(52)
            .padding({ left: Spacing.s2, right: Spacing.s2 })
            .borderRadius(Radius.m)
            .backgroundColor(WORD_TILE)
          }, (row: number) => `${column}-${row}`)
        }
        .layoutWeight(1)
      }, (column: number) => `${column}`)
    }
    .width(QR_VP)
    .direction(Direction.Ltr)
    .accessibilityGroup(true)
    .accessibilityText($r('app.string.pair_words_description',
      this.words.map((w: string, i: number) => `${i + 1} ${w}`).join(', ')))
    .id('pairWords')
  }

  /** The QR code on white with the mark (or the six words), and the ring with "Works once…". */
  @Builder
  codeColumn() {
    Stack() {
      if (this.failure.length > 0) {
        Text($r('app.string.pair_failed', this.failure))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .padding(Spacing.s4)
          .textAlign(TextAlign.Center)
      } else if (this.expired()) {
        Column({ space: Spacing.s3 }) {
          Text($r('app.string.pair_expired'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .textAlign(TextAlign.Center)
          this.newCodeButton()
        }
        .padding(Spacing.s4)
      } else if (this.showWords && this.words.length > 0) {
        this.wordsGrid()
      } else if (this.qr !== undefined) {
        Image(this.qr as image.PixelMap)
          .width(QR_VP)
          .height(QR_VP)
          .interpolation(ImageInterpolation.None)
          .accessibilityText($r('app.string.pair_qr_label'))
          .id('pairQr')
        // The mark in the middle; error correction H keeps the code readable under it.
        Column() {
          BrandMark({ markHeight: 30 })
        }
        .width(QR_VP * 0.2)
        .height(QR_VP * 0.2)
        .justifyContent(FlexAlign.Center)
        .borderRadius(Radius.s)
        .backgroundColor('#FFFFFF') // ink-content: the QR card: dark on white in every theme so a camera reads it
        .accessibilityLevel('no')
      } else {
        LoadingProgress().width(48).height(48).color(this.c().accent)
      }
    }
    .width(QR_VP + Spacing.s8)
    .height(QR_VP + Spacing.s8)
    .borderRadius(Radius.l)
    // A QR code needs dark on light in every theme.
    .backgroundColor('#FFFFFF') // ink-content: the QR card: dark on white in every theme so a camera reads it
    .border({ width: 1, color: this.c().outline })
    .alignSelf(ItemAlign.Center)

    if (!this.expired() && this.failure.length === 0 && this.code.length > 0) {
      Row({ space: Spacing.s2 }) {
        Stack() {
          Progress({ value: ringFraction(this.remainingMs) * 100, total: 100, type: ProgressType.Ring })
            .width(40)
            .height(40)
            .color(this.c().accent)
            .style({ strokeWidth: 3 })
          Text(ltr(countdown(this.remainingMs)))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurface)
        }
        Text(this.request !== undefined ? $r('app.string.pair_expires', countdown(this.remainingMs)) :
          (this.showWords ? $r('app.string.pair_works_once_words') : $r('app.string.pair_works_once')))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
      }
      .width('100%')
      .accessibilityGroup(true)
      .id('pairCountdown')
      if (this.request === undefined && this.words.length > 0) {
        if (this.showWords) {
          Column({ space: Spacing.s1 }) {
            Text($r('app.string.pair_words_note'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurface)
              .textAlign(TextAlign.Center)
            Text($r('app.string.pair_words_server', ltr(SyncCenter.status().server)))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .textAlign(TextAlign.Center)
              .copyOption(CopyOptions.LocalDevice)
              .id('pairWordsServer')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding(Spacing.s3)
          .borderRadius(Radius.m)
          .backgroundColor(this.c().surfaceSunken)
        }
        InkButton({
          label: this.showWords ? $r('app.string.pair_show_qr') : $r('app.string.pair_cant_scan'),
          variant: InkButtonVariant.QUIET,
          controlId: 'pairToggle',
          onTap: () => {
            this.showWords = !this.showWords;
          }
        })
          .alignSelf(ItemAlign.Center)
      }
    }
  }

  /** Pair A2: what happened so far, ticked, and what waits for the user. */
  @Builder
  checkLine(text: ResourceStr, done: boolean) {
    Row({ space: Spacing.s2 }) {
      Stack() {
        if (done) {
          InkIcon({ path: IconPaths.check, iconSize: 12, color: this.c().success })
        }
      }
      .width(18)
      .height(18)
      .borderRadius(9)
      .backgroundColor(done ? this.c().successContainer : this.c().accentContainer)
      Text(text)
        .fontSize(TypeSize.subhead)
        .fontColor(done ? this.c().onSurface : this.c().accent)
    }
    .accessibilityGroup(true)
  }

  /**
   * Flow 7, Pair A2: when a device asks, the request beside the code: what happened so far, the
   * device, the six digits to compare, Add and Not mine, and what Add means.
   */
  @Builder
  requestCard() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      if (!this.answersOnly) {
        Column({ space: Spacing.s3 }) {
          this.codeColumn()
        }
        .constraintSize({ minWidth: 280 })
        .flexGrow(1)
        .flexBasis(0)
        .padding(Spacing.s2)
      }
      Column({ space: Spacing.s3 }) {
        if (!this.answersOnly) {
          this.checkLine($r('app.string.pair_code_shown'), true)
          this.checkLine(this.showWords ? $r('app.string.pair_typed_words', isolate(this.requestName())) :
            $r('app.string.pair_scanned', isolate(this.requestName())), true)
          this.checkLine($r('app.string.pair_waiting_confirm'), false)
        }
        Column({ space: Spacing.s3 }) {
          Row({ space: Spacing.s3 }) {
            InkIcon({ path: IconPaths.device, color: this.c().onSurfaceMuted })
            Column({ space: 2 }) {
              Text($r('app.string.pair_request_title', isolate(this.requestName())))
                .fontSize(TypeSize.headline)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurface)
                .id('pairRequestTitle')
              Text(`${platformLabel(this.request === undefined ? '' : this.request.platform)}`)
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .accessibilityGroup(true)
          Text($r('app.string.pair_request_body', isolate(this.requestName())))
            .fontSize(TypeSize.callout)
            .fontColor(this.c().onSurfaceMuted)
          ConfirmCode({ code: this.requestCode() })
          if (this.answerFailure.length > 0) {
            Text($r('app.string.pair_answer_failed', this.answerFailure))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().danger)
          }
          Row({ space: Spacing.s3 }) {
            InkButton({
              label: $r('app.string.pair_add', isolate(this.requestName())),
              variant: InkButtonVariant.PRIMARY,
              fill: true,
              controlId: 'pairAdd',
              onTap: () => this.answer(true)
            })
              .layoutWeight(1)
            InkButton({
              label: $r('app.string.pair_dont_add'),
              variant: InkButtonVariant.SECONDARY,
              controlId: 'pairDontAdd',
              onTap: () => this.answer(false)
            })
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(Spacing.s4)
        .borderRadius(Radius.l)
        .border({ width: 2, color: this.c().accent, radius: Radius.l })
        .backgroundColor(this.c().surfaceRaised)
        Text($r('app.string.pair_request_note'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .constraintSize({ minWidth: 280 })
      .flexGrow(1)
      .flexBasis(0)
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s2)
    }
    .width('100%')
  }

  /** The device was added, or turned away (then with "Get a new code"). */
  @Builder
  endCard(icon: string, color: string, title: Resource, body: Resource, offerNew: boolean) {
    Column({ space: Spacing.s3 }) {
      InkIcon({ path: icon, iconSize: 32, color: color })
      Text(title)
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .id('pairResult')
      Text(body)
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      if (offerNew) {
        this.newCodeButton()
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  newCodeButton() {
    InkButton({
      label: $r('app.string.pair_new_code'),
      variant: InkButtonVariant.PRIMARY,
      controlId: 'pairNewCode',
      onTap: () => this.newOffer()
    })
  }

  /** A new device answered, or went away: the core says so with a status change. */
  checkRequest(): void {
    if (this.addedName.length > 0 || this.declinedName.length > 0 ||
      (this.code.length === 0 && !this.answersOnly && this.cloud.length === 0)) {
      return;
    }
    const r = SyncCenter.pairingRequest();
    if (r === undefined) {
      this.request = undefined;
      if (this.answersOnly) {
        // The device gave up, or its time ran out, before anyone answered.
        this.onDone();
      }
    } else if (this.request === undefined || this.request.confirmCode !== r.confirmCode) {
      this.request = r;
      this.answerFailure = '';
    }
  }

  private requestName(): string {
    return this.request === undefined ? '' : this.request.deviceName;
  }

  private requestCode(): string {
    return this.request === undefined ? '' : this.request.confirmCode;
  }

  private answer(accept: boolean): void {
    const name = this.requestName();
    this.answerFailure = '';
    try {
      if (!SyncCenter.answerPairing(accept, getContext(this))) {
        // Locked meanwhile: nothing was answered.
        return;
      }
    } catch (e) {
      this.answerFailure = errorText(e);
      hilog.error(0x0000, 'Inkstead', 'pairing answer failed: %{public}s', this.answerFailure);
      return;
    }
    clearInterval(this.timer);
    this.request = undefined;
    if (accept) {
      this.addedName = name;
    } else {
      this.declinedName = name;
    }
  }

  private expired(): boolean {
    return this.code.length > 0 && this.remainingMs <= 0;
  }

  private newOffer(): void {
    clearInterval(this.timer);
    this.failure = '';
    this.qr = undefined;
    this.request = undefined;
    this.answerFailure = '';
    this.addedName = '';
    this.declinedName = '';
    this.code = '';
    this.words = [];
    this.showWords = false;
    const lib = SyncCenter.library();
    if (lib === undefined) {
      return;
    }
    let offer: PairingOffer;
    try {
      offer = lib.pairingOffer();
    } catch (e) {
      this.failure = errorText(e);
      return;
    }
    this.code = offer.code;
    // An older core has no words; then only the QR code shows.
    this.words = offer.words ?? [];
    this.expiresMs = Number(offer.expiresMs);
    this.tick();
    this.timer = setInterval(() => this.tick(), 1000);
    const options: generateBarcode.CreateOptions = {
      scanType: scanCore.ScanType.QR_CODE,
      width: QR_PX,
      height: QR_PX,
      margin: 1,
      // H: the mark in the middle covers a few modules.
      level: generateBarcode.ErrorCorrectionLevel.LEVEL_H
    };
    generateBarcode.createBarcode(offer.qrPayload, options).then((pixels: image.PixelMap) => {
      this.qr = pixels;
    }).catch((err: BusinessError) => {
      hilog.error(0x0000, 'Inkstead', 'QR code failed: %{public}d %{public}s', err.code, err.message);
      this.failure = err.message;
    });
  }

  private tick(): void {
    this.remainingMs = Math.max(0, this.expiresMs - Date.now());
    if (this.remainingMs <= 0) {
      clearInterval(this.timer);
    }
    // The observer tells about a request too; this also catches one that came without a change.
    this.checkRequest();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The six-digit confirmation code (SYN-06 step 7), large and left to right in every language. */
@Component
export struct ConfirmCode {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop code: string = '';

  build() {
    Text(ltr(spacedCode(this.code)))
      .fontSize(TypeSize.largeTitle)
      .fontWeight(FontWeights.title)
      .fontFamily('monospace')
      .fontColor(this.c().onSurface)
      .letterSpacing(2)
      .textAlign(TextAlign.Center)
      .width('100%')
      .padding(Spacing.s4)
      .borderRadius(Radius.m)
      .backgroundColor(this.c().accentContainer)
      .id('pairConfirmCode')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

function readAppVersion(): string {
  try {
    return bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
  } catch (e) {
    return '';
  }
}

/**
 * Diagnostics (SYN-12): state, server, what is waiting, the last error, a connection test and
 * "Copy diagnostics", which holds only times, states and counts.
 */
@Component
export struct DiagnosticsPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.syncVersion') @Watch('reload') syncVersion: number = 0;
  @State view: SyncView = new SyncView();
  @State devices: DeviceInfo[] = [];
  @State testing: boolean = false;
  private core: string = coreVersion().value;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.view = SyncCenter.status();
    this.devices = SyncCenter.devices();
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        Text($r('app.string.diag_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
        Column() {
          this.row($r('app.string.diag_state'), stateLabel(this.view.state))
          Divider().color(this.c().outline)
          this.row($r('app.string.sync_server_row'), this.view.server.length > 0 ? ltr(this.view.server) : '-')
          Divider().color(this.c().outline)
          this.row($r('app.string.sync_waiting_row'), this.view.pending > 0 ?
            $r('app.plural.sync_pending', this.view.pending, this.view.pending) : $r('app.string.sync_nothing'))
          Divider().color(this.c().outline)
          this.row($r('app.string.diag_last_synced'), this.view.lastSyncedMs > 0 ?
            relativeTime(this.view.lastSyncedMs) : $r('app.string.sync_never_synced'))
          Divider().color(this.c().outline)
          this.row($r('app.string.sync_your_devices'),
            $r('app.plural.sync_devices', this.view.deviceCount, this.view.deviceCount))
          Divider().color(this.c().outline)
          this.row($r('app.string.diag_core'), ltr(this.core))
          Divider().color(this.c().outline)
          this.row($r('app.string.diag_device_id'), ltr(DeviceSettings.deviceId().substring(0, 8)))
          if (this.view.message.length > 0) {
            Divider().color(this.c().outline)
            Column({ space: Spacing.s1 }) {
              Text($r('app.string.diag_message'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
              // The core's messages are in English.
              Text(this.view.message)
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().danger)
                .direction(Direction.Ltr)
                .copyOption(CopyOptions.LocalDevice)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
          }
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)

        Row({ space: Spacing.s3 }) {
          // While the test runs the button says so and waits, as on Android.
          InkButton({
            label: this.testing ? $r('app.string.diag_testing') : $r('app.string.diag_test'),
            variant: InkButtonVariant.SECONDARY,
            available: !this.testing && this.view.isOn(),
            fill: true,
            controlId: 'diagTest',
            onTap: () => this.test()
          })
            .layoutWeight(1)
          InkButton({
            label: $r('app.string.diag_copy'),
            variant: InkButtonVariant.SECONDARY,
            fill: true,
            controlId: 'diagCopy',
            onTap: () => copyText(diagnosticsText(this.view, this.devices, this.core, readAppVersion()),
              $r('app.string.diag_copied'))
          })
            .layoutWeight(1)
        }
        .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s6)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }

  @Builder
  row(label: Resource, value: ResourceStr) {
    Row({ space: Spacing.s3 }) {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(value)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '60%' })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  /** Asks the core to sync now and shows what the status is a few seconds later. */
  private test(): void {
    this.testing = true;
    SyncCenter.syncNow();
    setTimeout(() => {
      this.testing = false;
      this.reload();
    }, 3000);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
