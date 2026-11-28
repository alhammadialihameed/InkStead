// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from './SheetStyle';
import { componentSnapshot, curves, promptAction } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { settings } from '@kit.BasicServicesKit';
import { DisplaySettings } from '../common/DisplaySettings';
import { Ink, Motion, MotionNamed } from './Tokens';
import { DEFAULT_COLOR_MODE, inkColors } from './Theme';

/*
 * Hand-written glue around the named animations in the generated Tokens.ets (design/motion.md).
 * Every animation in the app goes through here, so the iPad, Android and HarmonyOS apps move
 * with the same durations, curves and springs.
 *
 * Reduced motion: e-ink mode and an animator duration scale of 0 in the system settings (the
 * developer options' "animation scale off", which the accessibility settings also use) make
 * every change happen at once, as on Android.
 */

/** A named animation's duration in ms: 0 when animations are off. */
export function motionDuration(named: MotionNamed, off: boolean): number {
  return off ? 0 : named.duration;
}

/**
 * Recent shelf (design/motion.md): where the row settles after a fling, the card edge nearest to
 * `offset` for cards `step` apart, kept inside 0 and `maxOffset`.
 */
export function shelfSnapOffset(offset: number, step: number, maxOffset: number): number {
  if (step <= 0) {
    return offset;
  }
  return Math.max(0, Math.min(maxOffset, Math.round(offset / step) * step));
}

/** True when the shelf only changed its order, so the cards slide to their places. */
export function shelfReordered(before: string[], after: string[]): boolean {
  if (before.length !== after.length || before.join('\n') === after.join('\n')) {
    return false;
  }
  const sorted = (keys: string[]): string => keys.slice().sort().join('\n');
  return sorted(before) === sorted(after);
}

/** Whether animations are off for an e-ink mode and a system animator duration scale. */
export function motionOff(eink: boolean, systemScale: number): boolean {
  return eink || systemScale <= 0;
}

/**
 * Flow 8: whether the app shows changes at once. E-ink always; Reduce motion "On" always; "Off"
 * (a11y.reduceMotionOff) moves even when the system's animations are off; "System" follows the system.
 */
export function motionStill(eink: boolean, systemScale: number, reduce: boolean, forceOn: boolean): boolean {
  if (eink || reduce) {
    return true;
  }
  return !forceOn && motionOff(false, systemScale);
}

export class InkMotion {
  private static systemScale: number = 1;
  /** Settings › Accessibility › Reduce motion (flow 8): nothing slides or zooms. */
  static reduce: boolean = false;
  /** Reduce motion "Off" (synced a11y.reduceMotionOff): the app moves even when the system's animations are off. */
  static forceOn: boolean = false;

  /** Reads the system's animator duration scale; EntryAbility calls it on every foreground. */
  static readSystemScale(context: common.Context): void {
    try {
      const value = Number(settings.getValueSync(context, settings.display.ANIMATOR_DURATION_SCALE, '1'));
      InkMotion.systemScale = isNaN(value) ? 1 : value;
    } catch (e) {
      InkMotion.systemScale = 1;
    }
  }

  /** E-ink mode or animations off in the system: every change shows at once. */
  static isOff(): boolean {
    return motionStill(DisplaySettings.eink(), InkMotion.systemScale, InkMotion.reduce, InkMotion.forceOn);
  }

  /** The named animation's curve: its spring, or its cubic-bezier for things arriving. */
  static curve(named: MotionNamed): ICurve {
    const s = named.spring;
    if (s !== undefined) {
      return curves.springMotion(s.response, s.dampingFraction);
    }
    const c = named.curve;
    return curves.cubicBezierCurve(c.x1, c.y1, c.x2, c.y2);
  }

  /** The curve for things leaving for good. */
  static exitCurve(named: MotionNamed): ICurve {
    if (named.spring !== undefined) {
      return InkMotion.curve(named);
    }
    const c = named.exit;
    return curves.cubicBezierCurve(c.x1, c.y1, c.x2, c.y2);
  }

  /** animateTo / .animation parameters for a change. */
  static param(named: MotionNamed): AnimateParam {
    return { duration: motionDuration(named, InkMotion.isOff()), curve: InkMotion.curve(named) };
  }

