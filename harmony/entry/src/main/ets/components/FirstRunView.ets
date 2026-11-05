// SPDX-License-Identifier: GPL-3.0-or-later

import { edges } from '../common/Format';
import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, LineHeight, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';
import { DeviceSettings } from '../common/DeviceSettings';
import { canSkip, FirstRunStep, stepCount, stepNumber, WritingHand } from '../common/Onboarding';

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
 * The first run (UI-15, flow 11): a welcome, where the notes live, which hand writes, and for a
 * new library whether to set up sync now. The header says "Step n of 3"; every step but the library
 * choice can be skipped. "Later" is as large as "Set up sync". The palm suggestion of the other
 * apps is left out: HarmonyOS touches carry no size, so a resting palm can't be told from a finger.
 */
@Component
export struct FirstRunView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State step: FirstRunStep = 'welcome';
  @State place: FirstRunPlace = 'device';
  @State hand: WritingHand = DeviceSettings.writingHand();
  @State finger: boolean = DeviceSettings.fingerDrawing() === 'always';
  @State stripEmpty: boolean = true;
  private fingerBefore: string = '';
  private stripSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private strip: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.stripSettings);
  private strokes: number[][] = [];
  private current: number[] = [];
  onFinish: (end: FirstRunEnd) => void = () => {
  };

  build() {
    Column() {
      Row() {
        if (this.step !== 'welcome') {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .backgroundColor(Color.Transparent)
          .accessibilityText($r('app.string.back'))
          .onClick(() => this.back())
          .id('onboardingBack')
        }
        Text($r('app.string.onb_step', stepNumber(this.step), stepCount(this.place === 'device')))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .margin({ left: Spacing.s2, right: Spacing.s2 })
          .id('onboardingStep')
        if (canSkip(this.step)) {
          Button($r('app.string.onb_skip'))
            .fontSize(TypeSize.callout)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .height(Size.hitTarget)
            .onClick(() => {
              if (this.step === 'hand') {
                this.afterHand();
              } else {
                this.onFinish('library');
              }
            })
            .id('onboardingSkip')
        }
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding(edges(Spacing.s2, Spacing.s4, 0, 0))

      Scroll() {
        Column({ space: Spacing.s6 }) {
          if (this.step === 'welcome') {
            this.welcome()
          } else if (this.step === 'library') {
            this.places()
          } else if (this.step === 'hand') {
            this.handStep()
          } else {
            this.sync()
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.step === 'hand' ? 560 : 440 })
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
      this.step = 'library';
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
      this.step = 'hand';
    })
  }

  private back(): void {
    this.step = this.step === 'sync' ? 'hand' : this.step === 'hand' ? 'library' : 'welcome';
  }

  /** After the hand: sync for a new library, else the page the choice needs. */
  private afterHand(): void {
    if (this.place === 'device') {
      this.step = 'sync';
    } else {
      this.onFinish(this.place);
    }
  }

  /**
   * Flow 11, Step 2 of 3: which hand writes (Settings › Pen and handwriting › Writing hand), a
   * practice strip that is not saved, and "No pen?" for writing with a finger.
   */
  @Builder
  handStep() {
    Column({ space: Spacing.s2 }) {
      this.heading($r('app.string.hand_title'))
      Text($r('app.string.hand_body'))
        .fontSize(TypeSize.body)
        .lineHeight(LineHeight.body)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
    }
    .width('100%')
    // Left on the left and right on the right, in every language.
    Row({ space: Spacing.s3 }) {
      this.handCard('left', $r('app.string.hand_left'))
      this.handCard('right', $r('app.string.hand_right'))
    }
    .width('100%')
    .direction(Direction.Ltr)
    Column({ space: Spacing.s3 }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Canvas(this.strip)
          .width('100%')
          .height(150)
          .onReady(() => this.redrawStrip())
          .onTouch((e: TouchEvent) => this.stripTouch(e))
        Text($r('app.string.hand_strip_label'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .margin({ left: Spacing.s3, top: Spacing.s2 })
          .hitTestBehavior(HitTestMode.Transparent)
        if (this.stripEmpty) {
          Text(this.finger ? $r('app.string.hand_strip_finger') : $r('app.string.hand_strip_pen'))
            .fontFamily(ReadingFont.ITALIC)
            .fontSize(TypeSize.title)
            .fontColor(this.c().onSurfaceMuted)
            .opacity(0.7)
            .margin({ left: Spacing.s6, top: 56 })
            .hitTestBehavior(HitTestMode.Transparent)
        } else {
          Row() {
            Blank()
            Button($r('app.string.hand_clear'))
              .fontSize(TypeSize.callout)
              .fontColor(this.c().accent)
              .backgroundColor(Color.Transparent)
              .height(Size.hitTarget)
              .onClick(() => {
                this.strokes = [];
                this.stripEmpty = true;
                this.redrawStrip();
              })
              .id('practiceClear')
          }
          .width('100%')
        }
      }
      .width('100%')
      .height(150)
      .borderRadius(Radius.l)
      .border({ width: 1, color: this.c().outline })
      .backgroundColor(this.c().surfaceRaised)
      .clip(true)
      .accessibilityText($r('app.string.hand_strip_a11y'))
      .id('practiceStrip')
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.pencil, color: this.c().onSurfaceMuted, iconSize: 16 })
        Text(this.hand === 'right' ? $r('app.string.hand_hint_right') :
          this.hand === 'left' ? $r('app.string.hand_hint_left') : $r('app.string.hand_hint_palm'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .id('handHint')
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    Row() {
      InkIcon({ path: this.finger ? IconPaths.check : IconPaths.pencil, color: this.finger ? this.c().accent : this.c().onSurfaceMuted, iconSize: 18 })
      Text() {
        Span(this.finger ? $r('app.string.hand_finger') : $r('app.string.hand_pen'))
          .fontWeight(FontWeights.headline)
        if (this.finger) {
          Span(' · ')
          Span($r('app.string.hand_finger_detail'))
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .fontSize(TypeSize.subhead)
      .fontColor(this.c().onSurface)
      .layoutWeight(1)
      .margin({ left: Spacing.s2, right: Spacing.s2 })
      Button(this.finger ? $r('app.string.hand_use_pen') : $r('app.string.hand_no_pen'))
        .fontSize(TypeSize.callout)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().accent)
        .backgroundColor(Color.Transparent)
        .height(Size.hitTarget)
        .onClick(() => {
          if (this.finger) {
            DeviceSettings.setFingerDrawing(this.fingerBefore === 'never' ? 'never' : 'auto');
            this.finger = false;
          } else {
            this.fingerBefore = DeviceSettings.fingerDrawing();
            DeviceSettings.setFingerDrawing('always');
            this.finger = true;
          }
        })
        .id(this.finger ? 'handUsePen' : 'handNoPen')
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 4 })
    .padding({ left: Spacing.s3, right: Spacing.s1 })
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceRaised)
    .id('penStatus')
    Button($r('app.string.onb_continue'))
      .fontSize(TypeSize.callout)
      .fontWeight(FontWeights.callout)
      .fontColor(this.hand.length > 0 ? this.c().onAccent : this.c().onSurfaceMuted)
      .backgroundColor(this.hand.length > 0 ? this.c().accent : this.c().surfaceSunken)
      .width('100%')
      .height(Size.hitTarget + 4)
      .enabled(this.hand.length > 0)
      .onClick(() => this.afterHand())
      .id('handContinue')
  }

  @Builder
  handCard(value: WritingHand, title: Resource) {
    Row({ space: Spacing.s3 }) {
      Stack() {
        Rect()
          .width(40)
          .height(48)
          .radius(6)
          .fill(this.c().surfaceSunken)
          .stroke(this.c().outline)
        Line()
          .startPoint([value === 'left' ? 6 : 50, 4])
          .endPoint([value === 'left' ? 24 : 32, 26])
          .stroke(this.c().accent)
          .strokeWidth(4)
          .strokeLineCap(LineCapStyle.Round)
        Ellipse()
          .width(20)
          .height(12)
          .fill(this.c().outlineStrong)
          .opacity(0.55)
          .position({ x: value === 'left' ? 0 : 36, y: 40 })
      }
      .width(56)
      .height(56)
      .direction(Direction.Ltr)
      Column({ space: Spacing.s1 }) {
        Text(title)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.hand === value ? this.c().onAccentContainer : this.c().onSurface)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Radio({ value: value, group: 'writingHand' })
        .checked(this.hand === value)
        .hitTestBehavior(HitTestMode.None)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: 88 })
    .padding({ left: Spacing.s2, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
    .borderRadius(Radius.l)
    .border({ width: this.hand === value ? 2 : 1, color: this.hand === value ? this.c().accent : this.c().outline })
    .backgroundColor(this.hand === value ? this.c().accentContainer : this.c().surfaceRaised)
    .direction(Direction.Auto)
    .accessibilityGroup(true)
    .accessibilitySelected(this.hand === value)
    .onClick(() => {
      this.hand = value;
      DeviceSettings.setWritingHand(value);
    })
    .id('hand-' + value)
  }

  private stripTouch(e: TouchEvent): void {
    const t = e.touches[0];
    if (t === undefined) {
      return;
    }
    if (e.type === TouchType.Down) {
      this.current = [t.x, t.y];
      this.strokes.push(this.current);
      if (this.stripEmpty) {
        this.stripEmpty = false;
      }
    } else if (e.type === TouchType.Move) {
      const n = this.current.length;
      this.current.push(t.x, t.y);
      this.strip.strokeStyle = this.c().onSurface;
      this.strip.lineWidth = 3;
      this.strip.lineCap = 'round';
      this.strip.beginPath();
      this.strip.moveTo(this.current[n - 2], this.current[n - 1]);
      this.strip.lineTo(t.x, t.y);
      this.strip.stroke();
    }
  }

  private redrawStrip(): void {
    const w = this.strip.width;
    const h = this.strip.height;
    this.strip.clearRect(0, 0, w, h);
    this.strip.fillStyle = this.c().outline;
    for (let y = 11; y < h; y += 22) {
      for (let x = 11; x < w; x += 22) {
        this.strip.beginPath();
        this.strip.arc(x, y, 1.2, 0, Math.PI * 2);
        this.strip.fill();
      }
    }
    this.strip.strokeStyle = this.c().onSurface;
    this.strip.lineWidth = 3;
    this.strip.lineCap = 'round';
    this.strip.lineJoin = 'round';
    for (const s of this.strokes) {
      if (s.length < 4) {
        continue;
      }
      this.strip.beginPath();
      this.strip.moveTo(s[0], s[1]);
      for (let i = 2; i + 1 < s.length; i += 2) {
        this.strip.lineTo(s[i], s[i + 1]);
      }
      this.strip.stroke();
    }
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
