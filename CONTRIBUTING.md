# Contributing

## Start here

| What you want to do | Where to start |
| --- | --- |
| Ask a question | Browse the [guides](https://inkstead.org/docs/) or ask in [Discord](https://discord.gg/ZsU7WfUAjm). |
| Report a bug | [Search existing issues](https://github.com/alhammadialihameed/InkStead/issues) first. Include the version, platform, steps, expected result and actual result. |
| Suggest a feature | Check the [roadmap](ROADMAP.md) and describe the problem in a [new issue](https://github.com/alhammadialihameed/InkStead/issues/new/choose). |
| Report a possible vulnerability | Follow the [private reporting instructions](SECURITY.md). Keep details out of issues, pull requests and Discord. |

## Your first pull request

1. Pick a small change. For a larger proposal, discuss the scope in an issue before writing code.
2. Fork the repository, clone your fork and create a branch from the latest upstream `main`.
3. Make one focused change. Add a regression test for a bug fix. For a documentation change, check the links and rendered Markdown.
4. Review the [contribution requirements](#contribution-requirements) before committing. Inspect the files and commit author information that will become public.
5. Push your branch to your fork and open a pull request against `alhammadialihameed/InkStead` on `main`. Link the issue, describe the change and list the checks you ran, including any gaps.

Use fictional notes and sample accounts. Keep credentials, signing files, local paths, private correspondence, real user content and raw diagnostics out of commits and attachments. Inspect screenshots and their metadata before sharing.

## Layout

| Folder | What | Language |
|---|---|---|
| `core/` | Shared core: library, formats, sync | Rust |
| `apple/` | iPadOS and iOS app | Swift, SwiftUI |
| `android/` | Android app | Kotlin, Jetpack Compose |
| `proto/` | Sync protocol | Protobuf, Rust |
| `sync-server/` | [Self-hosted sync server](sync-server/README.md) | Rust |
| `harmony/` | HarmonyOS NEXT app (paused) | ArkTS, ArkUI |
| `design/` | Design tokens, icons, prototypes | JSON, CSS |
| `tools/` | Generators and scripts | Python |
| `docs/` | Spec and file formats | Markdown |

See the [architecture overview](ARCHITECTURE.md) for the boundary between native clients and the shared Rust core.

## Building

Start each command block at the repository root. Run the checks for the components you changed.

### Rust core

Install Rust with [rustup](https://rustup.rs). The [toolchain file](core/rust-toolchain.toml) pins the version.

```sh
cd core
cargo fmt --all --check
cargo clippy --workspace --all-targets -- -D warnings
CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 RUST_TEST_THREADS=1 cargo test --workspace --no-fail-fast
```

Run `cargo audit` from `core/` for dependency or security changes. See the [core guide](core/README.md) and [sync server guide](sync-server/README.md) for component-specific instructions.

### Apple

Use macOS, Xcode 16 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
core/scripts/build-apple.sh      # core XCFramework and Swift bindings
apple/scripts/link-core.sh       # copies them into apple/Frameworks
apple/scripts/generate.sh        # writes apple/Inkstead.xcodeproj
```

Run `apple/scripts/touch-replay.sh` from the repository root to check recorded touch sequences. Open the generated project in Xcode and run the Inkstead tests on an iPad simulator. See the [Apple guide](apple/README.md).

### Android

Use JDK 17, Android SDK 36, the NDK and [cargo-ndk](https://github.com/bbqsrc/cargo-ndk).

```sh
android/scripts/build-core.sh    # core .so files and Kotlin bindings
cd android && ./gradlew --no-daemon assembleDebug lintDebug testDebugUnitTest
```

For changes to reflective adapters or `proguard-rules.pro`, also check that R8 preserves classes loaded with `Class.forName`. Use the debug key for this local check.

```sh
cd android
./gradlew --no-daemon assembleRelease -Pinkstead.signReleaseWithDebugKey=true
```

See the [Android guide](android/README.md).

Android targets phones, tablets, BOOX, ChromeOS and Huawei devices running HarmonyOS 2–4. Keep the build independent of Google Play services and Firebase. The separate HarmonyOS NEXT app is paused.

Build the core before testing app behavior. A stub build cannot validate the integration.

### Design tokens

Edit `design/tokens/*.json`, never the generated `Tokens.swift`, `Tokens.kt` or `Tokens.ets`. Then run:

```sh
python3 tools/tokens/generate.py
python3 tools/tokens/generate.py --check
```

Commit all generated outputs with the token sources, including the outputs for paused platforms.

## Pull requests

- Keep a pull request to one change. Refactors go in their own pull request.
- Run the relevant checks locally and include the results in your pull request. [Workflows](.github/workflows/README.md) run manually.
- Describe coverage on Apple and Android. Keep shared behavior in the core. HarmonyOS NEXT is paused.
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

## Contribution requirements

- **Every commit** needs a [Developer Certificate of Origin](https://developercertificate.org/) sign-off. Read the certificate first. If you can make that declaration, use `git commit -s` to add your `Signed-off-by` line. The name and email on that line are public.
- **Once per contributor**, read the [Contributor License Agreement](CLA.md). If you agree, post the [exact statement](CLA.md#6-how-you-agree) as a comment on your first pull request. The maintainer checks it manually. A commit sign-off and CLA acceptance are separate steps.

## Source licenses

Start each new source file with `SPDX-License-Identifier:` and the identifier below, using the language's comment syntax.

| Location | SPDX identifier |
| --- | --- |
| Apps and shared core | [GPL-3.0-or-later](LICENSE) with the [app store permission](APP-STORE-EXCEPTION.md) |
| `sync-server/` | [AGPL-3.0-or-later](sync-server/LICENSE) |
| `proto/` | [MIT OR Apache-2.0](proto/Cargo.toml) |