  /** Parameters for something leaving for good. */
  static exitParam(named: MotionNamed): AnimateParam {
    return { duration: motionDuration(named, InkMotion.isOff()), curve: InkMotion.exitCurve(named) };
  }

  /** animateTo with a named animation; the change happens at once when animations are off. */
  static animate(named: MotionNamed, change: () => void): void {
    if (InkMotion.isOff()) {
      change();
      return;
    }
    animateTo(InkMotion.param(named), change);
  }

  /**
   * Recent shelf: after a fling stops, the row settles on the nearest card with `recent-shelf`
   * (spring-smooth), so no card stays cut in half at the leading edge. The end of the row stays.
   */
  static settleShelf(scroller: Scroller, step: number): void {
    if (scroller.isAtEnd()) {
      return;
    }
    const x = scroller.currentOffset().xOffset;
    const target = shelfSnapOffset(x, step, Number.MAX_VALUE);
    if (Math.abs(target - x) < 0.5) {
      return;
    }
    if (InkMotion.isOff()) {
      scroller.scrollTo({ xOffset: target, yOffset: 0 });
      return;
    }
    scroller.scrollTo({
      xOffset: target,
      yOffset: 0,
      animation: { duration: Motion.recentShelf.duration, curve: InkMotion.curve(Motion.recentShelf) }
    });
  }

  // Every effect is made fresh: animation() and combine() change the effect they are called on,
  // and the static TransitionEffect.OPACITY is shared by the whole app.

  /** Slides in from an edge and fades in; leaves the same way with the exit curve. */
  static slide(edge: TransitionEdge, named: MotionNamed = Motion.bar): TransitionEffect {
    if (InkMotion.isOff()) {
      return TransitionEffect.IDENTITY;
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.move(edge).combine(TransitionEffect.opacity(0)).animation(InkMotion.param(named)),
      TransitionEffect.move(edge).combine(TransitionEffect.opacity(0)).animation(InkMotion.exitParam(named))
    );
  }

  /** Popovers and menus: fade in and grow from scale-enter. */
  static pop(): TransitionEffect {
    if (InkMotion.isOff()) {
      return TransitionEffect.IDENTITY;
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.scale({ x: Motion.scaleEnter, y: Motion.scaleEnter })
        .combine(TransitionEffect.opacity(0)).animation(InkMotion.param(Motion.popover)),
      TransitionEffect.scale({ x: Motion.scaleEnter, y: Motion.scaleEnter })
        .combine(TransitionEffect.opacity(0)).animation(InkMotion.exitParam(Motion.popover))
    );
  }

  /** A change in place, by default the crossfade. */
  static fade(named: MotionNamed = Motion.crossfade): TransitionEffect {
    if (InkMotion.isOff()) {
      return TransitionEffect.IDENTITY;
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.opacity(0).animation(InkMotion.param(named)),
      TransitionEffect.opacity(0).animation(InkMotion.exitParam(named))
    );
  }
}

/*
 * Full screens over the library (design/motion.md, "Sheet"): Settings and the screens opened from
 * the sidebar slide up over the library, the pages of Settings come in from the end edge, and Back
 * reverses it. The library stays until the move has finished (hold).
 */
export class InkScreens {
  /** A full screen entering or leaving: from the bottom over the library, from the end over Settings. */
  static screen(overSettings: boolean): TransitionEffect {
    return InkMotion.slide(overSettings ? TransitionEdge.END : TransitionEdge.BOTTOM, Motion.sheet);
  }

  /** What a full screen covers stays on screen until the screen has moved in. */
  static hold(): TransitionEffect {
    if (InkMotion.isOff()) {
      return TransitionEffect.IDENTITY;
    }
    // An effect that changes nothing visible keeps the node for the length of the move.
    return TransitionEffect.asymmetric(
      TransitionEffect.IDENTITY,
      TransitionEffect.opacity(0.99).animation(InkMotion.exitParam(Motion.sheet))
    );
  }
}

/*
 * Rule 4 of design/motion.md: nothing on the canvas animates while the pen is down, and toasts
 * wait. The canvases set InkPen.down; InkPen.toast shows a toast once the pen has lifted.
 */
export class InkPen {
  private static isDown: boolean = false;

  static down(): boolean {
    return InkPen.isDown;
  }

  static setDown(down: boolean): void {
    InkPen.isDown = down;
  }

