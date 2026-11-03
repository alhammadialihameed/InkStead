// SPDX-License-Identifier: GPL-3.0-or-later

import { curves } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { settings } from '@kit.BasicServicesKit';
import { DisplaySettings } from '../common/DisplaySettings';
import { Motion, MotionNamed } from './Tokens';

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

/** Whether animations are off for an e-ink mode and a system animator duration scale. */
export function motionOff(eink: boolean, systemScale: number): boolean {
  return eink || systemScale <= 0;
}

export class InkMotion {
  private static systemScale: number = 1;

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
    return motionOff(DisplaySettings.eink(), InkMotion.systemScale);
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
