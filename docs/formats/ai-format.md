# AI settings, adapters, log and index

Summaries (AUD-16) and questions (AUD-17) run on the engine chosen in AUD-15, with the consent and log of AUD-20. This document describes what the core (`core/crates/inkstead-core/src/ai/`) keeps for them: settings that sync, files in the library, and caches in app-private storage. No API key is ever stored by the core: the apps keep keys in the platform's secure storage and pass them in for each request.

## Synced settings

All in the library's synced `settings` document (SYN-10), as JSON strings.

| Key | Value |
|---|---|
| `ai.engine` | The engine every feature uses. |
| `ai.engine.<fn>` | A feature's own engine (`summarize`, `ask`, `quiz`, `transcribe`), or `null` to use `ai.engine`. |
| `ai.settings` | The other AI settings, below. |
| `ai.exclude` | What never goes to an external engine. |
| `ai.adapters` | Custom adapters, a JSON array. |

### Engine

```json
{"engine":"openai-compatible","name":"My connection","baseUrl":"https://api.example.com/v1","model":"gpt-x"}
```

| Field | Meaning |
|---|---|
| `engine` | `local` (GGUF through llama.cpp on the device), `system` (the operating system's model), `openai-compatible` (own API key), `own-server` (an OpenAI-compatible server on your network, no key) or `off`. Missing means `off`. |
| `name` | The connection name the user gave. Shown on the consent sheet and in the log. |
| `baseUrl` | Without a trailing `/`. `https://`, or `http://` for this device and private network addresses only. |
| `model` | The model name the server expects. |
| `adapter` | Omitted for the OpenAI-compatible protocol; `anthropic` for the Anthropic Messages API; otherwise the name of a custom adapter. |

The key of a connection is kept on each device under the name `ai-key-<16 hex digits>`, the BLAKE3 hash of `baseUrl`, a newline and `name`. Every device computes the same name, so an app can tell that a synced connection has no key on this device yet ("Enter the key on this device too").

### Settings

```json
{"consent":"request","temperature":0.3,"contextTokens":8192,"summaryFormat":"key-points","summaryLanguage":"source","showSourceRefs":true,"askScope":"note","askChunks":8,"saveChats":false,"logContent":false,"logDays":90,"privateLocal":true}
```

| Field | Default | Meaning |
|---|---|---|
| `consent` | `request` | `request` (ask before every external request), `session` (until the app goes to the background) or `note` (once per note while the app runs). There is no "never ask". Consent itself is never stored or synced. |
| `temperature` | `0.3` | 0 to 2. |
| `contextTokens` | `8192` | Local context length, 2,048 to 32,768. |
| `summaryFormat` | `key-points` | `short`, `key-points`, `detailed`, `action-items`. |
| `summaryLanguage` | `source` | `source` (the language of the notes), `nl`, `en`, `ar`. |
| `showSourceRefs` | `true` | Source numbers in answers, and links in inserted summaries. |
| `askScope` | `note` | `note`, `folder`, `library`. |
| `askChunks` | `8` | Passages per question: 4, 8 or 16. |
| `saveChats` | `false` | Save chats as notes automatically. |
| `logContent` | `false` | Keep the text that was sent in the log. |
| `logDays` | `90` | Log entries older than this are dropped. |
| `privateLocal` | `true` | A local engine may use `#private` notes. |

Unknown fields are ignored and missing ones take their default; values out of range are clamped.

### Exclusions

```json
{"tags":["private"],"folders":["Diary","Work/HR"]}
```

Items with one of `tags` (nested tags count: `private` covers `#private/health`, in the front matter or the text) and items in one of `folders` never reach an external engine, not even as a source of an answer. A PDF, picture or notebook counts as tagged when its companion `.md` (`Chapter3.pdf.md`) has the tag. Encrypted folders (SYN-23) will be added to these rules once the core has them. Without the setting, `tags` is `["private"]`.

## Custom adapters

An adapter describes the HTTP request and the answer of a provider's API, so any provider works without a new app release. Custom adapters sync in `ai.adapters` and are mirrored to `.inkstead/ai/adapters/<name>.json`; a file put in that folder by hand is read too. They never hold a key: header values use `{key}` where the key goes, and a header with a long token instead is refused.

```json
{
  "format": "inkstead-ai-adapter/1",
  "name": "my-provider",
  "label": "My provider",
  "chat": {
    "path": "/messages",
    "headers": { "x-api-key": "{key}", "anthropic-version": "2023-06-01" },
    "systemField": "system",
    "messagesField": "messages",
    "modelField": "model",
    "temperatureField": "temperature",
    "maxTokensField": "max_tokens",
    "streamField": "stream",
    "extra": {},
    "streamText": "/delta/text",
    "streamDone": null,
    "text": "/content/0/text",
    "usageIn": ["/message/usage/input_tokens", "/usage/input_tokens"],
    "usageOut": ["/usage/output_tokens"]
  },
  "embeddings": null,
  "errorMessage": ["/error/message", "/error"]
}
```

| Field | Meaning |
|---|---|
| `name` | Letters, digits, `-` and `_`. `openai-compatible` and `anthropic` are taken by the built-in adapters. |
| `chat.path` | Added to the connection's base URL. |
| `chat.headers` | Sent with every request; `content-type` and `accept` are set by the core. A header whose value contains `{key}` is left out when the connection has no key. |
| `chat.systemField` | A top-level field for the system prompt. Without it the system prompt is the first message, with the role `system`. |
| `chat.messagesField`, `modelField` | Default `messages` and `model`. Messages are `{"role": "user" | "assistant" | "system", "content": "…"}`. |
| `chat.temperatureField`, `maxTokensField`, `streamField` | Left out of the request when not given. |
| `chat.extra` | Added to every request as it is. |
| `chat.streamText` | JSON pointer to the text in one server-sent event. |
| `chat.streamDone` | The event data that ends the stream (`[DONE]` by default); otherwise the stream ends when the server closes it. |
| `chat.text` | JSON pointer to the text when the server answers without streaming. |
| `chat.usageIn`, `usageOut` | JSON pointers to the token counts, tried in order; the last value seen in a stream counts. Without them the core estimates. |
| `embeddings` | `{"path", "headers", "inputField", "modelField", "vectors", "vector"}`: the list of results and the vector inside one, as JSON pointers. |
| `errorMessage` | Where the readable error is in an error answer, tried in order. |

The built-in `openai-compatible` adapter sends `POST {baseUrl}/chat/completions` with `Authorization: Bearer {key}` and reads `/choices/0/delta/content`, and `POST {baseUrl}/embeddings`. It works with OpenAI, Mistral, Groq, OpenRouter, Ollama, LM Studio and the llama.cpp server. The built-in `anthropic` adapter is the example above.

## The log

Each device writes its own `.inkstead/ai/log-<device-id>.jsonl`, one JSON object per line, oldest first. The file is not synced (nothing under `.inkstead/` is) and the core drops lines older than `logDays` when it writes.

```json
{"t":"2026-10-25T10:12:03Z","conn":"My connection","url":"https://…/v1","fn":"summarize","in":2140,"out":312,"sources":["Courses/Biology.md"],"status":200,"model":"gpt-x"}
{"t":"2026-10-25T10:20:41Z","conn":"My connection","url":"https://…/v1","fn":"transcribe","audioSec":598,"out":1630,"sources":["Courses/Biology.ink"],"status":200}
{"t":"2026-10-25T11:02:00Z","conn":"","url":"https://github.com/…/model.gguf","fn":"download","bytes":1932735283,"sources":[],"status":200}
```

| Field | Meaning |
|---|---|
| `t` | UTC, to the second. |
| `conn`, `url` | The connection name and base URL. |
| `fn` | `summarize`, `ask`, `quiz`, `transcribe`, `test` or `download`. |
| `in`, `out` | Tokens sent and received, as the server reported them, else estimated. |
| `audioSec` | Seconds of audio sent, for transcription. |
| `bytes` | Bytes downloaded, for model downloads. |
| `sources` | Item paths the text came from. |
| `status` | The HTTP status; `"incomplete"` when the connection dropped (nothing is sent again by itself); `"stopped"` when the user pressed "Stop". |
| `model` | The model name. |
| `content` | The text that was sent, only with `logContent` on. |

Every request to an external engine is logged, one line per HTTP request: a summary in parts writes one line per part. Requests to a local or system engine are not logged; they never leave the device.

## Inserted summaries

"Insert" puts the summary at the top of the note, after the front matter and the first `# Title` line, as a callout with a provenance comment:

```markdown
<!-- inkstead:ai engine=openai-compatible model=gpt-x date=2026-10-25 -->
> [!summary] Summary
> - The nucleus holds the genetic material [[Courses/Biology#Cells|2]]
> - Mitochondria make energy [[Courses/Biology#Energy|3]]
```

With "Show source references" each source number becomes a link to the spot: `Note#Heading` for a note, `Name.ink#p-<ULID>` for a handwritten page, `File.pdf#page=N` for a PDF page (from 1), `Name.ink/audio/r_<ULID>.m4a#t=<seconds>` for a moment in a recording. Without it the numbers are left out. Action items are tasks (`- [ ] …`). "Insert as new note" writes the same in a note next to the source that starts with a link to it.

When the core reads a note for AI, it skips the front matter and these comments.

## Saved chats

A chat is saved as a note in the folder `AI chats/`: front matter with `created`, a `# Title`, and per question a `## Question` heading, the answer, and the sources as a numbered list of wikilinks (`2. [[Biology#Cells|Biology › Cells]]`).

## Question index

Passages for questions are kept in `<app-data>/libraries/<library-id>/vectors.sqlite`, never in the library, and are rebuilt from the files when the file is gone or its schema version changes:

- `chunks(chunk_id, path, ord, kind, anchor, text, tokens)`: passages of about 350 tokens that stay under one heading, on one page or in one recording, with their anchor as JSON.
- `chunk_fts`: FTS5 over the passages, folded like the search index (case, accents, Arabic letter variants).
- `chunk_vec(chunk_id, model, embedding)`: vectors as little-endian `f32`, only from an embedding model on the device. They are compared in Rust (cosine), so no SQLite extension is needed. `model` is `<id>@<version>` for a local model, so vectors of another model or version are never compared; until the new model's vectors are in, questions use keywords and say so.
- `items(path, sig)`: the size and time of each item's files, so only changed items are read again.

A question takes the best passages by BM25 and, when vectors exist, by cosine, merged by reciprocal rank fusion (k = 60). A note under 6,000 tokens is sent whole when the scope is that note.

## Local models

"Local model" runs a GGUF model with llama.cpp in the core (the `llama` feature), and a local embedding model gives the vectors above. Both come from the same signed model list as the speech models ([transcript-format.md](transcript-format.md#speech-models)), as entries with a `kind`:

```json
{ "id": "…-3b-instruct-q4_k_m", "kind": "llm", "class": "standard", "contextTokens": 32768,
  "version": "1", "file": "….gguf", "size": 1930000000, "sha256": "…", "license": "Apache-2.0",
  "languages": ["*"], "minRamMb": 0, "urls": ["https://github.com/<project>/releases/download/speech-models/….gguf"] }
{ "id": "…-small-embed", "kind": "embed", "queryPrefix": "query: ", "passagePrefix": "passage: ", … }
```

| Field | Meaning |
|---|---|
| `kind` | `llm` (answers), `embed` (vectors); empty or `speech` is a Whisper model, `speaker` a speaker model for speaker labels ([transcript-format.md](transcript-format.md#speaker-labels)). |
| `class` | For `llm`: `small`, `standard` or `large` (AUD-15). A class is offered from 4, 6 or 12 GB of memory; `minRamMb` can ask for more. |
| `contextTokens` | For `llm`: the context the model was trained with; the setting "Local context length" is capped by it. |
| `queryPrefix`, `passagePrefix` | For `embed`: text put before a question and before a passage, for models that want them (E5). |

Which models get in is decided when the list is published (Q-AUD-5); the core has no list of its own. The catalog default is the first `llm` entry of the device's class (Standard from 6 GB, Small from 4 GB) and the first `embed` entry that fits. Downloads resume and are checked exactly like speech models, into folders of their own that never sync:

```
<app data>/models/llm/     models.json and the .gguf files
<app data>/models/embed/   models.json and the .gguf files
```

The model "Local model" uses is `model` of the engine setting when `engine` is `local`; empty means the catalog default. With llama.cpp in the core the apps call `load_local_models` at start and after each change; a build without it downloads and lists models but loads none, and questions then use keywords only. llama.cpp never opens a connection itself (it is built without libcurl), so with "Local model" nothing leaves the device.

## What the model is asked

Passages go to the model numbered, as `[n] (source)` followed by the text, and the instructions ask for citations as `[n]`. The core removes every number that does not belong to a passage that was sent, accepts Arabic-Indic digits, and marks an answer to a question that cites nothing. A question whose answer is not in the passages gets the reply `[none]`, which the apps show as "Not in your notes" and which never streams to the screen. Text that does not fit the context is summarized in chunks of about 3,000 tokens with 200 tokens of overlap, then the chunk summaries are combined, keeping their numbers.

Token counts are estimates (about four characters per token for Latin text, two and a half for Arabic, one per Chinese, Japanese or Korean character) and err on the high side.
