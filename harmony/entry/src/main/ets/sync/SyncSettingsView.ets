// SPDX-License-Identifier: GPL-3.0-or-later

import { AppLockCenter } from '../encryption/AppLockCenter';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DeviceInfo, PairingRequest } from 'libinkstead_ohos.so';
import { deviceInfo } from '@kit.BasicServicesKit';
import { onlyThisDevice, onlyThisKey } from './AddDeviceWay';
import { edges, isolate } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { CloudAuth } from '../core/CloudAuth';
import { errorText } from '../core/CoreBridge';
import { providerName } from '../core/LanModel';
import { SyncCenter } from '../core/SyncCenter';
import { lastChangeFrom, platformLabel, statusKind, SyncView } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { ChooseSyncView } from './ChooseSyncView';
import { OPEN_PAIR_KEY } from './SyncStatusCard';
import { orderedDevices, platformsOf } from './SyncChoice';
import { DeviceSettings } from '../common/DeviceSettings';
import { JoinView, RecoverView } from './JoinViews';
import { DiagnosticsPanel, ltr, PairingPanel, RecoveryCodePanel } from './SyncPanels';
import { relativeTime, stateLabel, statusColor, statusDetail, statusIcon, statusTitleOf } from './SyncText';
import { TransportChips, TransportsSection } from './TransportViews';
import { JoinLinkView, LibrariesView } from '../collab/LibrariesView';
import { CollabCenter } from '../collab/CollabCenter';
import { inkDialog, inkSheet, inkToast } from '../design/SheetStyle';
import { InkBanner, InkBannerKind, InkButton, InkButtonVariant, InkSwitch, InkToolbarButton } from 'inkdesign';

/**
 * Settings › Sync and devices (flow 7, design/sync.md). With sync off: "Sync is off", choose how
 * to sync (your own cloud, your own server, or the same Wi-Fi only), join a library from another
 * device, or restore one. With sync on: the status card with the transports in use, the ways to sync (LAN
 * and clouds), your devices with Revoke, Add a device, and the options (recovery code,
 * diagnostics, turn off).
 */
