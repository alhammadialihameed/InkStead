// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-or-later

// InkDesign, the design system's code library for iPad and iPhone (#240): exactly one piece of
// code per element of design/elements, named Ink… (InkButton, InkSwitch), plus the tokens
// generated from design/tokens. The app passes only content, variant and state; colors, fonts,
// sizes and padding belong to the element. The elements move in during Phase 3; until then
// InkButton, InkTextField, InkSegmented and InkPicker are provisional wrappers (#185, pending #308).
// macOS is listed so `swift test` runs the package's tests on the Mac without a simulator.

import PackageDescription

let package = Package(
    name: "InkDesign",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "InkDesign", targets: ["InkDesign"])
    ],
    targets: [
        .target(name: "InkDesign"),
        .testTarget(name: "InkDesignTests", dependencies: ["InkDesign"])
    ]
)
