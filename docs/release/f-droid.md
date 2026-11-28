# F-Droid metadata and anti-features check (draft)

**Status: draft for the owner's review. Nothing is submitted to fdroiddata.** The store texts for F-Droid are in
fastlane's layout, which F-Droid reads from the repository:

- `fastlane/metadata/android/<locale>/title.txt`, `short_description.txt`, `full_description.txt`
- `fastlane/metadata/android/<locale>/changelogs/1.txt` (named after the versionCode)
- Locales: `en-US`, `nl-NL`, `ar`

The texts describe the **F-Droid build** (`-Pinkstead.fdroid=true`), which differs from the Google Play build. Every
claim is based on the code on this branch; sources are in [Notes](#notes), open points in
[Questions for Ali](#questions-for-ali).

Lengths, all within F-Droid's and Play's limits (summary 80, description 4,000, changelog 500):

| File | en-US | nl-NL | ar |
|---|---|---|---|
| title | 8 | 8 | 8 |
| short_description | 77 | 77 | 77 |
| full_description | 2494 | 2767 | 2146 |
| changelogs/1 | 207 | 218 | 216 |

## What the F-Droid build leaves out

There are no product flavours. One Gradle property, `inkstead.fdroid`, decides it (`android/app/build.gradle.kts`:34-39).
With `-Pinkstead.fdroid=true`:

| Left out | Play build uses it for | F-Droid build instead | Where |
|---|---|---|---|
| `src/mlkit` and `com.google.mlkit:digital-ink-recognition` | Handwriting to text (search in handwriting) | No handwriting recognition yet (until the core engine, AUD-12) | gradle:583, 650 |
| `com.google.android.gms:play-services-mlkit-document-scanner` | System document scanner | Inkstead's own camera scanner (CameraX) | gradle:651-655 |
| `com.google.mlkit:text-recognition` | Text in scans and pictures | Scans saved without text | gradle:656 |
| `src/nativeai-gemini` and `com.google.mlkit:genai-prompt` | Gemini Nano on the device | Local model (llama.cpp) or an engine the person sets up | gradle:586, 658 |
| `com.google.mlkit:translate`, `language-id` | Translate a selection | No translation | gradle:660-661 |

`BuildConfig.FDROID` only names the channel in crash reports ("fdroid") (gradle:436;
`src/main/java/org/inkstead/app/crash/CrashCenter.kt`:183-187). Everything else is the same in both builds.

The full description therefore leaves out: search in handwriting, text in scans and pictures, translation, Gemini
Nano, flashcards from a picture and live maths ([question 2](#questions-for-ali)), cloud providers and OneNote online
([question 3](#questions-for-ali)).

## Anti-features check

| Anti-feature | Applies? | Why |
|---|---|---|
| **Ads** | No | No ad SDK; "no ads" is a product rule (dependency list gradle:594-665) |
| **Tracking** | No | No analytics SDK; crash reports are sent only when the person taps Send or chose "Always" (`core/crates/inkstead-core/src/crash/mod.rs`:8-10, 77-96). An F-Droid build without `INKSTEAD_CRASH_DSN` has no built-in crash server at all, only "send by email" (crash/mod.rs:64-75) |
| **NonFreeDep** | No | With the flag, no Google or other proprietary library is linked. AndroidX, JNA, ZXing, Readium and the rest are open source (gradle:594-665) |
| **NonFreeAdd** | No | Nothing promotes non-free add-ons |
| **NonFreeNet** | **Likely, unless [question 3](#questions-for-ali) says otherwise** | Optional cloud sync to Google Drive, Dropbox and OneDrive and OneNote online import (`sync/cloud/oauth.rs`:34-52; `exchange/graph.rs`:68-70), and external AI engines such as OpenAI (`ai/adapter.rs`:46-47, 146-190). All are optional; the app works fully without them. The cloud providers appear only when a client id is set at build time (gradle:425-434) |
| **NonFreeAssets** | Unknown ([question 5](#questions-for-ali)) | Speech models, local AI models and fonts are downloaded on request from the project's GitHub releases (`speech/models.rs`:47-48; `fonts.rs`:45). Their licences are not in the repo. KaTeX and Mermaid (MIT) are fetched at build time |
| **UpstreamNonFree** | **Yes** | The upstream Google Play build carries ML Kit and Play services |
| **KnownVuln** | No | None known |
| **NoSourceSince**, **DisabledAlgorithm**, **NSFW**, **TetheredNet** | No | |

The `google()` Maven repository stays in `android/settings.gradle.kts`:5-10, 19-20. F-Droid accepts it for AndroidX;
with the flag on, no ML Kit artifact is resolved.

## Build blockers for the F-Droid recipe

These are not anti-features but would stop F-Droid's build server or its scanner:

1. **Prebuilt PDFium.** `core/scripts/fetch-pdfium.sh`:4-5 downloads `libpdfium.so` from bblanchon/pdfium-binaries
   (checked by SHA-256), and `android/scripts/build-core.sh`:7, 58 copies it into `jniLibs`. F-Droid requires native
   code to be built from source. This is the main blocker ([question 4](#questions-for-ali)).
2. **Network during the build.** whisper.cpp and llama.cpp are fetched with `git clone` (`core/scripts/build-whisper.sh`:31;
   `core/scripts/build-llama.sh`:25), and KaTeX and Mermaid as npm tarballs (`tools/fetch-render-assets.sh`:37). F-Droid
   wants these as pinned `srclibs` or submodules.
3. **The Rust core.** The recipe needs Rust with the Android targets, the NDK and `android/scripts/build-core.sh`, then
   `gradle assembleRelease -Pinkstead.fdroid=true` in `android/app`.
4. **JNA's `libjnidispatch.so`** comes prebuilt inside the JNA AAR from Maven Central (gradle:611-617). F-Droid usually
   accepts it, but the scanner may raise it.
5. **Signing.** Release signing is read from Gradle properties and skipped when they are absent
   (gradle:445-462), which is what F-Droid needs (it signs itself, or uses reproducible builds with the developer's
   signature).

## Draft fdroiddata entry

For when the blockers are solved. Fields follow fdroiddata's `metadata/org.inkstead.app.yml`:

```yaml
Categories:
  - Writing
  - Science & Education
License: GPL-3.0-or-later
SourceCode: [repository URL]
IssueTracker: [repository URL]/issues
Changelog: [repository URL]/releases
AntiFeatures:
  NonFreeNet:
    en-US: Optional sync through Google Drive, Dropbox or OneDrive, and optional external AI engines.
  UpstreamNonFree:
    en-US: The Google Play build uses Google ML Kit.
RepoType: git
Repo: [repository URL]
Builds:
  - versionName: 0.1.0
    versionCode: 1
    commit: [tag]
    subdir: android/app
    gradle:
      - yes
    gradleprops:
      - inkstead.fdroid=true
      - inkstead.versionCode=1
    srclibs: [whisper.cpp, llama.cpp, KaTeX, Mermaid, PDFium when built from source]
    prebuild: [build the core: android/scripts/build-core.sh without fetch-pdfium.sh]
AutoUpdateMode: Version
UpdateCheckMode: Tags
```

## Notes

| Claim | Where |
|---|---|
| The F-Droid flag and what it removes | `android/app/build.gradle.kts`:34-39, 583, 586, 650-662 |
| ML Kit and Play services versions | `android/gradle/libs.versions.toml`:43-53, 95-102 |
| No Firebase, Play Core, billing, ads, analytics or Crashlytics | dependency list, `build.gradle.kts`:594-665 |
| EmojiCompat's Play-services font lookup removed | `android/app/src/main/AndroidManifest.xml`:202-213 |
| Own camera scanner in the F-Droid build | `build.gradle.kts`:651-653 |
| Handwriting search needs the platform reader | `android/app/src/main/java/org/inkstead/app/search/HandwritingQueue.kt`:79 |
| OCR of scans needs the platform reader | `android/app/src/main/java/org/inkstead/app/scan/ScanOcr.kt`:57-59 |
| Transcription with whisper.cpp; local AI with llama.cpp | `core/crates/inkstead-core/src/speech/engine.rs`:3-7; `ai/local.rs`:4-11 |
| External AI: consent first, #private and encrypted notes never sent | `ai/mod.rs`:23-25; `ai/exclude.rs`:3-10 |
| Sync end-to-end encrypted; WebDAV and Nextcloud | `sync/crypto.rs`:1-13; `backup/webdav.rs`, `backup/nextcloud.rs` |
| Cloud provider client ids are build-time properties | `build.gradle.kts`:425-434 |
| Crash reports: default Ask, DSN only when set at build time | `crash/mod.rs`:8-10, 64-96 |
| No analytics, no tracking (in-app text) | `android/app/src/main/res/values/strings_settings8.xml`:75, 120 |

## Questions for Ali

1. **Do you want F-Droid at all for the beta,** or only after 1.0? The PDFium blocker (question 4) is real work.
2. **Live maths and flashcards from a picture** probably need the handwriting and picture readers that the F-Droid
   build leaves out (`HandwritingQueue.kt`:79, `ScanOcr.kt`:57). I left them out of the F-Droid description. The build
   session can check on an F-Droid build whether they work; then they go back in.
3. **Cloud providers in the F-Droid build.** Google Drive, Dropbox, OneDrive and OneNote online appear only when their
   client ids are set at build time. Leave them out of the F-Droid build (no NonFreeNet for them, simpler review), or
   set them in the recipe and accept NonFreeNet? The description assumes they are left out. External AI engines may
   still earn NonFreeNet; F-Droid reviewers differ on optional, user-configured services.
4. **PDFium from source.** Options: (a) build PDFium from source in the recipe (large: Chromium's build tools);
   (b) a different PDF renderer for the F-Droid build; (c) ask F-Droid whether bblanchon's reproducible binaries are
   acceptable (unlikely). Which way?
5. **Model and font licences.** What licences do the speech models (Whisper: MIT), the local AI models and the font
   catalogue carry? A non-free model would make the download a NonFreeAssets question.
6. **Screenshots and icon.** F-Droid reads `fastlane/metadata/android/<locale>/images/` (icon, phoneScreenshots,
   tenInchScreenshots). Take them from the build session's tablet runs?
7. **Repository URL and tags** for the recipe: which public repo and tag scheme (`v0.1.0`)?
