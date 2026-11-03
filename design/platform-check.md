# Platform check

The release step "UI and UX on every platform checked against design" (November 2026): where the iPad and
iPhone, Android and HarmonyOS apps differed from this folder and from each other, what was made the same, and
what is still open. Motion is a separate step (`motion.md`); timing and curves were left alone here.

How it was checked: the iPad app on the iPad Air 11-inch simulator and the Android app on the Inkstead_Tablet
emulator, both light, English, with before and after screenshots of the same screens; HarmonyOS by reading the
ArkUI code next to the other two (its phone and tablet emulators run only in mainland China) and with its
builds and hypium tests.

## Made the same

| Area | Was | Now |
|---|---|---|
| First launch (UI-15) | No first run on any platform: the app opened straight into an empty library (iPad: a "First notebook"). | The same three calm screens on all three: a welcome with the mark and "Your notes, by pen, in plain files."; "Where should your notes live?" with On this device (selected), In a folder you choose, From another device; for a new library "Sync your notes?" with Set up sync and Later at the same size. The library opens after it; a folder or pairing opens that settings page on top. Shown once per device (`ui.onboarding.completed`), and again from Settings › General › Show the welcome again. |
| Empty states (UI-16) | Three looks: the iPad's system `ContentUnavailableView` (large icon, bold title, line), Android one gray line, HarmonyOS a small icon and body text. The iPad's words were not the spec's ("Pin a note to keep it here.", "Trash is empty", "No tags yet"), and its empty folder sat at the top with three bordered buttons. | One component per platform with the same parts: a 48 line icon in `on-surface-muted`, the spec's sentence in headline type in `on-surface`, an optional muted line, and at most two actions (accent capsule, quiet accent text). The spec's copy everywhere (Recent, Pinned, Tags, Trash, empty library, empty folder, search). An empty folder offers New notebook and Import on all three. E-ink mode leaves the icon out. iPad: `Design/InkEmptyState.swift`; Android: `EmptyState` in `ui/LibraryComponents.kt`; HarmonyOS: `EmptyState` in `components/Overlays.ets`. |
| Settings order (UI-03) | Three orders: the iPad put Sync and devices before the pen and Markdown groups, Android put it between Markdown and the pen, HarmonyOS had no General group, language after the display, and Sync near the end. Encrypted notes and the app lock sat under Sync or Backup. | The spec's order on all three: General (language, the welcome again), Appearance, this device's display, the pen, Markdown and the knowledge features, audio and AI, Study, Sync and devices with the library's place and Backup, Privacy (encrypted notes, app lock, crash reports), About. |
| Settings length | Android showed every pen, Markdown, task, audio and AI option on the first page (about fifteen screens of scrolling). | The pen, Notes and tasks, and Audio, speech and AI open as pages of their own, as on the iPad. No option was removed. |
| Pages in dark theme | The iPad had a switch "Dark pages in dark mode"; Android and HarmonyOS a choice "Pages in dark theme: Paper / Tinted" (`dark-pages.md`). | The iPad has the same choice with the same words. |
| Sidebar | The iPad listed Tasks and, a few rows down, All tasks (the same screen); the iPad and HarmonyOS put Trash before Today, todo.txt and calendar.txt, Android after. | No duplicate; Trash is last on all three (`app-frame.md`). |
| Words | Android and HarmonyOS called the hosted plan "Inkstead Sync". | "Sync Plus", as `app-frame.md` says. |

## Made the same in the follow-up

Each screen here was laid next to its prototype in `design-flows` (flow 7 sync, flow 8 settings, flow 11
onboarding) and changed until the words, the order and the parts were the prototype's on all three platforms.

