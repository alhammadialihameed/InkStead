# Live math

Feature specs: AUD-21 (live math on the page), AUD-18 (recognition, live mode), AUD-12 (handwriting to text).
Designs (flow 12, chosen: live math A1, card A1, errors A1, page-menu switch A2): `f12-math`, `f12-changed`,
`f12-card*`, `f12-errors`, the traces, `f12-toggle`, `f12-mathsheet*` (tablets); `f12-*-phone` (phones).

## Behaviour

- **T1 Turned on in the page menu.** Page › Live math: Off, This page, Notebook, with a line saying each page keeps its
  own variables; on phones the page menu is a bottom sheet. Off by default. Turned on with no math reader available,
  the app says so instead of doing nothing.
  Live math is off by default. The first time a sum ending in "=" is written while it is off, a quiet one-time
  toast offers "Turn on live math? Answers appear after = as you write." with Turn on (this page); never again on
  that device, and not with tips off (decided by the owner, 2026-11-27, all platforms).
- **T2 An answer appears.** Writing `12 + 30 =` shows `42` after the `=`, about 1 s after the pen lifts, in the light
  answer color and a handwriting-like font.
- **T3 Variables.** `S = 1600` declares S (its name gets a soft accent highlight); formulas may use names declared
  anywhere on the page, also further down; names may have subscripts and Greek letters.
- **T4 Recompute and show what changed.** Rewriting `p = 7` as `p = 11` updates every answer that uses p; the changed
  variable and answers flash once in a warm tint and a toast says "p changed, 3 answers updated" (`f12-changed`).
  Fifty formulas recompute within 50 ms.
- **T5 Trace view.** Tapping an answer rings it and opens a card with the formula with values filled in, the LaTeX it
  was read as, the names it uses, and Keep as ink, Copy and Hide (`f12-card*`).
- **T6 Errors say what to do.** A missing name shows "?" in the warning color with a dotted underline, and its card
  names the missing variable and what to write; a loop shows "Loop" and names the lines; two declarations: the lowest
  wins and both are marked; division by zero is "Undefined"; units after a number are ignored.
- **T7 Written over other ink.** A sum written partly over earlier ink is read on its own (#248).
- **T8 Not every `=` is math.** Prose with an equals sign gets no answer; kept answers are not written again.
- **T9 Arabic.** Formulas left to right, Eastern Arabic digits read as digits.

## Platform guidelines

- **Apple** (HIG *Menus*): the Live math choice lives in the page submenu, one level deep. HIG *Motion* and
  Reduce Motion: the change flash (T4) becomes a color change without movement when Reduce Motion is on. HIG
  *Accessibility*: an answer is announced by VoiceOver when it appears or changes.
- **Android** (Material 3 *Snackbar*): "p changed, 3 answers updated" is a short message without an action, so it
  dismisses itself after 4–10 s; the answer card follows the card component with 48 dp buttons; Remove animations
  turns the flash into a plain color change. TalkBack announces a changed answer (live region).
- **HarmonyOS** (HDS *即时反馈*): the change message is a toast with no button, shown at most 3 s; the card's actions
  stay in the card. On phones the page menu is a half-modal sheet (`bindSheet`).

## Owner's feedback (#251)

- **#172 Live math doesn't work** (closed, fixed in #244). Acceptance: a simple sum followed by `=` shows the result
  (T2); works on a real device with the math model in the build (device check, Before release); when live math is off
  or no math model is available the app says so (T1).
- **#248 A sum written over other ink is not read on its own** (open, left over from #172): T7. Needs recorded
  handwriting samples for a core test that fails today; the fix goes into the core's recognition grouping, so all
  platforms get it.
- Evidence for Phase 2: the tests below green, #248 fixed with its failing-then-passing core test, and screenshots of
  `f12-math`, `f12-changed`, a card and an error on iPad, iPhone and Android next to their designs.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 switch | `math::live` `page_and_notebook_setting` | `InkToolsTests.testTheLiveMathSwitchHasThreePositions`, `testTurningLiveMathOnWithoutAReaderSaysSo`, `InkToolsUITests.testThePageMenuHasTheLiveMathSwitch` | `LiveMathTest.thePageMenuHasTheThreeWaySwitch` (with the no-reader message), `InkToolsTest.liveMathNeedsAReaderOnlyWhenItIsOn`, `EditorControllerTest.turningLiveMathOnWithoutAReaderSaysSo` | |
| T2 answer appears | `declarations_formulas_and_plain_expressions`, `handwritten_times_signs`, `sums_side_by_side_each_get_an_answer` | `InkToolsTests.testHandwrittenLinesGetAnswers`, `testChangedAnswersAreReadOut` (VoiceOver) | `LiveMathTest.aWrittenSumGetsItsAnswer` (`12 + 30 =` → 42) | |
| T3 variables | `formulas_may_use_names_declared_further_down`, `names_with_subscripts_and_greek_letters`, `a_declared_x_stays_the_variable`, `a_declared_e_is_a_variable_not_the_constant` | | | |
| T4 recompute | `a_changed_value_reports_the_name_and_the_answers`, `fifty_formulas_recompute_within_50_ms`, `open_page_reports_changes_and_svg_holds_answers` | `LiveMathUITests.testRewritingAValueShowsTheToastWithTheCount`, `PhoneGateUITests.testRewritingAValueShowsTheToastWithTheCountOnAPhone` | `LiveMathTest.rewritingAValueShowsTheToastWithTheCount` |  |
| T5 trace card | | `InkToolsTests.testKeepAsInkPastesStrokesInOneStep`, `LiveMathUITests.testTappingAnAnswerOpensTheCardWithItsThreeButtons` | `InkToolsTest.keptAnswersBecomeStrokes`, `LiveMathTest.tappingAnAnswerOpensTheCardWithItsThreeButtons`, `LiveMathUiTest.aTapOnAnAnswerOpensItsCardAndASecondTapClosesIt`, `aHiddenAnswerTakesNoTaps` | |
| T6 errors | `a_missing_name_is_named`, `loops_name_the_lines_that_depend_on_each_other`, `the_lowest_declaration_wins_and_both_are_marked`, `division_by_zero_is_undefined`, `units_after_a_number_are_ignored`, `unreadable_formulas_ask` | `LiveMathUITests.testAMissingNameCardNamesTheVariable`, `PhoneGateUITests.testAMissingNameCardNamesTheVariableOnAPhone` | `LiveMathTest.aMissingNameCardNamesTheVariable` |  |
| T7 over other ink | `a_sum_written_over_a_drawing_is_read_on_its_own` (failed before #248), `a_sum_written_beside_earlier_ink_stays_on_its_line`, `recognize` `ink_written_later_over_ink_is_a_pass_of_its_own` | | | a recorded sum over ink from a device as a core fixture (HarmonyOS reads in passes since #315) |
| T8 not every `=` | `prose_with_an_equals_sign_is_not_math`, `kept_answers_are_not_written_again` | | | |
| T9 Arabic | `eastern_arabic_digits_and_separators` | | | |

HarmonyOS (local ArkTS tests; not part of the gate): T1, T2, T4 and T5 `InkTools.test` `liveMathSwitchAndAnswers` (the three-way switch, the answer under the line, the names in the recompute toast, an answer kept as ink); T6 the error cards are a screen, on a device.

Variables (T3), ink over other ink (T7), an `=` in prose (T8) and Arabic digits (T9) are read by the core on HarmonyOS too: the core tests in the table cover them.
