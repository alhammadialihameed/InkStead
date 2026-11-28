// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  Ink,
  InkListRowLook,
  InkNotebookTileLook,
  InkQuickCaptureLook,
  InkSearchResultLook,
  InkSettingsRowsLook,
  InkSwatchLook,
  InkTemplateTileLook,
  InkTrashRowLook,
  InkVersionLook,
  InkBadgeKind,
  InkBadgeLook,
  InkBannerKind,
  InkBannerLook,
  InkConsentSheetLook,
  InkContextBarLook,
  InkEmptyStateLook,
  InkProgressLook,
  InkReminderCardLook,
  InkStatTileLook,
  InkStepState,
  InkStepsLook,
  InkSyncState,
  InkSyncStatusLook,
  InkTipLook,
  InkToastLook,
  InkButtonLook,
  InkCardLook,
  InkDocumentTabsLook,
  InkEditBarLook,
  InkFloatingWindowLook,
  InkPagePillLook,
  InkQuickSwitcherLook,
  InkSplitViewLook,
  InkFindBarLook,
  InkMenuItemLook,
  InkOverlayLook,
  InkSectionHeaderLook,
  InkSidebarLook,
  InkSidePanelLook,
  InkTabBarLook,
  InkToolbarLook,
  InkCalendarLook,
  InkCalendarMath,
  InkChoiceCardLook,
  InkComposerLook,
  InkComposerSlide,
  InkDatePicksLook,
  InkDay,
  InkDialogLook,
  InkFontPickerLook,
  InkButtonVariant,
  InkCheckboxLook,
  InkDesign,
  InkGalleryCatalog,
  InkFilterMenuChipLook,
  InkSearchFieldLook,
  InkSegmentedLook,
  SEGMENTED_MENU_SCALE,
  segmentsAsMenu,
  InkSliderLook,
  InkSliderReport,
  InkStepperLook,
  InkStepperRepeat,
  InkSwitchLook,
  InkTabsLook,
  InkTagChipLook,
  InkTextFieldLook,
  InkColorPickerLook,
  InkQuickPaletteLook,
  InkToolOptionsPanelLook,
  InkShapePickerLook,
  InkLayersPanelLook,
  InkAddPageOptionsLook,
  InkStickerPickerLook,
  InkLockBadgeLook,
  InkPageStripLook,
  InkPageThumbnailLook,
  InkOutlineLook,
  InkZoomWindowLook,
  InkLassoSelectionLook,
  InkRulerLook,
  InkGuideLineLook,
  InkLaserPointerLook,
  InkFingerChipLook,
  InkTextBoxLook,
  InkTableLook,
  InkLinkChipLook,
  InkWhiteboardMinimapLook,
  InkConnectorLook,
  InkTapeStripLook,
  InkPresenceCursorLook,
  InkStickyNoteLook,
  InkVideoOnPageLook,
  InkLiveMathAnswerLook,
  InkFormulaGraphLook,
  InkPaletteGeometry,
  InkPalettePoint,
  InkPanelLook,
  InkToolPanelKind,
  InkBacklinksLook,
  InkEditorBlocksLook,
  InkEpubReaderSettingsLook,
  InkExcerptLook,
  InkExtraMarginLook,
  InkFormatBarLook,
  InkHighlightColorsLook,
  InkKanbanBoardLook,
  InkLinkSuggestionsLook,
  InkLocalGraphLook,
  InkLookUpCardLook,
  InkNoteInfoLook,
  InkPdfFormFieldLook,
  InkPdfSelectionMenuLook,
  InkPresenterBarLook,
  InkTableViewLook,
  InkCalloutKind,
  InkCalloutLook,
  InkMatch,
  InkFlashcardLook,
  InkReviewButtonsLook,
  InkStudyStatisticsLook,
  InkStreakLook,
  InkStudyTimerLook,
  InkDeckTileLook,
  InkQuizLook,
  InkCardMarkLook,
  InkWritingPadLook,
  InkTaskRowLook,
  InkQuizOptionLook,
  InkQuizState,
  InkSessionSegments,
  InkTimerText,
  InkRecordingBarLook,
  InkAudioPlayerLook,
  InkTranscriptLook,
  InkAssistantMessagesLook,
  InkRecognitionResultLook,
  InkAskCardLook,
  InkNoteViewsPanelLook,
  InkWave,
  InkCameraControlsLook,
  InkCropHandlesLook,
  InkQrPairingLook,
  InkRecoveryCodeLook,
  InkDeviceRowLook,
  InkSharingRowLook,
  InkAuthorColorsLook,
  InkAppLockLook,
  InkOnboardingStepLook,
  InkDeviceIcons,
  inkAuthorColors,
  InkWidgetLook,
  InkLiveActivityLook,
  InkControlCenterControlLook,
  InkPenBoxLook,
  InkPenSwatchLook,
  InkTheme,
  InkToolTrayLook,
  InkToolButtonLook,
  InkWidthPickerLook,
  InkWidthScale,
  InkWidthSliderLook,
  PenTileWidth,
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
        // Quiet danger (owner's decision): button-quiet-danger-label, no fill.
        const quietDanger = InkButtonLook.of(c, InkButtonVariant.QUIET_DANGER, true);
        expect(quietDanger.label).assertEqual(c.danger);
        expect(quietDanger.fill).assertEqual(InkButtonLook.TRANSPARENT);
        // Disabled: button-disabled-fill, -edge and -label, never opacity on a token.
        const variants: InkButtonVariant[] = [InkButtonVariant.PRIMARY, InkButtonVariant.SECONDARY,
          InkButtonVariant.QUIET, InkButtonVariant.DANGER, InkButtonVariant.QUIET_DANGER, InkButtonVariant.ICON];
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

    it('segmentedControlBecomesAMenuAtAccessibilitySizes', 0, () => {
      // segmented-control.json large_text (#741): three or more segments at accessibility sizes.
      expect(segmentsAsMenu(3, SEGMENTED_MENU_SCALE + 0.25)).assertTrue();
      expect(segmentsAsMenu(4, 2)).assertTrue();
      // Two segments always fit; below accessibility sizes the segments stay.
      expect(segmentsAsMenu(2, 2)).assertFalse();
      expect(segmentsAsMenu(3, SEGMENTED_MENU_SCALE)).assertFalse();
      expect(segmentsAsMenu(4, 1)).assertFalse();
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

    it('aSliderReportsWhileDraggingAndOnceOnRelease', 0, () => {
      const moving = InkSliderReport.of(SliderChangeMode.Moving, false);
      expect(moving.live).assertTrue();
      expect(moving.end).assertFalse();
      const lifted = InkSliderReport.of(SliderChangeMode.End, false);
      expect(lifted.live).assertTrue();
      expect(lifted.end).assertTrue();
      expect(InkSliderReport.of(SliderChangeMode.Click, false).end).assertTrue();
      expect(InkSliderReport.of(SliderChangeMode.Begin, false).end).assertFalse();
      // E-ink: nothing while the finger moves, everything when it lifts.
      expect(InkSliderReport.of(SliderChangeMode.Moving, true).live).assertFalse();
      expect(InkSliderReport.of(SliderChangeMode.End, true).live).assertTrue();
    });

    it('aSliderEndsWithTheValueTheFingerLiftedAt', 0, () => {
      // Drag to 42 and lift: onValueEnd(42), and the last onValue is 42 too, in light and in e-ink.
      [false, true].forEach((eink: boolean) => {
        const live: number[] = [];
        const ends: number[] = [];
        const changes: SliderChangeMode[] = [SliderChangeMode.Begin, SliderChangeMode.Moving, SliderChangeMode.Moving,
          SliderChangeMode.End];
        const values: number[] = [10, 30, 42, 42];
        changes.forEach((mode: SliderChangeMode, i: number) => {
          InkSliderReport.deliver(values[i], mode, eink, (v: number) => {
            live.push(v);
          }, (v: number) => {
            ends.push(v);
          });
        });
        expect(ends.length).assertEqual(1);
        expect(ends[0]).assertEqual(42);
        expect(live[live.length - 1]).assertEqual(42);
        expect(live.length).assertEqual(eink ? 1 : 3);
      });
      // A tap on the track ends at once with the tapped value.
      const tapped: number[] = [];
      InkSliderReport.deliver(70, SliderChangeMode.Click, false, () => {}, (v: number) => {
        tapped.push(v);
      });
      expect(tapped.join(',')).assertEqual('70');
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

    it('choiceCardTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const rest = InkChoiceCardLook.of(c, false, true);
        expect(rest.fill).assertEqual(c.surfaceRaised);       // choice-card-fill
        expect(rest.edge).assertEqual(c.outlineStrong);       // choice-card-edge
        expect(rest.edgeWidth).assertEqual(1);
        expect(rest.mark).assertEqual(c.outlineStrong);       // choice-card-mark
        expect(rest.title).assertEqual(c.onSurface);          // choice-card-title
        expect(rest.text).assertEqual(c.onSurfaceMuted);      // choice-card-text
        const on = InkChoiceCardLook.of(c, true, true);
        expect(on.fill).assertEqual(c.accentContainer);       // choice-card-selected-fill
        expect(on.edge).assertEqual(c.accent);                // choice-card-selected-edge
        expect(on.edgeWidth).assertEqual(2);
        expect(on.mark).assertEqual(c.accent);                // choice-card-selected-mark
        expect(on.markCheck).assertEqual(c.onAccent);         // choice-card-mark-check
        expect(on.title).assertEqual(c.onAccentContainer);    // choice-card-selected-title
        expect(on.badgeFill).assertEqual(c.accent);           // choice-card-badge-fill
        expect(on.badgeLabel).assertEqual(c.onAccent);        // choice-card-badge-label
        // Not available yet: the words stay readable, only the edge and the mark are disabled.
        const notYet = InkChoiceCardLook.of(c, false, false);
        expect(notYet.title).assertEqual(c.onSurface);
        expect(notYet.edge).assertEqual(c.onSurfaceDisabled); // choice-card-disabled
        expect(notYet.mark).assertEqual(c.onSurfaceDisabled);
        expect(notYet.pillFill).assertEqual(c.surfaceSunken); // choice-card-pill-fill
        expect(notYet.pillLabel).assertEqual(c.onSurfaceMuted); // choice-card-pill-label
      });
    });

    it('dateQuickPicksTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const rest = InkDatePicksLook.of(c, false, true);
        expect(rest.fill).assertEqual(c.surfaceRaised);       // date-quick-picks-chip-fill
        expect(rest.edge).assertEqual(c.outlineStrong);       // date-quick-picks-chip-edge
        expect(rest.label).assertEqual(c.onSurface);          // date-quick-picks-chip-label
        expect(rest.rowLabel).assertEqual(c.onSurface);       // date-quick-picks-row-label
        expect(rest.rowIcon).assertEqual(c.onSurfaceMuted);   // date-quick-picks-row-icon
        expect(rest.rowValue).assertEqual(c.onSurfaceMuted);  // date-quick-picks-row-value
        expect(rest.divider).assertEqual(c.outline);          // date-quick-picks-divider
        const chosen = InkDatePicksLook.of(c, true, true);
        expect(chosen.fill).assertEqual(c.accentContainer);   // date-quick-picks-chosen-fill
        expect(chosen.edge).assertEqual(c.accent);            // date-quick-picks-chosen-edge
        expect(chosen.edgeWidth).assertEqual(1.5);
        expect(chosen.label).assertEqual(c.onAccentContainer); // date-quick-picks-chosen-label
        expect(InkDatePicksLook.of(c, false, false).label).assertEqual(c.onSurfaceDisabled);
      });
    });

    it('calendarTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const look = InkCalendarLook.of(c);
        expect(look.title).assertEqual(c.onSurface);          // calendar-title
        expect(look.nav).assertEqual(c.accent);               // calendar-nav
        expect(look.weekday).assertEqual(c.onSurfaceMuted);   // calendar-weekday
        expect(look.day).assertEqual(c.onSurface);            // calendar-day
        expect(look.todayRing).assertEqual(c.accent);         // calendar-today-ring
        expect(look.todayLabel).assertEqual(c.accent);        // calendar-today-label
        expect(look.chosenFill).assertEqual(c.accent);        // calendar-chosen-fill
        expect(look.chosenLabel).assertEqual(c.onAccent);     // calendar-chosen-label
        expect(look.dot).assertEqual(c.onSurfaceMuted);       // calendar-dot
        expect(look.dotChosen).assertEqual(c.onAccent);       // calendar-dot-chosen
        expect(look.entryEdge).assertEqual(c.accent);         // calendar-entry-edge
        expect(look.line).assertEqual(c.outline);             // calendar-line
        expect(look.study).assertEqual(c.accent);             // calendar-study
        expect(look.empty).assertEqual(c.surfaceSunken);      // calendar-empty
      });
    });

    it('aMonthIsSixWeeksFromTheRegionsFirstDay', 0, () => {
      // November 2026 starts on a Sunday.
      const monday: InkDay[] = InkCalendarMath.monthCells(2026, 10, 1);
      expect(monday.length).assertEqual(42);
      expect(monday[0].ymd).assertEqual('2026-10-26');
      expect(monday[0].inMonth).assertFalse();
      expect(monday[6].ymd).assertEqual('2026-11-01');
      expect(monday[6].inMonth).assertTrue();
      const sunday: InkDay[] = InkCalendarMath.monthCells(2026, 10, 0);
      expect(sunday[0].ymd).assertEqual('2026-11-01');
      // Saturday first (much of the Arab world).
      expect(InkCalendarMath.monthCells(2026, 10, 6)[0].ymd).assertEqual('2026-10-31');
      const week: InkDay[] = InkCalendarMath.weekOf('2026-11-24', 1);
      expect(week[0].ymd).assertEqual('2026-11-23');
      expect(week[6].ymd).assertEqual('2026-11-29');
      const year: InkDay[] = InkCalendarMath.yearOf('2026-11-24', 1);
      expect(year.length % 7 === 0 || year[year.length - 1].ymd === '2026-11-24').assertTrue();
      expect(year[year.length - 1].ymd).assertEqual('2026-11-24');
    });

    it('composerTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const look = InkComposerLook.of(c, true);
        expect(look.field).assertEqual(c.surfaceRaised);      // composer-field
        expect(look.edge).assertEqual(c.outlineStrong);       // composer-edge
        expect(look.placeholder).assertEqual(c.onSurfaceMuted); // composer-placeholder
        expect(look.value).assertEqual(c.onSurface);          // composer-value
        expect(look.mic).assertEqual(c.onSurface);            // composer-mic
        expect(look.sendFill).assertEqual(c.accent);          // composer-send-fill
        expect(look.sendIcon).assertEqual(c.onAccent);        // composer-send-icon
        expect(look.recordFill).assertEqual(c.accent);        // composer-record-fill
        expect(look.recordDot).assertEqual(c.danger);         // composer-record-dot
        expect(look.lockOn).assertEqual(c.accent);            // composer-lock-on
        expect(look.cancel).assertEqual(c.danger);            // composer-cancel
        expect(look.add).assertEqual(c.accent);               // composer-add
        expect(InkComposerLook.of(c, false).value).assertEqual(c.onSurfaceDisabled); // composer-disabled
      });
    });

    it('theVoiceMicrophoneLocksUpAndCancelsTowardTheStart', 0, () => {
      expect(InkComposerSlide.result(0, -70, false)).assertEqual('lock');
      expect(InkComposerSlide.result(-90, 0, false)).assertEqual('cancel');
      expect(InkComposerSlide.result(90, 0, false)).assertEqual('');
      // Arabic: the start is on the right.
      expect(InkComposerSlide.result(90, 0, true)).assertEqual('cancel');
      expect(InkComposerSlide.result(-90, 0, true)).assertEqual('');
      expect(InkComposerLook.time(7)).assertEqual('0:07');
      expect(InkComposerLook.time(75)).assertEqual('1:15');
    });

    it('dialogTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const look = InkDialogLook.of(c);
        expect(look.container).assertEqual(c.surfaceRaised);  // dialog-container
        expect(look.edge).assertEqual(c.outline);             // dialog-edge
        expect(look.title).assertEqual(c.onSurface);          // dialog-title
        expect(look.message).assertEqual(c.onSurfaceMuted);   // dialog-message
        expect(look.action).assertEqual(c.accent);            // dialog-action
        expect(look.danger).assertEqual(c.danger);            // dialog-danger
        expect(look.disabled).assertEqual(c.onSurfaceDisabled); // dialog-action-disabled
        expect(look.scrim).assertEqual(c.scrim);
      });
    });

    it('fontPickerTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const look = InkFontPickerLook.of(c);
        expect(look.name).assertEqual(c.onSurface);           // font-picker-name
        expect(look.preview).assertEqual(c.onSurface);        // font-picker-preview
        expect(look.meta).assertEqual(c.onSurfaceMuted);      // font-picker-meta
        expect(look.check).assertEqual(c.accent);             // font-picker-check
        expect(look.more).assertEqual(c.accent);              // font-picker-more
        expect(look.get).assertEqual(c.accent);               // font-picker-get
        expect(look.progress).assertEqual(c.accent);          // font-picker-progress
        expect(look.track).assertEqual(c.surfaceSunken);      // font-picker-track
        expect(look.remove).assertEqual(c.danger);            // font-picker-remove
        expect(look.divider).assertEqual(c.outline);          // font-picker-divider
      });
    });

    it('overlaysTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const sheet = InkOverlayLook.sheet(c, false, '#00000000');
        expect(sheet.container).assertEqual(c.surfaceRaised);  // sheet-container
        expect(sheet.edge).assertEqual(c.outline);              // sheet-edge
        expect(sheet.content).assertEqual(c.onSurface);         // sheet-title
        expect(sheet.muted).assertEqual(c.onSurfaceMuted);      // sheet-text
        expect(sheet.scrim).assertEqual(c.scrim);
        const menu = InkOverlayLook.menu(c, false, '#00000000');
        expect(menu.container).assertEqual(c.surfaceRaised);   // list-menu-container
        expect(menu.edge).assertEqual(c.outline);               // list-menu-edge
        expect(menu.content).assertEqual(c.onSurface);          // list-menu-label
        const popover = InkOverlayLook.popover(c, false, '#00000000');
        expect(popover.container).assertEqual(c.surfaceRaised); // popover-panel
        expect(popover.edge).assertEqual(c.outline);            // popover-edge
      });
      // Under the eye comfort tint the panel blends with it, as the page does.
      expect(InkOverlayLook.sheet(themeColors('light'), false, '#66FF9429').container).assertEqual('#FFD4A9');
      expect(InkOverlayLook.sheet(themeColors('eink'), true, '#00000000').flat).assertTrue();
    });

    it('menuRowsTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        expect(InkMenuItemLook.of(c, false, true).label).assertEqual(c.onSurface);      // list-menu-label
        expect(InkMenuItemLook.of(c, false, true).count).assertEqual(c.onSurfaceMuted); // list-menu-count
        expect(InkMenuItemLook.of(c, false, true).tick).assertEqual(c.accent);          // list-menu-tick
        expect(InkMenuItemLook.of(c, true, true).label).assertEqual(c.danger);          // list-menu-danger
        expect(InkMenuItemLook.of(c, true, false).label).assertEqual(c.onSurfaceDisabled); // list-menu-disabled
      });
    });

    it('cardTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const info = InkCardLook.of(c, false, true);
        expect(info.fill).assertEqual(c.surfaceRaised);      // card-fill
        expect(info.edge).assertEqual(c.outline);            // card-edge
        expect(info.title).assertEqual(c.onSurface);         // card-title
        expect(info.text).assertEqual(c.onSurfaceMuted);     // card-text
        expect(info.status).assertEqual(c.success);          // card-status
        expect(info.action).assertEqual(c.accent);           // card-action
        expect(InkCardLook.of(c, true, true).edge).assertEqual(c.outlineStrong);      // card-action-edge
        expect(InkCardLook.of(c, false, false).title).assertEqual(c.onSurfaceDisabled); // card-disabled
      });
    });

    it('sectionHeaderTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const group = InkSectionHeaderLook.of(c, false, false);
        expect(group.title).assertEqual(c.onSurface);        // section-header-title
        expect(group.count).assertEqual(c.onSurfaceMuted);   // section-header-count
        expect(group.chevron).assertEqual(c.onSurfaceMuted); // section-header-chevron
        expect(group.action).assertEqual(c.accent);          // section-header-action
        expect(InkSectionHeaderLook.of(c, true, false).title).assertEqual(c.danger);         // section-header-overdue
        expect(InkSectionHeaderLook.of(c, false, true).title).assertEqual(c.onSurfaceMuted); // section-header-small
      });
    });

    it('findBarTakesItsElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const look = InkFindBarLook.of(c);
        expect(look.fill).assertEqual(c.surfaceRaised);        // find-bar-fill
        expect(look.edge).assertEqual(c.outline);              // find-bar-edge
        expect(look.field).assertEqual(c.surfaceSunken);       // find-bar-field
        expect(look.query).assertEqual(c.onSurface);           // find-bar-query
        expect(look.placeholder).assertEqual(c.onSurfaceMuted); // find-bar-placeholder
        expect(look.count).assertEqual(c.onSurfaceMuted);      // find-bar-count
        expect(look.step).assertEqual(c.onSurface);            // find-bar-step
        expect(look.done).assertEqual(c.accent);               // find-bar-done
      });
    });

    it('barsAndPanesTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const bar = InkToolbarLook.of(c);
        expect(bar.bar).assertEqual(c.surfaceRaised);          // toolbar-bar
        expect(bar.edge).assertEqual(c.outlineStrong);         // toolbar-edge
        expect(bar.title).assertEqual(c.onSurface);            // toolbar-title
        expect(bar.context).assertEqual(c.onSurfaceMuted);     // toolbar-context
        expect(bar.icon).assertEqual(c.onSurface);             // toolbar-icon
        expect(bar.onFill).assertEqual(c.accentContainer);     // toolbar-on-fill
        expect(bar.onEdge).assertEqual(c.accent);              // toolbar-on-edge
        expect(bar.iconDisabled).assertEqual(c.onSurfaceDisabled); // toolbar-icon-disabled
        const tabs = InkTabBarLook.of(c);
        expect(tabs.bar).assertEqual(c.surfaceRaised);         // tab-bar-bar
        expect(tabs.label).assertEqual(c.onSurfaceMuted);      // tab-bar-label
        expect(tabs.selected).assertEqual(c.accent);           // tab-bar-selected
        expect(tabs.divider).assertEqual(c.outline);           // tab-bar-divider
        expect(InkTabBarLook.height(1)).assertEqual(56);       // the bar grows with large text
        expect(InkTabBarLook.height(0.85)).assertEqual(56);
        expect(InkTabBarLook.height(1.5)).assertEqual(84);
        expect(InkTabBarLook.height(3.2)).assertEqual(112);
        const side = InkSidebarLook.of(c);
        expect(side.pane).assertEqual(c.surfaceRaised);        // sidebar-pane
        expect(side.edge).assertEqual(c.outlineStrong);        // sidebar-edge
        expect(side.row).assertEqual(c.onSurface);             // sidebar-row
        expect(side.selected).assertEqual(c.accentContainer);  // sidebar-selected
        expect(side.selectedEdge).assertEqual(c.accent);       // sidebar-selected-edge
        expect(side.selectedLabel).assertEqual(c.onAccentContainer); // sidebar-selected-label
        expect(side.search).assertEqual(c.surfaceSunken);      // sidebar-search
        const panel = InkSidePanelLook.of(c);
        expect(panel.pane).assertEqual(c.surfaceRaised);       // side-panel-pane
        expect(panel.edge).assertEqual(c.outlineStrong);       // side-panel-edge
        expect(panel.title).assertEqual(c.onSurface);          // side-panel-title
        expect(panel.current).assertEqual(c.accent);           // side-panel-current
      });
    });

    it('workspaceElementsTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const eb = InkEditBarLook.of(c);
        expect(eb.bar).assertEqual(c.surfaceRaised);          // edit-bar-bar
        expect(eb.edge).assertEqual(c.outlineStrong);         // edit-bar-edge
        expect(eb.label).assertEqual(c.onSurface);            // edit-bar-label
        expect(eb.open).assertEqual(c.accentContainer);       // edit-bar-open
        const tabs = InkDocumentTabsLook.of(c);
        expect(tabs.strip).assertEqual(c.surfaceSunken);      // document-tabs-strip
        expect(tabs.open).assertEqual(c.surfaceRaised);       // document-tabs-open
        expect(tabs.openEdge).assertEqual(c.outlineStrong);   // document-tabs-open-edge
        expect(tabs.openLabel).assertEqual(c.onSurface);      // document-tabs-open-label
        expect(tabs.label).assertEqual(c.onSurfaceMuted);     // document-tabs-label
        const split = InkSplitViewLook.of(c);
        expect(split.divider).assertEqual(c.surfaceSunken);   // split-view-divider
        expect(split.grip).assertEqual(c.outlineStrong);      // split-view-grip
        expect(split.gripActive).assertEqual(c.accent);       // split-view-grip-active
        const pip = InkFloatingWindowLook.of(c);
        expect(pip.fill).assertEqual(c.surfaceRaised);        // floating-window-fill
        expect(pip.edge).assertEqual(c.outlineStrong);        // floating-window-edge
        const qs = InkQuickSwitcherLook.of(c);
        expect(qs.panel).assertEqual(c.surfaceRaised);        // quick-switcher-panel
        expect(qs.top).assertEqual(c.accentContainer);        // quick-switcher-top
        expect(qs.topEdge).assertEqual(c.accent);             // quick-switcher-top-edge
        expect(qs.name).assertEqual(c.onSurface);             // quick-switcher-name
        const pill = InkPagePillLook.of(c);
        expect(pill.fill).assertEqual(c.surfaceRaised);       // page-position-pill-fill
        expect(pill.edge).assertEqual(c.outlineStrong);       // page-position-pill-edge
        expect(pill.label).assertEqual(c.onSurface);          // page-position-pill-label
      });
    });

    it('feedbackElementsTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        expect(InkBannerLook.of(c, InkBannerKind.DANGER).container).assertEqual(c.dangerContainer); // banner-danger-container
        expect(InkBannerLook.of(c, InkBannerKind.DANGER).icon).assertEqual(c.danger);       // banner-danger-icon
        expect(InkBannerLook.of(c, InkBannerKind.WARNING).icon).assertEqual(c.warning);     // banner-warning-icon
        expect(InkBannerLook.of(c, InkBannerKind.SUCCESS).container).assertEqual(c.successContainer);
        expect(InkBannerLook.of(c, InkBannerKind.QUIET).action).assertEqual(c.accent);      // banner-quiet-action
        expect(InkBannerLook.of(c, InkBannerKind.DANGER).message).assertEqual(c.onSurface); // banner-message
        const toast = InkToastLook.of(c);
        expect(toast.container).assertEqual(c.onSurface);    // toast-container (inverse)
        expect(toast.text).assertEqual(c.surface);           // toast-text
        const tip = InkTipLook.of(c);
        expect(tip.container).assertEqual(c.surfaceRaised);  // tip-container
        expect(tip.edge).assertEqual(c.outlineStrong);       // tip-edge
        expect(tip.label).assertEqual(c.accent);             // tip-label
        expect(InkSyncStatusLook.of(c, InkSyncState.SYNCED).icon).assertEqual(c.success);     // sync-status-synced-icon
        expect(InkSyncStatusLook.of(c, InkSyncState.ATTENTION).icon).assertEqual(c.warning);  // sync-status-attention-icon
        expect(InkSyncStatusLook.of(c, InkSyncState.OFFLINE).icon).assertEqual(c.onSurfaceMuted);
        expect(InkSyncStatusLook.of(c, InkSyncState.INDEXING).bar).assertEqual(c.accent);     // sync-status-bar
        const progress = InkProgressLook.of(c);
        expect(progress.track).assertEqual(c.surfaceSunken); // progress-track
        expect(progress.fill).assertEqual(c.accent);         // progress-fill
        const empty = InkEmptyStateLook.of(c);
        expect(empty.dots).assertEqual(c.templateLine);      // empty-state-dots
        expect(empty.primaryFill).assertEqual(c.accent);     // empty-state-primary-fill
        expect(empty.disabledFill).assertEqual(c.surfaceSunken);  // empty-state-disabled-fill
        expect(empty.disabled).assertEqual(c.onSurfaceDisabled);  // empty-state-disabled-label
        const bar = InkContextBarLook.of(c);
        expect(bar.fill).assertEqual(c.accentContainer);     // context-bar-fill
        expect(bar.edge).assertEqual(c.accent);              // context-bar-edge
        expect(bar.words).assertEqual(c.onAccentContainer);  // context-bar-words
        expect(InkBadgeLook.of(c, InkBadgeKind.COUNT).fill).assertEqual(c.accent);          // badge-count-fill
        expect(InkBadgeLook.of(c, InkBadgeKind.WARNING).text).assertEqual(c.warning);       // badge-warning-text
        expect(InkBadgeLook.of(c, InkBadgeKind.NEUTRAL).fill).assertEqual(c.surfaceSunken); // badge-neutral-fill
        const reminder = InkReminderCardLook.of(c);
        expect(reminder.bell).assertEqual(c.accent);         // reminder-card-bell
        expect(reminder.doneFill).assertEqual(c.accent);     // reminder-card-done-fill
        expect(reminder.laterText).assertEqual(c.accent);    // reminder-card-later-text
        expect(InkStatTileLook.of(c, false, false).fill).assertEqual(c.surfaceRaised);  // stat-tile-fill
        expect(InkStatTileLook.of(c, true, false).fill).assertEqual(c.surfaceSunken);   // stat-tile-fill-in-sheet
        expect(InkStatTileLook.of(c, false, true).number).assertEqual(c.warning);       // stat-tile-warning
        expect(InkStepsLook.of(c, InkStepState.CURRENT).edge).assertEqual(c.accent);    // numbered-steps-current-edge
        expect(InkStepsLook.of(c, InkStepState.DONE).fill).assertEqual(c.accent);       // numbered-steps-done-fill
        expect(InkStepsLook.of(c, InkStepState.TODO).edge).assertEqual(c.outlineStrong); // numbered-steps-todo-edge
        expect(InkStepsLook.of(c, InkStepState.DONE).text).assertEqual(c.onSurfaceMuted); // numbered-steps-text-done
        const consent = InkConsentSheetLook.of(c);
        expect(consent.container).assertEqual(c.surfaceRaised); // consent-sheet-container
        expect(consent.dangerFill).assertEqual(c.danger);       // consent-sheet-danger-fill
        expect(consent.pointIcon).assertEqual(c.accent);        // consent-sheet-point-icon
      });
    });

    it('listsAndTilesTakeTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const row = InkListRowLook.of(c);
        expect(row.title).assertEqual(c.onSurface);                // list-row-title
        expect(row.selectedFill).assertEqual(c.accentContainer);   // list-row-selected-fill
        expect(row.selectedEdge).assertEqual(c.accent);            // list-row-selected-edge
        const settings = InkSettingsRowsLook.of(c);
        expect(settings.group).assertEqual(c.surfaceRaised);       // settings-rows-group
        expect(settings.check).assertEqual(c.accent);              // settings-rows-check
        expect(settings.radio).assertEqual(c.outlineStrong);       // settings-rows-radio
        expect(settings.value).assertEqual(c.onSurfaceMuted);      // settings-rows-value
        expect(settings.tile).assertEqual(c.accent);               // settings-rows-tile
        const tile = InkNotebookTileLook.of(c);
        expect(tile.page).assertEqual(c.page);                     // notebook-tile-page
        expect(tile.selected).assertEqual(c.accent);               // notebook-tile-selected
        expect(tile.addEdge).assertEqual(c.outlineStrong);         // notebook-tile-add-edge
        expect(InkSwatchLook.cover(c).ring).assertEqual(c.accent); // cover-picker-ring
        expect(InkSwatchLook.cover(c).edge).assertEqual(c.outlineStrong); // cover-picker-edge
        expect(InkSwatchLook.folder(c).selectedFill).assertEqual(c.accentContainer); // folder-look-picker-selected-fill
        const result = InkSearchResultLook.of(c);
        expect(result.card).assertEqual(c.surfaceRaised);          // search-result-card
        expect(result.matchFill).assertEqual(c.accentContainer);   // search-result-match-fill
        expect(InkTrashRowLook.of(c, true).days).assertEqual(c.danger);          // trash-row-days-soon
        expect(InkTrashRowLook.of(c, false).days).assertEqual(c.onSurfaceMuted); // trash-row-days
        expect(InkTrashRowLook.of(c, false).remove).assertEqual(c.danger);       // trash-row-delete
        const version = InkVersionLook.of(c);
        expect(version.current).assertEqual(c.accent);             // version-history-current
        expect(version.chosenEdge).assertEqual(c.accent);          // version-history-chosen-edge
        expect(version.added).assertEqual(c.success);              // version-history-added-text
        const capture = InkQuickCaptureLook.of(c);
        expect(capture.tile).assertEqual(c.surfaceSunken);         // quick-capture-tile
        expect(capture.icon).assertEqual(c.accent);                // quick-capture-icon
        const template = InkTemplateTileLook.of(c);
        expect(template.ring).assertEqual(c.accent);               // template-tile-ring
        expect(template.line).assertEqual(c.templateLine);         // template-tile-line
      });
    });

    it('group5ToolControlsUseTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const swatch = InkPenSwatchLook.of(c);
        expect(swatch.ring).assertEqual(c.outlineStrong);           // swatch-ring
        expect(swatch.selected).assertEqual(c.accent);              // swatch-selected
        expect(swatch.empty).assertEqual(c.surfaceSunken);          // swatch-empty
        expect(swatch.disabled).assertEqual(c.onSurfaceDisabled);   // swatch-disabled
        const picker = InkWidthPickerLook.of(c, true);
        expect(picker.track).assertEqual(c.surfaceSunken);          // width-picker-track
        expect(picker.pill).assertEqual(c.accent);                  // width-picker-pill
        expect(picker.dot).assertEqual(c.onSurface);                // width-picker-dot
        expect(picker.dotOnPill).assertEqual(c.onAccent);           // width-picker-dot-on-pill
        expect(picker.value).assertEqual(c.onSurfaceMuted);         // width-picker-value
        const pickerOff = InkWidthPickerLook.of(c, false);
        expect(pickerOff.dot).assertEqual(c.onSurfaceDisabled);     // width-picker-disabled
        expect(pickerOff.dotOnPill).assertEqual(c.surfaceRaised);   // width-picker-dot-on-pill-disabled
        const slider = InkWidthSliderLook.of(c, true);
        expect(slider.track).assertEqual(c.surfaceSunken);          // width-slider-track
        expect(slider.tick).assertEqual(c.outlineStrong);           // width-slider-tick
        expect(slider.thumb).assertEqual(c.accent);                 // width-slider-thumb
        expect(slider.halo).assertEqual(c.surfaceRaised);           // width-slider-halo
        expect(slider.preview).assertEqual(c.page);                 // width-slider-preview
        expect(InkWidthSliderLook.of(c, false).thumb).assertEqual(c.onSurfaceDisabled); // width-slider-disabled
        const tool = InkToolButtonLook.of(c);
        expect(tool.icon).assertEqual(c.onSurface);                 // tool-button-icon
        expect(tool.inkEdge).assertEqual(c.outlineStrong);          // tool-button-ink-edge
        expect(tool.selectedFill).assertEqual(c.accentContainer);   // tool-button-selected-fill
        expect(tool.selectedEdge).assertEqual(c.accent);            // tool-button-selected-edge
        expect(tool.selectedIcon).assertEqual(c.onAccentContainer); // tool-button-selected-icon
        expect(tool.disabled).assertEqual(c.onSurfaceDisabled);     // tool-button-disabled
      });
    });

    it('group5TrayAndPenBoxUseTheirElementTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const tray = InkToolTrayLook.of(c);
        expect(tray.fill).assertEqual(c.surfaceRaised);             // tool-tray-fill
        expect(tray.edge).assertEqual(c.outlineStrong);             // tool-tray-edge
        expect(tray.barrel).assertEqual(c.page);                    // tool-tray-barrel
        expect(tray.penEdge).assertEqual(c.outlineStrong);          // tool-tray-pen-edge
        expect(tray.lasso).assertEqual(c.accent);                   // tool-tray-lasso
        expect(tray.number).assertEqual(c.onSurface);               // tool-tray-number
        expect(tray.chosen).assertEqual(c.accent);                  // tool-tray-chosen
        expect(tray.muted).assertEqual(c.onSurfaceMuted);           // tool-tray-muted
        expect(tray.selectedFill).assertEqual(c.accentContainer);   // tool-tray-selected-fill
        expect(tray.selectedEdge).assertEqual(c.accent);            // tool-tray-selected-edge
        expect(tray.tile).assertEqual(c.surfaceSunken);             // tool-tray-tile
        expect(tray.disabled).assertEqual(c.onSurfaceDisabled);     // tool-tray-disabled
        const box = InkPenBoxLook.of(c);
        expect(box.label).assertEqual(c.onSurfaceMuted);            // pen-box-label
        expect(box.tile).assertEqual(c.surfaceRaised);              // pen-box-tile
        expect(box.tileEdge).assertEqual(c.outlineStrong);          // pen-box-tile-edge
        expect(box.name).assertEqual(c.onSurface);                  // pen-box-name
        expect(box.selectedFill).assertEqual(c.accentContainer);    // pen-box-selected-fill
        expect(box.selectedEdge).assertEqual(c.accent);             // pen-box-selected-edge
        expect(box.selectedText).assertEqual(c.onAccentContainer);  // pen-box-selected-text
        expect(box.track).assertEqual(c.outlineStrong);             // pen-box-track
        expect(box.fill).assertEqual(c.accent);                     // pen-box-fill
        expect(box.disabled).assertEqual(c.onSurfaceDisabled);      // pen-box-disabled
      });
      // The chosen pen stands 16 vp higher; a sample stroke stays between 1 and 12 vp, a highlighter's at least 8.
      expect(InkToolTrayLook.RAISE).assertEqual(16);
      expect(PenTileWidth.of(0.1, false)).assertEqual(1);
      expect(PenTileWidth.of(20, false)).assertEqual(12);
      expect(PenTileWidth.of(1, true)).assertEqual(8);
    });

    it('group5LooksFollowTheirElementPages', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const colorPicker = InkColorPickerLook.of(c);
        expect(colorPicker.panel).assertEqual(c.surfaceRaised); // color-picker-panel
        expect(colorPicker.edge).assertEqual(c.outlineStrong); // color-picker-edge
        expect(colorPicker.title).assertEqual(c.onSurface); // color-picker-title
        expect(colorPicker.label).assertEqual(c.onSurfaceMuted); // color-picker-label
        expect(colorPicker.icon).assertEqual(c.onSurface); // color-picker-icon
        expect(colorPicker.onFill).assertEqual(c.accentContainer); // color-picker-on-fill
        expect(colorPicker.onEdge).assertEqual(c.accent); // color-picker-on-edge
        expect(colorPicker.onIcon).assertEqual(c.onAccentContainer); // color-picker-on-icon
        expect(colorPicker.track).assertEqual(c.surfaceSunken); // color-picker-track
        expect(colorPicker.thumb).assertEqual(c.surfaceRaised); // color-picker-thumb
        expect(colorPicker.tabEdge).assertEqual(c.outlineStrong); // color-picker-tab-edge
        expect(colorPicker.ring).assertEqual(c.outlineStrong); // color-picker-ring
        expect(colorPicker.chosen).assertEqual(c.accent); // color-picker-chosen
        expect(colorPicker.highlight).assertEqual(c.surfaceSunken); // color-picker-highlight
        expect(colorPicker.disabled).assertEqual(c.onSurfaceDisabled); // color-picker-disabled
        expect(colorPicker.focus).assertEqual(c.focusRing); // color-picker-focus
        const quickPalette = InkQuickPaletteLook.of(c);
        expect(quickPalette.item).assertEqual(c.surfaceRaised); // quick-palette-item
        expect(quickPalette.edge).assertEqual(c.outlineStrong); // quick-palette-edge
        expect(quickPalette.icon).assertEqual(c.onSurface); // quick-palette-icon
        expect(quickPalette.inkEdge).assertEqual(c.outlineStrong); // quick-palette-ink-edge
        expect(quickPalette.current).assertEqual(c.accentContainer); // quick-palette-current
        expect(quickPalette.currentRing).assertEqual(c.accent); // quick-palette-current-ring
        expect(quickPalette.currentIcon).assertEqual(c.onAccentContainer); // quick-palette-current-icon
        expect(quickPalette.track).assertEqual(c.outline); // quick-palette-track
        expect(quickPalette.tip).assertEqual(c.lasso); // quick-palette-tip
        expect(quickPalette.highlight).assertEqual(c.surfaceSunken); // quick-palette-highlight
        expect(quickPalette.disabled).assertEqual(c.onSurfaceDisabled); // quick-palette-disabled
        expect(quickPalette.focus).assertEqual(c.focusRing); // quick-palette-focus
        const toolOptionsPanel = InkToolOptionsPanelLook.of(c);
        expect(toolOptionsPanel.fill).assertEqual(c.surfaceRaised); // tool-options-panel-fill
        expect(toolOptionsPanel.edge).assertEqual(c.outlineStrong); // tool-options-panel-edge
        expect(toolOptionsPanel.title).assertEqual(c.onSurface); // tool-options-panel-title
        expect(toolOptionsPanel.label).assertEqual(c.onSurfaceMuted); // tool-options-panel-label
        expect(toolOptionsPanel.text).assertEqual(c.onSurface); // tool-options-panel-text
        expect(toolOptionsPanel.track).assertEqual(c.surfaceSunken); // tool-options-panel-track
        expect(toolOptionsPanel.thumb).assertEqual(c.surfaceRaised); // tool-options-panel-thumb
        expect(toolOptionsPanel.choiceEdge).assertEqual(c.outlineStrong); // tool-options-panel-choice-edge
        expect(toolOptionsPanel.check).assertEqual(c.accent); // tool-options-panel-check
        expect(toolOptionsPanel.ring).assertEqual(c.outlineStrong); // tool-options-panel-ring
        expect(toolOptionsPanel.chosen).assertEqual(c.accent); // tool-options-panel-chosen
        expect(toolOptionsPanel.danger).assertEqual(c.danger); // tool-options-panel-danger
        expect(toolOptionsPanel.highlight).assertEqual(c.surfaceSunken); // tool-options-panel-highlight
        expect(toolOptionsPanel.disabled).assertEqual(c.onSurfaceDisabled); // tool-options-panel-disabled
        expect(toolOptionsPanel.focus).assertEqual(c.focusRing); // tool-options-panel-focus
        const shapePicker = InkShapePickerLook.of(c);
        expect(shapePicker.panel).assertEqual(c.surfaceRaised); // shape-picker-panel
        expect(shapePicker.edge).assertEqual(c.outline); // shape-picker-edge
        expect(shapePicker.label).assertEqual(c.onSurfaceMuted); // shape-picker-label
        expect(shapePicker.icon).assertEqual(c.onSurface); // shape-picker-icon
        expect(shapePicker.hover).assertEqual(c.surfaceSunken); // shape-picker-hover
        expect(shapePicker.selected).assertEqual(c.accentContainer); // shape-picker-selected
        expect(shapePicker.selectedEdge).assertEqual(c.accent); // shape-picker-selected-edge
        expect(shapePicker.selectedIcon).assertEqual(c.onAccentContainer); // shape-picker-selected-icon
        expect(shapePicker.optionEdge).assertEqual(c.outlineStrong); // shape-picker-option-edge
        expect(shapePicker.disabled).assertEqual(c.onSurfaceDisabled); // shape-picker-disabled
        expect(shapePicker.focus).assertEqual(c.focusRing); // shape-picker-focus
        expect(shapePicker.line).assertEqual(c.lasso); // shape-picker-line
        expect(shapePicker.handle).assertEqual(c.page); // shape-picker-handle
        expect(shapePicker.halo).assertEqual(c.page); // shape-picker-halo
        expect(shapePicker.chip).assertEqual(c.lasso); // shape-picker-chip
        expect(shapePicker.chipLabel).assertEqual(c.page); // shape-picker-chip-label
        const layersPanel = InkLayersPanelLook.of(c);
        expect(layersPanel.title).assertEqual(c.onSurface); // layers-panel-title
        expect(layersPanel.text).assertEqual(c.onSurface); // layers-panel-text
        expect(layersPanel.icon).assertEqual(c.onSurfaceMuted); // layers-panel-icon
        expect(layersPanel.muted).assertEqual(c.onSurfaceMuted); // layers-panel-muted
        expect(layersPanel.action).assertEqual(c.accent); // layers-panel-action
        expect(layersPanel.divider).assertEqual(c.outline); // layers-panel-divider
        expect(layersPanel.hover).assertEqual(c.surfaceSunken); // layers-panel-hover
        expect(layersPanel.selected).assertEqual(c.accentContainer); // layers-panel-selected
        expect(layersPanel.selectedEdge).assertEqual(c.accent); // layers-panel-selected-edge
        expect(layersPanel.selectedText).assertEqual(c.onAccentContainer); // layers-panel-selected-text
        expect(layersPanel.lift).assertEqual(c.surfaceRaised); // layers-panel-lift
        expect(layersPanel.liftEdge).assertEqual(c.outlineStrong); // layers-panel-lift-edge
        expect(layersPanel.menu).assertEqual(c.surfaceRaised); // layers-panel-menu
        expect(layersPanel.menuEdge).assertEqual(c.outline); // layers-panel-menu-edge
        expect(layersPanel.danger).assertEqual(c.danger); // layers-panel-danger
        expect(layersPanel.disabled).assertEqual(c.onSurfaceDisabled); // layers-panel-disabled
        expect(layersPanel.focus).assertEqual(c.focusRing); // layers-panel-focus
        const addPageOptions = InkAddPageOptionsLook.of(c);
        expect(addPageOptions.label).assertEqual(c.onSurfaceMuted); // add-page-options-label
        expect(addPageOptions.text).assertEqual(c.onSurface); // add-page-options-text
        expect(addPageOptions.edge).assertEqual(c.outlineStrong); // add-page-options-edge
        expect(addPageOptions.ring).assertEqual(c.accent); // add-page-options-ring
        expect(addPageOptions.track).assertEqual(c.surfaceSunken); // add-page-options-track
        expect(addPageOptions.segmentFill).assertEqual(c.surfaceRaised); // add-page-options-segment-fill
        expect(addPageOptions.switchOn).assertEqual(c.accent); // add-page-options-switch-on
        expect(addPageOptions.knob).assertEqual(c.onAccent); // add-page-options-knob
        expect(addPageOptions.tilePage).assertEqual(c.page); // add-page-options-tile-page
        expect(addPageOptions.tileLine).assertEqual(c.templateLine); // add-page-options-tile-line
        expect(addPageOptions.importColor).assertEqual(c.accent); // add-page-options-import
        expect(addPageOptions.button).assertEqual(c.accent); // add-page-options-button
        expect(addPageOptions.buttonLabel).assertEqual(c.onAccent); // add-page-options-button-label
        expect(addPageOptions.disabled).assertEqual(c.onSurfaceDisabled); // add-page-options-disabled
        expect(addPageOptions.focus).assertEqual(c.focusRing); // add-page-options-focus
        const stickerPicker = InkStickerPickerLook.of(c);
        expect(stickerPicker.track).assertEqual(c.surfaceSunken); // sticker-picker-track
        expect(stickerPicker.tab).assertEqual(c.onSurfaceMuted); // sticker-picker-tab
        expect(stickerPicker.tabFill).assertEqual(c.surfaceRaised); // sticker-picker-tab-fill
        expect(stickerPicker.tabEdge).assertEqual(c.outlineStrong); // sticker-picker-tab-edge
        expect(stickerPicker.tabLabel).assertEqual(c.onSurface); // sticker-picker-tab-label
        expect(stickerPicker.tile).assertEqual(c.surfaceSunken); // sticker-picker-tile
        expect(stickerPicker.tileEdge).assertEqual(c.outlineStrong); // sticker-picker-tile-edge
        expect(stickerPicker.frame).assertEqual(c.lasso); // sticker-picker-frame
        expect(stickerPicker.handle).assertEqual(c.page); // sticker-picker-handle
        expect(stickerPicker.disabled).assertEqual(c.onSurfaceDisabled); // sticker-picker-disabled
        expect(stickerPicker.focus).assertEqual(c.focusRing); // sticker-picker-focus
        const lockBadge = InkLockBadgeLook.of(c);
        expect(lockBadge.plate).assertEqual(c.surfaceRaised); // lock-badge-plate
        expect(lockBadge.icon).assertEqual(c.onSurface); // lock-badge-icon
        expect(lockBadge.word).assertEqual(c.onSurface); // lock-badge-word
        const pageStrip = InkPageStripLook.of(c);
        expect(pageStrip.fill).assertEqual(c.surfaceRaised); // page-strip-fill
        expect(pageStrip.edge).assertEqual(c.outline); // page-strip-edge
        expect(pageStrip.page).assertEqual(c.page); // page-strip-page
        expect(pageStrip.pageEdge).assertEqual(c.outline); // page-strip-page-edge
        expect(pageStrip.number).assertEqual(c.onSurfaceMuted); // page-strip-number
        expect(pageStrip.current).assertEqual(c.accent); // page-strip-current
        expect(pageStrip.hover).assertEqual(c.surfaceSunken); // page-strip-hover
        expect(pageStrip.mark).assertEqual(c.lasso); // page-strip-mark
        expect(pageStrip.badge).assertEqual(c.accent); // page-strip-badge
        expect(pageStrip.badgeLabel).assertEqual(c.onAccent); // page-strip-badge-label
        expect(pageStrip.add).assertEqual(c.surfaceSunken); // page-strip-add
        expect(pageStrip.addEdge).assertEqual(c.outlineStrong); // page-strip-add-edge
        expect(pageStrip.addIcon).assertEqual(c.onSurface); // page-strip-add-icon
        expect(pageStrip.liftEdge).assertEqual(c.outlineStrong); // page-strip-lift-edge
        expect(pageStrip.drop).assertEqual(c.accent); // page-strip-drop
        expect(pageStrip.disabled).assertEqual(c.onSurfaceDisabled); // page-strip-disabled
        expect(pageStrip.focus).assertEqual(c.focusRing); // page-strip-focus
        const pageThumbnail = InkPageThumbnailLook.of(c);
        expect(pageThumbnail.page).assertEqual(c.page); // page-thumbnail-page
        expect(pageThumbnail.line).assertEqual(c.templateLine); // page-thumbnail-line
        expect(pageThumbnail.edge).assertEqual(c.outlineStrong); // page-thumbnail-edge
        expect(pageThumbnail.number).assertEqual(c.onSurfaceMuted); // page-thumbnail-number
        expect(pageThumbnail.title).assertEqual(c.onSurface); // page-thumbnail-title
        expect(pageThumbnail.ring).assertEqual(c.accent); // page-thumbnail-ring
        expect(pageThumbnail.numberCurrent).assertEqual(c.accent); // page-thumbnail-number-current
        expect(pageThumbnail.checkFill).assertEqual(c.accent); // page-thumbnail-check-fill
        expect(pageThumbnail.check).assertEqual(c.onAccent); // page-thumbnail-check
        expect(pageThumbnail.chevron).assertEqual(c.onSurfaceMuted); // page-thumbnail-chevron
        expect(pageThumbnail.disabled).assertEqual(c.onSurfaceDisabled); // page-thumbnail-disabled
        expect(pageThumbnail.focus).assertEqual(c.focusRing); // page-thumbnail-focus
        const outline = InkOutlineLook.of(c);
        expect(outline.caption).assertEqual(c.onSurfaceMuted); // outline-caption
        expect(outline.heading).assertEqual(c.onSurface); // outline-heading
        expect(outline.page).assertEqual(c.onSurfaceMuted); // outline-page
        expect(outline.disclosure).assertEqual(c.onSurfaceMuted); // outline-disclosure
        expect(outline.indent).assertEqual(c.outline); // outline-indent
        expect(outline.currentFill).assertEqual(c.accentContainer); // outline-current-fill
        expect(outline.currentEdge).assertEqual(c.accent); // outline-current-edge
        expect(outline.currentText).assertEqual(c.onAccentContainer); // outline-current-text
        expect(outline.cover).assertEqual(c.surfaceSunken); // outline-cover
        expect(outline.track).assertEqual(c.surfaceSunken); // outline-track
        expect(outline.progress).assertEqual(c.accent); // outline-progress
        expect(outline.disabled).assertEqual(c.onSurfaceDisabled); // outline-disabled
        expect(outline.focus).assertEqual(c.focusRing); // outline-focus
        const zoomWindow = InkZoomWindowLook.of(c);
        expect(zoomWindow.box).assertEqual(c.lasso); // zoom-window-box
        expect(zoomWindow.halo).assertEqual(c.page); // zoom-window-halo
        expect(zoomWindow.panel).assertEqual(c.surfaceRaised); // zoom-window-panel
        expect(zoomWindow.edge).assertEqual(c.outline); // zoom-window-edge
        expect(zoomWindow.area).assertEqual(c.page); // zoom-window-area
        expect(zoomWindow.areaEdge).assertEqual(c.outlineStrong); // zoom-window-area-edge
        expect(zoomWindow.line).assertEqual(c.templateLine); // zoom-window-line
        expect(zoomWindow.icon).assertEqual(c.onSurface); // zoom-window-icon
        expect(zoomWindow.hover).assertEqual(c.surfaceSunken); // zoom-window-hover
        expect(zoomWindow.disabled).assertEqual(c.onSurfaceDisabled); // zoom-window-disabled
        expect(zoomWindow.focus).assertEqual(c.focusRing); // zoom-window-focus
        const lassoSelection = InkLassoSelectionLook.of(c);
        expect(lassoSelection.line).assertEqual(c.lasso); // lasso-selection-line
        expect(lassoSelection.halo).assertEqual(c.page); // lasso-selection-halo
        expect(lassoSelection.handle).assertEqual(c.page); // lasso-selection-handle
        expect(lassoSelection.handleEdge).assertEqual(c.lasso); // lasso-selection-handle-edge
        expect(lassoSelection.handleActive).assertEqual(c.lasso); // lasso-selection-handle-active
        expect(lassoSelection.chip).assertEqual(c.lasso); // lasso-selection-chip
        expect(lassoSelection.chipLabel).assertEqual(c.page); // lasso-selection-chip-label
        expect(lassoSelection.focus).assertEqual(c.lasso); // lasso-selection-focus
        const ruler = InkRulerLook.of(c);
        expect(ruler.body).assertEqual(c.page); // ruler-body
        expect(ruler.mark).assertEqual(c.lasso); // ruler-mark
        expect(ruler.chip).assertEqual(c.lasso); // ruler-chip
        expect(ruler.chipLabel).assertEqual(c.page); // ruler-chip-label
        expect(ruler.focusPage).assertEqual(c.lasso); // ruler-focus-page
        expect(ruler.panel).assertEqual(c.surfaceRaised); // ruler-panel
        expect(ruler.panelEdge).assertEqual(c.outline); // ruler-panel-edge
        expect(ruler.field).assertEqual(c.surfaceSunken); // ruler-field
        expect(ruler.fieldEdge).assertEqual(c.outlineStrong); // ruler-field-edge
        expect(ruler.text).assertEqual(c.onSurface); // ruler-text
        expect(ruler.muted).assertEqual(c.onSurfaceMuted); // ruler-muted
        expect(ruler.optionEdge).assertEqual(c.outlineStrong); // ruler-option-edge
        expect(ruler.selected).assertEqual(c.accentContainer); // ruler-selected
        expect(ruler.selectedEdge).assertEqual(c.accent); // ruler-selected-edge
        expect(ruler.selectedText).assertEqual(c.onAccentContainer); // ruler-selected-text
        expect(ruler.action).assertEqual(c.accent); // ruler-action
        expect(ruler.disabled).assertEqual(c.onSurfaceDisabled); // ruler-disabled
        expect(ruler.focus).assertEqual(c.focusRing); // ruler-focus
        const guideLine = InkGuideLineLook.of(c);
        expect(guideLine.line).assertEqual(c.lasso); // guide-line-line
        expect(guideLine.halo).assertEqual(c.page); // guide-line-halo
        expect(guideLine.handle).assertEqual(c.lasso); // guide-line-handle
        expect(guideLine.handleIcon).assertEqual(c.page); // guide-line-handle-icon
        expect(guideLine.chip).assertEqual(c.lasso); // guide-line-chip
        expect(guideLine.chipLabel).assertEqual(c.page); // guide-line-chip-label
        expect(guideLine.focus).assertEqual(c.lasso); // guide-line-focus
        const laserPointer = InkLaserPointerLook.of(c);
        expect(laserPointer.halo).assertEqual(c.page); // laser-pointer-halo
        const fingerChip = InkFingerChipLook.of(c);
        expect(fingerChip.pill).assertEqual(c.lasso); // finger-chip-pill
        expect(fingerChip.label).assertEqual(c.page); // finger-chip-label
        expect(fingerChip.halo).assertEqual(c.page); // finger-chip-halo
        expect(fingerChip.ring).assertEqual(c.lasso); // finger-chip-ring
        const textBox = InkTextBoxLook.of(c);
        expect(textBox.frame).assertEqual(c.lasso); // text-box-frame
        expect(textBox.handle).assertEqual(c.page); // text-box-handle
        expect(textBox.cursor).assertEqual(c.lasso); // text-box-cursor
        expect(textBox.offer).assertEqual(c.lasso); // text-box-offer
        expect(textBox.offerLabel).assertEqual(c.page); // text-box-offer-label
        expect(textBox.focus).assertEqual(c.lasso); // text-box-focus
        const table = InkTableLook.of(c);
        expect(table.selected).assertEqual(c.lasso); // table-selected
        expect(table.cursor).assertEqual(c.lasso); // table-cursor
        expect(table.add).assertEqual(c.lasso); // table-add
        expect(table.addIcon).assertEqual(c.page); // table-add-icon
        expect(table.focus).assertEqual(c.lasso); // table-focus
        const linkChip = InkLinkChipLook.of(c);
        expect(linkChip.fill).assertEqual(c.page); // link-chip-fill
        expect(linkChip.edge).assertEqual(c.lasso); // link-chip-edge
        expect(linkChip.text).assertEqual(c.lasso); // link-chip-text
        expect(linkChip.pressedFill).assertEqual(c.lasso); // link-chip-pressed-fill
        expect(linkChip.pressedText).assertEqual(c.page); // link-chip-pressed-text
        expect(linkChip.pill).assertEqual(c.lasso); // link-chip-pill
        expect(linkChip.pillText).assertEqual(c.page); // link-chip-pill-text
        expect(linkChip.focus).assertEqual(c.lasso); // link-chip-focus
        const whiteboardMinimap = InkWhiteboardMinimapLook.of(c);
        expect(whiteboardMinimap.fill).assertEqual(c.surfaceRaised); // whiteboard-minimap-fill
        expect(whiteboardMinimap.edge).assertEqual(c.lasso); // whiteboard-minimap-edge
        expect(whiteboardMinimap.content).assertEqual(c.onSurfaceMuted); // whiteboard-minimap-content
        expect(whiteboardMinimap.frame).assertEqual(c.accent); // whiteboard-minimap-frame
        expect(whiteboardMinimap.zoom).assertEqual(c.onSurfaceMuted); // whiteboard-minimap-zoom
        expect(whiteboardMinimap.disabled).assertEqual(c.onSurfaceDisabled); // whiteboard-minimap-disabled
        expect(whiteboardMinimap.focus).assertEqual(c.lasso); // whiteboard-minimap-focus
        const connector = InkConnectorLook.of(c);
        expect(connector.labelPlate).assertEqual(c.page); // connector-label-plate
        expect(connector.pointFill).assertEqual(c.page); // connector-point-fill
        expect(connector.point).assertEqual(c.lasso); // connector-point
        expect(connector.pointActive).assertEqual(c.lasso); // connector-point-active
        expect(connector.handle).assertEqual(c.lasso); // connector-handle
        expect(connector.focus).assertEqual(c.lasso); // connector-focus
        const tapeStrip = InkTapeStripLook.of(c);
        expect(tapeStrip.numberPlate).assertEqual(c.lasso); // tape-strip-number-plate
        expect(tapeStrip.number).assertEqual(c.page); // tape-strip-number
        expect(tapeStrip.peeledEdge).assertEqual(c.lasso); // tape-strip-peeled-edge
        expect(tapeStrip.focus).assertEqual(c.lasso); // tape-strip-focus
        expect(tapeStrip.cover).assertEqual(c.danger); // tape-strip-cover
        expect(tapeStrip.coverNumber).assertEqual(c.onDanger); // tape-strip-cover-number
        const presenceCursor = InkPresenceCursorLook.of(c);
        expect(presenceCursor.pointerEdge).assertEqual(c.page); // presence-cursor-pointer-edge
        expect(presenceCursor.tag).assertEqual(c.lasso); // presence-cursor-tag
        expect(presenceCursor.nameColor).assertEqual(c.page); // presence-cursor-name
        expect(presenceCursor.bar).assertEqual(c.surfaceRaised); // presence-cursor-bar
        expect(presenceCursor.barEdge).assertEqual(c.outline); // presence-cursor-bar-edge
        expect(presenceCursor.avatar).assertEqual(c.surfaceSunken); // presence-cursor-avatar
        expect(presenceCursor.initial).assertEqual(c.onSurface); // presence-cursor-initial
        expect(presenceCursor.avatarEdgeOffline).assertEqual(c.outlineStrong); // presence-cursor-avatar-edge-offline
        expect(presenceCursor.who).assertEqual(c.onSurface); // presence-cursor-who
        expect(presenceCursor.where).assertEqual(c.onSurfaceMuted); // presence-cursor-where
        expect(presenceCursor.offline).assertEqual(c.onSurfaceMuted); // presence-cursor-offline
        expect(presenceCursor.follow).assertEqual(c.accent); // presence-cursor-follow
        expect(presenceCursor.followingFill).assertEqual(c.accentContainer); // presence-cursor-following-fill
        expect(presenceCursor.followingEdge).assertEqual(c.accent); // presence-cursor-following-edge
        expect(presenceCursor.followingLabel).assertEqual(c.onAccentContainer); // presence-cursor-following-label
        expect(presenceCursor.disabled).assertEqual(c.onSurfaceDisabled); // presence-cursor-disabled
        expect(presenceCursor.focus).assertEqual(c.focusRing); // presence-cursor-focus
        const stickyNote = InkStickyNoteLook.of(c);
        expect(stickyNote.handle).assertEqual(c.lasso); // sticky-note-handle
        expect(stickyNote.handleRing).assertEqual(c.page); // sticky-note-handle-ring
        expect(stickyNote.focus).assertEqual(c.lasso); // sticky-note-focus
        const videoOnPage = InkVideoOnPageLook.of(c);
        expect(videoOnPage.plate).assertEqual(c.surfaceRaised); // video-on-page-plate
        expect(videoOnPage.icon).assertEqual(c.onSurface); // video-on-page-icon
        expect(videoOnPage.time).assertEqual(c.onSurface); // video-on-page-time
        expect(videoOnPage.track).assertEqual(c.outlineStrong); // video-on-page-track
        expect(videoOnPage.played).assertEqual(c.accent); // video-on-page-played
        expect(videoOnPage.elapsed).assertEqual(c.onSurfaceMuted); // video-on-page-elapsed
        expect(videoOnPage.linkChip).assertEqual(c.lasso); // video-on-page-link-chip
        expect(videoOnPage.linkText).assertEqual(c.page); // video-on-page-link-text
        expect(videoOnPage.message).assertEqual(c.onSurface); // video-on-page-message
        expect(videoOnPage.action).assertEqual(c.accent); // video-on-page-action
        expect(videoOnPage.disabled).assertEqual(c.onSurfaceDisabled); // video-on-page-disabled
        expect(videoOnPage.handle).assertEqual(c.lasso); // video-on-page-handle
        expect(videoOnPage.handleRing).assertEqual(c.page); // video-on-page-handle-ring
        expect(videoOnPage.focus).assertEqual(c.lasso); // video-on-page-focus
        const liveMathAnswer = InkLiveMathAnswerLook.of(c);
        expect(liveMathAnswer.answer).assertEqual(Ink.inkBlue); // live-math-answer-answer: ink-blue (Ali's decision 5)
        expect(liveMathAnswer.ring).assertEqual(c.lasso); // live-math-answer-ring
        expect(liveMathAnswer.pageFocus).assertEqual(c.lasso); // live-math-answer-page-focus
        expect(liveMathAnswer.problemPlate).assertEqual(c.warningContainer); // live-math-answer-problem-plate
        expect(liveMathAnswer.problem).assertEqual(c.warning); // live-math-answer-problem
        expect(liveMathAnswer.label).assertEqual(c.onSurface); // live-math-answer-label
        expect(liveMathAnswer.card).assertEqual(c.surfaceRaised); // live-math-answer-card
        expect(liveMathAnswer.cardEdge).assertEqual(c.lasso); // live-math-answer-card-edge
        expect(liveMathAnswer.result).assertEqual(c.onSurface); // live-math-answer-result
        expect(liveMathAnswer.working).assertEqual(c.onSurfaceMuted); // live-math-answer-working
        expect(liveMathAnswer.chip).assertEqual(c.surfaceSunken); // live-math-answer-chip
        expect(liveMathAnswer.chipText).assertEqual(c.onSurface); // live-math-answer-chip-text
        expect(liveMathAnswer.step).assertEqual(c.onSurface); // live-math-answer-step
        expect(liveMathAnswer.stepDisabled).assertEqual(c.onSurfaceDisabled); // live-math-answer-step-disabled
        expect(liveMathAnswer.action).assertEqual(c.accent); // live-math-answer-action
        expect(liveMathAnswer.pill).assertEqual(c.accent); // live-math-answer-pill
        expect(liveMathAnswer.pillText).assertEqual(c.onAccent); // live-math-answer-pill-text
        expect(liveMathAnswer.focus).assertEqual(c.focusRing); // live-math-answer-focus
        const formulaGraph = InkFormulaGraphLook.of(c);
        expect(formulaGraph.sheet).assertEqual(c.surfaceRaised); // formula-graph-sheet
        expect(formulaGraph.text).assertEqual(c.onSurface); // formula-graph-text
        expect(formulaGraph.label).assertEqual(c.onSurfaceMuted); // formula-graph-label
        expect(formulaGraph.preview).assertEqual(c.surfaceSunken); // formula-graph-preview
        expect(formulaGraph.fieldEdge).assertEqual(c.outlineStrong); // formula-graph-field-edge
        expect(formulaGraph.error).assertEqual(c.danger); // formula-graph-error
        expect(formulaGraph.action).assertEqual(c.accent); // formula-graph-action
        expect(formulaGraph.disabled).assertEqual(c.onSurfaceDisabled); // formula-graph-disabled
        expect(formulaGraph.track).assertEqual(c.outlineStrong); // formula-graph-track
        expect(formulaGraph.fill).assertEqual(c.accent); // formula-graph-fill
        expect(formulaGraph.thumb).assertEqual(c.surfaceRaised); // formula-graph-thumb
        expect(formulaGraph.thumbEdge).assertEqual(c.outlineStrong); // formula-graph-thumb-edge
        expect(formulaGraph.focus).assertEqual(c.focusRing); // formula-graph-focus
        expect(formulaGraph.grid).assertEqual(c.templateLine); // formula-graph-grid
        expect(formulaGraph.handle).assertEqual(c.lasso); // formula-graph-handle
        expect(formulaGraph.handleRing).assertEqual(c.page); // formula-graph-handle-ring
      });
    });
    it('quickPaletteRingStaysOnScreen', 0, () => {
      // Near the top left corner the ring moves inward: radius 84 plus half a plate (24).
      const centre: InkPalettePoint = InkPaletteGeometry.centre(10, 10, 84, 800, 600);
      expect(centre.x).assertEqual(108);
      expect(centre.y).assertEqual(108);
      const free: InkPalettePoint = InkPaletteGeometry.centre(400, 300, 84, 800, 600);
      expect(free.x).assertEqual(400);
      // The first plate is at the top; ten plates go round once, clockwise (counterclockwise in Arabic).
      const places: InkPalettePoint[] = InkPaletteGeometry.places(10, 84, free, false);
      expect(places.length).assertEqual(10);
      expect(Math.round(places[0].x)).assertEqual(400);
      expect(Math.round(places[0].y)).assertEqual(216);
      expect(places[1].x > 400).assertTrue();
      expect(InkPaletteGeometry.places(10, 84, free, true)[1].x < 400).assertTrue();
    });

    it('panelPartsTakeTheirElementsTokens', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        expect(InkPanelLook.of(c, InkToolPanelKind.COLOR_PICKER).thumbEdge).assertEqual(c.outlineStrong); // color-picker-tab-edge
        expect(InkPanelLook.of(c, InkToolPanelKind.TOOL_OPTIONS).onIcon).assertEqual(c.accent);         // tool-options-panel-check
        expect(InkPanelLook.of(c, InkToolPanelKind.SHAPE_PICKER).onFill).assertEqual(c.accentContainer); // shape-picker-selected
        expect(InkPanelLook.of(c, InkToolPanelKind.STICKER_PICKER).track).assertEqual(c.surfaceSunken);  // sticker-picker-track
        expect(InkPanelLook.of(c, InkToolPanelKind.ZOOM_WINDOW).fill).assertEqual(c.surfaceRaised);      // zoom-window-panel
      });
    });

    it('group6LooksFollowTheirElementPages', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const backlinks = InkBacklinksLook.of(c);
        expect(backlinks.title).assertEqual(c.onSurfaceMuted); // backlinks-title
        expect(backlinks.card).assertEqual(c.surfaceRaised); // backlinks-card
        expect(backlinks.cardEdge).assertEqual(c.outlineStrong); // backlinks-card-edge
        expect(backlinks.icon).assertEqual(c.onSurfaceMuted); // backlinks-icon
        expect(backlinks.note).assertEqual(c.onSurface); // backlinks-note
        expect(backlinks.snippet).assertEqual(c.onSurfaceMuted); // backlinks-snippet
        expect(backlinks.markFill).assertEqual(c.accentContainer); // backlinks-mark-fill
        expect(backlinks.mark).assertEqual(c.onAccentContainer); // backlinks-mark
        expect(backlinks.word).assertEqual(c.onSurface); // backlinks-word
        expect(backlinks.wordLine).assertEqual(c.onSurfaceMuted); // backlinks-word-line
        expect(backlinks.action).assertEqual(c.accent); // backlinks-action
        expect(backlinks.progress).assertEqual(c.accent); // backlinks-progress
        expect(backlinks.track).assertEqual(c.surfaceSunken); // backlinks-track
        expect(backlinks.disabled).assertEqual(c.onSurfaceDisabled); // backlinks-disabled
        expect(backlinks.focus).assertEqual(c.focusRing); // backlinks-focus
        const editorBlocks = InkEditorBlocksLook.of(c);
        expect(editorBlocks.heading).assertEqual(c.onSurface); // editor-blocks-heading
        expect(editorBlocks.body).assertEqual(c.onSurface); // editor-blocks-body
        expect(editorBlocks.link).assertEqual(c.accent); // editor-blocks-link
        expect(editorBlocks.noteFill).assertEqual(c.accentContainer); // editor-blocks-note-fill
        expect(editorBlocks.noteIcon).assertEqual(c.accent); // editor-blocks-note-icon
        expect(editorBlocks.noteText).assertEqual(c.onAccentContainer); // editor-blocks-note-text
        expect(editorBlocks.tipFill).assertEqual(c.successContainer); // editor-blocks-tip-fill
        expect(editorBlocks.tipIcon).assertEqual(c.success); // editor-blocks-tip-icon
        expect(editorBlocks.warningFill).assertEqual(c.warningContainer); // editor-blocks-warning-fill
        expect(editorBlocks.warningIcon).assertEqual(c.warning); // editor-blocks-warning-icon
        expect(editorBlocks.dangerFill).assertEqual(c.dangerContainer); // editor-blocks-danger-fill
        expect(editorBlocks.dangerIcon).assertEqual(c.danger); // editor-blocks-danger-icon
        expect(editorBlocks.calloutText).assertEqual(c.onSurface); // editor-blocks-callout-text
        expect(editorBlocks.quoteBar).assertEqual(c.outlineStrong); // editor-blocks-quote-bar
        expect(editorBlocks.quoteText).assertEqual(c.onSurfaceMuted); // editor-blocks-quote-text
        expect(editorBlocks.box).assertEqual(c.outlineStrong); // editor-blocks-box
        expect(editorBlocks.boxOn).assertEqual(c.accent); // editor-blocks-box-on
        expect(editorBlocks.check).assertEqual(c.onAccent); // editor-blocks-check
        expect(editorBlocks.doneText).assertEqual(c.onSurfaceMuted); // editor-blocks-done-text
        expect(editorBlocks.codeFill).assertEqual(c.surfaceSunken); // editor-blocks-code-fill
        expect(editorBlocks.code).assertEqual(c.onSurface); // editor-blocks-code
        expect(editorBlocks.codeMeta).assertEqual(c.onSurfaceMuted); // editor-blocks-code-meta
        expect(editorBlocks.copy).assertEqual(c.accent); // editor-blocks-copy
        expect(editorBlocks.activeEdge).assertEqual(c.accent); // editor-blocks-active-edge
        expect(editorBlocks.embedEdge).assertEqual(c.outlineStrong); // editor-blocks-embed-edge
        expect(editorBlocks.embedTitle).assertEqual(c.onSurface); // editor-blocks-embed-title
        expect(editorBlocks.inkPage).assertEqual(c.pageTinted); // editor-blocks-ink-page
        expect(editorBlocks.inkLines).assertEqual(c.templateLineTinted); // editor-blocks-ink-lines
        expect(editorBlocks.ink).assertEqual(c.inkDisplayCap); // editor-blocks-ink
        expect(editorBlocks.label).assertEqual(c.onSurfaceMuted); // editor-blocks-label
        expect(editorBlocks.handle).assertEqual(c.accent); // editor-blocks-handle
        expect(editorBlocks.handleRing).assertEqual(c.surfaceRaised); // editor-blocks-handle-ring
        expect(editorBlocks.node).assertEqual(c.surfaceRaised); // editor-blocks-node
        expect(editorBlocks.nodeEdge).assertEqual(c.outlineStrong); // editor-blocks-node-edge
        expect(editorBlocks.nodeText).assertEqual(c.onSurface); // editor-blocks-node-text
        expect(editorBlocks.arrow).assertEqual(c.onSurfaceMuted); // editor-blocks-arrow
        expect(editorBlocks.formula).assertEqual(c.onSurface); // editor-blocks-formula
        expect(editorBlocks.error).assertEqual(c.danger); // editor-blocks-error
        expect(editorBlocks.photoA).assertEqual(c.accentContainer); // editor-blocks-photo-a
        expect(editorBlocks.photoB).assertEqual(c.successContainer); // editor-blocks-photo-b
        expect(editorBlocks.disabled).assertEqual(c.onSurfaceDisabled); // editor-blocks-disabled
        expect(editorBlocks.checkDisabled).assertEqual(c.surfaceRaised); // editor-blocks-check-disabled
        expect(editorBlocks.focus).assertEqual(c.focusRing); // editor-blocks-focus
        const epubReaderSettings = InkEpubReaderSettingsLook.of(c);
        expect(epubReaderSettings.panel).assertEqual(c.surfaceRaised); // epub-reader-settings-panel
        expect(epubReaderSettings.edge).assertEqual(c.outline); // epub-reader-settings-edge
        expect(epubReaderSettings.label).assertEqual(c.onSurfaceMuted); // epub-reader-settings-label
        expect(epubReaderSettings.text).assertEqual(c.onSurface); // epub-reader-settings-text
        expect(epubReaderSettings.track).assertEqual(c.outlineStrong); // epub-reader-settings-track
        expect(epubReaderSettings.fill).assertEqual(c.accent); // epub-reader-settings-fill
        expect(epubReaderSettings.option).assertEqual(c.surfaceSunken); // epub-reader-settings-option
        expect(epubReaderSettings.chosen).assertEqual(c.accent); // epub-reader-settings-chosen
        expect(epubReaderSettings.swatchEdge).assertEqual(c.outlineStrong); // epub-reader-settings-swatch-edge
        expect(epubReaderSettings.disabled).assertEqual(c.onSurfaceDisabled); // epub-reader-settings-disabled
        expect(epubReaderSettings.focus).assertEqual(c.focusRing); // epub-reader-settings-focus
        const excerpt = InkExcerptLook.of(c);
        expect(excerpt.clip).assertEqual(c.page); // excerpt-clip
        expect(excerpt.edge).assertEqual(c.outline); // excerpt-edge
        expect(excerpt.footer).assertEqual(c.surfaceRaised); // excerpt-footer
        expect(excerpt.source).assertEqual(c.accent); // excerpt-source
        expect(excerpt.highlight).assertEqual(c.surfaceSunken); // excerpt-highlight
        expect(excerpt.select).assertEqual(c.lasso); // excerpt-select
        expect(excerpt.selectHalo).assertEqual(c.page); // excerpt-select-halo
        expect(excerpt.title).assertEqual(c.onSurface); // excerpt-title
        expect(excerpt.meta).assertEqual(c.onSurfaceMuted); // excerpt-meta
        expect(excerpt.disabled).assertEqual(c.onSurfaceDisabled); // excerpt-disabled
        expect(excerpt.focus).assertEqual(c.focusRing); // excerpt-focus
        const extraMargin = InkExtraMarginLook.of(c);
        expect(extraMargin.paper).assertEqual(c.page); // extra-margin-paper
        expect(extraMargin.lines).assertEqual(c.templateLine); // extra-margin-lines
        expect(extraMargin.join).assertEqual(c.lasso); // extra-margin-join
        expect(extraMargin.handle).assertEqual(c.surfaceRaised); // extra-margin-handle
        expect(extraMargin.handleEdge).assertEqual(c.outlineStrong); // extra-margin-handle-edge
        expect(extraMargin.grip).assertEqual(c.onSurfaceMuted); // extra-margin-grip
        expect(extraMargin.label).assertEqual(c.onSurface); // extra-margin-label
        expect(extraMargin.disabled).assertEqual(c.onSurfaceDisabled); // extra-margin-disabled
        expect(extraMargin.focus).assertEqual(c.focusRing); // extra-margin-focus
        const formatBar = InkFormatBarLook.of(c);
        expect(formatBar.bar).assertEqual(c.surfaceRaised); // format-bar-bar
        expect(formatBar.edge).assertEqual(c.outline); // format-bar-edge
        expect(formatBar.tool).assertEqual(c.onSurface); // format-bar-tool
        expect(formatBar.label).assertEqual(c.onSurfaceMuted); // format-bar-label
        expect(formatBar.onFill).assertEqual(c.accentContainer); // format-bar-on-fill
        expect(formatBar.onEdge).assertEqual(c.accent); // format-bar-on-edge
        expect(formatBar.onTool).assertEqual(c.onAccentContainer); // format-bar-on-tool
        expect(formatBar.separator).assertEqual(c.outline); // format-bar-separator
        expect(formatBar.style).assertEqual(c.onSurface); // format-bar-style
        expect(formatBar.styleQuiet).assertEqual(c.onSurfaceMuted); // format-bar-style-quiet
        expect(formatBar.check).assertEqual(c.accent); // format-bar-check
        expect(formatBar.disabled).assertEqual(c.onSurfaceDisabled); // format-bar-disabled
        expect(formatBar.focus).assertEqual(c.focusRing); // format-bar-focus
        const highlightColors = InkHighlightColorsLook.of(c);
        expect(highlightColors.label).assertEqual(c.onSurfaceMuted); // highlight-colors-label
        expect(highlightColors.edge).assertEqual(c.outlineStrong); // highlight-colors-edge
        expect(highlightColors.nameColor).assertEqual(c.onSurface); // highlight-colors-name
        expect(highlightColors.check).assertEqual(c.accent); // highlight-colors-check
        expect(highlightColors.highlight).assertEqual(c.surfaceSunken); // highlight-colors-highlight
        expect(highlightColors.disabled).assertEqual(c.onSurfaceDisabled); // highlight-colors-disabled
        expect(highlightColors.focus).assertEqual(c.focusRing); // highlight-colors-focus
        const kanbanBoard = InkKanbanBoardLook.of(c);
        expect(kanbanBoard.column).assertEqual(c.surfaceSunken); // kanban-board-column
        expect(kanbanBoard.columnIcon).assertEqual(c.onSurfaceMuted); // kanban-board-column-icon
        expect(kanbanBoard.columnTitle).assertEqual(c.onSurface); // kanban-board-column-title
        expect(kanbanBoard.count).assertEqual(c.onSurfaceMuted); // kanban-board-count
        expect(kanbanBoard.card).assertEqual(c.surfaceRaised); // kanban-board-card
        expect(kanbanBoard.cardEdge).assertEqual(c.outlineStrong); // kanban-board-card-edge
        expect(kanbanBoard.cardTitle).assertEqual(c.onSurface); // kanban-board-card-title
        expect(kanbanBoard.cardMeta).assertEqual(c.onSurfaceMuted); // kanban-board-card-meta
        expect(kanbanBoard.liftedEdge).assertEqual(c.accent); // kanban-board-lifted-edge
        expect(kanbanBoard.dropEdge).assertEqual(c.accent); // kanban-board-drop-edge
        expect(kanbanBoard.dropNote).assertEqual(c.onSurfaceMuted); // kanban-board-drop-note
        expect(kanbanBoard.newColor).assertEqual(c.accent); // kanban-board-new
        expect(kanbanBoard.dot).assertEqual(c.outlineStrong); // kanban-board-dot
        expect(kanbanBoard.dotOn).assertEqual(c.accent); // kanban-board-dot-on
        expect(kanbanBoard.disabled).assertEqual(c.onSurfaceDisabled); // kanban-board-disabled
        expect(kanbanBoard.focus).assertEqual(c.focusRing); // kanban-board-focus
        const linkSuggestions = InkLinkSuggestionsLook.of(c);
        expect(linkSuggestions.panel).assertEqual(c.surfaceRaised); // link-suggestions-panel
        expect(linkSuggestions.edge).assertEqual(c.outline); // link-suggestions-edge
        expect(linkSuggestions.icon).assertEqual(c.onSurfaceMuted); // link-suggestions-icon
        expect(linkSuggestions.nameColor).assertEqual(c.onSurface); // link-suggestions-name
        expect(linkSuggestions.match).assertEqual(c.accent); // link-suggestions-match
        expect(linkSuggestions.folder).assertEqual(c.onSurfaceMuted); // link-suggestions-folder
        expect(linkSuggestions.hover).assertEqual(c.surfaceSunken); // link-suggestions-hover
        expect(linkSuggestions.readyFill).assertEqual(c.accentContainer); // link-suggestions-ready-fill
        expect(linkSuggestions.readyEdge).assertEqual(c.accent); // link-suggestions-ready-edge
        expect(linkSuggestions.readyText).assertEqual(c.onAccentContainer); // link-suggestions-ready-text
        expect(linkSuggestions.create).assertEqual(c.accent); // link-suggestions-create
        expect(linkSuggestions.section).assertEqual(c.onSurfaceMuted); // link-suggestions-section
        expect(linkSuggestions.field).assertEqual(c.surfaceSunken); // link-suggestions-field
        expect(linkSuggestions.fieldEdge).assertEqual(c.outlineStrong); // link-suggestions-field-edge
        expect(linkSuggestions.fieldText).assertEqual(c.onSurface); // link-suggestions-field-text
        expect(linkSuggestions.placeholder).assertEqual(c.onSurfaceMuted); // link-suggestions-placeholder
        expect(linkSuggestions.disabled).assertEqual(c.onSurfaceDisabled); // link-suggestions-disabled
        expect(linkSuggestions.focus).assertEqual(c.focusRing); // link-suggestions-focus
        const localGraph = InkLocalGraphLook.of(c);
        expect(localGraph.current).assertEqual(c.accent); // local-graph-current
        expect(localGraph.currentLabel).assertEqual(c.onSurface); // local-graph-current-label
        expect(localGraph.node).assertEqual(c.surfaceRaised); // local-graph-node
        expect(localGraph.nodeEdge).assertEqual(c.outlineStrong); // local-graph-node-edge
        expect(localGraph.line).assertEqual(c.outlineStrong); // local-graph-line
        expect(localGraph.label).assertEqual(c.onSurfaceMuted); // local-graph-label
        expect(localGraph.hover).assertEqual(c.surfaceSunken); // local-graph-hover
        expect(localGraph.ring).assertEqual(c.accent); // local-graph-ring
        expect(localGraph.card).assertEqual(c.surfaceRaised); // local-graph-card
        expect(localGraph.cardEdge).assertEqual(c.outline); // local-graph-card-edge
        expect(localGraph.cardTitle).assertEqual(c.onSurface); // local-graph-card-title
        expect(localGraph.cardMeta).assertEqual(c.onSurfaceMuted); // local-graph-card-meta
        expect(localGraph.open).assertEqual(c.accent); // local-graph-open
        expect(localGraph.openLabel).assertEqual(c.onAccent); // local-graph-open-label
        expect(localGraph.legend).assertEqual(c.onSurfaceMuted); // local-graph-legend
        expect(localGraph.legendMark).assertEqual(c.outlineStrong); // local-graph-legend-mark
        expect(localGraph.depthEdge).assertEqual(c.accent); // local-graph-depth-edge
        expect(localGraph.depth).assertEqual(c.onSurface); // local-graph-depth
        expect(localGraph.icon).assertEqual(c.onSurface); // local-graph-icon
        expect(localGraph.disabled).assertEqual(c.onSurfaceDisabled); // local-graph-disabled
        expect(localGraph.disabledFill).assertEqual(c.surfaceSunken); // local-graph-disabled-fill
        expect(localGraph.focus).assertEqual(c.focusRing); // local-graph-focus
        const lookUpCard = InkLookUpCardLook.of(c);
        expect(lookUpCard.card).assertEqual(c.surfaceRaised); // look-up-card-card
        expect(lookUpCard.edge).assertEqual(c.outline); // look-up-card-edge
        expect(lookUpCard.word).assertEqual(c.onSurface); // look-up-card-word
        expect(lookUpCard.meta).assertEqual(c.onSurfaceMuted); // look-up-card-meta
        expect(lookUpCard.text).assertEqual(c.onSurface); // look-up-card-text
        expect(lookUpCard.action).assertEqual(c.onSurface); // look-up-card-action
        expect(lookUpCard.actionEdge).assertEqual(c.outlineStrong); // look-up-card-action-edge
        expect(lookUpCard.link).assertEqual(c.accent); // look-up-card-link
        expect(lookUpCard.highlight).assertEqual(c.surfaceSunken); // look-up-card-highlight
        expect(lookUpCard.disabled).assertEqual(c.onSurfaceDisabled); // look-up-card-disabled
        expect(lookUpCard.focus).assertEqual(c.focusRing); // look-up-card-focus
        const noteInfo = InkNoteInfoLook.of(c);
        expect(noteInfo.key).assertEqual(c.onSurfaceMuted); // note-info-key
        expect(noteInfo.keyIcon).assertEqual(c.onSurfaceMuted); // note-info-key-icon
        expect(noteInfo.value).assertEqual(c.onSurface); // note-info-value
        expect(noteInfo.tagEdge).assertEqual(c.outlineStrong); // note-info-tag-edge
        expect(noteInfo.box).assertEqual(c.outlineStrong); // note-info-box
        expect(noteInfo.boxOn).assertEqual(c.accent); // note-info-box-on
        expect(noteInfo.check).assertEqual(c.onAccent); // note-info-check
        expect(noteInfo.link).assertEqual(c.accent); // note-info-link
        expect(noteInfo.divider).assertEqual(c.outline); // note-info-divider
        expect(noteInfo.action).assertEqual(c.accent); // note-info-action
        expect(noteInfo.detail).assertEqual(c.onSurfaceMuted); // note-info-detail
        expect(noteInfo.hover).assertEqual(c.surfaceSunken); // note-info-hover
        expect(noteInfo.field).assertEqual(c.surfaceSunken); // note-info-field
        expect(noteInfo.fieldEdge).assertEqual(c.outlineStrong); // note-info-field-edge
        expect(noteInfo.placeholder).assertEqual(c.onSurfaceMuted); // note-info-placeholder
        expect(noteInfo.typeCheck).assertEqual(c.accent); // note-info-type-check
        expect(noteInfo.disabled).assertEqual(c.onSurfaceDisabled); // note-info-disabled
        expect(noteInfo.focus).assertEqual(c.focusRing); // note-info-focus
        const pdfFormField = InkPdfFormFieldLook.of(c);
        expect(pdfFormField.edge).assertEqual(c.lasso); // pdf-form-field-edge
        expect(pdfFormField.mark).assertEqual(c.lasso); // pdf-form-field-mark
        expect(pdfFormField.caret).assertEqual(c.lasso); // pdf-form-field-caret
        expect(pdfFormField.focus).assertEqual(c.lasso); // pdf-form-field-focus
        expect(pdfFormField.disabled).assertEqual(c.lasso); // pdf-form-field-disabled
        const pdfSelectionMenu = InkPdfSelectionMenuLook.of(c);
        expect(pdfSelectionMenu.bar).assertEqual(c.surfaceRaised); // pdf-selection-menu-bar
        expect(pdfSelectionMenu.edge).assertEqual(c.outlineStrong); // pdf-selection-menu-edge
        expect(pdfSelectionMenu.colorEdge).assertEqual(c.outlineStrong); // pdf-selection-menu-color-edge
        expect(pdfSelectionMenu.label).assertEqual(c.onSurface); // pdf-selection-menu-label
        expect(pdfSelectionMenu.divider).assertEqual(c.outline); // pdf-selection-menu-divider
        expect(pdfSelectionMenu.highlight).assertEqual(c.surfaceSunken); // pdf-selection-menu-highlight
        expect(pdfSelectionMenu.open).assertEqual(c.accentContainer); // pdf-selection-menu-open
        expect(pdfSelectionMenu.openEdge).assertEqual(c.accent); // pdf-selection-menu-open-edge
        expect(pdfSelectionMenu.openLabel).assertEqual(c.onAccentContainer); // pdf-selection-menu-open-label
        expect(pdfSelectionMenu.disabled).assertEqual(c.onSurfaceDisabled); // pdf-selection-menu-disabled
        expect(pdfSelectionMenu.focus).assertEqual(c.focusRing); // pdf-selection-menu-focus
        const presenterBar = InkPresenterBarLook.of(c);
        expect(presenterBar.bar).assertEqual(c.surfaceRaised); // presenter-bar-bar
        expect(presenterBar.edge).assertEqual(c.outlineStrong); // presenter-bar-edge
        expect(presenterBar.icon).assertEqual(c.onSurface); // presenter-bar-icon
        expect(presenterBar.end).assertEqual(c.accent); // presenter-bar-end
        expect(presenterBar.number).assertEqual(c.onSurfaceMuted); // presenter-bar-number
        expect(presenterBar.tool).assertEqual(c.accentContainer); // presenter-bar-tool
        expect(presenterBar.toolEdge).assertEqual(c.accent); // presenter-bar-tool-edge
        expect(presenterBar.toolIcon).assertEqual(c.onAccentContainer); // presenter-bar-tool-icon
        expect(presenterBar.highlight).assertEqual(c.surfaceSunken); // presenter-bar-highlight
        expect(presenterBar.handle).assertEqual(c.outlineStrong); // presenter-bar-handle
        expect(presenterBar.time).assertEqual(c.onSurface); // presenter-bar-time
        expect(presenterBar.clock).assertEqual(c.onSurfaceMuted); // presenter-bar-clock
        expect(presenterBar.disabled).assertEqual(c.onSurfaceDisabled); // presenter-bar-disabled
        expect(presenterBar.focus).assertEqual(c.focusRing); // presenter-bar-focus
        const tableView = InkTableViewLook.of(c);
        expect(tableView.container).assertEqual(c.surfaceRaised); // table-view-container
        expect(tableView.edge).assertEqual(c.outline); // table-view-edge
        expect(tableView.title).assertEqual(c.onSurface); // table-view-title
        expect(tableView.action).assertEqual(c.accent); // table-view-action
        expect(tableView.filterFill).assertEqual(c.accentContainer); // table-view-filter-fill
        expect(tableView.filterEdge).assertEqual(c.accent); // table-view-filter-edge
        expect(tableView.filterLabel).assertEqual(c.onAccentContainer); // table-view-filter-label
        expect(tableView.header).assertEqual(c.onSurfaceMuted); // table-view-header
        expect(tableView.headerSorted).assertEqual(c.onSurface); // table-view-header-sorted
        expect(tableView.headerLine).assertEqual(c.outlineStrong); // table-view-header-line
        expect(tableView.cell).assertEqual(c.onSurface); // table-view-cell
        expect(tableView.meta).assertEqual(c.onSurfaceMuted); // table-view-meta
        expect(tableView.divider).assertEqual(c.outline); // table-view-divider
        expect(tableView.hover).assertEqual(c.surfaceSunken); // table-view-hover
        expect(tableView.selectedFill).assertEqual(c.accentContainer); // table-view-selected-fill
        expect(tableView.selectedEdge).assertEqual(c.accent); // table-view-selected-edge
        expect(tableView.selectedText).assertEqual(c.onAccentContainer); // table-view-selected-text
        expect(tableView.progress).assertEqual(c.accent); // table-view-progress
        expect(tableView.track).assertEqual(c.surfaceSunken); // table-view-track
        expect(tableView.cardEdge).assertEqual(c.outlineStrong); // table-view-card-edge
        expect(tableView.disabled).assertEqual(c.onSurfaceDisabled); // table-view-disabled
        expect(tableView.focus).assertEqual(c.focusRing); // table-view-focus
      });
    });
    it('linkSuggestionsBoldTheTypedLetters', 0, () => {
      const m: InkMatch = InkMatch.of('Pendulum', 'DUL');
      expect(m.before).assertEqual('Pen');
      expect(m.match).assertEqual('dul');
      expect(m.after).assertEqual('um');
      expect(InkMatch.of('Pendulum', 'xyz').before).assertEqual('Pendulum');
      expect(InkMatch.of('Pendulum', '').match).assertEqual('');
    });

    it('calloutsTakeTheirTypesColors', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const blocks = InkEditorBlocksLook.of(c);
        expect(InkCalloutLook.of(blocks, InkCalloutKind.WARNING).fill).assertEqual(blocks.warningFill);
        expect(InkCalloutLook.of(blocks, InkCalloutKind.DANGER).icon).assertEqual(blocks.dangerIcon);
        expect(InkCalloutLook.of(blocks, InkCalloutKind.TIP).fill).assertEqual(blocks.tipFill);
        expect(InkCalloutLook.of(blocks, InkCalloutKind.NOTE).text).assertEqual(blocks.calloutText);
      });
    });

    it('group7LooksFollowTheirElementPages', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const flashcard = InkFlashcardLook.of(c);
        expect(flashcard.face).assertEqual(c.pageTinted); // flashcard-face
        expect(flashcard.edge).assertEqual(c.outline); // flashcard-edge
        expect(flashcard.label).assertEqual(c.onSurfaceMuted); // flashcard-label
        expect(flashcard.text).assertEqual(c.onSurface); // flashcard-text
        expect(flashcard.ink).assertEqual(c.inkDisplayCap); // flashcard-ink
        expect(flashcard.rule).assertEqual(c.templateLineTinted); // flashcard-rule
        expect(flashcard.gapEdge).assertEqual(c.outlineStrong); // flashcard-gap-edge
        expect(flashcard.gapFill).assertEqual(c.warningContainer); // flashcard-gap-fill
        expect(flashcard.gapText).assertEqual(c.onSurface); // flashcard-gap-text
        expect(flashcard.segment).assertEqual(c.outline); // flashcard-segment
        expect(flashcard.segmentDone).assertEqual(c.accent); // flashcard-segment-done
        expect(flashcard.count).assertEqual(c.onSurfaceMuted); // flashcard-count
        expect(flashcard.field).assertEqual(c.surfaceRaised); // flashcard-field
        expect(flashcard.fieldEdge).assertEqual(c.outlineStrong); // flashcard-field-edge
        expect(flashcard.fieldLabel).assertEqual(c.onSurface); // flashcard-field-label
        expect(flashcard.placeholder).assertEqual(c.onSurfaceMuted); // flashcard-placeholder
        expect(flashcard.side).assertEqual(c.onSurfaceMuted); // flashcard-side
        expect(flashcard.addFill).assertEqual(c.accent); // flashcard-add-fill
        expect(flashcard.addLabel).assertEqual(c.onAccent); // flashcard-add-label
        expect(flashcard.disabledFill).assertEqual(c.surfaceSunken); // flashcard-disabled-fill
        expect(flashcard.disabledLabel).assertEqual(c.onSurfaceDisabled); // flashcard-disabled-label
        expect(flashcard.typeFill).assertEqual(c.surfaceRaised); // flashcard-type-fill
        expect(flashcard.typeEdge).assertEqual(c.outlineStrong); // flashcard-type-edge
        expect(flashcard.typeTitle).assertEqual(c.onSurface); // flashcard-type-title
        expect(flashcard.typeLine).assertEqual(c.onSurfaceMuted); // flashcard-type-line
        expect(flashcard.typeChosenFill).assertEqual(c.accentContainer); // flashcard-type-chosen-fill
        expect(flashcard.typeChosenEdge).assertEqual(c.accent); // flashcard-type-chosen-edge
        expect(flashcard.typeChosenText).assertEqual(c.onAccentContainer); // flashcard-type-chosen-text
        expect(flashcard.checkFill).assertEqual(c.accent); // flashcard-check-fill
        expect(flashcard.check).assertEqual(c.onAccent); // flashcard-check
        expect(flashcard.tickEdge).assertEqual(c.outlineStrong); // flashcard-tick-edge
        expect(flashcard.edit).assertEqual(c.accent); // flashcard-edit
        expect(flashcard.focus).assertEqual(c.focusRing); // flashcard-focus
        const reviewButtons = InkReviewButtonsLook.of(c);
        expect(reviewButtons.fill).assertEqual(c.surfaceRaised); // review-buttons-fill
        expect(reviewButtons.edge).assertEqual(c.outlineStrong); // review-buttons-edge
        expect(reviewButtons.label).assertEqual(c.onSurface); // review-buttons-label
        expect(reviewButtons.interval).assertEqual(c.onSurfaceMuted); // review-buttons-interval
        expect(reviewButtons.mainFill).assertEqual(c.accent); // review-buttons-main-fill
        expect(reviewButtons.mainLabel).assertEqual(c.onAccent); // review-buttons-main-label
        expect(reviewButtons.disabledFill).assertEqual(c.surfaceSunken); // review-buttons-disabled-fill
        expect(reviewButtons.disabledEdge).assertEqual(c.onSurfaceDisabled); // review-buttons-disabled-edge
        expect(reviewButtons.disabledLabel).assertEqual(c.onSurfaceDisabled); // review-buttons-disabled-label
        expect(reviewButtons.focus).assertEqual(c.focusRing); // review-buttons-focus
        const studyStatistics = InkStudyStatisticsLook.of(c);
        expect(studyStatistics.card).assertEqual(c.surfaceRaised); // study-statistics-card
        expect(studyStatistics.cardEdge).assertEqual(c.outline); // study-statistics-card-edge
        expect(studyStatistics.title).assertEqual(c.onSurface); // study-statistics-title
        expect(studyStatistics.summary).assertEqual(c.onSurfaceMuted); // study-statistics-summary
        expect(studyStatistics.legend).assertEqual(c.onSurface); // study-statistics-legend
        expect(studyStatistics.grid).assertEqual(c.outline); // study-statistics-grid
        expect(studyStatistics.axisLabel).assertEqual(c.onSurfaceMuted); // study-statistics-axis-label
        expect(studyStatistics.right).assertEqual(c.accent); // study-statistics-right
        expect(studyStatistics.again).assertEqual(c.danger); // study-statistics-again
        expect(studyStatistics.hard).assertEqual(c.warning); // study-statistics-hard
        expect(studyStatistics.good).assertEqual(c.accent); // study-statistics-good
        expect(studyStatistics.easy).assertEqual(c.success); // study-statistics-easy
        expect(studyStatistics.todayBand).assertEqual(c.warningContainer); // study-statistics-today-band
        expect(studyStatistics.todayMark).assertEqual(c.onSurface); // study-statistics-today-mark
        expect(studyStatistics.target).assertEqual(c.onSurfaceMuted); // study-statistics-target
        expect(studyStatistics.dayNone).assertEqual(c.surfaceSunken); // study-statistics-day-none
        expect(studyStatistics.dayStudied).assertEqual(c.accent); // study-statistics-day-studied
        expect(studyStatistics.empty).assertEqual(c.surfaceSunken); // study-statistics-empty
        const streak = InkStreakLook.of(c);
        expect(streak.count).assertEqual(c.onSurface); // streak-count
        expect(streak.note).assertEqual(c.onSurfaceMuted); // streak-note
        expect(streak.dayEdge).assertEqual(c.outlineStrong); // streak-day-edge
        expect(streak.dayFill).assertEqual(c.accent); // streak-day-fill
        expect(streak.check).assertEqual(c.onAccent); // streak-check
        expect(streak.todayRing).assertEqual(c.accent); // streak-today-ring
        expect(streak.dayLetter).assertEqual(c.onSurfaceMuted); // streak-day-letter
        expect(streak.todayLetter).assertEqual(c.onSurface); // streak-today-letter
        expect(streak.pillFill).assertEqual(c.surfaceSunken); // streak-pill-fill
        expect(streak.pillText).assertEqual(c.onSurface); // streak-pill-text
        const studyTimer = InkStudyTimerLook.of(c);
        expect(studyTimer.track).assertEqual(c.surfaceSunken); // study-timer-track
        expect(studyTimer.progress).assertEqual(c.accent); // study-timer-progress
        expect(studyTimer.breakColor).assertEqual(c.success); // study-timer-break
        expect(studyTimer.time).assertEqual(c.onSurface); // study-timer-time
        expect(studyTimer.label).assertEqual(c.onSurfaceMuted); // study-timer-label
        expect(studyTimer.chipEdge).assertEqual(c.outlineStrong); // study-timer-chip-edge
        expect(studyTimer.chipText).assertEqual(c.onSurface); // study-timer-chip-text
        expect(studyTimer.chosenFill).assertEqual(c.accentContainer); // study-timer-chosen-fill
        expect(studyTimer.chosenEdge).assertEqual(c.accent); // study-timer-chosen-edge
        expect(studyTimer.chosenText).assertEqual(c.onAccentContainer); // study-timer-chosen-text
        expect(studyTimer.action).assertEqual(c.accent); // study-timer-action
        expect(studyTimer.stop).assertEqual(c.danger); // study-timer-stop
        expect(studyTimer.disabled).assertEqual(c.onSurfaceDisabled); // study-timer-disabled
        expect(studyTimer.pillFill).assertEqual(c.surfaceSunken); // study-timer-pill-fill
        expect(studyTimer.pillEdge).assertEqual(c.outlineStrong); // study-timer-pill-edge
        expect(studyTimer.focus).assertEqual(c.focusRing); // study-timer-focus
        const deckTile = InkDeckTileLook.of(c);
        expect(deckTile.card).assertEqual(c.surfaceRaised); // deck-tile-card
        expect(deckTile.cardBack).assertEqual(c.surfaceSunken); // deck-tile-card-back
        expect(deckTile.edge).assertEqual(c.outline); // deck-tile-edge
        expect(deckTile.nameColor).assertEqual(c.onSurface); // deck-tile-name
        expect(deckTile.meta).assertEqual(c.onSurfaceMuted); // deck-tile-meta
        expect(deckTile.newColor).assertEqual(c.accent); // deck-tile-new
        expect(deckTile.learning).assertEqual(c.warning); // deck-tile-learning
        expect(deckTile.due).assertEqual(c.success); // deck-tile-due
        expect(deckTile.addEdge).assertEqual(c.outlineStrong); // deck-tile-add-edge
        expect(deckTile.add).assertEqual(c.accent); // deck-tile-add
        expect(deckTile.disabled).assertEqual(c.onSurfaceDisabled); // deck-tile-disabled
        expect(deckTile.focus).assertEqual(c.focusRing); // deck-tile-focus
        const quiz = InkQuizLook.of(c);
        expect(quiz.segment).assertEqual(c.outline); // quiz-segment
        expect(quiz.segmentDone).assertEqual(c.accent); // quiz-segment-done
        expect(quiz.count).assertEqual(c.onSurfaceMuted); // quiz-count
        expect(quiz.question).assertEqual(c.onSurface); // quiz-question
        expect(quiz.optionFill).assertEqual(c.surfaceRaised); // quiz-option-fill
        expect(quiz.optionEdge).assertEqual(c.outlineStrong); // quiz-option-edge
        expect(quiz.optionText).assertEqual(c.onSurface); // quiz-option-text
        expect(quiz.optionKey).assertEqual(c.onSurfaceMuted); // quiz-option-key
        expect(quiz.rightFill).assertEqual(c.successContainer); // quiz-right-fill
        expect(quiz.rightEdge).assertEqual(c.success); // quiz-right-edge
        expect(quiz.rightMark).assertEqual(c.success); // quiz-right-mark
        expect(quiz.wrongFill).assertEqual(c.dangerContainer); // quiz-wrong-fill
        expect(quiz.wrongEdge).assertEqual(c.danger); // quiz-wrong-edge
        expect(quiz.wrongMark).assertEqual(c.danger); // quiz-wrong-mark
        expect(quiz.reason).assertEqual(c.onSurfaceMuted); // quiz-reason
        expect(quiz.nextFill).assertEqual(c.accent); // quiz-next-fill
        expect(quiz.nextLabel).assertEqual(c.onAccent); // quiz-next-label
        expect(quiz.almostFill).assertEqual(c.warningContainer); // quiz-almost-fill
        expect(quiz.almostText).assertEqual(c.onSurface); // quiz-almost-text
        expect(quiz.almostMark).assertEqual(c.warning); // quiz-almost-mark
        expect(quiz.action).assertEqual(c.accent); // quiz-action
        expect(quiz.scoreTrack).assertEqual(c.surfaceSunken); // quiz-score-track
        expect(quiz.scoreRing).assertEqual(c.accent); // quiz-score-ring
        expect(quiz.scoreText).assertEqual(c.onSurface); // quiz-score-text
        expect(quiz.disabled).assertEqual(c.onSurfaceDisabled); // quiz-disabled
        expect(quiz.focus).assertEqual(c.focusRing); // quiz-focus
        const cardMark = InkCardMarkLook.of(c);
        expect(cardMark.fill).assertEqual(c.accent); // card-mark-fill
        expect(cardMark.icon).assertEqual(c.onAccent); // card-mark-icon
        expect(cardMark.fillUntinted).assertEqual(c.lasso); // card-mark-fill-untinted
        expect(cardMark.iconUntinted).assertEqual(c.page); // card-mark-icon-untinted
        expect(cardMark.ring).assertEqual(c.accent); // card-mark-ring
        expect(cardMark.ringUntinted).assertEqual(c.lasso); // card-mark-ring-untinted
        expect(cardMark.focus).assertEqual(c.focusRing); // card-mark-focus
        expect(cardMark.focusUntinted).assertEqual(c.lasso); // card-mark-focus-untinted
        expect(cardMark.panel).assertEqual(c.surfaceRaised); // card-mark-panel
        expect(cardMark.panelEdge).assertEqual(c.outline); // card-mark-panel-edge
        expect(cardMark.title).assertEqual(c.onSurface); // card-mark-title
        expect(cardMark.text).assertEqual(c.onSurfaceMuted); // card-mark-text
        expect(cardMark.action).assertEqual(c.accent); // card-mark-action
        expect(cardMark.actionDisabled).assertEqual(c.onSurfaceDisabled); // card-mark-action-disabled
        const writingPad = InkWritingPadLook.of(c);
        expect(writingPad.paper).assertEqual(c.pageTinted); // writing-pad-paper
        expect(writingPad.edge).assertEqual(c.outlineStrong); // writing-pad-edge
        expect(writingPad.line).assertEqual(c.templateLineTinted); // writing-pad-line
        expect(writingPad.ink).assertEqual(c.inkDisplayCap); // writing-pad-ink
        expect(writingPad.placeholder).assertEqual(c.onSurfaceMuted); // writing-pad-placeholder
        expect(writingPad.title).assertEqual(c.onSurface); // writing-pad-title
        expect(writingPad.note).assertEqual(c.onSurfaceMuted); // writing-pad-note
        expect(writingPad.clear).assertEqual(c.accent); // writing-pad-clear
        expect(writingPad.disabled).assertEqual(c.onSurfaceDisabled); // writing-pad-disabled
        expect(writingPad.focus).assertEqual(c.focusRing); // writing-pad-focus
        expect(writingPad.meter).assertEqual(c.accent); // writing-pad-meter
        expect(writingPad.meterTrack).assertEqual(c.surfaceSunken); // writing-pad-meter-track
        const taskRow = InkTaskRowLook.of(c);
        expect(taskRow.boxEdge).assertEqual(c.outlineStrong); // task-row-box-edge
        expect(taskRow.boxOn).assertEqual(c.accent); // task-row-box-on
        expect(taskRow.check).assertEqual(c.onAccent); // task-row-check
        expect(taskRow.title).assertEqual(c.onSurface); // task-row-title
        expect(taskRow.titleDone).assertEqual(c.onSurfaceMuted); // task-row-title-done
        expect(taskRow.meta).assertEqual(c.onSurfaceMuted); // task-row-meta
        expect(taskRow.overdue).assertEqual(c.danger); // task-row-overdue
        expect(taskRow.priority).assertEqual(c.warning); // task-row-priority
        expect(taskRow.tag).assertEqual(c.accent); // task-row-tag
        expect(taskRow.inkPaper).assertEqual(c.pageTinted); // task-row-ink-paper
        expect(taskRow.ink).assertEqual(c.inkDisplayCap); // task-row-ink
        expect(taskRow.lineFill).assertEqual(c.surfaceSunken); // task-row-line-fill
        expect(taskRow.handle).assertEqual(c.onSurfaceMuted); // task-row-handle
        expect(taskRow.divider).assertEqual(c.outline); // task-row-divider
        expect(taskRow.disabled).assertEqual(c.onSurfaceDisabled); // task-row-disabled
        expect(taskRow.focus).assertEqual(c.focusRing); // task-row-focus
      });
    });
    it('quizOptionsShowRightAndWrong', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const quiz = InkQuizLook.of(c);
        const right = InkQuizOptionLook.of(quiz, InkQuizState.RIGHT);
        expect(right.edge).assertEqual(c.success);       // quiz-right-edge
        expect(right.edgeWidth).assertEqual(2);
        const wrong = InkQuizOptionLook.of(quiz, InkQuizState.WRONG);
        expect(wrong.edge).assertEqual(c.danger);        // quiz-wrong-edge
        expect(InkQuizOptionLook.of(quiz, InkQuizState.DIMMED).text).assertEqual(c.onSurfaceDisabled);
        expect(InkQuizOptionLook.of(quiz, InkQuizState.OPEN).edge).assertEqual(quiz.optionEdge);
      });
    });

    it('studyTimerAndSegmentsCount', 0, () => {
      expect(InkTimerText.of(1084)).assertEqual('18:04');
      expect(InkTimerText.of(5)).assertEqual('00:05');
      expect(InkTimerText.of(3725)).assertEqual('01:02:05');
      expect(InkTimerText.of(-3)).assertEqual('00:00');
      // Numbers stay readable when Intl rejects the app's language (as in these tests).
      expect(InkWidthScale.number(0.7).length > 0).assertTrue();
      expect(InkWidthScale.shown(12).indexOf('mm') > 0).assertTrue();
      expect(InkSessionSegments.range(7).length).assertEqual(7);
      expect(InkSessionSegments.range(-1).length).assertEqual(0);
    });

    it('group8LooksFollowTheirElementPages', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const recordingBar = InkRecordingBarLook.of(c);
        expect(recordingBar.capsule).assertEqual(c.dangerContainer); // recording-bar-capsule
        expect(recordingBar.capsuleEdge).assertEqual(c.danger); // recording-bar-capsule-edge
        expect(recordingBar.dot).assertEqual(c.danger); // recording-bar-dot
        expect(recordingBar.time).assertEqual(c.onSurface); // recording-bar-time
        expect(recordingBar.paused).assertEqual(c.warningContainer); // recording-bar-paused
        expect(recordingBar.pausedEdge).assertEqual(c.warning); // recording-bar-paused-edge
        expect(recordingBar.pausedIcon).assertEqual(c.warning); // recording-bar-paused-icon
        expect(recordingBar.card).assertEqual(c.surfaceRaised); // recording-bar-card
        expect(recordingBar.cardEdge).assertEqual(c.outlineStrong); // recording-bar-card-edge
        expect(recordingBar.title).assertEqual(c.onSurface); // recording-bar-title
        expect(recordingBar.label).assertEqual(c.onSurfaceMuted); // recording-bar-label
        expect(recordingBar.track).assertEqual(c.outlineStrong); // recording-bar-track
        expect(recordingBar.recorded).assertEqual(c.accent); // recording-bar-recorded
        expect(recordingBar.mark).assertEqual(c.accent); // recording-bar-mark
        expect(recordingBar.markNumber).assertEqual(c.onAccent); // recording-bar-mark-number
        expect(recordingBar.button).assertEqual(c.surfaceSunken); // recording-bar-button
        expect(recordingBar.buttonLabel).assertEqual(c.onSurface); // recording-bar-button-label
        expect(recordingBar.stop).assertEqual(c.danger); // recording-bar-stop
        expect(recordingBar.stopIcon).assertEqual(c.onDanger); // recording-bar-stop-icon
        expect(recordingBar.live).assertEqual(c.onSurface); // recording-bar-live
        expect(recordingBar.tentative).assertEqual(c.onSurfaceMuted); // recording-bar-tentative
        expect(recordingBar.disabled).assertEqual(c.onSurfaceDisabled); // recording-bar-disabled
        expect(recordingBar.focus).assertEqual(c.focusRing); // recording-bar-focus
        const audioPlayer = InkAudioPlayerLook.of(c);
        expect(audioPlayer.bar).assertEqual(c.surfaceRaised); // audio-player-bar
        expect(audioPlayer.edge).assertEqual(c.outlineStrong); // audio-player-edge
        expect(audioPlayer.title).assertEqual(c.onSurface); // audio-player-title
        expect(audioPlayer.icon).assertEqual(c.onSurface); // audio-player-icon
        expect(audioPlayer.play).assertEqual(c.accent); // audio-player-play
        expect(audioPlayer.playIcon).assertEqual(c.onAccent); // audio-player-play-icon
        expect(audioPlayer.played).assertEqual(c.accent); // audio-player-played
        expect(audioPlayer.wave).assertEqual(c.outlineStrong); // audio-player-wave
        expect(audioPlayer.head).assertEqual(c.onSurface); // audio-player-head
        expect(audioPlayer.mark).assertEqual(c.accent); // audio-player-mark
        expect(audioPlayer.markNumber).assertEqual(c.onAccent); // audio-player-mark-number
        expect(audioPlayer.time).assertEqual(c.onSurfaceMuted); // audio-player-time
        expect(audioPlayer.speedEdge).assertEqual(c.outlineStrong); // audio-player-speed-edge
        expect(audioPlayer.progress).assertEqual(c.accent); // audio-player-progress
        expect(audioPlayer.progressTrack).assertEqual(c.surfaceSunken); // audio-player-progress-track
        expect(audioPlayer.line).assertEqual(c.accentContainer); // audio-player-line
        expect(audioPlayer.lineMark).assertEqual(c.accent); // audio-player-line-mark
        expect(audioPlayer.lineText).assertEqual(c.onAccentContainer); // audio-player-line-text
        expect(audioPlayer.otherLine).assertEqual(c.onSurfaceMuted); // audio-player-other-line
        expect(audioPlayer.highlight).assertEqual(c.surfaceSunken); // audio-player-highlight
        expect(audioPlayer.disabled).assertEqual(c.onSurfaceDisabled); // audio-player-disabled
        expect(audioPlayer.focus).assertEqual(c.focusRing); // audio-player-focus
        const transcript = InkTranscriptLook.of(c);
        expect(transcript.speaker).assertEqual(c.onSurface); // transcript-speaker
        expect(transcript.time).assertEqual(c.onSurfaceMuted); // transcript-time
        expect(transcript.text).assertEqual(c.onSurface); // transcript-text
        expect(transcript.mark).assertEqual(c.accent); // transcript-mark
        expect(transcript.markNumber).assertEqual(c.onAccent); // transcript-mark-number
        expect(transcript.current).assertEqual(c.accentContainer); // transcript-current
        expect(transcript.currentEdge).assertEqual(c.accent); // transcript-current-edge
        expect(transcript.currentText).assertEqual(c.onAccentContainer); // transcript-current-text
        expect(transcript.word).assertEqual(c.accent); // transcript-word
        expect(transcript.wordText).assertEqual(c.onAccent); // transcript-word-text
        expect(transcript.match).assertEqual(c.warningContainer); // transcript-match
        expect(transcript.matchLine).assertEqual(c.warning); // transcript-match-line
        expect(transcript.matchRing).assertEqual(c.onSurface); // transcript-match-ring
        expect(transcript.card).assertEqual(c.surfaceSunken); // transcript-card
        expect(transcript.cardText).assertEqual(c.onSurface); // transcript-card-text
        expect(transcript.cardDetail).assertEqual(c.onSurfaceMuted); // transcript-card-detail
        expect(transcript.progress).assertEqual(c.accent); // transcript-progress
        expect(transcript.cardAction).assertEqual(c.accent); // transcript-card-action
        expect(transcript.field).assertEqual(c.surfaceRaised); // transcript-field
        expect(transcript.fieldEdge).assertEqual(c.accent); // transcript-field-edge
        expect(transcript.save).assertEqual(c.accent); // transcript-save
        expect(transcript.saveLabel).assertEqual(c.onAccent); // transcript-save-label
        expect(transcript.cancel).assertEqual(c.accent); // transcript-cancel
        expect(transcript.highlight).assertEqual(c.surfaceSunken); // transcript-highlight
        expect(transcript.disabledFill).assertEqual(c.surfaceSunken); // transcript-disabled-fill
        expect(transcript.disabled).assertEqual(c.onSurfaceDisabled); // transcript-disabled
        expect(transcript.focus).assertEqual(c.focusRing); // transcript-focus
        const assistantMessages = InkAssistantMessagesLook.of(c);
        expect(assistantMessages.mine).assertEqual(c.accentContainer); // assistant-messages-mine
        expect(assistantMessages.mineText).assertEqual(c.onAccentContainer); // assistant-messages-mine-text
        expect(assistantMessages.answer).assertEqual(c.surfaceRaised); // assistant-messages-answer
        expect(assistantMessages.answerEdge).assertEqual(c.outlineStrong); // assistant-messages-answer-edge
        expect(assistantMessages.text).assertEqual(c.onSurface); // assistant-messages-text
        expect(assistantMessages.meta).assertEqual(c.onSurfaceMuted); // assistant-messages-meta
        expect(assistantMessages.source).assertEqual(c.accent); // assistant-messages-source
        expect(assistantMessages.sourceFill).assertEqual(c.accentContainer); // assistant-messages-source-fill
        expect(assistantMessages.play).assertEqual(c.accent); // assistant-messages-play
        expect(assistantMessages.playIcon).assertEqual(c.onAccent); // assistant-messages-play-icon
        expect(assistantMessages.wave).assertEqual(c.outlineStrong); // assistant-messages-wave
        expect(assistantMessages.played).assertEqual(c.accent); // assistant-messages-played
        expect(assistantMessages.photoEdge).assertEqual(c.outline); // assistant-messages-photo-edge
        expect(assistantMessages.badge).assertEqual(c.warning); // assistant-messages-badge
        expect(assistantMessages.badgeFill).assertEqual(c.warningContainer); // assistant-messages-badge-fill
        expect(assistantMessages.action).assertEqual(c.accent); // assistant-messages-action
        expect(assistantMessages.highlight).assertEqual(c.surfaceSunken); // assistant-messages-highlight
        expect(assistantMessages.disabled).assertEqual(c.onSurfaceDisabled); // assistant-messages-disabled
        expect(assistantMessages.focus).assertEqual(c.focusRing); // assistant-messages-focus
        const recognitionResult = InkRecognitionResultLook.of(c);
        expect(recognitionResult.card).assertEqual(c.surfaceRaised); // recognition-result-card
        expect(recognitionResult.edge).assertEqual(c.outlineStrong); // recognition-result-edge
        expect(recognitionResult.title).assertEqual(c.onSurface); // recognition-result-title
        expect(recognitionResult.text).assertEqual(c.onSurface); // recognition-result-text
        expect(recognitionResult.unsure).assertEqual(c.warning); // recognition-result-unsure
        expect(recognitionResult.hint).assertEqual(c.onSurfaceMuted); // recognition-result-hint
        expect(recognitionResult.altEdge).assertEqual(c.outlineStrong); // recognition-result-alt-edge
        expect(recognitionResult.altLabel).assertEqual(c.onSurface); // recognition-result-alt-label
        expect(recognitionResult.picked).assertEqual(c.accentContainer); // recognition-result-picked
        expect(recognitionResult.pickedEdge).assertEqual(c.accent); // recognition-result-picked-edge
        expect(recognitionResult.pickedLabel).assertEqual(c.onAccentContainer); // recognition-result-picked-label
        expect(recognitionResult.insert).assertEqual(c.accent); // recognition-result-insert
        expect(recognitionResult.insertLabel).assertEqual(c.onAccent); // recognition-result-insert-label
        expect(recognitionResult.action).assertEqual(c.accent); // recognition-result-action
        expect(recognitionResult.highlight).assertEqual(c.surfaceSunken); // recognition-result-highlight
        expect(recognitionResult.disabledFill).assertEqual(c.surfaceSunken); // recognition-result-disabled-fill
        expect(recognitionResult.disabled).assertEqual(c.onSurfaceDisabled); // recognition-result-disabled
        expect(recognitionResult.focus).assertEqual(c.focusRing); // recognition-result-focus
        const askCard = InkAskCardLook.of(c);
        expect(askCard.card).assertEqual(c.surfaceRaised); // ask-card-card
        expect(askCard.edge).assertEqual(c.outlineStrong); // ask-card-edge
        expect(askCard.title).assertEqual(c.onSurface); // ask-card-title
        expect(askCard.chipEdge).assertEqual(c.outlineStrong); // ask-card-chip-edge
        expect(askCard.chipLabel).assertEqual(c.onSurface); // ask-card-chip-label
        expect(askCard.field).assertEqual(c.surfaceSunken); // ask-card-field
        expect(askCard.fieldEdge).assertEqual(c.outlineStrong); // ask-card-field-edge
        expect(askCard.placeholder).assertEqual(c.onSurfaceMuted); // ask-card-placeholder
        expect(askCard.value).assertEqual(c.onSurface); // ask-card-value
        expect(askCard.send).assertEqual(c.accent); // ask-card-send
        expect(askCard.sendIcon).assertEqual(c.onAccent); // ask-card-send-icon
        expect(askCard.meta).assertEqual(c.onSurfaceMuted); // ask-card-meta
        expect(askCard.answer).assertEqual(c.onSurface); // ask-card-answer
        expect(askCard.caret).assertEqual(c.accent); // ask-card-caret
        expect(askCard.source).assertEqual(c.accent); // ask-card-source
        expect(askCard.primary).assertEqual(c.accent); // ask-card-primary
        expect(askCard.primaryLabel).assertEqual(c.onAccent); // ask-card-primary-label
        expect(askCard.action).assertEqual(c.accent); // ask-card-action
        expect(askCard.highlight).assertEqual(c.surfaceSunken); // ask-card-highlight
        expect(askCard.sendDisabled).assertEqual(c.onSurfaceDisabled); // ask-card-send-disabled
        expect(askCard.sendDisabledIcon).assertEqual(c.surfaceRaised); // ask-card-send-disabled-icon
        expect(askCard.focus).assertEqual(c.focusRing); // ask-card-focus
        const noteViewsPanel = InkNoteViewsPanelLook.of(c);
        expect(noteViewsPanel.pane).assertEqual(c.surfaceRaised); // note-views-panel-pane
        expect(noteViewsPanel.edge).assertEqual(c.outlineStrong); // note-views-panel-edge
        expect(noteViewsPanel.title).assertEqual(c.onSurface); // note-views-panel-title
        expect(noteViewsPanel.tab).assertEqual(c.onSurfaceMuted); // note-views-panel-tab
        expect(noteViewsPanel.tabSelected).assertEqual(c.accentContainer); // note-views-panel-tab-selected
        expect(noteViewsPanel.tabMark).assertEqual(c.accent); // note-views-panel-tab-mark
        expect(noteViewsPanel.tabSelectedLabel).assertEqual(c.onAccentContainer); // note-views-panel-tab-selected-label
        expect(noteViewsPanel.text).assertEqual(c.onSurface); // note-views-panel-text
        expect(noteViewsPanel.meta).assertEqual(c.onSurfaceMuted); // note-views-panel-meta
        expect(noteViewsPanel.source).assertEqual(c.accent); // note-views-panel-source
        expect(noteViewsPanel.sourceFill).assertEqual(c.accentContainer); // note-views-panel-source-fill
        expect(noteViewsPanel.checkEdge).assertEqual(c.outlineStrong); // note-views-panel-check-edge
        expect(noteViewsPanel.check).assertEqual(c.accent); // note-views-panel-check
        expect(noteViewsPanel.checkIcon).assertEqual(c.onAccent); // note-views-panel-check-icon
        expect(noteViewsPanel.rule).assertEqual(c.outline); // note-views-panel-rule
        expect(noteViewsPanel.node).assertEqual(c.surfaceSunken); // note-views-panel-node
        expect(noteViewsPanel.nodeEdge).assertEqual(c.outlineStrong); // note-views-panel-node-edge
        expect(noteViewsPanel.link).assertEqual(c.outlineStrong); // note-views-panel-link
        expect(noteViewsPanel.stale).assertEqual(c.warningContainer); // note-views-panel-stale
        expect(noteViewsPanel.staleIcon).assertEqual(c.warning); // note-views-panel-stale-icon
        expect(noteViewsPanel.staleText).assertEqual(c.onSurface); // note-views-panel-stale-text
        expect(noteViewsPanel.chosen).assertEqual(c.accent); // note-views-panel-chosen
        expect(noteViewsPanel.field).assertEqual(c.surfaceSunken); // note-views-panel-field
        expect(noteViewsPanel.fieldEdge).assertEqual(c.outlineStrong); // note-views-panel-field-edge
        expect(noteViewsPanel.placeholder).assertEqual(c.onSurfaceMuted); // note-views-panel-placeholder
        expect(noteViewsPanel.primary).assertEqual(c.accent); // note-views-panel-primary
        expect(noteViewsPanel.primaryLabel).assertEqual(c.onAccent); // note-views-panel-primary-label
        expect(noteViewsPanel.action).assertEqual(c.accent); // note-views-panel-action
        expect(noteViewsPanel.highlight).assertEqual(c.surfaceSunken); // note-views-panel-highlight
        expect(noteViewsPanel.disabled).assertEqual(c.onSurfaceDisabled); // note-views-panel-disabled
        expect(noteViewsPanel.focus).assertEqual(c.focusRing); // note-views-panel-focus
      });
    });
    it('waveformBarsAndPlayedPart', 0, () => {
      // 240 vp hold 48 bars of 3 vp with 2 vp gaps; quiet bars still show (at least 0.12).
      const bars: number[] = InkWave.bars([0, 0.5, 1], 240);
      expect(bars.length).assertEqual(48);
      expect(bars[0]).assertEqual(0.12);
      expect(bars[47]).assertEqual(1);
      expect(InkWave.bars([], 10).length).assertEqual(2);
      expect(InkWave.played(48, 0.5)).assertEqual(24);
      expect(InkWave.played(48, 2)).assertEqual(48);
      expect(InkWave.played(48, -1)).assertEqual(0);
    });

    it('group9LooksFollowTheirElementPages', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const cameraControls = InkCameraControlsLook.of(c);
        expect(cameraControls.view).assertEqual(c.surfaceSunken); // camera-controls-view
        expect(cameraControls.paper).assertEqual(c.page); // camera-controls-paper
        expect(cameraControls.outline).assertEqual(c.lasso); // camera-controls-outline
        expect(cameraControls.bar).assertEqual(c.surfaceRaised); // camera-controls-bar
        expect(cameraControls.label).assertEqual(c.onSurface); // camera-controls-label
        expect(cameraControls.line).assertEqual(c.onSurfaceMuted); // camera-controls-line
        expect(cameraControls.warning).assertEqual(c.warning); // camera-controls-warning
        expect(cameraControls.toolOn).assertEqual(c.accent); // camera-controls-tool-on
        expect(cameraControls.toolOnIcon).assertEqual(c.onAccent); // camera-controls-tool-on-icon
        expect(cameraControls.shutter).assertEqual(c.onSurface); // camera-controls-shutter
        expect(cameraControls.thumbEdge).assertEqual(c.outlineStrong); // camera-controls-thumb-edge
        expect(cameraControls.countFill).assertEqual(c.accent); // camera-controls-count-fill
        expect(cameraControls.countLabel).assertEqual(c.onAccent); // camera-controls-count-label
        expect(cameraControls.saveFill).assertEqual(c.accent); // camera-controls-save-fill
        expect(cameraControls.saveLabel).assertEqual(c.onAccent); // camera-controls-save-label
        expect(cameraControls.menu).assertEqual(c.surfaceRaised); // camera-controls-menu
        expect(cameraControls.menuEdge).assertEqual(c.outlineStrong); // camera-controls-menu-edge
        expect(cameraControls.check).assertEqual(c.accent); // camera-controls-check
        expect(cameraControls.disabled).assertEqual(c.onSurfaceDisabled); // camera-controls-disabled
        expect(cameraControls.focus).assertEqual(c.focusRing); // camera-controls-focus
        const cropHandles = InkCropHandlesLook.of(c);
        expect(cropHandles.desk).assertEqual(c.surfaceSunken); // crop-handles-desk
        expect(cropHandles.photo).assertEqual(c.page); // crop-handles-photo
        expect(cropHandles.edge).assertEqual(c.lasso); // crop-handles-edge
        expect(cropHandles.handle).assertEqual(c.lasso); // crop-handles-handle
        expect(cropHandles.handleFill).assertEqual(c.page); // crop-handles-handle-fill
        expect(cropHandles.handleFocus).assertEqual(c.lasso); // crop-handles-handle-focus
        expect(cropHandles.grid).assertEqual(c.templateLine); // crop-handles-grid
        expect(cropHandles.line).assertEqual(c.onSurfaceMuted); // crop-handles-line
        expect(cropHandles.warning).assertEqual(c.warning); // crop-handles-warning
        expect(cropHandles.action).assertEqual(c.accent); // crop-handles-action
        expect(cropHandles.doneFill).assertEqual(c.accent); // crop-handles-done-fill
        expect(cropHandles.doneLabel).assertEqual(c.onAccent); // crop-handles-done-label
        expect(cropHandles.ratio).assertEqual(c.onSurface); // crop-handles-ratio
        expect(cropHandles.ratioFill).assertEqual(c.accentContainer); // crop-handles-ratio-fill
        expect(cropHandles.ratioEdge).assertEqual(c.accent); // crop-handles-ratio-edge
        expect(cropHandles.ratioLabel).assertEqual(c.onAccentContainer); // crop-handles-ratio-label
        expect(cropHandles.disabled).assertEqual(c.onSurfaceDisabled); // crop-handles-disabled
        expect(cropHandles.focus).assertEqual(c.focusRing); // crop-handles-focus
        const qrPairing = InkQrPairingLook.of(c);
        expect(qrPairing.card).assertEqual(c.page); // qr-pairing-card
        expect(qrPairing.cardEdge).assertEqual(c.outlineStrong); // qr-pairing-card-edge
        expect(qrPairing.code).assertEqual(c.lasso); // qr-pairing-code
        expect(qrPairing.faded).assertEqual(c.templateLine); // qr-pairing-faded
        expect(qrPairing.ringTrack).assertEqual(c.surfaceSunken); // qr-pairing-ring-track
        expect(qrPairing.ring).assertEqual(c.accent); // qr-pairing-ring
        expect(qrPairing.time).assertEqual(c.onSurfaceMuted); // qr-pairing-time
        expect(qrPairing.text).assertEqual(c.onSurface); // qr-pairing-text
        expect(qrPairing.wordFill).assertEqual(c.surfaceSunken); // qr-pairing-word-fill
        expect(qrPairing.number).assertEqual(c.onSurfaceMuted); // qr-pairing-number
        expect(qrPairing.digitEdge).assertEqual(c.outlineStrong); // qr-pairing-digit-edge
        expect(qrPairing.link).assertEqual(c.accent); // qr-pairing-link
        expect(qrPairing.camera).assertEqual(c.surfaceSunken); // qr-pairing-camera
        expect(qrPairing.corner).assertEqual(c.onSurface); // qr-pairing-corner
        expect(qrPairing.cornerRead).assertEqual(c.success); // qr-pairing-corner-read
        expect(qrPairing.readIcon).assertEqual(c.success); // qr-pairing-read-icon
        expect(qrPairing.disabled).assertEqual(c.onSurfaceDisabled); // qr-pairing-disabled
        expect(qrPairing.focus).assertEqual(c.focusRing); // qr-pairing-focus
        const recoveryCode = InkRecoveryCodeLook.of(c);
        expect(recoveryCode.wordFill).assertEqual(c.surfaceSunken); // recovery-code-word-fill
        expect(recoveryCode.word).assertEqual(c.onSurface); // recovery-code-word
        expect(recoveryCode.number).assertEqual(c.onSurfaceMuted); // recovery-code-number
        expect(recoveryCode.text).assertEqual(c.onSurface); // recovery-code-text
        expect(recoveryCode.muted).assertEqual(c.onSurfaceMuted); // recovery-code-muted
        expect(recoveryCode.warningFill).assertEqual(c.warningContainer); // recovery-code-warning-fill
        expect(recoveryCode.warningIcon).assertEqual(c.warning); // recovery-code-warning-icon
        expect(recoveryCode.actionFill).assertEqual(c.surfaceRaised); // recovery-code-action-fill
        expect(recoveryCode.actionEdge).assertEqual(c.outlineStrong); // recovery-code-action-edge
        expect(recoveryCode.actionLabel).assertEqual(c.onSurface); // recovery-code-action-label
        expect(recoveryCode.primaryFill).assertEqual(c.accent); // recovery-code-primary-fill
        expect(recoveryCode.primaryLabel).assertEqual(c.onAccent); // recovery-code-primary-label
        expect(recoveryCode.link).assertEqual(c.accent); // recovery-code-link
        expect(recoveryCode.done).assertEqual(c.success); // recovery-code-done
        expect(recoveryCode.fieldFill).assertEqual(c.surfaceRaised); // recovery-code-field-fill
        expect(recoveryCode.fieldEdge).assertEqual(c.outlineStrong); // recovery-code-field-edge
        expect(recoveryCode.fieldFocus).assertEqual(c.accent); // recovery-code-field-focus
        expect(recoveryCode.error).assertEqual(c.danger); // recovery-code-error
        expect(recoveryCode.disabledFill).assertEqual(c.surfaceSunken); // recovery-code-disabled-fill
        expect(recoveryCode.disabled).assertEqual(c.onSurfaceDisabled); // recovery-code-disabled
        const deviceRow = InkDeviceRowLook.of(c);
        expect(deviceRow.icon).assertEqual(c.onSurfaceMuted); // device-row-icon
        expect(deviceRow.nameColor).assertEqual(c.onSurface); // device-row-name
        expect(deviceRow.meta).assertEqual(c.onSurfaceMuted); // device-row-meta
        expect(deviceRow.thisFill).assertEqual(c.surfaceSunken); // device-row-this-fill
        expect(deviceRow.thisLabel).assertEqual(c.onSurfaceMuted); // device-row-this-label
        expect(deviceRow.state).assertEqual(c.onSurfaceMuted); // device-row-state
        expect(deviceRow.synced).assertEqual(c.success); // device-row-synced
        expect(deviceRow.syncing).assertEqual(c.accent); // device-row-syncing
        expect(deviceRow.offline).assertEqual(c.onSurfaceMuted); // device-row-offline
        expect(deviceRow.chevron).assertEqual(c.onSurfaceMuted); // device-row-chevron
        expect(deviceRow.divider).assertEqual(c.outline); // device-row-divider
        expect(deviceRow.hover).assertEqual(c.surfaceSunken); // device-row-hover
        expect(deviceRow.detailKey).assertEqual(c.onSurfaceMuted); // device-row-detail-key
        expect(deviceRow.danger).assertEqual(c.danger); // device-row-danger
        expect(deviceRow.disabled).assertEqual(c.onSurfaceDisabled); // device-row-disabled
        expect(deviceRow.focus).assertEqual(c.focusRing); // device-row-focus
        const sharingRow = InkSharingRowLook.of(c);
        expect(sharingRow.avatarFill).assertEqual(c.accentContainer); // sharing-row-avatar-fill
        expect(sharingRow.avatarLabel).assertEqual(c.onAccentContainer); // sharing-row-avatar-label
        expect(sharingRow.nameColor).assertEqual(c.onSurface); // sharing-row-name
        expect(sharingRow.meta).assertEqual(c.onSurfaceMuted); // sharing-row-meta
        expect(sharingRow.owner).assertEqual(c.onSurfaceMuted); // sharing-row-owner
        expect(sharingRow.roleLabel).assertEqual(c.onSurface); // sharing-row-role-label
        expect(sharingRow.roleEdge).assertEqual(c.outlineStrong); // sharing-row-role-edge
        expect(sharingRow.roleHover).assertEqual(c.surfaceSunken); // sharing-row-role-hover
        expect(sharingRow.divider).assertEqual(c.outline); // sharing-row-divider
        expect(sharingRow.askFill).assertEqual(c.accentContainer); // sharing-row-ask-fill
        expect(sharingRow.askEdge).assertEqual(c.accent); // sharing-row-ask-edge
        expect(sharingRow.askText).assertEqual(c.onAccentContainer); // sharing-row-ask-text
        expect(sharingRow.letInFill).assertEqual(c.accent); // sharing-row-let-in-fill
        expect(sharingRow.letInLabel).assertEqual(c.onAccent); // sharing-row-let-in-label
        expect(sharingRow.declineFill).assertEqual(c.surfaceRaised); // sharing-row-decline-fill
        expect(sharingRow.declineEdge).assertEqual(c.outlineStrong); // sharing-row-decline-edge
        expect(sharingRow.declineLabel).assertEqual(c.onSurface); // sharing-row-decline-label
        expect(sharingRow.disabled).assertEqual(c.onSurfaceDisabled); // sharing-row-disabled
        expect(sharingRow.focus).assertEqual(c.focusRing); // sharing-row-focus
        const authorColors = InkAuthorColorsLook.of(c);
        expect(authorColors.text).assertEqual(c.onSurface); // author-colors-text
        expect(authorColors.p1Line).assertEqual(c.success); // author-colors-p1-line
        expect(authorColors.p1Wash).assertEqual(c.successContainer); // author-colors-p1-wash
        expect(authorColors.p2Line).assertEqual(c.warning); // author-colors-p2-line
        expect(authorColors.p2Wash).assertEqual(c.warningContainer); // author-colors-p2-wash
        expect(authorColors.legend).assertEqual(c.surfaceRaised); // author-colors-legend
        expect(authorColors.legendEdge).assertEqual(c.outline); // author-colors-legend-edge
        expect(authorColors.chip).assertEqual(c.surfaceSunken); // author-colors-chip
        expect(authorColors.label).assertEqual(c.onSurfaceMuted); // author-colors-label
        expect(authorColors.avatarLabel).assertEqual(c.onSurface); // author-colors-avatar-label
        expect(authorColors.hide).assertEqual(c.accent); // author-colors-hide
        expect(authorColors.pop).assertEqual(c.surfaceRaised); // author-colors-pop
        expect(authorColors.popEdge).assertEqual(c.outlineStrong); // author-colors-pop-edge
        expect(authorColors.disabled).assertEqual(c.onSurfaceDisabled); // author-colors-disabled
        expect(authorColors.focus).assertEqual(c.focusRing); // author-colors-focus
        const appLock = InkAppLockLook.of(c);
        expect(appLock.screen).assertEqual(c.surface); // app-lock-screen
        expect(appLock.tile).assertEqual(c.surfaceRaised); // app-lock-tile
        expect(appLock.tileEdge).assertEqual(c.outlineStrong); // app-lock-tile-edge
        expect(appLock.icon).assertEqual(c.onSurface); // app-lock-icon
        expect(appLock.title).assertEqual(c.onSurface); // app-lock-title
        expect(appLock.text).assertEqual(c.onSurfaceMuted); // app-lock-text
        expect(appLock.unlockFill).assertEqual(c.accent); // app-lock-unlock-fill
        expect(appLock.unlockLabel).assertEqual(c.onAccent); // app-lock-unlock-label
        expect(appLock.quiet).assertEqual(c.accent); // app-lock-quiet
        expect(appLock.failedTile).assertEqual(c.dangerContainer); // app-lock-failed-tile
        expect(appLock.failedIcon).assertEqual(c.danger); // app-lock-failed-icon
        expect(appLock.mark).assertEqual(c.accent); // app-lock-mark
        expect(appLock.tabStrip).assertEqual(c.surfaceSunken); // app-lock-tab-strip
        expect(appLock.tab).assertEqual(c.surfaceRaised); // app-lock-tab
        expect(appLock.tabEdge).assertEqual(c.outlineStrong); // app-lock-tab-edge
        expect(appLock.tabLabel).assertEqual(c.onSurface); // app-lock-tab-label
        expect(appLock.tabMuted).assertEqual(c.onSurfaceMuted); // app-lock-tab-muted
        expect(appLock.disabledFill).assertEqual(c.surfaceSunken); // app-lock-disabled-fill
        expect(appLock.disabled).assertEqual(c.onSurfaceDisabled); // app-lock-disabled
        expect(appLock.focus).assertEqual(c.focusRing); // app-lock-focus
        const onboardingStep = InkOnboardingStepLook.of(c);
        expect(onboardingStep.page).assertEqual(c.page); // onboarding-step-page
        expect(onboardingStep.dots).assertEqual(c.templateLine); // onboarding-step-dots
        expect(onboardingStep.stroke).assertEqual(c.accent); // onboarding-step-stroke
        expect(onboardingStep.title).assertEqual(c.onSurface); // onboarding-step-title
        expect(onboardingStep.text).assertEqual(c.onSurfaceMuted); // onboarding-step-text
        expect(onboardingStep.check).assertEqual(c.accent); // onboarding-step-check
        expect(onboardingStep.count).assertEqual(c.onSurfaceMuted); // onboarding-step-count
        expect(onboardingStep.icon).assertEqual(c.onSurface); // onboarding-step-icon
        expect(onboardingStep.quiet).assertEqual(c.accent); // onboarding-step-quiet
        expect(onboardingStep.dot).assertEqual(c.outlineStrong); // onboarding-step-dot
        expect(onboardingStep.dotNow).assertEqual(c.accent); // onboarding-step-dot-now
        expect(onboardingStep.primaryFill).assertEqual(c.accent); // onboarding-step-primary-fill
        expect(onboardingStep.primaryLabel).assertEqual(c.onAccent); // onboarding-step-primary-label
        expect(onboardingStep.disabledFill).assertEqual(c.surfaceSunken); // onboarding-step-disabled-fill
        expect(onboardingStep.disabledLabel).assertEqual(c.onSurfaceDisabled); // onboarding-step-disabled-label
        expect(onboardingStep.focus).assertEqual(c.focusRing); // onboarding-step-focus
      });
    });
    it('authorsAndDevicesTakeTheirColors', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        // Author colors (a proposal until #310): the first person in success, the second in warning.
        const pairs = inkAuthorColors(c);
        expect(pairs.length).assertEqual(2);
        expect(pairs[0].line).assertEqual(c.success);
        expect(pairs[0].wash).assertEqual(c.successContainer);
        expect(pairs[1].line).assertEqual(c.warning);
        const device = InkDeviceRowLook.of(c);
        expect(InkDeviceIcons.stateColor(device, InkSyncState.SYNCED)).assertEqual(device.synced);
        expect(InkDeviceIcons.stateColor(device, InkSyncState.OFFLINE)).assertEqual(device.offline);
        expect(InkDeviceIcons.stateColor(device, InkSyncState.ATTENTION)).assertEqual(c.danger);   // device-row-danger
      });
    });

    it('group10LooksFollowTheirElementPages', 0, () => {
      themeIds.forEach((id: ThemeId) => {
        const c: ThemeColors = themeColors(id);
        const widget = InkWidgetLook.of(c);
        expect(widget.fill).assertEqual(c.surfaceRaised); // widget-fill
        expect(widget.title).assertEqual(c.onSurface); // widget-title
        expect(widget.icon).assertEqual(c.accent); // widget-icon
        expect(widget.text).assertEqual(c.onSurface); // widget-text
        expect(widget.meta).assertEqual(c.onSurfaceMuted); // widget-meta
        expect(widget.taskMark).assertEqual(c.outlineStrong); // widget-task-mark
        expect(widget.overdue).assertEqual(c.danger); // widget-overdue
        expect(widget.button).assertEqual(c.accent); // widget-button
        expect(widget.buttonLabel).assertEqual(c.onAccent); // widget-button-label
        expect(widget.button2).assertEqual(c.surfaceSunken); // widget-button-2
        expect(widget.button2Edge).assertEqual(c.outlineStrong); // widget-button-2-edge
        expect(widget.button2Label).assertEqual(c.onSurface); // widget-button-2-label
        expect(widget.accessory).assertEqual(c.surfaceSunken); // widget-accessory
        expect(widget.accessoryContent).assertEqual(c.onSurface); // widget-accessory-content
        expect(widget.focus).assertEqual(c.focusRing); // widget-focus
        const liveActivity = InkLiveActivityLook.of(c);
        expect(liveActivity.fill).assertEqual(c.surfaceRaised); // live-activity-fill
        expect(liveActivity.icon).assertEqual(c.accent); // live-activity-icon
        expect(liveActivity.title).assertEqual(c.onSurface); // live-activity-title
        expect(liveActivity.text).assertEqual(c.onSurfaceMuted); // live-activity-text
        expect(liveActivity.time).assertEqual(c.onSurface); // live-activity-time
        expect(liveActivity.recording).assertEqual(c.danger); // live-activity-recording
        expect(liveActivity.track).assertEqual(c.surfaceSunken); // live-activity-track
        expect(liveActivity.progress).assertEqual(c.accent); // live-activity-progress
        expect(liveActivity.button).assertEqual(c.surfaceSunken); // live-activity-button
        expect(liveActivity.buttonEdge).assertEqual(c.outlineStrong); // live-activity-button-edge
        expect(liveActivity.buttonLabel).assertEqual(c.onSurface); // live-activity-button-label
        expect(liveActivity.action).assertEqual(c.accent); // live-activity-action
        expect(liveActivity.focus).assertEqual(c.focusRing); // live-activity-focus
        expect(liveActivity.island).assertEqual(c.onSurface); // live-activity-island
        expect(liveActivity.islandText).assertEqual(c.surface); // live-activity-island-text
        const controlCenterControl = InkControlCenterControlLook.of(c);
        expect(controlCenterControl.tile).assertEqual(c.surfaceRaised); // control-center-control-tile
        expect(controlCenterControl.symbol).assertEqual(c.accent); // control-center-control-symbol
        expect(controlCenterControl.title).assertEqual(c.onSurface); // control-center-control-title
        expect(controlCenterControl.subtitle).assertEqual(c.onSurfaceMuted); // control-center-control-subtitle
        expect(controlCenterControl.active).assertEqual(c.accent); // control-center-control-active
        expect(controlCenterControl.activeLabel).assertEqual(c.onAccent); // control-center-control-active-label
        expect(controlCenterControl.focus).assertEqual(c.focusRing); // control-center-control-focus
      });
    });
    it('widthSliderScaleGivesEachDecadeRoom', 0, () => {
      expect(Math.round(InkWidthScale.position(0.2))).assertEqual(0);
      expect(Math.round(InkWidthScale.position(2))).assertEqual(50);
      expect(Math.round(InkWidthScale.position(20))).assertEqual(100);
      expect(Math.round(InkWidthScale.position(100))).assertEqual(100);
      expect(InkWidthScale.mm(0)).assertEqual(0.2);
      expect(InkWidthScale.mm(50)).assertEqual(2);
      expect(InkWidthScale.mm(100)).assertEqual(20);
      // Round trip within 0.1 mm below 5 mm, 0.5 mm above.
      [0.3, 0.5, 0.7, 1, 1.4, 3].forEach((mm: number) => {
        expect(InkWidthScale.mm(InkWidthScale.position(mm))).assertEqual(mm);
      });
      expect(InkWidthScale.mm(InkWidthScale.position(7.5))).assertEqual(7.5);
      // A pen's own range: the highlighter's 1 to 30 mm.
      expect(InkWidthScale.mm(0, 1, 30)).assertEqual(1);
      expect(InkWidthScale.mm(100, 1, 30)).assertEqual(30);
      expect(InkWidthScale.mm(InkWidthScale.position(5, 1, 30), 1, 30)).assertEqual(5);
      expect(InkWidthPickerLook.dotSize(0)).assertEqual(4);
      expect(InkWidthPickerLook.dotSize(1)).assertEqual(16);
      expect(InkWidthPickerLook.dotSize(2)).assertEqual(16);
    });

    it('everyElementIsInTheGallery', 0, () => {
      const ids: string[] = InkGalleryCatalog.ENTRIES.map((e) => e.id);
      ['switch', 'button', 'checkbox', 'segmented-control', 'tabs', 'slider', 'stepper',
        'text-field', 'search-field', 'tag-chip', 'filter-menu-chip', 'choice-card', 'date-quick-picks', 'calendar',
        'composer', 'dialog', 'font-picker', 'sheet', 'popover', 'list-menu', 'card', 'section-header', 'find-bar', 'toolbar', 'tab-bar', 'sidebar', 'side-panel',
        'edit-bar', 'document-tabs', 'floating-window', 'quick-switcher', 'split-view', 'page-position-pill', 'banner', 'toast', 'tip', 'sync-status', 'progress',
        'empty-state', 'context-bar', 'badge', 'reminder-card', 'stat-tile', 'numbered-steps', 'consent-sheet',
        'list-row', 'settings-rows', 'notebook-tile', 'cover-picker', 'folder-look-picker', 'search-result', 'trash-row',
        'version-history', 'quick-capture', 'template-tile', 'swatch', 'width-picker', 'width-slider',
        'tool-button', 'tool-tray', 'pen-box', 'color-picker', 'quick-palette', 'tool-options-panel', 'shape-picker',
        'layers-panel', 'add-page-options', 'sticker-picker', 'lock-badge', 'page-strip', 'page-thumbnail',
        'outline', 'zoom-window', 'lasso-selection', 'ruler', 'guide-line', 'laser-pointer', 'finger-chip',
        'text-box', 'table', 'link-chip', 'whiteboard-minimap', 'connector', 'tape-strip', 'presence-cursor',
        'sticky-note', 'video-on-page', 'live-math-answer', 'formula-graph',
        'editor-blocks', 'format-bar', 'link-suggestions', 'backlinks', 'note-info', 'local-graph', 'table-view', 'kanban-board',
        'presenter-bar', 'pdf-selection-menu', 'highlight-colors', 'extra-margin', 'excerpt', 'pdf-form-field', 'epub-reader-settings', 'look-up-card',
        'flashcard', 'review-buttons', 'study-statistics', 'streak', 'study-timer', 'deck-tile', 'quiz', 'card-mark', 'writing-pad', 'task-row',
        'recording-bar', 'audio-player', 'transcript', 'assistant-messages', 'recognition-result', 'ask-card', 'note-views-panel',
        'camera-controls', 'crop-handles', 'qr-pairing', 'recovery-code', 'device-row', 'sharing-row', 'author-colors', 'app-lock', 'onboarding-step', 'widget', 'live-activity',
        'control-center-control'].forEach((id: string) => {
        expect(ids.indexOf(id) >= 0).assertTrue();
      });
      // Group 10, System surfaces: all 3 elements (Control Center control is a note: HarmonyOS has none).
      expect(InkGalleryCatalog.ENTRIES.filter((e) => e.group === 10).length).assertEqual(3);
      // All 134 element pages are in the gallery.
      expect(InkGalleryCatalog.ENTRIES.length).assertEqual(134);
      // Group 9, Security, devices and sharing: all 9 elements.
      expect(InkGalleryCatalog.ENTRIES.filter((e) => e.group === 9).length).assertEqual(9);
      // Group 8, Recording and assistant: all 7 elements.
      expect(InkGalleryCatalog.ENTRIES.filter((e) => e.group === 8).length).assertEqual(7);
      // Group 7, Study and tasks: all 10 elements.
      expect(InkGalleryCatalog.ENTRIES.filter((e) => e.group === 7).length).assertEqual(10);
      // Group 6, Reading and writing: all 16 elements.
      expect(InkGalleryCatalog.ENTRIES.filter((e) => e.group === 6).length).assertEqual(16);
      // Group 5, Canvas and ink tools: all 34 elements.
      expect(InkGalleryCatalog.ENTRIES.filter((e) => e.group === 5).length).assertEqual(34);
      // Group 1, Controls: all 17 elements.
      expect(InkGalleryCatalog.ENTRIES.filter((e) => e.group === 1).length).assertEqual(17);
      expect(InkGalleryCatalog.THEME_NAMES.length).assertEqual(InkTheme.IDS.length);
      // A phone and a foldable's outer screen, a foldable's inner screen, a tablet.
      expect(InkGalleryCatalog.DEVICES.map((d) => d.id).join(',')).assertEqual('phone,foldable,tablet');
    });
  });
}
