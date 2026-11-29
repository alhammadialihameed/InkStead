// SPDX-License-Identifier: GPL-3.0-or-later

// Settings › Markdown › Write dates as: Plain date (flow 8, `8:pick-dates`): a date typed in words on a task line
// becomes the date as plain text (2026-11-30, with its time when one was said) instead of a Tasks plugin 📅 or a
// Dataview [due:: …] field. Pure, for the tests.

/** The library setting's value for plain dates, next to 'tasks' and 'dataview' (KnowledgeKeys.TASKS_SYNTAX). */
export const PLAIN_DATES: string = 'plain';

/** The text that takes the typed words' place: the date, and its time when there is one. */
export function plainDateText(date: string, time: string | null | undefined): string {
  return time !== undefined && time !== null && time.length > 0 ? `${date} ${time}` : date;
}