  /** Calls `then` once no pen is down on a canvas. */
  static whenLifted(then: () => void): void {
    if (!InkPen.isDown) {
      then();
      return;
    }
    setTimeout(() => InkPen.whenLifted(then), PEN_POLL_MS);
  }

  /** A toast for duration-toast-hold, once the pen has lifted. */
  static toast(message: ResourceStr): void {
    InkPen.whenLifted(() => {
      try {
        inkToast({ message: message, duration: Motion.toastHold });
      } catch (e) {
        // No window to show it in (the editor closed meanwhile).
      }
    });
  }
}

const PEN_POLL_MS: number = 50;

/** A rectangle on the page, in vp. */
export class InkRect {
  x: number;
  y: number;
  width: number;
  height: number;

  constructor(x: number, y: number, width: number, height: number) {
    this.x = x;
    this.y = y;
    this.width = width;
    this.height = height;
  }
}

/** The rectangle `t` (0 to 1) of the way from `a` to `b`. */
export function lerpRect(a: InkRect, b: InkRect, t: number): InkRect {
  return new InkRect(
    a.x + (b.x - a.x) * t,
    a.y + (b.y - a.y) * t,
    a.width + (b.width - a.width) * t,
    a.height + (b.height - a.height) * t
  );
}

/** Where a page grows from when its tile is not on screen: the middle, at scale-enter. */
export function centreRect(full: InkRect): InkRect {
  const inset = (1 - Motion.scaleEnter) / 2;
  return new InkRect(full.x + full.width * inset, full.y + full.height * inset,
    full.width * Motion.scaleEnter, full.height * Motion.scaleEnter);
}

/*
 * Open notebook (design/motion.md): the tile grows into the page, the toolbar and template follow
 * once it has landed, and it reverses on close. The page (an XComponent) never moves: a snapshot
 * of the library lies over the editor, which is already there and takes input, while a page grows
 * out of the tile; the first touch ends it, so the pen never waits. The library's tiles say where
 * they are.
 */
export class InkOpen {
  private static sources: Map<string, InkRect> = new Map<string, InkRect>();

  /** The tile of `path` is at `area` (from onAreaChange). */
  static place(path: string, area: Area): void {
    InkOpen.sources.set(path, new InkRect(Number(area.globalPosition.x ?? 0), Number(area.globalPosition.y ?? 0),
      Number(area.width), Number(area.height)));
  }

  static sourceOf(path: string): InkRect | undefined {
    return InkOpen.sources.get(path);
  }
}

/** Reminder (design/motion.md): the bell's two swings, in degrees, back to rest. */
const BELL_SWING: number[] = [14, -12, 8, -5, 0];

export class InkSmall {
  /** Swings a bell twice: `set` receives the angle for each keyframe. */
  static swingBell(context: UIContext, set: (angle: number) => void): void {
    if (InkMotion.isOff()) {
      return;
    }
    const step = Motion.reminder.duration / BELL_SWING.length;
    const curve = InkMotion.curve(Motion.reminder);
    context.keyframeAnimateTo({ iterations: 1 }, BELL_SWING.map((angle: number) => {
      const frame: KeyframeState = { duration: step, curve: curve, event: () => set(angle) };
      return frame;
    }));
  }

  /**
   * Something landing when it first appears, with a spring of its own: the streak after the last
   * card of a session (spring-bouncy). It fades in and grows from scale-enter.
   */
  static lands(named: MotionNamed): TransitionEffect {
    if (InkMotion.isOff()) {
      return TransitionEffect.IDENTITY;
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.scale({ x: Motion.scaleEnter, y: Motion.scaleEnter })
        .combine(TransitionEffect.opacity(0)).animation(InkMotion.param(named)),
      TransitionEffect.IDENTITY
    );
  }

  /**
   * Rolling count: a number rolls up to a higher value (the new one from below, the old one out
   * at the top) and down to a lower one, by its own height.
   */
  static roll(up: boolean): TransitionEffect {
    if (InkMotion.isOff()) {
      return TransitionEffect.IDENTITY;
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ y: up ? '100%' : '-100%' }).combine(TransitionEffect.opacity(0))
        .animation(InkMotion.param(Motion.rollingCount)),
      TransitionEffect.translate({ y: up ? '-100%' : '100%' }).combine(TransitionEffect.opacity(0))
        .animation(InkMotion.param(Motion.rollingCount))
    );
  }
}

