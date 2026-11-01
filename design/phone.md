# Phone layouts

How Inkstead fits a phone (M9). One set of rules for the iPhone (the iPad app at a compact width), Android phones
and HarmonyOS phones, so the three read as one app. The tablet layout in [app-frame.md](app-frame.md) is the
starting point; this file says only what changes.

## Widths

| Class | Width | Who | Frame |
|---|---|---|---|
| Compact | below 600 (dp, vp; iOS: the compact size class) | phones, an iPad window in narrow Split View or Stage Manager | tab bar |
| Medium | 600 to 840 | small tablets, a phone on its side, a tablet in portrait on Android and HarmonyOS | tab bar, side panels |
| Expanded | 840 and wider | tablets | sidebar |

The same bounds as Android's window size classes and HarmonyOS's `sm`, `md` and `lg` breakpoints. Each platform
keeps them in one place with its tests: `Phone/PhoneLayout.swift`, `ui/WindowWidth.kt`, `common/Breakpoints.ets`.

## Frame

- A tab bar with Today, Notes, Study, Tasks and Voice. Settings is the gear at the top of Today, Notes and Voice
  (on Android at the bottom of the Notes drawer).
- Notes starts with the sidebar's places as a list: sync status, Search, Recent, Pinned, All notes, the folders
  (with their color, symbol and pin, and the same Pin and Color and symbol menu as the library), Tags and Trash.
  Folders, notes and editors push over it. Android shows the same places in a drawer from the Notes tab.
- The library grid takes smaller tiles (104 instead of 132 wide on iPhone, two columns on HarmonyOS); list view
  is the same as on a tablet.

## Editors

- One pane. Tabs work as on a tablet (the tab strip scrolls, the library keeps its "N tabs" pill), but there is
  no side by side and no floating window; a tab that sat beside or floated shows as an ordinary tab.
- The title bar keeps back, the panel button, the title, undo and redo, and gives the title the room that is
  left: the microphone, the bookmark and Add page go into More (the recording capsule stays in the bar while
  recording). A note's title bar has back, the title, undo, the view menu, info and More; Android also keeps redo
  once there is something to redo and puts the outline in the view menu.
- The toolbar floats at the bottom. A docked top bar or side rail, chosen on this device, comes back at a medium
  or expanded width; Settings › Toolbar says so on a phone instead of offering the position. The phone shows the
  device's own tools in their order, at most seven on Android and HarmonyOS and six on iPhone (where the pen box
  button takes a place), and More tools is always there.
- The page panel, the outline, the info panel (with the Graph tab) and the PDF sidebar open as sheets over the
  page; the graph has its full screen view. The pen box and More tools are sheets too.

## Sheets and settings

Settings, the quick switcher, Move to, the folder look and cover pickers and the toolbar editor are full width
sheets (medium and large detents on iPhone). Nothing new is needed for them on a phone.

## Mac

On an Apple silicon Mac the iPad app runs as "Designed for iPad". It gets the iPad (expanded) layout in a
window that can be resized; a narrow window falls back to these phone rules like iPadOS Split View does.
