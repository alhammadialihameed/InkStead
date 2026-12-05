# Tasks, todo.txt and calendar.txt

Inkstead keeps tasks in plain text that other apps can read and write: Markdown tasks in notes (compatible with the Obsidian Tasks and Dataview plugins), `todo.txt` files (compatible with Simpletask and other todo.txt apps) and `calendar.txt` files. There is no hidden task database; the Tasks screen, the agenda and reminders are read from these files every time, with a cache that is keyed by each file's size and modification time (`core/crates/inkstead-core/src/tasks/`). Notebook checkboxes are shown too, read only.

Dates are `YYYY-MM-DD`. Times are `HH:MM`, 24 hours.

## Markdown tasks

A task is a list item with a checkbox: `- [ ] text`, `* [ ]`, `+ [ ]` or `1. [ ]`, at any depth. `[x]` and `[X]` are done; any other character in the box (`[-]`, `[/]`) counts as open but is kept as written. Tasks inside code blocks and front matter are ignored.

Fields can be written in either of two formats on the same line. When Inkstead adds or changes a field it uses the format set in `tasks.format` (`emoji`, the default, or `dataview`), and it edits only the field it changes, so the rest of the line stays as written.

| Field | Emoji format | Dataview format |
|---|---|---|
| Due | `📅 2026-10-25` (also `🗓`) | `[due:: 2026-10-25]` |
| Scheduled | `⏳ 2026-10-25` (also `⌛`) | `[scheduled:: 2026-10-25]` |
| Start | `🛫 2026-10-25` | `[start:: 2026-10-25]` |
| Done | `✅ 2026-10-25` | `[completion:: 2026-10-25]` |
| Created | `➕ 2026-10-25` | `[created:: 2026-10-25]` |
| Cancelled | `❌ 2026-10-25` | `[cancelled:: 2026-10-25]` |
| Recurrence | `🔁 every week` | `[repeat:: every week]` |
| Priority | `🔺` highest, `⏫` high, `🔼` medium, `🔽` low, `⏬` lowest | `[priority:: high]` |
| Reminder | `(@2026-10-25 09:00)` | the same |

Dataview fields may also use round brackets: `(due:: 2026-10-25)`. Tags (`#errand`) on the line are the task's tags.

The reminder field is Inkstead's own. Its value is `YYYY-MM-DD`, `YYYY-MM-DD HH:MM`, or either followed by a time zone: an IANA name (`Europe/Amsterdam`), `UTC` or an offset (`+03:00`). Without a zone the device's zone counts; without a time, 09:00. With `tasks.dueReminder` set to a time (`08:30`), open tasks with a due date and no reminder also remind on their due date at that time.

Completing a task sets the box to `x` and adds the done date. Uncompleting removes it.

### Recurrence

Rules use the Tasks plugin's words: `every day`, `every 3 days`, `every week`, `every 2 weeks`, `every Monday`, `every Monday, Thursday`, `every weekday`, `every month`, `every month on the 15th`, `every month on the last`, `every year`, and so on. A rule ending in `when done` counts from the completion date; otherwise from the task's own dates. Completing a recurring task inserts the next one on the line above it, with every date moved by the same step, as the Tasks plugin does.

### Natural dates

While typing, the apps can offer to turn phrases into fields: "tomorrow at 5pm", "next Tuesday", "in 3 days", "every Monday" (English), "morgen om 9 uur", "volgende week", "elke week" (Dutch), "غداً الساعة 5", "بعد 3 أيام", "كل يوم" (Arabic). The phrase is replaced only when the user accepts. A time can be `17:00`, `5pm`, `9.30`, `9 uur`, `9u` or `9u30`. A bare hour from 1 to 6 without minutes, am/pm or a part of the day ("'s ochtends", "صباحاً") means the afternoon: "om 5 uur" and "الساعة 5" are 17:00.

## todo.txt

Files named `todo.txt` or `*.todo.txt` follow the [todo.txt format](https://github.com/todotxt/todo.txt):

```
(A) 2026-10-20 Call Mom +Family @phone due:2026-10-25
x 2026-10-24 2026-10-20 Water plants @home rec:+1w
```

- A done task starts with `x ` and its completion date; its priority moves to `pri:A` (Simpletask's convention), and comes back when it is reopened.
- New tasks get today's creation date unless `todo.creationDate` is `false`.
- `due:`, `t:` (threshold, shown as start) and `rec:` are read. `rec:` follows Simpletask: `rec:1w` counts from the completion date, `rec:+1w` from the due or threshold date; the units are `d`, `w`, `m`, `y` and `b` (business days). Completing a recurring task appends the next one.
- Archiving moves done tasks to `done.txt` in the same folder (or the file the user picks).
- A byte order mark and CRLF line breaks are kept as found.

## calendar.txt

Files named `calendar.txt` or `*.calendar.txt` hold one line per day, as written by `date "+%F w%V %a"`:

```
2026-10-25 w43 Sun 10:00 Dentist @Centre, 14-16 Study +thesis #exam
2026-10-26 w44 Mon
```

Items on a day are separated by commas. An item may hold a time (`10:00`, `10-12`, `9:30-11`), a place (`@Centre`), projects (`+thesis`) and tags (`#exam`). Lines that are not days are kept. "Generate year" adds a line for every day of a year that is missing; "Sort and merge" sorts the days, joins two lines for the same day and puts the other lines first. With `calendar.hijri` on, the app shows the Umm al-Qura date next to each day; it is not written into the file.

## Checklists

A checklist is a note with `checklist: true` in its front matter and a task list. Ticking an item moves it below the open items of its list; unticking moves it back up. With `tasks.doneDate` on, a ticked item gets the done date.

## Notebook checkboxes

Checkboxes drawn in a notebook page are read from the page file (`.inkj`, see [ink-format.md](ink-format.md)) with their checked state and due date. They show on the Tasks screen and in the agenda but are changed only in the notebook.

## Task ids

A task id is `t-` and 24 hex digits of a BLAKE3 hash. For Markdown and todo.txt, it hashes the file path, the source, the task's text and how many tasks with the same text come before it in the file. For a notebook checkbox, it hashes the notebook path, the source (`notebook`), the page and object ids, and a fixed occurrence of zero.

A reminder id is `r2-` and hashes the library id, the task id and the fire time. Editing a notebook checkbox's label with the same fire time keeps that id. Update the scheduled request's content under the same id. Before R-15 the id hashed the path, the task's text and the fire time. The core returns that older `r-` id as `legacy_id` for migration. The native bindings expose the R-15 id separately as `scopedId` while current clients continue to schedule with the older `id`.

## Settings

All in the synced settings document:

| Key | Meaning |
|---|---|
| `tasks.format` | `emoji` (default) or `dataview`, for fields Inkstead writes |
| `tasks.dueReminder` | a time (`09:00`) to remind on due dates; empty for none |
| `tasks.doneDate` | `true` to stamp ticked checklist items |
| `todo.creationDate` | `false` to add todo.txt tasks without a creation date |
| `calendar.hijri` | `true` to show Hijri dates in calendar.txt views |
