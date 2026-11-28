// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, PendingWebPage, WebNote, WebRefresh } from 'libinkstead_ohos.so';
import { errorText } from '../core/CoreBridge';
import { DeviceSettings } from '../common/DeviceSettings';
import {
  doneStillPending,
  parseDone,
  pendingKey,
  pendingToSave,
  WEB_FOLDER,
  webNoteFailureOf
} from './WebNoteModel';

/**
 * DOC-16: saving and refreshing web notes through the core, which fetches on a worker thread. The page is fetched only
 * on the person's own Save or Refresh, or, for a link kept while offline, once the library shows again; never on the
 * app's own initiative otherwise.
 */
export class WebNoteSaver {
  /** One run of the kept links at a time (the library can show in two frames). */
  private static savingPending: boolean = false;

  /** The Web folder at the library's root, made the first time. */
  static webFolder(lib: InkLibrary): string {
    try {
      const item = lib.item(WEB_FOLDER);
      if (item.kind === 'folder') {
        return item.path;
      }
    } catch (e) {
      // Not there yet.
    }
    return lib.createFolder('', WEB_FOLDER).path;
  }

  /** "Save as note": the readable part as a Markdown note in the Web folder. */
  static save(lib: InkLibrary, url: string): Promise<WebNote> {
    let folder = '';
    try {
      folder = WebNoteSaver.webFolder(lib);
    } catch (e) {
      return Promise.reject(e);
    }
    return lib.saveWebNote(url, folder);
  }

  /** No connection: keeps the link, saved as a note once the library shows again. */
  static keepForLater(lib: InkLibrary, url: string): boolean {
    try {
      const folder = WebNoteSaver.webFolder(lib);
      lib.queueWebPage(url, folder);
      // Kept again after an earlier save of the same link: it is saved again.
      const key = pendingKey(url, folder);
      const done = parseDone(DeviceSettings.webPendingDone());
      if (done.indexOf(key) >= 0) {
        DeviceSettings.setWebPendingDone(JSON.stringify(done.filter((k: string) => k !== key)));
      }
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'queueWebPage failed: %{public}s', errorText(e));
      return false;
    }
  }

  /** Whether links wait for the network. */
  static hasPending(lib: InkLibrary): boolean {
    try {
      return pendingToSave(lib.pendingWebPages(), parseDone(DeviceSettings.webPendingDone())).length > 0;
    } catch (e) {
      return false;
    }
  }

  /** Back online: saves the kept links (each was the person's own Save). Resolves to how many were saved. */
  static async savePending(lib: InkLibrary): Promise<number> {
    if (WebNoteSaver.savingPending || !WebNoteSaver.hasPending(lib)) {
      return 0;
    }
    WebNoteSaver.savingPending = true;
    try {
      if (lib.savePendingWebPages !== undefined) {
        const notes = await lib.savePendingWebPages();
        return notes.length;
      }
      return await WebNoteSaver.saveOneByOne(lib);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'saving kept web pages failed: %{public}s', errorText(e));
      return 0;
    } finally {
      WebNoteSaver.savingPending = false;
    }
  }

  /** A core without savePendingWebPages keeps every link: the ones saved here are remembered and passed over. */
  private static async saveOneByOne(lib: InkLibrary): Promise<number> {
    const pending: PendingWebPage[] = lib.pendingWebPages();
    const done = doneStillPending(pending, parseDone(DeviceSettings.webPendingDone()));
    let saved = 0;
    for (const p of pendingToSave(pending, done)) {
      try {
        await lib.saveWebNote(p.url, p.parent);
        saved++;
        done.push(pendingKey(p.url, p.parent));
      } catch (e) {
        if (webNoteFailureOf(errorText(e)) === 'offline') {
          // Still no connection: the rest waits too.
          break;
        }
        // No readable part, or gone for good: dropped, as the core does.
        done.push(pendingKey(p.url, p.parent));
      }
    }
    DeviceSettings.setWebPendingDone(JSON.stringify(done));
    return saved;
  }

  /**
   * "Refresh from the web": the core fetches the page again and merges it into the note's text, only the paragraphs
   * the page changed, keeping the person's marks. The note is not changed here: "Update the note" sets `text`.
   */
  static merged(lib: InkLibrary, path: string): Promise<WebRefresh> {
    if (typeof lib.mergeWebNote !== 'function') {
      return Promise.reject(new Error('This build of the core cannot update a web note.'));
    }
    return lib.mergeWebNote(path);
  }
}
