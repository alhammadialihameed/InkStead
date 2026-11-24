// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LanPeer } from 'libinkstead_ohos.so';
import { DeviceSettings } from '../common/DeviceSettings';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { CloudAuth } from '../core/CloudAuth';
import { errorText, hasNativeCloudJoin, hasNativeSync, hasNativeWebdavJoin } from '../core/CoreBridge';
import { CloudOption, cloudOptions, providerName } from '../core/LanModel';
import { SyncCenter } from '../core/SyncCenter';
import { SyncView } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { transportIcon, transportLabel } from './SyncText';
import { inkDialog } from '../design/SheetStyle';
import { InkLoader } from '../design/Motion';
import { WebDavSignIn } from '../backup/WebDavSignIn';
import { InkSwitch } from 'inkdesign';

/** The WebDAV way (SYN-19) in the rows that take a CloudOption; it needs no client id. */
function webdavOption(): CloudOption {
  return new CloudOption('webdav', 'WebDAV', '');
}

// LAN sync (SYN-09), your own cloud (SYN-29) and folder sync over WebDAV or Nextcloud (SYN-19)
// in Sync and devices: the transports in use, the "Same Wi-Fi" switch with the devices nearby,
// the clouds and the WebDAV server to add or disconnect, the sign-in progress, and joining a
// library through a cloud or a WebDAV server on a new device.

/** The transports in use right now as small labels; nothing when there are none. */
@Component
export struct TransportChips {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop transports: string[] = [];
  @Prop small: boolean = false;

  build() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.transports, (t: string) => {
        Row({ space: 4 }) {
          InkIcon({ path: transportIcon(t), iconSize: this.small ? 12 : 14, color: this.c().onAccentContainer })
          Text(transportLabel(t))
            .fontSize(this.small ? TypeSize.caption : TypeSize.footnote)
            .fontColor(this.c().onAccentContainer)
            .maxLines(1)
        }
        .padding(edges(Spacing.s2, Spacing.s2, 2, 2))
        .margin({ right: Spacing.s1, top: 2, bottom: 2 })
        .borderRadius(Radius.s)
        .backgroundColor(this.c().accentContainer)
      }, (t: string) => t)
    }
    .width('100%')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * Where a sign-in stands, for one mode ('connect' or 'join'): waiting for the browser with
 * Cancel, connecting, or what went wrong. Empty while idle or busy with the other mode.
 */
@Component
export struct CloudAuthStatus {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.cloudAuthVersion') @Watch('read') authVersion: number = 0;
  @Prop mode: string = 'connect';
  @State phase: string = 'idle';
  @State authMode: string = '';
  @State error: string = '';
  @State provider: string = '';

  aboutToAppear(): void {
    this.read();
  }

