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
  the palette (`InkPalette.name(for:)` on iPad, `a11y/ColorNames.kt`, `colorNameKey` in `A11yRules.ets`), with the
  same weighting for the eye on all three.
- **Menus are actions too**: what a long press offers is also a screen reader action, so nobody needs the long
  press. Library items have Open, Pin or Unpin, Rename, Move to… and Delete (VoiceOver custom actions on iPad,
  `customActions` on Android); tabs have Open beside, Float, Close tab and Close other tabs. ArkUI has no named
  screen reader actions yet, so on HarmonyOS items and tabs say in their description that a long press opens the
  menu, and its entries are read as usual.

## Touch targets

At least **44 pt** on iPad and iPhone, **48 dp** on Android, **48 vp** on HarmonyOS: each platform's own
minimum. The `hit-target` and `tool-button` tokens carry those values per platform (`$extensions` in
`design/tokens/size.json`), so use the token, not a number. A small visual element (a 24 pt chevron, a swatch)
gets the full target with padding or `contentShape`; on HarmonyOS with `.responseRegion(touchArea(w, h))`
(`A11yRules.ets`), with room between neighbors so the areas don't overlap. In e-ink mode the target is
`hit-target-eink` (56).

## Contrast

Text is at least **4.5:1** on what it sits on, large text, icons and control borders at least **3:1**, and text in
the high-contrast themes **7:1** (UI-22, WCAG 2.2 AA). The colors come from the tokens, which meet this:
`tools/tokens/test_contrast.py` checks every text, icon and border pair in all six themes. So:

- Use the tokens' text colors (`on-surface`, `on-surface-muted`, `on-accent-container`…), not system grays. On iPad
  `.inkThemed()` sets `.secondary` and `.tertiary` to `on-surface-muted`, because the system's secondary gray is
  about 3.3:1 on a grouped list in light mode; Form footers and headers then pass on their own. List rows reset
  that, so secondary text in a row is `.foregroundStyle(.inkMuted)`, and a prominent button is
  `.buttonStyle(.inkProminent)` (the accent with an `on-accent` label), not `.borderedProminent`.
- The iPad audit measures what is on screen: text cut off at the edge of a list or under a bar is skipped (and
  logged), since it reads as low contrast there.
- No opacity on text, except on a control that is turned off (WCAG leaves those out).
- Android's Material roles map to the tokens (`InksteadTheme.kt`); a unit test checks the text roles there.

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
- **Large toolbar label** (UI-21 item 3): past 1.5 times the text size a long press on a toolbar button shows its
  name large: the system's Large Content Viewer on iPad (`.largeToolbarLabel`, on the tool tray, the editors'
  title bars and the formatting bar), a tooltip on Android (`LargeToolbarLabel`, on the tray, the title bar
  buttons and the insert group) and a popup on HarmonyOS (the tool tray). Below that size a long press does what it
  did.

## Ink pages

A page is one element:

- **Label**: "Page 2 of 5" ("Page 1" when the notebook has one page).
- **Value / state**: "12 strokes", or "Empty page"; when the core has recognized the handwriting and the page
  hasn't changed since, "12 strokes. Handwriting: …" with the recognized lines as sentences, cut at about 600
  characters.
- The page allows direct touch (`.allowsDirectInteraction` on iPad), so the pen draws with the screen reader on.
- **Actions** on the page: Undo and Redo (iPad and Android), and **Recognize this page** while the page has ink and
  no recognized text. It runs the background recognition for search right away (Vision on iPad, Core Vision Kit on
  HarmonyOS; on Android the core engine once it exists, AUD-12), stores the result next to the page as that does, says
  "Recognizing page…" and then the text, "No handwriting recognized", or that it failed (Android). On Android it is
  also in the page's More menu, for everyone; until the core engine comes Android has no recognizer (its one build
  carries no ML Kit, PLT-03), so `InkPageHandle.canRecognize` is false and both stay hidden. HarmonyOS has no named actions: there it is a
  button under the title bar that shows only while the screen reader is on.
- **Text boxes and images** come after the page as their own elements, in reading order (by line, from the
  leading side): "Text box: …" with the box's text, "Image: …" with its alt text or "Image, no description". Other
  objects stay part of the page. On iPad the page view is an accessibility container, on Android the page's
  `AccessibilityNodeProvider` gives them as virtual views, on HarmonyOS they are invisible elements over the page
  that take no touches.

## Markdown

- The **Headings** rotor on iPad jumps from heading to heading in the source text; the reading view is a web page
  with its own heading navigation.

## Announcements

Spoken without moving focus, and only when a screen reader is on:

- **Saved**: after an autosave, at most once a minute. Autosave runs after every pause; more would be noise.
- **Locked**: "Notebook locked" (Lock now in a locked notebook), "Encrypted notes locked", and the app lock's
  "Inkstead is locked" when the lock screen comes up (VoiceOver moves into it; TalkBack reads its pane title).
- **Tool**: the tool's name when it changes, also from a pen button or a shortcut, not when the editor opens
  (UI-20 item 11), on all three.
- **New content**: "New content from Galaxy Tab" when another device's strokes land on the page on screen, at
  most once per 30 seconds, never per stroke. The name is the device whose change arrived last in sync's device
  list; "New content from another device" when the list doesn't know it. A page restored from version history is
  this device's own change and says nothing.

Both can be turned off in Settings › Accessibility (`a11y.announceToolChanges`, `a11y.announceRemoteChanges`,
on by default, synced like Reduce motion).
- **Sync**: only trouble and its end: "Sync: offline", "Sync needs attention: …" (with the core's message), and
  "Sync: up to date" after one of those. The Syncing that every edit starts is not announced.

The rules live in one place per platform, with unit tests: `apple/Inkstead/Design/Accessibility.swift`,
`android/app/src/main/java/org/inkstead/app/a11y/Accessibility.kt`, `harmony/entry/src/main/ets/common/A11yRules.ets`
(the rules) and `Accessibility.ets` (speaking them).

## Tests

- **iPad**: `AccessibilityUITests` runs `performAccessibilityAudit` on the library, the notebook editor, a
  Markdown note, the graph, Settings and the lock screen, contrast included, and the Dynamic Type checks at the
  largest size. `AccessibilityTests` covers the page description, the page's objects, the heading rotor and the
  announcement rules.
- **Android**: `AccessibilityAuditTest` (instrumented) walks the Compose semantics tree of the same screens:
  every pressable node has a name and a touch target of at least 48 dp, also at 200 % font scale. Compose widens
  the touch area of any clickable to 48 dp on its own, so the size check mostly guards against code that takes
  that away. Menus are audited too, and a case checks "Recognize this page" as the page's action and in the
  More menu. `AccessibilityTest` (unit) covers the rules, the item actions, the page's objects and the contrast
  of the Material text roles.
- **HarmonyOS**: `Accessibility.test.ets` (hypium) covers the rules, the page's objects and the 48 vp target. The screen reader itself
  needs a device: the phone and tablet emulators run only in mainland China.
- **Tokens**: `tools/tokens/test_contrast.py` checks the contrast of every token pair (UI-22).
- By hand, before a release: VoiceOver with the Accessibility Inspector on the iPad simulator, TalkBack on the
  Android emulator, the Screen Reader on a HarmonyOS device.
