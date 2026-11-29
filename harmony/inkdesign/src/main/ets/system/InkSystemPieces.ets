// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, Radius, Spacing, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { InkGlyphs } from '../feedback/InkGlyphs';
import { InkLiveActivityLook, InkWidgetLook } from './InkSystemLooks';

/**
 * Widget (group 10, element 1), as the gallery shows it: the Quick note card with the mark and its
 * name, Write (filled) and Type and Photo (with their edge), and a Today list with task rings (an
 * overdue one in danger with the word). HarmonyOS ladder step: native, an ArkTS service widget
 * (form card); the app's card (widget/pages/CaptureCard) takes the same tokens as color resources,
 * light and dark, since a card can't read the app's theme. This preview is for the gallery.
 */
@Component
export struct InkWidgetPreview {
  @Prop title: string = 'Quick note';
  @Prop writeLabel: string = 'Write';
  @Prop typeLabel: string = 'Type';
  @Prop photoLabel: string = 'Photo';
  @Prop tasks: string[] = [];
  @Prop overdue: number = -1;
  @Prop overdueWord: string = 'Overdue';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: 'M 4 20 L 8 19 L 19 8 L 16 5 L 5 16 Z', color: this.look().icon, iconSize: 16 })
        Text(this.title).fontSize(TypeSize.footnote).fontWeight(FontWeights.headline).fontColor(this.look().title)
      }
      if (this.tasks.length === 0) {
        Row({ space: Spacing.s2 }) {
          this.button(this.writeLabel, true)
          this.button(this.typeLabel, false)
          this.button(this.photoLabel, false)
        }
        .layoutWeight(1)
      } else {
        ForEach(this.tasks, (t: string, i: number) => {
          Row({ space: Spacing.s2 }) {
            Circle({ width: 14, height: 14 }).fill('#00000000').strokeWidth(1.5)
              .stroke(i === this.overdue ? this.look().overdue : this.look().taskMark)
            Text(i === this.overdue ? `${t} · ${this.overdueWord}` : t)
              .fontSize(TypeSize.footnote)
              .fontColor(i === this.overdue ? this.look().overdue : this.look().text)
              .maxLines(1)
          }
        }, (t: string, i: number) => `${i}:${t}`)
      }
    }
    .width(320)
    .height(150)
    .padding(Spacing.s3)
    .borderRadius(Radius.xl)
    .backgroundColor(this.look().fill)
  }

  @Builder
  button(label: string, main: boolean) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(main ? this.look().buttonLabel : this.look().button2Label)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height('100%')
      .borderRadius(Radius.m)
      .backgroundColor(main ? this.look().button : this.look().button2)
      .border(main ? { width: 0 } : { width: 1, color: this.look().button2Edge })
  }

  private look(): InkWidgetLook {
    return InkWidgetLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Live Activity (group 10, element 2) on HarmonyOS: the live view (Live View Kit) or, where
 * Inkstead isn't let in, the ongoing notification with a progress bar, as the gallery shows it:
 * the kind's icon, what runs, the line, the time, the progress and the actions. The system draws
 * the card and its text in a notification; the progress, title and time take our tokens.
 */
@Component
export struct InkLiveViewPreview {
  @Prop title: string = '';
  @Prop line: string = '';
  @Prop time: string = '';
  @Prop share: number = 0;
  @Prop recording: boolean = false;
  @Prop recordingWord: string = 'Recording';
  @Prop actions: string[] = [];
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: this.recording ? 'M 12 4 L 12 14 M 8 10 C 8 15 16 15 16 10 M 12 17 L 12 20' :
          'M 12 6 L 12 12 L 16 14', color: this.look().icon, iconSize: 18 })
        Column() {
          Text(this.title).fontSize(TypeSize.subhead).fontWeight(FontWeights.headline).fontColor(this.look().title)
          Text(this.line).fontSize(TypeSize.caption).fontColor(this.look().text)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (this.recording) {
          Circle({ width: 8, height: 8 }).fill(this.look().recording)
          Text(this.recordingWord).fontSize(TypeSize.caption).fontColor(this.look().recording)
        }
        Text(this.time).fontSize(TypeSize.headline).fontFeature('"tnum" on').fontColor(this.look().time)
      }
      .width('100%')
      Progress({ value: Math.round(100 * Math.min(1, Math.max(0, this.share))), total: 100, type: ProgressType.Linear })
        .width('100%')
        .color(this.look().progress)
        .backgroundColor(this.look().track)
        .style({ strokeWidth: 4, enableScanEffect: false })
      Row({ space: Spacing.s2 }) {
        ForEach(this.actions, (a: string) => {
          Text(a)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().buttonLabel)
            .padding({ left: Spacing.s3, right: Spacing.s3, top: 6, bottom: 6 })
            .borderRadius(Radius.full)
            .backgroundColor(this.look().button)
            .border({ width: 1, color: this.look().buttonEdge })
        }, (a: string) => a)
      }
    }
    .width(340)
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().fill)
  }

  private look(): InkLiveActivityLook {
    return InkLiveActivityLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}