  read(): void {
    this.phase = CloudAuth.phase;
    this.authMode = CloudAuth.mode;
    this.error = CloudAuth.error;
    this.provider = providerName(CloudAuth.provider);
  }

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.authMode === this.mode && this.phase === 'browser') {
        Text($r('app.string.cloud_waiting', this.provider))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
        Button($r('app.string.cancel'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .backgroundColor(this.c().accentContainer)
          .height(Size.hitTarget - 8)
          .onClick(() => CloudAuth.cancel())
          .id(`cloudCancel-${this.mode}`)
      } else if (this.authMode === this.mode && this.phase === 'finishing') {
        Row({ space: Spacing.s2 }) {
          InkLoader({ loaderSize: 24, markColor: this.c().accent })
          Text(this.mode === 'join' ? $r('app.string.join_cloud_approve') :
            $r('app.string.cloud_finishing', this.provider))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
        }
        .width('100%')
      } else if (this.authMode === this.mode && this.phase === 'failed') {
        Text($r('app.string.cloud_failed', this.error))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Starts a sign-in; a failure to start shows as a toast. */
export function startCloudSignIn(context: common.UIAbilityContext, option: CloudOption, mode: string,
  deviceName: string): void {
  CloudAuth.acknowledge();
  try {
    if (mode === 'join') {
      CloudAuth.join(context, option, deviceName);
    } else {
      CloudAuth.connect(context, option);
    }
  } catch (e) {
    hilog.error(0x0000, 'Inkstead', 'cloud: sign-in did not start: %{public}s', errorText(e));
    try {
      promptAction.showToast({ message: $r('app.string.cloud_failed', errorText(e)), duration: Motion.toastHold });
    } catch (err) {
      // Toasts are best effort.
    }
  }
}

/**
 * With sync on: the transports in use, "Sync over the same Wi-Fi" with the devices nearby, and
 * each cloud with Add or Disconnect.
 */
@Component
export struct TransportsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.syncVersion') @Watch('reload') syncVersion: number = 0;
  @StorageProp('inkstead.cloudAuthVersion') @Watch('reload') authVersion: number = 0;
  @State view: SyncView = new SyncView();
  @State peers: LanPeer[] = [];
  @State lanOn: boolean = DeviceSettings.lanEnabled();
  @State hasLan: boolean = false;
  @State hasCloud: boolean = false;
  @State authBusy: boolean = false;
  @State hasWebdav: boolean = false;
  @State webdavOpen: boolean = false;
  @State webdavLine: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.view = SyncCenter.status();
    this.hasLan = SyncCenter.hasLan();
    this.hasCloud = SyncCenter.hasCloud();
    this.lanOn = DeviceSettings.lanEnabled();
    this.peers = this.lanOn ? SyncCenter.lanPeers() : [];
    this.authBusy = CloudAuth.busy();
    this.hasWebdav = SyncCenter.hasWebdav();
    this.webdavLine = SyncCenter.webdavLine();
    if (CloudAuth.provider === 'webdav' && CloudAuth.mode === 'connect' && CloudAuth.phase === 'done') {
      this.webdavOpen = false;
    }
  }

  build() {
    Column() {
      Text($r('app.string.transports_title'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
        .padding(edges(Spacing.s4, 0, Spacing.s6, Spacing.s2))

      Column() {
        this.lanRow()
        if (this.hasLan && this.lanOn) {
          ForEach(this.peers, (p: LanPeer) => {
            this.peerRow(p)
          }, (p: LanPeer) => `${p.deviceId}|${p.connected}`)
        }
        ForEach(cloudOptions(), (o: CloudOption) => {
          Divider().color(this.c().outline)
          this.cloudRow(o)
        }, (o: CloudOption) => `${o.provider}`)
        Divider().color(this.c().outline)
        this.webdavRow()
        if (this.webdavOpen) {
          Column() {
            WebDavSignIn({
              busy: this.authBusy,
              error: '',
              idPrefix: 'syncWebdav',
              confirmLabel: $r('app.string.sync_webdav_turn_on'),
              onSignedIn: (url: string, user: string, password: string) => {
                CloudAuth.acknowledge();
                CloudAuth.connectWebdav(url, user, password);
              }
            })
          }
          .width('100%')
          .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
        }
        Column() {
          CloudAuthStatus({ mode: 'connect' })
        }
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  lanRow() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.wifi, color: this.hasLan ? this.c().onSurface : this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text($r('app.string.lan_toggle'))
          .fontSize(TypeSize.body)
          .fontColor(this.hasLan ? this.c().onSurface : this.c().onSurfaceMuted)
        if (!this.hasLan) {
          Text($r('app.string.lan_needs_core'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        } else if (!this.lanOn) {
          Text($r('app.string.lan_toggle_hint'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        } else if (this.view.lanPeers > 0) {
          Text($r('app.string.lan_nearby', this.view.lanPeers))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        } else {
          Text($r('app.string.lan_none_nearby'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkSwitch({
        isOn: this.hasLan && this.lanOn,
        available: this.hasLan,
        label: $r('app.string.lan_toggle'),
        controlId: 'syncLanToggle',
        onToggle: (on: boolean) => {
          if (on === this.lanOn) {
            return;
          }
          try {
            SyncCenter.setLanEnabled(on);
          } catch (e) {
            hilog.warn(0x0000, 'Inkstead', 'setLanEnabled failed: %{public}s', errorText(e));
          }
          this.reload();
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  @Builder
  peerRow(p: LanPeer) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.device, iconSize: 20, color: p.connected ? this.c().success : this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text(p.name)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(p.connected ? $r('app.string.lan_peer_connected') : $r('app.string.lan_peer_seen'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4 + 36, right: Spacing.s4, top: Spacing.s1, bottom: Spacing.s1 })
  }

  @Builder
  cloudRow(o: CloudOption) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.cloud, color: this.view.uses(o.provider) ? this.c().accent : this.c().onSurface })
      Column({ space: 2 }) {
        Text(o.name)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        if (this.view.uses(o.provider)) {
          Text($r('app.string.cloud_folder_hint'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        } else if (!this.hasCloud) {
          Text($r('app.string.cloud_needs_core'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        } else if (!o.configured()) {
          Text($r('app.string.cloud_not_configured'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.view.uses(o.provider)) {
        Button($r('app.string.cloud_disconnect'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .backgroundColor(Color.Transparent)
          .height(Size.hitTarget)
          .onClick(() => this.confirmDisconnect(o))
          .id(`cloudDisconnect-${o.provider}`)
      } else {
        Button($r('app.string.cloud_add', o.name))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .backgroundColor(this.c().accentContainer)
          .height(Size.hitTarget - 8)
          .enabled(this.hasCloud && o.configured() && !this.authBusy)
          .onClick(() => startCloudSignIn(getContext(this) as common.UIAbilityContext, o, 'connect', ''))
          .id(`cloudAdd-${o.provider}`)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  /** Folder sync over WebDAV or Nextcloud: the server in use, or Set up. */
  @Builder
  webdavRow() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.server, color: this.view.uses('webdav') ? this.c().accent : this.c().onSurface })
      Column({ space: 2 }) {
        Text($r('app.string.sync_webdav_title'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        if (this.view.uses('webdav') && this.webdavLine.length > 0) {
          Text(this.webdavLine)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .id('syncWebdavLine')
        } else if (!this.hasWebdav) {
          Text($r('app.string.cloud_needs_core'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        } else {
          Text($r('app.string.sync_webdav_hint'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.view.uses('webdav')) {
        Column() {
          Button($r('app.string.cloud_disconnect'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
            .backgroundColor(Color.Transparent)
            .height(Size.hitTarget)
            .onClick(() => this.confirmDisconnect(webdavOption()))
            .id('cloudDisconnect-webdav')
          Button($r('app.string.sync_webdav_sign_in_again'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .height(Size.hitTarget - 8)
            .onClick(() => {
              this.webdavOpen = !this.webdavOpen;
            })
            .id('syncWebdavAgain')
        }
        .alignItems(HorizontalAlign.End)
      } else {
        Button(this.webdavOpen ? $r('app.string.cancel') : $r('app.string.sync_webdav_set_up'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .backgroundColor(this.c().accentContainer)
          .height(Size.hitTarget - 8)
          .enabled(this.hasWebdav && !this.authBusy)
          .onClick(() => {
            this.webdavOpen = !this.webdavOpen;
          })
          .id('syncWebdavSetUp')
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  private confirmDisconnect(o: CloudOption): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.cloud_disconnect_title', o.name),
      message: $r('app.string.cloud_disconnect_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.cloud_disconnect'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      try {
        SyncCenter.disableCloud(o.provider);
        this.reload();
      } catch (e) {
        hilog.error(0x0000, 'Inkstead', 'disableCloudSync failed: %{public}s', errorText(e));
        promptAction.showToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * On a new device: "Join through your own cloud". Signs in to the cloud the other device syncs
 * with; the library comes over once the other device approves. SyncSettingsView takes the
 * finished join (CloudAuth phase 'done', mode 'join').
 */
@Component
export struct CloudJoinCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.cloudAuthVersion') @Watch('read') authVersion: number = 0;
  @Prop deviceName: string = '';
  @State authBusy: boolean = false;
  @State webdavOpen: boolean = false;

  aboutToAppear(): void {
    this.read();
  }

  read(): void {
    this.authBusy = CloudAuth.busy();
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.cloud, color: this.c().accent })
        Text($r('app.string.join_cloud_title'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
      }
      .width('100%')
      Text($r('app.string.join_cloud_body'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
      ForEach(cloudOptions(), (o: CloudOption) => {
        Column({ space: 2 }) {
          Button($r('app.string.choose_continue_cloud', o.name))
            .width('100%')
            .height(Size.hitTarget + 4)
            .fontSize(TypeSize.callout)
            .fontColor(this.c().accent)
            .backgroundColor(this.c().accentContainer)
            .enabled(this.canJoin(o))
            .onClick(() => startCloudSignIn(getContext(this) as common.UIAbilityContext, o, 'join',
              this.deviceName.trim()))
            .id(`joinCloud-${o.provider}`)
          if (!o.configured()) {
            Text($r('app.string.cloud_not_configured'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }, (o: CloudOption) => `${o.provider}`)
      if (hasNativeSync() && !hasNativeCloudJoin()) {
        Text($r('app.string.cloud_needs_core'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      // SYN-19: the same WebDAV server or Nextcloud the other device syncs through.
      Button($r('app.string.join_webdav_button'))
        .width('100%')
        .height(Size.hitTarget + 4)
        .fontSize(TypeSize.callout)
        .fontColor(this.c().accent)
        .backgroundColor(this.c().accentContainer)
        .enabled(this.canJoinWebdav())
        .onClick(() => {
          this.webdavOpen = !this.webdavOpen;
        })
        .id('joinWebdav')
      if (this.webdavOpen) {
        Text($r('app.string.join_webdav_body'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        WebDavSignIn({
          busy: this.authBusy,
          error: '',
          idPrefix: 'joinWebdav',
          confirmLabel: $r('app.string.join_webdav_confirm'),
          onSignedIn: (url: string, user: string, password: string) => {
            CloudAuth.acknowledge();
            CloudAuth.joinWebdav(getContext(this), url, user, password, this.deviceName.trim());
          }
        })
      }
      CloudAuthStatus({ mode: 'join' })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  private canJoinWebdav(): boolean {
    const coreCan = hasNativeWebdavJoin() || !hasNativeSync();
    return coreCan && !this.authBusy && this.deviceName.trim().length > 0;
  }

  private canJoin(o: CloudOption): boolean {
    const coreCan = hasNativeCloudJoin() || !hasNativeSync();
    return coreCan && o.configured() && !this.authBusy && this.deviceName.trim().length > 0;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
