// SPDX-License-Identifier: GPL-3.0-or-later

import { batteryInfo, power, thermal } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, InkNotebook, InkPage, LibraryItem, SortOrder } from 'libinkstead_ohos.so';
import { AppKeys } from '../common/Breakpoints';
import { LiveRecordings } from '../common/LiveRecordings';
import { isNativeLibrary, libraryRootPath } from '../core/CoreBridge';
import { canRecognize } from '../scan/ScanOcr';
import { readNotebookPicture } from '../scan/PictureReader';
import { HandwritingEdits, QueueEditor } from '../common/HandwritingEdits';
import { readPageForSearch } from '../editor/PageRecognizer';
import {
  QueueConditions,
  QueueNotebook,
  QueuePause,
  queueClosed,
  queueConditions,
  queueNotebook,
  queueNotebooks,
  queueOrder,
  queuePages,
  queuePause,
  queueRequeue,
  queueRest,
  queueWaiting,
  TOUCH_PAUSE_MS,
  WRITING_PAUSE_MS
} from './HandwritingQueueRules';
import { notebookToRead, PagePicture, PicturesToRead } from './NotebookPictures';

/** Pages read since launch; search runs again when it changes, so its count goes down. */
export const QUEUE_FINISHED_KEY = 'inkstead.handwritingFinished';
/** Why the queue waits ('' when it does not); search mentions it beside its count of waiting pages. */
export const QUEUE_PAUSE_KEY = 'inkstead.handwritingPause';
/** Locked or encrypted notebooks it leaves alone, for search's note. */
export const QUEUE_CLOSED_KEY = 'inkstead.handwritingClosed';
/**
 * Pages with a picture whose text was not read yet (NotebookPictures), as of the last look at the
 * library, less those read since. The core counts only handwriting; search adds these.
 */
export const QUEUE_PICTURE_PAGES_KEY = 'inkstead.picturePagesWaiting';

const TAG = 'HandwritingQueue';
const START_DELAY_MS = 2000;
const SCAN_INTERVAL_MS = 20000;
const IDLE_CHECK_MS = 10000;
const LASTING_PAUSE_POLL_MS = 3000;
/** Each page is followed by a short rest, so the drawing and the kit never hog the UI thread. */

const SORT: SortOrder = { field: 'name', ascending: true, foldersFirst: true };

/**
 * The library-wide queue that reads handwriting for search (flow 5, AUD-12): it walks the
 * library's notebooks, the open ones first and then the most recently edited, and has the core
 * recognize each page whose text is missing or out of date (HandwritingQueueRules). Search then
 * finds handwriting in notebooks that were never opened, and its "N pages are still being
 * recognized" note counts down as pages finish.
 *
 * One page at a time. The core draws the page and stores the words on the UI thread (its objects
 * cannot go to a worker); Core Vision Kit reads the picture on its own threads; a short rest
 * follows each page. It waits while the app is in the background, while the person writes or
 * records, in power saving mode and while the tablet is hot. An edited page sends its notebook
 * back to the front once writing stops. Locked and encrypted notebooks are left alone.
 *
 * It also reads the printed text of pictures on notebook pages that have none yet (pages scanned
 * with Recognize text off or before it read them, pictures that came through sync), in the same
 * order and with the same pauses, where the device has Core Vision Kit's text recognition.
 */
export class HandwritingQueue {
  private static instance: HandwritingQueue | undefined = undefined;

  static shared(): HandwritingQueue {
    if (HandwritingQueue.instance === undefined) {
      HandwritingQueue.instance = new HandwritingQueue();
    }
    return HandwritingQueue.instance;
  }

  private lib: InkLibrary | undefined = undefined;
  /** Bumped on every start and stop; a loop of an older run ends. */
  private run: number = 0;
  private running: boolean = false;
  private queue: QueueNotebook[] = [];
  private known: Map<string, QueueNotebook> = new Map();
  private closedPaths: string[] = [];
  private open: string[] = [];
  private edits: Map<string, number> = new Map();
  private failed: Set<string> = new Set();
  private lastEditMs: number = -1;
  /** Pages waiting at the last scan, less those read since: a big backlog on battery waits. */
  private backlog: number = 0;
  private needsScan: boolean = true;
  private lastScanMs: number = -1;
  private libraryVersion: number = -1;
  private inBackground: boolean = false;
  private wakeUp: (() => void) | undefined = undefined;
  private pause: QueuePause = '';
  /** Per notebook path: its pictures still to read, as of the last look. */
  private pictures: Map<string, PicturesToRead> = new Map();

