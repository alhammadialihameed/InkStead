# Native controls: what can be colored

Issue #235. For each platform's native controls: which parts take a color, in which states, through which API,
and what stays a system color. Then, where full color needs a custom style, what native behaviour that style
gives up. Facts only; whether we keep native controls or draw our own is the next ticket's decision.

Versions checked (18 November 2026):

- **iOS and iPadOS**: SwiftUI as documented on developer.apple.com, plus the iOS 27.2 SDK's
  `SwiftUI.swiftinterface` in Xcode on this Mac (what exists and from which iOS version). The app's deployment
  target is iOS 18 (`apple/project.yml`), so iOS 26 APIs need an availability check.
- **Android**: `androidx.compose.material3` **1.4.0**, the current stable (1.5.0 is at rc01) [G0]. The app takes
  material3 from Compose BOM 2026.06.01. Source read at the 1.4.0 release commit `5113b82a` (linked from the 1.4.0
  release notes). Newer code on `androidx-main` (an inset focus ring and a draggable thumb on `Switch`) is not in 1.4.0.
- **HarmonyOS**: ArkUI reference in the OpenHarmony docs (`master`), which the HarmonyOS reference on
  developer.huawei.com mirrors page for page (`/consumer/en/doc/harmonyos-references/<same file name>`); the Huawei
  site renders client-side and could not be read by tool, so every HarmonyOS fact below is cited to the OpenHarmony
  page. The app's `compatibleSdkVersion` is 5.0.0(12), so anything marked 13+ or later needs a version check.

How the tables read:

- **Yes: `api`** — a public API colors that part in that state.
- **Same as rest** — the part takes one color for all states; the state shows as something else (size, ripple,
  dimming).
- **System** — no public API; the system color is named where a source names it.
- **Doc**, **SDK**, **Src**, **Measured**, **Not confirmed** say where a fact comes from when it is not a plain API.

A note that holds on every platform: a color parameter can always be bound to state (`isOn ? a : b`), so "one
color for both states" can still differ by state when we pass a different value. The tables list what the control
itself exposes.

---

## iOS and iPadOS (SwiftUI)

The general rule: SwiftUI controls take **one** app color, `.tint(_:)`, "to override the default accent color
for this view"; "some controls adapt to the tint color differently based on their style, the current platform,
and the surrounding context" [A3]. Where SwiftUI gives no API, the UIKit control behind it often has one
(`UISwitch.thumbTintColor`, `UISlider.maximumTrackTintColor`, `UISegmentedControl.selectedSegmentTintColor`);
those are reachable by wrapping the UIKit control in `UIViewRepresentable`, or (not documented as supported) by
`UIKit.appearance()` proxies that happen to reach SwiftUI's backing views.

Only `ToggleStyle`, `ButtonStyle`, `PrimitiveButtonStyle`, `MenuStyle`, `ProgressViewStyle` and `LabelStyle` are
public protocols with a plain `makeBody` to implement. `Slider` and `Stepper` have no style protocol at all, and
`PickerStyle`, `TabViewStyle` and `TextFieldStyle` only have underscored requirements (`_makeView`, `_body`), so a
custom segmented control, slider, stepper, tab bar or text field look means a new control, not a style [A6].

### Switch (`Toggle`, `.toggleStyle(.switch)`)

