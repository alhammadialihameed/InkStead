// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * How long each of the app's windows has been away (UI-26), by its id ('' for the main one). Each has its own time: it
 * starts when the system says that window went to the background, and ends only after that window's return was
 * checked. A window in use doesn't change another one's time. Times are in ms since the device started (they go on
 * while it sleeps, and nobody can set that clock). UNKNOWN_TIME stands for one that couldn't be read. Plain logic, so
 * it can be unit tested.
 */
export class WindowTimes {
  private front: Set<string> = new Set();
  private left: Map<string, number> = new Map();
  /** Windows that are gone. Their times still count when they come back. */
  private gone: Set<string> = new Set();
  /** When a window last went away: what a window that is new counts from while none is in front. */
  private last: number | null = null;

  anyInFront(): boolean {
    return this.front.size > 0;
  }

  isInFront(id: string): boolean {
    return this.front.has(id);
  }

  /** It went to the background. A second time without a return doesn't start it again. */
  leave(id: string, now: number): void {
    this.front.delete(id);
    if (!this.left.has(id)) {
      this.left.set(id, now);
      this.last = now;
    }
  }

  /** The window is gone: closed, or its stage was taken away. It may come back with the same id. */
  close(id: string, now: number): void {
    this.leave(id, now);
    this.gone.add(id);
  }

  /** Since when it has been away, or null: it is in front, or is new while another one is. */
  since(id: string): number | null {
    if (this.front.has(id)) {
      return null;
    }
    return this.left.get(id) ?? (this.front.size > 0 ? null : this.last);
  }

  /** Whether `id` has been away too long, as `isDue` says. Changes nothing. */
  due(id: string, isDue: (since: number) => boolean): boolean {
    const since = this.since(id);
    return since !== null && isDue(since);
  }

  /**
   * While none is in front: whether any window that is still there has been away too long. When none is there any
   * more, the last time away counts, as the app can go on without windows. Changes nothing.
   */
  anyDue(isDue: (since: number) => boolean): boolean {
    if (this.front.size > 0) {
      return false;
    }
    let there = false;
    let due = false;
    this.left.forEach((since: number, id: string) => {
      if (!this.gone.has(id)) {
        there = true;
        due = due || isDue(since);
      }
    });
    return there ? due : this.last !== null && isDue(this.last);
  }

  /** It is in front again. `lock` runs first when it has been away too long; only then does its time end. */
  enter(id: string, isDue: (since: number) => boolean, lock: () => void): void {
    if (this.due(id, isDue)) {
      lock();
    }
    this.gone.delete(id);
    this.left.delete(id);
    this.front.add(id);
  }

  /** After a real unlock: every old time ends, and a window that is still away counts from now. */
  unlocked(now: number): void {
    Array.from(this.left.keys()).forEach((id: string) => {
      this.left.set(id, now);
    });
    if (this.last !== null) {
      this.last = now;
    }
  }
}

/** A time that couldn't be read: any time away that has it counts as too long. */
export const UNKNOWN_TIME: number = -1;
