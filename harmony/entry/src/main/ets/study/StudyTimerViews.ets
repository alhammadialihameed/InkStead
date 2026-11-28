// SPDX-License-Identifier: GPL-3.0-or-later

import { TimerState } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { FOCUS_KEY, FocusMode } from './FocusMode';
import { emptyTimer } from './StubStudy';
import { timerVisible } from './StudyCore';
import { StudyColors } from './StudyFormat';
import { str } from './StudyText';
import {
  clockText,
  phaseTitle,
  StudyTimer,
  TIMER_STATE_KEY,
  timerSeconds,
  timerSubtitle,
  TimerPrefs
} from './StudyTimer';
import { InkMotion } from '../design/Motion';
import { inkMenu } from '../design/SheetStyle';
import { InkButton, InkButtonVariant, InkToolbarButton } from 'inkdesign';

/** Drags shorter than this keep the timer in its corner. */
const DRAG_VP = 40;

/**
 * The small floating timer (flow 6 "Review" A4) in a corner of the window. Drag it to another
 * corner; the button pauses and resumes; a long press offers skip, stop and focus mode. Put it
 * last in a Stack that covers the window.
 */
@Component
export struct StudyTimerOverlay {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp(TIMER_STATE_KEY) @Watch('onState') timer: TimerState = emptyTimer();
  @StorageProp(FOCUS_KEY) focus: boolean = false;
  @State corner: number = 3;
  @State now: number = Date.now();
  @State menuOpen: boolean = false;
  private ticker: number = -1;
  private dragX: number = 0;
  private dragY: number = 0;

  aboutToAppear(): void {
    this.corner = TimerPrefs.corner(getContext(this));
    this.onState();
  }

  aboutToDisappear(): void {
    clearInterval(this.ticker);
  }

  /** Ticks once a second while a phase runs; a phase that reached 0 is settled. */
  onState(): void {
    clearInterval(this.ticker);
    this.ticker = -1;
    this.now = Date.now();
    if (!this.timer.running || this.timer.paused) {
      return;
    }
    this.ticker = setInterval(() => {
      this.now = Date.now();
      if (this.timer.phase !== 'stopwatch' && timerSeconds(this.timer, this.now, StudyTimer.readAtMs()) === 0) {
        clearInterval(this.ticker);
        this.ticker = -1;
        StudyTimer.refresh();
      }
    }, 1000);
  }

  build() {
    Stack({ alignContent: this.alignment() }) {
      if (timerVisible(this.timer)) {
        // The timer pops in where it sits, as a popover does (design/motion.md), and the same
        // way out when it stops.
        Column() {
          this.pill()
        }
        .transition(InkMotion.pop())
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
    // Clear of the title bars at the top and the pen tray at the bottom.
    .padding({ left: Spacing.s4, right: Spacing.s4, top: 72, bottom: 96 })
  }

  @Builder
  pill() {
    Row({ space: Spacing.s3 }) {
      if (this.timer.running) {
        Progress({ value: this.progress(), total: 100, type: ProgressType.Ring })
          .width(26)
          .height(26)
          .color(this.timer.phase === 'focus' ? this.c().accent : StudyColors.of(this.c()).good)
          .backgroundColor(this.c().outline)
          .style({ strokeWidth: 3 })
        Column() {
          Text(clockText(timerSeconds(this.timer, this.now, StudyTimer.readAtMs())))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontFeature('"tnum" on')
            .fontColor(this.c().onSurface)
            .id('timerTime')
          Text(this.timer.paused ? str(getContext(this), $r('app.string.timer_paused')) :
            timerSubtitle(getContext(this), this.timer))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: 220 })

        InkToolbarButton({
          icon: this.timer.paused ? IconPaths.play : IconPaths.pause,
          label: this.timer.paused ? $r('app.string.timer_resume') : $r('app.string.timer_pause'),
          controlId: 'timerPause',
          onTap: () => {
            if (this.timer.paused) {
              StudyTimer.resume();
            } else {
              StudyTimer.pause();
            }
          }
        })
      } else {
        InkIcon({ path: KIcons.timer, color: this.c().onSurfaceMuted, iconSize: 20 })
        Text($r('app.string.timer_next', phaseTitle(getContext(this), this.timer.next)))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
        InkButton({
          label: $r('app.string.timer_start'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'timerStartNext',
          onTap: () => StudyTimer.start(this.timer.next, this.timer.subject)
        })
          .margin({ right: Spacing.s1 })
      }
    }
    .constraintSize({ minHeight: 52 })
    .padding({ left: Spacing.s3, right: Spacing.s1, top: Spacing.s1, bottom: Spacing.s1 })
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.full })
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .hitTestBehavior(HitTestMode.Default)
    .gesture(GestureGroup(GestureMode.Exclusive,
      LongPressGesture().onAction(() => {
        this.menuOpen = true;
      }),
      PanGesture({ distance: 8 })
        .onActionStart(() => {
          this.dragX = 0;
          this.dragY = 0;
        })
        .onActionUpdate((e: GestureEvent) => {
          this.dragX = e.offsetX;
          this.dragY = e.offsetY;
        })
        .onActionEnd(() => this.moveCorner())))
    .bindMenu($$this.menuOpen, this.menu(), inkMenu())
    .accessibilityGroup(true)
    .id('timerPill')
  }

