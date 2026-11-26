// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The gallery's group 9 sections (Security, devices, sharing and onboarding), each with its own live state.

struct InkGalleryCamera: View {
    @State private var flash = false
    @State private var pages = 3
    @State private var opened = 0

    var body: some View {
        // The camera screen is always dark: it puts the dark set in itself.
        let dark = Tokens.Theme.dark.colors
        VStack(spacing: Tokens.Spacing.s3) {
            HStack {
                InkCameraTool(systemImage: flash ? "bolt.fill" : "bolt.slash", label: Text("Flash"), isOn: flash) { flash.toggle() }
                    .accessibilityIdentifier("gallery.camera.flash")
                InkCameraTool(systemImage: "grid", label: Text("Grid"), isOn: false) {}
                Spacer()
            }
            HStack(spacing: Tokens.Spacing.s6) {
                InkCameraLastPage(thumbnail: nil, count: pages, label: Text("\(pages) pages, open review")) { opened += 1 }
                    .accessibilityIdentifier("gallery.camera.last")
                InkShutter(label: Text("Take page")) { pages += 1 }
                    .accessibilityIdentifier("gallery.camera.shutter")
                InkShutter(label: Text("Take page"), waitingHint: Text("No page found. Turn on the flash or move closer.")) {}
                    .disabled(true)
            }
            Text("Flash \(flash ? "on" : "off"), pages \(pages), opened \(opened)").font(.caption)
                .foregroundStyle(dark.onSurface)
                .accessibilityIdentifier("gallery.camera.log")
        }
        .padding(Tokens.Spacing.s3)
        .background(CameraControlsTokens.view(dark))
        .environment(\.inkColors, dark)
    }
}

struct InkGalleryCrop: View {
    @State private var corner = 0
    @State private var ratio = 1

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack {
                InkCropHandle(label: Text("Top left corner"), isActive: true) { up in corner += up ? 1 : -1 }
                    .accessibilityIdentifier("gallery.crop.corner")
                InkCropHandle(label: Text("Top right corner")) { _ in }
            }
            InkCropRatios(["Free", "Square", "4:3", "16:9"], selected: ratio) { ratio = $0 }
            Text("Corner moved \(corner), ratio \(ratio)").font(.caption).accessibilityIdentifier("gallery.crop.log")
        }
    }
}

struct InkGalleryPairing: View {
    @State private var read = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkPairingCode(code: Image(systemName: "qrcode"), label: Text("Pairing code"), secondsLeft: 252,
                           timeLeft: Text("Works for 4 minutes 12 seconds"))
            InkPairingWords(["harbor", "violet", "cinder", "maple", "orbit", "lantern"]) { Text("Word \($0)") }
            InkPairingDigits("482913").accessibilityIdentifier("gallery.pairing.digits")
            InkPairingCamera(isRead: read, label: Text(read ? "Code read" : "Camera. Point the camera at the code on your other tablet.")) {
                EmptyView()
            }
            .frame(width: 160)
            .onTapGesture { read = true }
            .accessibilityIdentifier("gallery.pairing.camera")
        }
    }
}

struct InkGalleryRecovery: View {
    @State private var word9 = ""
    private let words = ["harbor", "violet", "cinder", "maple", "orbit", "lantern", "meadow", "quartz", "ripple", "saddle",
                         "tundra", "willow"]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkRecoveryWords(words)
            InkRecoveryWarning(Text("Keep these words somewhere other than this device."))
            InkRecoveryField(Text("Word 9"), text: $word9,
                             error: word9.isEmpty || word9 == "ripple" ? nil : Text("Not word 9. Check your copy."))
                .accessibilityIdentifier("gallery.recovery.field")
            Text("Word 9 \(word9 == "ripple" ? "right" : word9.isEmpty ? "empty" : "wrong")").font(.caption)
                .accessibilityIdentifier("gallery.recovery.log")
        }
    }
}

