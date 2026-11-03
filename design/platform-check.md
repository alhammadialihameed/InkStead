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

## Checked and already the same

- Tokens: all three read `Tokens.swift`, `Tokens.kt` and `Tokens.ets` from `tools/tokens`; the Material type roles on
  Android map to the type scale (`InksteadTheme.kt`), and HarmonyOS uses `TypeSize` and `FontWeights` directly.
- Sheets, dialogs and menus are tinted on Android (`InkWindows`) and HarmonyOS (`SheetStyle`).
- Library tiles, the sync status line in the sidebar footer, the lock screen ("Inkstead is locked", Unlock), the
  voice notes screen ("Say it, and it is written down") and the search field's words match.
- Touch targets use the `hit-target` token (44 pt, 48 dp, 48 vp); new controls here do too, and every new
  screen has headings and labels for VoiceOver, TalkBack and the HarmonyOS screen reader.

## Still open

- **Sync and devices**: the iPad starts with "This is my first device / I use Inkstead on another device";
  Android and HarmonyOS start with "Choose how to sync" and a list of methods. Same features, two designs; one
  of them should become the design for all three (flow 7).
- **Sample notebook** "Welcome to Inkstead" (Q-UI-14): not made yet. The iPad still starts a new library with
  an empty "First notebook"; Android and HarmonyOS start empty.
- **Hand and pen** step of the first run: left out until handedness (UI-06) exists in the apps; the choice
  would have nothing to change yet.
- **Language button** on the welcome: the language is in Settings › General on all three.
- **Settings search** (UI-03 item 3) and the "follows you / this device only" label per setting: not built on
  any platform.
- **HarmonyOS settings** have no pen and audio groups (the iPad and Android have them).
- **Shared libraries in the sidebar**: the iPad shows "My library" and "Share library…" under Tags, Android a
  "Libraries" row at the end. `app-frame.md` has no place for them yet.
- **Settings icon**: a gear on the iPad, the sliders icon on Android and HarmonyOS (`design/icons` has no
  gear yet).
- **Dark mode, Arabic and large text** were not photographed in this pass; the components above take their
  colors from the tokens and mirror like the screens around them.
- **HarmonyOS** screens were not seen running (no emulator here); check them on a device.
