// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText, isPairingWord, PendingJoin, recoverInkLibrary, startInkJoin } from '../core/CoreBridge';
import { CloudAuth } from '../core/CloudAuth';
import { SyncCenter } from '../core/SyncCenter';
import { isPairingPayload, joinedWords, PLATFORM, serverAddress, typeWord } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { ConfirmCode } from './SyncPanels';
import { CloudJoinCard } from './TransportViews';
import { aiTextMenu } from '../ai/AiTextMenu';

// A new device joins a library: by scanning the QR code of a device that already syncs or by
// typing its code (SYN-06), through the cloud folder the other device syncs with (SYN-29), or
// with the recovery code when no other device is left (SYN-08).

/** A labelled text field in the style of the settings cards. */
@Component
export struct SyncField {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop label: ResourceStr = '';
  @Prop placeholder: ResourceStr = '';
  @Prop value: string = '';
  @Prop fieldId: string = '';
  @Prop monospace: boolean = false;
  @Prop inputType: InputType = InputType.Normal;
  onValue: (value: string) => void = () => {
  };

  build() {
    Column({ space: Spacing.s1 }) {
      Text(this.label)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      TextInput({ text: this.value, placeholder: this.placeholder })
        .editMenuOptions(aiTextMenu())
        .type(this.inputType)
        .height(Size.hitTarget + 4)
        .fontSize(TypeSize.body)
        .fontFamily(this.monospace ? 'monospace' : 'HarmonyOS Sans')
        .fontColor(this.c().onSurface)
        .placeholderColor(this.c().onSurfaceMuted)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(Radius.m)
        .onChange((v: string) => this.onValue(v))
        .id(this.fieldId)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * "Pair with your other tablet": scan or type the code; then both screens show the same six
 * digits until the other tablet taps Add (SYN-06 step 7), and the library comes over.
 */
@Component
export struct JoinView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.cloudAuthVersion') @Watch('cloudJoinStarted') cloudAuthVersion: number = 0;
  @State code: string = '';
  /** The six words, typed into numbered fields (SYN-06 step 10). */
  @State words: string[] = ['', '', '', '', '', ''];
  @State server: string = '';
  @State deviceName: string = SyncCenter.deviceName();
  @State busy: boolean = false;
  @State failure: string = '';
  /** The code to check against the other device; '' until this device's keys are sent. */
  @State confirmCode: string = '';
  /** Called once the new library is the app's library. */
  onJoined: () => void = () => {
  };
  private pending: PendingJoin | undefined = undefined;
  /** Bumped by Cancel, so the answer of a cancelled join is ignored. */
  private run: number = 0;

  aboutToDisappear(): void {
    this.cancel();
  }

  build() {
    Column() {
      if (this.confirmCode.length > 0) {
        this.checkCode()
      } else {
        this.form()
      }
    }
    .width('100%')
  }

  /** "Check the code" while the other device decides. */
  @Builder
  checkCode() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.device, iconSize: 32, color: this.c().accent })
      Text($r('app.string.join_check_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Column({ space: Spacing.s4 }) {
        ConfirmCode({ code: this.confirmCode })
        Text($r('app.string.join_check_body'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().onSurface)
        Row({ space: Spacing.s2 }) {
          LoadingProgress().width(24).height(24).color(this.c().accent)
          Text($r('app.string.join_waiting'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
        }
        .width('100%')
        Button($r('app.string.cancel'))
          .fontColor(this.c().accent)
          .backgroundColor(this.c().accentContainer)
          .height(Size.hitTarget)
          .width('100%')
          .onClick(() => this.cancel())
          .id('joinCancel')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  form() {
    Column({ space: Spacing.s4 }) {
      // Flow 7, the join board: "Set up this tablet", then the steps, which tick as they happen.
      Text($r('app.string.join_eyebrow'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().onSurfaceMuted)
      Text($r('app.string.join_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Text($r('app.string.join_body'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)

      Column({ space: Spacing.s3 }) {
        this.step(1, $r('app.string.join_step1'), $r('app.string.join_step2'), true)
        this.step(2, $r('app.string.join_step_point'), $r('app.string.join_step_point_body'), this.busy)
        this.step(3, $r('app.string.join_step3'), $r('app.string.join_step3_body'), false)
        Button() {
          Row({ space: Spacing.s2 }) {
            InkIcon({ path: IconPaths.scan, iconSize: 20, color: this.c().onAccent })
            Text($r('app.string.join_scan'))
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
              .fontColor(this.c().onAccent)
          }
        }
        .width('100%')
        .height(Size.hitTarget + 4)
        .backgroundColor(this.c().accent)
        .enabled(!this.busy)
        .onClick(() => this.scan())
        .id('joinScan')
        Text($r('app.string.join_camera_note'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      Column({ space: Spacing.s3 }) {
        Text($r('app.string.join_type'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text($r('app.string.join_words_hint'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().onSurfaceMuted)
        // Numbered in two columns, left to right as the other device shows them.
        Row({ space: Spacing.s2 }) {
          ForEach([0, 1], (column: number) => {
            Column({ space: Spacing.s2 }) {
              ForEach([0, 1, 2], (row: number) => {
                this.wordField(column * 3 + row)
              }, (row: number) => `${column}-${row}`)
            }
            .layoutWeight(1)
          }, (column: number) => `${column}`)
        }
        .width('100%')
        .direction(Direction.Ltr)
        SyncField({
          label: $r('app.string.join_server_label'),
          placeholder: $r('app.string.sync_server_placeholder'),
          value: this.server,
          fieldId: 'joinServer',
          inputType: InputType.URL,
          onValue: (v: string) => {
            this.server = v;
          }
        })
        SyncField({
          label: $r('app.string.sync_device_name_label'),
          value: this.deviceName,
          fieldId: 'joinName',
          onValue: (v: string) => {
            this.deviceName = v;
          }
        })
        Text($r('app.string.join_replaces'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        if (this.failure.length > 0) {
          Text($r('app.string.join_failed', this.failure))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
        }
        Button() {
          if (this.busy) {
            Row({ space: Spacing.s2 }) {
              LoadingProgress().width(24).height(24).color(this.c().onAccent)
              Text($r('app.string.join_working')).fontColor(this.c().onAccent).fontSize(TypeSize.callout)
            }
          } else {
            Text($r('app.string.join_button'))
              .fontColor(this.c().onAccent)
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
          }
        }
        .width('100%')
        .height(Size.hitTarget + 4)
        .backgroundColor(this.c().accent)
        .enabled(!this.busy && this.wordsReady() && serverAddress(this.server).length > 0 &&
          this.deviceName.trim().length > 0)
        .onClick(() => this.join(joinedWords(this.words)))
        .id('joinPair')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      // SYN-29: no server, the other tablet syncs through OneDrive, Dropbox or Google Drive.
      CloudJoinCard({ deviceName: this.deviceName })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  step(n: number, label: Resource, detail: Resource, done: boolean) {
    Row({ space: Spacing.s3 }) {
      Stack() {
        if (done) {
          InkIcon({ path: IconPaths.check, iconSize: 14, color: this.c().onAccent })
        } else {
          Text(`${n}`)
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onAccentContainer)
        }
      }
      .width(24)
      .height(24)
      .borderRadius(12)
      .backgroundColor(done ? this.c().accent : this.c().accentContainer)
      Column({ space: 2 }) {
        Text(label)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onSurface)
        Text(detail)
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

  /** One numbered word; pasting several words fills the next fields too. */
  @Builder
  wordField(index: number) {
    Row({ space: Spacing.s2 }) {
      Text(`${index + 1}`)
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .width(14)
        .textAlign(TextAlign.End)
        .accessibilityLevel('no')
      TextInput({ text: this.words[index], placeholder: $r('app.string.join_word_label', index + 1) })
        .editMenuOptions(aiTextMenu())
        .layoutWeight(1)
        .height(Size.hitTarget + 4)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .placeholderColor(this.c().onSurfaceMuted)
        .backgroundColor(Color.Transparent)
        .enterKeyType(EnterKeyType.Next)
        .onChange((v: string) => {
          this.words = typeWord(this.words, index, v);
        })
        .id(`joinWord${index + 1}`)
    }
    .width('100%')
    .padding({ left: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceSunken)
    .border({
      width: 1.5,
      color: this.words[index].trim().length > 0 && !isPairingWord(this.words[index]) ? this.c().danger : Color.Transparent
    })
  }

  private wordsReady(): boolean {
    return this.words.every((w: string) => isPairingWord(w));
  }

  /** Scan Kit's own camera screen; it needs no camera permission in the app. */
  private scan(): void {
    const options: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE],
      enableMultiMode: false,
      enableAlbum: false
    };
    try {
      scanBarcode.startScanForResult(getContext(this), options).then((result: scanBarcode.ScanResult) => {
        const value = result.originalValue;
        if (value !== undefined && value.length > 0) {
          this.code = value;
          this.join(value);
        }
      }).catch((err: BusinessError) => {
        // Closing the scanner also ends here; only log it.
        hilog.info(0x0000, 'Inkstead', 'scan ended: %{public}d', err.code);
      });
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'scan failed: %{public}s', errorText(e));
      this.toast($r('app.string.scan_failed'));
    }
  }

  /** Sends this device's keys, shows the code, then waits for the other device's answer. */
  private join(offer: string): void {
    if (this.busy || offer.trim().length === 0) {
      return;
    }
    this.busy = true;
    this.failure = '';
    const run = ++this.run;
    const context = getContext(this);
    const server = isPairingPayload(offer) ? '' : serverAddress(this.server);
    startInkJoin(context, offer, server, this.deviceName.trim(), PLATFORM).then((pending: PendingJoin) => {
      if (run !== this.run) {
        pending.cancel();
        return;
      }
      this.wait(run, context, pending);
    }).catch((e: Error) => this.failed(run, e));
  }

  /** A join through the own cloud got its request in (CloudJoinCard): the same code and wait. */
  cloudJoinStarted(): void {
    if (CloudAuth.phase !== 'joining' || CloudAuth.mode !== 'join' || this.busy) {
      return;
    }
    const pending = CloudAuth.takeJoin();
    if (pending === undefined) {
      return;
    }
    this.busy = true;
    this.failure = '';
    this.wait(++this.run, getContext(this), pending);
  }

  /** Shows the code, then waits for the other device's answer. */
  private wait(run: number, context: common.Context, pending: PendingJoin): void {
    this.pending = pending;
    this.confirmCode = pending.confirmCode();
    pending.finish(context).then(() => {
      // The joined library is the app's library now, even if Cancel came too late.
      this.pending = undefined;
      this.confirmCode = '';
      this.busy = false;
      SyncCenter.restart(context);
      this.toast($r('app.string.join_done'));
      this.onJoined();
    }).catch((e: Error) => this.failed(run, e));
  }

  /** Cancel while the code shows: the core stops waiting and the form comes back. */
  private cancel(): void {
    const pending = this.pending;
    this.run++;
    this.pending = undefined;
    this.confirmCode = '';
    this.busy = false;
    if (pending !== undefined) {
      try {
        pending.cancel();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'join cancel failed: %{public}s', errorText(e));
      }
    }
  }

  private failed(run: number, e: Error): void {
    if (run !== this.run) {
      return;
    }
    this.pending = undefined;
    this.confirmCode = '';
    this.busy = false;
    this.failure = errorText(e);
    hilog.error(0x0000, 'Inkstead', 'join failed: %{public}s', this.failure);
  }

  private toast(message: ResourceStr): void {
    try {
      promptAction.showToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** "I don't have another device": the recovery code and the server bring the library back. */
@Component
export struct RecoverView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State code: string = '';
  @State server: string = '';
  @State deviceName: string = SyncCenter.deviceName();
  @State busy: boolean = false;
  @State failure: string = '';
  onRecovered: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.key, iconSize: 32, color: this.c().accent })
      Text($r('app.string.recover_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Text($r('app.string.recover_body'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)

      Column({ space: Spacing.s3 }) {
        SyncField({
          label: $r('app.string.recover_code_label'),
          placeholder: 'XXXX-XXXX-XXXX-…',
          value: this.code,
          fieldId: 'recoverCode',
          monospace: true,
          onValue: (v: string) => {
            this.code = v;
          }
        })
        SyncField({
          label: $r('app.string.sync_server_label'),
          placeholder: $r('app.string.sync_server_placeholder'),
          value: this.server,
          fieldId: 'recoverServer',
          inputType: InputType.URL,
          onValue: (v: string) => {
            this.server = v;
          }
        })
        SyncField({
          label: $r('app.string.sync_device_name_label'),
          value: this.deviceName,
          fieldId: 'recoverName',
          onValue: (v: string) => {
            this.deviceName = v;
          }
        })
        Text($r('app.string.join_replaces'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        if (this.failure.length > 0) {
          Text($r('app.string.recover_failed', this.failure))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
        }
        Button() {
          if (this.busy) {
            Row({ space: Spacing.s2 }) {
              LoadingProgress().width(24).height(24).color(this.c().onAccent)
              Text($r('app.string.recover_working')).fontColor(this.c().onAccent).fontSize(TypeSize.callout)
            }
          } else {
            Text($r('app.string.recover_button'))
              .fontColor(this.c().onAccent)
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
          }
        }
        .width('100%')
        .height(Size.hitTarget + 4)
        .backgroundColor(this.c().accent)
        .enabled(!this.busy && this.code.trim().length > 0 && this.server.trim().length > 0 &&
          this.deviceName.trim().length > 0)
        .onClick(() => this.recover())
        .id('recoverButton')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(0, 0, 0, Spacing.s4))
  }

  private recover(): void {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.failure = '';
    recoverInkLibrary(getContext(this), this.code, serverAddress(this.server), this.deviceName.trim(), PLATFORM)
      .then(() => {
        this.busy = false;
        SyncCenter.restart(getContext(this));
        try {
          promptAction.showToast({ message: $r('app.string.recover_done'), duration: Motion.toastHold });
        } catch (e) {
          // Toasts are best effort.
        }
        this.onRecovered();
      }).catch((e: Error) => {
        this.busy = false;
        this.failure = errorText(e);
        hilog.error(0x0000, 'Inkstead', 'recover failed: %{public}s', this.failure);
      });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
