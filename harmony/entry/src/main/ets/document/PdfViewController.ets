// SPDX-License-Identifier: GPL-3.0-or-later

import { DocHit, DocRect, FormField } from 'libinkstead_ohos.so';
import { PdfLayout } from './PdfLayout';
import { PdfSession } from './PdfSession';

// Shared between the PDF reader screen and its page canvas: the session, the layout and the
// things the screen asks the canvas to show (search hits, a flashed excerpt area).

/** A form field placed over the view, in vp. Observed so a scroll moves it without a rebuild. */
@Observed
export class FieldBox {
  field: FormField;
  x: number = 0;
  y: number = 0;
  width: number = 0;
  height: number = 0;
  /** Font size in vp, from the field height. */
  fontSize: number = 12;

  constructor(field: FormField) {
    this.field = field;
  }
}

export class FlashArea {
  page: number;
  rect: DocRect;
  untilMs: number;

  constructor(page: number, rect: DocRect, untilMs: number) {
    this.page = page;
    this.rect = rect;
    this.untilMs = untilMs;
  }
}

export class PdfViewController {
  session: PdfSession | undefined = undefined;
  layout: PdfLayout = new PdfLayout();
  hits: DocHit[] = [];
  activeHit: number = -1;
  flash: FlashArea | undefined = undefined;
  /** Margin A3: the excerpt pen draws a loop (true) or drags a rectangle. */
  excerptLoop: boolean = true;
  /** Set by the canvas. */
  redraw: () => void = () => {
  };
  /** Called by the canvas after it drew the view again (scrolled, zoomed, turned a page). */
  viewMoved: () => void = () => {
  };
  /** Set by the canvas: clears a text selection or excerpt area. */
  clearSelection: () => void = () => {
  };

  /** Shows a page (and a spot on it) at the top of the view. */
  goToPage(page: number, yOnPage: number): void {
    this.layout.scrollToPage(page, yOnPage);
    this.redraw();
  }

  /** Lays the pages out again after a margin change. */
  relayout(): void {
    const s = this.session;
    if (s === undefined) {
      return;
    }
    this.layout.setPages(s.sizes, s.margins);
    this.redraw();
  }

  /** DOC-10 step 7: the area a source link points to lights up for a second. */
  flashArea(page: number, rect: DocRect): void {
    this.flash = new FlashArea(page, rect, Date.now() + 1000);
    this.goToPage(page, Math.max(0, rect.y - 40));
    setTimeout(() => this.redraw(), 1050);
  }

  zoomBy(factor: number): void {
    const l = this.layout;
    l.zoomAround(l.zoom * factor, l.viewW / 2, l.viewH / 2);
    this.redraw();
  }

  fitWidth(): void {
    const l = this.layout;
    l.zoomAround(1, l.viewW / 2, l.viewH / 2);
    this.redraw();
  }
}
