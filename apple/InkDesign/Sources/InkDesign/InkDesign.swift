// SPDX-License-Identifier: GPL-3.0-or-later

/// The design system's code library (#240). Every element of `design/elements` gets exactly one
/// `Ink…` view here; screens outside this package use those instead of raw SwiftUI and UIKit
/// controls (`tools/design/check_raw_controls.py`). Elements move in during Phase 3, in the build
/// order of the element list: Controls first, Switch and Button first of all.
///
/// The Lumen kit (the Lumen redesign's shared pieces, used by the area screens behind their Lumen flags):
/// `LumenGlassGroup` and `.lumenGlass(in:)` (LumenGlass.swift), `LumenGlow`, `LumenGlowCard` and `.lumenGlow(isLive:)`
/// (LumenGlow.swift), `LumenCanvas`, `.lumenCanvas(_:)`, `.lumenCard()` and `.lumenCardShadow(in:)` (LumenSurfaces.swift),
/// `LumenToastQueue`, `LumenToastStack` and `.lumenToastStack(_:)` (LumenToastStack.swift), `LumenSelectionPill`,
/// `.lumenSelectionPill(_:in:namespace:)` and `LumenPillRow` (LumenSelectionPill.swift), and the motion rules
/// `LumenMotion` and `LumenMotionMode` (LumenMotion.swift).
public enum InkDesign {
    /// The element pages this library follows.
    public static let elementsDirectory = "design/elements"
}
