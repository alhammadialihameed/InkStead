# Inkstead for iPadOS and iOS

SwiftUI app, one universal target `Inkstead` (iPad and iPhone; on a Mac it runs as "Designed for iPad").
Minimum iPadOS/iOS 18.0. Bundle id `org.inkstead.app`, set once in `project.yml` (placeholder until the store
account exists).

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `project.yml` and is
not committed.

## Layout

```
project.yml              XcodeGen spec: app, unit tests, UI tests, scheme
project.core.yml         merged in when the Rust core is linked (INKSTEAD_CORE=YES)
scripts/link-core.sh     copies the core's XCFramework and Swift bindings into Frameworks/
scripts/generate.sh      runs xcodegen, with or without the core depending on Frameworks/
Inkstead/
  App/                   app entry, picks the iPad or iPhone shell
  Core/                  InkTypes.swift (app-side types and backend protocols), CoreBridge.swift (entry
                         point), CoreAdapter.swift (the only file that uses the generated types),
                         StubCore.swift (in-memory stand-in when the core is not linked)
  Design/                Tokens.swift (generated, do not edit), Theme.swift, the mark
  Editor/                the notebook editor: canvas (UIKit), model, title bar, tool tray, pen box,
                         page panel, paper picker, SVG reader for page previews and icons
  Library/               iPad sidebar, split view, All notes grid, placeholder screens
  Phone/                 iPhone tab bar: Today, Notes, Study, Tasks, Voice
  Settings/              settings sheet and Settings › About
  Resources/             asset catalog with the app icon (from design/logo/app-icon/ios-1024.png)
InksteadTests/           unit tests (stub core, editor model, SVG, colors, geometry, core round trip)
InksteadUITests/         UI tests: smoke test, drawing with a synthesized touch, adding a page
```

## Build and run

You need a Mac with Xcode 16 or newer (iOS 18 SDK) and Homebrew.

1. Install XcodeGen:

   ```sh
   brew install xcodegen
   ```

2. Build the core XCFramework and the Swift bindings, as described in `core/README.md`. This step is optional:
   without it the app builds and shows "not linked" as the core version. The app expects the output in
   `core/target/apple/`:

   ```
   core/target/apple/InksteadFFI.xcframework   static library per platform, with the C header and module.modulemap
   core/target/apple/swift/*.swift             the UniFFI-generated Swift file(s)
   ```

   Then copy it into this folder:

   ```sh
   cd apple
   ./scripts/link-core.sh            # or INKSTEAD_CORE_OUT=/other/path ./scripts/link-core.sh
   ```

3. Generate the Xcode project:

   ```sh
   cd apple
   ./scripts/generate.sh
   ```

   This runs `xcodegen generate` with `INKSTEAD_CORE=YES` when `Frameworks/` holds the core and `NO` otherwise.
   Plain `xcodegen` also works and builds without the core; `INKSTEAD_CORE=YES xcodegen` forces it in.
   Run the script again after linking or removing the core.

4. Open and run:

   ```sh
   open Inkstead.xcodeproj
   ```

   Choose the `Inkstead` scheme and an iPad simulator (for example iPad Pro 11-inch (M4)), then Run (Cmd-R).
   Settings › About (the gear at the bottom of the sidebar) shows the core version. Choose an iPhone simulator to
   see the tab bar. Light and dark follow the system; switch with Features › Toggle Appearance (Shift-Cmd-A) in
   the Simulator.

   For a real device, set your team under Signing & Capabilities, or pass `DEVELOPMENT_TEAM=<id>` to xcodebuild.

## Tests and CI

`Cmd-U` in Xcode runs both test targets. On the command line, and in CI on a macOS runner:

```sh
cd apple
brew install xcodegen
./scripts/link-core.sh        # once the core build is part of CI; skip to build against the stub
./scripts/generate.sh
xcodebuild test \
  -project Inkstead.xcodeproj \
  -scheme Inkstead \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M4),OS=latest' \
  -resultBundlePath build/Inkstead.xcresult
```

Simulator names change between Xcode versions; `xcrun simctl list devices available` lists what the runner has.
Simulator builds need no signing team. To check that the app builds for devices without signing:

