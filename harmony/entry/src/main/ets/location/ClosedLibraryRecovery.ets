// SPDX-License-Identifier: GPL-3.0-or-later

/** Only one action can change the library while its closed screen is up. */
export class ClosedLibraryRecovery {
  private busy: boolean = false;

  async run(action: () => void | Promise<void>): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      await action();
    } finally {
      this.busy = false;
    }
  }

  retry(activate: (() => Promise<void>) | undefined, reopen: () => void): Promise<void> {
    return this.run(async (): Promise<void> => {
      if (activate !== undefined) {
        await activate();
      }
      reopen();
    });
  }
}
