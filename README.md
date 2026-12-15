# Inkstead

Write by hand, link Markdown notes and annotate PDFs in one local folder. Inkstead is an open source notebook for iPad, iPhone and Android phones and tablets.

[Website](https://inkstead.org/) · [Documentation](https://inkstead.org/docs/) · [Platform status](#platform-status) · [Build from source](CONTRIBUTING.md) · [Self-host sync](sync-server/README.md)

**0.1.0 pre-release** · Development is active on Apple and Android. Version 1.0 has no confirmed release date.

## Inside Inkstead

**iPad and iPhone** · Write on ruled paper with the pen tools, then find a notebook in the library.

<p>
  <img src=".github/assets/ipad-notebook.webp" width="72%" alt="iPad notebook with the first law of thermodynamics circled in red and the pen palette open">
  <img src=".github/assets/iphone-library.webp" width="23%" alt="iPhone library with search, recent notes, pinned notes and tags">
</p>

**Android tablet and phone** · Track a thesis chapter by chapter and follow links to related notes.

<p>
  <img src=".github/assets/markdown-tasks-tablet.webp" width="74%" alt="Android tablet showing a Markdown chapter table and checklist beside the library">
  <img src=".github/assets/markdown-phone.webp" width="21%" alt="Android phone showing the same thesis outline with properties, links and a chapter table">
</p>

These screenshots use sample notes from pre-release builds. The interface may change before 1.0.

## What you can do today

- **Write and draw.** Sketch on a whiteboard or a notebook page. Highlight a passage, move strokes with the lasso and organize drawings in layers.
- **Connect notes.** Use Markdown links, backlinks and tags to navigate between ideas. Search across the library.
- **Read and study.** Mark up PDFs, read EPUB books, record audio alongside handwriting and review flashcards with spaced repetition.
- **Keep your files.** Markdown notes stay in `.md` files. Handwritten notebooks use `.ink` folders. PDF annotations live in a separate `.pdf.ink` folder, leaving the original PDF intact.
- **Sync on your own terms.** Work offline or run the [sync server](sync-server/README.md) for end-to-end encrypted sync. See the [operations guide](sync-server/OPERATIONS.md) for deployment and recovery.

## Platform status

| Platform | Status |
| --- | --- |
| iPadOS and iOS | Active development. Apple Silicon Macs use the iPad app through Designed for iPad. |
| Android phones and tablets | Active development. The app has no Google Play services dependency. BOOX, ChromeOS and Huawei devices running HarmonyOS 2–4 are Android targets pending hardware verification. |
| HarmonyOS NEXT | Paused. The separate native implementation remains in the repository. |
| Native desktop apps | Planned after 1.0 under milestone M11. |

**Before 1.0** we are checking compact layouts and device compatibility. Store signing, real-world iCloud testing and beta feedback are still open. See the [release checklist](docs/release/ready-for-1.0.md) and [roadmap](ROADMAP.md).

## Development

The SwiftUI and Jetpack Compose apps share a Rust core through UniFFI. The core handles file formats, ink geometry, Markdown, search and sync.

Start with the [build and contribution guide](CONTRIBUTING.md). The [architecture](ARCHITECTURE.md) explains how the apps fit together. The [product specification](docs/spec/00-overview.md) covers design goals, including work still in progress.

## Support

For help, email [support@inkstead.org](mailto:support@inkstead.org). Follow the [security policy](SECURITY.md) to report a vulnerability privately.

## License

The apps and the core are licensed under GPL-3.0-or-later, with an additional permission for distribution through app stores (see [LICENSE](LICENSE) and [APP-STORE-EXCEPTION.md](APP-STORE-EXCEPTION.md)). The sync server is licensed under AGPL-3.0-or-later.

## Author

Ali Hameed Alhammadi ([@alhammadialihameed](https://github.com/alhammadialihameed))
