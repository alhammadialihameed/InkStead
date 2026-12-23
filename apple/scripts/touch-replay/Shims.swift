// SPDX-License-Identifier: GPL-3.0-or-later

// What TouchModelTypes.swift and CoreAdapter+Touch.swift use from the rest of the app, for the
// macOS replay of the recorded touches (scripts/touch-replay.sh).
import Foundation

enum CanvasL10n { static func tr(_ s: String) -> String { s } }
enum PalmSize { case small, medium, large }
enum WritingHand: String { case left, right }
enum TestSwitches { static func has(_ name: String) -> Bool { false } }
