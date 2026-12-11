# 1.0 is ready when…

**Status: approved by the owner on 16 November 2026 (Phase 0 gate).** Every line is checked on the devices named in
it and ticked with a link to the evidence: a test run, a measurement, a screenshot or a recording. A line that is not
measured is not ticked. "All apps" means iPad, iPhone and Android; HarmonyOS lines are separate, since it is checked
on a device only (HarmonyOS NEXT is currently paused/deferred).

### Current Release Candidate 1 snapshot (8 December 2026 — `7bc972d5c`)

- **Core (Rust) & sync server (`#1089`):** `cargo fmt --all --check` and `cargo clippy --workspace --all-targets -- -D warnings` clean; `cargo audit` **0 vulnerabilities** in `core/` (9 upstream-unmaintained warnings with no upstream fix) and **0 vulnerabilities, 0 warnings** in `sync-server/`; `cargo test --workspace --no-fail-fast` **1,605 passed, 0 failed** in `core/` (32 suites; 23 intentionally ignored) and **26/26 passed** in `sync-server/`.
- **Apple (iPadOS/iOS):** 116/116 rows of [owner-kept-rows.md](owner-kept-rows.md) (`#1064`–`#1085`) and M12 `UI-27`/`UI-28` (`#1090`) merged; full `InksteadTests` **1,243/1,243 passed, 0 failed**; `./apple/scripts/touch-replay.sh` **10/10** stub and **10/10** core match; optimized Release Candidates built with fresh `--release` 0-vulnerability `InksteadFFI.xcframework` + `PDFium.xcframework` (`270 MB` arm64 `Release-iphoneos/Inkstead.app`, `272 MB` `Release-iphonesimulator/Inkstead.app`); live E2E passed with **0 crashes** on both `Inkstead 1025 iPad Air 11` (iOS 26.5) and `Inkstead 1016 Release gate` (iPhone 17, iOS 26.5), including Settings › Audio and AI off→on→off; TestFlight build 3 (`archive-release.sh 3 --upload`) staged for owner approval. Partial `InksteadUITests` reached 74 passed / 8 failed (0 crashes; tracked for follow-up).
- **Android:** 114/114 applicable rows of [owner-kept-rows.md](owner-kept-rows.md) merged (`#1058`–`#1087`, 0 Google Play Services). *Since 11 December 2026 one build serves Google Play, F-Droid, BOOX and Huawei, with no ML Kit, Firebase or Google Play services at all (PLT-03, guarded by `checkNoGoogleServices`): Android handwriting recognition (AUD-12) and text recognition of scans (DOC-13) are deferred until the core engine exists, scans use Inkstead's own camera, Translate uses the person's translation app and there is no system model (AUD-23); the snapshot below predates that change.* optimized Release Candidate APK (`app-release.apk`, **287.4 MB**, full R8/ProGuard `minifyReleaseWithR8`, 34 reflective adapters checked, fresh `--release` 0-vulnerability `arm64-v8a` & `x86_64` `libinkstead_ffi.so` + `libpdfium.so`); `lintDebug` 0 errors, `lintVitalRelease` 0 errors, **422/422 unit tests passed** (0 failed, 0 skipped across 70 suites); live E2E passed with **0 crashes** on both `Inkstead_Pixel_Tablet_API_36` (Android 16.0) and `Inkstead_Pixel_9_API_36` (Android 16.0), including live PDF export and Settings › Audio and AI off→on→off.
- **Design & gate checks:** all 13 repo-root checks green on `7bc972d5c` (`tools/tokens` 46/46 incl. `test_contrast.py`, `generate.py --check`, `tools/elements/{build,swift}.py --check`, `tools/design` 60/60, `check_raw_controls.py` 0 exceptions, `check_text_room.py`, `check_selected_edge.py`, `check_outline_edges.py`, `check_release_hooks.py`, `check_words.py` 0 violations across Apple/Android/HarmonyOS, `gen_closed_library.py --check`, `tools/gate/check_skips.py` 0 unreasoned skips).
- **Still open for 1.0:** the 8 Apple `InksteadUITests` follow-ups, real-device measurements and daily use by the owner, accounts/keys (`INKSTEAD_MODEL_MANIFEST_KEY`, GlitchTip release symbolication, hosted Inkstead Sync), store pages/privacy policy, TestFlight build 3 approval + Google Play/F-Droid beta upload, and two-week beta with real users.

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

- [x] Tokens match the design: the 5 themes, IBM Plex Sans Arabic and Literata, spacing, radius, motion, large text
  and RTL; `tools/tokens/test_contrast.py` green. *(Verified on `7bc972d5c`: `tools/tokens` 46/46 incl. `test_contrast.py`, `generate.py --check`, `tools/elements/build.py --check`, `tools/elements/swift.py --check`, and `tools/design/check_text_room.py` all green.)*
- [ ] A component gallery screen per platform matches the design in light and dark, English and Arabic, normal and
  large text (screenshot diffs attached).
- [ ] Every screen of the 13 flows compared by screenshot diff with its own platform's design in "Inkstead app" (v7
  or newer) and canvas "Inkstead screens" (v54 or newer): Apple on iPad, iPhone and iPhone Duo, Android on tablet
  and phone, HarmonyOS on phone, tablet and foldable (on a device). No platform is built from another platform's
  drawings. Differences are fixed or approved by the owner.
- [x] Every string follows its platform's word table: VoiceOver, App Store, iCloud and ⌘ on Apple; TalkBack, Google
  Play and Ctrl on Android; ScreenReader, AppGallery, Huawei Cloud Drive and HUAWEI ID on HarmonyOS. *(Verified on `7bc972d5c`: `tools/design/check_words.py --platform apple --platform android --platform harmony` passed with 0 violations.)*
- [ ] Liquid Glass fallbacks for Reduce Transparency, Increase Contrast and Reduce Motion match their 24 drawings.
- [ ] Foldables: iPhone Duo folded and open, the HarmonyOS foldable folded and open, with the fold transitions.
- [x] Every row of [owner-kept-rows.md](owner-kept-rows.md) is built or has an issue the owner moved past 1.0. *(Verified on `7bc972d5c` for active 1.0 scope: Apple 116/116 rows merged in `#1064`–`#1085` plus M12 `UI-27`/`UI-28` in `#1090`, and Android 114/114 applicable rows merged in `#1058`–`#1087`; HarmonyOS NEXT paused/deferred by the owner.)*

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
  *(1.0 RC1 `7bc972d5c` status: Core 1,605/1,605 + sync-server 26/26 passed with `cargo fmt`, `cargo clippy -- -D warnings`, and `cargo audit` 0 vulnerabilities; Apple `InksteadTests` 1,243/1,243 + `touch-replay.sh` 10/10 passed, partial `InksteadUITests` 74 passed / 8 failed tracked for follow-up; Android `assembleRelease` R8/ProGuard + `lintDebug`/`lintVitalRelease` 0 errors + 422/422 unit tests passed; `tools/gate/check_skips.py` 0 unreasoned skips; HarmonyOS NEXT paused/deferred.)*
- [ ] Backup and restore of a full library checked on each platform.

## 7. Release

- [ ] Signed model list online and built in (`INKSTEAD_MODEL_MANIFEST_KEY`); a speech model downloads on each platform.
- [ ] Privacy policy, store pages and screenshots ready for App Store, Google Play, AppGallery and F-Droid; the owner
  approved each.
- [ ] Beta with real users on real devices for at least two weeks, with no open bug the owner marks as blocking.
- [ ] ROADMAP "Before release" all ticked or moved past 1.0 by the owner.
