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

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.view = SyncCenter.status();
  }

  build() {
    Row({ space: Spacing.s3 }) {
      // The icon crossfades between states (design/motion.md, "Sync status").
      Stack() {
        ForEach([this.kind()], (kind: string) => {
          InkIcon({ path: statusIcon(kind), iconSize: 22, color: statusColor(kind, this.c()) })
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
    .id('syncStatusCard')
  }

  private kind(): string {
    return statusKind(this.view);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
