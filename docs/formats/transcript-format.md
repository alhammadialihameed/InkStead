# Transcripts and voice notes

Transcripts of recordings (AUD-08, AUD-10, AUD-11) and voice notes in a chat view (AUD-07) from [05-audio-and-recognition.md](../spec/05-audio-and-recognition.md), as `inkstead-core` reads and writes them since M5 (`core/crates/inkstead-core/src/speech/`). Recordings are described in [audio-format.md](audio-format.md).

## Files

```
Courses/Biology.ink/audio/
├── r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.m4a                the recording (audio-format.md)
├── r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.json               its metadata, "transcript": "r_….vtt"
├── r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.vtt                the transcript (WebVTT)
└── r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.transcript.json    what WebVTT has no place for

Voice notes/
├── Inbox.md                     a conversation: one block per message
├── Biology.md                   another conversation
├── audio/
│   ├── 2026-10-25 091402.m4a    a voice note
│   ├── 2026-10-25 091402.vtt
│   └── 2026-10-25 091402.transcript.json
└── photos/
    └── 2026-10-25 093011.jpg    a photo added to a conversation
```

A transcript always sits next to its recording with the same name and the extensions `.vtt` and `.transcript.json`. Both are derived files: the `.vtt` reads on its own, and the JSON only adds to it. Apps and tools name a recording by its library path (`Courses/Biology.ink/audio/r_….m4a`, `Voice notes/audio/2026-10-25 091402.m4a`).

## The transcript: `.vtt`

