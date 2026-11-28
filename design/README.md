# Design

Shared design sources for all three apps.

- `motion.md`: motion rules and the list of named animations.
- `dark-pages.md`: how pages and ink are shown in the dark theme (Keep light or Dark).
- `app-frame.md`: the parts every screen shares (sidebar, editor title bar, pen tray, panels, toast) and the words to use.
- `sync.md`: the one design of Settings › Sync and devices (sync off and on) on every platform.
- `phone.md`: what changes on a phone (and in a narrow window): the widths, the tab bar, one pane, the floating toolbar, sheets.
- `platform-check.md`: the check of the three apps against this folder before release, what was made the same and what is still open.
- `coverage.md`: which spec features the system already covers and which screens are still to design.
- `tokens/`: design tokens in the W3C Design Tokens format. Colors have one file per theme (light, dark, paper, high contrast light and dark, e-ink). This folder is the only source for colors, type, spacing, radii, shadows and motion. Apps get generated code from it; never copy values by hand.
- `tokens.css` and `components.css`: the same tokens as CSS, plus the component styles used by the HTML prototypes.
- `icons/`: Inkstead's line icons, 24 by 24, 1.75 stroke. Tool icons are always these, on every platform. On Apple every generic action (undo, redo, sidebar, more, text, image, shapes, the player, the devices) is the SF Symbol Apple's own apps use, in one weight per bar (`InkIcon.systemImage`; docs/spec/09-interface.md, icons rule 3).
- `logo/`: the mark, the app icons for each store and the earlier concepts. See [logo/README.md](logo/README.md).
- `prototypes/`: clickable HTML prototypes, one per flow (coming next).

All text colors meet WCAG 2.2 AA in every theme and AAA in the high-contrast themes.
