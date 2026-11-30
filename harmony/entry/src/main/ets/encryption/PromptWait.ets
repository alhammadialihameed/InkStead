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
