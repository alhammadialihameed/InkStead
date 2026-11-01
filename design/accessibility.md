# Accessibility

The rules every screen follows so Inkstead works with VoiceOver (iPad), TalkBack (Android) and the HarmonyOS
screen reader (M9). The full requirements are UI-20 to UI-22 in [the interface spec](../docs/spec/09-interface.md);
this file is the short version for whoever builds a screen.

## Every control

- **A label** that says what it is, in a few words: "Undo", "Pages", "More". Icon-only buttons always need one.
  Text buttons have theirs already.
- **A role**: a button reads as a button, a tab as a tab, a heading as a heading. Selected and on/off state is a
  trait or state (`.isSelected`, `selected`, `stateDescription`), not part of the label.
- **A hint** only where the action isn't obvious from the label ("Rename note" on a title that opens the rename
  field). No "Double-tap to…" in labels; the screen reader says that itself.
- **Decorative icons are hidden**: an icon next to a text, or inside a button that has a label, is not its own
  element (`.accessibilityHidden(true)`, `contentDescription = null`, `accessibilityLevel('no')`; HarmonyOS's
  `InkIcon` is hidden by default).
- A control that does nothing right now (a disclosure arrow on a folder without subfolders) is hidden too, not
  just transparent.
- **Colors have names**: a pen color reads as "Blue", never "#1F5FBF"; a custom color as the closest name in
  the palette (`a11y/ColorNames.kt`, `colorNameKey` in `A11yRules.ets`). iPad's `InkPalette` names the palette's
  own colors; custom colors there still read as their code.

## Touch targets

At least **44 pt** on iPad and iPhone, **48 dp** on Android, **48 vp** on HarmonyOS: each platform's own
minimum. The `hit-target` and `tool-button` tokens carry those values per platform (`$extensions` in
`design/tokens/size.json`), so use the token, not a number. A small visual element (a 24 pt chevron, a swatch)
gets the full target with padding or `contentShape`. In e-ink mode the target is `hit-target-eink` (56).

## Order

The reading order follows the screen in the reading direction, mirrored in Arabic:

- **Library**: sidebar (search, places, folders, tags, sync card, settings), then the toolbar, then the items.
- **Notebook editor**: title bar (back, pages, title, presence, undo, redo, more), the page, then the tool bar or
  tray and its options. The page panel and sheets come after what opened them.
- **Markdown editor**: title bar, the text, the formatting bar, then the info panel.
- **Graph**: its controls (depth, filter, fit), then the nodes.
- **Lock screen**: the title ("Inkstead is locked", a heading), the message, then Unlock.
- **Settings**: the sections in order; every section title is a heading.

Don't fix the order with explicit sort priorities or traversal indexes unless the layout really breaks it; a
layout that reads right is the better fix.

## Text size

- Interface text uses the platform's text styles (Dynamic Type, `sp`, `fp`), never a fixed size. A custom font
  scales with `relativeTo:` (iPad).
- One-line labels may wrap at the accessibility sizes instead of being cut off: on iPad
  `.lineLimit(wrappingAtLargeSizes: 1)`; on Android and HarmonyOS rows grow with their text (`heightIn(min =)`,
  `constraintSize({ minHeight })`), never a fixed height.
- Bars that can't grow (the navigation bar, the tool tray) cap the size of what is in them
  (`.dynamicTypeSize(...)`); the controls in them keep their labels for the screen reader.

## Ink pages

A page is one element:

- **Label**: "Page 2 of 5" ("Page 1" when the notebook has one page).
- **Value / state**: "12 strokes", or "Empty page"; when the core has recognized the handwriting and the page
  hasn't changed since, "12 strokes. Handwriting: …" with the recognized lines as sentences, cut at about 600
  characters.
- The page allows direct touch (`.allowsDirectInteraction` on iPad), so the pen draws with the screen reader on.

## Announcements

Spoken without moving focus, and only when a screen reader is on:

- **Saved**: after an autosave, at most once a minute. Autosave runs after every pause; more would be noise.
- **Locked**: "Notebook locked" (Lock now in a locked notebook), "Encrypted notes locked", and the app lock's
  "Inkstead is locked" when the lock screen comes up (VoiceOver moves into it; TalkBack reads its pane title).
- **Sync**: only trouble and its end: "Sync: offline", "Sync needs attention: …" (with the core's message), and
  "Sync: up to date" after one of those. The Syncing that every edit starts is not announced.

The rules live in one place per platform, with unit tests: `apple/Inkstead/Design/Accessibility.swift`,
`android/app/src/main/java/org/inkstead/app/a11y/Accessibility.kt`, `harmony/entry/src/main/ets/common/A11yRules.ets`
(the rules) and `Accessibility.ets` (speaking them).

## Tests

- **iPad**: `AccessibilityUITests` runs `performAccessibilityAudit` on the library, the notebook editor, a
  Markdown note, the graph, Settings and the lock screen, and the Dynamic Type checks at the largest size.
  `AccessibilityTests` covers the page description and the announcement rules.
- **Android**: `AccessibilityAuditTest` (instrumented) walks the Compose semantics tree of the same screens:
  every pressable node has a name and a touch target of at least 48 dp, also at 200 % font scale. Compose widens
  the touch area of any clickable to 48 dp on its own, so the size check mostly guards against code that takes
  that away. `AccessibilityTest` (unit) covers the rules.
- **HarmonyOS**: `Accessibility.test.ets` (hypium) covers the rules and the 48 vp target. The screen reader itself
  needs a device: the phone and tablet emulators run only in mainland China.
- The audits leave contrast (UI-22) out for now: Settings' grouped-list footers and headers come close to or
  under 4.5:1 and need their own pass.
- By hand, before a release: VoiceOver with the Accessibility Inspector on the iPad simulator, TalkBack on the
  Android emulator, the Screen Reader on a HarmonyOS device.