@Component
export struct SyncSettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.syncVersion') @Watch('reload') syncVersion: number = 0;
  @StorageProp('inkstead.cloudAuthVersion') @Watch('cloudAuthChanged') cloudAuthVersion: number = 0;
  @State view: SyncView = new SyncView();
  @State devices: DeviceInfo[] = [];
  /**
   * 'main', 'join', 'recover', and (M8) 'libraries' or 'joinLink'; Index owns it so the system Back
   * key steps back too.
   */
  @Link page: string;
  /** Flow 7: the way picked on the first run, so Choose how to sync opens with it. */
  @Prop pickMethod: string = '';
  @Prop pickProvider: string = '';
  @State recoveryCode: string = '';
  @State recoveryOpen: boolean = false;
  @State pairOpen: boolean = false;
  /** The pairing sheet only answers the device that waits ("Waiting for you"). */
  @State pairAnswer: boolean = false;
  /** A device that asked to join and waits for Add (through the own cloud folder, SYN-29). */
  @State waiting: PairingRequest | undefined = undefined;
  @State diagOpen: boolean = false;
  @State stopAlert: boolean = DeviceSettings.syncStopAlert();
  onBack: () => void = () => {
  };
  /** The app's library was replaced by a joined or recovered one. */
  onLibraryChanged: () => void = () => {
  };

  aboutToAppear(): void {
    SyncCenter.start(getContext(this));
    SyncCenter.refreshStatus();
    this.reload();
    // The status popover's Add device opens Add a device at once.
    if (AppStorage.get<boolean>(OPEN_PAIR_KEY) === true) {
      AppStorage.setOrCreate(OPEN_PAIR_KEY, false);
      if (this.view.isOn()) {
        this.pairOpen = true;
      }
    }
  }

  reload(): void {
    this.view = SyncCenter.status();
    this.devices = SyncCenter.devices();
    this.waiting = SyncCenter.pairingRequest();
  }

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        InkToolbarButton({
          icon: IconPaths.back,
          label: $r('app.string.back'),
          directional: true,
          controlId: 'syncBack',
          onTap: () => this.back()
        })
        Text(this.page === 'libraries' || this.page === 'joinLink' ? $r('app.string.collab_libraries') :
          $r('app.string.sync_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding(edges(Spacing.s2, Spacing.s4, 0, 0))
      // One sheet per component: a second bindSheet on the same component would replace the first.
      .bindSheet($$this.recoveryOpen, this.recoverySheet(), inkSheet({
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        onDisappear: () => {
          this.recoveryOpen = false;
        }
      }))

      Scroll() {
        Column() {
          if (this.page === 'libraries') {
            LibrariesView({
              onJoin: () => {
                this.page = 'joinLink';
              },
              onSwitched: () => this.libraryChanged()
            })
          } else if (this.page === 'joinLink') {
            JoinLinkView({ onJoined: () => this.libraryChanged() })
          } else if (this.page === 'join') {
            JoinView({ onJoined: () => this.libraryChanged() })
          } else if (this.page === 'recover') {
            RecoverView({ onRecovered: () => this.libraryChanged() })
          } else if (this.view.state === 'unavailable') {
            Text($r('app.string.sync_needs_core'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurfaceMuted)
              .padding(Spacing.s4)
          } else if (this.view.secretsMissing) {
            this.keysMissingContent()
          } else if (this.view.isOn()) {
            this.onContent()
          } else {
            this.offContent()
          }
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: 640 })
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .bindSheet($$this.pairOpen, this.pairSheet(), inkSheet({
        height: SheetSize.LARGE,
        dragBar: true,
        onDisappear: () => {
          this.pairOpen = false;
        }
      }))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .bindSheet($$this.diagOpen, this.diagSheet(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.diagOpen = false;
      }
    }))
  }

  // ADR 0002: the keystore was reset and this device's sync keys are gone. The notes are here. With a server the
  // recovery code brings the device back into the library; without one (SYN-08) there is nothing to restore from, so
  // sync is turned off here and set up again from another device. New keys are never made.

  @Builder
  keysMissingContent() {
    Column() {
      InkBanner({
        kind: InkBannerKind.WARNING,
        title: $r('app.string.sync_keys_missing_title'),
        message: this.view.restoresWithRecoveryCode() ? $r('app.string.sync_keys_missing_body') :
          $r('app.string.sync_keys_missing_no_server_body'),
        closable: false,
        controlId: 'syncKeysMissing'
      })
    }
    .width('100%')
    .padding({ top: Spacing.s4, bottom: Spacing.s4 })

    Column() {
      if (this.view.restoresWithRecoveryCode()) {
        this.linkRow(IconPaths.key, $r('app.string.sync_recover_entry'), $r('app.string.sync_recover_entry_body'),
          'syncKeysMissingRecover', () => {
            this.page = 'recover';
          })
      } else {
        Row() {
          Text($r('app.string.turn_off_sync'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().danger)
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .onClick(() => this.confirmTurnOff())
        .id('syncKeysMissingTurnOff')
      }
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  // Sync off (design/sync.md): "Sync is off", the ways to sync for a first device, then joining or
  // restoring for someone who uses Inkstead on another device.

  @Builder
  offContent() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.cloudOff, color: this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text($r('app.string.sync_off_title'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
        Text($r('app.string.sync_off_detail'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .accessibilityGroup(true)
    .margin({ top: Spacing.s2 })

    this.groupTitle($r('app.string.sync_first_device'))
    ChooseSyncView({
      initialMethod: this.pickMethod,
      initialProvider: this.pickProvider,
      onTurnedOn: () => {
        this.reload();
        // Only a server keeps a copy the code can bring back.
        if (this.view.offersRecoveryCode()) {
          this.showRecovery();
        }
      }
    })

    this.groupTitle($r('app.string.sync_other_device'))
    Column() {
      this.linkRow(IconPaths.scan, $r('app.string.sync_join_entry'), $r('app.string.sync_join_entry_body'),
        'syncJoin', () => {
          this.page = 'join';
        })
      Divider().color(this.c().outline)
      this.linkRow(IconPaths.key, $r('app.string.sync_recover_entry'), $r('app.string.sync_recover_entry_body'),
        'syncRecover', () => {
          this.page = 'recover';
        })
      Divider().color(this.c().outline)
      this.linkRow(IconPaths.folder, $r('app.string.collab_libraries'), $r('app.string.collab_libraries_hint'),
        'syncLibraries', () => {
          this.page = 'libraries';
        })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  private lastChangeLine(): Resource {
    const from = lastChangeFrom(this.view, this.devices);
    if (from !== undefined) {
      return $r('app.string.sync_last_change_from', from.name.trim(), relativeTime(this.view.lastChangeMs));
    }
    return this.view.lastSyncedMs > 0 ? $r('app.string.sync_last_change', relativeTime(this.view.lastSyncedMs)) :
      $r('app.string.sync_never_synced');
  }

  // Sync on: status, devices, options

  @Builder
  onContent() {
    Column({ space: Spacing.s3 }) {
      // Flow 7, the status board: the state chip and the last sync, "Your 4 devices are in step",
      // and the devices diagram (a tile per platform).
      Row({ space: Spacing.s2 }) {
        Row({ space: Spacing.s1 }) {
          InkIcon({ path: statusIcon(this.kind()), iconSize: 14, color: statusColor(this.kind(), this.c()) })
          Text(statusTitleOf(this.view))
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.callout)
            .fontColor(this.kind() === 'upToDate' ? this.c().success : this.c().onSurface)
        }
        .padding(edges(Spacing.s2, Spacing.s2, 3, 3))
        .borderRadius(Radius.full)
        .backgroundColor(this.kind() === 'upToDate' ? this.c().successContainer : this.c().surfaceSunken)
        // Status A2: "Last change from Galaxy Tab, 2 min ago" once another device's change
        // arrived, else when this device last synced.
        Text(this.lastChangeLine())
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .id(lastChangeFrom(this.view, this.devices) !== undefined ? 'syncLastChangeFrom' : 'syncLastSync')
      }
      .width('100%')
      .accessibilityGroup(true)
      Row({ space: Spacing.s3 }) {
        Text(this.kind() === 'upToDate' ?
          $r('app.plural.sync_in_step', Math.max(this.view.deviceCount, this.devices.length),
            Math.max(this.view.deviceCount, this.devices.length)) : statusDetail(this.view))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .id('syncHeroTitle')
        Row({ space: Spacing.s2 }) {
          ForEach(platformsOf(this.devices), (p: string) => {
            Column({ space: 2 }) {
              Stack() {
                InkIcon({ path: IconPaths.device, iconSize: 18, color: this.c().onSurfaceMuted })
              }
              .width(36)
              .height(36)
              .borderRadius(Radius.m)
              .backgroundColor(this.c().surfaceSunken)
              Text(platformLabel(p))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
            }
          }, (p: string) => p)
        }
        .accessibilityGroup(true)
      }
      .width('100%')
      InkButton({
        label: $r('app.string.sync_now'),
        variant: InkButtonVariant.SECONDARY,
        available: this.view.state !== 'offline',
        controlId: 'syncNow',
        onTap: () => SyncCenter.syncNow()
      })
      Divider().color(this.c().outline)
      if (this.view.server.length > 0) {
        this.valueRow($r('app.string.sync_server_row'), ltr(this.view.server))
      }
      this.valueRow($r('app.string.sync_connection_row'), stateLabel(this.view.state))
      this.valueRow($r('app.string.sync_waiting_row'), this.view.pending > 0 ?
        $r('app.plural.sync_pending', this.view.pending, this.view.pending) : $r('app.string.sync_nothing'))
      Row({ space: Spacing.s3 }) {
        Text($r('app.string.transport_active_row'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
        if (this.view.transports.length > 0) {
          Column() {
            TransportChips({ transports: this.view.transports })
          }
          .layoutWeight(1)
        } else {
          Text($r('app.string.transport_none'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .textAlign(TextAlign.End)
            .layoutWeight(1)
        }
      }
      .width('100%')
      Text($r('app.string.sync_e2e_note'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .margin({ top: Spacing.s2 })
    .id('syncStatus')

    TransportsSection()

    this.groupTitle($r('app.string.sync_your_devices'))
    Column() {
      // Ali's beta: a device that asked to join and still waits shows first; it opens the same question.
      if (this.waiting !== undefined) {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.device, color: this.c().accent })
          Column({ space: 2 }) {
            Text($r('app.string.sync_waiting_for_you'))
              .fontSize(TypeSize.footnote)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().accent)
            Text($r('app.string.sync_wants_to_join', isolate((this.waiting as PairingRequest).deviceName)))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          InkIcon({ path: IconPaths.chevronRight, color: this.c().onSurfaceMuted, iconSize: 16, directional: true })
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .accessibilityGroup(true)
        .onClick(() => {
          this.pairAnswer = true;
          this.pairOpen = true;
        })
        .id('syncWaitingDevice')
        Divider().color(this.c().outline)
      }
      ForEach(orderedDevices(this.devices), (d: DeviceInfo, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        this.deviceRow(d)
      }, (d: DeviceInfo) => `${d.id}|${d.lastSeenMs}`)
      if (this.devices.length > 0 && this.view.canAddDevice()) {
        Divider().color(this.c().outline)
      }
      if (this.view.canAddDevice()) {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.plus, color: this.c().accent })
          Text($r('app.string.add_device'))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().accent)
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .onClick(() => {
          this.pairAnswer = false;
          this.pairOpen = true;
        })
        .id('syncAddDevice')
      }
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    // While this device is the only one: say so, and what Add a device is for.
    if (onlyThisDevice(this.devices) && this.waiting === undefined) {
      Text(getContext(this).resourceManager.getStringByNameSync(onlyThisKey(deviceInfo.deviceType)))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, 0))
        .id('syncOnlyThisDevice')
    }

    this.groupTitle($r('app.string.collab_group'))
    Column() {
      this.linkRow(IconPaths.folder, $r('app.string.collab_libraries'), $r('app.string.collab_libraries_hint'),
        'syncLibraries', () => {
          this.page = 'libraries';
        })
      if (CollabCenter.available()) {
        Divider().color(this.c().outline)
        this.linkRow(IconPaths.link, $r('app.string.collab_share_entry'), $r('app.string.collab_share_entry_body'),
          'syncShareLibrary', () => CollabCenter.openShareSheet())
      }
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    this.groupTitle($r('app.string.sync_options'))
    Column() {
      Row({ space: Spacing.s3 }) {
        Column({ space: 2 }) {
          Text($r('app.string.sync_option_stop_alert'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
          Text($r('app.string.sync_option_stop_alert_detail'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        InkSwitch({
          isOn: this.stopAlert,
          label: $r('app.string.sync_option_stop_alert'),
          hint: $r('app.string.sync_option_stop_alert_detail'),
          controlId: 'syncStopAlert',
          onToggle: (on: boolean) => {
            this.stopAlert = on;
            DeviceSettings.setSyncStopAlert(on);
          }
        })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget + 12 })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .accessibilityGroup(true)
      Divider().color(this.c().outline)
      // Without a server no copy is kept to recover from, so there is no recovery code to show.
      if (this.view.offersRecoveryCode()) {
        this.linkRow(IconPaths.key, $r('app.string.recovery_show'), $r('app.string.recovery_show_hint'),
          'syncShowRecovery', () => this.showRecoveryAfterUnlock())
        Divider().color(this.c().outline)
      }
      this.linkRow(IconPaths.info, $r('app.string.diagnostics'), $r('app.string.diagnostics_hint'),
        'syncDiagnostics', () => {
          this.diagOpen = true;
        })
      Divider().color(this.c().outline)
      Row() {
        Text($r('app.string.turn_off_sync'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().danger)
          .layoutWeight(1)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .onClick(() => this.confirmTurnOff())
      .id('syncTurnOff')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  deviceRow(d: DeviceInfo) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.device, color: d.thisDevice ? this.c().accent : this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text(d.name)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (d.thisDevice) {
          Text() {
            Span(`${platformLabel(d.platform)} · `)
            Span($r('app.string.device_this'))
          }
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        } else {
          Text() {
            Span(`${platformLabel(d.platform)} · `)
            Span($r('app.string.device_last_seen', d.lastSeenMs > 0 ? relativeTime(d.lastSeenMs) : '-'))
          }
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (!d.thisDevice) {
        InkButton({
          label: $r('app.string.device_revoke'),
          variant: InkButtonVariant.QUIET_DANGER,
          controlId: `revoke-${d.id}`,
          onTap: () => this.confirmRevoke(d)
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, Spacing.s2))
  }

  @Builder
  linkRow(icon: string, title: Resource, hint: Resource, id: string, action: () => void) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.c().onSurface })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(hint)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(action)
    .id(id)
  }

  @Builder
  valueRow(label: Resource, value: ResourceStr) {
    Row({ space: Spacing.s3 }) {
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(value)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '65%' })
    }
    .width('100%')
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
  recoverySheet() {
    RecoveryCodePanel({
      code: this.recoveryCode,
      onSaved: () => {
        this.recoveryOpen = false;
      }
    })
  }

  @Builder
  pairSheet() {
    Column() {
      if (this.pairOpen) {
        PairingPanel({
          answersOnly: this.pairAnswer,
          onDone: () => {
            this.pairOpen = false;
            this.pairAnswer = false;
            this.reload();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  diagSheet() {
    Column() {
      if (this.diagOpen) {
        DiagnosticsPanel()
      }
    }
    .width('100%')
    .height('100%')
  }

  // Actions

  /**
   * Options › Show recovery code: only after the device's own unlock (face, fingerprint or PIN); with no screen lock
   * on the device it says to set one (security check, 27 Nov 2026). Right after sync is turned on the code shows at
   * once, since it was just made in front of the person.
   */
  private showRecoveryAfterUnlock(): void {
    if (!AppLockCenter.available()) {
      this.toast($r('app.string.recovery_no_lock'));
      return;
    }
    let reason = '';
    try {
      reason = getContext(this).resourceManager.getStringSync($r('app.string.recovery_check').id);
    } catch (e) {
      reason = '';
    }
    AppLockCenter.check(reason).then((ok: boolean) => {
      if (ok) {
        this.showRecovery();
      }
    });
  }

  private showRecovery(): void {
    const lib = SyncCenter.library();
    if (lib === undefined) {
      return;
    }
    try {
      this.recoveryCode = lib.recoveryCode();
      this.recoveryOpen = this.recoveryCode.length > 0;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'recoveryCode failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private confirmRevoke(d: DeviceInfo): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.revoke_title', d.name),
      message: $r('app.string.revoke_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.device_revoke'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      try {
        SyncCenter.revoke(d.id);
        this.reload();
        this.toast($r('app.string.revoked_toast'));
      } catch (e) {
        this.toast($r('app.string.revoke_failed', errorText(e)));
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private confirmTurnOff(): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.turn_off_title'),
      message: $r('app.string.turn_off_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.turn_off_sync'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      try {
        SyncCenter.disable();
        this.reload();
      } catch (e) {
        hilog.error(0x0000, 'Inkstead', 'disableSync failed: %{public}s', errorText(e));
        this.toast($r('app.string.toast_failed'));
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  /** A cloud sign-in finished: thank, show the new recovery code, or take the joined library. */
  cloudAuthChanged(): void {
    if (CloudAuth.phase !== 'done') {
      return;
    }
    const mode = CloudAuth.mode;
    const turnedOn = CloudAuth.turnedSyncOn;
    const name = providerName(CloudAuth.provider);
    CloudAuth.acknowledge();
    if (mode === 'join') {
      this.toast($r('app.string.join_done'));
      this.libraryChanged();
      return;
    }
    this.reload();
    this.toast($r('app.string.cloud_connected_toast', name));
    if (turnedOn && this.view.offersRecoveryCode()) {
      this.showRecovery();
    }
  }

  private libraryChanged(): void {
    this.page = 'main';
    this.reload();
    this.onLibraryChanged();
  }

  private back(): void {
    if (this.page === 'joinLink') {
      this.page = 'libraries';
      return;
    }
    if (this.page !== 'main') {
      this.page = 'main';
      return;
    }
    this.onBack();
  }

  private kind(): string {
    return statusKind(this.view);
  }

  private toast(message: ResourceStr): void {
    try {
      inkToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
