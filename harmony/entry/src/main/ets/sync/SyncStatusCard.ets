// SPDX-License-Identifier: GPL-3.0-or-later

import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { SyncCenter } from '../core/SyncCenter';
import { statusKind, SyncView } from '../core/SyncModel';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion } from '../design/Motion';
import { statusColor, statusDetail, statusIcon, statusTitleOf } from './SyncText';
import { TransportChips } from './TransportViews';
import { DeviceInfo } from 'libinkstead_ohos.so';
import { platformLabel } from '../core/SyncModel';
import { providerName } from '../core/LanModel';
import { IconPaths } from '../design/IconPaths';
import { orderedDevices, popoverRows, wayOf } from './SyncChoice';
import { relativeTime } from './SyncText';
import { checkSyncStop } from './SyncStopNotice';
import { InkButton, InkButtonVariant } from 'inkdesign';

/** Set by the popover's Add device: Sync and devices opens Add a device at once. */
export const OPEN_PAIR_KEY: string = 'inkstead.syncOpenPair';

/**
 * The sync status card at the bottom of the sidebar (SYN-12). With sync off it is the old
 * "On this tablet, saved as files" card. With sync on it lists the transports in use (server, same
 * Wi-Fi, a cloud). With sync off a tap opens Sync and devices; with sync on it opens the status
 * popover (flow 7, Status A1): the state, Sync, Connection and Waiting to send, your devices with
 * when each was last seen, Add device and Sync settings.
 */
