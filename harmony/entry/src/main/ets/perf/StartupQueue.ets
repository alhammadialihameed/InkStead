// SPDX-License-Identifier: GPL-3.0-or-later

/** Runs one piece of work, inside a trace section in the app. */
export type Section = (name: string, work: () => void) => void;

class Waiting {
  name: string;
  work: () => void;

  constructor(name: string, work: () => void) {
    this.name = name;
    this.work = work;
  }
}

/**
 * Work queued until the app is on screen (#258); pure, so the tests run it. Work queued before
 * open() runs then, in order; work queued after runs at once.
 */
export class StartupQueue {
  private waiting: Waiting[] = [];
  private opened: boolean = false;
  private section: Section;

  constructor(section?: Section) {
    this.section = section ?? ((_name: string, work: () => void) => work());
  }

  get isOpen(): boolean {
    return this.opened;
  }

  get waitingNames(): string[] {
    return this.waiting.map((w: Waiting) => w.name);
  }

  later(name: string, work: () => void): void {
    if (!this.opened) {
      this.waiting.push(new Waiting(name, work));
      return;
    }
    this.section(name, work);
  }

  open(): void {
    if (this.opened) {
      return;
    }
    this.opened = true;
    const run = this.waiting;
    this.waiting = [];
    this.section('launch: deferred work', () => {
      run.forEach((w: Waiting) => this.section(w.name, w.work));
    });
  }
}
