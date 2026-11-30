// SPDX-License-Identifier: GPL-3.0-or-later

import { Cover } from './CoverLoop';

/** Shows and closes one lock layer (LockLayer), or one of the lock's own windows (LockWindow). */
export interface LayerHost<T> {
  /**
   * Throws when it isn't shown. Calls `gone` when it goes away, whoever closed it. Calls `made` as soon as there is
   * something to close, when a later step can still fail.
   */
  show(gone: () => void, made: (layer: T) => void): Promise<T>;
  /** Throws when it may still be there. */
  hide(layer: T): Promise<void>;
}

/** A layer that was asked for. It counts as open until it has really gone. */
class Layer<T> {
  shown: T | undefined = undefined;
  gone: boolean = false;
  /** Its opening failed or it isn't there yet, so it covers nothing. It is only kept to be closed. */
  broken: boolean = true;
}

/**
 * The lock layers of one window. There is one, or for a moment two while it goes to the top. Each one that was shown
 * is kept until it has really closed, so none stays behind after the unlock, also when closing one failed. Opening,
 * closing and going to the top run one at a time. Plain logic, so it can be unit tested.
 */
export class LayerStack<T> implements Cover {
  private host: LayerHost<T>;
  /** The top one last. */
  private layers: Layer<T>[] = [];
  private last: Promise<void> = Promise.resolve();
  private raising: boolean = false;
  /** The top one went away without being closed here, or couldn't go back to the top. */
  onLost: () => void = () => {
  };

  constructor(host: LayerHost<T>) {
    this.host = host;
  }

  /** How many may be there. */
  count(): number {
    return this.layers.length;
  }

  isClear(): boolean {
    return this.layers.length === 0;
  }

  open(): Promise<void> {
    return this.inTurn(async () => {
      await this.show();
      await this.hideUnder(1);
    });
  }

  close(): Promise<void> {
    return this.inTurn(async () => {
      await this.hideUnder(0);
      if (this.layers.length > 0) {
        throw new Error('a lock layer is still open');
      }
    });
  }

  /** To the top: a new one shows before the old ones close. Asked for again before it starts, it does it once. */
  raise(): Promise<void> {
    if (this.raising) {
      return this.last;
    }
    this.raising = true;
    return this.inTurn(async () => {
      this.raising = false;
      if (!this.layers.some((l: Layer<T>) => !l.broken)) {
        // Not open: it closed, or is still to open.
        return;
      }
      try {
        await this.show();
      } catch (e) {
        // What opened over it may still be there.
        this.onLost();
        return;
      }
      await this.hideUnder(1);
    });
  }

  private async show(): Promise<void> {
    const layer = new Layer<T>();
    const made = (shown: T): void => {
      layer.shown = shown;
      // Under the others: it doesn't count as the top one until it shows.
      this.layers.unshift(layer);
    };
    let shown: T;
    try {
      shown = await this.host.show(() => this.wentAway(layer), made);
    } catch (e) {
      await this.hide(layer);
      throw new Error((e as Error).message);
    }
    this.layers = this.layers.filter((l: Layer<T>) => l !== layer);
    if (layer.gone) {
      throw new Error('the lock layer went away while it opened');
    }
    layer.shown = shown;
    layer.broken = false;
    this.layers.push(layer);
  }

  /** Closes all but the top `keep`. One that can't close stays in the list, to be closed next time. */
  private async hideUnder(keep: number): Promise<void> {
    const old = this.layers.slice(0, Math.max(0, this.layers.length - keep));
    for (const layer of old) {
      await this.hide(layer);
    }
  }

  private async hide(layer: Layer<T>): Promise<void> {
    if (this.layers.indexOf(layer) < 0) {
      return;
    }
    this.closing.add(layer);
    try {
      await this.host.hide(layer.shown as T);
      layer.gone = true;
    } catch (e) {
      // Kept, unless it went away all the same.
    }
    this.closing.delete(layer);
    if (layer.gone) {
      this.layers = this.layers.filter((l: Layer<T>) => l !== layer);
    }
  }

  /** The ones that are being closed here. */
  private closing: Set<Layer<T>> = new Set();

  private wentAway(layer: Layer<T>): void {
    layer.gone = true;
    if (this.closing.has(layer)) {
      return;
    }
    const top = !layer.broken && this.layers.length > 0 && this.layers[this.layers.length - 1] === layer;
    this.layers = this.layers.filter((l: Layer<T>) => l !== layer);
    if (top) {
      this.onLost();
    }
  }

  private inTurn(step: () => Promise<void>): Promise<void> {
    const run = this.last.then(() => step());
    this.last = run.then(() => {
    }, () => {
    });
    return run;
  }
}
