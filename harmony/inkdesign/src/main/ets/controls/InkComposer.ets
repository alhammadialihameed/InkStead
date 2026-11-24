// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { ComposerTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString, inkIsRtl } from '../InkText';

/** The colors of the Composer (design/elements/composer.json). Pure, for the tests. */
export class InkComposerLook {
  field: string = '';
  edge: string = '';
  placeholder: string = '';
  value: string = '';
  mic: string = '';
  sendFill: string = '';
  sendIcon: string = '';
  recordFill: string = '';
  recordIcon: string = '';
  recordDot: string = '';
  time: string = '';
  hint: string = '';
  lockFill: string = '';
  lockEdge: string = '';
  lockIcon: string = '';
  lockOn: string = '';
  cancel: string = '';
  add: string = '';

  static of(c: ThemeColors, enabled: boolean): InkComposerLook {
    const look = new InkComposerLook();
    const T = ComposerTokens;
    const off = T.disabled(c);
    look.field = T.field(c);
    look.edge = enabled ? T.edge(c) : off;
    look.placeholder = enabled ? T.placeholder(c) : off;
    look.value = enabled ? T.value(c) : off;
    look.mic = enabled ? T.mic(c) : off;
    look.sendFill = enabled ? T.sendFill(c) : off;
    look.sendIcon = enabled ? T.sendIcon(c) : T.field(c);
    look.recordFill = T.recordFill(c);
    look.recordIcon = T.recordIcon(c);
    look.recordDot = T.recordDot(c);
    look.time = T.time(c);
    look.hint = T.hint(c);
    look.lockFill = T.lockFill(c);
    look.lockEdge = T.lockEdge(c);
    look.lockIcon = T.lockIcon(c);
    look.lockOn = T.lockOn(c);
    look.cancel = T.cancel(c);
    look.add = enabled ? T.add(c) : off;
    return look;
  }

  /** "0:07", "1:15". */
  static time(seconds: number): string {
    const s = Math.max(0, Math.floor(seconds));
    return `${Math.floor(s / 60)}:${`${s % 60}`.padStart(2, '0')}`;
  }
}

/** The Composer's variants. */
export enum InkComposerKind {
  /** Ask about your notes: a microphone to dictate that becomes Send once there is text. */
  CHAT = 'chat',
  /** Voice notes: hold the large microphone to record; slide up to lock, toward the start to cancel. */
  VOICE = 'voice',
  /** todo.txt, calendar.txt, New task: a plus, the line, and Add. */
  QUICK_ADD = 'quick-add'
}

/** Where a recording stands. */
export enum InkRecording {
  OFF = 'off',
  HELD = 'held',
  LOCKED = 'locked'
}

/** How far the finger must slide to lock (up) or cancel (toward the start), in vp. */
export class InkComposerSlide {
  static readonly LOCK: number = 60;
  static readonly CANCEL: number = 80;

  /** What a slide by (dx, dy) does while holding: 'lock', 'cancel' or ''. `rtl` mirrors the start. */
  static result(dx: number, dy: number, rtl: boolean): string {
    if (dy <= -InkComposerSlide.LOCK) {
      return 'lock';
    }
    const towardStart = rtl ? dx : -dx;
    return towardStart >= InkComposerSlide.CANCEL ? 'cancel' : '';
  }
}

/**
 * Composer (group 1, element 15): the field where a question, a line or a voice note is made.
 * HarmonyOS ladder step: native, ArkUI TextArea in a capsule with its edge, growing to six lines,
 * and round Buttons for the microphone and Send; the recording row is our own gesture. A tap on the
 * voice microphone starts a locked recording, so the screen reader can record without holding.
 */