@Component
export struct SyncStatusCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.syncVersion') @Watch('reload') syncVersion: number = 0;
  /** Flow 1: an import running, with the sheet open or closed (ImportRunner); -1 when none. */
  @StorageProp('inkstead.importPercent') importPercent: number = -1;
  @State view: SyncView = new SyncView();
  @State popOpen: boolean = false;
  @State devices: DeviceInfo[] = [];
  /** True in the sidebar; false gives a plain row for settings lists. */
  @Prop compact: boolean = true;
  onOpen: () => void = () => {
  };

  /** The arrows' angle while data is moving (design/motion.md, "Sync status"). */
  @State private turn: number = 0;
  private turning: boolean = false;
  private shown: boolean = false;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.view = SyncCenter.status();
    if (this.compact) {
      checkSyncStop(getContext(this), this.view);
    }
    if (this.shown) {
      this.turnArrows();
    }
  }

  /** The syncing arrows turn while data is moving, and only then. */
  private turnArrows(): void {
    const moving = this.view.state === 'online' && this.view.pending > 0 && !InkMotion.isOff();
    if (moving === this.turning) {
      return;
    }
    this.turning = moving;
    if (moving) {
      this.turn = 0;
      animateTo({ duration: SYNC_TURN_MS, curve: Curve.Linear, iterations: -1 }, () => {
        this.turn = 360;
      });
    } else {
      animateTo({ duration: 0 }, () => {
        this.turn = 0;
      });
    }
  }

  build() {
    Row({ space: Spacing.s3 }) {
      // The icon crossfades between states (design/motion.md, "Sync status").
      Stack() {
        ForEach([this.kind()], (kind: string) => {
          InkIcon({ path: statusIcon(kind), iconSize: 22, color: statusColor(kind, this.c()) })
            .rotate({ angle: kind === 'syncing' ? this.turn : 0 })
            .transition(InkMotion.fade(Motion.syncStatus))
        }, (kind: string) => kind)
      }
      .width(22)
      .height(22)
      Column({ space: 2 }) {
        Text(statusTitleOf(this.view))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onSurface)
          .maxLines(1)
        if (this.compact && this.importPercent !== -1) {
          // "Importing, 62%", with a thin bar under it.
          Text(this.importPercent >= 0 ? $r('app.string.lib_importing', `${this.importPercent}%`) :
            $r('app.string.lib_importing_plain'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .id('libraryImporting')
          Progress({ value: Math.max(0, this.importPercent), total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(3)
            .color(this.c().accent)
            .backgroundColor(this.c().surface)
            .style({ strokeWidth: 3, enableScanEffect: this.importPercent < 0 })
            .accessibilityLevel('no')
        } else {
          Text(statusDetail(this.view))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (this.view.isOn() && this.view.transports.length > 0) {
          TransportChips({ transports: this.view.transports, small: true })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
    .borderRadius(Radius.m)
    .backgroundColor(this.compact ? this.c().surfaceSunken : Color.Transparent)
    .accessibilityGroup(true)
    .onClick(() => {
      if (this.compact && this.view.isOn()) {
        this.devices = SyncCenter.devices();
        this.popOpen = true;
      } else {
        this.onOpen();
      }
    })
    .bindPopup(this.popOpen, {
      builder: this.popover(),
      placement: Placement.RightBottom,
      enableArrow: true,
      popupColor: this.c().surfaceRaised,
      onStateChange: (e) => {
        if (!e.isVisible) {
          this.popOpen = false;
        }
      }
    })
    .onAppear(() => {
      this.shown = true;
      this.turnArrows();
    })
    .id('syncStatusCard')
  }

  @Builder
  popover() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s3 }) {
        Stack() {
          InkIcon({ path: statusIcon(this.kind()), iconSize: 20, color: statusColor(this.kind(), this.c()) })
        }
        .width(36)
        .height(36)
        .borderRadius(Radius.s)
        .backgroundColor(this.kind() === 'upToDate' ? this.c().successContainer : this.c().surfaceSunken)
        Column({ space: 2 }) {
          Text(statusTitleOf(this.view))
            .fontSize(TypeSize.callout)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
          Text(statusDetail(this.view))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .accessibilityGroup(true)
      Divider().color(this.c().outline)
      ForEach(popoverRows(this.view), (row: string) => {
        Row() {
          Text(this.rowLabel(row))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
          Text(this.rowValue(row))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .accessibilityGroup(true)
      }, (row: string) => row)
      Divider().color(this.c().outline)
      Text($r('app.string.sync_your_devices'))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
      ForEach(orderedDevices(this.devices), (d: DeviceInfo) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.device, iconSize: 18, color: d.thisDevice ? this.c().accent : this.c().onSurfaceMuted })
          Column({ space: 2 }) {
            Text(d.name)
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurface)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(platformLabel(d.platform))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text(d.thisDevice ? $r('app.string.device_this') :
            (Number(d.lastSeenMs) > 0 ? relativeTime(Number(d.lastSeenMs)) : '-'))
            .fontSize(TypeSize.footnote)
            .fontColor(d.thisDevice ? this.c().accent : this.c().onSurfaceMuted)
        }
        .width('100%')
        .accessibilityGroup(true)
      }, (d: DeviceInfo) => `${d.id}|${d.lastSeenMs}`)
      Row({ space: Spacing.s2 }) {
        if (this.view.canAddDevice()) {
          InkButton({
            label: $r('app.string.sync_add_device_short'),
            variant: InkButtonVariant.SECONDARY,
            fill: true,
            controlId: 'syncPopoverAddDevice',
            onTap: () => {
              this.popOpen = false;
              AppStorage.setOrCreate(OPEN_PAIR_KEY, true);
              this.onOpen();
            }
          })
            .layoutWeight(1)
        }
        InkButton({
          label: $r('app.string.sync_settings_button'),
          variant: InkButtonVariant.SECONDARY,
          fill: true,
          controlId: 'syncPopoverSettings',
          onTap: () => {
            this.popOpen = false;
            this.onOpen();
          }
        })
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ top: Spacing.s2 })
    }
    .width(340)
    .padding(Spacing.s4)
    .alignItems(HorizontalAlign.Start)
    .id('syncPopover')
  }

  private rowLabel(row: string): ResourceStr {
    if (row === 'sync') {
      return $r('app.string.sync_row_sync');
    }
    if (row === 'connection') {
      return $r('app.string.sync_connection_row');
    }
    return $r('app.string.sync_waiting_row');
  }

  private rowValue(row: string): ResourceStr {
    const way = wayOf(this.view);
    if (row === 'sync') {
      if (way === 'server') {
        return $r('app.string.sync_way_server');
      }
      if (way === 'cloud') {
        return $r('app.string.sync_way_cloud', this.cloudName());
      }
      return $r('app.string.choose_lan');
    }
    if (row === 'connection') {
      if (way === 'server') {
        return this.view.uses('server') ? `\u2066${hostOf(this.view.server)}\u2069` : $r('app.string.sync_unreachable');
      }
      if (way === 'cloud') {
        return this.cloudName();
      }
      return $r('app.string.sync_connection_direct');
    }
    return this.view.pending > 0 ? `${this.view.pending}` : $r('app.string.sync_nothing');
  }

  private cloudName(): string {
    const p = ['googledrive', 'onedrive', 'dropbox', 'webdav'].find((t: string) => this.view.uses(t));
    return p === undefined ? '' : providerName(p);
  }

  private kind(): string {
    return statusKind(this.view);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** "sync.example.org" for "https://sync.example.org/". */
function hostOf(server: string): string {
  const rest = server.indexOf('://') >= 0 ? server.substring(server.indexOf('://') + 3) : server;
  const slash = rest.indexOf('/');
  return slash >= 0 ? rest.substring(0, slash) : rest;
}

/** One turn of the syncing arrows. */
const SYNC_TURN_MS: number = 1200;
