// SPDX-License-Identifier: GPL-3.0-or-later

import { InkPage, PageSummary } from 'libinkstead_ohos.so';

/** What the background handwriting queue of search needs of an open editor. */
export interface QueueEditor {
  notebookId: string;
  readonly currentPage: PageSummary | undefined;
  page: InkPage | undefined;
}

/**
 * Edits and open editors reach the background handwriting queue of search through here, so the
 * editor does not depend on the queue. The queue sets the listeners.
 */
export class HandwritingEdits {
  static onEdit: (notebookId: string) => void = () => {
  };
  static editors: Set<QueueEditor> = new Set<QueueEditor>();

  static edited(notebookId: string): void {
    HandwritingEdits.onEdit(notebookId);
  }

  /** When the screen was last touched, in ms; -1 for never. */
  static lastTouchMs: number = -1;

  /** The app's root saw a touch: the queue waits a moment. */
  static touched(): void {
    HandwritingEdits.lastTouchMs = Date.now();
  }
}