  /** Starts reading `lib` once the library is shown and indexed; the same library again does nothing. */
  start(lib: InkLibrary): void {
    if (!isNativeLibrary()) {
      return;
    }
    if (this.lib === lib && this.running) {
      return;
    }
    this.stop();
    this.lib = lib;
    this.running = true;
    HandwritingEdits.onEdit = (notebookId: string) => this.edited(notebookId);
    this.needsScan = true;
    this.lastScanMs = -1;
    this.run++;
    const run = this.run;
    setTimeout(() => {
      this.loop(run, lib).catch((e: Error) => hilog.warn(0x0000, TAG, 'stopped: %{public}s', e.message));
    }, START_DELAY_MS);
  }

  stop(): void {
    this.run++;
    this.running = false;
    this.lib = undefined;
    this.queue = [];
    this.failed.clear();
    this.pictures.clear();
    this.setPicturePages(0);
    this.showPause('');
    this.wake();
  }

  /** A picture was read outside the queue (right after a scan was saved): search runs again. */
  pictureRead(): void {
    this.setPicturePages(Math.max(0, (AppStorage.get<number>(QUEUE_PICTURE_PAGES_KEY) ?? 0) - 1));
    this.finished();
  }

  private setPicturePages(n: number): void {
    if ((AppStorage.get<number>(QUEUE_PICTURE_PAGES_KEY) ?? -1) !== n) {
      AppStorage.setOrCreate<number>(QUEUE_PICTURE_PAGES_KEY, n);
    }
  }

  private picturesWaiting(): number {
    let n = 0;
    this.pictures.forEach((t: PicturesToRead) => {
      n += t.pages();
    });
    return n;
  }

  /** The app went to the background or came back; nothing runs in the background. */
  setBackground(background: boolean): void {
    this.inBackground = background;
    if (!background) {
      this.needsScan = true;
    }
    this.wake();
  }

  /** The notebooks open in tabs, front tab first. */
  setOpen(paths: string[]): void {
    if (paths.join('\n') === this.open.join('\n')) {
      return;
    }
    this.open = paths;
    this.queue = queueOrder(this.queue, this.open);
  }

  /** A page of `notebookId` was edited: wait until writing stops, then read it again, first. */
  edited(notebookId: string): void {
    this.lastEditMs = Date.now();
    this.edits.set(notebookId, (this.edits.get(notebookId) ?? 0) + 1);
    const prefix = `${notebookId}/`;
    this.failed.forEach((k: string) => {
      if (k.startsWith(prefix)) {
        this.failed.delete(k);
      }
    });
    const book = this.known.get(notebookId);
    if (this.lib === undefined || book === undefined || this.closedPaths.indexOf(book.path) >= 0) {
      if (book === undefined) {
        this.needsScan = true;
      }
      return;
    }
    this.queue = queueRequeue(queueNotebook(book.path, notebookId, Date.now(), false), this.queue);
    this.wake();
  }

  /** A page was read some other way (Recognize this page): search takes it in now. */
  pageRead(notebookId: string): void {
    const book = this.known.get(notebookId);
    if (this.lib !== undefined && book !== undefined) {
      this.lib.refreshSearchSources(book.path);
      this.finished();
    }
  }

  /** On the charger, or full on it; unknown counts as charging. */
  private static charging(): boolean {
    try {
      const s = batteryInfo.chargingStatus;
      return s === batteryInfo.BatteryChargeState.ENABLE || s === batteryInfo.BatteryChargeState.FULL;
    } catch (e) {
      return true;
    }
  }

  private conditions(): QueueConditions {
    const c = queueConditions();
    c.inBackground = this.inBackground;
    c.recording = LiveRecordings.any();
    c.lastEditMs = this.lastEditMs;
    c.lastTouchMs = HandwritingEdits.lastTouchMs;
    c.charging = HandwritingQueue.charging();
    c.backlog = this.backlog;
    try {
      const mode = power.getPowerMode();
      c.powerSave = mode === power.DevicePowerMode.MODE_POWER_SAVE || mode === power.DevicePowerMode.MODE_EXTREME_POWER_SAVE;
    } catch (e) {
      c.powerSave = false;
    }
    try {
      c.thermalLevel = thermal.getLevel();
    } catch (e) {
      c.thermalLevel = 0;
    }
    c.nowMs = Date.now();
    return c;
  }

