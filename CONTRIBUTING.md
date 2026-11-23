# Contributing

Thanks for helping. This file covers how to build each part, how to write commits and what we expect from text in the repository.

## Layout

| Folder | What | Language |
|---|---|---|
| `core/` | Shared core: library, formats, sync | Rust |
| `apple/` | iPadOS and iOS app | Swift, SwiftUI |
| `android/` | Android app | Kotlin, Jetpack Compose |
| `harmony/` | HarmonyOS NEXT app | ArkTS, ArkUI |
| `design/` | Design tokens, icons, prototypes | JSON, CSS |
| `tools/` | Generators and scripts | Python |
| `docs/` | Spec and file formats | Markdown |

Each app folder has a README with the exact build steps and the tool versions it expects. The short version:

## Building

**Core** (any OS, Rust from [rustup](https://rustup.rs); the version is pinned in `core/rust-toolchain.toml`):

```sh
cd core
cargo fmt --all --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test
```

**Apple** (macOS with Xcode 16 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen)):

```sh
core/scripts/build-apple.sh      # core XCFramework and Swift bindings (optional)
apple/scripts/link-core.sh       # copies them into apple/Frameworks
apple/scripts/generate.sh        # writes apple/Inkstead.xcodeproj
```

Then open the project in Xcode, or run `xcodebuild test` with an iPad simulator. See `apple/README.md`.

**Android** (JDK 17, Android SDK 36 and NDK, [cargo-ndk](https://github.com/bbqsrc/cargo-ndk)):

```sh
android/scripts/build-core.sh    # core .so files and Kotlin bindings (optional)
cd android && ./gradlew assembleDebug testDebugUnitTest
```

Before merging anything that adds an adapter the app loads by name, or touches `proguard-rules.pro`, also build a release:
`./gradlew assembleRelease -Pinkstead.signReleaseWithDebugKey=true`. Its `checkReflectiveAdapters` step fails when R8 removed or
renamed a class the code loads with `Class.forName`, which would make a release build run on the stubs.

See `android/README.md`.

**HarmonyOS** (DevEco Studio or the Command Line Tools for HarmonyOS): build the core with `harmony/scripts/build-core.sh`, then build in DevEco Studio or with `hvigorw assembleHap`. See `harmony/README.md`.

Without the core, each app builds against a stub and shows a placeholder version in Settings › About.

**Design tokens**: edit `design/tokens/*.json`, never the generated `Tokens.swift`, `Tokens.kt` or `Tokens.ets`. Then run:

```sh
python3 tools/tokens/generate.py
```

CI fails if the generated files are out of date.

## Pull requests

- Keep a pull request to one change. Refactors go in their own pull request.
- CI must be green. Workflows live in `.github/workflows/`; HarmonyOS has no hosted runner yet, so build it locally if you touch `harmony/`.
- A feature that exists on one platform has to land on the others before release (see PLT-03 in `docs/spec/10-platforms.md`). Say in the description which platforms are done.
- New source files start with `// SPDX-License-Identifier: GPL-3.0-or-later` (or the comment syntax of the language). The sync server uses `AGPL-3.0-or-later`.
- Add a dependency only when it is well known and maintained, and pin its version.

## Commits

- Subject line in the imperative, sentence case, no period, about 60 characters at most: "Add the tablet sidebar", "Fix stroke smoothing at low pressure".
- No prefixes like `feat:` or `[core]`.
- If the why is not obvious, add a body after a blank line, wrapped at 72 characters, saying what changed and why.
- One logical change per commit. Generated files are committed together with the change that caused them.

## Writing

Code, comments, docs, commit messages and UI text must read like a careful person wrote them.

- Plain English. Say what something does; skip praise, filler and marketing tone ("seamless", "powerful", "robust", "leverage").
- No emoji.
- Comments explain why, not what. Leave them out when the code is clear.
- No AI-style text: no generated summaries, "In conclusion" endings, bullet lists of benefits or boilerplate disclaimers. If you use a tool to help write, edit the result until it reads like your own work, and check that every statement is true.
- Interface words follow `design/app-frame.md`.

## License

Inkstead is licensed under GPL-3.0-or-later with the app store exception in `APP-STORE-EXCEPTION.md`. The sync server is AGPL-3.0-or-later, and the protocol crate in `proto/` is MIT OR Apache-2.0.

Before your first pull request can be merged, you sign the [Contributor License Agreement](CLA.md). You keep the copyright in your work; the agreement lets the maintainer ship it under these licenses and others, while promising it stays available as open source. A check on the pull request explains how to sign: you post one sentence as a comment, once.
