// SPDX-License-Identifier: GPL-3.0-or-later

import { BusinessError } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText, joinInkLibrary, recoverInkLibrary } from '../core/CoreBridge';
import { SyncCenter } from '../core/SyncCenter';
import { isPairingPayload, PLATFORM, serverAddress } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CloudJoinCard } from './TransportViews';

// A new device joins a library: by scanning the QR code of a device that already syncs or by
// typing its code (SYN-06), through the cloud folder the other device syncs with (SYN-29), or
// with the recovery code when no other device is left (SYN-08).

/** A labelled text field in the style of the settings cards. */
@Component
struct SyncField {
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

/** "Pair with your other tablet": scan or type the code, then the library comes over. */
@Component
export struct JoinView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State code: string = '';
  @State server: string = '';
  @State deviceName: string = SyncCenter.deviceName();
  @State busy: boolean = false;
  @State failure: string = '';
  /** Called once the new library is the app's library. */
  onJoined: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.scan, iconSize: 32, color: this.c().accent })
      Text($r('app.string.join_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Text($r('app.string.join_body'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)

      Column({ space: Spacing.s3 }) {
        this.step(1, $r('app.string.join_step1'))
        this.step(2, $r('app.string.join_step2'))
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
        SyncField({
          label: $r('app.string.join_code_placeholder'),
          value: this.code,
          fieldId: 'joinCode',
          monospace: true,
          onValue: (v: string) => {
            this.code = v;
          }
        })
        if (!isPairingPayload(this.code)) {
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
        }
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
        .enabled(!this.busy && this.code.trim().length > 0 && this.deviceName.trim().length > 0)
        .onClick(() => this.join(this.code))
        .id('joinPair')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      // SYN-29: no server, the other tablet syncs through Dropbox or Google Drive.
      CloudJoinCard({ deviceName: this.deviceName })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  step(n: number, label: Resource) {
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
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
    }
    .width('100%')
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

  private join(offer: string): void {
    if (this.busy || offer.trim().length === 0) {
      return;
    }
    this.busy = true;
    this.failure = '';
    const server = isPairingPayload(offer) ? '' : serverAddress(this.server);
    joinInkLibrary(getContext(this), offer, server, this.deviceName.trim(), PLATFORM).then(() => {
      this.busy = false;
      SyncCenter.restart(getContext(this));
      this.toast($r('app.string.join_done'));
      this.onJoined();
    }).catch((e: Error) => {
      this.busy = false;
      this.failure = errorText(e);
      hilog.error(0x0000, 'Inkstead', 'join failed: %{public}s', this.failure);
    });
  }

  private toast(message: ResourceStr): void {
    try {
      promptAction.showToast({ message: message, duration: 2500 });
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
          promptAction.showToast({ message: $r('app.string.recover_done'), duration: 2500 });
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
