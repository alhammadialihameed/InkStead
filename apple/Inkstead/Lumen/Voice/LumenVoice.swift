// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Lumen look of voice (board gen/read/voice.js), behind `LumenFlags.voice`: the recording bar and card, the list of
// a notebook's recordings, the transcript's passages and the voice notes' bubbles. Presentation only: recording, the
// audio engine, transcription and background audio are not touched; every control calls what it called before.

/// The Lumen voice screens' own strings, in Lumen/Voice/LumenVoice.xcstrings (en, nl, ar), in the in-app language.
enum LumenVoiceStrings {
    static let table = "LumenVoice"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenVoice {
    /// Whether voice draws its Lumen look (`LumenFlags.voice`, off by default).
    @MainActor static var isOn: Bool { LumenFlags.shared.voice }

    /// Whether a conversation opens pushed on the phone's navigation stack. Only on an iPhone: the iPad's split view
    /// can hand its detail column a compact size class, and the iPad then lost the thread beside the list (r2).
    @MainActor static func pushesThread(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        pushesThread(sizeClass, idiom: UIDevice.current.userInterfaceIdiom, lumen: isOn)
    }

    static func pushesThread(_ sizeClass: UserInterfaceSizeClass?, idiom: UIUserInterfaceIdiom, lumen: Bool) -> Bool {
        lumen && sizeClass == .compact && idiom == .phone
    }
}

/// The live level while recording (board `livewave`): the microphone's last levels as rounded bars in the tint, the
/// newest last. Still while paused, in the muted label colour. Decoration: the time and the state say what happens.
struct LumenLiveWave: View {
    let levels: [Float]
    let paused: Bool
    var height: CGFloat = 56

    @Environment(\.inkColors) private var colors

    var body: some View {
        LevelBars(levels: levels, color: paused ? colors.onSurfaceDisabled : colors.tint, width: 3,
                  maxHeight: height, minHeight: 4)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .accessibilityHidden(true)
    }
}
