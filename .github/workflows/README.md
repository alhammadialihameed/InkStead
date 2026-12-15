# Workflows

| Workflow | Runner | Covers | What |
|---|---|---|---|
| `core.yml` | Linux | `core/` | `cargo fmt --check`, `clippy -D warnings`, `cargo test` |
| `tokens.yml` | Linux | `design/tokens/`, `tools/tokens/`, the generated token files | Generator tests and `generate.py --check` |
| `android.yml` | Linux | `android/`, `core/` | Core `.so` files with cargo-ndk, `assembleDebug`, unit tests |
| `apple.yml` | macOS | `apple/`, `core/` | Core XCFramework, XcodeGen, `xcodebuild test` on an iPad simulator |
| `design-rules.yml` | Linux | Design checks | Interface rules and platform wording |
| `cla.yml` | Linux | Contributor agreement | The job requires a pull request or comment event and is inactive under manual dispatch. |

All six workflows currently use manual dispatch. Run the relevant checks locally and include the results in your pull request. See [Contributing](../../CONTRIBUTING.md).

The maintainer checks [CLA acceptance](../../CLA.md#6-how-you-agree) on the pull request. A manual run of the CLA workflow skips the signing job.

The Apple workflow can publish screenshots and the Android workflow uploads test reports. Review the inputs and expected outputs for private data before starting either workflow.

HarmonyOS NEXT is paused. Token changes still include all generated files.
