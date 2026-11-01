# Flashcards and study

Inkstead's flashcards are plain Markdown in the syntax of the [Obsidian Spaced Repetition plugin](https://github.com/st3v3nmw/obsidian-spaced-repetition), so a vault that already has cards works right away and the same files keep working in Obsidian (LRN-03). The schedule comes from FSRS-6 (LRN-04, through the crate `fsrs`); the review history is kept in a synced document and mirrored to readable files under `.inkstead/study/`. The code is in `core/crates/inkstead-core/src/study/`.

## Cards

A note holds cards only when it has the deck tag, `#flashcards` by default (setting `study.deckTag`). The tag can be in the front matter (`tags: [flashcards/biology]`, for the whole note) or in the text. In the text, the first tag sets the note's deck, and a line with only tags changes the deck for the cards below it. `#flashcards/biology/cell` is deck `biology/cell`; the plain tag makes a deck named after the note (`Flashcards/Arabic.md` is deck `Arabic`). With `study.folderDecks` on, notes in a folder below `Flashcards/` are cards of that folder's deck even without a tag.

| Form | Example | Cards |
|---|---|---|
| One line | `Powerhouse of the cell::Mitochondrion` | 1 |
| One line, both ways | `Nucleus:::Contains the DNA` | 2 |
| Several lines | question lines, a line with only `?`, answer lines | 1 |
| Several lines, both ways | the same with `??` | 2 |
| Cloze | `The ==ribosome== makes proteins.` or `{{ribosome}}` | 1 per gap |
| Anki cloze | `{{c1::answer::hint}}`; the same number is one card | 1 per number |

A card ends at a blank line, a heading or a line with only tags. `**bold**` gaps count only with `study.cloze.bold` on; `==…==` and `{{…}}` can be turned off with `study.cloze.highlight` and `study.cloze.braces`. The separators can be changed with `study.separators` (`{"inline":"::","inlineBoth":":::","multi":"?","multiBoth":"??"}`). Separators and gaps inside code blocks and inline code are ignored. A card without a question or answer is shown with a warning and not scheduled; the same question and answer twice in a deck gives a warning, and both are scheduled.

### The schedule comment

In a vault where the Obsidian Spaced Repetition plugin is installed and enabled (`.obsidian/plugins/obsidian-spaced-repetition/` exists and the id is listed in `.obsidian/community-plugins.json`), each rating writes the plugin's comment under the card, exactly as the plugin does:

```markdown
Nucleus:::Contains the DNA
<!--SR:!2026-10-28,3,250!2026-11-02,8,270-->
```

One `!due,interval,ease` block per card of the block, in order. The ease is `round(130 + (10 − difficulty) × 20)`, 130 to 350, from the FSRS difficulty. Blocks are written up to the first card that is still new. Setting `study.writeSr` to `never` stops this. Anywhere else no comment is ever written, so reviewing leaves every note byte for byte the same. A comment that is there already (a vault copied from elsewhere) is read to start a card that has no history in Inkstead: stability from the interval, difficulty from the ease.

### Card ids

Each card block has an id, `c_` and 26 characters, kept in the note's document (`md:<item-id>`), map `cards`: id → map `at` (a Yrs sticky index into `body` at the block's start, v1 encoding) and `q` (the question when the id was given, at most 200 characters). Nothing is added to the Markdown. Typing in Inkstead moves the anchor along with the text, so a card keeps its id and history while it is edited. After an edit outside Inkstead, a block without its own anchor takes the id of a lost anchor with the same question, or one more than 80% alike.

A new id is derived from the note's document id, the question and how many blocks above have the same question, so two devices that find a new card at the same time give it the same id. When two ids still end up anchored at the same block, the lowest is the card's id and the history of both counts.

The cards of a block: the block id for the first side, `<id>.r` for the other way round, `<id>.g<n>` for cloze group `n`.

### Cards from handwriting

A lassoed part of a notebook page becomes a side of a card (LRN-06). Ink only becomes an SVG of the strokes; a selection with a PDF or a picture behind it becomes the PNG the app made of it. Images go to `_media/` next to the deck file, named `<notebook>-p<page>-<hash>.svg`. The card is written in the multi-line form, with a link back to the page on its last line:

```markdown
![[_media/biology-p003-a1b2.svg]]
?
![[_media/biology-p003-c3d4.svg]]
[[Courses/Biology.ink#page=p-01JB…|Source: Biology, p. 3]]
```

A last line `[[…|Source: …]]` is not part of the answer; the apps use it for "Open source". A side can also be typed text, or recognized text instead of the image. The default deck file of a notebook is `Flashcards/<notebook>.md`, which starts with the tag `#flashcards/<notebook>` (spaces become `-`). The card table entry of the block gets `src`: JSON with, for the question (`q`) and the answer (`a`), the notebook path (`book`), the page id, the stroke ids, the selection box and the image file. "Update from source" draws the SVG again from those strokes; when they are gone it fails and the old image stays. The same entries put a card icon on the source page.

