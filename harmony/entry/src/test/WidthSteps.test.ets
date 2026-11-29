// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  DEFAULT_PEN_WIDTHS, ERASER_RADII, ERASER_SIZES_MM, mmToPt, PEN_TOOLS, penIndex, widthOptions, widthOptionsMm,
  widthRangeMm, widthStep
} from '../main/ets/editor/PenState';

/** The table of docs/spec/tools/width-steps.md: thin, default (middle) and thick in mm. */
const STEPS: Map<string, string> = new Map<string, string>([
  ['ballpoint', '0.3 0.5 1'],
  ['fountain', '0.5 0.7 1.4'],
  ['pencil', '0.3 0.6 1.2'],
  ['highlighter', '3 5 8'],
  ['calligraphy', '1 2 4'],
  ['softpaint', '2 4 8'],
  ['brush', '0.8 1.5 3'],
  ['tape', '5 8 12'],
  ['watercolor', '8 14 20']
]);

function near(a: number, b: number): boolean {
  return Math.abs(a - b) < 0.001;
}

export default function widthStepsTest() {
  describe('WidthSteps', () => {
    it('everyPenHasTheTablesThreeSteps', 0, () => {
      STEPS.forEach((mm: string, pen: string) => {
        expect(`${pen}: ${widthOptionsMm(pen).join(' ')}`).assertEqual(`${pen}: ${mm}`);
        // Thin to thick.
        const w = widthOptionsMm(pen);
        expect(w[0] < w[1] && w[1] < w[2]).assertTrue();
      });
      // Every pen of the pen box is in the table.
      PEN_TOOLS.forEach((pen: string) => {
        expect(`${pen}: ${STEPS.has(pen)}`).assertEqual(`${pen}: true`);
      });
    });

    it('eachPenStartsOnItsMiddleStep', 0, () => {
      PEN_TOOLS.forEach((pen: string) => {
        expect(`${pen}: ${widthStep(pen, DEFAULT_PEN_WIDTHS[penIndex(pen)])}`).assertEqual(`${pen}: 1`);
      });
    });

    it('theStepsAreKeptInPoints', 0, () => {
      STEPS.forEach((mm: string, pen: string) => {
        const pt = widthOptions(pen);
        widthOptionsMm(pen).forEach((m: number, i: number) => {
          expect(near(pt[i], mmToPt(m))).assertTrue();
          expect(widthStep(pen, mmToPt(m))).assertEqual(i);
        });
      });
      // 1 mm is 72 / 25.4 pt.
      expect(near(mmToPt(25.4), 72)).assertTrue();
    });

    it('aWidthFromTheSliderMarksNoStep', 0, () => {
      // A pen picked again keeps its last width, which may be none of the three: then no step is marked.
      expect(widthStep('ballpoint', mmToPt(0.7))).assertEqual(-1);
      expect(widthStep('pencil', mmToPt(2.5))).assertEqual(-1);
      expect(widthStep('highlighter', mmToPt(12))).assertEqual(-1);
      // The fountain's thin step is the ballpoint's middle one, but each pen reads its own steps.
      expect(widthStep('fountain', mmToPt(0.5))).assertEqual(0);
      expect(widthStep('ballpoint', mmToPt(0.5))).assertEqual(1);
    });

    it('theWidthSliderHasThePensRange', 0, () => {
      expect(widthRangeMm('ballpoint').join(' ')).assertEqual('0.1 20');
      expect(widthRangeMm('watercolor').join(' ')).assertEqual('0.1 20');
      expect(widthRangeMm('highlighter').join(' ')).assertEqual('1 30');
      expect(widthRangeMm('tape').join(' ')).assertEqual('3 30');
      // Every step lies inside its slider's range.
      STEPS.forEach((mm: string, pen: string) => {
        const r = widthRangeMm(pen);
        widthOptionsMm(pen).forEach((m: number) => {
          expect(`${pen} ${m}: ${m >= r[0] && m <= r[1]}`).assertEqual(`${pen} ${m}: true`);
        });
      });
    });

    it('theEraserKeepsItsOwnThreeSizes', 0, () => {
      // PEN-10: 2, 5 and 12 mm across, the middle one first; the eraser works with the radius in pt.
      expect(ERASER_SIZES_MM.join(' ')).assertEqual('2 5 12');
      expect(ERASER_RADII.length).assertEqual(3);
      ERASER_SIZES_MM.forEach((mm: number, i: number) => {
        expect(near(ERASER_RADII[i] * 2, mmToPt(mm))).assertTrue();
      });
    });
  });
}
