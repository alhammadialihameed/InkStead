// SPDX-License-Identifier: GPL-3.0-or-later

/** Something that opens and closes in its own time: the lock's window (LockWindow). */
export interface Cover {
  /** Throws when it isn't open; then nothing of it is left. */
  open(): Promise<void>;
  /** Throws when it is still open. */
  close(): Promise<void>;
}

/** How often in a row opening or closing is tried, and the wait after each failure (ms). */
const TRIES: number = 5;
const WAIT_MS: number = 200;

/**
 * Keeps a cover open exactly while it is wanted, also when it is asked for and no longer wanted while it is still
 * opening or closing: one step at a time, and the last wish wins. Plain logic, so it can be unit tested.
 */
export class CoverLoop {
  private cover: Cover;
  private waitMs: number;
  private wanted: boolean = false;
  private open: boolean = false;
  private running: Promise<void> | undefined = undefined;
  /** After each step that failed. */
  onFailure: () => void = () => {
  };

  constructor(cover: Cover, waitMs: number = WAIT_MS) {
    this.cover = cover;
    this.waitMs = waitMs;
  }

  isOpen(): boolean {
    return this.open;
  }

  /** It closed without being asked (the system took it): it opens again when it is still wanted. */
  lost(): Promise<void> {
    this.open = false;
    return this.want(this.wanted);
  }

  /** Resolves when the cover is as last wanted, or when TRIES in a row failed; asking again tries again. */
  want(on: boolean): Promise<void> {
    this.wanted = on;
    if (this.running === undefined) {
      this.running = this.settle().finally(() => {
        this.running = undefined;
      });
    }
    return this.running;
  }

  private async settle(): Promise<void> {
    let failures = 0;
    while (this.open !== this.wanted && failures < TRIES) {
      const target = this.wanted;
      try {
        if (target) {
          await this.cover.open();
        } else {
          await this.cover.close();
        }
        this.open = target;
        failures = 0;
      } catch (e) {
        failures++;
        this.onFailure();
        await new Promise<void>((resolve: () => void) => {
          setTimeout(() => resolve(), this.waitMs);
        });
      }
    }
  }
}
