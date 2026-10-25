# Inkstead

An open source notes app for pen tablets. Handwriting, Markdown, PDF and EPUB live in one library made of plain files, and everything syncs live between iPad, Android and Huawei tablets.

Inkstead is in the planning stage. There is no usable build yet.

## What it will do

- Handwriting with low latency, layers, shape recognition, rulers and a lasso, in the spirit of Goodnotes and Notability.
- Markdown notes with wikilinks, backlinks, tags and templates. An existing Obsidian vault opens as is.
- Read, highlight and annotate PDF and EPUB files with the pen.
- Audio recordings tied to your ink, voice notes and on-device transcription.
- Flashcards with spaced repetition, quizzes and a study timer.
- Sync across iPad, Android and HarmonyOS for free through your own Google Drive, OneDrive or Dropbox, or live through the hosted Inkstead Sync service or a server you run yourself.
- Open formats in an ordinary folder. Your notes stay readable without Inkstead.

## Platforms

| Platform | Stack |
|---|---|
| iPadOS and iOS | Swift, SwiftUI |
| Android | Kotlin, Jetpack Compose |
| HarmonyOS NEXT | ArkTS, ArkUI |
| Shared core | Rust |

The UI and the ink engine are native on each platform. Storage, Markdown, search, sync and the file formats are shared in the Rust core.

## Docs

- [Architecture](ARCHITECTURE.md)
- [Roadmap](ROADMAP.md)
- [Feature spec](docs/spec/00-overview.md)
- [Open questions](docs/spec/open-questions.md)

## Author

Ali Hameed Alhammadi ([@alhammadialihameed](https://github.com/alhammadialihameed))