  /** Search shows it only beside a count of waiting pages, so it is set even before the first scan. */
  private showPause(reason: QueuePause): void {
    if (reason !== this.pause) {
      this.pause = reason;
      AppStorage.setOrCreate<string>(QUEUE_PAUSE_KEY, reason);
    }
  }

  private finished(): void {
    AppStorage.setOrCreate<number>(QUEUE_FINISHED_KEY, (AppStorage.get<number>(QUEUE_FINISHED_KEY) ?? 0) + 1);
  }

  private wake(): void {
    const w = this.wakeUp;
    this.wakeUp = undefined;
    if (w !== undefined) {
      w();
    }
  }

  /** Waits `ms`, or less when something wakes the queue: true when woken. */
  private wait(ms: number): Promise<boolean> {
    return new Promise<boolean>((resolve: (woken: boolean) => void) => {
      const timer = setTimeout(() => {
        this.wakeUp = undefined;
        resolve(false);
      }, ms);
      this.wakeUp = () => {
        clearTimeout(timer);
        resolve(true);
      };
    });
  }

  private alive(run: number, lib: InkLibrary): boolean {
    return this.run === run && this.lib === lib;
  }

  // The loop

  private async loop(run: number, lib: InkLibrary): Promise<void> {
    while (this.alive(run, lib)) {
      const version = AppStorage.get<number>(AppKeys.LIBRARY_VERSION) ?? 0;
      if (version !== this.libraryVersion) {
        this.libraryVersion = version;
        this.needsScan = true;
      }
      const c = this.conditions();
      const reason = queuePause(c);
      if (reason !== '') {
        this.showPause(reason);
        if (reason === 'background') {
          // Asleep until the app comes back (setBackground wakes it).
          await this.wait(60 * 60 * 1000);
        } else if (reason === 'writing') {
          await this.wait(Math.max(250, WRITING_PAUSE_MS - (c.nowMs - c.lastEditMs)));
        } else if (reason === 'touching') {
          await this.wait(Math.max(250, TOUCH_PAUSE_MS - (c.nowMs - c.lastTouchMs)));
        } else {
          await this.wait(LASTING_PAUSE_POLL_MS);
        }
        continue;
      }
      this.showPause('');
      const now = Date.now();
      const sinceScan = this.lastScanMs < 0 ? -1 : now - this.lastScanMs;
      if (this.needsScan && (sinceScan < 0 || sinceScan >= SCAN_INTERVAL_MS)) {
        this.scan(lib);
        continue;
      }
      if (this.queue.length === 0) {
        // Asleep until an edit or a return to the front; library changes are checked now and then.
        await this.wait(this.needsScan && sinceScan >= 0 ? Math.min(IDLE_CHECK_MS, SCAN_INTERVAL_MS - sinceScan) : IDLE_CHECK_MS);
        continue;
      }
      await this.read(this.queue[0], run, lib);
    }
  }

  /** Lists the library's notebooks, when the core says pages are waiting. */
  private scan(lib: InkLibrary): void {
    this.needsScan = false;
    this.lastScanMs = Date.now();
    let pending = 1;
    try {
      pending = Number(lib.searchPendingPages());
      this.backlog = pending;
    } catch (e) {
      pending = 1;
    }
    let locked: string[] = [];
    try {
      const status = lib.encryptionStatus();
      locked = (status.lockedNotebooks ?? []).concat(status.encryptedNotebooks ?? []);
    } catch (e) {
      locked = [];
    }
    const all = queueNotebooks((folder: string): LibraryItem[] => lib.listFolder(folder, SORT), locked);
    this.known.clear();
    for (const b of all) {
      if (b.notebookId.length > 0) {
        this.known.set(b.notebookId, b);
      }
    }
    // Pictures not read yet, in readable notebooks only: a listing of assets/ each.
    this.pictures.clear();
    const root = libraryRootPath();
    if (canRecognize() && root.length > 0) {
      for (const b of all) {
        if (!b.isClosed) {
          const todo = notebookToRead(`${root}/${b.path}`);
          if (todo.pictures.length > 0) {
            this.pictures.set(b.path, todo);
          }
        }
      }
    }
    this.setPicturePages(this.picturesWaiting());
    // Nothing waiting: only the locked ones count, for search's note.
    const found = queueWaiting(all, pending > 0, Array.from(this.pictures.keys()));
    const closed = queueClosed(found);
    this.closedPaths = closed.map((b: QueueNotebook) => b.path);
    if ((AppStorage.get<number>(QUEUE_CLOSED_KEY) ?? -1) !== closed.length) {
      AppStorage.setOrCreate<number>(QUEUE_CLOSED_KEY, closed.length);
    }
    this.queue = queueOrder(found, this.open);
  }

