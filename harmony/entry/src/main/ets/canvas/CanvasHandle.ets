// SPDX-License-Identifier: GPL-3.0-or-later

import { Rect } from 'libinkstead_ohos.so';
import { CanvasInput } from './CanvasInput';

/**
 * What the editor may ask of the page canvas it hosts: the input state (selection, tape, clipboard
 * commands), the visible part of the page for placing inserts, and a redraw. The canvas fills it in when
 * it appears; ArkUI has no other way for a parent to call into a child.
 */
export class CanvasHandle {
  input: CanvasInput | undefined = undefined;
  /** The visible page area in page points. */
  visible: () => Rect = () => {
    const r: Rect = { x: 0, y: 0, width: 595.28, height: 841.89 };
    return r;
  };
  redraw: () => void = () => {
  };
  /** Fits a whiteboard's content into view. */
  fitContent: () => void = () => {
  };
  /** Boxes of the page's strokes that became flashcards (LRN-06); the page marks them. */
  cardMarks: Rect[] = [];
  /** Flow 5, find in this notebook: the matched words on this page; the first [findCurrent] are the current match. */
  findBoxes: Rect[] = [];
  findCurrent: number = 0;
  /** A page point as view vp, for positioning overlays (the audio long-press menu). */
  toView: (x: number, y: number) => number[] = (x: number, y: number) => [x, y];
}