@Component
export struct InkComposer {
  @Prop kind: InkComposerKind = InkComposerKind.CHAT;
  @Prop value: string = '';
  @Prop placeholder: ResourceStr = '';
  @Prop recording: InkRecording = InkRecording.OFF;
  @Prop seconds: number = 0;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State private slide: string = '';
  onValue: (value: string) => void = () => {};
  /** Send, or Add in the quick-add bar. */
  onSend: (value: string) => void = () => {};
  /** The chat microphone: dictate. */
  onDictate: () => void = () => {};
  onRecordStart: (locked: boolean) => void = () => {};
  onRecordLock: () => void = () => {};
  onRecordCancel: () => void = () => {};
  onRecordSend: () => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.kind === InkComposerKind.VOICE && this.recording === InkRecording.HELD) {
        // The lock pill above the held microphone.
        Row() {
          Image($r('sys.media.ohos_ic_public_arrow_up'))
            .width(TypeSize.body)
            .height(TypeSize.body)
            .fillColor(this.look().lockIcon)
        }
        .padding(Spacing.s2)
        .backgroundColor(this.look().lockFill)
        .border({ width: 1, color: this.slide === 'lock' ? this.look().lockOn : this.look().lockEdge })
        .borderRadius(Radius.full)
        .alignSelf(ItemAlign.End)
        .margin({ right: Spacing.s4 })
        .accessibilityText($r('app.string.ink_composer_lock'))
      }
      Row({ space: Spacing.s2 }) {
        if (this.kind === InkComposerKind.QUICK_ADD) {
          Image($r('sys.media.ohos_ic_public_add'))
            .width(TypeSize.title)
            .height(TypeSize.title)
            .fillColor(this.look().add)
            .accessibilityLevel('no')
        }
        if (this.recording === InkRecording.OFF) {
          this.field()
        } else {
          this.recordingRow()
        }
        this.trailing()
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
  }

  @Builder
  field() {
    TextArea({ text: this.value, placeholder: this.placeholder })
      .fontSize(TypeSize.body)
      .fontColor(this.look().value)
      .placeholderColor(this.look().placeholder)
      .caretColor(this.colors().accent)
      .backgroundColor(this.look().field)
      .border({ width: 1, color: this.look().edge })
      .borderRadius(Radius.xl)
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()), maxHeight: LineHeight.body * 6 + Spacing.s4 })
      .layoutWeight(1)
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(this.colors()))
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.placeholder))
      .onChange((v: string) => this.onValue(v))
  }

  @Builder
  recordingRow() {
    Row({ space: Spacing.s2 }) {
      Circle({ width: Spacing.s2, height: Spacing.s2 })
        .fill(this.look().recordDot)
        .accessibilityLevel('no')
      Text(InkComposerLook.time(this.seconds))
        .fontSize(TypeSize.body)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().time)
      if (this.recording === InkRecording.HELD) {
        Text(this.slide === 'cancel' ? $r('app.string.ink_composer_release_cancel') :
          $r('app.string.ink_composer_slide_lock'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.slide === 'cancel' ? this.look().cancel : this.look().hint)
          .layoutWeight(1)
          .accessibilityLevel('no')
      } else {
        Blank()
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text($r('app.string.ink_composer_cancel'))
            .fontSize(TypeSize.body)
            .fontColor(this.look().cancel)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
        }
        .backgroundColor('#00000000')
        .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
        .onClick(() => this.onRecordCancel())
      }
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .padding({ left: Spacing.s3, right: Spacing.s1 })
    .backgroundColor(this.look().field)
    .border({ width: 1, color: this.recording === InkRecording.LOCKED ? this.look().lockOn : this.look().edge })
    .borderRadius(Radius.xl)
    .accessibilityGroup(true)
    .accessibilityText(`${inkString(this.getUIContext().getHostContext(), $r('app.string.ink_composer_recording'))}, ${InkComposerLook.time(this.seconds)}`)
  }

  @Builder
  trailing() {
    if (this.kind === InkComposerKind.QUICK_ADD) {
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Text($r('app.string.ink_composer_add'))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.value.length > 0 ? this.look().add : this.colors().onSurfaceDisabled)
          .padding({ left: Spacing.s3, right: Spacing.s3 })
      }
      .backgroundColor('#00000000')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .enabled(this.available && this.value.length > 0)
      .onClick(() => this.onSend(this.value))
    } else if (this.recording === InkRecording.LOCKED || (this.kind === InkComposerKind.CHAT && this.value.length > 0)) {
      // The HarmonyOS send arrow points toward the end, left in Arabic.
      this.roundButton($r('sys.media.ohos_ic_public_arrow_right'), this.look().sendFill, this.look().sendIcon,
        $r('app.string.ink_composer_send'), () => {
          if (this.recording === InkRecording.LOCKED) {
            this.onRecordSend();
          } else {
            this.onSend(this.value);
          }
        })
    } else if (this.kind === InkComposerKind.CHAT) {
      this.roundButton($r('sys.media.ohos_ic_public_voice'), '#00000000', this.look().mic,
        $r('app.string.ink_composer_dictate'), () => this.onDictate())
    } else {
      this.voiceMic()
    }
  }

  @Builder
  roundButton(icon: Resource, fill: string, tint: string, label: Resource, tap: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image(icon)
        .width(TypeSize.title)
        .height(TypeSize.title)
        .fillColor(tint)
        .matchTextDirection(true)
        .accessibilityLevel('no')
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor(fill)
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(this.colors()))
    .accessibilityText(label)
    .onClick(tap)
  }

  /** The voice microphone: hold to talk, slide up to lock, toward the start to cancel; tap to record locked. */
  @Builder
  voiceMic() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image($r('sys.media.ohos_ic_public_voice'))
        .width(this.recording === InkRecording.HELD ? Spacing.s8 : TypeSize.title)
        .height(this.recording === InkRecording.HELD ? Spacing.s8 : TypeSize.title)
        .fillColor(this.recording === InkRecording.HELD ? this.look().recordIcon : this.look().mic)
        .accessibilityLevel('no')
    }
    .width(this.recording === InkRecording.HELD ? 72 : InkTheme.hitTarget(this.mode()))
    .height(this.recording === InkRecording.HELD ? 72 : InkTheme.hitTarget(this.mode()))
    .backgroundColor(this.recording === InkRecording.HELD ? this.look().recordFill : '#00000000')
    .animation({ duration: InkTheme.duration(200, this.mode()) })
    .enabled(this.available)
    .accessibilityText($r('app.string.ink_composer_hold'))
    .onClick(() => this.onRecordStart(true))
    .gesture(GestureGroup(GestureMode.Sequence,
      LongPressGesture({ duration: 300 })
        .onAction(() => {
          this.slide = '';
          this.onRecordStart(false);
        })
        .onActionEnd(() => this.release()),
      PanGesture({ distance: 1 })
        .onActionUpdate((e: GestureEvent) => {
          this.slide = InkComposerSlide.result(e.offsetX, e.offsetY, this.isRtl());
          if (this.slide === 'lock') {
            this.onRecordLock();
          }
        })
        .onActionEnd(() => this.release())
    ))
  }

  private release(): void {
    if (this.recording !== InkRecording.HELD) {
      return;
    }
    if (this.slide === 'cancel') {
      this.onRecordCancel();
    } else if (this.slide !== 'lock') {
      this.onRecordSend();
    }
    this.slide = '';
  }

  private isRtl(): boolean {
    return inkIsRtl();
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private colors(): ThemeColors {
    return InkTheme.colors(this.mode());
  }

  private look(): InkComposerLook {
    return InkComposerLook.of(this.colors(), this.available);
  }
}