  @Builder
  menu() {
    Menu() {
      if (this.timer.running) {
        MenuItem({ content: $r('app.string.timer_skip') }).onClick(() => StudyTimer.skip())
      }
      MenuItem({ content: $r('app.string.timer_stop') }).onClick(() => StudyTimer.stop()).id('timerStop')
      if (FocusMode.offered()) {
        MenuItem({ content: this.focus ? $r('app.string.focus_leave') : $r('app.string.focus_mode') })
          .onClick(() => FocusMode.toggle())
      }
    }
  }

  private progress(): number {
    if (this.timer.phase === 'stopwatch' || this.timer.durationMs <= 0) {
      return 100;
    }
    const left = timerSeconds(this.timer, this.now, StudyTimer.readAtMs()) * 1000;
    return Math.max(0, Math.min(100, 100 * left / this.timer.durationMs));
  }

  private alignment(): Alignment {
    switch (this.corner) {
      case 0:
        return Alignment.TopStart;
      case 1:
        return Alignment.TopEnd;
      case 2:
        return Alignment.BottomStart;
      default:
        return Alignment.BottomEnd;
    }
  }

  /** Start and end follow the layout direction. */
  private moveCorner(): void {
    let c = this.corner;
    const towardsEnd = this.layoutRtl ? this.dragX < 0 : this.dragX > 0;
    if (Math.abs(this.dragX) > DRAG_VP) {
      c = (c & 2) | (towardsEnd ? 1 : 0);
    }
    if (Math.abs(this.dragY) > DRAG_VP) {
      c = (c & 1) | (this.dragY > 0 ? 2 : 0);
    }
    this.corner = c;
    TimerPrefs.setCorner(getContext(this), c);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The small button to leave focus mode, at the top of the window (LRN-10 step 6). */
@Component
export struct LeaveFocusButton {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp(FOCUS_KEY) focus: boolean = false;

  build() {
    Column() {
      if (this.focus) {
        // Flow 6 F3 (Ali, 26 Nov 2026): the quiet screen keeps one line that says what Focus does, with Leave focus
        // at its end.
        Row({ space: Spacing.s2 }) {
          InkIcon({ path: KIcons.zap, color: this.c().onSurfaceMuted, iconSize: 16 })
          Text($r('app.string.focus_banner_line'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(2)
            .flexShrink(1)
            .id('focusBanner')
          Text($r('app.string.focus_leave'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().accent)
            .constraintSize({ minHeight: 40 })
            .onClick(() => FocusMode.request(false))
            .responseRegion([{ x: 0, y: -4, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .accessibilityText($r('app.string.focus_leave'))
            .id('focusLeave')
        }
        .constraintSize({ minHeight: 40, maxWidth: 560 })
        .padding({ left: Spacing.s3, right: Spacing.s3 })
        .backgroundColor(this.c().surfaceRaised)
        .opacity(0.92)
        .borderRadius(Radius.full)
        .margin({ top: Spacing.s3 })
        .transition(InkMotion.slide(TransitionEdge.TOP))
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** "Start study timer" for a subject and "Focus mode", for the editors' menus. */
@Builder
export function timerMenuItems(subject: string) {
  MenuItem({ content: $r('app.string.timer_start_study') })
    .onClick(() => StudyTimer.start('focus', subject))
    .id('editorStudyTimer')
  if (FocusMode.offered()) {
    MenuItem({ content: $r('app.string.focus_mode') })
      .onClick(() => FocusMode.request(true))
      .id('editorFocus')
  }
}
