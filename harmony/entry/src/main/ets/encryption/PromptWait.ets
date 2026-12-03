// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * The wait for one of the system's unlock prompts. Its first result counts. After cancel() it is over, whether the
 * system reports that or not, and a result that still comes doesn't unlock anything. Plain logic, so it can be unit
 * tested.
 */
export class PromptWait {
  /** True when the person passed. */
  passed: Promise<boolean>;
  private resolve: (passed: boolean) => void = () => {
  };

  constructor() {
    this.passed = new Promise<boolean>((resolve: (passed: boolean) => void) => {
      this.resolve = resolve;
    });
  }

  result(passed: boolean): void {
    this.resolve(passed);
  }

  cancel(): void {
    this.resolve(false);
  }
}

/**
 * The one change of the lock setting that waits for the system's prompt. A newer change, or the screen that asked
 * going away, ends it as not passed, so a prompt that never answers can't keep later changes waiting. It never passes
 * without the system's yes. Plain logic, so it can be unit tested.
 */
export class SettingCheck {
  private wait: PromptWait | undefined = undefined;
  private owner: Object | undefined = undefined;
  /** Takes the system's prompt for `wait` away, and ends `wait`. */
  private end: (wait: PromptWait) => void;

  constructor(end: (wait: PromptWait) => void) {
    this.end = end;
  }

  /** A change of the setting was asked for: one that still waits ends now, before the new one waits its turn. */
  changeAsked(): void {
    this.stop();
  }

  /** The prompt for the change whose turn it is. `start` shows it and gives its wait. */
  ask(owner: Object, start: () => PromptWait): Promise<boolean> {
    this.stop();
    const wait = start();
    this.wait = wait;
    this.owner = owner;
    wait.passed.then(() => {
      if (this.wait === wait) {
        this.wait = undefined;
        this.owner = undefined;
      }
    });
    return wait.passed;
  }

  /** The screen that asked is gone, with its window or without. */
  gone(owner: Object): void {
    if (this.owner === owner) {
      this.stop();
    }
  }

  private stop(): void {
    const wait = this.wait;
    if (wait === undefined) {
      return;
    }
    this.wait = undefined;
    this.owner = undefined;
    this.end(wait);
  }
}