| Part | Off | On | Pressed | Disabled | Focused |
|---|---|---|---|---|---|
| Track | **System.** No API in SwiftUI [A1][A2][A6] or UIKit (`UISwitch` lists only `onTintColor` and `thumbTintColor`) [A5]. Apple does not name the color. **Measured** 1.27:1 light, 1.56:1 dark on our surfaces; that is exactly `systemFill` (#787880 at 20% light, 36% dark) [A26] over `surface-raised` (1.27 on #ffffff, 1.56 on #1b2223), so the off track is very likely `systemFill`. | Yes: `.tint(_:)` [A3]. The old `SwitchToggleStyle(tint:)` is deprecated with "Use View/tint instead" [A6]. UIKit: `onTintColor` [A5]. | Same as rest (system press animation) | System dimming; no API | System focus ring; no API |
| Knob (thumb) | **System** (white) in SwiftUI; no API [A6]. UIKit only: `UISwitch.thumbTintColor`, one color for both states [A5]. | Same | Same | System | — |
| Label | Yes: the label is any view, `.foregroundStyle` etc. | Same | — | System dimming | — |

HIG: "Change the default color of a switch only if necessary … Be sure to use a color that provides enough
contrast with the uncolored appearance to be perceptible" [A4], and switches belong in list rows on iOS [A4].

**Known example confirmed:** in SwiftUI the switch takes a tint for the on track only. The off track has no API on
either SwiftUI or UIKit. The knob has no SwiftUI API, but the UIKit `UISwitch` does take `thumbTintColor`.

### Buttons

| Style | Part | Rest | Pressed | Disabled | Focused / hover |
|---|---|---|---|---|---|
| `.borderedProminent` [A9] | Fill | Yes: `.tint` [A3] | System (darkens) | System | System |
| | Label | Yes: `.foregroundStyle` (our `InkProminentButtonStyle` does this) | System | System | — |
| | Shape | Yes: `.buttonBorderShape(_:)`, "affects buttons of the bordered and borderedProminent styles" [A12] | — | — | — |
| `.bordered` [A9] | Fill | Tint-derived tinted fill; no separate fill API (Not confirmed beyond [A3]'s "adapt differently based on their style") | System | System | System |
| | Label | Yes: `.tint` / `.foregroundStyle` | System | System | — |
| | Edge | No border drawn; no API | — | — | — |
| `.plain` / `.borderless` | Label | Yes: `.tint` / `.foregroundStyle` | System (fades) | System | System |
| `.glass` (iOS 26+) [A10] | Glass | Yes: `.buttonStyle(.glass(.regular.tint(c)))` (iOS 26.0 in the SDK; the matching `GlassButtonStyle(_ glass:)` initializer is 26.1) [A6][A11] | System (glass reacts) | System | System |
| | Label | Yes: `.foregroundStyle` | — | — | — |
| `.glassProminent` (iOS 26+) [A10] | Glass fill | Yes: `.tint` (HIG: "the system applies the app accent color to the background in prominent buttons") [A14] | System | System | System |

On iOS 18 the glass styles do not exist; `.borderedProminent` and `.bordered` draw the pre-26 look [A6][A10].

### Segmented control (`Picker` with `.pickerStyle(.segmented)`)

| Part | Rest | Selected | Pressed | Disabled |
|---|---|---|---|---|
| Selected segment fill | — | **System** in SwiftUI: no API; `.tint` is not documented to reach it [A6]. UIKit: `selectedSegmentTintColor` [A15] | System | System |
| Segment titles | **System** in SwiftUI. UIKit: `setTitleTextAttributes(_:for:)` per `UIControl.State` (normal, selected, highlighted, disabled) [A15] | UIKit only | UIKit only | UIKit only |
| Background, dividers | UIKit only: `setBackgroundImage(_:for:barMetrics:)`, `setDividerImage(…)` (images, not colors) [A15] | | | |

No public `PickerStyle` to implement [A6].

### Slider

| Part | Rest | Dragging | Disabled |
|---|---|---|---|
| Filled (minimum) track | `.tint` (Not confirmed by the SwiftUI page; HIG: "the portion of track between the minimum value and the thumb fills with color" [A17]). UIKit: `minimumTrackTintColor` [A16] | Same | System |
| Unfilled (maximum) track | **System** in SwiftUI. UIKit: `maximumTrackTintColor` [A16] | Same | System |
| Thumb | **System** in SwiftUI; can be hidden on iOS 26 with `sliderThumbVisibility(_:)` [A6]. UIKit: `thumbTintColor`, `setThumbImage(_:for:)` per state [A16] | UIKit per state | UIKit per state |

HIG allows it: "You can adjust a slider's appearance — including track color, thumb image and tint color" [A17].
SwiftUI has no `SliderStyle` [A6].

### Checkbox

None on iOS. `CheckboxToggleStyle` lists macOS only, no iOS or iPadOS [A18]. An iOS checkbox is a custom
`ToggleStyle` (Apple's own example draws one from a `Button`) [A2].

### Tab bar (`TabView`)

| Part | Rest (unselected) | Selected | Notes |
|---|---|---|---|
| Item icon + title | **System** in SwiftUI; on iOS 26 "symbols and text on these elements follow a monochromatic color scheme, becoming darker when the underlying content is light" [A14]. UIKit: `UITabBar.unselectedItemTintColor`, `UITabBarItemStateAppearance.iconColor` / `titleTextAttributes` [A20] | `.tint` | Not confirmed whether the UIKit appearance colors still apply under iOS 26's floating glass bar |
| Bar background | iOS 26: Liquid Glass, "items rest on a Liquid Glass background" [A19]; iOS 18: `.toolbarBackground(_:for: .tabBar)` | | HIG: "prefer a monochromatic appearance for tab bars" when content is colorful [A14] |

### Text field (`TextField`)

| Part | Rest | Focused (editing) | Disabled |
|---|---|---|---|
| Text | Yes: `.foregroundStyle` | Same | System |
| Placeholder (prompt) | System placeholder color; `ShapeStyle.placeholder` (iOS 17) lets *other* views use it [A6]. Styling the `prompt` `Text` with a color is Not confirmed by docs | — | System |
| Cursor and selection | `.tint` (UIKit: a view's `tintColor` [A22]; that `.tint` reaches SwiftUI's caret is Not confirmed by docs) | Same | — |
| Border / fill | `.roundedBorder` style draws a system border; no color API; `TextFieldStyle` cannot be implemented publicly [A6] | System | System |

### Progress, stepper, menu, search

| Control | Colorable | System |
|---|---|---|
| `ProgressView` linear [A23] | Fill: `.tint` (`LinearProgressViewStyle(tint:)` deprecated with "Use View/tint") [A6]. UIKit: `progressTintColor`, `trackTintColor` [A23] | Track in SwiftUI. Custom `ProgressViewStyle` is public |
| `ProgressView` circular | `.tint` on the spinner (our `LockScreen.swift` does this) | — |
| `Stepper` | Nothing in SwiftUI; UIKit only images (`setIncrementImage`, `setBackgroundImage`, per state) [A24] | Background, symbols, divider. No `StepperStyle` [A6] |
| `Menu` / `Picker(.menu)` | Label: `.tint` / `.foregroundStyle`; custom `MenuStyle` is public [A32] | Popup menu rows and background |
| `.searchable` field [A31] | Cursor via `.tint` (Not confirmed) | Field fill, magnifier, placeholder |

### What a custom SwiftUI style gives up

| Custom style | Kept | Lost or to rebuild |
|---|---|---|
| `ButtonStyle` | Button semantics and "the standard button interaction behavior defined for each platform" [A7]; `configuration.isPressed` and `role` | The system press look (HIG: "Always include a press state for a custom button" [A13]); Liquid Glass (add `.glassEffect(_:in:)` [A11] by hand); `buttonBorderShape` and the bordered look [A12]; system disabled and focus look; iPad pointer hover is the generic `.automatic` effect at best [A28] (what it resolves to for a custom style is Not confirmed) |
| `PrimitiveButtonStyle` | Nothing of the interaction: it "applies custom interaction behavior" [A8], so the style must call `configuration.trigger()` | As above, plus the gesture. (Our `InkProminentButtonStyle` avoids this by returning `Button(configuration).buttonStyle(.borderedProminent)`, so it stays native.) |
| `ToggleStyle` | The `isOn` binding and the label [A2] | The whole control: the style must "return a view that has the appearance and behavior of a toggle" [A2]. Built from a `Button`, it gets button traits; the toggle trait (`.isToggle`, iOS 17 [A25]) and the on/off value must be added by hand. The switch's drag on the knob, its press animation, haptic, iOS 26 glass knob and the system "On/Off Labels" glyphs are drawn by the system switch and are not available to a custom view (Not confirmed in docs, beyond [A2] saying the custom style supplies all behaviour). Reduce Motion and Increase Contrast become our job [A30]. |
| Slider, segmented, stepper, tab bar, text field | No style protocol to implement [A6] | A replacement control: all gestures, VoiceOver adjustable action, Dynamic Type, keyboard and pointer focus, Liquid Glass |

---

## Android (Jetpack Compose Material 3, 1.4.0)

Compose Material 3 exposes almost every part as a parameter. Two rules hold across controls:

- **Color slots are per enabled/disabled and checked/unchecked only.** None of the `*Colors` classes has a
  pressed, hovered or focused color. Those states are drawn as a **ripple state layer**, colored from the
  content color, which can be changed for a subtree with `LocalRippleConfiguration provides
  RippleConfiguration(color, rippleAlpha)` [G13]. The M3 token files do define pressed/hover/focus colors for the
  switch handle (for example `SelectedPressedHandleColor = PrimaryContainer`), but `SwitchColors` has no slot for
  them in 1.4.0 [G1][G2].
- **Defaults come from `MaterialTheme.colorScheme`**, so a role mapping (ours is `toColorScheme()` in
  `InksteadTheme.kt`) colors every control without per-call colors.

### Switch (`Switch`, `SwitchDefaults.colors(…)`) [G1]

| Part | Off | On | Pressed | Disabled off / on | Focused |
|---|---|---|---|---|---|
| Track | `uncheckedTrackColor` (default `surfaceContainerHighest`) | `checkedTrackColor` (`primary`) | Same as rest | `disabledUncheckedTrackColor` / `disabledCheckedTrackColor` | Ripple focus layer |
| Track edge | `uncheckedBorderColor` (`outline`) | `checkedBorderColor` (transparent) | Same | `disabledUncheckedBorderColor` / `disabledCheckedBorderColor` | — |
| Thumb | `uncheckedThumbColor` (`outline`) | `checkedThumbColor` (`onPrimary`) | Same color; the thumb grows (`PressedHandleWidth`) | `disabledUncheckedThumbColor` / `disabledCheckedThumbColor` | — |
| Thumb icon | `uncheckedIconColor` (via `thumbContent`) | `checkedIconColor` | Same | `disabled…IconColor` | — |
| State layer | Ripple around the thumb; color via `RippleConfiguration` [G13] | | | | |

16 color slots: every part, both states, enabled and disabled.

### Buttons (`ButtonColors`: container, content, disabled container, disabled content) [G3]

| Style | Fill | Label / icon | Edge | Pressed / hover / focus |
|---|---|---|---|---|
| `Button` (filled) | `buttonColors(containerColor)` | `contentColor` | `border` parameter | Ripple in content color; elevation change |
| `FilledTonalButton` | `filledTonalButtonColors(…)` | same | `border` | Ripple |
| `ElevatedButton` | `elevatedButtonColors(…)` | same | `border` | Ripple + elevation |
| `OutlinedButton` | `outlinedButtonColors(containerColor)` | same | `border = BorderStroke(…)`; default `ButtonDefaults.outlinedButtonBorder(enabled)` | Ripple |
| `TextButton` | `textButtonColors(…)` | same | `border` | Ripple |

Disabled: `disabledContainerColor`, `disabledContentColor` on every style. Shape: `shape` parameter.

### Segmented control (`SingleChoiceSegmentedButtonRow` + `SegmentedButton`) [G6]

`SegmentedButtonColors` has 12 slots: `active`/`inactive` × `Container`/`Content`/`Border`, each also
`disabled…`. The selected checkmark follows `activeContentColor`, and the `icon` slot can replace it. Pressed and
focus: ripple. Semantics: each segment is `Role.RadioButton`.

### Slider [G5]

| Part | Rest | Dragging | Disabled |
|---|---|---|---|
| Thumb | `thumbColor` | Same (thumb narrows) | `disabledThumbColor` |
| Active track | `activeTrackColor` | Same | `disabledActiveTrackColor` |
| Inactive track | `inactiveTrackColor` | Same | `disabledInactiveTrackColor` |
| Ticks | `activeTickColor`, `inactiveTickColor` | Same | `disabled…TickColor` |

The `thumb` and `track` parameters take composables (`SliderDefaults.Thumb`, `SliderDefaults.Track`), so the
thumb and track can be redrawn while `Slider` keeps its gestures and semantics.

### Checkbox [G4]

`CheckboxColors`: `checkedCheckmarkColor`, `uncheckedCheckmarkColor`, `checkedBoxColor`, `uncheckedBoxColor`,
`checkedBorderColor`, `uncheckedBorderColor`, and disabled box and border colors including indeterminate (12
slots). Pressed and focus: ripple. `Role.Checkbox`, minimum touch target.

### Tabs and navigation bar [G7][G8]

| Part | Unselected | Selected | Notes |
|---|---|---|---|
| Tab label and icon | `Tab(unselectedContentColor)` | `selectedContentColor` (also the ripple color) | `Role.Tab` |
| Tab row background | `PrimaryTabRow(containerColor)` / `SecondaryTabRow` | | |
| Indicator | — | `TabRowDefaults.PrimaryIndicator(color)` / `SecondaryIndicator(color)`, or any composable in `indicator` | |
| Divider | `divider` slot (`HorizontalDivider(color)`) | | |
| Nav bar item | `NavigationBarItemColors.unselectedIconColor`, `unselectedTextColor` | `selectedIconColor`, `selectedTextColor`, `selectedIndicatorColor` (the pill) | `disabledIconColor`, `disabledTextColor`; bar `containerColor` |

### Text field (`TextFieldColors`) [G9]

Each of these comes in `focused`, `unfocused`, `disabled` and `error` versions: text, container, indicator (the
underline of `TextField`, the outline of `OutlinedTextField`), leading icon, trailing icon, label, placeholder,
supporting text, prefix, suffix (44 colors). Plus `cursorColor`, `errorCursorColor` and `textSelectionColors`
(handles and highlight). Every part, every state.

### Progress, stepper, menu, search

| Control | Colorable |
|---|---|
| `LinearProgressIndicator` / `CircularProgressIndicator` [G10] | `color` (indicator), `trackColor`, `gapSize`; stop indicator drawn by a lambda |
| Stepper | No Material 3 component |
| `DropdownMenu` / `ExposedDropdownMenuBox` [G12] | `containerColor`, `border`; `MenuItemColors`: text, leading and trailing icon, each with disabled |
| `SearchBar` [G11] | `SearchBarColors`: `containerColor`, `dividerColor`, and a full `TextFieldColors` for the input |

### What a custom Compose control gives up

Recoloring needs no custom control on Android. A control drawn from scratch would lose what `Switch` builds in:
`Modifier.toggleable(role = Role.Switch)` (TalkBack role and state), `minimumInteractiveComponentSize()` (48 dp
target), the ripple state layer for press, hover and focus, and the thumb's press animation [G1]. The same parts
(`Role.Checkbox`, `Role.Tab`, `Role.RadioButton`, `Role.Button`, ripple) are built into Checkbox, Tab, Segmented
button and Button [G3][G4][G6][G7].

---

## HarmonyOS (ArkUI, API 12+)

ArkUI also exposes most parts as attributes. Two universal tools apply to every component:

- **`stateStyles({ normal, pressed, disabled, focused, clicked, selected })`** sets attributes such as
  `backgroundColor` per state [H14]. It styles the component's box, not inner parts like a switch track. The
  Button page notes: "When the polymorphic style is used to set the pressed state, set **stateEffect** to
  **false** to avoid conflicts" [H2].
- **`focusBox({ strokeColor, strokeWidth, margin })`** (API 12) colors the keyboard focus frame [H15].

`contentModifier` (API 12) replaces the drawing of Button, Checkbox, Toggle, Radio, Slider, Progress and a few
others with a builder [H13].

### Switch (`Toggle({ type: ToggleType.Switch })`) [H1]

| Part | Off | On | Pressed | Disabled | Focused |
|---|---|---|---|---|---|
| Track | Yes: `switchStyle({ unselectedColor })`, API 12. Default `0x337F7F7F` in both modes (API 20+ with the color-mode optimisation: 10% black light, 10% white dark). The English page says "when … disabled"; the Chinese source says "关闭状态的背景颜色" (background color in the **off** state) [H1][H1zh] | Yes: `selectedColor` (default `sys.color.ohos_id_color_emphasize`) | No attribute (Not confirmed what the system draws) | No attribute; `stateStyles.disabled` styles the box only | `focusBox` |
| Knob | Yes: `switchPointColor` (API 8) or `switchStyle({ pointColor })` (API 12). One color for both states; default `sys.color.ohos_id_color_foreground_contrary` | Same | — | — | — |
| Knob size, track radius | `switchStyle({ pointRadius, trackBorderRadius })` | | | | |

**Known example corrected:** both parts we thought were missing exist. `switchPointColor` (or
`switchStyle.pointColor`) colors the knob, and `switchStyle.unselectedColor` colors the off track. The default off
track (20% gray) measures 1.24 to 1.29:1 on our four surfaces, and the default white knob on dark `accent`
(#5cc8d6) is 1.96:1, as the ticket says.

### Buttons (`Button`) [H2]

| Part | Rest | Pressed | Disabled | Focused |
|---|---|---|---|---|
| Fill | `backgroundColor` (universal) | `stateEffect` (system pressed effect, default on) or `stateStyles.pressed` | `stateStyles.disabled` | `focusBox` |
| Label | `fontColor`, `labelStyle` (font, lines) | `stateStyles` | `stateStyles` | — |
| Edge | `border` / `borderColor` (universal) | `stateStyles` | `stateStyles` | — |
| Style preset | `buttonStyle(ButtonStyleMode.NORMAL / EMPHASIZED / TEXTUAL)` (API 11), `role(ButtonRole.ERROR)` (API 12): "The system automatically adjusts the button background color and text color … The actual displayed effect will be determined by the last setting" [H2] | | | |

### Segmented control (`SegmentButton`, advanced component) [H16]

`SegmentButtonOptions`: `fontColor`, `selectedFontColor`, `backgroundColor`, `selectedBackgroundColor`,
`backgroundBlurStyle` (and image fill colors). Pressed, disabled and focus colors: no options (Not confirmed what
the component draws).

### Slider [H4]

| Part | Rest | Dragging | Disabled |
|---|---|---|---|
| Thumb | `blockColor` (default `foreground_contrary`), `blockBorderColor`, `blockStyle` (shape or image) | Same | Not confirmed |
| Filled track | `selectedColor` (`emphasize`; gradient from API 18) | Same | |
| Unfilled track | `trackColor` (`component_normal`; gradient API 12) | Same | |
| Step marks | `stepColor` | | |

### Checkbox [H3]

| Part | Unselected | Selected | Disabled |
|---|---|---|---|
| Box fill | — | `selectedColor` (default `text_primary_activated`) | Not confirmed |
| Box border | `unselectedColor` (API 10, default `switch_outline_off`) | — | |
| Check mark | — | `mark({ strokeColor, size, strokeWidth })` (API 10) | |
| Shape | `shape(CheckBoxShape.CIRCLE / ROUNDED_SQUARE)` (API 11) | | |

Radio has the same model: `radioStyle({ checkedBackgroundColor, uncheckedBorderColor, indicatorColor })` [H12].

### Tabs [H5][H6]

| Part | Unselected | Selected |
|---|---|---|
| Sub tab label (`SubTabBarStyle.labelStyle`) | `unselectedColor` (API 12, default `#99182431`) | `selectedColor` (API 12, default `#FF007DFF`) |
| Sub tab indicator | — | `indicator({ color, height, width, borderRadius })`; with `SelectedMode.BOARD` the same color fills a board |
| Bottom tab icon (`BottomTabBarStyle.iconStyle`) | `unselectedColor` (API 12, SVG only) | `selectedColor` |
| Bottom tab label | `labelStyle.unselectedColor` | `labelStyle.selectedColor` |
| Bar | `barBackgroundColor` (API 10), `barBackgroundBlurStyle` (API 11), `divider({ color })` | |

A fully custom tab item is a `CustomBuilder` passed to `tabBar`.

### Text field (`TextInput`) [H7]

| Part | Rest | Focused (typing) | Error | Disabled |
|---|---|---|---|---|
| Text | `fontColor` | Same | — | `stateStyles` |
| Placeholder | `placeholderColor` | Same | — | — |
| Cursor | `caretColor`, `caretStyle({ color, width })` (API 10) | | | |
| Selection | `selectedBackgroundColor` (API 10) | | | |
| Fill | `backgroundColor` | `stateStyles.focused` | — | `stateStyles.disabled` |
| Underline (`showUnderline`) | `underlineColor({ normal })` (API 12) | `typing` | `error` | `disable` |
| Outline | `strokeColor` (API 20 only) | | | |

### Progress, stepper, menu, search

| Control | Colorable |
|---|---|
| `Progress` [H8] | `color` (indicator, gradient allowed), `backgroundColor` (track), `style(CapsuleStyleOptions: borderColor, fontColor …)`, `contentModifier` |
| `Counter` (stepper) [H11] | No color attributes, only universal `backgroundColor` |
| `Select` (menu/picker) [H10] | `fontColor`, `selectedOptionBgColor`, `selectedOptionFontColor`, `optionBgColor`, `optionFontColor`, `menuBackgroundColor`, `menuBackgroundBlurStyle`, `divider`; `menuItemContentModifier` (API 12) |
| `Search` [H9] | `fontColor`, `placeholderColor`, `caretStyle`, `searchIcon({ color })`, `cancelButton({ icon: { color } })`, `searchButton(…, { fontColor })`, `selectedBackgroundColor` (API 12) |

### What `contentModifier` gives up

The builder receives `isOn`, `enabled` and `triggerChange` (Toggle) or `pressed` and `triggerClick` (Button);
the builder must call `triggerChange` itself [H1][H2][H13]. The docs do not say whether the component keeps its
screen-reader role, click sound or haptic, focus frame, or its default animations once its content is replaced
(**Not confirmed**). No HarmonyOS Design guidance page could be read (developer.huawei.com design pages render
client-side), so HarmonyOS Design's behaviour rules for switches and buttons are **Not confirmed** here.

---

## How our apps color these today

- **iOS**: one app-wide `.tint(colors.accent)` in `InkThemed` (`apple/Inkstead/Design/Theme.swift`) colors every
  switch's on track, slider, progress and plain button. `InkProminentButtonStyle` is `.borderedProminent` plus
  `.tint(accent)` and `.foregroundStyle(onAccent)` (stays native). `InkBarButtonStyle` is a custom `ButtonStyle`
  (own fill, 1 pt outline, 0.8 opacity and 0.97 scale when pressed, 0.5 opacity when disabled). Switch off track
  and knob, segmented control and tab bar items are system colors.
- **Android**: `InkTokens.Colors.toColorScheme()` (`android/.../design/InksteadTheme.kt`) maps accent to
  `primary`, `secondary` and `tertiary`, `surfaceSunken` to `surfaceContainerHighest` and `surfaceVariant`,
  `outlineStrong` to `outline`. Switches add `SwitchDefaults.colors(checkedTrackColor = accent, checkedThumbColor =
  onAccent)` (`AppLockUi.kt`, `EncryptionUi.kt`, `EncryptionSettingsScreen.kt`); the unchecked parts come from the
  scheme. The text-size slider sets thumb, active and inactive track (`SettingsMore.kt`).
- **HarmonyOS**: every `Toggle` sets only `.selectedColor(accent)` (`AppLockView.ets`, `EncryptionSettingsView.ets`,
  `EncryptionSheet.ets`), so the knob and off track are system defaults. The task `Checkbox` sets
  `selectedColor(accent)` and `unselectedColor(outlineStrong)` (`TasksView.ets`); the settings `Slider` sets
  `selectedColor(accent)` and `trackColor(surfaceSunken)` (`SettingsView.ets`).

---

## What this means for our elements

Parts that **cannot** be colored with the platform's native control (no public API), per control:

| Control | iOS and iPadOS (SwiftUI) | Android (M3 1.4.0) | HarmonyOS (ArkUI 12+) |
|---|---|---|---|
| Switch | Off track (no API in SwiftUI or UIKit). Knob in SwiftUI (UIKit `thumbTintColor` exists). Pressed, disabled, focus look. | Pressed, hover, focus *colors* (ripple only). | Pressed look; disabled look of the track and knob. |
| Button, filled | Pressed, disabled, focus look. | Pressed, hover, focus colors (ripple only). | Nothing (pressed and disabled through `stateStyles`). |
| Button, bordered / outlined | Border (none drawn); fill separate from tint. | Pressed colors (ripple). | Nothing. |
| Button, plain / text | Pressed look. | Pressed colors (ripple). | Nothing. |
| Button, glass | Glass material itself (only tinted, iOS 26+). Not on iOS 18. | n/a | n/a |
| Segmented | Selected fill and titles in SwiftUI (UIKit only). | Pressed colors (ripple). | Pressed, disabled, focus colors. |
| Slider | Unfilled track and thumb in SwiftUI (UIKit only). | Pressed thumb color. | Disabled look (Not confirmed). |
| Checkbox | No native iOS checkbox. | Pressed colors (ripple). | Disabled look (Not confirmed). |
| Tabs / tab bar | Unselected items in SwiftUI; on iOS 26 items follow the glass's monochrome scheme. | Nothing. | Nothing. |
| Text field | Border; placeholder (Not confirmed); cursor only through tint (Not confirmed). | Nothing. | Nothing (outline only on API 20). |
| Progress | Track in SwiftUI (UIKit `trackTintColor`). | Nothing. | Nothing. |
| Stepper | Everything in SwiftUI (UIKit images only). | No component. | Everything except the box background. |

Behaviour a fully custom element must rebuild:

- **iOS**: for a custom `ToggleStyle`, all of it: tap and knob drag, the toggle trait and value for VoiceOver,
  press animation and haptic, iOS 26 glass knob, On/Off Labels, Reduce Motion and Increase Contrast handling. For a
  custom `ButtonStyle`, the press look, Liquid Glass, system disabled and focus look and the pointer hover shape;
  the button's semantics and interaction stay. Slider, segmented control, stepper, tab bar and text field have no
  public style, so a custom look means a new control.
- **Android**: none needed for color. A from-scratch control must add `toggleable`/`selectable` with the right
  `Role`, the 48 dp minimum target, ripple state layers and the press animation.
- **HarmonyOS**: with `contentModifier`, the gesture and state change (the builder calls `triggerChange` or
  `triggerClick`). Whether the screen-reader role, haptic, focus frame and animations survive is not documented.

---

## Sources

Apple (developer.apple.com; read through the documentation JSON on 18 November 2026; "SDK" is the iOS 27.2
SDK's `SwiftUI.swiftinterface` in Xcode)

- [A1] Toggle: https://developer.apple.com/documentation/swiftui/toggle
- [A2] ToggleStyle and `makeBody(configuration:)`: https://developer.apple.com/documentation/swiftui/togglestyle, https://developer.apple.com/documentation/swiftui/togglestyle/makebody(configuration:)
- [A3] `tint(_:)`: https://developer.apple.com/documentation/swiftui/view/tint(_:)
- [A4] HIG Toggles: https://developer.apple.com/design/human-interface-guidelines/toggles
- [A5] UISwitch, `onTintColor`, `thumbTintColor`: https://developer.apple.com/documentation/uikit/uiswitch
- [A6] SDK: `/Applications/Xcode.app/…/iPhoneOS27.2.sdk/System/Library/Frameworks/SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64e-apple-ios.swiftinterface` (`SwitchToggleStyle.init(tint:)` and `LinearProgressViewStyle.init(tint:)` deprecated "Use View/tint(_) instead"; no `SliderStyle` or `StepperStyle`; `PickerStyle`, `TabViewStyle` requirements `_makeView`/`_makeViewList`, `TextFieldStyle` `_body`; `PrimitiveButtonStyle.glass(_:)` iOS 26.0 and `GlassButtonStyle.init(_ glass:)` iOS 26.1; `sliderThumbVisibility` iOS 26; `PlaceholderTextShapeStyle` iOS 17)
- [A7] ButtonStyle: https://developer.apple.com/documentation/swiftui/buttonstyle
- [A8] PrimitiveButtonStyle: https://developer.apple.com/documentation/swiftui/primitivebuttonstyle
- [A9] BorderedProminentButtonStyle, BorderedButtonStyle: https://developer.apple.com/documentation/swiftui/borderedprominentbuttonstyle, https://developer.apple.com/documentation/swiftui/borderedbuttonstyle
- [A10] GlassButtonStyle, GlassProminentButtonStyle (iOS 26): https://developer.apple.com/documentation/swiftui/glassbuttonstyle, https://developer.apple.com/documentation/swiftui/glassprominentbuttonstyle
- [A11] Glass, `tint(_:)`, `interactive(_:)`, `glassEffect(_:in:)`: https://developer.apple.com/documentation/swiftui/glass, https://developer.apple.com/documentation/swiftui/view/glasseffect(_:in:)
- [A12] `buttonBorderShape(_:)`: https://developer.apple.com/documentation/swiftui/view/buttonbordershape(_:)
- [A13] HIG Buttons: https://developer.apple.com/design/human-interface-guidelines/buttons
- [A14] HIG Color, Liquid Glass color: https://developer.apple.com/design/human-interface-guidelines/color#Liquid-Glass-color
- [A15] UISegmentedControl: https://developer.apple.com/documentation/uikit/uisegmentedcontrol, https://developer.apple.com/documentation/uikit/uisegmentedcontrol/selectedsegmenttintcolor
- [A16] UISlider: https://developer.apple.com/documentation/uikit/uislider
- [A17] HIG Sliders: https://developer.apple.com/design/human-interface-guidelines/sliders
- [A18] CheckboxToggleStyle (no iOS): https://developer.apple.com/documentation/swiftui/checkboxtogglestyle
- [A19] HIG Tab bars: https://developer.apple.com/design/human-interface-guidelines/tab-bars
- [A20] UITabBar `unselectedItemTintColor`, UITabBarItemStateAppearance: https://developer.apple.com/documentation/uikit/uitabbar/unselecteditemtintcolor, https://developer.apple.com/documentation/uikit/uitabbaritemstateappearance
- [A21] TextField: https://developer.apple.com/documentation/swiftui/textfield
- [A22] UIView `tintColor`: https://developer.apple.com/documentation/uikit/uiview/tintcolor
- [A23] ProgressView, UIProgressView: https://developer.apple.com/documentation/swiftui/progressview, https://developer.apple.com/documentation/uikit/uiprogressview
- [A24] UIStepper: https://developer.apple.com/documentation/uikit/uistepper
- [A25] `AccessibilityTraits.isToggle`: https://developer.apple.com/documentation/swiftui/accessibilitytraits/istoggle
- [A26] `systemFill`: https://developer.apple.com/documentation/uikit/uicolor/systemfill (the page gives no RGB; #787880 at 20%/36% is the commonly published value, used here only to explain the measurement)
- [A28] `hoverEffect(_:)`: https://developer.apple.com/documentation/swiftui/view/hovereffect(_:)
- [A30] HIG Accessibility: https://developer.apple.com/design/human-interface-guidelines/accessibility
- [A31] `searchable(text:placement:prompt:)`: https://developer.apple.com/documentation/swiftui/view/searchable(text:placement:prompt:)
- [A32] Menu: https://developer.apple.com/documentation/swiftui/menu

Android (material3 1.4.0 source at commit `5113b82a4ed6416d6344efa50e41db8cb65928ff`, base
`https://github.com/androidx/androidx/blob/5113b82a4ed6416d6344efa50e41db8cb65928ff/compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/`)

- [G0] Releases: https://developer.android.com/jetpack/androidx/releases/compose-material3
- [G1] `Switch.kt` (`SwitchDefaults.colors`, `class SwitchColors`, `toggleable(role = Role.Switch)`, `minimumInteractiveComponentSize`, `ripple`, `PressedHandleWidth`); reference https://developer.android.com/reference/kotlin/androidx/compose/material3/SwitchDefaults
- [G2] `tokens/SwitchTokens.kt` (pressed, hover, focus handle colors defined, not exposed)
- [G3] `Button.kt` (`ButtonColors`, `ButtonDefaults.*ButtonColors`, `outlinedButtonBorder`, `Role.Button`)
- [G4] `Checkbox.kt` (`CheckboxColors`, `Role.Checkbox`, ripple)
- [G5] `Slider.kt` (`SliderColors`, `thumb`/`track` slots, `SliderDefaults.Thumb`/`Track`)
- [G6] `SegmentedButton.kt` (`SegmentedButtonColors`, `Role.RadioButton`)
- [G7] `Tab.kt`, `TabRow.kt` (`selectedContentColor`, `unselectedContentColor`, `containerColor`, `PrimaryIndicator`, `SecondaryIndicator`, `divider`)
- [G8] `NavigationBar.kt` (`NavigationBarItemColors`)
- [G9] `TextFieldDefaults.kt` (`class TextFieldColors`)
- [G10] `ProgressIndicator.kt`
- [G11] `SearchBar.kt` (`SearchBarColors`)
- [G12] `Menu.kt` (`MenuItemColors`, `DropdownMenu(containerColor, border)`)
- [G13] `Ripple.kt` (`RippleConfiguration`, `LocalRippleConfiguration`)

HarmonyOS (OpenHarmony docs, `https://gitee.com/openharmony/docs/blob/master/en/application-dev/reference/apis-arkui/arkui-ts/<file>`;
the HarmonyOS copy is `https://developer.huawei.com/consumer/en/doc/harmonyos-references/<file without .md>`)

- [H1] `ts-basic-components-toggle.md` (`selectedColor`, `switchPointColor`, `switchStyle`/`SwitchStyle`, `contentModifier`, `ToggleConfiguration`)
- [H1zh] Chinese source of the same page, `unselectedColor` row: https://gitee.com/openharmony/docs/blob/master/zh-cn/application-dev/reference/apis-arkui/arkui-ts/ts-basic-components-toggle.md
- [H2] `ts-basic-components-button.md` (`stateEffect`, `buttonStyle`/`ButtonStyleMode`, `role`, `fontColor`, `ButtonConfiguration`)
- [H3] `ts-basic-components-checkbox.md`
- [H4] `ts-basic-components-slider.md`
- [H5] `ts-container-tabs.md`
- [H6] `ts-container-tabcontent.md` (`SubTabBarStyle`, `BottomTabBarStyle`, `IndicatorStyle`, `LabelStyle`, `TabBarIconStyle`)
- [H7] `ts-basic-components-textinput.md` (`UnderlineColor`, `caretColor`, `placeholderColor`)
- [H8] `ts-basic-components-progress.md`
- [H9] `ts-basic-components-search.md`
- [H10] `ts-basic-components-select.md`
- [H11] `ts-container-counter.md`
- [H12] `ts-basic-components-radio.md`
- [H13] `ts-universal-attributes-content-modifier.md`
- [H14] `ts-universal-attributes-polymorphic-style.md` (`stateStyles`)
- [H15] `ts-universal-attributes-focus.md` (`focusBox`, `FocusBoxStyle`)
- [H16] `ohos-arkui-advanced-SegmentButton.md`
