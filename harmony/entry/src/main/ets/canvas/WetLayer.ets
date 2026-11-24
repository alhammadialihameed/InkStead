// SPDX-License-Identifier: GPL-3.0-or-later

// Wet ink in two layers (#182, as the iPad since #190): the core's final pieces are drawn once into
// a layer that stays until the pen lifts, and only the live end is drawn again on each event. So
// each event costs the same however long the stroke is. The layers are filled in one opaque color
// and shown together at the stroke's opacity, so where pieces overlap nothing darkens or cancels.

/** What to draw for one event. */
export class WetDraw {
  /** Clear the pieces layer first (a new stroke, the core restarted, or the view moved). */
  clear: boolean = false;
  /** Pieces to add to the pieces layer: the new one, or all of them after `clear`. */
  pieces: number[][] = [];
  /** The live end, drawn alone on the live layer. */
  live: number[] = [];

  /** How many numbers this event hands to the canvas: flat as the stroke grows (#182). */
  drawn(): number {
    let n = this.live.length;
    for (const p of this.pieces) {
      n += p.length;
    }
    return n;
  }
}

/** The pieces of the stroke in progress, and what each event draws. */
export class WetLayer {
  private kept: number[][] = [];
  private view: string = '';

  /** A new stroke: nothing kept, and the next event clears the layer. */
  reset(): void {
    this.kept = [];
    this.view = '';
  }

  /** The pieces kept so far. */
  pieceCount(): number {
    return this.kept.length;
  }

  /**
   * What one event of the wet stroke draws (its `restart`, new `piece` and `live` end, as `WetInk`)
   * while the view is `view` (its scale and offset as a key). When the view moved or the core
   * restarted, the layer is cleared and every kept piece drawn again; that is rare (a pen stroke
   * doesn't scroll), and the only time the work grows with the stroke.
   */
  apply(restart: boolean, newPiece: number[], liveEnd: number[], view: string): WetDraw {
    const d = new WetDraw();
    if (restart) {
      this.kept = [];
      d.clear = true;
    }
    const piece = newPiece.length >= 6 ? newPiece : [];
    if (piece.length > 0) {
      this.kept.push(piece);
    }
    if (view !== this.view) {
      this.view = view;
      d.clear = true;
    }
    if (d.clear) {
      d.pieces = this.kept.slice();
    } else if (piece.length > 0) {
      d.pieces = [piece];
    }
    d.live = liveEnd.length >= 6 ? liveEnd : [];
    return d;
  }
}
