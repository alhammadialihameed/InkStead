// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  InkButtonLook,
  InkButtonVariant,
  InkCheckboxLook,
  InkDesign,
  InkGalleryCatalog,
  InkFilterMenuChipLook,
  InkSearchFieldLook,
  InkSegmentedLook,
  InkSliderLook,
  InkStepperLook,
  InkStepperRepeat,
  InkSwitchLook,
  InkTabsLook,
  InkTagChipLook,
  InkTextFieldLook,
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

    it('segmentedControlTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const on = InkSegmentedLook.of(c, true);
        expect(on.track).assertEqual(c.surfaceSunken);        // segmented-control-track
        expect(on.pill).assertEqual(c.accent);                // segmented-control-pill
        expect(on.label).assertEqual(c.onSurfaceMuted);       // segmented-control-label
        expect(on.labelOnPill).assertEqual(c.onAccent);       // segmented-control-label-on-pill
        const off = InkSegmentedLook.of(c, false);
        expect(off.pill).assertEqual(c.onSurfaceDisabled);    // segmented-control-pill-disabled
        expect(off.label).assertEqual(c.onSurfaceDisabled);   // segmented-control-label-disabled
        expect(off.labelOnPill).assertEqual(c.surfaceRaised); // segmented-control-label-on-pill-disabled
      });
    });

    it('tabsTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const on = InkTabsLook.of(c, true);
        expect(on.label).assertEqual(c.onSurfaceMuted);       // tabs-label
        expect(on.labelSelected).assertEqual(c.accent);       // tabs-label-active
        expect(on.indicator).assertEqual(c.accent);           // tabs-indicator
        const off = InkTabsLook.of(c, false);
        expect(off.label).assertEqual(c.onSurfaceDisabled);   // tabs-label-disabled
        expect(off.indicator).assertEqual(c.onSurfaceDisabled);
      });
    });

    it('sliderTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const on = InkSliderLook.of(c, true);
        expect(on.track).assertEqual(c.outlineStrong);        // slider-track
        expect(on.fill).assertEqual(c.accent);                // slider-fill
        expect(on.thumb).assertEqual(c.surfaceRaised);        // slider-thumb
        expect(on.thumbEdge).assertEqual(c.outlineStrong);    // slider-thumb-edge
        expect(on.label).assertEqual(c.onSurface);            // slider-label
        expect(on.value).assertEqual(c.onSurfaceMuted);       // slider-value
        expect(on.hint).assertEqual(c.onSurfaceMuted);        // slider-hint
        const off = InkSliderLook.of(c, false);
        expect(off.fill).assertEqual(c.onSurfaceDisabled);    // slider-fill-disabled
        expect(off.track).assertEqual(c.outline);             // slider-track-disabled
        expect(off.thumbEdge).assertEqual(c.onSurfaceDisabled); // slider-thumb-edge-disabled
        expect(off.label).assertEqual(c.onSurfaceDisabled);   // slider-label-disabled
      });
    });

    it('stepperTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const on = InkStepperLook.of(c, true);
        expect(on.fill).assertEqual(c.surfaceSunken);         // stepper-fill
        expect(on.edge).assertEqual(c.outlineStrong);         // stepper-edge
        expect(on.divider).assertEqual(c.outline);            // stepper-divider
        expect(on.symbol).assertEqual(c.onSurface);           // stepper-symbol
        expect(on.value).assertEqual(c.onSurface);            // stepper-value
        expect(on.label).assertEqual(c.onSurface);            // stepper-label
        expect(on.hint).assertEqual(c.onSurfaceMuted);        // stepper-hint
        expect(on.symbolDisabled).assertEqual(c.onSurfaceDisabled); // stepper-symbol-disabled, at the limit
        const off = InkStepperLook.of(c, false);
        expect(off.edge).assertEqual(c.onSurfaceDisabled);    // stepper-edge-disabled
        expect(off.label).assertEqual(c.onSurfaceDisabled);   // stepper-label-disabled
      });
    });

    it('stepperStaysInItsRangeAndRepeatsFasterAfterASecond', 0, () => {
      expect(InkStepperLook.stepped(20, 1, 0, 100)).assertEqual(21);
      expect(InkStepperLook.stepped(100, 1, 0, 100)).assertEqual(100);
      expect(InkStepperLook.stepped(5, -10, 0, 100)).assertEqual(0);
      expect(InkStepperLook.stepped(190, 10, 10, 200)).assertEqual(200);
      expect(InkStepperRepeat.intervalAfter(0)).assertEqual(InkStepperRepeat.SLOW_MS);
      expect(InkStepperRepeat.intervalAfter(999)).assertEqual(InkStepperRepeat.SLOW_MS);
      expect(InkStepperRepeat.intervalAfter(1000)).assertEqual(InkStepperRepeat.FAST_MS);
    });

    it('textFieldTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const on = InkTextFieldLook.of(c, true);
        expect(on.edge).assertEqual(c.outlineStrong);         // text-field-edge
        expect(on.focusEdge).assertEqual(c.focusRing);        // text-field-focus
        expect(on.label).assertEqual(c.onSurface);            // text-field-label
        expect(on.value).assertEqual(c.onSurface);            // text-field-value
        expect(on.placeholder).assertEqual(c.onSurfaceMuted); // text-field-placeholder
        expect(on.caret).assertEqual(c.accent);               // text-field-caret
        expect(on.clear).assertEqual(c.onSurfaceMuted);       // text-field-clear
        expect(on.hint).assertEqual(c.onSurfaceMuted);        // text-field-hint
        expect(on.error).assertEqual(c.danger);               // text-field-error
        const off = InkTextFieldLook.of(c, false);
        expect(off.edge).assertEqual(c.onSurfaceDisabled);    // text-field-disabled
        expect(off.value).assertEqual(c.onSurfaceDisabled);
        // The strength bar: text-field-strength-track, -weak, -fair, -strong.
        expect(InkTextFieldLook.strengthColor(c, 1, 2)).assertEqual(c.surfaceSunken);
        expect(InkTextFieldLook.strengthColor(c, 1, 1)).assertEqual(c.danger);
        expect(InkTextFieldLook.strengthColor(c, 2, 2)).assertEqual(c.warning);
        expect(InkTextFieldLook.strengthColor(c, 3, 3)).assertEqual(c.success);
      });
    });

    it('searchFieldTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const on = InkSearchFieldLook.of(c, true);
        expect(on.fill).assertEqual(c.surfaceSunken);         // search-field-fill
        expect(on.edge).assertEqual(c.outlineStrong);         // search-field-edge
        expect(on.icon).assertEqual(c.onSurfaceMuted);        // search-field-icon
        expect(on.placeholder).assertEqual(c.onSurfaceMuted); // search-field-placeholder
        expect(on.value).assertEqual(c.onSurface);            // search-field-value
        expect(on.caret).assertEqual(c.accent);               // search-field-caret
        expect(on.clear).assertEqual(c.onSurfaceMuted);       // search-field-clear
        expect(on.action).assertEqual(c.accent);              // search-field-action
        const off = InkSearchFieldLook.of(c, false);
        expect(off.placeholder).assertEqual(c.onSurfaceDisabled); // search-field-disabled
        expect(off.edge).assertEqual(c.onSurfaceDisabled);
      });
    });

    it('tagChipTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const rest = InkTagChipLook.of(c, false, true);
        expect(rest.fill).assertEqual(c.surfaceRaised);       // tag-chip-fill
        expect(rest.edge).assertEqual(c.outlineStrong);       // tag-chip-edge
        expect(rest.label).assertEqual(c.onSurface);          // tag-chip-label
        expect(rest.clear).assertEqual(c.onSurfaceMuted);     // tag-chip-clear
        expect(rest.meta).assertEqual(c.onSurfaceMuted);      // tag-chip-meta
        const on = InkTagChipLook.of(c, true, true);
        expect(on.fill).assertEqual(c.accentContainer);       // tag-chip-selected-fill
        expect(on.edge).assertEqual(c.accent);                // tag-chip-selected-edge
        expect(on.label).assertEqual(c.onAccentContainer);    // tag-chip-selected-label
        expect(on.check).assertEqual(c.onAccentContainer);    // tag-chip-check
        const off = InkTagChipLook.of(c, false, false);
        expect(off.fill).assertEqual(c.surfaceSunken);        // tag-chip-disabled-fill
        expect(off.edge).assertEqual(c.onSurfaceDisabled);    // tag-chip-disabled-edge
        expect(off.label).assertEqual(c.onSurfaceDisabled);   // tag-chip-disabled-label
      });
    });

    it('filterMenuChipTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const rest = InkFilterMenuChipLook.of(c, false, true);
        expect(rest.fill).assertEqual(c.surfaceRaised);       // filter-menu-chip-fill
        expect(rest.edge).assertEqual(c.outlineStrong);       // filter-menu-chip-edge
        expect(rest.label).assertEqual(c.onSurface);          // filter-menu-chip-label
        expect(rest.chevron).assertEqual(c.onSurfaceMuted);   // filter-menu-chip-chevron
        expect(rest.count).assertEqual(c.onSurfaceMuted);     // filter-menu-chip-count
        const set = InkFilterMenuChipLook.of(c, true, true);
        expect(set.fill).assertEqual(c.accentContainer);      // filter-menu-chip-set-fill
        expect(set.edge).assertEqual(c.accent);               // filter-menu-chip-set-edge
        expect(set.label).assertEqual(c.onAccentContainer);   // filter-menu-chip-set-label
        expect(set.clear).assertEqual(c.onAccentContainer);   // filter-menu-chip-clear
        expect(InkFilterMenuChipLook.of(c, true, false).label).assertEqual(c.onSurfaceDisabled);
      });
    });

    it('aLongFilterValueIsCutInTheMiddle', 0, () => {
      expect(InkFilterMenuChipLook.shortened('Biology')).assertEqual('Biology');
      const cut = InkFilterMenuChipLook.shortened('Very long folder name from last year');
      expect(cut.length).assertEqual(24);
      expect(cut.startsWith('Very long fo')).assertTrue();
      expect(cut.endsWith('last year')).assertTrue();
      expect(cut.indexOf('…') > 0).assertTrue();
    });

    it('everyElementIsInTheGallery', 0, () => {
      const ids: string[] = InkGalleryCatalog.ENTRIES.map((e) => e.id);
      ['switch', 'button', 'checkbox', 'segmented-control', 'tabs', 'slider', 'stepper',
        'text-field', 'search-field', 'tag-chip', 'filter-menu-chip'].forEach((id: string) => {
        expect(ids.indexOf(id) >= 0).assertTrue();
      });
      expect(InkGalleryCatalog.THEME_NAMES.length).assertEqual(InkTheme.IDS.length);
      // A phone and a foldable's outer screen, a foldable's inner screen, a tablet.
      expect(InkGalleryCatalog.DEVICES.map((d) => d.id).join(',')).assertEqual('phone,foldable,tablet');
    });
  });
}
