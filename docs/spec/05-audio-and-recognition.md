# 5. Audio, speech and local AI

This part covers sound, recognition and language models. You record a lecture while you write, then tap a stroke later to hear what was said at that moment. Voice notes are transcribed on the device, or through your own API key if you turn that on. Handwriting, scans and PDFs are recognized locally and become searchable. You can summarize notes and ask questions about them, with a local model or your own API key.

Reference apps: Notability (audio synced to the pen, chat with notes, math and graphs), Goodnotes (stroke playback view, transcription in 99 languages, Math Assist, Meeting Assistant), Noteful (0.5x playback), StarNote (audio import and export up to 120 minutes, OCR in 11 languages), Niman (voice notes in a chat view with local Whisper), Obsidian 1.15 (voice notes with live transcription).

**Ground rule: nothing leaves the device without permission.** Recording, transcription, recognition, search and summaries all work offline. Text or audio only goes out when the user has entered their own API key and approves it per request or per session. Audio only reaches a sync server when sync is on, and then always end-to-end encrypted.

**Reference tablets** for every measurable criterion in this file:

| Class | iPad | Android | HarmonyOS |
|---|---|---|---|
| Typical | iPad (A16, 2025), 6 GB | Samsung Galaxy Tab S9 FE (Exynos 1380), 6 GB | Huawei MatePad 11.5 S (HarmonyOS 5), 8 GB |
| Minimum | iPad (9th gen, A13), 3 GB | Tablet with Snapdragon 680 or equivalent, 4 GB | Oldest tablet with HarmonyOS NEXT |

"Real-time factor 5x" means one minute of audio is processed in twelve seconds.

## Contents

