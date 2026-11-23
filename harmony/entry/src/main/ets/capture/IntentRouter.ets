// SPDX-License-Identifier: GPL-3.0-or-later

import { common, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { errorText } from '../core/CoreBridge';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { laterTimes } from '../tasks/TaskLine';
import { ReminderScheduler } from '../tasks/ReminderScheduler';
import { ARRIVED_KEY, arrive, completeTask } from '../tasks/ArrivedTask';
import { LibraryApi } from '../core/LibraryApi';
import { KnowledgeDefaults, KnowledgeKeys, settingString } from '../knowledge/KnowledgeSettings';
import { captureFromParams, CaptureRequest } from './CaptureLogic';
import { looksLikeInvite } from '../collab/CollabModel';

/** AppStorage key Index watches: "kind|value|via|time". */
export const INTENT_KEY = 'inkstead.intent';

function text(params: Record<string, Object> | undefined, key: string): string {
  if (params === undefined || params === null) {
    return '';
  }
  const v = params[key];
  return v === undefined || v === null ? '' : `${v}`;
}

/** What the launch asked for, after EntryAbility read it. */
export class AppIntent {
  /**
   * 'note', 'notebook', 'daily', 'tasks', 'reminder', 'join' (M8, value is the link), 'open'
   * (ORG-20, value is the note's path), 'record' (ORG-20) or ''.
   */
  kind: string = '';
  /** Reminder: the action ('done', 'open'); otherwise ''. */
  action: string = '';
  /** Reminder: the task id; capture: the via. */
  value: string = '';
  reminderId: string = '';
}

export function encodeIntent(i: AppIntent): string {
  return [i.kind, i.action, i.value, i.reminderId, `${Date.now()}`].map((p: string) => encodeURIComponent(p)).join('|');
}

export function decodeIntent(s: string): AppIntent {
  const parts = s.split('|').map((p: string) => decodeURIComponent(p));
  const i = new AppIntent();
  i.kind = parts.length > 0 ? parts[0] : '';
  i.action = parts.length > 1 ? parts[1] : '';
  i.value = parts.length > 2 ? parts[2] : '';
  i.reminderId = parts.length > 3 ? parts[3] : '';
  return i;
}

/**
 * Reads quick capture (service card, shortcuts, inkstead:// links, ORG-14), reminder actions
 * (LRN-02) and invite links (M8) from a launch and hands them to the UI through AppStorage.
 */
export class IntentRouter {
  static handle(want: Want): void {
    const params = want.parameters;
    const intent = new AppIntent();
    const action = text(params, 'inksteadReminderAction');
    const uri = want.uri ?? '';
    if (looksLikeInvite(uri)) {
      // M8: an invite to someone else's library, inkstead://join?v=1&s=…&k=…&n=…
      intent.kind = 'join';
      intent.value = uri.trim();
    } else if (action.length > 0) {
      intent.kind = 'reminder';
      intent.action = action;
      intent.value = text(params, 'inksteadReminderTask');
      intent.reminderId = text(params, 'inksteadReminderId');
    } else {
      let capture = text(params, 'capture');
      let via = text(params, 'via');
      // A service card's router action puts its own params in as one JSON string.
      const fromCard = text(params, 'params');
      if (capture.length === 0 && fromCard.length > 0) {
        try {
          const p = JSON.parse(fromCard) as Record<string, string>;
          capture = p['capture'] ?? '';
          via = p['via'] ?? 'widget';
        } catch (e) {
          capture = '';
        }
      }
      const req: CaptureRequest = captureFromParams(capture, via, want.uri ?? '');
      if (req.kind.length === 0) {
        return;
      }
      intent.kind = req.kind;
      intent.value = req.via;
    }
    AppStorage.setOrCreate<string>(INTENT_KEY, encodeIntent(intent));
  }
}

/** The same intent as a typed note: while locked a capture is always a blank Markdown note (UI-26). */
export function asTypedCapture(raw: string): string {
  const i = decodeIntent(raw);
  i.kind = 'note';
  return encodeIntent(i);
}

/** Where the UI goes for an intent: an item to open, or a place. */
export class IntentOutcome {
  item: LibraryItem | undefined = undefined;
  place: string = '';
  /** M8: an invite link to open in "Join with a link". */
  joinLink: string = '';
  /** Flow 9: the line of the task a reminder opened, in [item]. */
  line: number = -1;
  /** Flow 9: the page of the handwritten task a reminder opened, in the notebook [item]. */
  pageId: string = '';
}

/** Carries out an intent (creates the capture, marks a task done) and says what to show. */
export function runIntent(context: common.UIAbilityContext, raw: string): IntentOutcome {
  const out = new IntentOutcome();
  if (raw.length === 0) {
    return out;
  }
  const intent = decodeIntent(raw);
  const k = Knowledge.of(context);
  try {
    switch (intent.kind) {
      case 'note':
      case 'notebook':
        out.item = k.quickCapture(intent.kind, intent.value.length > 0 ? intent.value : 'shortcut');
        bumpLibrary();
        break;
      case 'daily':
        out.item = k.dailyNote('');
        bumpLibrary();
        break;
      case 'tasks':
        out.place = 'tasks';
        break;
      // ORG-20: "Open a note" and "Start a recording" from Celia.
      case 'open': {
        const item = LibraryApi.of(context).find(intent.value);
        if (item !== undefined) {
          out.item = item;
        }
        break;
      }
      case 'record':
        // As the library's Record (flow 1): a recording in a new voice note.
        AppStorage.setOrCreate<boolean>('inkstead.voiceRecordOnOpen', true);
        out.place = 'voiceNotes';
        break;
      case 'join':
        out.joinLink = intent.value;
        break;
      case 'reminder': {
        if (intent.reminderId.length > 0) {
          ReminderScheduler.handled(context, intent.reminderId);
        }
        if (intent.action === 'done') {
          // A handwritten task's box is ticked on its page.
          completeTask(context, intent.value);
          bumpLibrary();
        } else if (intent.action === 'later') {
          const morning = settingString(k.library(), KnowledgeKeys.TASKS_REMINDER_TIME, KnowledgeDefaults.REMINDER_TIME);
          k.snoozeTask(intent.value, laterTimes(Date.now(), morning)[0]);
          bumpLibrary();
        } else {
          // Tapping the notification opens the task's note at its line, with the bar over it
          // (flow 9, Notify A4); a task that can't be opened there opens the Tasks screen.
          const arrival = arrive(context, intent.value);
          const item = arrival === undefined ? undefined : LibraryApi.of(context).find(arrival.path);
          if (arrival !== undefined && item !== undefined) {
            out.item = item;
            out.line = arrival.line;
            out.pageId = arrival.pageId;
          } else {
            AppStorage.setOrCreate<string>(ARRIVED_KEY, '');
            out.place = 'tasks';
          }
        }
        ReminderScheduler.sync(context);
        break;
      }
      default:
        break;
    }
  } catch (e) {
    hilog.error(0x0000, 'Inkstead', 'intent failed: %{public}s', errorText(e));
  }
  return out;
}
