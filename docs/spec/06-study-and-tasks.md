# 6. Study and tasks

This part makes Inkstead a place to study and plan your day: checklists like Google Keep, tasks with reminders, flashcards in plain markdown, cards made from your own handwriting, and a spaced repetition scheduler that decides when you see a card again. It also covers quizzes, a study timer, focus mode, presentation mode with a laser pointer, todo.txt, calendar.txt and planners.

Reference apps: Notability (Learn: quizzes, spaced repetition flashcards, study timer, focus mode, colored laser pointer, planners), Goodnotes (Study Sets, planners linked to a real calendar), Noteful (study timer that keeps running when the app is closed), StarNote (presentation mode when screen sharing, tape for self-testing), OneNote (tasks and tags), Niman (Keep-style checklists, flashcards with a study section, presentations from markdown, todo.txt and calendar.txt with highlighting and their own screens, reminders), Obsidian (compatible syntax).

**Principle:** everything lives in plain text files that also work outside Inkstead. Flashcards use the syntax of the Obsidian Spaced Repetition plugin. Tasks use the syntax of the Obsidian Tasks plugin. todo.txt and calendar.txt follow their own open formats. What does not fit in a text file (review history) goes in readable JSONL under `.inkstead/study/`. Review data only goes into the markdown itself in vaults that use the Obsidian Spaced Repetition plugin.