| ID | Feature | Milestone |
|---|---|---|
| [AUD-01](#aud-01-record-audio-synced-to-the-pen) | Record audio synced to the pen | M5 |
| [AUD-02](#aud-02-tap-a-stroke-to-hear-that-moment) | Tap a stroke to hear that moment | M5 |
| [AUD-03](#aud-03-stroke-replay-modes) | Stroke replay modes | M5 |
| [AUD-04](#aud-04-background-and-long-recordings) | Background and long recordings | M5 |
| [AUD-05](#aud-05-playback-speed-and-controls) | Playback speed and controls | M5 |
| [AUD-06](#aud-06-import-export-and-manage-audio) | Import, export and manage audio | M5 |
| [AUD-07](#aud-07-voice-notes-in-a-chat-view) | Voice notes in a chat view | M5 |
| [AUD-08](#aud-08-on-device-transcription-with-whispercpp) | On-device transcription with whisper.cpp | M5 |
| [AUD-09](#aud-09-speech-models-sizes-and-on-demand-download) | Speech models: sizes and on-demand download | M5 |
| [AUD-10](#aud-10-speaker-recognition) | Speaker recognition | M5 |
| [AUD-11](#aud-11-view-edit-and-link-transcripts) | View, edit and link transcripts | M5 |
| [AUD-12](#aud-12-handwriting-to-text) | Handwriting to text | M5 |
| [AUD-13](#aud-13-ocr-on-images-scans-and-pdfs) | OCR on images, scans and PDFs | M5 |
| [AUD-14](#aud-14-search-in-handwriting-and-transcripts) | Search in handwriting and transcripts | M5 |
| [AUD-15](#aud-15-ai-engine-local-model-or-own-api-key) | AI engine: local model or own API key | M5 |
| [AUD-16](#aud-16-summaries) | Summaries | M5 |
| [AUD-17](#aud-17-ask-questions-about-your-notes) | Ask questions about your notes | M5 |
| [AUD-18](#aud-18-math-recognition) | Math recognition | M5 |
| [AUD-19](#aud-19-graphs) | Graphs | M5 |
| [AUD-20](#aud-20-privacy-consent-and-ai-log) | Privacy, consent and AI log | M5 |
| [AUD-21](#aud-21-live-math-on-the-page) | Live math on the page | M10 |
| [AUD-22](#aud-22-turning-ai-features-on-and-off) | Turning AI features on and off | M12 |
| [AUD-23](#aud-23-note-views) | Note views | M12 |
| [AUD-24](#aud-24-ask-about-a-selection) | Ask about a selection | M12 |
| [AUD-25](#aud-25-ask-during-a-recording) | Ask during a recording | M12 |
| [AUD-26](#aud-26-listen-to-a-note) | Listen to a note | M12 |
| [Decisions](#decisions) | Q-AUD-1 to Q-AUD-15 | |

## Shared building blocks

Every feature below uses these.

**In the core (Rust, `inkstead-core`):**

- `audio`: read ADTS-AAC, remux to M4A without re-encoding (crate `mp4`), decode to 16 kHz mono PCM for recognition (crate `symphonia`), manage timestamps.
- `speech`: whisper.cpp (MIT) through the crate `whisper-rs`. Silero VAD through whisper.cpp's built-in VAD. Speakers through sherpa-onnx (Apache-2.0).
- `recognize`: one trait `TextRecognizer` with adapters. Platform adapters come in through UniFFI callbacks (Swift, Kotlin) and N-API (ArkTS). Core adapters are PaddleOCR PP-OCRv5 (Apache-2.0) via ONNX Runtime (crate `ort`) and Tesseract 5 (Apache-2.0) via `leptess`.
- `llm`: llama.cpp (MIT) through a small C layer in the core (like whisper.cpp, so the Rust side does not depend on llama.cpp's structs), plus an HTTP adapter for an OpenAI-compatible API or a custom adapter. Vectors in SQLite, compared in Rust.
- `jobs`: a queue for heavy work (transcription, recognition, indexing). Jobs are resumable, prioritized and report progress.

**Model storage:** models never live in the library. They sit in the app's device storage and do not sync. See AUD-09.

**Heavy work in the background:** the core provides the job, the platform provides the compute time.

- iPad: `BGProcessingTaskRequest` with `requiresExternalPower`, and from iPadOS 26 `BGContinuedProcessingTaskRequest` for jobs the user starts (with system progress UI).
- Android: WorkManager with `setRequiresCharging`. Long jobs run as a foreground service of type `mediaProcessing` (Android 15+), `dataSync` before that.
- HarmonyOS: `workScheduler` (Background Tasks Kit) with the charging condition. A job the user starts runs as a short continuous task.

**Heat:** all heavy jobs pause at high temperature. iPad: `ProcessInfo.thermalState` at `.serious` or above. Android: `PowerManager.addThermalStatusListener` at `THERMAL_STATUS_SEVERE` or above. HarmonyOS: `thermal.getLevel()` at `WARM` or above.

---

### AUD-01 Record audio synced to the pen

**Goal:** record a lecture or meeting while you write. Each stroke remembers its moment in the recording, so you can later hear exactly what was said (Notability, Goodnotes, Noteful, StarNote).
**Milestone:** M5

**Behavior**
1. The user taps the microphone button in a notebook's toolbar.
2. The first time, the app asks for microphone permission. After that it shows a one-time notice: "Let others know you are recording."
3. Recording starts within 300 ms. A red bar appears at the top with elapsed time, a level meter, pause, stop and "Mark moment".
4. Every new stroke, text box and shape gets a timestamp: milliseconds since the start of the recording, excluding pauses.
5. Page turns are logged as events. Playback follows the same page turns.
6. "Mark moment" adds a bookmark to the recording. A long press names it.
7. Pause stops recording temporarily. Strokes drawn during a pause get no timestamp. Resuming continues in the same file.
8. On stop, the core finalizes the file and, depending on the setting, asks whether to transcribe it (AUD-08).
9. A notebook can hold several recordings. The audio panel lists them with name, date and length. Default name: "Recording Oct 25, 2026, 09:14".
10. Recording also works in a markdown note. The app inserts an audio embed (`![[audio/….m4a]]`), and handwriting blocks in that note get timestamps like in a notebook.

**Settings:**
- Quality: Speech (AAC-LC 48 kbps), **Standard (AAC-LC 64 kbps)**, High (AAC-LC 128 kbps). Always mono, 48 kHz.
- Microphone source: **automatic**, built-in, external (USB, Bluetooth).
- System noise suppression: **off** (better for recognition and for distant speakers).
- After stop: **ask to transcribe**, always transcribe, never.
- "Let others know you are recording" notice: **on** (once per install).

**Edge cases:**
- No microphone permission: the button shows an explanation and a link to system settings.
- Low storage: warning before starting below 200 MB free. Below 50 MB the recording stops cleanly and the file is closed.
- Crash or dead battery: while recording, the app writes an ADTS-AAC stream (`.aac.part`) that stays readable up to the last frame. On next launch the core repairs the file and says so.
- Phone call or another app takes the microphone: see AUD-04.
- Stroke erased during recording: the stroke and its timestamp are gone. In 1.0, replay does not show erased strokes.
- Stroke later moved, scaled or recolored: the timestamp stays.
- Two devices recording in the same notebook at once (live sync): these are two separate recordings. Each stroke belongs to the recording of the device it was drawn on.
- Right-to-left: the recording bar is mirrored (stop on the left, time on the right). Times use Western digits unless the system setting asks for Arabic-Indic digits.

**Data:**
- Folder `<Notebook>.ink/audio/`.
- Recording: `r_<ULID>.m4a` (AAC-LC in an MP4 container). While recording: `r_<ULID>.aac.part`.
- Metadata: `r_<ULID>.json`:

```json
{
  "format": "inkstead-audio/1",
  "id": "r_01JB9W6Q3K7Z",
  "file": "r_01JB9W6Q3K7Z.m4a",
  "sha256": "9f2c…",
  "codec": "aac-lc", "sampleRate": 48000, "channels": 1, "bitrate": 64000,
  "title": "Lecture 5: cell division",
  "started": "2026-10-25T09:00:12.004Z",
  "durationMs": 3123456,
  "segments": [
    { "wallStart": "2026-10-25T09:00:12.004Z", "fromMs": 0, "toMs": 1800000 },
    { "wallStart": "2026-10-25T09:32:40.551Z", "fromMs": 1800000, "toMs": 3123456 }
  ],
  "events": [
    { "atMs": 120000, "type": "page", "page": "p002" },
    { "atMs": 845300, "type": "marker", "label": "Exam material" }
  ],
  "transcript": "r_01JB9W6Q3K7Z.vtt"
}
```

- Each stroke in `p-<ULID>.inkj` gets an extra field `"audio": { "rec": "r_01JB9W6Q3K7Z", "at": 754120 }`. `at` is the time of the first point in ms within the recording. Per-point time stays as defined in the ink format (relative to the stroke start).
- Sync: the stroke timestamp lives in the page CRDT and syncs live. The audio file is a binary blob: encrypted, split into 4 MB chunks, addressed by SHA-256. The metadata JSON lives in the notebook CRDT. During recording, timestamped strokes already show up live on other devices; the audio follows after stop.

**Platform notes**
- iPad: `AVAudioSession` category `.playAndRecord`; `AVAudioEngine` with a tap on `inputNode`; encode to AAC with `AVAudioConverter`; write with `ExtAudioFile` as `kAudioFileAAC_ADTSType`. `NSMicrophoneUsageDescription` in Info.plist. The system's orange dot shows the microphone is live.
- Android: `RECORD_AUDIO`; `AudioRecord` with source `VOICE_RECOGNITION` (or `UNPROCESSED` when `AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED` is true); `MediaCodec` with `audio/mp4a-latm`; the app writes the ADTS header per frame. Recording runs in a foreground service of type `microphone` (see AUD-04).
- HarmonyOS: `ohos.permission.MICROPHONE`; `audio.createAudioCapturer` (Audio Kit) with PCM 48 kHz mono; AAC encoding with the AVCodec Kit audio encoder; the app writes the ADTS header.

**Done when:**
- Recording starts within 300 ms of the tap on all reference tablets.
- Stroke-to-audio offset is under 100 ms, measured with a test recording of clicks and simultaneous pen taps.
- A 2-hour recording with 3 pauses produces one `.m4a` of about 58 MB (64 kbps) and a valid `r_….json`.
- After force-quitting the app mid-recording, everything up to at least 2 seconds before the quit can be played back.
- Pen latency rises by less than 2 ms while recording (measured as in the M1 pen tests).
- A notebook with a recording, opened in Obsidian, shows the `.m4a` as a playable file.

---

### AUD-02 Tap a stroke to hear that moment

**Goal:** hear what was said when you wrote something (Notability, Goodnotes).
**Milestone:** M5

**Behavior**
1. The user opens the audio panel (waveform button in the toolbar). Timestamped strokes get a faint dotted underline so you can see which ones are tappable.
2. With the panel open, the user taps a stroke with a finger. The pen keeps drawing as usual.
3. The app looks for a stroke within 12 pt of the tap. With several candidates it picks the closest; on a tie, the earliest.
4. Playback starts at `at` minus the lead-in (default 2 seconds), so you hear the sentence that led to the stroke.
5. If the stroke belongs to a different recording than the current one, the player switches to it.
6. The replay mode from AUD-03 applies during playback.
7. A long press on a stroke shows a menu: "Play from here", "Copy time link", "Show in transcript".
8. "Copy time link" creates a wikilink to the recording with a time fragment, for example `[[Biology.ink/audio/r_01JB9W6Q3K7Z.m4a#t=754|12:34]]` (754 seconds). Tapping it in a markdown note opens the notebook and plays from that moment. `#t=` follows W3C Media Fragments, so other programs can read it too.

**Settings:**
- Lead-in on tap: 0, 1, **2**, 3, 5 or 10 seconds.
- Mark tappable strokes: **dotted line**, faint glow, nothing.
- Tapping a stroke starts playback: **only with the audio panel open**, always (with the panel closed, via double tap).

**Edge cases:**
- Stroke without a timestamp: the tap does what it normally does (nothing, or select).
- Audio not downloaded yet (sync): the app shows "Fetching recording…" with progress and starts playing once the first 4 MB arrives.
- Audio deleted but timestamps remain: the dotted line disappears and the app offers to clean up the timestamps.
- `at` past the end of the recording (damaged file): play from the last valid point and show a notice.
- Grouped or lassoed strokes: tapping plays from the earliest stroke in the group.

**Data:**
- No new storage. Reads `audio.rec` and `audio.at` from `.inkj`.
- The core builds a spatial index per page (R-tree, crate `rstar`) over timestamped strokes, so the hit test on a tap finishes within 5 ms.

**Platform notes**
- iPad: `UITapGestureRecognizer` on the canvas view with `allowedTouchTypes` set to `.direct` (finger) only. The pen (`.pencil`) stays on ink.
- Android: `MotionEvent.getToolType()` is `TOOL_TYPE_FINGER`; the pen (`TOOL_TYPE_STYLUS`) goes to the ink layer.
- HarmonyOS: `TouchEvent` with `sourceTool` `Finger` versus `Pen`.

**Done when:**
- Tap to audible sound takes under 250 ms when the file is local.
- In a test with 50 taps on random strokes, playback starts within 100 ms of `at` minus lead-in all 50 times.
- A time link copied from a notebook and pasted into a markdown note on another platform plays from the same moment.

---

### AUD-03 Stroke replay modes

**Goal:** see what you were writing at each point during playback. Goodnotes added a dedicated view for this in 2026; OneNote can replay ink.
**Milestone:** M5

**Behavior**
1. During playback the user picks a mode in the audio panel. The choice is saved per notebook.
2. **Follow** (default): all ink is visible. Strokes from the last 3 seconds light up in the accent color, then fade back.
3. **Dim future**: ink not yet written at this moment is shown at 20% opacity. Ink already written looks normal.
4. **Build up**: only ink up to the current moment is visible. Strokes appear point by point at their real timing, so you watch the page take shape.
5. **Off**: no visual link, audio only.
6. With "Follow page" on, the app turns to the page with the current stroke, or the page from a `page` event.
7. Scrubbing the timeline updates the view immediately, including in Build up.
8. Ink without a timestamp (written before or after the recording) stays visible in every mode. In Build up it is visible by default, with a toggle to hide it.

**Settings:**
- Mode: **Follow**, Dim future, Build up, Off.
- Follow page: **on**.
- Future ink opacity: 10 to 50%, **20%**.
- Highlight duration in Follow: 1 to 10 s, **3 s**.
- Show untimestamped ink in Build up: **on**.

**Edge cases:**
- Page with more than 20,000 strokes: Build up draws per stroke instead of per point to hold 60 fps.
- Hidden layers stay hidden.
- Highlighter under text: the highlight uses an outline, not a fill, so the text stays readable.
- E-ink mode: no animation; only Dim future, stepping once per second.
- Accessibility: with Reduce Motion on, Build up steps once per second without smooth animation.

**Data:**
- Per-notebook setting in `book.json`, field `audioReplay: { "mode": "follow", "followPage": true }`.
- No new stroke data. Rendering reads `audio.at` plus per-point time.
- Syncs as part of `book.json` (CRDT).

**Platform notes**
- iPad: the Metal renderer gets a per-stroke uniform "visible until time t"; a fragment shader handles opacity and highlight.
- Android: same logic in the `androidx.graphics` renderer (front buffer and double buffer); opacity through `Paint.alpha` per batch.
- HarmonyOS: native rendering in the XComponent (OpenGL ES or Vulkan through the NDK) with the same shader logic as Android.

**Done when:**
- All four modes run at 60 fps on the typical reference tablets with a 5,000-stroke page.
- Scrubbing a 1-hour recording updates the page within 50 ms.
- The same recording gives the same appearance order on iPad, Android and HarmonyOS (automated test on render order in the core).

---

### AUD-04 Background and long recordings

**Goal:** a recording keeps going when you switch apps, the screen turns off, or you open a PDF in another window. Three-hour lectures must work without a break.
**Milestone:** M5

**Behavior**
1. The user starts a recording and leaves the app or turns off the screen. Recording continues.
2. The system shows that recording is active: a Live Activity with time and stop button on iPad, an ongoing notification with time, pause and stop on Android, a continuous-task notification on HarmonyOS.
3. When the user returns, the recording bar is back and new strokes get timestamps as usual.
4. An incoming call or another app taking the microphone pauses recording and adds an `interrupted` event to the metadata. After the call, recording resumes automatically (setting) or waits for the user.
5. After 4 hours the app asks whether to continue. Without an answer it keeps going up to the maximum length.
6. Recordings are stored internally in 30-minute chunks and merged into one `.m4a` on stop, so a crash only affects the last chunk.

**Settings:**
- Resume automatically after interruption: **on**.
- Ask after: 2 hours, **4 hours**, never.
- Maximum length: **8 hours**.

**Edge cases:**
- The system kills the app anyway (memory): the `.aac.part` file stays valid and the core repairs it on next launch.
- Bluetooth microphone drops: the app switches to the built-in microphone and logs a `route-change` event.
- Storage fills up during recording: see AUD-01.
- Starting a second recording while one is running (other notebook): the app asks to stop the current one first. Only one recording per device at a time.
- Notebook deleted on another device during recording: recording continues and is saved to a `Recovered/` folder after stop.

**Data:**
- As AUD-01, with extra `events`: `{ "type": "interrupted", "atMs": …, "reason": "call" }` and `{ "type": "route-change", "atMs": …, "to": "built-in" }`.
- Temporary chunks: `r_<ULID>.000.aac.part`, `r_<ULID>.001.aac.part`, … Deleted after the merge.

**Platform notes**
- iPad: `UIBackgroundModes` with `audio`. Interruptions via `AVAudioSession.interruptionNotification`, microphone changes via `routeChangeNotification`. Live Activity with ActivityKit, buttons through App Intents (`LiveActivityIntent`).
- Android: foreground service with `android:foregroundServiceType="microphone"` and the permissions `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_MICROPHONE`. The service starts while the app is in the foreground (Android 14 requirement). `POST_NOTIFICATIONS` for the notification. Detect interruptions with `AudioManager.AudioRecordingCallback` and `AudioRecordingConfiguration.isClientSilenced()`. Media buttons in the notification via Media3 `MediaSessionService`.
- HarmonyOS: continuous task via `backgroundTaskManager.startBackgroundRunning` with `BackgroundMode.AUDIO_RECORDING`, `"backgroundModes": ["audioRecording"]` in `module.json5`, and the permission `ohos.permission.KEEP_BACKGROUND_RUNNING`. Interruptions via the AudioCapturer `audioInterrupt` event. Controls via AVSession Kit.

**Done when:**
- A 3-hour recording with the screen off and airplane mode on succeeds on all three typical reference tablets with no gap over 100 ms.
- A simulated phone call pauses and resumes the recording, and the pause shows up in `events`.
- Battery use while recording with the screen off is under 5% per hour on the typical reference tablets.

---

### AUD-05 Playback speed and controls

**Goal:** listen back faster or slower without distorting voices (Noteful 0.5x, Notability, Goodnotes).
**Milestone:** M5

**Behavior**
1. The audio panel has play/pause, back 15 seconds, forward 15 seconds, speed, a timeline and the list of recordings.
2. The timeline shows markers: bookmarks (AUD-01), page turns and, when there is a transcript, speaker changes.
3. Speed comes in fixed steps: 0.5x, 0.75x, 1x, 1.25x, 1.5x, 1.75x, 2x and 3x. Pitch stays the same.
4. "Skip silence" jumps over stretches of more than 2 seconds without speech (using the VAD from AUD-08).
5. Controls also work from the lock screen, Control Center and headphones.
6. Audio keeps playing when you leave the notebook; a mini player stays visible at the bottom of the library.

**Settings:**
- Default speed: **1x**.
- Skip step: 5, 10, **15** or 30 seconds.
- Skip silence: **off**.
- Keep playing after leaving the notebook: **on**.

**Edge cases:**
- Speed on HarmonyOS: AVPlayer only supports fixed steps, so all platforms use the steps HarmonyOS supports.
- Recording without a transcript: skip silence uses VAD alone, which runs once on first use (a few seconds per hour of audio).
- Right-to-left: the timeline runs right to left and the back and forward buttons swap places.
- Two recordings at once: not possible; starting one stops the other.

**Data:**
- Last position per recording in `.inkstead/state/playback.json` (`{ "r_…": 754120 }`). Syncs with settings, so you can continue on another device.
- Speed and skip step in app settings (synced).

**Platform notes**
- iPad: `AVPlayer` with `rate` and `defaultRate`; `AVPlayerItem.audioTimePitchAlgorithm = .timeDomain`. Lock screen via `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter` (including `changePlaybackRateCommand`).
- Android: Media3 ExoPlayer with `setPlaybackSpeed` (pitch preserved by Sonic). `MediaSessionService` for the notification, lock screen and headphone buttons.
- HarmonyOS: `media.createAVPlayer()` with `setSpeed(media.PlaybackSpeed.SPEED_FORWARD_1_50_X)` and so on. AVSession Kit for controls outside the app.

**Done when:**
- Every speed step works on all three platforms with constant pitch (440 Hz test tone, deviation under 2%).
- A 15-second skip takes under 100 ms.
- Position saved on iPad, resumed on Android: difference under 1 second.

---

### AUD-06 Import, export and manage audio

**Goal:** attach an existing recording (say, from a phone) to a notebook, share recordings, and free up space (StarNote: audio import and export up to 120 minutes).
**Milestone:** M5

**Behavior**
1. Import: in the audio panel, "Import audio". Supported: M4A, AAC, MP3, WAV, FLAC, OGG/Opus.
2. The core converts to AAC-LC in M4A (M4A and AAC are kept as is) and creates an `r_….json`. Imported audio has no stroke timestamps.
3. Optional "Write along with import": the user plays the imported audio and writes. New strokes get a timestamp at the current playback position.
4. Export per recording: "Export audio" (M4A), "Export with transcript" (M4A plus `.vtt` and `.md`), or "Export as video" (after 1.0, see Q-AUD-11).
5. Manage: settings show how much space audio takes per notebook. The user can delete a recording (with or without its timestamps) or remove only the local copy ("Keep in cloud only").
6. Deleted recordings go to the library trash (see [07-library-and-search.md](07-library-and-search.md)) and can be restored for 30 days.

**Settings:**
- Remove local copies automatically after: **never**, 30, 90 or 365 days unplayed (only when safely on the sync server).
- Fetch audio from other devices: **always**, Wi-Fi only, only on playback.

**Edge cases:**
- File over 2 GB or longer than 12 hours: import refused with an explanation.
- Damaged file: the core decodes what it can and reports how many seconds are missing.
- DRM-protected file (e.g. purchased audiobooks): refused.
- Local copy removed, then played offline: the app says the recording is not on this device.

**Data:**
- As AUD-01; an imported recording gets `"source": "import"` and `"originalName": "lecture.mp3"` in `r_….json`.
- Removing the local copy keeps the file on the server and sets `"offloaded": true` in local state (`.inkstead/state/blobs.json`, not synced).

**Platform notes**
- iPad: import via `UIDocumentPickerViewController` (UTType `.audio`) and drag and drop. Convert with `AVAssetExportSession` to M4A where that beats the core.
- Android: Storage Access Framework (`ACTION_OPEN_DOCUMENT`, `audio/*`). Convert with `MediaExtractor` and `MediaCodec`, or in the core with `symphonia` when the codec is missing.
- HarmonyOS: `DocumentViewPicker` (Core File Kit). Convert with AVCodec Kit or in the core.

**Done when:**
- A 120-minute MP3 imports within 60 seconds on the typical reference tablets.
- Export with transcript produces three files that play together with subtitles in a regular media player (e.g. VLC).
- Removing the local copy and fetching it again gives a file with the same SHA-256.

---

### AUD-07 Voice notes in a chat view

**Goal:** quickly dictate something, like in a messaging app. Each voice note shows up as a message with audio and a transcript underneath (Niman, Obsidian 1.15).
**Milestone:** M5

**Behavior**
1. The sidebar has "Voice notes" with one conversation by default, "Inbox". The user can create more, for example per course or project.
2. A large microphone button sits at the bottom. Hold to record, release to send. Swipe left to cancel. Swipe up to lock the recording (hands-free).
3. A tap (instead of a hold) also starts a locked recording.
4. The message appears immediately with a waveform and length. The transcript follows within a few seconds (AUD-08), with a spinner while it runs.
5. During playback the current word is highlighted. Tapping a word jumps to that moment.
6. The user can also type or add a photo, which turns the conversation into a quick journal.
7. Long press on a message: copy, edit transcript, transcribe again (different model or language), move to note, make task (see [06-study-and-tasks.md](06-study-and-tasks.md)), delete.
8. "Move to note" pastes the audio embed and transcript into an existing or new markdown note.
9. Quick access without opening the app first: a widget and a lock screen shortcut start a voice note in the Inbox.

**Settings:**
- Voice notes folder: **`Voice notes/`**.
- Record by: **hold**, tap.
- Transcription language: **automatic** (see AUD-08), or fixed per conversation.
- Live transcript while recording: **off** (see AUD-08; uses more battery).

**Edge cases:**
- Recording shorter than 0.5 seconds: canceled, no message.
- No speech model downloaded: the message is saved with "Transcription is waiting for a speech model" and a button to download one.
- Mixed language (e.g. Dutch and Arabic in one message): see AUD-08, language switching per segment.
- Arabic transcript: each paragraph takes the direction of its first strong character (Unicode bidi), so Dutch and Arabic messages in one conversation both display correctly.
- Same conversation on two devices at once: messages are sorted by time. No conflicts, since each message is its own block.

**Data:**
- Each conversation is a plain markdown file: `Voice notes/Inbox.md`. Audio in `Voice notes/audio/2026-10-25 091402.m4a` with `.vtt` and `.json` next to it.
- Message format:

```markdown
<!-- inkstead:voice id=v_01JBA2M7 dur=42.3 lang=nl model=small-q5_1 -->
### Oct 25, 2026, 09:14
![[audio/2026-10-25 091402.m4a]]

Don't forget: the biology report is due Friday.
```

- The HTML comment is invisible in Obsidian and other editors. The audio embed plays in Obsidian.
- Sync: the markdown file is CRDT text; audio is a blob as in AUD-01.

**Platform notes**
- iPad: recording as in AUD-01. Widget with WidgetKit; lock screen and Control Center shortcut with `ControlWidget` (iPadOS 18+) and an App Intent `StartVoiceNoteIntent`. Haptics on start and stop with `UIImpactFeedbackGenerator`.
- Android: recording as in AUD-01. Widget with Jetpack Glance; shortcut via `TileService` (Quick Settings) and a launcher shortcut (`ShortcutManagerCompat`). Haptics with `HapticFeedbackConstants`.
- HarmonyOS: recording as in AUD-01. Service widget (Form Kit); haptics with `vibrator.startVibration`.

**Done when:**
- Release to visible message: under 200 ms.
- A 30-second message has a transcript within 10 seconds on the typical reference tablets with small-q5_1.
- A conversation with 500 messages scrolls at 60 fps.
- `Inbox.md` is readable and playable in Obsidian without plugins.

---

### AUD-08 On-device transcription with whisper.cpp

**Goal:** turn speech into text offline, in Dutch, English and Arabic plus every other language Whisper supports. Other apps put this behind a subscription and run it in the cloud. On-device is the default; your own API key is an opt-in alternative for devices that are too slow for long recordings.
**Milestone:** M5

**Behavior**
1. After a recording (AUD-01, AUD-07) or on request, the core queues a transcription job.
2. The core decodes the audio to 16 kHz mono PCM and runs Silero VAD (built into whisper.cpp). Only speech goes to the model.
3. Language: with "automatic", whisper.cpp detects the language per speech segment of up to 30 seconds, so a lecture that switches between Dutch and Arabic works segment by segment.
4. The core gives the model an initial prompt with words from the note: title, tags, headings and previously recognized terms. This helps with names and jargon.
5. The result is a list of segments with word timings (whisper.cpp token timestamps) and a confidence score per word.
6. Words with low confidence (below 0.5) get a dotted underline so the user knows what to check.
7. Long recordings produce the transcript in pieces while the rest is still running. The user can already read and search.
8. Live transcript (optional, voice notes only): every 3 seconds the core processes a sliding 10-second window and shows provisional text. One final pass runs after stop.
9. Ink-synced recordings are not transcribed live by default, so the pen and battery are not affected. The job runs after the recording or while charging.
10. Own API key (opt-in, Q-AUD-10): the user picks a connection from AUD-15 as the transcription engine. The core still runs VAD locally, cuts the speech into chunks at silences below the endpoint's size limit, and sends them to `POST {baseUrl}/audio/transcriptions` (OpenAI-compatible, `response_format=verbose_json`, word timestamps when the endpoint supports them). Each request goes through the AUD-20 consent sheet, which shows the recording length and upload size. The result is stored in the same `.vtt` format. Live transcript (step 8) stays on-device only.

**Settings:**
- Language: **automatic**, Dutch, English, Arabic, or any other Whisper language.
- Language switching per segment: **on**.
- Engine: **on device**, own API key (a connection from AUD-15). Separate from the language model engine.
- Model: see AUD-09. Default **small-q5_1**. With own API key: the endpoint's model name (e.g. `whisper-1`).
- Chunk size limit for own API key: **24 MB**.
- When: **right after recording**, only while charging, manual.
- Translate to English (Whisper feature): **off**.
- Use vocabulary from the note: **on**.
- CPU threads: **automatic** (performance cores minus one), 1 to 8.

**Edge cases:**
- Model missing: the job waits; a notice offers "Download model".
- Arabic dialects (e.g. Iraqi): quality is lower than for Modern Standard Arabic. The language picker says so plainly and recommends large-v3-turbo.
- Music or heavy noise: VAD finds little speech; the transcript stays empty with "No speech found".
- Repetition loops ("hallucinations") Whisper sometimes produces on silence: the core filters segments with a compression ratio above 2.4 or an average log probability below -1.0 and flags them.
- Heat or low battery (under 20% and not charging): the job pauses and resumes later from the last finished segment.
- App closed during a job: the job resumes on next launch or through the background task.
- Recorded and transcribed on device A: device B gets the transcript through sync and does not redo the work.
- Own API key without word timestamps: the core spreads each segment's words evenly over its time span and marks the cue as approximate.
- Own API key fails or the user declines consent: the job pauses with "Transcribe on this device?". Finished chunks are kept; nothing is resent automatically.
- Recording in a note tagged `#private` or in an encrypted folder: excluded from external engines (AUD-20), so it is transcribed on the device.

**Data:**
- Transcript: `r_<ULID>.vtt` next to the recording, in WebVTT. Word timings as inline timestamps, speakers as `<v>` labels, metadata in a `NOTE` block:

```
WEBVTT

NOTE inkstead engine=local model=small-q5_1 lang=auto created=2026-10-25T10:02:11Z

00:12:34.120 --> 00:12:38.900
<v Speaker 1><00:12:34.120>The <00:12:34.300>nucleus <00:12:34.910>contains <00:12:35.200>the <00:12:35.350>DNA.
```

- `engine` is `local` or `api:<connection name>`.
- Per-word confidence and per-segment language in `r_<ULID>.transcript.json` (derived, not needed to read the transcript).
- Sync: after the first transcription the transcript becomes a CRDT document (a list of cues), so edits from two devices merge. The core rewrites the `.vtt` after every change.

**Platform notes**
- iPad: whisper.cpp with Metal for the decoder and the Core ML encoder (`ggml-<model>-encoder.mlmodelc`) on the Neural Engine. The Core ML encoder downloads together with the model.
- Android: whisper.cpp on the CPU with NEON and, where available, `dotprod` and `i8mm` (picked at load time). Vulkan backend as an option after testing per GPU family. Long jobs as a foreground service of type `mediaProcessing`.
- HarmonyOS: whisper.cpp on the CPU (aarch64, NEON), built with the OpenHarmony NDK as part of the core. NPU acceleration through Neural Network Runtime is a research item after 1.0. Core Speech Kit is not used because it has no on-device Dutch or Arabic.

**Done when:**
- Speed with small-q5_1 on 10 minutes of Dutch lecture audio:
  - iPad (A16): real-time factor at least 8x.
  - Galaxy Tab S9 FE: real-time factor at least 2x.
  - MatePad 11.5 S: real-time factor at least 2x.
- Speed with base-q5_1 on the minimum reference tablets: real-time factor at least 2x.
- Quality: word error rate (WER) on the fixed Inkstead test set (30 minutes per language, NL, EN, AR) is within 1 percentage point of the whisper.cpp CLI with the same model. Targets with small-q5_1: NL ≤ 15%, EN ≤ 10%, AR (standard) ≤ 30%. With large-v3-turbo-q5_0: NL ≤ 8%, EN ≤ 6%, AR ≤ 18%.
- Word timings are within 200 ms of the hand-marked time for 90% of words.
- With the on-device engine, no network connection at all during transcription (checked with a network monitor in the UI test).
- With own API key, a 2-hour recording transcribes through a fake OpenAI-compatible server, every chunk passes the consent sheet and appears in the AI log, and the `.vtt` matches the on-device format.

---

### AUD-09 Speech models: sizes and on-demand download

**Goal:** keep the app small. The user picks how large and accurate the speech model is and downloads it only when needed.
**Milestone:** M5

**Behavior**
1. The first time transcription is needed, the app shows three recommended models with the space they need. The recommendation depends on device memory.
2. "More models" lists everything supported:

| Name in app | Model | Size (approx.) | RAM (approx.) | Recommended for |
|---|---|---|---|---|
| Very fast | tiny-q5_1 | 32 MB | 0.2 GB | English only, old devices |
| Fast | base-q5_1 | 60 MB | 0.3 GB | minimum tablets |
| **Standard** | small-q5_1 | 190 MB | 0.7 GB | most tablets |
| Accurate | large-v3-turbo-q5_0 | 575 MB | 1.6 GB | 6 GB RAM and up; dialects |
| Very accurate | medium-q5_0 | 540 MB | 1.4 GB | slower than turbo, only if turbo falls short |
| English | base.en-q5_1, small.en-q5_1 | 60 / 190 MB | as above | English only, slightly more accurate |

   On iPad each model also gets a Core ML encoder (roughly 15 to 60% of the model size on top).
3. Downloads run in the background with progress and can pause and resume. The app stays usable.
4. After download the core checks the SHA-256 against a signed model manifest (Ed25519, public key in the app). A wrong hash deletes the file.
5. The manifest lists per model: name, version, size, hash, license, languages, minimum RAM and download URLs (our own mirror first, then the official whisper.cpp archive).
6. "Settings > Speech and AI > Models" shows every model, its size and when it was last used. One tap deletes it.

**Settings:**
- Download over Wi-Fi only: **on**.
- Default transcription model: **small-q5_1** (or the device recommendation).
- Suggest deleting models unused for 90 days: **on**.

**Edge cases:**
- Not enough free space: the app shows how much is needed and offers a smaller model.
- Not enough RAM for the chosen model: the app refuses it with an explanation and suggests the next smaller one.
- Download interrupted: resumes with HTTP Range from the last byte.
- No internet: the list shows "Not available offline"; downloaded models keep working.
- Mirror unreachable: falls through to the next URL in the manifest.
- New model version in a new manifest: the app tells the user but never replaces a model automatically.
- Organization or school that blocks downloads: a managed setting (MDM on iPad, managed configuration on Android) can set a custom download URL or turn downloads off.

**Data:**
- Models in app storage, not in the library:
  - iPad: `Application Support/Models/whisper/`, with `isExcludedFromBackupKey`.
  - Android: `filesDir/models/whisper/`, excluded in `dataExtractionRules`.
  - HarmonyOS: `context.filesDir + '/models/whisper/'`.
- Model registry: `models.json` in the same folder (name, version, hash, last used).
- Models do not sync. The default model choice does sync as a preference; each device downloads on its own.

**Platform notes**
- iPad: background download with `URLSessionConfiguration.background`. Check memory with `os_proc_available_memory()`.
- Android: download with WorkManager (`CoroutineWorker` with `setForeground`, type `dataSync`) and OkHttp with Range headers. Memory via `ActivityManager.getMemoryInfo()`.
- HarmonyOS: background download with `request.agent` (Basic Services Kit), mode `BACKGROUND`. Memory via `hidebug.getSystemMemInfo()` or the device's system info.

**Done when:**
- The app download without models is under 80 MB on all platforms.
- A small-q5_1 download interrupted halfway resumes and ends with the correct hash.
- A tampered model file is rejected (test with one changed byte).
- large-v3-turbo is not offered on a tablet with 3 GB RAM.

---

### AUD-10 Speaker recognition

**Goal:** see who said what in a meeting or interview. Labels like "Speaker 1" and "Speaker 2" that the user can rename.
**Milestone:** M5

**Behavior**
1. In the transcript the user picks "Identify speakers", or turns it on as the default.
2. The core runs speaker diarization with sherpa-onnx: a segmentation model (pyannote segmentation 3.0, MIT) and a speaker embedding model (3D-Speaker, Apache-2.0), followed by clustering.
3. The user can set the number of speakers or leave it on automatic.
4. Every transcript segment gets a label. Speaker changes show as markers on the timeline (AUD-05).
5. Tap a label to name the speaker ("Teacher"). All segments for that speaker get the name.
6. A misassigned segment can be dragged to another speaker or reassigned from the menu.

**Settings:**
- Identify speakers: **off** (on per recording, or as default).
- Number of speakers: **automatic**, 2 to 10.

**Edge cases:**
- One speaker (lecture): diarization yields one cluster and the app shows no labels.
- Crosstalk: the segment goes to the speaker with the highest score. Overlap is not shown separately in 1.0.
- Very short utterances (under 1 second): merged into the previous speaker.
- Diarization models missing: downloaded together (about 40 MB) under the same rules as AUD-09.
- Speaker names apply per recording. Recognizing the same voice across recordings is not in 1.0.

**Data:**
- In the `.vtt` as `<v Teacher>` per cue. The label-to-name mapping lives in `r_<ULID>.transcript.json` (`"speakers": { "S1": "Teacher", "S2": "Speaker 2" }`).
- Speaker embeddings are not stored (privacy). Running recognition again recomputes them.
- Sync: through the CRDT transcript (AUD-08).

**Platform notes**
- iPad: sherpa-onnx in the core with ONNX Runtime; Core ML execution provider where it is faster.
- Android: sherpa-onnx in the core with ONNX Runtime on the CPU (NNAPI is deprecated and not used).
- HarmonyOS: sherpa-onnx in the core with the OpenHarmony build of ONNX Runtime (sherpa-onnx supports HarmonyOS).

**Done when:**
- Diarization error rate (DER) on the 2 to 4 speaker test set is below 20%.
- Diarizing 1 hour of audio takes under 5 minutes on the typical reference tablets.
- Naming a speaker updates all cues immediately and shows on another device within 1 second.

---

### AUD-11 View, edit and link transcripts

**Goal:** read the transcript next to your notes, fix mistakes, and pull passages into your note.
**Milestone:** M5

**Behavior**
1. In a notebook the transcript button opens a side panel (right side; left in right-to-left). It shows the transcript with times and speakers.
2. During playback the panel scrolls along and highlights the current word.
3. Tapping a word jumps to that moment in the audio. Ink follows the replay mode (AUD-03).
4. Strokes selected on the page (lasso) highlight the part of the transcript spoken while they were written.
5. Editing: double-tap a sentence to edit it. Word timings are kept; a new word gets the time of the previous one.
6. Select text and "Insert as text box" to place it on the page as a text box with a time link.
7. "Search transcript" searches this recording; matches also show on the timeline.
8. "Export transcript" produces markdown (times as links), plain text, WebVTT or SRT.

**Settings:**
- Show times: **per paragraph**, per sentence, never.
- Panel text size: follows the system setting (Dynamic Type, Android font scale, HarmonyOS font scale).
- Start a new paragraph after pauses longer than: 1, **2**, 4 seconds.

**Edge cases:**
- Transcript still running: the panel shows what is ready plus a progress bar.
- Editing on two devices at once: the CRDT merges at word level.
- Transcribing again after edits: the app warns that manual fixes will be lost and keeps the old version in version history.
- Arabic text in a Dutch transcript: each cue gets its own direction (`dir="auto"` behavior).

**Data:**
- As AUD-08. Edits go through the CRDT and are written to the `.vtt`.
- A text box taken from the transcript gets `"source": { "rec": "r_…", "fromMs": 754120, "toMs": 761800 }` in `.inkj`.

**Platform notes**
- iPad: SwiftUI `List` with `ScrollViewReader` for auto-scroll; `TextField` per cue for editing.
- Android: Compose `LazyColumn` with `animateScrollToItem`; editing with `BasicTextField`.
- HarmonyOS: ArkUI `List` with `Scroller.scrollToIndex`; editing with `TextInput`.

**Done when:**
- A 3-hour transcript (about 25,000 words) opens in under 1 second and scrolls at 60 fps.
- A one-word fix reaches the other device and the `.vtt` within 1 second.
- Lasso on strokes highlights the right transcript passage (test with 20 fixed selections).

---

### AUD-12 Handwriting to text

**Goal:** convert handwriting to typed text to copy, share or use in a markdown note. Search (AUD-14) and flashcards ([06-study-and-tasks.md](06-study-and-tasks.md)) also depend on it.
**Milestone:** M5. **Android: deferred** until the core engine exists. The one Android build carries no ML Kit (PLT-03, decided 11 December 2026), so Android has no recognizer for now: "To text", "Recognize this page", background recognition and live math from handwriting stay hidden. Recognized text that syncs in from another device is still searched and read aloud. `HandwritingReaders.platform` is the seam the core engine plugs into.

**Behavior**
1. The user lassos handwriting and picks "To text".
2. The app shows a preview of the recognized text. Low-confidence words are underlined; tapping shows alternatives.
3. Options: "Copy", "Replace with text box" (the handwriting becomes a text box in the same spot and the strokes go to the page trash), "Insert into note" and "Share".
4. Background recognition: each page is recognized automatically once the user stops writing for 5 seconds. That result is only for search and stays hidden unless the user picks "Show recognized text".
5. Engine choice per platform and language. The core asks the platform adapter which languages it supports and uses it when it covers the language. Otherwise it falls back to the core engine.

| Platform | First choice | Covers | Core fallback |
|---|---|---|---|
| iPad | Apple Vision, `VNRecognizeTextRequest` (`.accurate`) or `RecognizeTextRequest` (Swift API), on a rasterized image of the strokes | languages from `supportedRecognitionLanguages()`; varies by iPadOS version | PaddleOCR PP-OCRv5 |
| Android (one build for every store) | core engine (deferred: not built yet) | | PaddleOCR PP-OCRv5 |
| HarmonyOS | Core Vision Kit, `textRecognition.recognizeText`, on a rasterized image | languages per the API version docs (mainly Chinese and English) | PaddleOCR PP-OCRv5 |

6. Rasterizing: the core draws the strokes black on white at 2x scale, without paper background or highlighter, so one image works for every image engine. The engine returns words with bounding boxes, and the core maps each box to the strokes inside it.
7. Arabic handwriting: the core engine uses PaddleOCR's Arabic model. Reading direction is decided per line.

**Settings:**
- Recognition languages: **app and keyboard languages** (default NL, EN, AR), or manual.
- Recognize automatically for search: **on**.
- Engine: **automatic**, core engine only (for identical results on every platform).
- Ignore highlighter and shapes when recognizing: **on**.

**Edge cases:**
- Drawing, not text: the engine returns little or nothing and the app says "No text found".
- Handwriting on a PDF: only the ink is recognized; PDF text comes from the PDF itself (see [04-pdf-and-epub.md](04-pdf-and-epub.md)).
- Math: handed to AUD-18 when the core detects formula symbols (lots of `=`, fractions, exponents).
- Slanted or curved text: the core deskews the selection based on the dominant stroke direction.
- Pages recognized on another platform: the result arrives through sync. "Recognize again" uses the current device's engine.

**Data:**
- Per page, `p-<ULID>.text.json` next to `p-<ULID>.inkj`:

```json
{
  "format": "inkstead-text/1",
  "engine": "apple-vision", "engineVersion": "3",
  "lang": ["nl"],
  "inkHash": "c41a…",
  "words": [
    { "text": "celkern", "alt": ["celkem", "cel kern"], "conf": 0.91,
      "bbox": [120.5, 340.0, 210.2, 372.8], "strokes": ["s_01JB…", "s_01JC…"] }
  ]
}
```

- `inkHash` is the hash of the strokes at recognition time. If it no longer matches, the result is stale and the core recognizes again.
- Optionally (setting), the recognized text is written invisibly into `p-<ULID>.svg` (`<text>` with `fill-opacity="0"`) so search tools outside Inkstead can find the handwriting too.
- Sync: `p-<ULID>.text.json` is a derived file and travels as a blob, so other devices do not have to recompute it.

**Platform notes**
- iPad: Vision with `recognitionLevel = .accurate`, `usesLanguageCorrection = true`, `recognitionLanguages` from the setting. Rasterize with `UIGraphicsImageRenderer` or the Metal renderer into a `CVPixelBuffer`.
- Android: the core engine, once it exists (deferred). Until then `HandwritingReaders.platform` is null and every control that needs a recognizer stays hidden. ML Kit Digital Ink was used before 11 December 2026 and was removed with Google Play services (PLT-03); pages it recognized keep their `mlkit-digital-ink` results.
- HarmonyOS: `textRecognition.recognizeText` from `@kit.CoreVisionKit` with a `PixelMap` from the rasterizer. Languages the API does not support go to the core.

**Done when:**
- Recognizing a 50-word lasso selection takes under 1.5 seconds on the typical reference tablets.
- On the Inkstead handwriting test set (200 lines per language, 10 writers), character error rate (CER) is NL ≤ 8%, EN ≤ 6% with the first-choice engine, and AR ≤ 20% with the core engine.
- The core engine gives exactly the same output for the same page on iPad, Android and HarmonyOS (deterministic test).
- The Android build contains no ML Kit code (`checkNoGoogleServices`, PLT-03).

---

### AUD-13 OCR on images, scans and PDFs

**Goal:** extract text from photos, scans and scanned PDFs so you can search, select and highlight it (Goodnotes, OneNote, StarNote, Niman).
**Milestone:** M5

**Behavior**
1. After an image or PDF is imported, the core checks each page for an existing text layer. Pages without one go into the OCR queue.
2. The file shows "Recognizing text: 12 of 40 pages", with a pause option.
3. After OCR the user can select, highlight and search text as in a regular PDF (see [04-pdf-and-epub.md](04-pdf-and-epub.md)).
4. "Scan document" (camera) produces a deskewed scan and runs OCR right away.
5. "Copy text from image": long press on an image in a note.
6. Export as "searchable PDF" creates a copy with an invisible text layer. The original is untouched.
7. Engines follow the same approach as AUD-12, tuned for printed text.

| Platform | First choice | Core fallback |
|---|---|---|
| iPad | Apple Vision (`VNRecognizeTextRequest`, and from iPadOS 26 `RecognizeDocumentsRequest` for structure such as tables and lists) | PaddleOCR PP-OCRv5; Tesseract 5 |
| Android (one build for every store) | core engine (deferred: not built yet, DOC-13) | PaddleOCR PP-OCRv5; Tesseract 5 |
| HarmonyOS | Core Vision Kit `textRecognition` | PaddleOCR PP-OCRv5; Tesseract 5 |

   Android: deferred until the core engine exists. The one Android build carries no ML Kit (PLT-03, 11 December 2026), so scans save without text and Recognize text stays hidden. Text recognized on another device syncs in and is found.

**Settings:**
- OCR automatically after import: **on**.
- Languages: **NL, EN, AR**; more available from the core engine.
- Only while charging for more than: **50 pages**.

**Edge cases:**
- 1,000-page PDF: OCR runs in the background in reading order (the open page first).
- Mixed page (part text layer, part image): only the image regions go through OCR.
- Protected PDF without copy permission: local OCR for search is allowed; copying follows the PDF's permissions.
- Handwritten scans: get the AUD-12 image route when printed OCR returns low confidence.
- Bidirectional text on one page (Arabic and Dutch): the core decides direction per line.

**Data:**
- Per PDF, `Chapter3.pdf.ocr.json` next to the file (page, words, boxes, language, engine, hash of the page image).
- Per image in a note: `image.png.ocr.json` next to the image.
- Sync: as a blob, like `p-<ULID>.text.json`.

**Platform notes**
- iPad: Vision; scanning with `VNDocumentCameraViewController` (VisionKit).
- Android: the core engine once it exists (`PictureReaders.platform`, `NativeOcr`; deferred); scanning with Inkstead's own camera (CameraX), crop fixed in review. No ML Kit and no Google Play services document scanner (PLT-03).
- HarmonyOS: Core Vision Kit; scanning with the Vision Kit document scanner (`DocumentScanner`).

**Done when:**
- OCR of a scanned A4 page takes under 1 second (first choice) and under 3 seconds (core engine) on the typical reference tablets.
- Character error rate on the printed test set (100 pages per language): NL and EN ≤ 2%, AR ≤ 6%.
- A searchable PDF export is searchable in other readers (e.g. Adobe Acrobat Reader, Apple Preview).

---

### AUD-14 Search in handwriting and transcripts

**Goal:** one search field that also finds handwriting, scanned text and spoken words, with the spot on the page or the moment in the audio (Goodnotes, Notability, StarNote).
**Milestone:** M5

**Behavior**
1. The user types in the global search field (see [07-library-and-search.md](07-library-and-search.md)). Hits from handwriting, OCR and transcripts appear among the regular results, each with an icon (pen, scan, waveform).
2. A handwriting hit shows a thumbnail of that part of the page with the word boxed. Tapping opens the page with the word highlighted.
3. A transcript hit shows the sentence with the word in bold and the time. Tapping opens the recording at that moment, with the page in replay mode.
4. Inside a notebook, "Search this book" highlights all hits on its pages, with next and previous.
5. Search allows for recognition errors: engine alternatives (`alt`) are searched too, at a lower weight.
6. Optional "Search by meaning" also finds notes on the same topic without the same word, using local embeddings (AUD-17).

**Settings:**
- Search handwriting: **on**.
- Search transcripts: **on**.
- Include alternatives: **on**.
- Search by meaning: **off** (needs an embedding model, see AUD-15).

**Edge cases:**
- Page not recognized yet: search says "3 pages are still being recognized" and updates the results.
- Arabic: the core normalizes at index and query time: strip tashkeel (U+064B to U+0652) and tatweel (U+0640), map أ إ آ to ا and ى to ي. ة and ه stay distinct, with a setting to treat them as equal.
- Dutch: case and accents are ignored (café finds cafe).
- Partial words: "kern" also finds "celkern" through a trigram index.
- Index lost or damaged: it can always be rebuilt from `p-<ULID>.text.json`, `.ocr.json` and `.vtt`, without recognizing again.

**Data:**
- In the search index (`index.sqlite` (app-private storage, ORG-08), SQLite FTS5, rebuildable):
  - `ink_fts(doc, page, word_id, text, alt)` with tokenizer `unicode61 remove_diacritics 2`, plus a second table with tokenizer `trigram`.
  - `transcript_fts(rec, cue_start_ms, cue_end_ms, speaker, text)`.
  - Position tables with boxes and stroke references, joined on `word_id`.
- The index itself does not sync; the source files do.

**Platform notes**
- All three: search logic and index live entirely in the core. The platform only shows results and draws the highlight on the page.
- iPad: optionally, notes are also added to Spotlight through Core Spotlight (`CSSearchableItem`) with the recognized text. Off by default (privacy).
- Android: no system index; in-app search only.
- HarmonyOS: no system index in 1.0.

**Done when:**
- Searching a library with 10,000 handwritten pages and 200 hours of transcript returns first results in under 150 ms on the typical reference tablets.
- On the AUD-12 test set, search finds at least 90% of clearly written words (recall) when typed exactly.
- Searching "مدرسة" also finds "مَدْرَسَة" and "مدرسه" (with the ة setting on).
- A fully rebuilt index gives the same results as the old one.

---

### AUD-15 AI engine: local model or own API key

**Goal:** one place that decides which language model Inkstead uses for summaries, questions and quiz questions, and that holds the connections transcription can use (AUD-08). Local and offline by default. Anyone who wants can use their own API key with a provider of their choice, through an OpenAI-compatible or custom adapter. Inkstead is not tied to any provider.
**Milestone:** M5

**Behavior**
1. In "Settings > Speech and AI > Language model" the user picks an engine:
   - **Local model** (recommended default): a GGUF model run by llama.cpp in the core.
   - **System model** (optional, where available): the on-device model the operating system provides.
   - **Own API key**: any provider, through an OpenAI-compatible adapter (base URL, model name, key) or a custom adapter.
   - **Own server**: an OpenAI-compatible endpoint on your own network, for example the llama.cpp server on your computer. No key needed.
   - **Off**: all AI features hidden (the same as turning AI features off, AUD-22).
2. Local model: the app shows a short catalog from the signed model manifest (as in AUD-09). To get into the catalog, a model needs an open license that allows commercial use (preferably Apache-2.0 or MIT), good results in NL, EN and AR on the Inkstead test set, and Q4_K_M quantization or better.

| Class | Parameters | Size (Q4_K_M, approx.) | RAM | Offered from |
|---|---|---|---|---|
| Small | 0.5 to 1.5 billion | 0.4 to 1.1 GB | 1 to 1.6 GB | 4 GB RAM |
| **Standard** | 2 to 4 billion | 1.5 to 2.5 GB | 2.5 to 3.5 GB | 6 GB RAM |
| Large | 7 to 9 billion | 4.5 to 5.5 GB | 6 to 7 GB | 12 GB RAM |

   Plus a small multilingual embedding model (100 to 600 MB) for search by meaning and questions (AUD-14, AUD-17).
3. Own API key: the user enters a connection name, base URL, model name and key. "Test connection" sends one short prompt ("Reply with OK") and shows the answer.
4. The adapter speaks the OpenAI-compatible protocol: `POST {baseUrl}/chat/completions` with streaming over server-sent events, and `POST {baseUrl}/embeddings` for vectors. A custom adapter is a small JSON file describing the request and response shape (paths, headers, fields), so any provider can be connected without a new app release.
5. Each feature can use its own engine. By default they all share one.
6. Answers stream in word by word. "Stop" cancels.

**Settings:**
- Engine: **Off** until AI features are turned on (AUD-22); then **Local model** if the device has enough memory, otherwise **Off** with an explanation.
- Local model: **the catalog default for this device**.
- Local context length: **8,192 tokens** (2,048 to 32,768, capped by memory).
- Temperature: **0.3** for summaries and questions.
- Consent for an external engine: **ask on every request**, ask once per session, ask once per note. There is no "never ask".
- Sync the key to other devices: **off**.

**Edge cases:**
- Out of memory while loading: the core catches the error, unloads the model and suggests a smaller class.
- App backgrounded during a long answer: local generation stops cleanly and does not resume (the partial answer is marked "interrupted"). An external request finishes if the system allows it.
- External engine unreachable or key invalid: a clear error (HTTP status and the error field from the response). No silent fallback to another external engine, but the app offers "Try locally?".
- Cost: with an external engine, Inkstead shows how many tokens will be sent so the user can estimate cost.
- System model does not support a language: the app falls back to the local model and says so.
- No model fits (minimum tablets): AI features show "Not available on this device; use your own server or API key".

**Data:**
- Engine settings (without the key) in app settings, synced: `{"engine":"openai-compatible","name":"My connection","baseUrl":"https://…/v1","model":"…"}`.
- The key lives only in the device's secure storage.
- Custom adapters as JSON in `.inkstead/ai/adapters/<name>.json` (no secrets), synced.
- Local models as in AUD-09, folders `models/llm/` and `models/embed/`.

**Platform notes**
- iPad: llama.cpp with Metal. Entitlement `com.apple.developer.kernel.increased-memory-limit` for models over 2 GB. System model: the Foundation Models framework (`LanguageModelSession`) on devices with Apple Intelligence, availability via `SystemLanguageModel.default.availability`. Key in the Keychain (`kSecClassGenericPassword`, `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`).
- Android: llama.cpp on the CPU (NEON, `dotprod`, `i8mm`) and the OpenCL backend on Adreno GPUs after testing. No system model: ML Kit GenAI (Gemini Nano) was removed with Google Play services on 11 December 2026 (PLT-03); the local model, the person's own key and own server remain. Key encrypted with an AES-GCM key from the Android Keystore, stored in DataStore.
- HarmonyOS: llama.cpp on the CPU through the core. No system model in 1.0. Key in Asset Store Kit (`asset.add` with `Accessibility.DEVICE_UNLOCKED`), backed by Universal Keystore Kit.

**Done when:**
- With the default local model and a 2,000-token input: first token within 3 seconds and at least 10 tokens per second on the iPad (A16); first token within 6 seconds and at least 5 tokens per second on the Galaxy Tab S9 FE and MatePad 11.5 S.
- The OpenAI-compatible adapter works with at least three different servers in the test suite, including the llama.cpp server.
- With "Local model" the app makes no network connection at all during AI features (network monitor in the UI test).
- The key appears nowhere in the library, logs or sync data (automated search for a test key).

---

### AUD-16 Summaries

**Goal:** summarize a long note, a recording or a PDF chapter (Notability, Goodnotes AI, Copilot in OneNote).
**Milestone:** M5

**Behavior**
1. In the menu of a note, recording or selection, the user picks "Summarize".
2. The app shows which engine will be used and, for an external engine, the AUD-20 consent sheet with a preview of what will be sent.
3. The core gathers the text in reading order: markdown, recognized handwriting (AUD-12), OCR (AUD-13) and transcript (AUD-08).
4. If the text does not fit the context, the core summarizes in chunks first (about 3,000 tokens with 200 tokens overlap), then summarizes the summaries.
5. Formats: "Short" (3 to 5 sentences), "Key points" (bullets), "Detailed" (per heading), "Action items" (tasks with name and date when mentioned).
6. The summary appears in a panel with source references: each sentence has a small number that jumps to the spot in the note or the moment in the audio.
7. "Insert" puts the summary at the top of the note in a callout (`> [!summary]`) or in a new note linking to the source. Action items can become tasks directly ([06-study-and-tasks.md](06-study-and-tasks.md)).
8. The summary uses the language of the source by default.

**Settings:**
- Default format: **Key points**.
- Summary language: **same as source**, or fixed NL, EN, AR.
- Show source references: **on**.

**Edge cases:**
- Empty or very short note (under 100 words): the app says a summary adds little, but runs it if the user insists.
- Note with only drawings: "No text found to summarize."
- Invalid source reference (the model invents a number): the core checks every number against the real chunks and drops invalid ones.
- Right-to-left: an Arabic summary is right-aligned and source numbers follow reading direction.
- Encrypted note (see [08-sync.md](08-sync.md)): summarizing with an external engine is blocked; local is allowed.

**Data:**
- Nothing is stored unless the user picks "Insert". Then it becomes plain markdown in the note.
- On insert, an HTML comment records provenance: `<!-- inkstead:ai engine=local model=… date=2026-10-25 -->`.

**Platform notes**
- All three: logic in the core (chunking, prompts, source checks). The platform shows the panel and the stream.
- iPad: `.sheet` or side panel in SwiftUI.
- Android: `ModalBottomSheet` or side panel in Compose.
- HarmonyOS: `bindSheet` in ArkUI.

**Done when:**
- A "Key points" summary of a 2,000-word note finishes within 30 seconds with the default local model on the typical reference tablets.
- In a test with 30 notes, at least 95% of source numbers point to a chunk that actually contains the claim (manual check).
- With "Local model", summarizing works in airplane mode.

---

### AUD-17 Ask questions about your notes

**Goal:** ask plain-language questions about one note or your whole library and get answers that cite their sources (Notability: chat with all your notes; Copilot).
**Milestone:** M5

**Behavior**
1. The user opens "Ask" from a note (scope: this note), a folder (scope: this folder) or the library (scope: everything). The scope is visible and can be changed.
2. The user types or speaks a question (speech via AUD-08).
3. The core retrieves the best chunks with hybrid search: FTS5 keywords (BM25) plus vectors from the embedding model, merged with reciprocal rank fusion. Top 8 by default.
4. The model gets only those chunks and the question, with instructions to answer from the chunks alone and cite them.
5. The answer appears with source cards below it. Tapping a card opens the note at the right spot, the page with the handwriting, or the recording at the right moment.
6. If the answer is not in the notes, the model says so. The core checks that every answer has at least one valid source and adds a warning if not.
7. Follow-up questions use the conversation as context. "New chat" clears it.
8. A chat can be saved as a markdown note.

**Settings:**
- Default scope: **current note**.
- Number of source chunks: 4, **8**, 16.
- Save chats automatically: **off**.
- Maintain vector index: **on when an embedding model is present**; updates only while charging when there are more than 1,000 new chunks.

**Edge cases:**
- Vector index not ready: the app uses keywords only and says so.
- Scope "everything" with an external engine: the consent sheet lists which chunks from which notes will be sent, and the user can uncheck chunks.
- Notes tagged `#private` or in an encrypted folder: never sent to an external engine, not even as a source. Local use is allowed unless the user turns that off.
- Arabic question about Dutch notes: the embedding model is multilingual; the answer comes in the language of the question.

**Data:**
- Vectors in `vectors.sqlite` (app-private storage) with `sqlite-vec` (table `chunk_vec(chunk_id, embedding float[N])`), rebuildable, not synced.
- Chunks with their source (file, heading or page, box or time) in `index.sqlite` (app-private storage, ORG-08).
- Saved chats as markdown in `AI chats/` with source links as wikilinks.

**Platform notes**
- All three: retrieval, prompts and source checks in the core.
- iPad: chat view in SwiftUI; voice input through the AUD-07 button.
- Android: chat view in Compose.
- HarmonyOS: chat view in ArkUI.

**Done when:**
- Chunk retrieval in a library of 20,000 notes takes under 300 ms.
- On a fixed question set (50 questions about a test library, NL, EN, AR), the correct source chunk is in the top 8 for at least 85% of questions.
- For questions whose answer is not in the library, the model says it does not know in at least 80% of cases.
- A chunk from a note tagged `#private` never reaches an external engine (automated test with a fake server).

---

### AUD-18 Math recognition

**Goal:** turn a handwritten formula into LaTeX, render it cleanly, evaluate it or solve an equation (Notability, Goodnotes Math Assist).
**Milestone:** M5

**Behavior**
1. The user lassos a handwritten formula and picks "Math".
2. The core rasterizes the strokes and runs an image-to-LaTeX model (ONNX via ONNX Runtime). The result appears as a rendered formula (KaTeX) with the LaTeX source below it.
3. The user can edit the LaTeX directly and the rendering updates.
4. Options:
   - "Insert as formula": a formula object on the page, or `$$…$$` in a markdown note.
   - "Copy LaTeX".
   - "Evaluate": for an expression without unknowns, for example `\frac{3}{4} + 2^5`.
   - "Solve": for an equation with one unknown. Linear and quadratic exactly; otherwise numerically (Newton and bisection), listing every solution found in a range.
   - "Graph": opens AUD-19 with the formula.
5. Live mode (optional): write `=` after an expression and wait 1 second. The app writes the answer after the `=` in a light color, in your handwriting style (as Notability does). Tap to confirm. With variables and answers that update, this grows into AUD-21.
6. Supported in 1.0: numbers, + − × ÷, fractions, powers, roots, parentheses, sin, cos, tan, log, ln, π, e, absolute value, simple sums and integrals (recognized and rendered only, not evaluated).

**Settings:**
- Live evaluation after `=`: **off**.
- Decimal places: **4**.
- Angles: **radians**, degrees.
- Decimal separator: **follows the language** (comma for NL, period for EN; for AR the Arabic decimal separator `٫` or a period, per system setting).

**Edge cases:**
- Unreadable formula: the app shows its best guess and two alternatives.
- Multi-line formula (system of equations): recognized and rendered in 1.0; solving only for a single equation.
- Division by zero or undefined: "Undefined".
- Right-to-left: formulas are always left to right, also in an Arabic note (as in Arabic textbooks that use Latin notation). Right-to-left Arabic math notation is out of scope for 1.0.
- Model not downloaded: same rules as AUD-09 (about 100 to 300 MB).

**Data:**
- Formula object in `p-<ULID>.inkj`: `{ "type": "math", "latex": "\\frac{3}{4}+2^5", "bbox": [...], "fromStrokes": ["s_…"] }`. The original strokes are kept (hidden) so "back to handwriting" works.
- In markdown: plain `$$\frac{3}{4}+2^5$$`.
- Sync: part of the page CRDT.

**Platform notes**
- All three: recognition (model) and evaluation (our own parser and solver in Rust) in the core. Formulas render with the same KaTeX view as the markdown editor (see [03-markdown.md](03-markdown.md)).
- All three: the model runs in the core with tract, the pure Rust ONNX runtime the speaker model (AUD-10) already uses, on the CPU. No platform library, so every build has it, the Android build that F-Droid builds from source included. (The plan named ONNX Runtime with Core ML on iPad; tract was chosen so that a build from source works the same, and the measured speed is enough.)
- Without the model, "Math" still works where the platform has a handwriting recognizer: Vision on iPad and Core Vision Kit on HarmonyOS read the strokes as text and the core turns the words into LaTeX. Android has no handwriting recognizer until the core engine comes (AUD-12, deferred), so it reads handwritten formulas only with the model.

**Math model**

The model is **pix2text-mfr 1.5** by Breezedeus (Hugging Face `breezedeus/pix2text-mfr-1.5`, revision `1cef9f0b`), chosen in November 2026:
- **Licence:** MIT, so it can be shipped and mirrored; the model card is in the zip.
- **What it is:** a TrOCR-style image-to-LaTeX model, a DeiT encoder (384 × 384 picture) and a small text decoder (vocabulary of 1,868 LaTeX tokens), trained on printed and handwritten formulas. It reads fractions, roots, powers and integrals drawn as such, which the text recognizers cannot.
- **Size:** about 120 MB as ONNX (encoder 87.5 MB, decoder 32 MB), within the 100 to 300 MB of the download rules.
- **Speed:** on the development Mac (Apple M-series, release build) it loads in 0.2 s and reads a formula of up to 20 symbols in 0.1 to 0.3 s, best guess and alternatives included; tablets still to measure (see Before release in the roadmap).
- **Considered and not chosen:** TexTeller and UniMERNet (Apache 2.0, good, but 300 MB to over 1 GB), pix2tex LaTeX-OCR (MIT, printed formulas only), CoMER and BTTR (small, trained on CROHME, but no ONNX export and research licences to check).

How it runs: the core draws the lassoed strokes black on white (the same picture every platform's recognizer gets), crops and centres the ink on a white 384 × 384 square keeping its shape, and normalizes it as the model was trained. The decoder runs greedily; the two alternatives come from swapping the least certain token for its runner-up and decoding again, leaving out readings that loop or differ only in spacing commands. The confidence is the mean token probability. The model comes from the signed model list as `"kind": "math"` (see [transcript-format.md](../formats/transcript-format.md)) and is offered under Settings › Audio and AI › Handwritten math, with the same download rules as the speech models (AUD-09). Until the owner publishes the list, `tools/models/` has the packing script and a test list.

**Math model done when (in addition to the above):**
- The three handwriting fixtures of the core's test (`math::model`, run with `INKSTEAD_TEST_MATH_MODEL`) read exactly: `1+2=3`, `2x+5=4`, `\frac{3}{4}`. Passed on the development Mac.
- The 300-formula test set and the timing on reference tablets: before release.

**Done when:**
- Recognizing a medium formula (up to 20 symbols) takes under 1 second on the typical reference tablets.
- On a test set of 300 handwritten high-school formulas, at least 80% are exactly right (LaTeX equal after normalization).
- Evaluate and solve match a reference for 200 test cases (within 10⁻⁹).

---

### AUD-19 Graphs

**Goal:** put a function on the page as a graph, recognized from handwriting or typed (Notability: graph conversion).
**Milestone:** M5

**Behavior**
1. The user picks "Graph" from AUD-18, or inserts an empty graph object from the plus menu and types a function.
2. The graph object shows axes, grid and one or more functions, each in its own color. Supported: `y = f(x)`, `x = c`, parametric `(x(t), y(t))` and points from a small table.
3. Two fingers pan and zoom inside the object. The pen can write on and over the graph (annotations).
4. Tapping a curve shows the coordinates of the nearest point. Zeros, intersections and extrema can be marked with one tap.
5. A slider for a parameter (for example `a` in `y = a·x²`) moves the graph live.
6. The object can be resized, moved and locked like other objects (see [02-pages-and-canvas.md](02-pages-and-canvas.md)).

**Settings:**
- Grid: **on**.
- Equal x and y scale: **off**.
- Default window: **x from -10 to 10, y automatic**.

**Edge cases:**
- Functions with jumps or asymptotes (e.g. `1/x`, `tan x`): the core samples adaptively and breaks the line at jumps instead of drawing a vertical stroke.
- Outside the domain (e.g. `√x` for x < 0): no line there.
- Very steep functions: at most 4,000 sample points per curve per view.
- Invalid input: the curve stays empty and the input line shows the error.
- E-ink mode: no colors, but different line styles (solid, dashed, dotted).

**Data:**
- Graph object in `p-<ULID>.inkj`:

```json
{ "type": "graph", "id": "g_01JBB…", "bbox": [80, 400, 520, 760],
  "view": { "xmin": -10, "xmax": 10, "ymin": "auto", "ymax": "auto", "grid": true },
  "series": [ { "expr": "y = a*x^2", "color": "#1F6FEB", "style": "solid" } ],
  "params": { "a": { "value": 1, "min": -5, "max": 5 } } }
```

- `p-<ULID>.svg` contains the graph as paths, so the page stays readable without Inkstead.
- Sync: part of the page CRDT; parameter values sync live.

**Platform notes**
- All three: sampling in the core (crate with our own expression evaluator, shared with AUD-18). The platform draws the lines with its own renderer.
- iPad: the Metal renderer, or SwiftUI `Canvas` for the object.
- Android: Compose `Canvas` (`drawPath`).
- HarmonyOS: ArkUI `Canvas` (`CanvasRenderingContext2D`) or the native renderer.

**Done when:**
- Pan and zoom run at 60 fps with three curves on the typical reference tablets.
- `tan x` shows no vertical connecting lines at the asymptotes (visual test).
- The same graph looks identical on iPad, Android and HarmonyOS (sample point comparison in the core).

---

### AUD-20 Privacy, consent and AI log

**Goal:** the user stays in control. Nothing leaves the device without permission, and you can always see what did.
**Milestone:** M5

**Behavior**
1. Every feature in this part runs locally by default. There is no content telemetry.
2. Consent for external engines: before each request to an external engine (own API key), the app shows a sheet with:
   - the connection name and base URL;
   - what will be sent (the actual text, expandable, with the token count; for transcription, the recording, its length and upload size);
   - buttons "Send", "Do it locally" and "Cancel".
   With the "per session" setting, consent lasts until the app goes to the background.
3. During an external request, a clear icon (cloud) shows next to the answer.
4. AI log: "Settings > Speech and AI > Log" lists every external request: time, connection, feature, tokens sent and received (seconds of audio for transcription), and which notes the text came from. The content itself is not logged by default. One button clears the log.
5. Model downloads are the only other network traffic from this part. They carry no user data and are logged too.
6. Audio and sync: audio only goes to the sync server when sync is on, end-to-end encrypted like the rest of the library (see [08-sync.md](08-sync.md)).
7. Recording other people: a one-time notice on the first recording. The app blocks nothing; responsibility lies with the user.
8. Managed devices: a managed setting can disable external engines entirely (schools, companies).

**Settings:**
- Allow external engines: **off** until the user sets one up.
- Consent: **per request** (see AUD-15).
- Store content in log: **off**.
- Keep log for: **90 days**.
- Exclude from external engines: **tag `#private` and encrypted folders** (extendable with custom tags and folders).

**Edge cases:**
- User declines consent: the feature offers "Do it locally", or stops.
- Network drops during a request: the log records "incomplete". Nothing is resent automatically.
- Another device on the same library has set up an external engine: the setting syncs, the key does not. The engine only works on this device after the key is entered here, and consent is asked per device.

**Data:**
- Per-device log in `.inkstead/ai/log-<device-id>.jsonl` (one line per request), not synced:

```json
{"t":"2026-10-25T10:12:03Z","conn":"My connection","url":"https://…/v1","fn":"summarize","in":2140,"out":312,"sources":["Courses/Biology.md"],"status":200}
{"t":"2026-10-25T10:20:41Z","conn":"My connection","url":"https://…/v1","fn":"transcribe","audioSec":598,"out":1630,"sources":["Courses/Biology.ink"],"status":200}
```

- Exclusion rules in the synced `settings` document (SYN-10), key `ai.exclude`, synced.

**Platform notes**
- iPad: App Store privacy label: no data collected by Inkstead. `NSMicrophoneUsageDescription`, and `NSSpeechRecognitionUsageDescription` only if the system model uses speech (whisper.cpp does not need it). Privacy manifest (`PrivacyInfo.xcprivacy`) listing the APIs used.
- Android: Google Play Data safety form: no collection. No network use outside sync, model downloads and external engines. On F-Droid the same build may get the "NonFreeNet" anti-feature because an external engine can be configured; it is off by default.
- HarmonyOS: AppGallery privacy statement; permissions (`ohos.permission.MICROPHONE`, `ohos.permission.INTERNET`) with reasons in `module.json5`.

**Done when:**
- With engine "Local", a network monitor sees no traffic from any feature in this part except model downloads.
- Every external request in the test suite is in the log with the correct token counts.
- Without consent nothing reaches the fake server (automated test that presses "Cancel").
- With the managed setting on, the "Own API key" option is hidden.

---

### AUD-21 Live math on the page

**Goal:** a page that calculates like a spreadsheet, in your own handwriting. You declare variables, write formulas that use them, and every answer updates when a value changes. No calculator next to your notes.
**Milestone:** M10

**Behavior**
1. Live math is turned on in the page menu: "Live math" with the choices Off, This page and Notebook, and a line saying that each page keeps its own variables (Q-AUD-12). On a phone the page menu is a bottom sheet. Once on, the page is read line by line as you write (AUD-12 and AUD-18).
2. **Variables:** a line like `S = 1600` or `ISO = 150` declares a variable. The name gets a soft highlight in the accent tint, so you can see it was understood. Names are letters, words and subscripts (`t`, `ISO`, `t_1`).
3. **Formulas:** a line ending in `=`, like `e = S / (t × n²) =`, gets its answer written after the `=` in a light blue and a handwriting-like font, about 1 second after the pen lifts.
4. Formulas can use variables from anywhere on the page, also from lines further down. The page works out the order, like a spreadsheet.
5. **Changing a value:** erase and rewrite `p = 7` as `p = 11`, and every answer that depends on `p` updates. The changed variable and the updated answers flash once in a warm tint, and a toast above the tool tray says "p changed, 3 answers updated".
6. Tap an answer to see how it was read: the answer gets a ring and a card opens below it with the line as a formula with the values filled in, the LaTeX it was read as and the names it uses, and three buttons: Keep as ink, Copy and Hide.
7. Without a variable the line works as AUD-18's live mode: `3/4 + 2^5 =` simply gets its answer.

**Settings:**
- Live math: **off**, per page or notebook.
- Decimal places, angles and decimal separator: as AUD-18.
- Answer color: **the page's accent blue**, or the pen color.

**Edge cases:**
- A variable used before it is declared, or not declared at all: the answer shows "?" in the warning color with a dotted underline, and tapping it opens a card with an icon that says which name is missing and what to write ("w isn't on this page. Write w = … anywhere on this page and the answer fills in.").
- Two declarations of the same name: the lowest one on the page wins (reading order), and both are marked.
- A loop (`a = b + 1`, `b = a + 1`): both answers show "Loop", styled like "?"; tapping it names the lines that depend on each other.
- A misread value: tap the variable and correct it (the existing recognition correction, stored by stroke id), and everything recomputes.
- Units (`1600 mm`) are out of scope for 1.0; the number is used and the unit is ignored.
- Arabic notes: formulas are left to right, as in AUD-18. Eastern Arabic digits are read as digits.

**Data:**
- Nothing new in the strokes. "This page" stores `liveMath: true` in the page settings; "Notebook" stores it in the notebook settings (`book.json`) and every page follows it unless the page has its own value.
- Answers are computed, not stored: each device recomputes them from the recognized lines, which are already in the page's `.text.json` (with corrections by stroke id). Kept answers (step 6) become normal strokes.
- `p-<ULID>.svg` includes the answers as text, so an export shows them.

**Platform notes**
- All three: reading the lines, the variable table, the order of evaluation and the answers live in the core (the parser and evaluator of AUD-18, plus a dependency graph per page). The apps draw the answers and the highlights.
- Recognition quality depends on AUD-18's math model. Until that model ships, the platform text recognizer is used (Vision on iPad; Android has none until the core engine, AUD-12); simple lines work, stacked fractions don't reliably.

**Done when:**
- After a value changes, all dependent answers on a page with 50 formulas update within 50 ms of the new value being read.
- An answer appears within 1 second after the pen lifts on the typical reference tablets.
- On a test set of 100 handwritten variable and formula lines, at least 90% give the right answer (with the math model).

---

### AUD-22 Turning AI features on and off

**Goal:** one clear switch for everything that uses a language model, and a switch per feature, so the person decides what Inkstead does with their notes.
**Milestone:** M12

**Behavior**
1. "Settings › Audio and AI" starts with one switch: **AI features**. Below it, when it is on: the engine (AUD-15) and a switch per feature:
   - Summaries (AUD-16)
   - Ask about your notes (AUD-17)
   - Note views (AUD-23)
   - Ask about a selection (AUD-24)
   - Ask during a recording (AUD-25)
   - Listen to a note, conversation style (AUD-26)
   - Cards and quiz questions from a note (LRN-16, LRN-08)
   - Writing Tools in text (iPad and iPhone only, ORG-20)
2. Off means gone, not grayed out: menus, buttons, tabs and tips of those features are hidden everywhere. Recognition (handwriting, OCR, transcription, maths) is not an AI feature here and keeps working.
3. Turning AI features on for the first time opens a short sheet: what the features do, that the local model runs on this device and sends nothing, the model's size, and "Download model" or "Use my own server or key". Until a model or connection is ready, the switches show "Waiting for a model".
4. Turning it off offers "Also remove the downloaded models (2.1 GB)".
5. A note's More menu and the library show one quiet card "Turn on AI features" until the person turns them on or closes the card.

**Settings:**
- AI features: **off**. Synced (follows you); each device downloads its own model.
- Each feature: **on** once AI features are on. Synced.
- Managed devices: a managed setting can turn AI features off and hide the switch (AUD-20 step 8).

**Edge cases:**
- Turned off while an answer is being written: the answer stops and is kept as "interrupted".
- Turned off on one device while another is generating a note view: that device finishes the view it started and then stops.
- Saved note views and chats stay in the library when AI is off; they are plain Markdown.
- A device too small for any local model: turning AI on leads straight to "Use my own server or key".

**Data:** synced settings `ai.enabled` and `ai.feature.<name>` (summaries, ask, noteViews, askSelection, askRecording, listen, generateCards, writingTools) in the `settings` document (SYN-10). AUD-15's engine default becomes **Off until AI features are turned on, then Local model if the device has enough memory**.

**Platform notes**
- iPad: when AI features are off, text views set `writingToolsBehavior = .none`.
- Android and HarmonyOS: no system feature to hide beyond Inkstead's own.

**Done when:**
- With AI features off, a UI test walks every screen and finds no AI entry point, and a network monitor sees nothing but sync.
- Turning each feature switch off hides exactly that feature on all three platforms.

---

### AUD-23 Note views

**Goal:** one note, seen the way you need it right now: the key points, the action items, a Cornell sheet, a mind map, questions to review. Kept up to date from everything in the note, and clearly separate from what you wrote yourself.
**Milestone:** M12

**Behavior**
1. A note, notebook or recording gets a "Views" button in its title bar. It shows tabs: "Notes" (what you wrote, always first) and one tab per view.
2. "Add view" lists the built-in views: Overview, Key points, Action items, Cornell sheet, Outline, Timeline, Glossary, Questions to review, Mind map (as a Mermaid mind map, MD-14), Compare (a table), Pros and cons, Study guide. Plus the person's own views.
3. A view reads every source of the note: typed text, recognized handwriting (AUD-12), OCR of pictures and PDF pages (AUD-13), transcripts (AUD-08) and saved web pages (DOC-16). Each sentence has a small number that jumps to its source, as in AUD-16.
4. When the note changes, open views show "Out of date · Update". With "Keep views up to date" on, they update by themselves when the note has been quiet for a minute (only while charging for notes over 20,000 words).
5. A view is read-only. "Copy to notes" puts it, or a selected part, into the note as a callout, so nothing the model wrote mixes silently with what the person wrote.
6. Own views: "New view" asks for a name and an instruction ("List every formula with what each letter means"). It is saved as a small Markdown template and can be shared like any note.
7. Action items in a view can become tasks (LRN-02) with one tap.

**Settings:** "Keep views up to date": **on**. Default views for new notes: **none**. Synced.

**Edge cases:**
- Notes tagged `#private` or in excluded folders (AUD-20): views use only the local model, never an external engine.
- Encrypted notes (SYN-23): views are stored encrypted with the note, and only made while it is unlocked.
- A note too long for the context: built in chunks as in AUD-16 step 4.
- Different languages in one note: the view uses the language of most of the note, and can be switched.
- Two devices update the same view at once: the later one wins; views are not merged.

**Data:**
- Each view is a Markdown file in a folder next to the note, `<Note>.views/<View name>.md`, with properties `view`, `made` (date), `from` (the note's version) and `engine`. The library list hides `.views` folders, like `.pdf.ink`; other apps (Obsidian) see plain Markdown.
- Own view templates in `.inkstead/ai/views/<name>.md` (front matter `instruction:`), synced.

**Platform notes**
- All three: the core gathers the sources, builds the prompt, keeps the source numbers and writes the file; the apps show tabs.
- Android: views are made by the local model only. There is no system model (Gemini Nano needs ML Kit, which the one Android build leaves out, PLT-03), and the core refuses an external engine for views.

**Done when:**
- Each built-in view gives a usable result on the 30-note test set (reviewed by hand) with the standard local model.
- Every number in a view opens the right place in the note.
- A view never changes the note's own file (automated check).

---

### AUD-24 Ask about a selection

**Goal:** circle part of a page and ask about it: "explain this graph", "check my working", "what does this word mean".
**Milestone:** M12

**Behavior**
1. The lasso menu (PEN-13) and the text selection menu get "Ask". It opens a small card next to the selection with a question field and three suggestions (Explain, Check, Summarize).
2. The selection goes along as recognized text and maths (AUD-12, AUD-18). For engines that accept pictures, the picture of the selection goes too; the local model gets text only and says so.
3. The answer streams into the card. "Continue in Ask" opens the full chat (AUD-17) with the selection as its starting point. "Put on page" places the answer as a sticky note (PAG-26) next to the selection.

**Settings:** none beyond AUD-22.

**Edge cases:**
- Nothing recognizable in the selection (a drawing, with a local model): the card says it can only read text here and suggests a picture-capable engine.
- External engine: the AUD-20 consent sheet shows the picture and text that will be sent.

**Data:** nothing stored, unless the chat is saved (AUD-17 step 8) or the answer is put on the page.

**Platform notes**
- All three: the core makes the selection's text and picture; the card is native.

**Done when:**
- From lasso to first word of the answer within 4 seconds with the local model on the iPad (A16).

---

### AUD-25 Ask during a recording

**Goal:** stay with the lecture or meeting and still ask "what did she just say about the deadline?".
**Milestone:** M12

**Behavior**
1. While recording with the live transcript on (AUD-08), the recording bar shows "Ask".
2. Questions are answered from the transcript so far and the note itself. Each answer says the time it refers to; a tap plays the recording from there.
3. Answers are kept in a side panel for the recording, and can be copied into the note.

**Settings:** none beyond AUD-22. Needs the live transcript.

**Edge cases:**
- Live transcript off: "Ask" offers to turn it on.
- Low battery: the live transcript pauses (AUD-08), and so does Ask.

**Data:** the questions and answers are saved with the recording's transcript as a section "Questions" in the transcript file (AUD-11).

**Platform notes**
- All three: same core path as AUD-17 with the transcript as source.

**Done when:**
- An answer about something said 30 seconds ago cites a time within 10 seconds of it, in the 10 test recordings.

---

### AUD-26 Listen to a note

**Goal:** go over your notes while walking or commuting.
**Milestone:** M12

**Behavior**
1. A note, a view or a summary has "Listen". It reads the text aloud with the device's own voices, with the player from AUD-05 (speed, skip, sleep timer).
2. With AI features on, "Listen as a conversation" first writes a short dialogue between two people about the note, then reads it with two voices.
3. "Save as recording" keeps the spoken version as an M4A in the note's recordings.

**Settings:** voice and speed per language: **the system default**. Device setting.

**Edge cases:**
- No voice installed for the note's language: the app says so and links to the system's voice settings.
- Maths is read as words ("x squared"), from the LaTeX the recognizer made.

**Data:** a saved recording is a normal recording (AUD-06) with `spoken: true`.

**Platform notes**
- iPad: `AVSpeechSynthesizer`, written to a file with `write(_:toBufferCallback:)`.
- Android: `TextToSpeech`, saved with `synthesizeToFile`.
- HarmonyOS: Core Speech Kit `textToSpeech`.

**Done when:**
- Listen starts within 1 second for a 2,000-word note, on all three platforms, offline.

---

## Decisions

**Q-AUD-1 Which audio format do we store: AAC in M4A or Opus?**
Opus is smaller at equal quality and fully open. AAC in M4A plays everywhere (Obsidian, Files, any media player) and every platform can encode it natively.
Decision: AAC-LC 64 kbps mono in M4A, with ADTS during recording for crash recovery. Opus later as a setting.

**Q-AUD-2 Which speech model is the default?**
Decision: small-q5_1 as default (good balance for NL and AR). Recommend large-v3-turbo-q5_0 on tablets with 6 GB or more, and for Arabic dialects. Ship nothing in the app; always download on demand.

**Q-AUD-3 Where do we host the models?**
Serving straight from the public whisper.cpp archive is free but depends on a third party.
Decision: our own mirror (the project's GitHub Releases) as the first URL and the public archive as fallback. Always with a signed manifest and SHA-256 check.

**Q-AUD-4 Do recordings sync by default?**
Audio is large (about 29 MB per hour) and counts toward the Inkstead Sync storage quota.
Decision: yes, on by default with "Wi-Fi only" on. On phones, default to "fetch only on playback". Show clearly how much of the quota audio uses.

**Q-AUD-5 Which local language model is the default, and from which device up?**
Decision: in M5, benchmark five candidates of 1 to 4 billion parameters with an Apache-2.0 or MIT license on the Inkstead test set in NL, EN and AR. The winner becomes the default from 6 GB RAM. Ship no model in the app.

**Q-AUD-6 Do we offer the iPadOS and Android system models?**
They are fast and efficient, but only available on some devices, with different languages and different results per platform. That conflicts with the rule that no feature is platform-bound.
Decision: yes, but only as an option (not the default), clearly labeled that results may differ per device. Android: none since 11 December 2026, because Gemini Nano needs ML Kit and the app carries no Google code (PLT-03); the option shows only while another device's choice is synced in.

**Q-AUD-7 Do we invest in our own online handwriting model in the core?**
iPad and HarmonyOS have no public API for online recognition on stroke data. The image route works but is weaker for Arabic handwriting.
Decision: for 1.0, use Apple Vision, Core Vision Kit and PaddleOCR as described. ML Kit was dropped on 11 December 2026 (PLT-03): Android handwriting and text recognition (AUD-12, DOC-13) wait for the core engine. After 1.0, look into whether an open online recognition model (trained on open datasets) is feasible in the core, with Arabic as the first target.

**Q-AUD-8 How far does math evaluation go?**
A full computer algebra system is large and hard to build and test for three platforms.
Decision: in 1.0, only evaluation, exact linear and quadratic solving, and numeric solving, with a small solver of our own in Rust. Symbolic math (simplify, differentiate) after 1.0.

**Q-AUD-9 Is speaker recognition ready for 1.0 or experimental?**
Decision: ship in 1.0 labeled "experimental", off by default. The models do well with 2 to 4 speakers but worse with a lot of crosstalk.

**Q-AUD-10 Can transcription also use an own API key?**
Some users have slow devices and want faster transcription.
Decision: yes, opt-in. Transcription can use your own API key with any OpenAI-compatible endpoint (including a whisper.cpp server on your own network), set up as in AUD-15 and with AUD-20 consent. It makes long recordings practical on low-end tablets. On-device stays the default. See AUD-08.

**Q-AUD-11 Do we want "export recording as video" (page replay with sound)?**
Useful for sharing with classmates, but per-platform video encoding takes work.
Decision: after 1.0. In 1.0, export M4A plus transcript, and share the notebook itself with audio.

**Q-AUD-12 Live math per page or per notebook?**
Per page keeps every page on its own and is easy to explain. Per notebook lets a variable from page 1 be used on page 5.
Decision: variables count per page in 1.0; the switch can be turned on for a whole notebook, but each page still has its own variables. Settled in the design round for M10 (flow 12, November 2026); a shared "constants" page can come after 1.0.

**Q-AUD-13 Are AI features on or off by default?**
Decision: off, with one switch for all of them and one per feature (AUD-22). Inkstead promises that notes stay on the device; a model running over them should be something the person chose, even when it is local. Recognition (handwriting, OCR, transcription) is not part of the switch.

**Q-AUD-14 Can Ask search the web?**
Decision: not in 1.0. It would send questions to a search provider, and answers would stop being "from your notes". A web page can be saved as a note (DOC-16) and then asked about.

**Q-AUD-15 Where do note views live?**
Decision: as Markdown files in `<Note>.views/` next to the note (AUD-23). They stay readable without Inkstead, sync like notes, and never change what the person wrote.
