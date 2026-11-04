// SPDX-License-Identifier: GPL-3.0-or-later

import { edges } from '../common/Format';
import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, LineHeight, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/** Where the person wants the notes (UI-15 step 2). */
export type FirstRunPlace = 'device' | 'folder' | 'pair';

/** What the first run ends with: the library opens, maybe with a settings page on top. */
export type FirstRunEnd = 'library' | 'folder' | 'pair' | 'sync';

// The mark's arch and door on its own 56 by 66 grid (design/logo, cropped like the iPad's BrandMark).
const MARK_ARCH: string = 'M 0 66 L 0 28 C 0 12.536 12.536 0 28 0 C 43.464 0 56 12.536 56 28 L 56 66 Z';
const MARK_DOOR: string = 'M 20 66 L 20 42 C 20 37.582 23.582 34 28 34 C 32.418 34 36 37.582 36 42 L 36 66 Z';

function scaled(path: string, k: number): string {
  return path.split(' ').map((token: string) => Number.isNaN(Number(token)) ? token : (Number(token) * k).toFixed(2)).join(' ');
}

/** The Inkstead mark: the arch in the accent color with the yellow door and the dot cut out. */
@Component
export struct BrandMark {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop markHeight: number = 66;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Path()
        .width(this.markWidth())
        .height(this.markHeight)
        .commands(scaled(MARK_ARCH, this.k()))
        .fill(inkColors(this.colorMode).accent)
      Circle()
        .width(10 * this.markHeight / 66)
        .height(10 * this.markHeight / 66)
        .fill(inkColors(this.colorMode).surface)
        .position({ x: 23 * this.markHeight / 66, y: 11 * this.markHeight / 66 })
      Path()
        .width(this.markWidth())
        .height(this.markHeight)
        .commands(scaled(MARK_DOOR, this.k()))
        .fill(Ink.hlYellow)
    }
    .width(this.markWidth())
    .height(this.markHeight)
    .accessibilityLevel('no')
  }

  private markWidth(): number {
    return this.markHeight * 56 / 66;
  }

  private k(): number {
    return vp2px(this.markHeight) / 66;
  }
}

/**
 * The first run (UI-15): a welcome, where the notes live and, for a new library, whether to set up
 * sync now. Three calm screens; everything else is found later. "Later" is as large as "Set up
 * sync", and only the library choice has no skip, because it already has a recommended answer.
 */
@Component
export struct FirstRunView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State step: number = 0;
  @State place: FirstRunPlace = 'device';
  onFinish: (end: FirstRunEnd) => void = () => {
  };

  build() {
    Column() {
      Row() {
        if (this.step > 0) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.back'))
          .onClick(() => {
            this.step -= 1;
          })
          .id('onboardingBack')
        }
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding(edges(Spacing.s2, Spacing.s4, 0, 0))

      Scroll() {
        Column({ space: Spacing.s6 }) {
          if (this.step === 0) {
            this.welcome()
          } else if (this.step === 1) {
            this.places()
          } else {
            this.sync()
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 440 })
        .padding(edges(Spacing.s6, Spacing.s6, Spacing.s4, Spacing.s8))
      }
      .layoutWeight(1)
      .align(Alignment.Center)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .hitTestBehavior(HitTestMode.Block)
    .id('onboarding')
  }

  @Builder
  welcome() {
    Column({ space: Spacing.s6 }) {
      BrandMark({ markHeight: 72 })
      Text($r('app.string.onb_tagline'))
        .fontFamily(ReadingFont.SEMIBOLD)
        .fontSize(TypeSize.title + 6)
        .lineHeight(LineHeight.title + 8)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
        .accessibilityLevel('yes')
        .id('onboardingTitle')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .margin({ top: Spacing.s12 })
    // Flow 11: what the sentence means, in three lines.
    Column({ space: Spacing.s3 }) {
      this.promise($r('app.string.onb_promise_file'))
      this.promise($r('app.string.onb_promise_offline'))
      this.promise($r('app.string.onb_promise_bring'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .id('onboardingPromises')
    this.primary($r('app.string.onb_start'), 'onboardingStart', () => {
      this.step = 1;
    })
  }

  /** One line under the welcome's sentence, after an accent check mark. */
  @Builder
  promise(text: Resource) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.check, color: this.c().accent, iconSize: 18 })
      Text(text)
        .fontSize(TypeSize.subhead)
        .lineHeight(LineHeight.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  places() {
    this.heading($r('app.string.onb_place_title'))
    Column({ space: Spacing.s2 }) {
      this.choice('device', IconPaths.device, $r('app.string.onb_place_device'), $r('app.string.onb_place_device_detail'))
      this.choice('folder', IconPaths.folder, $r('app.string.onb_place_folder'), $r('app.string.onb_place_folder_detail'))
      this.choice('pair', IconPaths.qr, $r('app.string.onb_place_pair'), $r('app.string.onb_place_pair_detail'))
    }
    .width('100%')
    this.primary($r('app.string.onb_continue'), 'onboardingNext', () => {
      if (this.place === 'device') {
        this.step = 2;
      } else {
        this.onFinish(this.place);
      }
    })
  }

  @Builder
  sync() {
    this.heading($r('app.string.onb_sync_title'))
    Text($r('app.string.onb_sync_body'))
      .fontSize(TypeSize.body)
      .lineHeight(LineHeight.body)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
    // The same size and weight: neither answer is the "right" one (Q-UI-11).
    Column({ space: Spacing.s3 }) {
      this.primary($r('app.string.onb_sync_setup'), 'onboardingSync', () => this.onFinish('sync'))
      Button($r('app.string.onb_later'))
        .fontSize(TypeSize.callout)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().onSurface)
        .backgroundColor(this.c().surfaceRaised)
        .borderWidth(1)
        .borderColor(this.c().outlineStrong)
        .width('100%')
        .height(Size.hitTarget + 4)
        .onClick(() => this.onFinish('library'))
        .id('onboardingLater')
    }
    .width('100%')
  }

  @Builder
  heading(text: ResourceStr) {
    Text(text)
      .fontSize(TypeSize.title)
      .lineHeight(LineHeight.title)
      .fontWeight(FontWeights.title)
      .fontColor(this.c().onSurface)
      .width('100%')
      .accessibilityLevel('yes')
  }

  @Builder
  choice(value: FirstRunPlace, icon: string, title: ResourceStr, detail: ResourceStr) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.place === value ? this.c().onAccentContainer : this.c().onSurfaceMuted })
      Column({ space: Spacing.s1 }) {
        Text(title)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.place === value ? this.c().onAccentContainer : this.c().onSurface)
        Text(detail)
          .fontSize(TypeSize.subhead)
          .lineHeight(LineHeight.subhead)
          .fontColor(this.place === value ? this.c().onAccentContainer : this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.place === value) {
        InkIcon({ path: IconPaths.check, color: this.c().onAccentContainer })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.place === value ? this.c().accentContainer : this.c().surfaceRaised)
    .onClick(() => {
      this.place = value;
    })
    .accessibilityGroup(true)
    .accessibilitySelected(this.place === value)
    .id('onboarding-' + value)
  }

  @Builder
  primary(label: ResourceStr, id: string, action: () => void) {
    Button(label)
      .fontSize(TypeSize.callout)
      .fontWeight(FontWeights.callout)
      .fontColor(this.c().onAccent)
      .backgroundColor(this.c().accent)
      .width('100%')
      .height(Size.hitTarget + 4)
      .onClick(action)
      .id(id)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
