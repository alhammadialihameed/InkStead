<h1 align="center"><img src=".github/assets/icon.png" width="44" alt=""> Inkstead</h1>

<p align="center">
  Handwriting, Markdown and PDFs in one local folder.<br>
  Open source for iPad, iPhone and Android.
</p>

<p align="center">
  <a href="https://inkstead.org/">Website</a> ·
  <a href="https://inkstead.org/docs/">Documentation</a> ·
  <a href="#platform-status">Platforms</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#community">Discord</a> ·
  <a href="#support-inkstead">Donate</a>
</p>

<p align="center"><strong>0.1.0 · Pre-release</strong></p>

## See handwriting on iPad and the iPhone library

![An illustrated biology notebook in the iPad simulator alongside the iPhone library](.github/assets/apple.webp)

<p align="center">The iPad note uses an imported lung illustration. The red heart was drawn by hand in Inkstead.</p>

## Explore Markdown on Android

![The same thesis outline on an Android phone and tablet, with links, a chapter table and tasks](.github/assets/android.webp)

<p align="center">Android phone and tablet · One thesis outline, two layouts</p>

<details>
<summary>See handwritten thermodynamics notes on iPad</summary>

![The first law of thermodynamics on lined paper with the pen palette open](.github/assets/ipad-notebook.webp)

</details>

## From lecture notes to revision

- **Write by hand.** Sketch on a whiteboard, circle a formula or move a diagram with the lasso.
- **Connect ideas.** Link Markdown notes, follow backlinks and search across your library.
- **Study from your notes.** Annotate PDFs, read EPUB books, play back a lecture and review flashcards with spaced repetition.

## Your files stay yours

Open Markdown notes in any text editor. Inkstead saves handwriting in `.ink` folders and keeps PDF annotations alongside the original document. Work offline or [run your own server](sync-server/README.md) for end-to-end encrypted sync.

## Platform status

**In development** · Lumen is the default interface on iOS and iPadOS 18+ and Android 10+ (API 29). Android runs without Google Play services.

**Under review** · Compact layouts, iCloud with real accounts and hardware compatibility. BOOX, ChromeOS and Huawei devices running HarmonyOS 2–4 are Android targets pending hardware verification.

**Paused** · HarmonyOS NEXT

### Inkstead for desktop

Native apps for Mac, Windows and Linux are planned for [M11 after 1.0](ROADMAP.md). For Apple Silicon Macs, the planned first step is the iPad app through Designed for iPad. Mac distribution is unconfirmed.

[Roadmap](ROADMAP.md) · [Release checklist](docs/release/ready-for-1.0.md)

## Build from source

<details>
<summary>Apple, Android and the shared Rust core</summary>

Start with the [build guide](CONTRIBUTING.md). The [architecture overview](ARCHITECTURE.md) explains how SwiftUI and Jetpack Compose use the same Rust core.

</details>

<details>
<summary>Self-hosted sync and recovery</summary>

Read the [server setup guide](sync-server/README.md), [server recovery instructions](sync-server/OPERATIONS.md#recovery) and [guide to opening an encrypted backup](docs/formats/backup-encryption.md#opening-a-backup-without-inkstead).

</details>

## Community

Show us a notebook in `#showcase`, ask a question in `#help` or suggest an improvement in `#feedback`. Use sample notes and keep personal information out of screenshots.

<p align="center">
  <a href="https://discord.gg/ZsU7WfUAjm"><img src=".github/assets/discord.svg" width="246" alt="Join Inkstead on Discord"></a>
</p>

## Support Inkstead

<p align="center">Your contribution helps cover device testing, development and documentation.</p>

<p align="center">
  <a href="https://ko-fi.com/alialhammadi"><img src=".github/assets/ko-fi.svg" width="216" alt="Support on Ko-fi"></a>
  <a href="https://paypal.me/AliAlhammadi"><img src=".github/assets/paypal.svg" width="216" alt="Donate via PayPal"></a>
</p>

<p align="center">Both links support Ali Alhammadi, the developer of Inkstead.</p>

---

[Contact](mailto:support@inkstead.org) · [Report a security issue privately](SECURITY.md) · [GPL-3.0-or-later](LICENSE) · [App Store exception](APP-STORE-EXCEPTION.md) · [Server AGPL-3.0-or-later](sync-server/LICENSE)

Inkstead by [Ali Hameed Alhammadi](https://github.com/alhammadialihameed)
