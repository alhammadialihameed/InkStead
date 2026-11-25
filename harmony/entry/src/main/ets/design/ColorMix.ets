// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * A lighter or fainter shade of a color as one solid color: `color` mixed into `base` (the surface
 * it sits on) by `amount` (0 = base, 1 = color). The contrast rule (#237) asks for solid colors,
 * not opacity on tokens: what is behind can't change the shade, and the contrast checks hold.
 * Takes '#RRGGBB' or ArkUI's '#AARRGGBB' (the alpha is left out); gives '#RRGGBB'. A color it
 * can't read gives `base`.
 */
export function solidMix(color: string, base: string, amount: number): string {
  const a = rgbOf(color);
  const b = rgbOf(base);
  if (a === undefined || b === undefined) {
    return base;
  }
  const t = Math.max(0, Math.min(1, amount));
  const mixed = [0, 1, 2].map((i: number) => Math.round(b[i] + (a[i] - b[i]) * t));
  return `#${mixed.map((v: number) => v.toString(16).toUpperCase().padStart(2, '0')).join('')}`;
}

function rgbOf(color: string): number[] | undefined {
  const hex = color.startsWith('#') ? color.substring(1) : color;
  const rgb = hex.length === 8 ? hex.substring(2) : hex;
  if (rgb.length !== 6 || !/^[0-9a-fA-F]{6}$/.test(rgb)) {
    return undefined;
  }
  return [0, 2, 4].map((i: number) => parseInt(rgb.substring(i, i + 2), 16));
}
