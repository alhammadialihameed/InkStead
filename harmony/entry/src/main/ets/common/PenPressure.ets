// SPDX-License-Identifier: GPL-3.0-or-later

import inkstead from 'libinkstead_ohos.so';
import { DeviceSettings } from './DeviceSettings';

/**
 * The pressure curve (PEN-03): Settings › Pen and handwriting › Pressure. A setting of this
 * tablet, because every pen feels different. The core owns the curve; the canvas maps each pen
 * sample through a lookup table of it before the core stores the stroke, so the curve changes new
 * strokes only and every device sees the same line.
 */
export type PressureCurveChoice = 'light' | 'default' | 'firm';

export const PRESSURE_CHOICES: PressureCurveChoice[] = ['light', 'default', 'firm'];
export const PRESSURE_CURVE_KEY: string = 'pen.pressureCurve';
const STEPS: number = 128;

function hasNative(): boolean {
  return inkstead !== undefined && typeof inkstead.pressureCurveSamples === 'function' &&
    typeof inkstead.pressureCurveName === 'function';
}

/** The card a stored value belongs to, by the core's rule (exported for the tests). */
export function stubCurveName(curve: string): string {
  const c = curve.trim().toLowerCase();
  if (c === 'light' || c === 'soft') {
    return 'light';
  }
  if (c === 'firm') {
    return 'firm';
  }
  return c.startsWith('custom:') ? 'custom' : 'default';
}

/** The presets without the core; a custom curve reads as the pen measures. */
export function stubCurveTable(curve: string): number[] {
  const name = stubCurveName(curve);
  const out: number[] = [];
  for (let i = 0; i <= STEPS; i++) {
    const x = i / STEPS;
    out.push(name === 'light' ? Math.sqrt(x) : name === 'firm' ? x * x : x);
  }
  return out;
}

/** p (0 to 1) through a table of the curve; negative (no pressure) stays as it is. */
export function mapThrough(table: number[], p: number): number {
  if (isNaN(p) || p < 0) {
    return p;
  }
  const x = Math.min(p, 1) * (table.length - 1);
  const i = Math.min(Math.floor(x), table.length - 2);
  const f = x - i;
  return table[i] + (table[i + 1] - table[i]) * f;
}

export class PenPressure {
  private static table: number[] = stubCurveTable('default');
  private static loaded: boolean = false;

  /** The stored curve as the core writes it. */
  static stored(): string {
    const v = DeviceSettings.readString(PRESSURE_CURVE_KEY);
    return v.length > 0 ? v : 'default';
  }

  /** The card that shows as chosen; null for a custom curve. */
  static choice(): PressureCurveChoice | null {
    const name = hasNative() ? inkstead.pressureCurveName(PenPressure.stored()) : stubCurveName(PenPressure.stored());
    return PRESSURE_CHOICES.indexOf(name as PressureCurveChoice) >= 0 ? name as PressureCurveChoice : null;
  }

  static set(choice: PressureCurveChoice): void {
    DeviceSettings.write(PRESSURE_CURVE_KEY, choice);
    AppStorage.setOrCreate('inkstead.pressureCurve', choice);
    PenPressure.table = PenPressure.tableFor(choice);
    PenPressure.loaded = true;
  }

  /** The curve's values at evenly spaced points from 0 to 1. */
  static tableFor(curve: string): number[] {
    if (hasNative()) {
      const xy = inkstead.pressureCurveSamples(curve, STEPS + 1);
      if (xy.length === 2 * (STEPS + 1)) {
        const out: number[] = [];
        for (let i = 0; i <= STEPS; i++) {
          out.push(Math.max(0, Math.min(1, xy[2 * i + 1])));
        }
        return out;
      }
    }
    return stubCurveTable(curve);
  }

  /** A pen pressure (0 to 1) through this tablet's curve. */
  static map(p: number): number {
    if (!PenPressure.loaded) {
      PenPressure.table = PenPressure.tableFor(PenPressure.stored());
      PenPressure.loaded = true;
    }
    return mapThrough(PenPressure.table, p);
  }
}
