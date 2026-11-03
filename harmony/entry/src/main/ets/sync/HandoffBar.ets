// SPDX-License-Identifier: GPL-3.0-or-later

import { Handoff } from 'libinkstead_ohos.so';
import { DeviceSettings } from '../common/DeviceSettings';
import { edges, isolate, lastSegment } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { dismissHandoff, SyncCenter } from '../core/SyncCenter';
import { offersHandoff } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion } from '../design/Motion';
import { relativeTime } from './SyncText';

/** The name of an item as the bar shows it: the last path segment without .md or .ink. */
export function handoffName(path: string): string {
  return lastSegment(path).replace(/\.(md|ink)$/i, '');
}

/**
 * "Continue in Biology (from iPad, 3 min ago)" (SYN-11): shown when another device was active
 * more recently than this one, within the last 24 hours, until the person continues or closes it.
 */
@Component
export struct HandoffBar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.handoffVersion') @Watch('reload') handoffVersion: number = 0;
  /** The item open on this device; no bar for it. */
  @Prop @Watch('reload') openPath: string = '';
  @State handoff: Handoff | undefined = undefined;
  onContinue: (h: Handoff) => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const h = SyncCenter.handoff();
    const show = offersHandoff(h, Date.now(), DeviceSettings.handoffDismissedAt()) &&
      h !== undefined && h.path !== this.openPath;
    this.handoff = show ? h : undefined;
  }

  build() {
    if (this.handoff !== undefined) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.device, color: this.c().onAccentContainer })
        Column({ space: 2 }) {
          Text($r('app.string.handoff_continue', isolate(this.itemName())))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onAccentContainer)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text() {
            Span($r('app.string.handoff_from', isolate(this.deviceName())))
            Span(` · ${this.when()}`)
          }
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onAccentContainer)
          .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Button($r('app.string.handoff_dismiss'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onAccentContainer)
          .backgroundColor(Color.Transparent)
          .height(Size.hitTarget)
          .onClick(() => this.dismiss())
          .id('handoffDismiss')
        Button($r('app.string.handoff_open'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .height(Size.hitTarget)
          .onClick(() => this.continueThere())
          .id('handoffContinue')
      }
      .width('100%')
      .constraintSize({ maxWidth: 640 })
      .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, Spacing.s2))
      .borderRadius(Radius.l)
      .backgroundColor(this.c().accentContainer)
      .shadow({ radius: 12, color: this.c().scrim, offsetY: 2 })
      .id('handoffBar')
      .transition(InkMotion.slide(TransitionEdge.BOTTOM))
    }
  }

  private itemName(): string {
    const h = this.handoff;
    return h === undefined ? '' : handoffName(h.path);
  }

  private deviceName(): string {
    const h = this.handoff;
    return h === undefined ? '' : h.deviceName;
  }

  private when(): string {
    const h = this.handoff;
    return h === undefined ? '' : relativeTime(h.atMs);
  }

  private dismiss(): void {
    const h = this.handoff;
    if (h !== undefined) {
      dismissHandoff(h);
    }
    this.handoff = undefined;
  }

  private continueThere(): void {
    const h = this.handoff;
    if (h === undefined) {
      return;
    }
    dismissHandoff(h);
    this.handoff = undefined;
    this.onContinue(h);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