Cards from a Cornell page: each block of strokes in the cue column (separated by at least one line height, 7.1 mm, of space) is a question, and the strokes beside it in the notes column, down to the next block, its answer. On a right-to-left page the cue column is on the right. The core does the splitting for a given column width; the Cornell page template itself is not in the app yet.

### Occlusion cards

An image followed by an `inkstead-occlusion` code block (LRN-07):

````markdown
![[_media/heart-e5f6.png]]
```inkstead-occlusion
mode: hide-all-guess-one
masks:
  - { id: 1, shape: rect, box: [0.12, 0.3, 0.2, 0.06], label: "Left atrium" }
  - { id: 2, shape: rect, box: [0.55, 0.32, 0.22, 0.06], label: "Right atrium" }
  - { id: 3, shape: path, d: "M0.4 0.7 L0.52 0.71 L0.5 0.8 Z", label: "Apex" }
```
<!--SR:!2026-10-29,4,270!2026-10-30,5,270!2026-10-27,1,230-->
````

Coordinates are relative to the image (0 to 1): `box` is `[x, y, width, height]`, `d` a closed polygon. Shapes with the same `id` are one card; the cards come in `id` order, and so do the blocks of the schedule comment. `mode` is `hide-all-guess-one` (all shapes covered, the asked one marked) or `hide-one-guess-one`. A freeform shape is simplified to a polygon in the core. Tape on a page turns into shapes in one go: the page without its tape becomes the image (SVG, or the app's PNG when there is a PDF or picture behind it) and each strip a rectangle, numbered top to bottom and along the line (from the right on right-to-left pages).

## The study document

Document `study`, synced like every other document:

- `meta` (map): `schema`.
- `reviews` (array): one map per event, in the order they were added. Fields: `card`, `deck`, `t` (Unix ms), `kind`, `dev` (device id); for ratings also `rating` (1 Again, 2 Hard, 3 Good, 4 Easy), `elapsed` (days since the card's previous rating), `ms` (time on the card, at most 60,000), `due` (Unix ms, the due time worked out when the rating was given) and `n` (the card's number of ratings before this one); for `bury` `until` (Unix ms).
- `presets` (map): preset name → JSON of the preset (below).
- `quizResults` (array): one map per finished quiz (see [Quizzes](#quizzes)).
- `timer` (map) and `sessions` (array): the study timer (see [The study timer](#the-study-timer)).

`kind` is `learn` (a new or learning card), `review`, `relearn` (a forgotten card in its relearning steps), `manual` (due set by hand, as when a backlog is spread), `suspend`, `unsuspend`, `bury` or `reset`. Undo takes the event out of the array again.

### Files

`.inkstead/study/reviews-<year>.jsonl`: one line per event, times in RFC 3339 UTC.

```json
{"card":"c_01JBC4…","deck":"biology/cell","t":"2026-10-25T09:14:03Z","rating":3,"kind":"review","elapsed":4.02,"ms":5400,"dev":"d_7Q…","due":"2026-10-30T03:00:00Z","n":3}
```

This is the only study file that cannot be rebuilt from the notes, so it belongs in every backup. A library opened with these files but without its log gets the history back from them.

`.inkstead/study/fsrs.json`: the presets, `{"presets":{"Default":{"w":[…],"retention":0.9,"decks":[],…}}}`. Fields: `w` (the 21 FSRS-6 parameters, empty for the defaults), `retention` (0.70 to 0.97), `decks` (decks and their subdecks that use it), `newPerDay` (20), `reviewsPerDay` (200), `learningSteps` (minutes, `[1, 10]`), `relearningSteps` (`[10]`), `maxInterval` (days, 36,500), `order` (`reviews-first`, `mixed` or `new-first`), `buttons` (4 or 2), `autoTrain`, `trainedAt`, `trainedAtReviews`, `errorBefore` and `errorAfter` (prediction error in percent). `Default` applies to every deck no other preset lists.

## Quizzes

A quiz file is a note tagged `#quiz` (LRN-08):

```markdown
---
tags: [quiz]
quiz: { shuffle: true, timeLimit: 600 }
---
## Which organelle makes ATP?
- [ ] Ribosome
- [x] Mitochondrion
- [ ] Golgi apparatus

## What is the capital of Iraq?
> Answer: Baghdad | بغداد
```

Each `##` heading is a question. A task list makes it multiple choice, `[x]` marking the right options; `> Answer:` (also `Antwoord:` and `الإجابة:`) makes it an open question, with accepted answers split at `|`. `timeLimit` is in seconds. Headings without options or an answer are skipped.

A quiz from a deck takes its cards: multiple choice with three wrong answers from other cards of the deck, of the same kind where possible (years with years, numbers with numbers, short text with short text, pictures with pictures); true or false with the card's own answer or another one; typed or written answers; and mix and match with 4 to 6 pairs. A deck of fewer than 4 cards gets typed and true-or-false questions only. The choice of cards and the order come from a seed, so the same seed gives the same quiz on every platform.

Typed and recognized answers are compared without case, accents, punctuation and extra spaces, with Arabic letters folded as in search. One letter off in a word of five letters or more is "almost right".

Generated questions (opt-in, with an AI engine, Q-LRN-12) are saved as a draft, `Quizzes/<note> (draft).md`, with `draft: true` and a link to the note in `source`; only well-formed questions are kept.

Finished quizzes go into the `quizResults` array of the study document and `.inkstead/study/quiz-results.jsonl`: `{"quiz":"Quizzes/Biology Ch3.md","t":"2026-10-25T09:40:00Z","score":8,"of":10,"wrong":["…"],"dev":"d_…"}`; a quiz from a deck is `deck:<deck>`. They change the schedule only with "Counts as review": Good for a right answer, Again for a wrong one.

"Export as HTML" gives one file with the questions, the checking and the score, pictures inlined, nothing loaded from the internet.

## The study timer

One timer runs per library, in the study document's `timer` map, so a timer started on one device shows on the others (LRN-09). It holds times, not a countdown: `phase` (`focus`, `short-break`, `long-break` or `stopwatch`), `startedAt`, `endsAt` (Unix ms; 0 for the stopwatch), `pausedAt` while paused, `durationMs`, `subject` (the notebook, folder or tag), `block` (the focus block in the cycle, from 1) and `dev`. When a phase ended without auto-continue the map holds `next` instead of `phase`. A device that restarts, or comes back after a long time, works the remaining time out from these, and settles the phases that ended in between. A copy goes to `.inkstead/state/timer.json`:

```json
{"phase":"focus","subject":"Courses/Biology.ink","block":2,"endsAt":"2026-10-25T09:40:00Z","startedAt":"2026-10-25T09:15:00Z"}
```

Settings: `study.timer.focus` (25 minutes), `study.timer.shortBreak` (5), `study.timer.longBreak` (15), `study.timer.longEvery` (4), `study.timer.autoContinue` (off), `study.timer.dailyNote` (off: a line `- 25 min Biology` in the daily note after each block), `study.timer.sound`.

Finished focus blocks and stopwatch sessions of a minute or more go into the `sessions` array and `.inkstead/study/sessions.jsonl`: `{"subject":"Courses/Biology.ink","start":"2026-10-25T09:15:00Z","min":25,"kind":"focus","dev":"d_…"}`. A block recorded by two devices counts once (same start and kind).

## Focus mode

Focus mode's settings are synced: `study.focus.withTimer`, `study.focus.hideStatusBar`, `study.focus.stayInNote`, and on Android `study.focus.doNotDisturb` and `study.focus.pinning` (LRN-10). While it is on, `.inkstead/state/focus-<device-id>.json` holds when it started and Android's Do Not Disturb filter from before (`{"since":…,"dndBefore":1}`), one file per device so devices in a shared folder do not overwrite each other. After a crash the next launch finds it and puts Do Not Disturb back.

## Scheduling

Every card's state is worked out from its events, replayed in time order (time, then device, card and kind), so every device with the same history gets the same state. A rating more than an hour in the future counts as given now.

- A new card goes through the learning steps: Again goes back to the first step, Hard repeats the step (halfway to the next on the first one), Good moves on, Easy finishes. After the last step the card is in review. A forgotten card goes through the relearning steps the same way.
- In review, FSRS works out the next stability and difficulty and the interval at the target retention. Hard is never longer than Good, Easy always longer.
- An interval of 3 days or more is spread: from 15% of the part between 2.5 and 7 days down to 5% above 20 days, plus a day, with a seed from the card id and its number of ratings. Within that range the rating picks the day with the fewest cards due and stores it as `due`. Replay uses that stored time as long as the card had the same number of ratings before it (`n`); otherwise it takes the seeded day.
- A study day starts at 04:00 local time (`study.dayStart`). Review cards are due at the start of their day.
- New cards per day and reviews per day count per preset. Of a two-way card or a cloze card, one new card a day comes up; the next one the day after.
- Reviews due are shown with the lowest chance of recall first, so after a break the cards most at risk come first. `study_spread_backlog` moves the rest over a number of days.

### Training

Once a preset has 1,000 ratings, `study_training_due` says so, and again after 1,000 more or a month. `study_train` trains the 21 parameters on the device and keeps them only when they predict the history better than the old ones (RMSE over bins). The apps run it in the background while charging. `study_reset_parameters` goes back to the defaults.

The current state of a card is kept in memory, worked out again when the history or the cards change; there is no table in the index for it.
