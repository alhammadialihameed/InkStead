// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  InkButtonLook,
  InkButtonVariant,
  InkCheckboxLook,
  InkDesign,
  InkGalleryCatalog,
  InkSwitchLook,
  InkTheme,
  ThemeColors,
  themeColors,
  ThemeId,
  themeIds
} from 'inkdesign';

// The element tokens of design/elements/<id>.json, theme by theme: each part of each state has the
// shared token its element token points to.
export default function inkDesignTest() {
  describe('InkDesign', () => {
    it('theAppReachesTheLibrary', 0, () => {
      // #240: the design system's code library is its own HAR module the app depends on.
      expect(InkDesign.ELEMENTS_DIR).assertEqual('design/elements');
    });

    it('everyThemeHasItsColorMode', 0, () => {
      // The six themes of design/tokens, each reachable by an element's `theme` and by the app's mode.
      expect(InkTheme.IDS.length).assertEqual(6);
      themeIds.forEach((id: ThemeId) => {
        expect(InkTheme.IDS.indexOf(id) >= 0).assertTrue();
        expect(InkTheme.colors(InkTheme.modeOf(id))).assertEqual(themeColors(id));
      });
      expect(InkTheme.colors(InkTheme.modeFor('', InkTheme.HC_DARK))).assertEqual(themeColors('hc-dark'));
      expect(InkTheme.colors(InkTheme.modeFor('paper', InkTheme.DARK))).assertEqual(themeColors('paper'));
    });

    it('einkHasLargerTargetsAndNoAnimation', 0, () => {
      expect(InkTheme.hitTarget(InkTheme.EINK)).assertEqual(56);
      expect(InkTheme.hitTarget(InkTheme.LIGHT)).assertEqual(48);
      expect(InkTheme.duration(200, InkTheme.EINK)).assertEqual(0);
      expect(InkTheme.duration(200, InkTheme.HC_DARK)).assertEqual(200);
    });

    it('switchTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const off = InkSwitchLook.of(c, false, true);
        expect(off.track).assertEqual(c.surfaceSunken);       // switch-track-off
        expect(off.edge).assertEqual(c.outlineStrong);        // switch-edge-off
        expect(off.knob).assertEqual(c.outlineStrong);        // switch-knob-off
        expect(off.label).assertEqual(c.onSurface);           // switch-label
        expect(off.hint).assertEqual(c.onSurfaceMuted);       // switch-hint
        const on = InkSwitchLook.of(c, true, true);
        expect(on.track).assertEqual(c.accent);               // switch-track-on
        expect(on.knob).assertEqual(c.onAccent);              // switch-knob-on
        const disabledOff = InkSwitchLook.of(c, false, false);
        expect(disabledOff.track).assertEqual(c.surfaceSunken);      // switch-track-disabled
        expect(disabledOff.edge).assertEqual(c.onSurfaceDisabled);   // switch-edge-disabled
        expect(disabledOff.knob).assertEqual(c.onSurfaceDisabled);   // switch-knob-disabled-off
        expect(disabledOff.label).assertEqual(c.onSurfaceDisabled);  // switch-label-disabled
        const disabledOn = InkSwitchLook.of(c, true, false);
        expect(disabledOn.track).assertEqual(c.onSurfaceDisabled);   // switch-track-disabled-on
        expect(disabledOn.knob).assertEqual(c.surfaceRaised);        // switch-knob-disabled-on
      });
    });

    it('buttonTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const primary = InkButtonLook.of(c, InkButtonVariant.PRIMARY, true);
        expect(primary.fill).assertEqual(c.accent);
        expect(primary.label).assertEqual(c.onAccent);
        expect(primary.edge).assertEqual('');
        const secondary = InkButtonLook.of(c, InkButtonVariant.SECONDARY, true);
        expect(secondary.fill).assertEqual(c.surfaceRaised);
        expect(secondary.edge).assertEqual(c.outlineStrong);
        expect(secondary.label).assertEqual(c.onSurface);
        const quiet = InkButtonLook.of(c, InkButtonVariant.QUIET, true);
        expect(quiet.fill).assertEqual(InkButtonLook.TRANSPARENT);
        expect(quiet.label).assertEqual(c.accent);
        const danger = InkButtonLook.of(c, InkButtonVariant.DANGER, true);
        expect(danger.fill).assertEqual(c.danger);
        expect(danger.label).assertEqual(c.onDanger);
        expect(InkButtonLook.of(c, InkButtonVariant.ICON, true).label).assertEqual(c.onSurface);
        // Disabled: button-disabled-fill, -edge and -label, never opacity on a token.
        const variants: InkButtonVariant[] = [InkButtonVariant.PRIMARY, InkButtonVariant.SECONDARY,
          InkButtonVariant.QUIET, InkButtonVariant.DANGER, InkButtonVariant.ICON];
        variants.forEach((v: InkButtonVariant) => {
          const look = InkButtonLook.of(c, v, false);
          expect(look.label).assertEqual(c.onSurfaceDisabled);
          const filled = v === InkButtonVariant.PRIMARY || v === InkButtonVariant.DANGER ||
            v === InkButtonVariant.SECONDARY;
          expect(look.fill).assertEqual(filled ? c.surfaceSunken : InkButtonLook.TRANSPARENT);
          expect(look.edge).assertEqual(v === InkButtonVariant.SECONDARY ? c.onSurfaceDisabled : '');
        });
      });
    });

    it('checkboxTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const on = InkCheckboxLook.of(c, true, true, false);
        expect(on.edge).assertEqual(c.outlineStrong);         // checkbox-edge
        expect(on.box).assertEqual(c.accent);                 // checkbox-box-on
        expect(on.check).assertEqual(c.onAccent);             // checkbox-check
        expect(on.label).assertEqual(c.onSurface);            // checkbox-label
        expect(on.meta).assertEqual(c.onSurfaceMuted);        // checkbox-meta
        // A done task: checkbox-label-done.
        expect(InkCheckboxLook.of(c, true, true, true).label).assertEqual(c.onSurfaceMuted);
        expect(InkCheckboxLook.of(c, false, true, true).label).assertEqual(c.onSurface);
        const disabled = InkCheckboxLook.of(c, true, false, false);
        expect(disabled.edge).assertEqual(c.onSurfaceDisabled);   // checkbox-edge-disabled
        expect(disabled.box).assertEqual(c.onSurfaceDisabled);    // checkbox-box-disabled-on
        expect(disabled.check).assertEqual(c.surfaceRaised);      // checkbox-check-disabled
        expect(disabled.label).assertEqual(c.onSurfaceDisabled);  // checkbox-label-disabled
      });
    });

    it('everyElementIsInTheGallery', 0, () => {
      const ids: string[] = InkGalleryCatalog.ENTRIES.map((e) => e.id);
      ['switch', 'button', 'checkbox'].forEach((id: string) => {
        expect(ids.indexOf(id) >= 0).assertTrue();
      });
      expect(InkGalleryCatalog.THEME_NAMES.length).assertEqual(InkTheme.IDS.length);
      // A phone and a foldable's outer screen, a foldable's inner screen, a tablet.
      expect(InkGalleryCatalog.DEVICES.map((d) => d.id).join(',')).assertEqual('phone,foldable,tablet');
    });
  });
}