**Reference tablets:** performance requirements apply to the reference tablets in [00-overview.md](00-overview.md#reference-tablets) (iPad (A16), Samsung Galaxy Tab S9 FE, Huawei MatePad 11.5 with HarmonyOS NEXT) unless stated otherwise.

## Contents

| ID | Feature | Milestone |
|---|---|---|
| [LRN-01](#lrn-01-keep-style-checklists) | Keep-style checklists | M6 |
| [LRN-02](#lrn-02-tasks-with-reminders) | Tasks with reminders | M6 |
| [LRN-03](#lrn-03-flashcards-in-markdown) | Flashcards in markdown | M7 |
| [LRN-04](#lrn-04-spaced-repetition-with-fsrs) | Spaced repetition with FSRS | M7 |
| [LRN-05](#lrn-05-study-sessions-and-statistics) | Study sessions and statistics | M7 |
| [LRN-06](#lrn-06-cards-from-selected-handwriting) | Cards from selected handwriting | M7 |
| [LRN-07](#lrn-07-occlusion-cards-with-tape) | Occlusion cards with tape | M7 |
| [LRN-08](#lrn-08-quizzes) | Quizzes | M7 |
| [LRN-09](#lrn-09-study-timer) | Study timer | M7 |
| [LRN-10](#lrn-10-focus-mode) | Focus mode | M7 |
| [LRN-11](#lrn-11-presentation-mode-for-screen-sharing-with-laser-pointer) | Presentation mode for screen sharing, with laser pointer | M6 |
| [LRN-12](#lrn-12-presentations-from-markdown) | Presentations from markdown | M6 |
| [LRN-13](#lrn-13-todotxt-with-highlighting-and-its-own-screen) | todo.txt with highlighting and its own screen | M6 |
| [LRN-14](#lrn-14-calendartxt-with-highlighting-and-its-own-screen) | calendar.txt with highlighting and its own screen | M6 |
| [LRN-15](#lrn-15-planners-linked-to-the-calendar) | Planners linked to the calendar | M6 |
| [LRN-16](#lrn-16-cards-from-a-whole-note) | Cards from a whole note | M12 |
| [Decisions](#decisions) | Q-LRN-1 to Q-LRN-13 | |

## Shared building blocks

**In the core (Rust, `inkstead-core`):**

- `tasks`: parser and writer for markdown tasks (GFM task lists with Tasks fields), todo.txt and calendar.txt. One task model for all three.
- `reminders`: computes upcoming reminders across the whole library and hands a list with stable IDs to the platform adapter. The adapter makes the system's schedule match that list exactly (old ones removed, new ones added).
- `srs`: flashcard parser (Spaced Repetition syntax), card identity, review history and scheduling with the crate `fsrs` (fsrs-rs, BSD-3-Clause).
- `slides`: markdown to slides, with the same markdown rendering as the editor (see [03-markdown.md](03-markdown.md)).
- `planner`: generates planner pages as vector pages in the ink format, with links between pages. Calendar math with ICU4X (crate `icu`), including the Hijri calendar (Umm al-Qura).

**Reminders per platform** (used by LRN-02, LRN-09, LRN-13, LRN-14):

| | iPad | Android | HarmonyOS |
|---|---|---|---|
| API | `UNUserNotificationCenter` with `UNCalendarNotificationTrigger` | `AlarmManager.setExactAndAllowWhileIdle` plus `NotificationManagerCompat` | `reminderAgentManager.publishReminder` (Background Tasks Kit) with `ReminderRequestCalendar` |
| Permissions | notification permission (`requestAuthorization`) | `POST_NOTIFICATIONS` (Android 13+), `SCHEDULE_EXACT_ALARM` (Android 12+, granted by the user) | `ohos.permission.PUBLISH_AGENT_REMINDER`, notifications enabled via `notificationManager.requestEnableNotification` |
| Limit | 64 scheduled notifications per app | no hard limit; we schedule at most 500 | 30 valid reminders per app |
| We schedule | the next 60 (4 left for the timer) | the next 500 | the next 25 (5 left for the timer) |
| Refresh | on app open, on every change, with `BGAppRefreshTask` | on every change, after `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `TIMEZONE_CHANGED`, `TIME_SET`, and daily with WorkManager | on every change, on open, and daily with `workScheduler` |
| Notification buttons | `UNNotificationCategory` with actions "Done" and "Later" | `NotificationCompat.Action` with a `PendingIntent` to a `BroadcastReceiver` | `wantAgent` with buttons (`actionButton` in the reminder) |

Without exact alarm permission, Android falls back to `setWindow` with a 10-minute window, and the settings screen says so.

---

### LRN-01 Keep-style checklists

**Goal:** make a quick list (groceries, packing, steps) and check items off with one tap. Checked items sink to the bottom (Google Keep, Niman).
**Milestone:** M6

**Behavior**
1. In the library the user taps "New checklist". A markdown note opens with a title and one empty checkbox item.
2. Enter creates a new item. Backspace on an empty item deletes it and moves to the previous one.
3. Swipe right or Tab indents an item (one level, like Keep). Swipe left or Shift-Tab outdents.
4. Tapping the checkbox checks the item. It slides with a short animation into a collapsible "Checked (n)" group at the bottom.
5. Unchecking puts the item back at the bottom of the open items.
6. Drag items by the handle on the left. Subitems move with their parent.
7. Pasting several lines makes each line an item.
8. List menu: "Uncheck all", "Delete checked items", "Copy as text", "Share".
9. Any GFM task list in a regular markdown note gets the same controls.
10. Handwritten checkboxes: in a notebook the user can place a checkbox object (toolbar) or draw a small square at the start of a line. Shape recognition (see [01-pen-and-ink.md](01-pen-and-ink.md)) offers to turn it into a checkbox. Tap the box, or draw a check mark in it with the pen, to check it.
11. Shared lists work through live sync: two people in a shared library see each other's checks within a second.

**Settings:**
- Move checked items to the bottom: **on**.
- "Checked" group collapsed by default: **off**.
- Strike through checked items: **on**.
- Recognize pen check marks in a checkbox: **on**.

**Edge cases:**
- Empty checklist on leave: not saved (no empty file).
- Checklist with 2,000 items: stays smooth (virtualized).
- Two devices move the same item at once: the CRDT picks one position; the item never appears twice.
- File edited externally (Obsidian) with checked items among open ones: Inkstead shows them in the "Checked" group but only moves them in the file on the next edit in Inkstead.
- Right-to-left: checkbox on the right, handle on the left, indent to the left.

**Data:**
- Plain markdown, for example `Groceries.md`:

```markdown
---
type: checklist
---
# Groceries

- [ ] Milk
- [ ] Bread
  - [ ] Whole wheat
- [x] Coffee
```

- Checked items are physically at the bottom of the file, so it looks the same in any editor as in Inkstead.
- `type: checklist` in the frontmatter makes the library show the note as a list (with a preview of the first items on its card).
- Checkbox in a notebook: object in `p-<ULID>.inkj`: `{ "type": "checkbox", "id": "cb_…", "checked": false, "bbox": [...], "label": ["s_…"], "task": { "due": "2026-10-30" } }`. `label` points to the strokes to the right of the box.
- Sync: markdown as CRDT text; the checkbox as part of the page CRDT.

**Platform notes**
- iPad: part of the markdown editor (SwiftUI on a `UITextView` base, see [03-markdown.md](03-markdown.md)); haptics on check with `UISelectionFeedbackGenerator`; dragging with `onDrag`/`onDrop`.
- Android: Compose `LazyColumn` with the reorderable library `sh.calvin.reorderable`; haptics with `HapticFeedbackType.LongPress`.
- HarmonyOS: ArkUI `List` with `onItemDragStart`/`onItemDrop`; haptics with `vibrator.startVibration`.

**Done when:**
- Tap on "New checklist" to typing: under 300 ms.
- Checking and the slide-down animation run at 60 fps.
- A checklist made in Inkstead opens in Obsidian with working checkboxes, and the other way around.
- A drawn check mark in a checkbox is recognized in 95 of 100 test attempts.

---

### LRN-02 Tasks with reminders

**Goal:** turn any line into a task with a date and a reminder, and see every task in the library on one screen (Niman, OneNote, Obsidian Tasks).
**Milestone:** M6

**Behavior**
1. In a markdown note the user taps a task line (`- [ ]`) and picks the clock. A picker opens with date, time, recurrence and priority.
2. The app writes the fields after the task in Tasks syntax: `📅` due, `⏳` scheduled, `🛫` start, `🔁` recurrence, priority with `🔺 ⏫ 🔼 🔽 ⏬`. The reminder is written as `(@2026-10-30 09:00)`, the syntax of the Obsidian Reminder plugin.
3. Typing works too: the app recognizes "tomorrow 9:00", "Friday", "next week" and "every Monday" in NL, EN and AR as you type, and offers to convert them.
4. At reminder time the user gets a notification with the task, the note, and the buttons "Done" and "Later" (10 minutes, 1 hour, tomorrow).
5. "Done" checks the task in the file and appends `✅ 2026-10-30`.
6. Checking a recurring task (`🔁 every week`) creates a new task with the next date directly above the checked one (as the Tasks plugin does).
7. The **Tasks** screen in the sidebar shows all open tasks from markdown, todo.txt (LRN-13) and notebook checkboxes (LRN-01). Groups: Overdue, Today, Next 7 days, Later, No date.
8. Filters by folder, tag, project and priority. Filters can be saved.
9. Tapping a task opens the source at the right line or spot on the page.
10. Action items from a summary (see AUD-16 in [05-audio-and-recognition.md](05-audio-and-recognition.md)) and from voice notes become tasks with one tap.

**Settings:**
- Default reminder time when only a date is picked: **09:00**.
- Remind on: **all devices** (choosing "Done" or "Later" on one device clears the notification elsewhere through sync), this device only.
- Recognize natural language while typing: **on**.
- Syntax for new tasks: **Tasks emoji**, Dataview fields (`[due:: 2026-10-30]`).
- Ask for exact alarms (Android): **at the first reminder**.

**Edge cases:**
- No notification permission: the Tasks screen shows a banner with an explanation and a button to system settings. Tasks still work, without notifications.
- More reminders than the system allows: only the next ones are scheduled (see the table above). The window moves forward after each notification and on every app open.
- Time zone change (travel): timed reminders follow the device's local time, like an alarm clock. A fixed zone is possible with `(@2026-10-30 09:00 Europe/Amsterdam)`.
- Device was off at reminder time: on boot, one summary notification "3 missed reminders".
- Task changed in Obsidian or another editor: the core picks up the change on read and reschedules.
- Recurrence rules are stored in English (`every week`), as the Tasks plugin expects. The app shows them in the user's language.
- Right-to-left: in Arabic text the emoji fields come after the task text in reading order. The parser reads them in character order, so both directions work.

**Data:**
- In the markdown file itself:

```markdown
- [ ] Hand in biology report ⏫ 📅 2026-10-31 (@2026-10-30 19:00)
- [ ] Water the plants 🔁 every week 📅 2026-10-27
- [x] Call the dentist ✅ 2026-10-24
```

- Also read: Dataview fields `[due:: …]`, `[scheduled:: …]`, `[repeat:: …]`.
- Missed and snoozed reminders in `.inkstead/state/reminders.json` (per device, not synced). "Later" does write the new time into the file so other devices pick it up.
- The R-15 reminder ID is `r2-` and 24 hex digits of a BLAKE3 hash of the library's lasting ID, the task ID, and the fire time. A notebook checkbox keeps its task ID when its label changes, so an adapter updates the scheduled request's content under the same ID when the time stays the same.
- Current native clients still schedule and cancel with `id`, the pre-R-15 `r-` hash of path, task text without fields, and fire time. The bindings also return that value as `legacyId`, the R-15 value as `scopedId`, and the owning `libraryId`. To switch, publish the replacement under `scopedId` before canceling `legacyId` and save progress after each step.
- Each reminder action carries the owning library ID and task ID. A lookup can find a task that was already completed, report that it is gone after a complete read, or report that it is unknown after an incomplete read. Keep a reminder whose task is unknown. A reminder from another library leaves the open library alone.

**Platform notes**
- iPad: see the reminders table. Notifications with `interruptionLevel = .timeSensitive` (entitlement `com.apple.developer.usernotifications.time-sensitive`) when the user turns that on. Actions via `UNNotificationAction`.
- Android: see the table. Channel "Reminders" (`NotificationChannel`, `IMPORTANCE_HIGH`). Explanation and a button to `ACTION_REQUEST_SCHEDULE_EXACT_ALARM` when `canScheduleExactAlarms()` is false.
- HarmonyOS: see the table. `ReminderRequestCalendar` with `actionButton` (types `ACTION_BUTTON_TYPE_CLOSE` and `ACTION_BUTTON_TYPE_SNOOZE`) and `wantAgent` to open the note.

**Done when:**
- A reminder fires within 1 minute of the set time on all three platforms, also after a device restart (Android with exact alarms; without them, within 10 minutes).
- "Done" in a notification on the iPad checks the task and clears the notification on an online Android tablet within 5 seconds.
- The Tasks screen loads 5,000 tasks from 1,000 files in under 500 ms.
- Tasks written by Inkstead are read correctly by the Obsidian Tasks and Reminder plugins (test vault in CI).

---

### LRN-03 Flashcards in markdown

**Goal:** write flashcards in plain markdown, inside your notes or in a separate file. The syntax matches the Obsidian Spaced Repetition plugin, so existing cards work right away (Notability, Goodnotes Study Sets, Niman).
**Milestone:** M7

**Behavior**
1. The user writes cards in a markdown note in one of the forms below. The editor detects them and shows a small card icon in the margin.
2. Single line, one direction: `Question::Answer`
3. Single line, both directions: `Question:::Answer` (creates two cards).
4. Multi-line, one direction: the question on one or more lines, then a line with only `?`, then the answer. The card ends at a blank line.
5. Multi-line, both directions: as above, with `??` as separator.
6. Cloze: `==highlight==`, `**bold**` or `{{braces}}` in a sentence with a deck tag. Each gap becomes its own card. The Anki form `{{c1::answer::hint}}` is read too; equal numbers belong to the same card.
7. Deck: the tag `#flashcards` makes a note or block of cards a deck. Subdecks use nested tags: `#flashcards/biology/cell`. The tag can sit in the frontmatter (applies to the whole file) or on a line above the cards.
8. Cards can contain images, handwriting (as embedded SVG), audio (`![[pronunciation.m4a]]`), KaTeX and code.
9. A "New card" button in the editor inserts a template (`::` at the cursor, or a block with `?`).
10. The study screen (LRN-05) lists all decks with counts of new, learning and due cards.

**Settings:**
- Deck tag: **`#flashcards`** (configurable, as in the Obsidian plugin).
- Decks per folder too: **off** (on: every folder under `Flashcards/` becomes a deck).
- Cloze forms: **`==…==` and `{{…}}` on**, `**…**` off (otherwise bold text turns into gaps too easily).
- Separators: **`::`, `:::`, `?`, `??`** (configurable).
- Write review data into the file (`<!--SR:…-->`): **only in vaults with the Obsidian Spaced Repetition plugin**, or never. There is no option to write it elsewhere (Q-LRN-3).

**Edge cases:**
- `::` in regular text without a deck tag: not a card.
- `::` in a code block or inline code: ignored.
- Card in a file with a YAML error: cards are read, the frontmatter tag is not; the editor reports the error.
- Card without an answer: shown with a margin warning and not scheduled.
- Card moved to another file or text changed: the core keeps its history (see Data).
- Duplicate cards (same question and answer in the same deck): the editor shows a warning; they are scheduled separately.
- Arabic cards: question and answer each get their own direction. `::` and `?` work the same in both directions.
- Very large decks (50,000 cards): parsing runs in the core, in the background, incrementally per file.
- Plugin installed in a vault later: comments are written from each card's next review. Plugin removed: existing comments stay, no new ones are written.
- `<!--SR:…-->` comments in a file outside a plugin vault (copied in from elsewhere): read once to import the schedule (LRN-04 step 7), then left as they are. The review history wins.

**Data:**
- Plain markdown, for example `Flashcards/Biology.md` in a vault with the Spaced Repetition plugin. Outside such a vault the same file has no `<!--SR:…-->` lines and the schedule lives only in the review history (LRN-04).

```markdown
---
tags: [flashcards/biology]
---
# Cell

Powerhouse of the cell::Mitochondrion
<!--SR:!2026-10-29,4,270-->

Nucleus:::Contains the DNA
<!--SR:!2026-10-28,3,250!2026-11-02,8,270-->

Name the three parts of a nucleotide.
?
- Phosphate group
- Sugar (deoxyribose)
- Nitrogenous base
<!--SR:!2026-11-05,12,290-->

The ==ribosome== makes proteins.
<!--SR:!2026-10-27,1,230-->
```

- Plugin detection: the vault has `.obsidian/plugins/obsidian-spaced-repetition/` and the plugin is listed in `.obsidian/community-plugins.json`. The core checks on open and through the file watcher.
- The comment `<!--SR:!date,interval,ease-->` follows the Obsidian plugin exactly. Bidirectional or multi-gap cards get several blocks in a row. Inkstead writes the due date, the interval in days, and an ease value derived from FSRS difficulty (see LRN-04), so the user can keep reviewing in Obsidian.
- Card identity: in the CRDT of each markdown file the core keeps a card table (Yrs `Map`) with a fixed ID per card (`c_` and 26 characters, derived from the note, the question and its occurrence, so two devices that find the same new card give it the same ID) and a `StickyIndex` at the card's position. Edits in Inkstead move the index along, so the ID stays. After edits outside Inkstead the core re-matches on text (same question, or over 80% similarity at the same position). No extra IDs go into the markdown file. Details in [study-format.md](../formats/study-format.md).
- Sync: the markdown file and card table sync together as one CRDT document.

**Platform notes**
- All three: detection, parsing and the deck model live in the core. The platform shows the card icon in the editor margin (see [03-markdown.md](03-markdown.md)).
- iPad: margin icon as a decoration in the editor's text view.
- Android: margin icon in the Compose editor.
- HarmonyOS: margin icon in the ArkUI editor.

**Done when:**
- An Obsidian vault with 5,000 Spaced Repetition plugin cards imports without loss: same card count and same due dates (test vault in CI).
- After reviewing in Inkstead, the Obsidian plugin reads the updated `<!--SR:…-->` comments without errors.
- In a library without the plugin, a full review session leaves every markdown file byte-identical.
- Parsing 50,000 cards takes under 3 seconds on the typical reference tablets; a change in one file is processed in under 50 ms.
- A card whose question is edited in Inkstead keeps its history (test with 100 edits).

---

### LRN-04 Spaced repetition with FSRS

**Goal:** each card shows up right when you are about to forget it, so you learn more in less time.
**Milestone:** M7

**Decision: FSRS, not SM-2.**
- FSRS (Free Spaced Repetition Scheduler) is the open algorithm Anki has used by default since 2023. It tracks three values per card: stability, difficulty and retrievability.
- On the open-spaced-repetition benchmark (reviews from about 10,000 Anki users), FSRS predicts recall much better than SM-2. In practice that means 20 to 30% fewer reviews at the same retention.
- FSRS adapts to the user: its parameters are trained on your own reviews, on the device.
- You pick your target retention (for example 90%). SM-2 cannot do that.
- There is a good open Rust implementation, the crate `fsrs` (fsrs-rs, BSD-3-Clause), with scheduler and trainer. It fits straight into the core.
- SM-2 stays only for compatibility: the ease value in `<!--SR:…-->` (in vaults with the plugin), and importing cards already reviewed in Obsidian.

**Behavior**
1. After each rating (LRN-05) the core uses FSRS-6 to compute new stability and difficulty, and the next date at the target retention.
2. Ratings: **Again** (1), **Hard** (2), **Good** (3), **Easy** (4). In two-button mode: Wrong (1) and Right (3).
3. New cards go through short learning steps (default 1 and 10 minutes). A forgotten card gets one relearning step (10 minutes).
4. Intervals get a small random spread ("fuzz") so cards learned together do not always come back together.
5. Load balancing: within the fuzz range the core picks the day with the fewest scheduled cards.
6. Training: once a deck preset has 1,000 reviews, the core trains the 21 FSRS-6 parameters on the device. After that, monthly or every 1,000 new reviews, while charging. The user sees the improvement ("prediction error from 6.1% to 4.3%") and can revert to the defaults.
7. Importing from SM-2: for a card with an `<!--SR:…-->` comment but no history in Inkstead, the core sets initial stability to the existing interval and derives difficulty from the ease value.
8. Writing back to the SM-2 comment, only in vaults with the Spaced Repetition plugin (LRN-03): after each review the core writes the new date and interval into the comment. Ease becomes `ease = round(130 + (10 − difficulty) × 20)`, clamped to 130 to 350.
9. Day boundary: a study day starts at 04:00 local time.

**Settings:** (per deck preset; one preset applies to one or more decks)
- Target retention: 70 to 97%, **90%**.
- New cards per day: **20**.
- Maximum reviews per day: **200**.
- Learning steps: **1m 10m**. Relearning steps: **10m**.
- Maximum interval: **36,500 days**.
- Order: **reviews first, then new**; mixed; new first.
- Rate with: **four buttons**, two buttons.
- Train parameters automatically: **on**.
- Start of study day: **04:00**.

**Edge cases:**
- Long break (backlog of 1,000 cards): the core sorts by lowest current retrievability first, so the most at-risk cards come first. The app offers to spread the backlog over 7 days.
- Reviewed on two devices at once, offline: both reviews go into the history. The core recomputes state over all reviews in time order, so every device ends up with the same result.
- Device clock wrong: reviews timestamped more than 1 hour in the future get the sync server's receive time.
- History lost (e.g. only the markdown was copied): the core falls back to the `<!--SR:…-->` comment (step 7) where there is one. Without it the cards start as new, which is why the history is in every backup.
- Card suspended or buried: recorded as an event in the history, not in the markdown file.
- Training fails or produces worse parameters: the old ones stay.

**Data:**
- Review history: a CRDT list per library, mirrored to `.inkstead/study/reviews-2026.jsonl` (one file per year, one line per review). This is the only study file that cannot be rebuilt; it is included in backups and exports.

```json
{"card":"c_01JBC4…","deck":"biology/cell","t":"2026-10-25T09:14:03Z","rating":3,"kind":"review","elapsed":4.02,"ms":5400,"dev":"d_7Q…"}
```

- `kind` is `learn`, `review`, `relearn`, `manual`, `suspend`, `unsuspend`, `bury` or `reset`.
- Parameters per deck preset in `.inkstead/study/fsrs.json` (`{"presets":{"Default":{"w":[…21 numbers…],"retention":0.9,"decks":["biology"]}}}`), synced.
- Current state per card (stability, difficulty, due date) is worked out from the history and kept in memory while the history stays the same (100,000 reviews replay in well under a second), so there is no table in the index for it.
- Due date and interval also in the markdown file, in vaults with the Spaced Repetition plugin (LRN-03).

**Platform notes**
- All three: the algorithm, training and scheduling live in the core. Training uses the CPU backend of the `fsrs` crate (built on `burn`) in a background job (see the background jobs section in [05-audio-and-recognition.md](05-audio-and-recognition.md)).
- iPad: training as a `BGProcessingTaskRequest` with `requiresExternalPower`.
- Android: training with WorkManager, charging required.
- HarmonyOS: training with `workScheduler`, charging required.

**Done when:**
- The scheduler gives the same intervals as the reference for the official fsrs-rs test cases.
- The same history gives exactly the same due dates on iPad, Android and HarmonyOS (deterministic test, fuzz with a fixed seed per card).
- Training on 10,000 reviews takes under 30 seconds on the typical reference tablets.
- A vault reviewed with SM-2 in Obsidian shows no spike after import: the distribution of due dates over the next 30 days differs by less than 10%.

---

### LRN-05 Study sessions and statistics

**Goal:** a calm screen for reviewing cards with the pen or keyboard, plus an overview of your progress (Notability Learn, Niman).
**Milestone:** M7

**Behavior**
1. The sidebar has "Study". It shows all decks as a tree with per-deck counts: new (blue), learning (orange), due (green). At the top: "Study all" and your current streak of consecutive study days.
2. The user picks a deck. The session starts with the first card's question side.
3. Below the question is a scratch area where the user can write the answer with the pen first. It is not saved.
4. Tapping the card, Space, or "Show answer" flips the card. For a cloze, the gap is filled in.
5. Rating buttons appear under the answer, each with its next interval ("10 min", "2 d", "5 d", "12 d").
6. After the last card: a short summary (cards, time, percent correct) and "10 more new" or "Done".
7. During a session: undo the last rating, edit the card (opens the source in a panel), suspend, bury until tomorrow, open source.
8. Audio on a card plays automatically. Text can be read aloud with the device's system voice.
9. Statistics: study-day calendar (heatmap), reviews per day, actual retention per month (share of reviews not rated Again), 30-day forecast, stability and difficulty distribution, time per card.
10. Keyboard shortcuts: Space (flip), 1 to 4 (rate), U (undo), E (edit), S (suspend).

**Settings:**
- Show scratch area: **on**.
- Show next interval on buttons: **on**.
- Play audio automatically: **on**.
- Read aloud: **off**.
- Daily goal: **none**, or a number of cards.
- Study reminder: **off**, or a daily time (through LRN-02 reminders).

**Edge cases:**
- Nothing due: "All done for today" with the time until the next card and a "Practice more" button (does not affect scheduling).
- Card references a missing image or SVG: a placeholder with the file name; the card can still be rated.
- Card edited on another device during the session: the new version shows the next time the card comes up.
- Right-to-left: buttons run from right (Again) to left (Easy); shortcuts stay 1 to 4.
- Read aloud in a language with no system voice on the device: the button is disabled with an explanation.
- Accessibility: every button has a label for VoiceOver, TalkBack and the HarmonyOS screen reader; flipping works with a screen reader gesture.

**Data:**
- Each rating: one line in the review history (LRN-04), plus the updated `<!--SR:…-->` in the markdown file in vaults with the plugin (LRN-03).
- Time per card (`ms`) in the history, capped at 60 seconds (longer counts as 60).
- Statistics are computed from the history; nothing extra is stored.
- The study streak is computed from the history too.

**Platform notes**
- iPad: SwiftUI with `rotation3DEffect` for the flip; scratch area with the same ink engine as notebooks; read aloud with `AVSpeechSynthesizer`; shortcuts with `.keyboardShortcut`; heatmap with Swift Charts.
- Android: Compose with `graphicsLayer { rotationY }`; scratch area with the ink engine (androidx.ink); read aloud with `TextToSpeech`; shortcuts with `onKeyEvent`; charts with Compose `Canvas`.
- HarmonyOS: ArkUI with a `rotate` animation; scratch area with the ink engine in the XComponent; read aloud with `textToSpeech` (Core Speech Kit) where the language is available; shortcuts with `onKeyEvent`; charts with `Canvas`.

**Done when:**
- Rating to next card: under 100 ms.
- The flip runs at 60 fps (120 fps on displays that support it).
- The statistics screen opens in under 500 ms with 100,000 reviews in the history.
- A full session can be completed using only a screen reader (manual test on all three platforms).

---

### LRN-06 Cards from selected handwriting

**Goal:** turn handwritten notes into flashcards in a few taps, without retyping (Notability, Goodnotes).
**Milestone:** M7

**Behavior**
1. In a notebook the user lassos the question (handwriting, an image or part of a PDF) and picks "Make flashcard".
2. A panel opens with the selection as the Question. For the Answer there are three options:
   - "Select answer": lasso a second area on the same or another page.
   - "Type answer".
   - "Write answer": a small writing area in the panel.
3. Each side has a "Convert to text" toggle. It uses handwriting recognition (see AUD-12 in [05-audio-and-recognition.md](05-audio-and-recognition.md)) and puts text on the card instead of an image. The text can be corrected before saving.
4. The user picks the deck (default: this notebook's deck) and direction (one or both).
5. "Save" adds the card to the deck file with a link back to the source page.
6. Quick mode: after saving, the mode stays on. Each next lasso is a question, the one after it the answer. A counter shows how many cards were made. "Done" ends the mode.
7. Cornell cards: on a page with the Cornell template the user picks "Cards from Cornell page". Each block in the left (cue) column becomes a question; the answer is the part on the right at the same height, up to the next block. The user sees a preview and can uncheck blocks.
8. A card from handwriting is a snapshot. The card has "Update from source", which re-renders the image from the same strokes.
9. The source page shows a small card icon next to each selected area. Tapping it shows the card and its review status.

**Settings:**
- Default deck for a notebook: **`Flashcards/<notebook name>.md`** with tag `#flashcards/<notebook name>`.
- Convert to text by default: **off**.
- Show card icons on the source page: **on**.
- Include background (paper lines) in the image: **off**.

**Edge cases:**
- Empty lasso: "Nothing selected".
- Very large selection (whole page): allowed; the image is scaled to stay readable (at most 2,048 px on the long side for PNG; SVG unlimited).
- Selection over a PDF: the image contains both PDF and ink (rasterized as PNG). Ink only stays SVG.
- Source page deleted: the card still works; the source link shows "Source not found".
- Source strokes erased, then "Update from source": the app warns that the source is empty and keeps the old image.
- Cornell page without clear blocks: the app makes no cards and explains how blocks are detected (at least one line height of whitespace between blocks).
- Right-to-left: with a mirrored Cornell template the cue column is on the right; detection follows the template.

**Data:**
- Images in `Flashcards/_media/` as `biology-p003-<short hash>.svg` (ink only) or `.png` (with PDF or image).
- Card in the deck file, in the multi-line form from LRN-03:

```markdown
![[_media/biology-p003-a1b2.svg]]
?
![[_media/biology-p003-c3d4.svg]]
[[Courses/Biology.ink#p003|Source: Biology, p. 3]]
```

- The source-to-card link (which strokes) lives in the deck file's card table (LRN-03): `{ "card": "c_…", "src": { "book": "Courses/Biology.ink", "page": "p003", "strokes": ["s_…"], "bbox": [...] } }`.
- Sync: deck file and images as regular files; the card table in the CRDT.

**Platform notes**
- iPad: lasso selection from the ink engine (see [01-pen-and-ink.md](01-pen-and-ink.md)); SVG and PNG generated in the core; panel as a SwiftUI `.sheet` with a small canvas for "Write answer".
- Android: lasso from the ink engine; panel as a `ModalBottomSheet`.
- HarmonyOS: lasso from the ink engine; panel with `bindSheet`.

**Done when:**
- Lasso to saved card: at most 3 taps when the answer is also a lasso.
- In quick mode a test user makes 20 cards in under 2 minutes.
- A card's SVG matches the source (visual comparison, deviation under 1 px).
- A deck file with handwriting cards opens in Obsidian with visible images and works in the Spaced Repetition plugin.

---

### LRN-07 Occlusion cards with tape

**Goal:** cover parts of an image, diagram or page and quiz yourself, like tape on paper (StarNote: tape for self-testing; Anki: Image Occlusion).
**Milestone:** M7

**Behavior**
1. The user lassos an area (for example a diagram of the heart) and picks "Occlusion card".
2. An editor opens with the image. The user drags rectangles or draws freeform shapes over the parts to hide. Each shape gets a number.
3. A shape can optionally get a label (the answer as text), which also makes the card searchable.
4. Two modes:
   - Hide all, guess one (default): all shapes are covered; the one being asked is marked red.
   - Hide one, guess one: only the shape being asked is covered.
5. Each shape is its own card with its own schedule (LRN-04). Shapes with the same group number form one card.
6. From the page itself: tape already on a page (the tape tool from [01-pen-and-ink.md](01-pen-and-ink.md)) can be converted in one go with "Make occlusion cards from tape". Each tape strip becomes a shape.
7. In a review session the user taps the card to remove the cover and see the answer.

**Settings:**
- Mode: **hide all, guess one**.
- Cover color: **gray with stripe pattern**; the shape being asked **red**.

**Edge cases:**
- Overlapping shapes: asked separately; the topmost is shown first.
- Image resized after creation: shapes use relative coordinates (0 to 1) and scale along.
- Shape deleted after reviews: its card disappears; the history stays in the log.
- Obsidian without Inkstead: the image is visible and the shapes appear as a readable code block below it. They cannot be reviewed in the Spaced Repetition plugin, which has no occlusion cards.
- E-ink mode: covers in solid black and white.

**Data:**
- In the deck file, as an image followed by a code block:

````markdown
![[_media/heart-e5f6.png]]
```inkstead-occlusion
mode: hide-all-guess-one
masks:
  - { id: 1, shape: rect, box: [0.12, 0.30, 0.20, 0.06], label: "Left atrium" }
  - { id: 2, shape: rect, box: [0.55, 0.32, 0.22, 0.06], label: "Right atrium" }
  - { id: 3, shape: path, d: "M0.40 0.70 L0.52 0.71 L0.50 0.80 Z", label: "Apex" }
```
<!--SR:!2026-10-29,4,270!2026-10-30,5,270!2026-10-27,1,230-->
````

- The `<!--SR:…-->` comment has one block per shape, in `id` order. Like other cards, it is only written in vaults with the Spaced Repetition plugin (LRN-03).
- Sync: like regular markdown.

**Platform notes**
- iPad: editor in SwiftUI with `Canvas`; freeform shapes through the ink engine (path simplified to a polygon in the core).
- Android: editor with Compose `Canvas`.
- HarmonyOS: editor with ArkUI `Canvas`.

**Done when:**
- An occlusion card with 10 shapes can be made in under 1 minute.
- Tape on a page converts in one tap into as many cards as there are tape strips.
- Shapes sit in exactly the same spot on all three platforms (coordinate comparison in the core).

---

### LRN-08 Quizzes

**Goal:** test yourself with different question types before an exam (Notability: quizzes, Mix and Match, full-screen quizzes, sharing quizzes with people who do not have Notability).
**Milestone:** M7

**Behavior**
1. The user picks "Quiz" on a deck, a quiz file or (optionally, with AI) a note.
2. Setup: number of questions (default 10), question types, time limit (default none), hard cards only (low stability).
3. Question types:
   - Multiple choice: the right answer plus three distractors. Distractors come from other cards' answers in the same deck, preferably of the same kind (number with number, year with year, short text with short text). With an embedding model (see AUD-15) the core picks distractors that are close in meaning.
   - True or false: the question with its own answer or another card's answer.
   - Type: the user types the answer.
   - Write: the user writes the answer with the pen. The app recognizes it (AUD-12) and compares. When the answer is a drawing, the user grades it.
   - Mix and Match: 4 to 6 questions and answers shuffled; the user draws lines or drags pairs together.
4. Comparing typed or written answers ignores case, accents and punctuation. Arabic is normalized as in search (AUD-14). One letter off in words of 5 or more letters gives "Almost right: count it?".
5. The quiz runs full screen with a progress bar and the time, if any.
6. Afterwards: score, the wrong answers with the right ones, and a "Practice mistakes" button.
7. By default quiz results do not change flashcard scheduling. With "Counts as review" on, wrong cards get Again and right cards get Good.
8. Quiz file: a markdown file tagged `#quiz` with your own questions (see Data).
9. Sharing: "Export as HTML" creates one self-contained HTML file with the quiz, no tracking and no internet needed. Anyone can open it in a browser.
10. Generated questions (optional): with an AI engine (AUD-15) the app writes quiz questions from a note. They land as a draft in a quiz file that the user reviews and saves.

**Settings:**
- Number of questions: **10**.
- Types: **multiple choice, type, mix and match**.
- Counts as review: **off**.
- Time limit: **none**, 5, 10, 20, 30 minutes.
- Shuffle answer order: **on**.

**Edge cases:**
- Deck with fewer than 4 cards: no multiple choice or mix and match; the app uses type and true or false.
- Cards with image answers: multiple choice shows images; type is skipped.
- App backgrounded during a timed quiz: time keeps running (like a real exam); the app says so at the start.
- AI-generated quiz with mistakes: questions always start as a draft; nothing goes into a deck without review.
- Right-to-left: mix and match is mirrored (questions right, answers left).

**Data:**
- Quiz file, for example `Quizzes/Biology Ch3.md`:

```markdown
---
tags: [quiz]
quiz: { shuffle: true, timeLimit: 600 }
---
## Which organelle makes ATP?
- [ ] Ribosome
- [x] Mitochondrion
- [ ] Golgi apparatus

## The nucleus contains DNA.
- [x] True
- [ ] False

## What is the capital of Iraq?
> Answer: Baghdad | بغداد
```

- Each heading is a question. A task list makes it multiple choice (`[x]` is correct). `> Answer:` makes it an open question; `|` separates accepted variants.
- Results in `.inkstead/study/quiz-results.jsonl` (`{"quiz":"Quizzes/Biology Ch3.md","t":"…","score":8,"of":10,"wrong":["…"]}`), synced.
- Exported HTML is a standalone file wherever the user saves it; Inkstead keeps nothing of it.

**Platform notes**
- iPad: SwiftUI; mix and match with dragging (`draggable`/`dropDestination`) or pen lines; full screen with `.persistentSystemOverlays(.hidden)`.
- Android: Compose; dragging with `Modifier.dragAndDropSource`/`dragAndDropTarget`; full screen with `WindowInsetsControllerCompat.hide(WindowInsetsCompat.Type.systemBars())`.
- HarmonyOS: ArkUI; dragging with `onDragStart`/`onDrop`; full screen with `window.setWindowSystemBarEnable([])`.
- All three: question selection, distractors and HTML export in the core.

**Done when:**
- A 10-question quiz from a 500-card deck is ready in under 500 ms (without embeddings) and under 2 seconds (with embeddings).
- In a test with 50 multiple choice questions, a test panel rates at least 80% of distractors as plausible.
- The HTML export works offline in Safari, Chrome and Firefox and is under 2 MB without images.
- A written answer is compared correctly in 90% of test cases (test set of 100 clearly written answers).

---

### LRN-09 Study timer

**Goal:** study in blocks with breaks (Pomodoro) and see how much time goes to each subject. The timer keeps running when the app is closed (Notability, Noteful).
**Milestone:** M7

**Behavior**
1. The user starts the timer from the toolbar, the study screen or a widget.
2. Default: 25 minutes study, 5 minutes break, 15 minutes break after 4 blocks. A free stopwatch is also available.
3. The timer belongs to a subject: the open notebook or folder, or a chosen tag.
4. A small draggable timer sits in a corner of the screen. Tap to pause; long press to stop or skip.
5. The timer keeps running when the app is backgrounded or closed. The system shows the remaining time (Live Activity, countdown notification).
6. At the end of a block: sound and notification. With "auto-continue" the break starts by itself.
7. After a session the block count and time per subject go into the statistics. Optionally a line is added to the daily note ("25 min Biology").
8. Statistics: time per day and per subject, last 7 and 30 days.

**Settings:**
- Study block: **25 min** (5 to 120).
- Short break: **5 min**. Long break: **15 min**, after **4** blocks.
- Auto-continue: **off**.
- End sound: **on** (choice of 4 sounds).
- Start focus mode with the timer: **off** (see LRN-10).
- Line in daily note: **off**.

**Edge cases:**
- Device restarts during a block: the timer works from the stored end time; after boot it shows the correct remaining time or reports that the block has ended.
- Timer on two devices: one timer runs per library. Starting on a second device shows the first device's running timer (through sync).
- System clock changes: the timer uses a monotonic clock for display and the UTC end time for recovery.
- Notifications off: the timer works in the app, and the app warns that there will be no signal when it is closed.
- Block stopped before 1 minute: not counted in statistics.

**Data:**
- Running timer in synced state: `.inkstead/state/timer.json` (`{"phase":"focus","endsAt":"2026-10-25T09:40:00Z","subject":"Courses/Biology.ink","block":2}`).
- Finished sessions in `.inkstead/study/sessions.jsonl` (`{"subject":"Courses/Biology.ink","start":"…","min":25,"kind":"focus"}`), synced.

**Platform notes**
- iPad: Live Activity with ActivityKit and `Text(timerInterval:)` for the countdown; local notification at the end with `UNTimeIntervalNotificationTrigger`; optionally AlarmKit (iPadOS 26) so the end signal breaks through a Focus (asks permission); widget with WidgetKit.
- Android: countdown notification (`setUsesChronometer(true)` and `setChronometerCountDown(true)`), on Android 16 as a Live Update (promoted ongoing notification with `Notification.ProgressStyle`); exact alarm for the end; widget with Jetpack Glance.
- HarmonyOS: `ReminderRequestTimer` (countdown reminder) through `reminderAgentManager` for the end; ongoing notification with Notification Kit; Live View Kit if the app gets approved for it; service widget.

**Done when:**
- The end signal fires within 2 seconds of the right time, also when the app is closed (all three platforms; Android with exact alarms).
- A timer started on the iPad shows up within 2 seconds on an online Android tablet with the same remaining time (within 1 second).
- With the screen off the timer uses under 1% battery per hour.

---

### LRN-10 Focus mode

**Goal:** remove every distraction so only your note is left (Notability: focus mode).
**Milestone:** M7

**Behavior**
1. The user turns on focus mode with the toolbar button, a keyboard shortcut, or together with the study timer.
2. The app hides the sidebar, tabs, toolbar (only a small pen picker stays) and the system status bar.
3. Inkstead's own notifications are held until focus ends, except the timer signal.
4. The screen stays on while focus mode is on.
5. "Stay in this note" (optional): switching to another note asks for confirmation first.
6. To leave focus mode: swipe down from the top or tap the small corner button.
7. System integration:
   - iPad: Inkstead offers a Focus filter. In a system Focus (for example "Study") the user picks which folders Inkstead shows and whether focus mode starts automatically.
   - Android: optionally Inkstead turns on Do Not Disturb during focus (needs notification policy access). Optional screen pinning.
   - HarmonyOS: in-app focus mode only; the system gives apps no access to Do Not Disturb.

**Settings:**
- Start focus mode with the timer: **off**.
- Hide status bar: **on**.
- Stay in this note: **off**.
- Turn on Do Not Disturb (Android): **off**.
- Screen pinning (Android): **off**.

**Edge cases:**
- Do Not Disturb permission revoked: focus mode works without system silence; the app mentions this once.
- Other windows (Split View, Stage Manager, floating window): focus mode only applies to the Inkstead window.
- App crashes in focus mode with Do Not Disturb on: on next launch Inkstead restores the previous Do Not Disturb state.
- Accessibility: the hidden toolbar stays reachable for screen readers through a rotor or menu action "Show toolbar".

**Data:**
- Settings only (synced). The previous Do Not Disturb state on Android in `.inkstead/state/focus-<device-id>.json` (one file per device, so devices sharing a cloud folder keep their own).
- Focus sessions count in `sessions.jsonl` when the timer runs.

**Platform notes**
- iPad: `SetFocusFilterIntent` (App Intents) for the Focus filter; `INFocusStatusCenter` to see whether a system Focus is on; `UIApplication.shared.isIdleTimerDisabled = true`; `prefersStatusBarHidden` and `.persistentSystemOverlays(.hidden)`.
- Android: `NotificationManager.setInterruptionFilter(INTERRUPTION_FILTER_PRIORITY)` after `isNotificationPolicyAccessGranted`; `Activity.startLockTask()` for pinning; `FLAG_KEEP_SCREEN_ON`; `WindowInsetsControllerCompat` with `BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE`.
- HarmonyOS: `window.setWindowKeepScreenOn(true)`; `window.setWindowLayoutFullScreen(true)` and `setWindowSystemBarEnable([])`.

**Done when:**
- Turning it on or off takes under 300 ms with a smooth transition.
- No Inkstead notification except the timer signal appears during focus mode (test with 5 scheduled reminders).
- On Android, Do Not Disturb is always restored to its previous state after focus, also after a force stop (test).

---

### LRN-11 Presentation mode for screen sharing, with laser pointer

**Goal:** show your notebook, PDF or slides on a big screen or in a video call without toolbars, with a laser pointer to point at things (StarNote: presentation mode when screen sharing; Notability: colored laser pointer).
**Milestone:** M6

**Behavior**
1. When the user connects an external display or starts screen sharing, Inkstead asks "Turn on presentation mode?" (or turns it on per the setting).
2. With an external display (cable, wireless display, Stage Manager): the external display shows only the page, clean, with no toolbars or borders. The tablet keeps the full interface with toolbar, page overview and notes.
3. When mirroring or screen sharing (one screen for both): the app hides toolbars, sidebar and Inkstead notifications. A small translucent corner button brings the toolbar back briefly.
4. Laser pointer: pick the laser in the toolbar. Two styles:
   - Trail: a glowing line that fades after 1.5 seconds.
   - Dot: a glowing dot that follows the pen. On tablets with pen hover, the dot follows the pen without touching the screen.
5. Laser colors: red (default), green, blue, yellow, pink, white.
6. Laser strokes are never saved and are not part of undo.
7. In a shared library with live collaboration, others see your laser in real time (over the sync awareness channel) with your name next to it.
8. Turning pages while presenting: swipe, arrow keys, a clicker (a Bluetooth keyboard device that sends arrows or Page Up/Down), or the toolbar buttons.
9. Drawing while presenting: regular ink is saved as usual. "Temporary ink" makes strokes disappear after 5 seconds, like a second laser.

**Settings:**
- On external display or screen sharing: **ask**, always turn on, never.
- Laser style: **trail**, dot.
- Laser color: **red**.
- Trail fade time: 0.5 to 5 s, **1.5 s**.
- Laser visible to collaborators: **on**.
- Temporary ink: **off**.

**Edge cases:**
- Screen sharing cannot be detected (no platform API): the user turns presentation mode on by hand.
- External display with a different aspect ratio (16:9 versus the tablet's 4:3): the page is scaled to fit with black or white bars (per theme).
- External display disconnected: the app returns to the normal view without losing anything.
- Dark theme on the tablet: the external display follows the page, not the theme, unless "dark presentation" is on.
- Right-to-left: the tablet toolbar is mirrored; the page itself is not.
- E-ink tablet: the laser shows a dot without glow or animation.

**Data:**
- Nothing from the laser is saved. Laser points travel as ephemeral events over the Yrs awareness channel (not in the CRDT history).
- Settings in app settings (synced).

**Platform notes**
- iPad: external display through a `UIWindowScene` with role `.windowExternalDisplayNonInteractive` (iPadOS 16+); detect screen recording or mirroring via `UITraitCollection.sceneCaptureState` (iPadOS 17+). Pen hover with `UIHoverGestureRecognizer` (Apple Pencil with hover). Clickers via `UIKeyCommand`.
- Android: external display with `android.app.Presentation` on a display from `DisplayManager.getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION)`, changes via `DisplayManager.DisplayListener`. Detect screen recording with `WindowManager.addScreenRecordingCallback` (Android 15+, permission `DETECT_SCREEN_RECORDING`). Pen hover via `MotionEvent.ACTION_HOVER_MOVE` (e.g. S Pen).
- HarmonyOS: displays via `display.getAllDisplays()` and `display.on('add')`; a window on the external display with `window.createWindow` and that display's `displayId`. Projection without a second display: manual toggle. Pen hover via `onHover` where the pen supports it.

**Done when:**
- After connecting an external display, the clean view is up within 1 second.
- The laser follows the pen with less than 20 ms added on top of normal ink latency.
- In live collaboration a second device sees the laser within 150 ms (same network) or 400 ms (through the sync server).
- Disconnecting the external display loses no ink or position (test).

---

### LRN-12 Presentations from markdown

> Merged with MD-20. MD-20 owns creating presentations; this feature covers presenting on the tablet. Speaker notes: Inkstead reads all three forms (`%% … %%`, a `note:` line and `<!-- … -->`) and writes `%% … %%` itself.

**Goal:** present a markdown note as slides without a separate presentation app (Niman: presentations from markdown; Obsidian Slides).
**Milestone:** M6

**Behavior**
1. In a markdown note the user picks "Present".
2. Slides are separated by a line containing only `---`, with a blank line before and after (as in Obsidian Slides). Frontmatter at the top is not a slide.
3. Speaker notes: everything after a `note:` line (Obsidian Advanced Slides syntax) or inside an HTML comment (`<!-- … -->`, Marp syntax) belongs to the notes, not the slide.
4. Anything the editor can render works on a slide: headings, lists, images, KaTeX, Mermaid, code blocks, callouts, columns and handwriting blocks.
5. On the tablet: presenter view with the current slide, the next slide, notes and a clock. On the external display: only the slide (see LRN-11).
6. Without an external display: the slide fills the screen; notes are a swipe up from the bottom.
7. Drawing on a slide with the pen is temporary by default (gone after the presentation). With "Keep annotations" it goes into a handwriting layer that belongs to the note.
8. Laser pointer, page turning and clickers as in LRN-11.
9. "Export as PDF" produces one 16:9 page per slide.

**Settings:** (per note in the frontmatter, or as an app default)
- Aspect ratio: **16:9**, 4:3, 16:10.
- Theme: **same as app** (light), dark, high contrast.
- Font size: **auto-fit**, fixed.
- Keep annotations: **off**.

**Edge cases:**
- Too much text on a slide: text shrinks down to a minimum of 18 pt (at 1080p); after that a scrollbar appears and the editor shows a warning.
- Note without `---`: one slide per level 1 or 2 heading (the app asks which).
- `---` inside a code block: not a separator.
- Marp-specific options (`marp: true`, `paginate`, `class`): `paginate` is supported, the rest is ignored without error.
- Right-to-left: an Arabic note gives right-to-left slides; "next" is a swipe to the right.

**Data:**
- Plain markdown:

```markdown
---
slides: { aspect: "16:9", theme: dark }
---
# Cell division

Chapter 3, biology

note: Start by asking who knows what mitosis is.

---

## Phases of mitosis

1. Prophase
2. Metaphase
3. Anaphase
4. Telophase
```

- Kept annotations in `<note>.slides.inkj` next to the note (one ink layer per slide), synced as CRDT.

**Platform notes**
- All three: slide splitting, scaling and PDF export in the core; rendering with the same markdown view as the editor.
- iPad: external display as in LRN-11; PDF export through the core or `UIGraphicsPDFRenderer`.
- Android: external display with `Presentation`; PDF export through the core or `android.graphics.pdf.PdfDocument`.
- HarmonyOS: external display as in LRN-11; PDF export through the core.

**Done when:**
- A 50-slide note starts presenting in under 1 second.
- The next slide appears within 100 ms of a swipe or click.
- A presentation made for Obsidian Slides gives the same slide split in Inkstead (test files in CI).
- The PDF export has exactly one page per slide.

---

### LRN-13 todo.txt with highlighting and its own screen

**Goal:** your task list in the simplest open format, one task per line in a text file. Works alongside every other todo.txt app (Niman; format by Gina Trapani).
**Milestone:** M6

**Behavior**
1. The sidebar has "todo.txt". The screen opens `todo.txt` in the library root (path configurable). If it does not exist, the app offers to create it.
2. List view (default): each task as a row with checkbox, priority, text, and projects, contexts and due date as labels.
3. Text view: the raw file with highlighting, for people who prefer typing.
4. An input bar at the top autocompletes `+project` and `@context` from what is already in the file. Type `(A)` for priority or `due:` for a date (with a date picker).
5. Group and sort by priority, project, context, due date or file order. Filters can be saved (as in Simpletask).
6. Completing a task prepends `x`, the completion date and the creation date per the spec: `x 2026-10-26 2026-10-25 Task +Project`. The priority moves to `pri:A` (as Simpletask does) so it is not lost.
7. "Archive" moves completed tasks to `done.txt` (configurable: manual, or automatically after 7 days).
8. Extensions (key:value, as the spec allows): `due:2026-10-30` (due date), `t:2026-10-28` (threshold, hide until), `rec:1w` or `rec:+1m` (recurrence, Simpletask syntax), `h:1` (hidden), and Inkstead's own `rem:2026-10-30T09:00` (reminder).
9. todo.txt tasks also appear on the Tasks screen (LRN-02) and get reminders when they have `rem:`, or on the due date at the default time (setting).

**Highlighting:**

| Part | Color |
|---|---|
| `(A)` | red |
| `(B)` | orange |
| `(C)` | yellow (dark enough for contrast) |
| `(D)` to `(Z)` | gray |
| `+project` | blue |
| `@context` | green |
| `key:value` | purple |
| `due:` today | bold; overdue: red and bold |
| completed line | gray, struck through |
| dates | muted |

All colors have at least 4.5:1 contrast in light and dark themes and can be customized.

**Settings:**
- todo.txt path: **`todo.txt`**; done.txt path: **`done.txt`**.
- Default view: **list**.
- Add creation date to new tasks: **on**.
- Archive: **manual**.
- Reminder on due date without `rem:`: **off**; on sends a notification at the LRN-02 default time.
- Hide future tasks (`t:`): **on**.

**Edge cases:**
- File with Windows line endings (CRLF) or a BOM: read and written back in the same style.
- Unknown `key:value` pairs: left untouched.
- Invalid line (e.g. `(a)` in lowercase): shown as plain text, no error.
- Very large file (100,000 lines): the list is virtualized; search and filtering run in the core.
- File also used by another todo.txt app through a cloud folder: the core sees changes through the file watcher and merges them line by line into the CRDT.
- Arabic tasks: each line gets its own direction; `+project` and `@context` still work as tokens, also with Arabic names (`+مشروع`).

**Data:**
- `todo.txt` and `done.txt` as plain UTF-8 text files:

```text
(A) 2026-10-25 Finish biology report +School @home due:2026-10-31 rem:2026-10-30T19:00
(B) Buy groceries @store
2026-10-20 Get the bike repaired +House t:2026-11-01
x 2026-10-24 2026-10-22 Call the dentist @phone pri:C
```

- Sync: as CRDT text (line-based), like markdown.
- Saved filters in app settings (synced).

**Platform notes**
- All three: parser, highlighting (as a list of typed spans), sorting, filtering and archiving in the core. The platform draws.
- iPad: list in SwiftUI; text view with `NSAttributedString` built from the spans.
- Android: Compose `LazyColumn`; text view with `AnnotatedString`.
- HarmonyOS: ArkUI `List`; text view with `Text` and `Span` children.

**Done when:**
- A 10,000-line `todo.txt` opens in under 300 ms and filters in under 50 ms.
- After editing in Inkstead the file is valid per the todo.txt spec (tested against the official examples) and reads correctly in another todo.txt app (e.g. Simpletask).
- Completing, recurring with `rec:` and archiving give the same output as Simpletask for 30 test cases.

---

### LRN-14 calendar.txt with highlighting and its own screen

**Goal:** a calendar in one text file, one line per day. Fast, searchable and readable forever (Niman; calendar.txt format by Tero Karvinen).
**Milestone:** M6

**Behavior**
1. The sidebar has "calendar.txt". The screen opens `calendar.txt` in the library root (path configurable).
2. Format: each line starts with the date, ISO week number and weekday, followed by free text. For example `2026-10-26 w44 Mon 09:00 Dentist @Downtown, 14:00-16:00 Seminar +Biology`.
3. On first use the app creates lines for every day of the current year. When a new year is opened, it asks whether to add that year's lines.
4. Views:
   - List (default): the file itself with highlighting; jumps to today on open.
   - Week: seven columns with each day's items, timed items sorted at the top.
   - Month: a grid with a dot on each day that has items; tap to see the day.
5. Tap a day to add something. The app appends the item after the date, separated by a comma if there is already something there.
6. The app recognizes times (`09:00`, `9:00`, `14:00-16:00`), places (`@Downtown`), projects (`+Biology`) and tags (`#exam`).
7. A timed item can optionally get a reminder (default 15 minutes before).
8. Today's and tomorrow's items also show on the Tasks screen (LRN-02) under "Calendar", and on planner pages (LRN-15).
9. "Go to today" and search across the whole calendar (in the core).

**Highlighting:**

| Part | Color |
|---|---|
| Today's line | accent background |
| Weekend | light background |
| Past | muted text |
| Date, week, day | fixed width, muted |
| Monday | thin rule above (new week) |
| Times | bold |
| `@place` | green |
| `+project` | blue |
| `#tag` | purple |

**Settings:**
- calendar.txt path: **`calendar.txt`**.
- Default view: **list**.
- Reminders for timed items: **off**; lead time **15 min**.
- Day names shown: **in the app language** (in the file they stay English abbreviations, as the format requires).
- First day of the week in week and month views: **per region**.
- Show Hijri date next to the regular date: **off** (on: Umm al-Qura via ICU).

**Edge cases:**
- Lines out of order or duplicate dates: the app shows a warning and offers "Sort and merge".
- Line without a valid leading date: plain text, not treated as a day.
- Day without week number or weekday (typed by hand): the app reads the date and fills in week and day the next time that line changes.
- Time zones: times are local; nothing is converted.
- File covering 50 years (about 18,000 lines): stays fast; only lines near the visible area are rendered.
- Arabic: the text after the weekday can be Arabic; the date part stays left to right (bidi isolation with U+2066 to U+2069 in the view, not in the file).

**Data:**
- `calendar.txt` as a plain UTF-8 text file:

```text
2026-10-25 w43 Sun
2026-10-26 w44 Mon 09:00 Dentist @Downtown, 14:00-16:00 Seminar +Biology
2026-10-27 w44 Tue
2026-10-28 w44 Wed #exam Biology Ch3
```

- Sync: as CRDT text (line-based).

**Platform notes**
- All three: parser, year line generation, highlighting and search in the core.
- iPad: list and grid in SwiftUI (`LazyVGrid` for the month).
- Android: Compose `LazyColumn` and `LazyVerticalGrid`.
- HarmonyOS: ArkUI `List` and `Grid`.
- Reminders through the table at the top of this file.

**Done when:**
- A calendar.txt with 10 years of lines opens on today in under 300 ms.
- Week and month views show the same items as the list (test with 200 items).
- A year file generated by Inkstead matches the output of the calendar.txt format's sample script line for line.

---

### LRN-15 Planners linked to the calendar

**Goal:** a digital planner to write in with the pen, with year, month, week and day pages that link to each other, and your real calendar on them (Goodnotes: real calendar in planners; Notability: 2026 planners and year overview; Noteshelf).
**Milestone:** M6

**Behavior**
1. In the library the user picks "New planner". A setup flow asks for:
   - year or period (e.g. 2027, or a school year from September to July);
   - which pages: year overview, months, weeks, days (each on or off);
   - week layout: horizontal, vertical, or with note space;
   - extra pages: habit tracker, goals, notes;
   - first day of the week, language, and whether to include Hijri dates.
2. The core creates a notebook (`.ink`) with every page as a vector template. Every day, week and month is a link: tap "14" on the month page and you land on January 14. Edge tabs jump to months.
3. Calendar link: the user picks one or more system calendars. Events appear on day and week pages in a separate layer (see layers in [01-pen-and-ink.md](01-pen-and-ink.md)) that is left out of printing unless wanted.
4. calendar.txt items (LRN-14) and tasks with a due date (LRN-02, LRN-13) also appear in that layer.
5. Tapping an event shows its details. "Open in calendar" opens the system app.
6. "New event" (long press on a time slot): the user chooses whether it goes to the system calendar (needs write access) or to calendar.txt.
7. The calendar layer refreshes when a page opens and every 15 minutes while the planner is open.
8. An imported PDF planner with links (see [04-pdf-and-epub.md](04-pdf-and-epub.md)) works too; only the calendar layer then needs pages mapped to dates (the app detects this where the PDF has dates in its text).
9. "Today" in the toolbar jumps to today's page.

**Settings:**
- Calendars shown: **none** (the user picks).
- Print and export the calendar layer: **off**.
- Show tasks and calendar.txt in the planner: **on**.
- First day of the week: **per region** (e.g. Monday in the Netherlands, Sunday in the US, Saturday in many Arab countries).
- Hijri dates: **off**.
- Paper size: **match the device screen**, A4, A5, Letter.

**Edge cases:**
- No calendar permission: the planner works without events; a banner explains how to enable it.
- Multi-day event: shown as a bar across those days on the week page.
- All-day event: at the top of the day.
- Event changed in the system calendar: correct after the next refresh; the old rendering disappears.
- Planner opened on another device: pages and ink are the same; the calendar layer shows that device's calendars (calendars themselves do not sync through Inkstead).
- Leap years and weeks spanning the year boundary (week 53, or week 1 in December): computed with ISO weeks in the core.
- Right-to-left: in Arabic the whole planner is mirrored (tabs on the left, weeks right to left); dates stay correct.

**Data:**
- A planner is a regular notebook, for example `Planners/2027.ink/`. In `book.json`:

```json
"planner": {
  "from": "2027-01-01", "to": "2027-12-31",
  "pages": ["year", "month", "week", "day", "habits"],
  "weekStart": "mon", "locale": "nl-NL", "hijri": false,
  "calendars": [ { "platform": "ios", "id": "…" } ],
  "showTasks": true
}
```

- Each page has `"date": "2027-01-14"` or `"week": "2027-W02"` in its page data, plus link objects to other pages.
- The calendar layer is not stored; it is drawn from the sources each time. What is stored: which calendars were picked per device (in `calendars`, by platform ID).
- Sync: like any notebook (CRDT per page).

**Platform notes**
- iPad: EventKit, `EKEventStore.requestFullAccessToEvents` (iPadOS 17+) for reading, `requestWriteOnlyAccessToEvents` when the user only wants to add events; fetch with `predicateForEvents(withStart:end:calendars:)`; refresh on `EKEventStoreChanged`.
- Android: `CalendarContract.Instances` through `ContentResolver` with `READ_CALENDAR` (and `WRITE_CALENDAR` for new events); refresh with a `ContentObserver`.
- HarmonyOS: Calendar Kit, `calendarManager.getCalendarManager(context)`, `getAllCalendars()` and `calendar.getEvents(filter)`; permissions `ohos.permission.READ_CALENDAR` and `ohos.permission.WRITE_CALENDAR`.

**Done when:**
- A one-year planner with day pages (about 440 pages) is generated within 5 seconds on the typical reference tablets.
- Every link in the planner goes to the right page (automated test over all links).
- An event added in the system calendar shows on the open day page within 15 seconds.
- An Arabic planner with Hijri dates shows the same Hijri dates as ICU (Umm al-Qura) for every day of 2027.

---

### LRN-16 Cards from a whole note

**Goal:** turn a chapter of notes into a deck in one go, then keep only the good cards.
**Milestone:** M12

**Behavior**
1. A note's More menu, the Study tab and a note view (AUD-23) offer "Make cards from this note".
2. The model writes question-and-answer and cloze cards from all of the note's sources, each with a link back to where it came from.
3. The cards open as a draft list: keep, edit or drop each one, or "Keep all". Nothing joins a deck before that.
4. Kept cards are normal Markdown cards (LRN-03) in a deck of the person's choice and are scheduled with FSRS (LRN-04).

**Settings:** cards per 1,000 words: **about 8**; card types: **both**. Synced.

**Edge cases:**
- Cards that already exist in the deck (same question): marked "Already in deck" and unticked.
- Handwriting that isn't recognized yet: recognized first, with progress.

**Data:** kept cards are written into the deck file like hand-made cards, with `source:` links. Drafts aren't stored.

**Platform notes**
- All three: the core writes the prompt, checks the cards against the note (each answer must be found in a source) and writes the deck; the draft list is native.

**Done when:**
- On the 30-note test set, at least 8 of 10 kept-by-default cards are judged correct and useful by hand.

---

## Decisions

**Q-LRN-1 FSRS or SM-2 for flashcard scheduling?**
Decision: FSRS-6 via the crate `fsrs`. It is more accurate, adapts to the user, lets the user pick retention, and is Anki's default. SM-2 only for compatibility with the `<!--SR:…-->` comment.

**Q-LRN-2 Where does the review history live?**
The markdown file has no room for it without clutter, and `.inkstead/` is otherwise mostly a rebuildable index.
Decision: in `.inkstead/study/reviews-<year>.jsonl`, synced through the CRDT and explicitly included in backups and the .zip export. Document it as "not rebuildable" in the library spec.

**Q-LRN-3 Do we write `<!--SR:…-->` comments into markdown by default?**
Upside: Obsidian can keep reviewing. Downside: comments in your text.
Decision: only in vaults where the Obsidian Spaced Repetition plugin is present (LRN-03). There the comments let the user keep reviewing in Obsidian. Elsewhere nobody reads them, so the schedule lives in the review history and notes stay clean.

**Q-LRN-4 Do reminders fire on all devices or just one?**
Decision: all devices by default, dismissed on the others as soon as one handles it (through sync). Can be turned off per device.

**Q-LRN-5 Do we ask for exact alarms on Android?**
Without this permission reminders can be up to 10 minutes late. Google Play only allows `USE_EXACT_ALARM` for alarm clock and calendar apps.
Decision: use `SCHEDULE_EXACT_ALARM` and ask at the first reminder with a short explanation. Without it, fall back to a 10-minute window and say so.

**Q-LRN-6 Which task syntax do we write: Tasks emoji or Dataview fields?**
Decision: read both, write Tasks emoji by default (the most common in Obsidian), with `(@date time)` for reminders. Dataview fields as a setting.

**Q-LRN-7 Do we pre-generate a full year of lines in calendar.txt?**
That is how the format is meant to work, but it adds 365 lines at once.
Decision: yes, per the format, one year at a time on request. As a setting, the app can also work without pre-generated lines (adding only days that have items).

**Q-LRN-8 Do we offer Hijri dates in planners and calendar.txt?**
Decision: yes, as an option, off by default. It is cheap (ICU4X handles it) and valuable for Arabic users. Display only; dates in files stay Gregorian.

**Q-LRN-9 Are handwriting cards a snapshot or a live link?**
A live link changes the card whenever you edit the page, even when you did not mean to.
Decision: snapshot (SVG or PNG) with an "Update from source" button and a card icon on the source page.

**Q-LRN-10 Are annotations made while presenting kept?**
Decision: temporary by default; with "Keep annotations" they go into their own layer (`.slides.inkj`). Regular ink in a notebook is always saved.

**Q-LRN-11 Do we turn on Do Not Disturb in focus mode on Android?**
It needs a sensitive permission (notification policy access).
Decision: as an option, off by default, with a clear explanation. On iPad, work through the Focus filter. On HarmonyOS, in-app focus mode only.

**Q-LRN-12 Do we generate quiz questions with a language model in 1.0?**
Decision: yes, opt-in through the AI engine (AUD-15), always as a draft the user reviews first. Local model by default; an external engine only with AUD-20 consent.

**Q-LRN-13 Do generated cards go straight into a deck?**
Decision: no. They are always a draft the person goes through (LRN-16), like generated quiz questions (Q-LRN-12).
