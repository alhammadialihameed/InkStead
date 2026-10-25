# Design

Shared design sources for all three apps.

- `motion.md`: motion rules and the list of named animations.
- `tokens/`: design tokens in the W3C Design Tokens format. Colors have one file per theme (light, dark, paper, high contrast light and dark, e-ink). This folder is the only source for colors, type, spacing, radii, shadows and motion. Apps get generated code from it; never copy values by hand.
- `tokens.css` and `components.css`: the same tokens as CSS, plus the component styles used by the HTML prototypes.
- `icons/`: Inkstead's line icons, 24 by 24, 1.75 stroke. Tool icons are always these, on every platform.
- `logo/`: the mark in accent, dark-theme accent and black. `logo/concepts/` holds ten alternative directions for the mark, kept for comparison until the app icon is final.
- `prototypes/`: clickable HTML prototypes, one per flow (coming next).

All text colors meet WCAG 2.2 AA in every theme and AAA in the high-contrast themes.
