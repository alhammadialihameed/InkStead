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

/**
 * The sync status card at the bottom of the sidebar (SYN-12). With sync off it is the old
 * "On this tablet, saved as files" card. With sync on it lists the transports in use (server, same
 * Wi-Fi, a cloud). A tap opens Sync and devices.
 */
@Component
export struct SyncStatusCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.syncVersion') @Watch('reload') syncVersion: number = 0;
  @State view: SyncView = new SyncView();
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
        Text(statusDetail(this.view))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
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
    .onClick(() => this.onOpen())
    .onAppear(() => {
      this.shown = true;
      this.turnArrows();
    })
    .id('syncStatusCard')
  }

  private kind(): string {
    return statusKind(this.view);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** One turn of the syncing arrows. */
const SYNC_TURN_MS: number = 1200;
