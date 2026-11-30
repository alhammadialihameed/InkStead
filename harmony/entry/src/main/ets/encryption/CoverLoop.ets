// SPDX-License-Identifier: GPL-3.0-or-later

/** Something that opens and closes in its own time: the lock's window (LockWindow). */
export interface Cover {
  /** Throws when it isn't open. Something of it can still be there then (isClear). */
  open(): Promise<void>;
  /** Throws when it is still open, or something of it is still there. */
  close(): Promise<void>;
  /** Whether nothing of it is there, also nothing of an opening that failed. */
  isClear(): boolean;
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
  private failed: boolean = false;
  private gaveUp: boolean = false;
  /** How often the cover went away by itself: one that does that while it opens isn't open. */
  private losses: number = 0;
  private busy: boolean = false;
  private running: Promise<void> = Promise.resolve();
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

  /** Whether it is as `on` says: open, or with nothing of it left. */
  isDone(on: boolean): boolean {
    return this.open === on && (on || this.cover.isClear());
  }

  /** Its last step failed, and none has worked since: it isn't just still opening. */
  isFailing(): boolean {
    return this.failed;
  }

  /** TRIES in a row failed, and none has worked since: also while it is being tried again. */
  hasGivenUp(): boolean {
    return this.gaveUp;
  }

  /** It closed without being asked (the system took it): it opens again when it is still wanted. */
  lost(): Promise<void> {
    this.losses++;
    this.open = false;
    return this.want(this.wanted);
  }

  /** Resolves when the cover is as last wanted, or when TRIES in a row failed; asking again tries again. */
  want(on: boolean): Promise<void> {
    if (on !== this.wanted) {
      this.wanted = on;
      this.failed = false;
      this.gaveUp = false;
    }
    if (!this.busy) {
      this.busy = true;
      this.running = this.settle();
    }
    return this.running;
  }

  private async settle(): Promise<void> {
    try {
      let failures = 0;
      while (!this.isDone(this.wanted) && failures < TRIES) {
        const target = this.wanted;
        const losses = this.losses;
        try {
          if (target) {
            await this.cover.open();
          } else {
            await this.cover.close();
          }
          if (target && this.losses !== losses) {
            throw new Error('it went away while it opened');
          }
          this.open = target;
          this.failed = false;
          this.gaveUp = false;
          failures = 0;
        } catch (e) {
          failures++;
          this.failed = true;
          this.onFailure();
          await new Promise<void>((resolve: () => void) => {
            setTimeout(() => resolve(), this.waitMs);
          });
        }
      }
      this.gaveUp = this.gaveUp || failures >= TRIES;
    } finally {
      // In the same step as the loop's last check, so no wish falls in between.
      this.busy = false;
    }
  }
}