struct InkGalleryDevices: View {
    @State private var opened = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkDeviceRow(kind: .tablet, name: Text(verbatim: "Sam's iPad"), lastSynced: Text("Synced just now"),
                         thisDevice: Text("This device"), state: .synced, stateLabel: Text("Synced")) { opened = "iPad" }
            InkDeviceRow(kind: .phone, name: Text(verbatim: "iPhone"), lastSynced: Text("Synced 2 minutes ago"), state: .syncing,
                         stateLabel: Text("Syncing")) { opened = "iPhone" }
                .accessibilityIdentifier("gallery.device.phone")
            InkDeviceRow(kind: .computer, name: Text(verbatim: "Mac"), lastSynced: Text("Revoking"), state: .offline,
                         stateLabel: Text("Offline")) {}
                .disabled(true)
            InkDeviceDetail(Text("Joined"), value: Text("2 November"))
            Text("Opened \(opened)").font(.caption).accessibilityIdentifier("gallery.device.log")
        }
    }
}

struct InkGallerySharing: View {
    @State private var role = "Can edit"
    @State private var request = "waiting"

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkSharingRow(name: "Sam de Vries", detail: Text(verbatim: "sam@example.com"), owner: Text("Owner"),
                          roleLabel: Text("Role"), role: Text("Owner")) { EmptyView() }
            InkSharingRow(name: "Noor Ali", detail: Text("Joined 2 November"), roleLabel: Text("Role"), role: Text(verbatim: role)) {
                Button("Can edit") { role = "Can edit" }
                Button("Can view") { role = "Can view" }
            }
            .accessibilityIdentifier("gallery.sharing.noor")
            InkJoinRequest(text: Text("Mira Kaya is asking to join. Let them in only when their screen shows the same code."),
                           code: "482913", letInLabel: Text("Let in"), declineLabel: Text("Decline"),
                           onLetIn: { request = "let in" }, onDecline: { request = "declined" })
            Text("Noor \(role), request \(request)").font(.caption).accessibilityIdentifier("gallery.sharing.log")
        }
    }
}

struct InkGalleryAuthors: View {
    @State private var shown = true

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            if shown {
                InkAuthorRun("The period grows with the length of the string.", author: .first,
                             spoken: Text("The period grows with the length of the string. Written by Sam."))
                InkAuthorRun("It does not depend on the mass.", author: .second,
                             spoken: Text("It does not depend on the mass. Written by Noor."))
                InkAuthorLegend([("Sam", .first), ("Noor", .second)], title: Text("Authors"), hideLabel: Text("Hide")) { shown = false }
            } else {
                InkAuthorRun("The period grows with the length of the string.", author: nil, spoken: Text("The period grows with the length of the string."))
            }
            Text("Authors \(shown ? "shown" : "hidden")").font(.caption).accessibilityIdentifier("gallery.authors.log")
        }
    }
}

struct InkGalleryAppLock: View {
    @State private var tries = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            InkAppLock(title: Text("Inkstead is locked"), line: Text("Your notes stay hidden until you unlock."),
                       unlockLabel: Text("Unlock with Face ID"), otherLabel: Text("Use passcode"),
                       failure: tries > 0 ? Text("Face ID didn't match. Try again, or use your passcode.") : nil,
                       onUnlock: { tries += 1 })
                .frame(height: 360)
            HStack {
                InkLockedTab(Text("Locked"))
                InkLockShield().frame(width: 60, height: 80)
            }
            Text("Tries \(tries)").font(.caption).accessibilityIdentifier("gallery.lock.log")
        }
    }
}

struct InkGalleryOnboarding: View {
    @State private var hand: String?
    @State private var step = 1

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            InkPromise(Text("Your notes stay on your devices."))
            InkOnboardingStep(count: Text("Step \(step + 1) of 3"), title: Text("Which hand do you write with?"),
                              line: Text("So the tools sit on the other side."), step: step, steps: 3, backLabel: Text("Back"),
                              continueLabel: Text("Continue"), canContinue: hand != nil,
                              onBack: { step = max(0, step - 1) }, onContinue: { step = min(2, step + 1) }) {
                HStack {
                    ForEach(["Left", "Right"], id: \.self) { h in
                        Button(h) { hand = h }.accessibilityAddTraits(hand == h ? .isSelected : [])
                    }
                }
            }
            .frame(height: 320)
            Text("Step \(step + 1), hand \(hand ?? "none")").font(.caption).accessibilityIdentifier("gallery.onboarding.log")
        }
    }
}
