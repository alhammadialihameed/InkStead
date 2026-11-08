// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { mapThrough, PRESSURE_CHOICES, stubCurveName, stubCurveTable } from '../main/ets/common/PenPressure';
import { fileName, stubImageEmbedAt } from '../main/ets/markdown/NoteImages';
import { settingsIndex, SettingsEntry } from '../main/ets/components/SettingsSearch';

// Before 1.0: the pressure curve (PEN-03) and dragging an image out of a note (M9).
export default function editorExtrasTest() {
  describe('EditorExtras', () => {
    it('presetsShapeThePressure', 0, () => {
      const light = stubCurveTable('light');
      const standard = stubCurveTable('default');
      const firm = stubCurveTable('firm');
      expect(Math.abs(mapThrough(standard, 0.25) - 0.25) < 0.001).assertTrue();
      expect(Math.abs(mapThrough(light, 0.25) - 0.5) < 0.01).assertTrue();
      expect(Math.abs(mapThrough(firm, 0.5) - 0.25) < 0.01).assertTrue();
      expect(firm[0]).assertEqual(0);
      expect(firm[firm.length - 1]).assertEqual(1);
      // Over the top is the maximum; a finger's -1 stays -1.
      expect(Math.abs(mapThrough(firm, 1.4) - 1) < 0.0001).assertTrue();
      expect(mapThrough(firm, -1)).assertEqual(-1);
    });

    it('olderNamesAndCustomCurvesReadAsTheCoreSays', 0, () => {
      expect(stubCurveName('soft')).assertEqual('light');
      expect(stubCurveName('normal')).assertEqual('default');
      expect(stubCurveName('FIRM')).assertEqual('firm');
      expect(stubCurveName('custom:0,0.6,0.4,1')).assertEqual('custom');
      expect(stubCurveName('bouncy')).assertEqual('default');
      expect(PRESSURE_CHOICES.join(',')).assertEqual('light,default,firm');
    });

    it('settingsSearchFindsThePressureCurve', 0, () => {
      expect(settingsIndex().some((e: SettingsEntry) => e.target === 'pen/pressure')).assertTrue();
    });

    it('theImageEmbedAtTheCaretIsFound', 0, () => {
      const text = 'Intro\n\n![[photo.png|300]]\n\nSee ![sketch](img/Sketch.JPG) and [[Other note]].\n![[notes.pdf]]';
      const wiki = text.indexOf('![[photo.png|300]]');
      const e = stubImageEmbedAt(text, wiki + 3);
      expect(e?.target).assertEqual('photo.png');
      expect(e?.start).assertEqual(wiki);
      expect(e?.end).assertEqual(wiki + 18);
      expect(stubImageEmbedAt(text, text.indexOf('sketch]') + 2)?.target).assertEqual('img/Sketch.JPG');
      expect(stubImageEmbedAt(text, 2) === undefined).assertTrue();
      expect(stubImageEmbedAt(text, text.indexOf('notes.pdf')) === undefined).assertTrue();
      expect(stubImageEmbedAt(text, text.indexOf('Other note')) === undefined).assertTrue();
      expect(fileName('/lib/img/Sketch.JPG')).assertEqual('Sketch.JPG');
    });
  });
}
