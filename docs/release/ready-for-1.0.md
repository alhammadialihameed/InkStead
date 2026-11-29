# 1.0 is ready when…

**Status: approved by the owner on 16 November 2026 (Phase 0 gate).** Every line is checked on the devices named in
it and ticked with a link to the evidence: a test run, a measurement, a screenshot or a recording. A line that is not
measured is not ticked. "All apps" means iPad, iPhone and Android; HarmonyOS lines are separate, since it is checked
on a device only.

## 1. Feel under the pen

- [ ] Every budget in [docs/perf/budgets.md](../perf/budgets.md) holds on the owner's iPad with Apple Pencil, an
  iPhone, an Android tablet with a pen and an Android phone; the numbers are in `docs/perf/` per device.
- [ ] The same on a HarmonyOS tablet with M-Pencil.
- [ ] Tip-to-pixel latency (PEN-01) measured with a 240 fps camera over 50 strokes on the iPad and the Android
  tablet.
- [ ] Ten minutes of continuous writing on each tablet: no stroke lost, no hitch over 2 frames.
- [ ] Every recorded touch sequence in `core/crates/inkstead-core/tests/fixtures/touch/` passes, including at least
  20 recorded on the owner's iPad and 10 on an Android tablet; none is marked `known_failure`.
- [ ] Scrolling with a finger never draws, never taps and never shows "Straight line" in a 5-minute session of
  scrolling and writing on the owner's iPad (screen recording).

## 2. Every tool works

- [ ] One behaviour spec and test per tool (pen, pencil, highlighter with fill, eraser, lasso, shapes, ruler, laser,
  tape, text, table, formula, live math, held-finger modifiers, the note's "!" menu), green on all apps.
- [ ] The same tests green on HarmonyOS (hypium) and each tool tried on a HarmonyOS device.
- [ ] Every item of the owner's beta feedback (#168 to #187) is closed with evidence, and the owner has tried each
  fix on a device.

## 3. Looks like the design

- [ ] Tokens match the design: the 5 themes, IBM Plex Sans Arabic and Literata, spacing, radius, motion, large text
  and RTL; `tools/tokens/test_contrast.py` green.
- [ ] A component gallery screen per platform matches the design in light and dark, English and Arabic, normal and
  large text (screenshot diffs attached).
- [ ] Every screen of the 13 flows compared by screenshot diff with its own platform's design in "Inkstead app" (v7
  or newer) and canvas "Inkstead screens" (v54 or newer): Apple on iPad, iPhone and iPhone Duo, Android on tablet
  and phone, HarmonyOS on phone, tablet and foldable (on a device). No platform is built from another platform's
  drawings. Differences are fixed or approved by the owner.
- [ ] Every string follows its platform's word table: VoiceOver, App Store, iCloud and ⌘ on Apple; TalkBack, Google
  Play and Ctrl on Android; ScreenReader, AppGallery, Huawei Cloud Drive and HUAWEI ID on HarmonyOS.
- [ ] Liquid Glass fallbacks for Reduce Transparency, Increase Contrast and Reduce Motion match their 24 drawings.
- [ ] Foldables: iPhone Duo folded and open, the HarmonyOS foldable folded and open, with the fold transitions.
- [ ] Every row of [owner-kept-rows.md](owner-kept-rows.md) is built or has an issue the owner moved past 1.0.

## 4. Every flow works end to end

- [ ] Each of the 13 flows has an e2e test that walks every tap path of its prototype; green on iPad, iPhone and
  Android.
- [ ] Each flow checked on a HarmonyOS device against the "Inkstead app" prototype.
- [ ] Each flow QA'd by someone who did not build it, and seen by the owner.
- [ ] Sync: devices are visible, addable and confirmed, for iCloud and for Inkstead Sync, on two real devices each.
- [ ] Two tablets edit the same note at the same time (iPad and Android) without losing an edit.

## 5. One product

- [ ] Three journeys walked end to end on real devices without a seam (inconsistent word, lost state, wrong Back,
  slow step): first launch to writing to studying to continuing on a second device; import a PDF, annotate it, search
  it; record a lecture, transcribe it, make flashcards from it.
- [ ] Empty, error and offline states seen for every screen that has them ([states.md](states.md)).
- [ ] VoiceOver and TalkBack walk of the three journeys; the HarmonyOS screen reader on a device.
- [ ] The three journeys in Arabic (right to left), at the largest text size and with reduced motion.
- [ ] The owner used the app daily for a week and has no open "feels wrong" item.

## 6. Solid

- [ ] Crash reports reach the GlitchTip server and symbolicate for iPad, Android and HarmonyOS.
- [ ] No crash and no hang over 2 s in the week of daily use and in the beta.
- [ ] Core, Apple, Android and HarmonyOS test suites green on the release commit; no test skipped without an issue.
- [ ] Backup and restore of a full library checked on each platform.

## 7. Release

- [ ] Signed model list online and built in (`INKSTEAD_MODEL_MANIFEST_KEY`); a speech model downloads on each platform.
- [ ] Privacy policy, store pages and screenshots ready for App Store, Google Play, AppGallery and F-Droid; the owner
  approved each.
- [ ] Beta with real users on real devices for at least two weeks, with no open bug the owner marks as blocking.
- [ ] ROADMAP "Before release" all ticked or moved past 1.0 by the owner.