[WebVTT](https://www.w3.org/TR/webvtt1/) with the word times as inline timestamps, the speaker as a `<v>` voice span and the engine in a `NOTE` block:

```
WEBVTT

NOTE inkstead engine=local model=small-q5_1 lang=auto created=2026-10-25T10:02:11Z

00:12:34.120 --> 00:12:38.900
<v Teacher><00:12:34.120>The <00:12:34.300>nucleus <00:12:34.910>contains <00:12:35.200>the <00:12:35.350>DNA.

00:12:42.000 --> 00:12:45.000
<v Speaker 2><00:12:42.000>نعم <00:12:43.000>&lt;yes&gt;
```

- One cue per stretch of speech by one speaker, in time order. Times are recording time in `hh:mm:ss.mmm` (pauses left out, as everywhere in a recording).
- Every word is preceded by its start time; words are separated by one space. `&`, `<` and `>` in words are written as `&amp;`, `&lt;` and `&gt;`.
- `<v Name>` opens the cue when speakers are labelled. The name is the one the user gave, or `Speaker <n>`. With one speaker no labels are written.
- `NOTE inkstead` carries `engine` (`local`, or `api:<connection name>` for an own API key), `model`, `lang` (the language asked for: `auto` or a Whisper code) and `created` (RFC 3339 UTC). A value with spaces or quotes is written in double quotes with `\"` for a quote.
- The core reads WebVTT from other programs too: cue identifiers, cue settings, `STYLE` and `REGION` blocks, other `NOTE`s, `<c>`, `<i>` and similar tags and `<v.class Name>` are accepted. Text without inline times gets the cue's start, or the last time before it.

## The JSON: `.transcript.json`

```json
{
  "format": "inkstead-transcript/1",
  "durationMs": 3123456,
  "doneMs": 3123456,
  "complete": true,
  "speakers": { "S1": "Teacher" },
  "cues": [
    { "speaker": "S1", "lang": "en", "conf": [0.93, 0.81, 0.97, 0.99, 0.42] },
    { "speaker": "S2", "lang": "ar", "conf": [0.88, 1.0] }
  ],
  "filtered": [
    { "fromMs": 1800000, "toMs": 1803000, "text": "Thank you. Thank you. …", "reason": "repetition" }
  ]
}
```

| Field | Meaning |
|---|---|
| `format` | `inkstead-transcript/1`. A file with another value is ignored. |
| `durationMs` | Length of the recording. |
| `doneMs` | Audio transcribed so far. While a long recording is transcribed, the `.vtt` holds what is ready and `doneMs` says how far it got; the job goes on from there. |
| `complete` | True once the whole recording is done. |
| `speakers` | Speaker key (`S1`, `S2`, … in order of first appearance) to the name the user gave. Keys without a name show as `Speaker <n>`. |
| `cues` | One entry per cue of the `.vtt`, in the same order: `speaker` (key), `lang` (the language detected for that stretch), `approximate` (true when the word times were spread evenly because the engine gave none), `conf` (confidence per word, 0 to 1, two decimals). Words under 0.5 are shown with a dotted underline. |
| `filtered` | Segments left out of the transcript as likely hallucinations: `reason` is `repetition` (zlib compression ratio of the text above 2.4) or `lowConfidence` (average log probability below -1.0, or probably no speech). |

Unknown fields are kept. When the number of cues differs from the `.vtt` (it was edited elsewhere), the JSON's per-cue data is ignored and every word counts as confidence 1; speaker names from the `<v>` spans become keys again in order.

## Editing

- **A cue** (AUD-11, double tap): the new text is split into words and aligned with the old ones (longest common subsequence, ignoring case and punctuation). A word that stays keeps its time and confidence; between two kept words, new words take the old words there in order; any other new word gets the time of the word before it and confidence 1. An empty text removes the cue.
- **A voice note's text** (AUD-07 "Edit transcript"): the same alignment over all words; a new word joins the cue of the word before it.
- **Speakers** (AUD-10): naming a key changes every cue of that speaker. A cue can be given to another key, or to a new one (the next free `S<n>`). "Identify speakers" again recomputes all labels and drops the names; speaker embeddings are never stored.

The core rewrites both files after every change.

## Speaker labels

The diarizer gives turns (`from`, `to`, speaker number). Each cue goes to the speaker that talks most during it; a cue shorter than a second goes to the speaker of the cue before. Numbers are turned into keys by first appearance. With only one speaker, no cue gets a label.

The core's own diarizer (`speech/speakers.rs`) needs a speaker model of the model list (below, `"kind": "speaker"`); an app can still bring its own. Without a model, "Identify speakers" is not offered and transcripts get no labels; a job that asked for them says so in its message. The steps:

1. The energy detector finds the speech; it is cut into windows of 1.5 seconds every 0.75 seconds (speech between 0.5 and 1.5 seconds gives one window, filled up by repeating it; shorter speech is skipped).
2. Each window becomes 80 log mel filter bank features (Kaldi style: 25 ms frames every 10 ms, pre-emphasis 0.97, Povey window, 20 Hz to 8 kHz, mean over time removed) and then a voice vector from the model, an ONNX speaker embedding model such as 3D-Speaker CAM++ (Apache-2.0, input `[1, frames, 80]`, output `[1, dim]`), run with tract in pure Rust. The vector is scaled to length 1.
3. The vectors are clustered by average-linkage agglomerative clustering on cosine similarity. With "automatic" two groups whose average similarity is at least 0.5 are one speaker, and a speaker heard for under 2 seconds in all joins the most similar other one; with a number of speakers (up to 10) groups are joined until that many are left. More than 600 windows are clustered from an even sample and the rest go to the nearest speaker.
4. Neighbouring windows of one speaker become one turn; where overlapping windows disagree, the turn ends in the middle of the overlap.

Vectors exist only while the job runs.

## Live transcript

While a voice note is recorded with "Live transcript while recording" on (off by default, AUD-07), the app hands the audio to the core and runs a pass about once a second. Every 3 seconds of new audio the core transcribes the last 10 seconds with the smallest installed speech model, on two threads. The new words are lined up with the end of the stable text by their text (the longest run of up to six stable words found again; word times only as a fallback), and the words that two passes in a row agree on become stable. The rest is shown lighter as tentative text. Text that falls out of the window, and text before a silence, becomes stable as it is. Under 20% battery and not charging, in battery saver or on a hot device the passes pause until it is better.

The live text is never stored. When the recording stops, the usual job transcribes the whole recording, so the `.vtt` keeps its timeline and word times.

## Exports

| Format | Form |
|---|---|
| Markdown | One paragraph per group of cues (a new one after a pause of 1, 2 or 4 seconds, setting "Start a new paragraph after pauses longer than", or a change of speaker), each starting with a time link `[[<recording path>#t=754\|12:34]]` and `**Name:**` when speakers are labelled. |
| Plain text | The same paragraphs with `Name: ` and without links. |
| WebVTT | The `.vtt` as stored. |
| SRT | One numbered entry per cue, `00:12:34,120 --> 00:12:38,900`, the text with `Name: ` in front when labelled. |

## Voice notes: the conversation file

A conversation is a Markdown note in `Voice notes/`. `Inbox.md` exists in every library: it is made the first time with the text `# Inbox` and an item id derived from the library id and its path (like a daily note, see library-format.md), so two devices that make it offline end up with one. Other conversations are ordinary notes made in that folder.

Each message is a block that starts with an HTML comment, which Obsidian and other editors do not show:

```markdown
# Inbox

<!-- inkstead:voice id=v_01JBA2M7Q3K7Z8X9Y0A1B2C3D4 at=2026-10-25T09:14:02.120Z dur=42.3 lang=nl model=small-q5_1 -->
### Oct 25, 2026, 09:14
![[audio/2026-10-25 091402.m4a]]

Don't forget: the biology report is due Friday.

<!-- inkstead:text id=v_01JBA30000000000000000000 at=2026-10-25T09:20:00.000Z -->
### Oct 25, 2026, 09:20
Buy lab goggles.

<!-- inkstead:photo id=v_01JBA31111111111111111111 at=2026-10-25T09:30:11.000Z -->
### Oct 25, 2026, 09:30
![[photos/2026-10-25 093011.jpg]]

The whiteboard after class.
```

- The comment is `<!-- inkstead:<kind> key=value … -->` on one line. `kind` is `voice`, `text` or `photo`; other kinds are kept and skipped. Values with spaces or quotes are in double quotes; `--` never appears in a value.
- `id` is `v_` and a ULID. `at` is the time the message was made, RFC 3339 UTC with milliseconds; blocks are kept sorted by it, so messages from two devices fall into place without conflicts (each is its own block of the note's CRDT text). `dur` is the length in seconds with one decimal; `lang` and `model` are filled in when the transcript is done.
- The `###` line is the local time when the message was made, `Oct 25, 2026, 09:14`.
- The `![[…]]` line embeds the audio or the photo, relative to the conversation's folder. It plays and shows in Obsidian.
- Everything after it is the transcript, the typed text or the photo's caption. Each paragraph takes the direction of its first strong character, so Dutch and Arabic messages read correctly in one conversation.
- "Move to note" puts `![[Voice notes/audio/….m4a]]` and the text at the end of the chosen note (or a new one) and removes the block.

## Voice notes: recording

The app records as for a notebook recording (AAC-LC ADTS frames from its encoder) into `Voice notes/audio/.v_<ULID>.aac.part`, with `.v_<ULID>.part.json` (`{ id, conversation, startedMs }`) next to it. On release the frames are copied into `<local date and time>.m4a` (`2026-10-25 091402.m4a`, ` (2)` added when taken) without re-encoding, the file becomes a library item and the block is added. A note under 0.5 seconds is dropped. Chunks a crash left behind are finished at the next launch (`repair_voice_notes`). One recording runs on a device at a time, notebook recording or voice note.

## Transcription jobs

Jobs are kept per library in the app's data folder (`<app data>/libraries/<id>/speech-jobs.json`, never in the library): `{ id: "j_<ULID>", audio, state, options, doneMs, durationMs, message, createdMs, user }`. `state` is `queued`, `waitingModel` (the model is not downloaded), `running`, `paused`, `done`, `noSpeech` or `failed`. Jobs the user started run before background jobs, then the oldest first. A job left `running` by a closed app runs again and goes on from `doneMs`.

For each job the app decodes the recording to 16 kHz mono signed 16-bit PCM in `<app data>/libraries/<id>/speech/<job>.pcm`, which the core removes when the job is done. The core then:

1. finds speech with an energy detector (30 ms frames; a frame is speech when it is 10 dB above the noise floor, the quietest tenth of the 10 seconds around it, capped at -45 dBFS) and pads each stretch by 200 ms;
2. groups the stretches into pieces of at most 30 seconds, cut at pauses, and skips pieces that end before `doneMs`;
3. gives each piece to the engine with the language (or `auto`, detected per piece, so a lecture that switches between Dutch and Arabic works piece by piece), the translate flag and a prompt of words from the note (the notebook's title and capitalized words from its recognized handwriting, or the conversation's title);
4. joins the engine's tokens into words (a token that starts with a space starts a word; a word's time is its first token's and its confidence the mean), drops repetition loops (see `filtered`) and writes both files after every piece;
5. at the end labels the speakers when asked, sets `transcript` in the recording's metadata (notebooks) or puts the text into the message (voice notes).

## Speech models

Models live in `<app data>/models/whisper/` and never sync:

```
models/whisper/
├── models.json            { "format": "inkstead-models/1", "models": { "<id>": { version, file, sha256, size, installedMs, lastUsedMs } } }
├── manifest.json          the last verified model list
├── manifest.json.sig      its Ed25519 signature, base64
├── ggml-small-q5_1.bin
└── ggml-tiny-q5_1.bin.part   a download in progress (resumed with an HTTP Range request)
```

Speaker models live the same way in `<app data>/models/speaker/`, with their own `models.json`.

The model list (`inkstead-model-manifest/1`):

```json
{
  "format": "inkstead-model-manifest/1",
  "version": 1,
  "published": "2026-11-01",
  "models": [
    { "id": "small-q5_1", "version": "1", "file": "ggml-small-q5_1.bin", "size": 190085487,
      "sha256": "…64 hex digits…", "license": "MIT", "languages": ["*"], "minRamMb": 2500,
      "urls": ["https://github.com/<project>/releases/download/speech-models/ggml-small-q5_1.bin",
               "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin"] }
  ]
}
```

The same list carries the local language and embedding models, as entries with `"kind": "llm"` or `"embed"` ([ai-format.md](ai-format.md#local-models)), speaker models for speaker labels as entries with `"kind": "speaker"` (an ONNX speaker embedding model, for example `{ "id": "campplus-en-voxceleb", "kind": "speaker", "file": "3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx", "license": "Apache-2.0", … }`), and the math model for handwritten formulas (AUD-18) as an entry with `"kind": "math"`: a zip holding `encoder_model.onnx`, `decoder_model.onnx` and `tokenizer.json`, installed into `<app data>/models/math/` (`{ "id": "pix2text-mfr-1.5", "kind": "math", "file": "pix2text-mfr-1.5.zip", "license": "MIT", … }`, made by `tools/models/pack-math-model.sh`); the speech model list shows only the Whisper entries. It is published next to the models on the project's own mirror (`…/releases/download/speech-models/manifest.json` and `manifest.json.sig`), the first address of each model; the official whisper.cpp archive is the fallback. The signature is checked against the key built into the core (`INKSTEAD_MODEL_MANIFEST_KEY`, 32 bytes in base64, at compile time); a list with a bad signature, an older version than the one kept, or an entry without a valid SHA-256 is refused. A model is installed only when its size and SHA-256 match the list; otherwise the file is deleted. A newer version in a newer list is shown, never installed by itself.

The supported models, with the memory a device needs before one is offered:

| Id | Name in app | Size (approx.) | RAM (approx.) | Offered from |
|---|---|---|---|---|
| `tiny-q5_1` | Very fast | 32 MB | 0.2 GB | any device |
| `base-q5_1` | Fast | 60 MB | 0.3 GB | 1.5 GB |
| `small-q5_1` | Standard (default) | 190 MB | 0.7 GB | 2.5 GB |
| `large-v3-turbo-q5_0` | Accurate | 575 MB | 1.6 GB | 5 GB (6 GB tablets) |
| `medium-q5_0` | Very accurate | 540 MB | 1.4 GB | 5 GB |
| `base.en-q5_1`, `small.en-q5_1` | English | 60 / 190 MB | as above | as above |

The model id `system` stands for the platform's own on-device recognizer where the app offers one (Q-AUD-6, labelled that results differ per device). It needs no model file and runs only with the app's engine; transcripts it made carry `model=system`.

The three suggested first: from 5 GB large-v3-turbo, small and base; from 2.5 GB small, base and tiny; below that base, tiny and base.en. Models unused for 90 days are offered for deletion.

## Sync

The `.vtt` and `.transcript.json` are derived files and travel as blobs ([sync-client.md](sync-client.md)): `derived:audio/r_<ULID>.vtt` and `derived:audio/r_<ULID>.transcript.json` on the notebook's manifest entry, and `derived:<stem>.vtt` and `derived:<stem>.transcript.json` on the entry of a voice note's audio file. A device that transcribed a recording sends the result, so other devices do not redo the work. When both devices changed a transcript, each keeps its own until the next change; edits are not merged word by word yet. Next to an audio file they are hidden from listings. The conversation is ordinary CRDT text and the audio an ordinary file blob.
