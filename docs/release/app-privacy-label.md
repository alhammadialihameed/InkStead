# App Privacy answers for App Store Connect (draft)

**Status: draft for the owner's review.** The answers to App Store Connect's App Privacy questions for the iPad and
iPhone app, matched to the privacy manifest (`apple/Inkstead/Resources/PrivacyInfo.xcprivacy`) and the code on main
53315cc0. Sources are in [Notes](#notes); open points are in [Questions for Ali](#questions-for-ali).

Apple's rule, in short: data is "collected" when it leaves the device in a way that lets **us or our partners** keep
it longer than it takes to serve the request. Data that goes straight to a service the person chose and signed in to
themselves (their own cloud, their own AI provider) is not collected by us.

## The answers for the beta and 1.0 (without Inkstead Sync)

**Do you or your third-party partners collect data from this app?** Yes: only crash and performance data, and only
when the person sends a crash report.

**Data used to track you:** none. (`NSPrivacyTracking` is false, no tracking domains.)

**Data linked to you:** none.

**Data not linked to you:**

| Category | Type | Used for | Linked | Tracking | When |
|---|---|---|---|---|---|
| Diagnostics | Crash Data | App Functionality | No | No | Only when the person taps Send on a crash report, or chose "always send" |
| Diagnostics | Performance Data | App Functionality | No | No | Freezes and launch problems in the same reports (MetricKit on Apple) |

Everything else is answered **not collected**:

| Apple's category | Why it is not collected |
|---|---|
| Contact info, identifiers, purchases, location, contacts, browsing history, search history, financial, health, sensitive info | The app has none of these, or keeps them on the device only |
| User content (notes, audio, photos) | Stays on the device or in the person's own cloud or server; sync is end-to-end encrypted and we run no server for it |
| User content sent to an external AI engine | Goes straight from the device to the engine the person chose with their own key or server, after a consent sheet each time; we never receive it ([question 2](#questions-for-ali)) |
| Usage data, product interaction, advertising data | No analytics, no ads |
| Other diagnostic data | Crash reports carry only what is listed above; note text, file names and paths are removed first |

## When Inkstead Sync launches

Inkstead Sync is not built yet (`docs/spec/08-sync.md`:951; ROADMAP.md:274, 488). When it ships, the answers change
to what the spec plans (08-sync.md:1599: "no data linked to identity, except email and purchases for Inkstead Sync"):

| Category | Type | Used for | Linked | Tracking |
|---|---|---|---|---|
| Contact Info | Email Address | App Functionality (the account) | Yes | No |
| Identifiers | User ID | App Functionality (the account) | Yes | No |
| Purchases | Purchase History | App Functionality (the subscription) | Yes | No |
| Diagnostics | Crash Data, Performance Data | App Functionality | No | No |

Notes stay end-to-end encrypted on Inkstead Sync, so user content stays **not collected** even then. The privacy
manifest needs the same three linked types added in that release.

## The privacy manifest matches

| In the manifest | In these answers |
|---|---|
| `NSPrivacyTracking` false, no tracking domains (:16-19) | No tracking |
| `NSPrivacyCollectedDataTypeCrashData`, not linked, not tracking, App Functionality (:20-44) | Diagnostics › Crash Data |
| `NSPrivacyCollectedDataTypePerformanceData`, the same (:20-44) | Diagnostics › Performance Data |
| Required-reason APIs: UserDefaults CA92.1 and 1C8F.1, file timestamps C617.1, disk space E174.1, system boot time 35F9.1 (:47-79) | Not part of the label (they are declared reasons, not collected data) |
| Widget extension: no collected data; UserDefaults 1C8F.1, file timestamps C617.1 | Nothing collected |
| Share extension (in PR #872): no collected data; UserDefaults 1C8F.1 | Nothing collected |

## Notes

| Claim | Where (main 53315cc0; the core is `core/crates/inkstead-core/src/`) |
|---|---|
| No tracking, no analytics | `apple/Inkstead/Resources/PrivacyInfo.xcprivacy`:16-19; `apple/Inkstead/Settings/SettingsGroups.swift`:921 |
| No URLSession in the app; all network through the core | `core/crates/inkstead-core/Cargo.toml`:24-30 |
| Crash reports only on Send or "always"; default Ask | `crash/mod.rs`:8-10, 49, 83, 89-95 |
| Crash report contents and scrubbing | `crash/send.rs`:116-160; `crash/scrub.rs`:3-19 |
| Crash server: self-hosted, Germany, 90 days, no IP addresses (planned) | ROADMAP.md:483-487 |
| Sync end-to-end encrypted; cloud folders signed in by the person | `sync/crypto.rs`:3-10; `sync/cloud/oauth.rs`:34-52 |
| External AI only with the person's key or server, consent each time | `ai/config.rs`:21-36, 60-62, 172-182; `ai/consent.rs`:3-4 |
| Web pages fetched anonymously, on the person's request | `document/webnote.rs`:15-17, 162-174 |
| Model and font downloads from GitHub releases, signed | `speech/models.rs`:12-16, 47-48; `fonts.rs`:44-45 |
| No account, no StoreKit code | no StoreKit import in `apple/Inkstead`; ROADMAP.md:274 |
| Third-party SDKs on Apple: Readium only (and PDFium binaries) | `apple/project.yml`:45-63; `apple/scripts/fetch-pdfium.sh`:14 |

## Questions for Ali

1. **Crash reports as "optional"?** Apple lets an app leave out data that is collected only rarely, only when the
   person chooses each time, and outside the main function ("optional disclosure"). Crash reports sent with a tap
   could qualify. The draft declares them anyway, to match the privacy manifest. Keep that, or leave them out (then
   remove them from the manifest too)?
2. **External AI engines:** the draft says the text sent to the person's own AI provider is not collected by us,
   because it never reaches us and the provider is the person's choice, not our partner. Do you agree, or should it be
   declared as User Content › Other, not linked?
3. **Downloads from GitHub:** models and fonts come from GitHub releases. GitHub sees the request (IP address) like
   any website; we receive nothing. The draft treats this as not collected.
4. **Export compliance (not part of the label, but asked at upload):** `apple/Inkstead/Info.plist`:83-84 says
   `ITSAppUsesNonExemptEncryption = false`, while the app encrypts notes (age) and sync (end-to-end). Encryption that
   protects the person's own data is usually exempt, but the answer should be checked before 1.0.
5. **Google Play Data safety and AppGallery:** these need their own forms. On the Google Play build, ML Kit downloads
   models from Google and may send Google its own diagnostics; that belongs on the Play form. Shall I draft those next?

## Device-sealed data on Apple (checked 28 November 2026)

Spec 08 privacy point 6, ORG-08 and SYN-03: secrets and device state stay on the device, and a backup restored to
another device must not carry them. Checked by reading main 53315cc0; the one gap is fixed in #879.

| What | Where it is kept | Leaves the device in a backup? | Source |
|---|---|---|---|
| AI API keys | Keychain, `WhenUnlockedThisDeviceOnly`, not synchronizable | No | `apple/Inkstead/AI/AIBasics.swift`:46, 69 |
| Backup credentials (WebDAV, Nextcloud) | Keychain, `AfterFirstUnlockThisDeviceOnly`, not synchronizable | No | `apple/Inkstead/Core/BackupTypes.swift`:104, 129 |
| PDF and document passwords | Keychain, `WhenUnlockedThisDeviceOnly`, not synchronizable | No | `apple/Inkstead/Documents/DocumentReaderScreen.swift`:350, 369 |
| Biometric unlock key (encrypted notes, locked notebooks) | Keychain with access control `WhenUnlockedThisDeviceOnly` + `.biometryCurrentSet`, not synchronizable | No | `apple/Inkstead/Encryption/BiometricKey.swift`:44, 53-55 |
| Sync device keys, `crdt-cache.sqlite`, downloaded models | `Application Support/Sync` with `isExcludedFromBackup` | No; before #879 the flag was set only when the folder was first made | `apple/Inkstead/Core/CoreBridge.swift`:240-249; `core/crates/inkstead-core/src/library.rs`:116 |
| **Sync device id** | **`UserDefaults` (`sync.deviceId`): restored onto a new device** | **Yes, the gap**: a restored device wrote as the old one without its keys. #879 moves it beside the keys, out of backups, and gives a restored device its own id | `apple/Inkstead/Core/CoreBridge.swift`:190-200 |
| Search index | `Caches/Index-…` | No (Caches is never backed up) | `apple/Inkstead/Library/LibraryStore.swift`:223-226 |
| Crash reports | `Caches/crash-reports` | No | `apple/Inkstead/App/CrashReporting.swift`:34 |
| Pending questions of a recording (#870) | `Application Support`, Data Protection complete, `isExcludedFromBackup`; memory only for encrypted notebooks | No | `apple/Inkstead/AI/AskRecording.swift` (in #870) |
| Shared libraries (collaboration) | `Application Support/Shared libraries` | Yes: the person's copies of notes shared with them, like the library itself | `apple/Inkstead/Core/CoreBridge+Collab.swift`:11 |

Still open (not a backup leak): the sync device keys are files in that folder rather than Keychain items
(`CoreBridge.swift`:238, "moving them into the Keychain is still open"). They have the default Data Protection class
of Application Support. Question for Ali: move them into the Keychain (ThisDeviceOnly) before 1.0?
