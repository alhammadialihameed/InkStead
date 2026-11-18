// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The pencil's grain (PEN-07, pencil T3): the core's `ink::grain` in Swift, so a renderer can fill a
/// mask cell by cell without a call into the core per cell. The same integer steps as the core;
/// `PencilGrainTests` checks them against the core's reference values.
enum PencilGrain {
    /// One grain cell on the paper, in pt.
    static let cellPt: Double = 0.5

    /// FNV-1a over the stroke id's UTF-8 bytes: the same on every device.
    static func seed(_ strokeId: String) -> UInt32 {
        var h: UInt32 = 0x811c_9dc5
        for b in strokeId.utf8 {
            h ^= UInt32(b)
            h = h &* 0x0100_0193
        }
        return h
    }

    private static func mix(_ v: UInt32) -> UInt32 {
        var x = v
        x ^= x >> 16
        x = x &* 0x7feb_352d
        x ^= x >> 15
        x = x &* 0x846c_a68b
        x ^= x >> 16
        return x
    }

    /// How much graphite the paper takes in the cell at (`x`, `y`) pt: 0 (paper shows) to 1.
    static func at(_ seed: UInt32, x: Double, y: Double) -> Float {
        let cx = UInt32(truncatingIfNeeded: Int64((x / cellPt).rounded(.down)))
        let cy = UInt32(truncatingIfNeeded: Int64((y / cellPt).rounded(.down)))
        let h = mix(seed ^ mix((cx &* 0x27d4_eb2d) ^ mix(cy &+ 0x1656_67b1)))
        return Float(h >> 8) / 16_777_215
    }
}
