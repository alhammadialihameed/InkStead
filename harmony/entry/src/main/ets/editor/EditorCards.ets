// SPDX-License-Identifier: GPL-3.0-or-later

import { StrokeView } from 'libinkstead_ohos.so';
import { CanvasHandle } from '../canvas/CanvasHandle';
import { CardsHost } from '../study/NotebookCards';
import { EditorController } from './EditorController';

/** The open notebook as the study cards see it: its page, its strokes and the lasso. */
export class EditorCardsHost implements CardsHost {
  private controller: EditorController;
  private handle: CanvasHandle;
  private id: string;

  constructor(controller: EditorController, handle: CanvasHandle, notebookId: string) {
    this.controller = controller;
    this.handle = handle;
    this.id = notebookId;
  }

  notebookId(): string {
    return this.id;
  }

  pageId(): string {
    const page = this.controller.pages[this.controller.pageIndex];
    return page === undefined ? '' : page.id;
  }

  selectedStrokes(): StrokeView[] {
    const input = this.handle.input;
    return input === undefined ? [] : this.controller.strokesById(input.selection.strokes);
  }

  pageStrokes(): StrokeView[] {
    return this.controller.strokes;
  }

  clearSelection(): void {
    this.handle.input?.clearSelection();
  }
}
