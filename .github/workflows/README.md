# Workflows

| Workflow | Runner | Runs when these change | What |
|---|---|---|---|
| `core.yml` | Linux | `core/` | `cargo fmt --check`, `clippy -D warnings`, `cargo test` |
| `tokens.yml` | Linux | `design/tokens/`, `tools/tokens/`, the generated token files | Generator tests and `generate.py --check` |
| `android.yml` | Linux | `android/`, `core/` | Core `.so` files with cargo-ndk, `assembleDebug`, unit tests |
| `apple.yml` | macOS | `apple/`, `core/` | Core XCFramework, XcodeGen, `xcodebuild test` on an iPad simulator |

Every workflow runs on pull requests and on pushes to `main`, and a newer run on the same branch cancels the older one. Actions are pinned to exact release tags.

## HarmonyOS

There is no GitHub-hosted runner with the HarmonyOS toolchain, and the HarmonyOS emulator does not run on Linux runners. Until we set up a self-hosted runner (the device lab in PLT-10), build `harmony/` locally with DevEco Studio or the Command Line Tools for HarmonyOS, following `harmony/README.md`, before opening a pull request that touches it. The Linux core job still checks the Rust code it shares with the other apps.
