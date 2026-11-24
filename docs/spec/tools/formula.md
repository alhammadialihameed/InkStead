# Formula

Feature specs: AUD-18 (math recognition), AUD-19 (graphs), PEN-13 (lasso › Math).
Designs: `f12-lasso`, `f12-recognize*`, `f12-formula-object`, `f12-graph*`, `md-math` (tablets); `f12-*-phone`
(phones).

## Behaviour

- **T1 Lasso, then Math.** Lassoing handwriting and picking Math shows the formula rendered (KaTeX) with its LaTeX
  source below, plus the handwriting preview.
- **T2 It reads what was written.** `a x b` with the x spaced as an operator is `a \times b`; fractions, powers,
  roots, sin/cos/tan, log, ln, π, e, absolute value, sums and integrals are read; a formula of up to 20 symbols in
  under 1 s on the reference tablets.
- **T3 The preview is clean.** The handwriting preview draws the strokes as their outlines in the theme's colors,
  sharp at every scale (never white blobs on black).
- **T4 Edit, then act.** The LaTeX can be edited and the rendering follows; Insert as formula, Copy LaTeX, Evaluate,
  Solve (linear and quadratic exactly, otherwise numerically) and Graph work.
- **T5 Unreadable is said.** An unreadable formula shows the best guess and two alternatives; without a model or a
  recognizer the sheet asks the person to type it; division by zero says "Undefined".
- **T6 Back to handwriting.** A formula object keeps its strokes, so it can go back to ink.
- **T7 Left to right in Arabic.** Formulas stay left to right in an Arabic note; Eastern Arabic digits read as digits;
  the decimal separator follows the language.

## Platform guidelines

- **Apple** (HIG *Modality*): the formula sheet is a sheet with an obvious Done or Cancel in its top bar, dismissable
  by swiping down when nothing is lost. HIG *Accessibility*: the rendered formula has an accessibility label with the
  spoken form.
- **Android** (Material 3): on phones the sheet is a bottom sheet with a drag handle; on tablets a dialog or side
  sheet; predictive back closes it with a preview.
- **HarmonyOS** (HDS *弹出框* and sheets): the sheet is a half-modal panel (`bindSheet`) clear of the navigation bar;
  any error is shown in the sheet, not a toast with a button.

## Owner's feedback (#251)

- **#171 Formula tool doesn't work as expected** (closed, fixed in #229; the blurred preview fixed in code only).
  Acceptance: "a x b" gives three symbols with x as times (T2, core test); the preview renders the stroke outline in
  the theme's colors (T3); the other formula tests still pass. Phase 0 could not check the preview in the simulator.
  Evidence for Phase 2: a test that renders the preview and checks its colors, plus a screenshot of the sheet next to
  `f12-recognize` on iPad, iPhone and Android.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 lasso › Math |  | `FormulaUITests.testLassoThenMathOpensTheSheetWithTheLatex`, `PhoneGateUITests.testLassoThenMathOpensTheSheetOnAPhone` | `MathReadingTest.mathShowsOnlyWithAHandwritingRecognizerAndStrokes`, `FormulaToolTest.lassoThenMathShowsTheHandwritingAndTheFormulaGoesBackToIt` |  |
| T2 reading | `math` tests (`handwritten_times_signs`, `evaluates_typed_and_latex`); `math::model` with `INKSTEAD_TEST_MATH_MODEL` | `MathTests.testCoreEvaluatesSolvesAndPlots`, `testObjectsAreRecognizedByType` | `MathReadingTest.theBestReadingGoesInTheFormulaField`, `noReadingOrAFailingRecognizerAsksToTypeIt`, `mathShowsOnlyWithAHandwritingRecognizerAndStrokes` | |
| T3 clean preview | | `FormulaToolTests.testTheHandwritingPreviewDrawsTheStrokesInTheThemesInk`, `testTheSheetShowsTheHandwritingItReads` | `MathHandwritingTest.thePreviewDrawsTheStrokesInTheThemesInkOnTheSheet`, `CanvasControllerTest.theHandwritingPreviewKeepsItsProportions` | a screenshot of the sheet next to `f12-recognize` on iPad, iPhone and Android (#171 evidence) |
| T4 edit and act | `solves_exactly_and_numerically`, `writes_latex_and_text`, graph tests | `MathTests.testGraphFieldsRoundTrip`, `testPlotMapsBothWays`, `FormulaUITests.testInsertAsFormulaPlacesAnObject` | `FormulaToolTest.insertAsFormulaPlacesAnObject` (solve, evaluate and plot are the core's: Android calls them as they are) | |
| T5 unreadable | `errors_are_named`, `division_by_zero_is_undefined` | `MathTests.testFailureMessages` | `MathReadingTest.noReadingOrAFailingRecognizerAsksToTypeIt`, `withoutARecognizerTheFormulaIsTyped` | |
| T6 back to ink | `edit::objects` `a_formula_keeps_the_strokes_it_was_read_from` | `FormulaToolTests.testAFormulaGoesBackToItsHandwriting`, `testATypedFormulaHasNoHandwritingToGoBackTo`, `FormulaUITests.testAFormulaGoesBackToItsHandwriting` | `CanvasControllerTest.aFormulaGoesBackToItsHandwriting`, `aFormulaWithoutItsStrokesHasNothingToGoBackTo`, `FormulaToolTest.lassoThenMathShowsTheHandwritingAndTheFormulaGoesBackToIt` | |
| T7 Arabic | `eastern_arabic_digits_and_separators`, `settings_change_angles_and_separators` | | | |

HarmonyOS (local ArkTS tests; HarmonyOS is not part of the Phase 2 gate): T3 `SearchMath.test` `thePreviewKeepsTheHandwritingsProportions`, `thePreviewDrawsInTheThemesInk`. On HarmonyOS reading and the formula object go through the native core and the editor screen, so T1, T2 and T4 to T6 are the core's tests and a device check; T7 is the core's.
