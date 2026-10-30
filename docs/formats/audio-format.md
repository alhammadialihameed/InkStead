# Audio format (`inkstead-audio/1`)

Recordings made while writing (AUD-01 to AUD-06 in [05-audio-and-recognition.md](../spec/05-audio-and-recognition.md)), as `inkstead-core` reads and writes them since M5 (`core/crates/inkstead-core/src/audio/`). Strokes and objects point into a recording with their `audio` field, described in [ink-format.md](ink-format.md#fields-added-in-m5).

## Files

```
Biology.ink/
└── audio/
    ├── r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.m4a        the audio: AAC-LC in MP4
    ├── r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.json       its metadata
    ├── r_01JBA0000000000000000000000.aac       an ADTS file imported as it is
    ├── r_01JBA0000000000000000000000.json
    ├── r_01JBA0000000000000000000000.vtt         its transcript (transcript-format.md)
    ├── r_01JBA0000000000000000000000.transcript.json
    ├── r_01JBB1111111111111111111111.000.aac.part   while recording: chunks
    ├── r_01JBB1111111111111111111111.001.aac.part
    └── r_01JBB1111111111111111111111.part.json      while recording: metadata so far
```

A recording id is `r_` and a ULID. A notebook can hold any number of recordings; a device records one at a time.

## The audio file

`r_<ULID>.m4a` is an MP4 file (`ftyp` major brand `M4A `, compatible `M4A `, `isom`, `mp42`) with one sound track: AAC-LC, mono, 48 kHz from the apps, 48, 64 or 128 kbit/s. `moov` comes before `mdat`, so a player can start before the whole file has arrived. The AAC frames are the ones the app's encoder produced, copied without decoding or encoding. The samples are in one chunk, 1024 samples per frame, so the duration is `frames × 1024 / sample rate`. The encoder's priming frames are kept (no edit list); they add 20 to 50 ms of silence at the start.

An imported M4A with an AAC-LC track and an imported ADTS file (`.aac`) are kept as they are. Other formats, and AAC files that are not AAC-LC, are converted by the app first. Files over 2 GB or longer than 12 hours, encrypted tracks (`enca`, `drms`) and files without an AAC track are refused.

## `r_<ULID>.json`

```json
{
  "format": "inkstead-audio/1",
  "id": "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E",
  "file": "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.m4a",
  "sha256": "9f2c…",
  "codec": "aac-lc",
  "sampleRate": 48000,
  "channels": 1,
  "bitrate": 64000,
  "title": "Lecture 5: cell division",
  "started": "2026-10-25T09:00:12.004Z",
  "durationMs": 3123456,
  "segments": [
    {
      "wallStart": "2026-10-25T09:00:12.004Z",
      "fromMs": 0,
      "toMs": 1800000
    },
    {
      "wallStart": "2026-10-25T09:32:40.551Z",
      "fromMs": 1800000,
      "toMs": 3123456
    }
  ],
  "events": [
    {
      "atMs": 0,
      "type": "page",
      "page": "p-01JB9W6Q3K7Z8X9Y0A1B2C3D4F"
    },
    {
      "atMs": 845300,
      "type": "marker",
      "label": "Exam material"
    }
  ],
  "transcript": "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.vtt"
}
```

| Field | Type | Meaning |
|---|---|---|
| `format` | string | `inkstead-audio/1`. |
| `id` | string | The recording id. |
| `file` | string | The audio file next to it: `<id>.m4a`, or `<id>.aac` for an imported ADTS file. |
| `sha256` | string | SHA-256 of the audio file, lowercase hex. |
| `codec` | string | `aac-lc`. |
| `sampleRate`, `channels`, `bitrate` | integers | Hz, channel count, bit/s (the setting when recorded; the average for imports and repaired recordings). |
| `title` | string | Shown in the audio panel. Default `Recording Oct 25, 2026, 09:14` in the device's time zone; for an import, the file name without extension. |
| `started` | string | Wall clock at the start, RFC 3339 UTC with milliseconds. |
| `durationMs` | integer | Length of the audio. |
| `segments` | array | Stretches of continuous recording, from a start or resume to the next pause or stop: `wallStart` (wall clock), `fromMs`, `toMs` (recording time). The last one ends at `durationMs`. An import has one. |
| `events` | array | `{ atMs, type, … }`, see below. |
| `source` | string | `import` for an imported file. |
| `originalName` | string | The imported file's name. |
| `transcript` | string | The transcript next to it, `<id>.vtt`, once it is complete (AUD-08, see [transcript-format.md](transcript-format.md)). |

Event types: `page` (`page`: the page shown; the first one at 0 when the recording starts), `marker` (`label`, may be empty), `interrupted` (`reason`: `call`, `crash` for a repaired recording, or what the app reports) and `route-change` (`to`: `built-in`, `bluetooth`, `usb`, …). Types and fields this version does not know are kept, and so are unknown top-level fields (sorted by name after the known ones).

The core writes the file from the notebook document whenever the notebook is saved, two-space indented with one field per line as above. A JSON file the document does not know (a notebook copied in from elsewhere) is read in when the notebook opens.

## Recording time

All times in a recording (`atMs`, `fromMs`, `toMs`, a stroke's `audio.at`) are milliseconds from the start with pauses left out, on the device's monotonic clock. The app owns the microphone and the encoder and writes ADTS-AAC frames (7-byte header, or 9 with CRC; AAC-LC, one raw data block per frame) to the chunk file the core names, `<id>.000.aac.part`, then `<id>.001.aac.part` after 30 minutes of audio, and so on. Pausing stops the clock; resuming continues in the same chunk. Strokes drawn while paused get no stamp.

While recording, `<id>.part.json` holds `{ notebook, recording, open }`: the notebook id, the metadata so far and the stretch being recorded (`{ wallStart, fromMs }`, or null while paused).

On stop, the chunks are read in order (`<id>.aac.part`, an older single-file name, first), each up to its last whole frame, and joined into `<id>.m4a`. A chunk with a different sample rate or channel count ends the audio there. Then `sha256`, `sampleRate`, `channels` and `durationMs` are filled in, the last segment is set to end at `durationMs`, the metadata goes into the notebook and the chunks and `<id>.part.json` are removed.

## Crash repair

When the apps start they call `repair_recordings`. Every notebook's `audio/` folder is searched for `.aac.part` chunks of a recording that is not running on this device. Each is finished as on stop, keeping everything up to the last whole ADTS frame; the metadata comes from `<id>.part.json` (or is made up from the chunk's date when that file is missing), the open stretch becomes the last segment, and an `interrupted` event with reason `crash` is added at the end. Chunks without a single whole frame are removed. The apps tell the user which recordings were repaired.

## In the notebook document

The notebook's Yrs document has a root map `audio`: recording id → nested map with one key per top-level field of `r_<ULID>.json` (`segments` and `events` are one value each). A rename on one device and a transcript added on another both survive. A deleted recording keeps its entry with `deletedAt` (Unix ms), so a stray copy of its JSON file is not read in again, and other devices remove their `audio/` files of it when the notebook is written.

The replay setting is `audioReplay` in `book.json` (a key of the notebook's `meta`):

```json
"audioReplay": { "mode": "follow", "followPage": true, "futureOpacity": 0.2, "highlightMs": 3000, "showUntimestamped": true }
```

`mode` is `follow`, `dimFuture`, `buildUp` or `off`. Missing fields take the values shown; `futureOpacity` is kept between 0.1 and 0.5 and `highlightMs` between 1000 and 10000.

## Playback positions

The last position per recording lives in the synced settings document, root `playback` (recording id → ms), and is copied to `.inkstead/state/playback.json` (`{ "r_…": 754120 }`) for other tools. The newest write wins.

## Deleting

A deleted recording goes to the library trash as an entry `a-<ULID>` (the ULID of its id): `.inkstead/trash/a-<ULID>/` holds its audio file, JSON and transcript (only the JSON when the audio never reached this device), and `.inkstead/trash/a-<ULID>.json` has `kind` `file`, `originalParent` the notebook path, and `notebook`, `recording` and `title`. The trash lists it under its title. Deleting with timestamps also removes the `audio` field of every stroke and object of the recording on the notebook's pages (deleted pages keep theirs); restoring does not bring those back. Restore puts the files back and clears `deletedAt`.

## Sync

The audio file is a blob like a notebook picture (see [sync-client.md](sync-client.md)): its reference sits on the notebook's manifest entry as `asset:audio/r_<ULID>.m4a`, sealed and addressed by its keyed hash. The metadata travels with the notebook document and the stamps with the page documents, so ink drawn while recording shows its stamps on other devices at once and the audio follows after stop. A deleted recording's field holds `{ "gone": <Unix ms> }` instead of a reference until it is restored, so no device gives it a new reference or fetches it. Files above the blob limit (256 MiB, about 8 hours at 64 kbit/s) do not sync.

## Taps, replay and time links

These are computed by the core so every platform behaves the same.

- **Tap** (AUD-02): per page, an R-tree over the stamped strokes (their centerline after the transform, widened by half the stroke width) and objects (their box). A tap finds the items within 12 pt; the closest wins, then the earliest, then the lower id. A grouped item plays from the earliest time in its group and recording. Playback starts at its time minus the lead-in, not below 0. Hidden layers do not count.
- **Replay** (AUD-03), for time `t` of a recording; items of other recordings and unstamped items count as unstamped. A stroke's writing ends at `at` plus its last point's time.
  - `follow`: everything visible; from `at`, highlight 1 until the writing ends, then falling linearly to 0 over `highlightMs`. Highlighter strokes get an outline instead of a fill.
  - `dimFuture`: items with `t < at` at `futureOpacity`.
  - `buildUp`: items with `t < at` hidden; while being written, only the points with time `≤ t − at` (at least one), unless the page has more than 20,000 items. Unstamped items follow `showUntimestamped`.
  - `off`: no change.
  The order in which items appear is by `at`, then id.
- **Follow page**: the page moments of a recording come from its `page` events and its stamped items on every page, sorted by time; a moment is kept only where the page differs from the one before. The page at `t` is the last moment at or before it.
- **Time link**: `[[Biology.ink/audio/r_<ULID>.m4a#t=754|12:34]]`, the notebook's library path, the time in whole seconds (W3C Media Fragments) and an `m:ss` label (`h:mm:ss` from an hour on). Reading also accepts fractions (`754.5`), `npt:`, `mm:ss` and `hh:mm:ss`, and the start of a range (`754,800`).
