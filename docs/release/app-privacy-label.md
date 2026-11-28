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