  /** Reads the waiting pages of one notebook, one at a time; it leaves the queue once all are read. */
  private async read(book: QueueNotebook, run: number, lib: InkLibrary): Promise<void> {
    const editsBefore = this.edits.get(book.notebookId) ?? 0;
    let notebook: InkNotebook;
    let pending: string[];
    try {
      notebook = lib.openNotebook(book.notebookId);
      pending = notebook.pagesToRecognize(true);
    } catch (e) {
      this.drop(book);
      return;
    }
    // Open editors (EditorController adds itself), so the page each shows is read through it, last.
    const editors: QueueEditor[] = Array.from(HandwritingEdits.editors)
      .filter((e: QueueEditor) => e.notebookId === book.notebookId);
    const shown: string[] = [];
    for (const e of editors) {
      const p = e.currentPage;
      if (p !== undefined) {
        shown.push(p.id);
      }
    }
    for (const id of queuePages(pending, shown)) {
      if (!this.alive(run, lib) || queuePause(this.conditions()) !== '' || this.queue.length === 0 ||
        this.queue[0].path !== book.path) {
        return;
      }
      const key = `${book.notebookId}/${id}`;
      if (this.failed.has(key)) {
        continue;
      }
      let done = false;
      const started = Date.now();
      try {
        // A page open in an editor is read through that editor, with what is on screen.
        const held: QueueEditor | undefined = editors.find((e: QueueEditor) =>
          e.currentPage !== undefined && e.currentPage.id === id && e.page !== undefined);
        const page: InkPage = held !== undefined && held.page !== undefined ? held.page : notebook.openPage(id);
        done = await readPageForSearch(page);
        if (done) {
          lib.refreshSearchSources(book.path);
        }
      } catch (e) {
        hilog.warn(0x0000, TAG, 'page failed: %{public}s', (e as Error).message);
        done = false;
      }
      if (!this.alive(run, lib)) {
        return;
      }
      if (done) {
        this.finished();
      } else {
        // Skipped until its notebook is edited again.
        this.failed.add(key);
      }
      this.backlog = Math.max(0, this.backlog - 1);
      // A rest after each page, longer on battery: the reading never takes the device.
      await this.wait(queueRest(Date.now() - started, HandwritingQueue.charging()));
    }
    if (!(await this.readPictures(book, run, lib))) {
      return;
    }
    if ((this.edits.get(book.notebookId) ?? 0) === editsBefore) {
      this.drop(book);
    }
  }

  /** Reads the notebook's pictures that have no text yet, one at a time; false when the queue must stop here. */
  private async readPictures(book: QueueNotebook, run: number, lib: InkLibrary): Promise<boolean> {
    const root = libraryRootPath();
    if (!canRecognize() || root.length === 0) {
      return true;
    }
    const dir = `${root}/${book.path}`;
    // Looked at again: the save may have read some, sync may have brought more.
    let left = notebookToRead(dir);
    this.pictures.set(book.path, left);
    this.setPicturePages(this.picturesWaiting());
    for (const picture of left.pictures.slice()) {
      if (!this.alive(run, lib) || queuePause(this.conditions()) !== '' || this.queue.length === 0 ||
        this.queue[0].path !== book.path) {
        return false;
      }
      const key = `${book.notebookId}/${picture.src}`;
      if (this.failed.has(key)) {
        continue;
      }
      const started = Date.now();
      const done = await readNotebookPicture(lib, book.path, picture.src, `${dir}/${picture.src}`);
      if (!this.alive(run, lib)) {
        return false;
      }
      if (!done) {
        // Skipped until its notebook is edited again (or being read by the save just now).
        this.failed.add(key);
        continue;
      }
      left = new PicturesToRead(left.pictures.filter((p: PagePicture) => p.src !== picture.src));
      this.pictures.set(book.path, left);
      this.setPicturePages(this.picturesWaiting());
      this.finished();
      await this.wait(queueRest(Date.now() - started, HandwritingQueue.charging()));
    }
    return true;
  }

  private drop(book: QueueNotebook): void {
    this.queue = this.queue.filter((b: QueueNotebook) => b.path !== book.path);
  }
}