/**
 * Theme switch (design/motion.md): a snapshot of the app in the old theme fades into the new one.
 * The page shows the cover (pages/Index.ets) when `inkstead.themeSwitch` changes.
 */
export class InkThemeSwitch {
  static cover: image.PixelMap | undefined = undefined;

  /** Takes the snapshot, then calls `change`; at once when animations are off. */
  static run(change: () => void): void {
    if (InkMotion.isOff()) {
      change();
      return;
    }
    componentSnapshot.get('inkRoot', (error: Error, picture: image.PixelMap) => {
      if (!error && picture !== undefined && picture !== null) {
        InkThemeSwitch.cover?.release();
        InkThemeSwitch.cover = picture;
        AppStorage.setOrCreate<number>('inkstead.themeSwitch', (AppStorage.get<number>('inkstead.themeSwitch') ?? 0) + 1);
      }
      change();
    });
  }
}

/** A number that rolls to its new value (Rolling count). */
@Component
export struct RollingCount {
  @Prop @Watch('changed') value: number = 0;
  @Prop label: string = '';
  @Prop fontSize: number = 12;
  @Prop fontWeight: number = 400;
  @Prop fontColor: ResourceColor = Ink.inkBlack;
  @State private up: boolean = true;
  private last: number = 0;

  aboutToAppear(): void {
    this.last = this.value;
  }

  changed(): void {
    this.up = this.value > this.last;
    this.last = this.value;
  }

  build() {
    Stack() {
      ForEach([this.label], (text: string) => {
        Text(text)
          .fontSize(this.fontSize)
          .fontWeight(this.fontWeight)
          .fontColor(this.fontColor)
          .transition(InkSmall.roll(this.up))
      }, (text: string) => text)
    }
    .clip(true)
  }
}

/**
 * Loader (design/motion.md): the outline of the mark drawn as one stroke in 1200 ms, then the door
 * filling with yellow, again while the wait lasts. Still when animations are off.
 */
@Component
export struct InkLoader {
  @Prop loaderSize: number = 64;
  @Prop markColor: ResourceColor = inkColors(DEFAULT_COLOR_MODE).accent;
  @State private drawn: number = 0;
  @State private filled: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    if (InkMotion.isOff()) {
      this.drawn = 1;
      this.filled = 1;
      return;
    }
    this.cycle();
  }

  aboutToDisappear(): void {
    clearTimeout(this.timer);
  }

  private cycle(): void {
    this.drawn = 0;
    this.filled = 0;
    animateTo({ duration: LOADER_DRAW_MS, curve: InkMotion.curve(Motion.scroll) }, () => {
      this.drawn = 1;
    });
    animateTo({ duration: Motion.long, delay: LOADER_DRAW_MS, curve: InkMotion.curve(Motion.crossfade) }, () => {
      this.filled = 1;
    });
    this.timer = setTimeout(() => this.cycle(), LOADER_DRAW_MS + Motion.long * 2);
  }

  build() {
    // The mark's paths (design/logo/inkstead-mark.svg) in a 120 by 120 box.
    Shape() {
      Path()
        .commands('M32 96V58A28 28 0 0 1 88 58V96Z')
        .fillOpacity(0)
        .stroke(this.markColor)
        .strokeWidth(4)
        .strokeLineJoin(LineJoinStyle.Round)
        .strokeLineCap(LineCapStyle.Round)
        .strokeDashArray([ARCH_LENGTH, ARCH_LENGTH])
        .strokeDashOffset(ARCH_LENGTH * (1 - this.drawn))
      Path()
        .commands('M52 96V72A8 8 0 0 1 68 72V96Z')
        .fill(Ink.hlYellow)
        .fillOpacity(this.filled)
    }
    .viewPort({ x: 0, y: 0, width: 120, height: 120 })
    .width(this.loaderSize)
    .height(this.loaderSize)
    .accessibilityLevel('no')
  }
}

const LOADER_DRAW_MS: number = 1200;
/** The arch's outline: two sides, the half circle and the base, in the 120 box. */
const ARCH_LENGTH: number = 38 + 38 + Math.PI * 28 + 56;
