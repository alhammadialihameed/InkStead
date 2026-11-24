// SPDX-License-Identifier: GPL-3.0-or-later

// Plays every recorded touch through the iPad and iPhone touch models, the stub and the adapter on
// the core, on this Mac (scripts/touch-replay.sh), and fails on any difference from the core.
import Foundation

let files = TouchReplay.files(from: CommandLine.arguments[1])
guard files.count >= 10 else {
    print("no replays found")
    exit(1)
}
var failed = false
let models: [(String, () -> PageTouchModel)] = [
    ("stub", { StubPageTouchModel() }),
    ("adapter on the core", { CorePageTouchModel() }),
]
for (label, make) in models {
    let differences = files.flatMap { TouchReplay.differences($0, through: make()) }
    print("\(files.count) recordings through the \(label): \(differences.isEmpty ? "the same as the core" : "\(differences.count) differences")")
    for d in differences { print("  \(d)") }
    failed = failed || !differences.isEmpty
}
exit(failed ? 1 : 0)