```sh
xcodebuild build -project Inkstead.xcodeproj -scheme Inkstead \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

## The notebook editor (M1)

All notes opens a notebook full screen (a new library starts with "First notebook"; the plus button adds
one). The editor follows flow 2 of the prototypes: the 60 pt title bar, the page, the floating tool tray
(iPad) or the pen button that fans out (iPhone), the pen box, the page panel and the paper picker.

- **Input.** Apple Pencil draws; one finger scrolls, two fingers zoom, two- and three-finger taps undo and
  redo, a two-finger double tap fits the page width (PEN-04, PEN-05). Until a pencil has been seen, one
  finger draws and scrolling takes two fingers ("automatic"; the launch argument
  `-pen.fingerDrawing always|never|automatic` overrides it). Every coalesced sample is used, with force,
  altitude and azimuth; predicted touches extend the wet stroke. Pencil double tap and Pencil Pro squeeze
  follow the system preferences (eraser, previous tool or the pen box).
- **Rendering.** Core Graphics and Core Animation, not Metal yet: committed strokes are filled outline
  polygons from the core in one bitmap, extended stroke by stroke; the stroke in progress is a shape layer
  rebuilt from `strokeOutline` on every event. The bitmap is capped at 4096 px on its long side, so very
  deep zoom gets soft. Templates (`blank`, `lined`, `dotted`, `grid`) are drawn from their names with the
  `template-line` token, at the positions pinned in docs/formats/library-format.md § Templates. Outlines
  are filled with the nonzero rule; fingers send pressure and altitude -1 and azimuth NaN (unknown).
- **Saving.** The page is saved 500 ms after the last edit, on page changes, in the background and on
  close, on a background queue. Thumbnails are the core's SVG previews (`pageSvg`), drawn by a small SVG
  reader, on the page color with the template.

To check on a device: latency and smoothness at 120 Hz with Apple Pencil, palm rejection, double tap and
squeeze, and the look of each pen next to the Android app.

## Design tokens

Colors, spacing and radii come from `Inkstead/Design/Tokens.swift`, generated by `python3 tools/tokens/generate.py`
from `design/tokens/`. Never edit it by hand. `Inkstead/Design/TokensAPI.md` lists the names the app relies on.

## The core binding

`Inkstead/Core/CoreBridge.swift` wraps the UniFFI module `InksteadCore`. Everything that uses the core sits behind
`#if canImport(InksteadCore)` in `CoreAdapter.swift`, with the in-memory stub in `StubCore.swift` otherwise. With the core linked, `project.core.yml` adds a framework
target named `InksteadCore` that compiles the generated Swift and links the static XCFramework (whose C module is
`InksteadFFI`), so the module name stays `InksteadCore` whatever the Rust crate is called.

API used, with UniFFI's Swift names: `coreVersion()`, `openLibrary(path:)`, `strokeOutline(style:points:)`,
`builtinTemplates()`; `InkLibrary.listNotebooks()`, `createNotebook(title:)`, `openNotebook(id:)`,
`penPresets()`, `setPenPresets(presets:)`; `InkNotebook.id()`, `title()`, `pages()`, `addPage(at:template:)`,
`movePage(from:to:)`, `duplicatePage(pageId:)`, `deletePage(pageId:)`, `setTemplate(pageId:template:)`,
`setBookmark(pageId:bookmarked:)`, `openPage(pageId:)`, `pageSvg(pageId:)`; `InkPage.summary()`, `strokes()`,
`addStroke(style:points:)`, `eraseStrokesAt(path:radius:)`, `erasePartial(path:radius:)`,
`selectLasso(polygon:)`, `transform(ids:m:)`, `delete(ids:)`, `undo()`, `redo()`, `canUndo()`, `canRedo()`,
`save()`; records `InkPoint`, `StrokeStyle`, `StrokeView`, `Rect`, `PageSummary`, `PenPreset`, `PageChange`,
`Affine`, `NotebookSummary` and the enum `PenTool`. `movePage(from:to:)` is called with the page's final
index as `to`.