| Area | Was | Now |
|---|---|---|
| Sync and devices (flow 7) | Two designs: the iPad started with "This is my first device / I use Inkstead on another device", Android and HarmonyOS with "Choose how to sync". Android and HarmonyOS named the hosted way "Sync Plus" (the plan), the iPad "Inkstead Sync". | One design, `sync.md`: "Sync is off", then for a first device "Choose how to sync" with the four ways in the prototype's order and words (Inkstead Sync, Your own cloud, Your own server, Same Wi-Fi only, each with speed and price), the promise "Every option is end-to-end encrypted…" under them, then joining from another device and the recovery code. The hosted way is "Inkstead Sync" everywhere, dimmed with "Under a second · Not available yet" until the service exists; "Sync Plus" stays the plan's name. On the iPad Your own cloud opens in the list to Google Drive, OneDrive and Dropbox, as in the prototype. |
| Sample notebook (Q-UI-14, flow 11) | None: the iPad started a new library with an empty "First notebook", Android and HarmonyOS with nothing. | "Welcome to Inkstead" in the app language, four pages, made by `tools/sample/generate.py` and copied into a new library on this device before the core opens it (never into a picked folder or a joined library). Page 1 is the prototype's page, place for place: the handwritten "Hi, welcome to Inkstead." and its accent underline, the typed lines, "Try it: write your name here" with its arrow and dashed box, and "Three things to know". Pages 2 to 4: plain files, finding it again, an empty page. |
| Settings search (UI-03, flow 8) | Not built. | On all three: the count ("5 results for “dark”"), per result the group above the name, the matched part of the name on the search highlight, "matches “night”" when a synonym found it; names that start with the words first, at most eight; "Nothing found. Try another word, like dark, eraser or face id." on a sunken card (Android and HarmonyOS: fingerprint instead of face id). The row or group a result opens is on the search highlight for two seconds. Synonyms are translated. |
| Pen and audio settings on HarmonyOS | No pen and audio groups. | Pages of their own as on the iPad and Android: the pen (shapes, scribble to erase, the lasso, the ruler, the laser, text boxes, zoom and more) and audio (quality, lead-in, skip, speed), stored on the tablet and used by the editor. |
| Shared libraries in the sidebar | The iPad showed "My library" and "Share library…" under Tags, Android a "Libraries" row at the end, HarmonyOS nothing. | `app-frame.md` gives them a place, the libraries block under Tags, and all three show it there: the open library ("My library" or the shared one's name) and "Share library…". |

## Photographed

The screens above on the iPad Air 11-inch simulator (landscape) and the Android tablet emulator, each in the
dark theme in English, in Arabic (right to left) and at the largest text size: the library with the sample
and the sidebar, the sample's first page, settings search with results and with none, and Sync and devices
with sync off. Arabic found one fault, fixed here: the iPad's "1 result" and "2 results" in Arabic leave out
the number, and the string still passed it first, so the app crashed; the Arabic forms now name their
arguments by position.

## Checked and already the same

- Tokens: all three read `Tokens.swift`, `Tokens.kt` and `Tokens.ets` from `tools/tokens`; the Material type roles on
  Android map to the type scale (`InksteadTheme.kt`), and HarmonyOS uses `TypeSize` and `FontWeights` directly.
- Sheets, dialogs and menus are tinted on Android (`InkWindows`) and HarmonyOS (`SheetStyle`).
- Library tiles, the sync status line in the sidebar footer, the lock screen ("Inkstead is locked", Unlock), the
  voice notes screen ("Say it, and it is written down") and the search field's words match.
- Touch targets use the `hit-target` token (44 pt, 48 dp, 48 vp); new controls here do too, and every new
  screen has headings and labels for VoiceOver, TalkBack and the HarmonyOS screen reader.

## Still open

Against the prototypes, these parts still differ. They are larger than this pass and are listed so the next
one can take them flow by flow.

- **Settings layout** (flow 8): the prototype is a sheet with the fourteen groups in a list on the left
  (General, Appearance, Pen and handwriting, Toolbar, Gestures and keyboard, Markdown, PDF and ePub, Audio and
  AI, Study, Sync and devices, Backup and export, Privacy, Accessibility, About Inkstead), the open group on the
  right and the search results in the left list. The apps keep one scrolling first page with pages of their
  own. The "Follows you" / "This iPad only" label under each setting is not built either.
- **After the welcome** (flow 11): the library's "Your library is ready" card (Open the sample, New notebook,
  "Don't need the sample? Delete it") and Settings › General › "Add the Welcome notebook again" are not built.
- **First run** (flow 11): the prototype's welcome lists three lines under "Your notes, by pen, in plain files."
  (a file you can open without us, works offline, bring your notes) and ends on "Choose how to sync" with Not
  now; the apps show the sentence alone and end on "Sync your notes?" with Set up sync and Later.
- **Library tiles**: the sample notebook's tile is a colored cover on the iPad and an empty page icon on
  Android; the prototype shows the first page with a "Sample" label.
- **Largest text**: the iPad library tile breaks the title inside a word; Android's sidebar cuts long rows
  short ("Share libra…", "On this dev…") where the iPad wraps them, and the notebook title bar on Android
  runs into its own subtitle.
- **Handwriting font**: the sample's handwritten lines use the text box font "caveat" (Naskh in Arabic), as the
  prototype does, but no app bundles Caveat yet: the iPad and HarmonyOS show the system font, Android its casual font.
- **Hand and pen** step of the first run: left out until handedness (UI-06) exists in the apps; the choice
  would have nothing to change yet.
- **Language button** on the welcome: the language is in Settings › General on all three.
- **Settings icon**: a gear on the iPad, the sliders icon on Android and HarmonyOS (`design/icons` has no
  gear yet).
- **HarmonyOS** screens were not seen running (no emulator here); check them on a device.
