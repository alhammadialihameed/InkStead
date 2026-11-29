// SPDX-License-Identifier: GPL-3.0-or-later

// Settings › PDF and ePub on this device (flow 8, owner-kept rows): the text size a book starts with, whether the PDF
// reader opens with its pages panel, what a two-finger tap does in a PDF, and whether a PDF that looks like a scan
// offers to recognize its text. Pure apart from DeviceStore, for the tests.

import { common } from '@kit.AbilityKit';
import { DeviceStore } from '../knowledge/DeviceStore';

export class DocumentKeys {
  static readonly BOOK_TEXT: string = 'documents.bookText';
  static readonly SHOW_PAGES: string = 'documents.showPages';
  static readonly TWO_FINGER_TAP: string = 'documents.twoFingerTap';
  static readonly OFFER_OCR: string = 'documents.offerOcr';
  static readonly PAGE_TURN: string = 'documents.pageTurn';
}

/** The text sizes a new book can start at, in percent (8:pick-booktext). */
export const BOOK_TEXT_SIZES: number[] = [90, 100, 115, 130];

/** How a PDF moves on: a continuous scroll, or a page at a time (8:set-documents). */
export type PdfPageTurn = 'scroll' | 'pages';

/** What a two-finger tap does in a PDF (8:pick-pdftap). */
export type PdfTwoFingerTap = 'nothing' | 'undo' | 'pages';

export class DocumentPrefs {
  /** Percent; each book keeps its own size once it was changed there. */
  bookText: number = 100;
  /** The pages panel beside a PDF when it opens (where the reader has room for it). */
  showPages: boolean = false;
  twoFingerTap: PdfTwoFingerTap = 'undo';
  offerOcr: boolean = true;
  pageTurn: PdfPageTurn = 'scroll';

  static load(context: common.Context): DocumentPrefs {
    const p = new DocumentPrefs();
    p.bookText = DocumentPrefs.bookTextOf(DeviceStore.get(context, DocumentKeys.BOOK_TEXT, '100'));
    p.showPages = DeviceStore.get(context, DocumentKeys.SHOW_PAGES, 'false') === 'true';
    p.twoFingerTap = DocumentPrefs.tapOf(DeviceStore.get(context, DocumentKeys.TWO_FINGER_TAP, 'undo'));
    p.offerOcr = DeviceStore.get(context, DocumentKeys.OFFER_OCR, 'true') !== 'false';
    p.pageTurn = DeviceStore.get(context, DocumentKeys.PAGE_TURN, 'scroll') === 'pages' ? 'pages' : 'scroll';
    return p;
  }

  static put(context: common.Context, key: string, value: string): void {
    DeviceStore.put(context, key, value);
  }

  /** A stored size, or 100 when it is not one of the four. */
  static bookTextOf(raw: string): number {
    const n = Number(raw);
    return BOOK_TEXT_SIZES.indexOf(n) >= 0 ? n : 100;
  }

  static tapOf(raw: string): PdfTwoFingerTap {
    return raw === 'nothing' ? 'nothing' : raw === 'pages' ? 'pages' : 'undo';
  }
}
