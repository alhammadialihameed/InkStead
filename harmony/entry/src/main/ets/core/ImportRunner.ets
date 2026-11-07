// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { ImportApp, ImportOutcome, ImportProgress } from './ImportFlow';

/** What came of one picked item: what arrived (files), the pages of a notebook, or nothing. */
export interface ImportStepResult {
  item: LibraryItem | null;
  pages: number;
}

/**
 * One import from the sheet (flow 1). It runs here, not in the sheet, so it keeps going when the
 * sheet closes ("Continue in background") or the library is left; the sheet and the sidebar
 * follow it through AppStorage (`inkstead.importTick`, `inkstead.importPercent`).
 */
export class ImportJob {
  readonly app: ImportApp;
  readonly folder: string;
  readonly uris: string[];
  readonly outcome: ImportOutcome;
  progress: ImportProgress;
  arrived: LibraryItem[] = [];
  /** Pages of the Goodnotes and Notability notebooks read so far, for "pages as ink". */
  pages: number = 0;
  finished: boolean = false;
  /** Nothing came in at all (a core import that read none of the exports). */
  failed: boolean = false;
  /** The report or its toast was shown; the library does not tell again. */
  told: boolean = false;

  constructor(app: ImportApp, folder: string, uris: string[]) {
    this.app = app;
    this.folder = folder;
    this.uris = uris;
    this.outcome = new ImportOutcome(app, folder);
    this.progress = new ImportProgress(0, uris.length);
  }

  get running(): boolean {
    return !this.finished;
  }
}

/** The sidebar's "Importing, 62%": never 100 before the end; -2 for one call with no steps, -1 when idle. */
export function sidebarPercent(job: ImportJob | null): number {
  if (job === null || job.finished) {
    return -1;
  }
  return job.progress.counted() ? Math.min(99, job.progress.percent()) : -2;
}

export class ImportRunner {
  static job: ImportJob | null = null;

  /** Starts [job]: [step] imports item i, one per frame, then [finish] runs once. */
  static start(job: ImportJob, step: (job: ImportJob, i: number) => ImportStepResult,
    finish: (job: ImportJob) => void): void {
    ImportRunner.job = job;
    ImportRunner.publish();
    const next = (i: number): void => {
      if (i >= job.uris.length) {
        finish(job);
        job.finished = true;
        ImportRunner.publish();
        return;
      }
      // One item per frame, so the progress and the shelf show between them.
      setTimeout(() => {
        const result = step(job, i);
        if (result.item !== null) {
          job.arrived = job.arrived.concat([result.item]);
        }
        job.pages += result.pages;
        job.progress = new ImportProgress(i + 1, job.uris.length);
        ImportRunner.publish();
        next(i + 1);
      }, 50);
    };
    next(0);
  }

  /** The running import, or null. */
  static running(): ImportJob | null {
    const job = ImportRunner.job;
    return job !== null && job.running ? job : null;
  }

  static publish(): void {
    AppStorage.setOrCreate<number>('inkstead.importPercent', sidebarPercent(ImportRunner.job));
    AppStorage.setOrCreate<number>('inkstead.importTick', Date.now() + Math.random());
  }
}
