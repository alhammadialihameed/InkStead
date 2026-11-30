// SPDX-License-Identifier: GPL-3.0-or-later

/** What is known about hiding one window in the task view and screenshots (its privacy mode), and its focus. */
export class WindowPrivacy {
  /** The last call that turned it on worked. */
  hidden: boolean = false;
  /** The tries to turn it on have ended, so it won't be on in a moment. */
  settled: boolean = false;
  /** The window is active: in front, with the focus, and taking input. Unknown counts as not active. */
  active: boolean = false;
}

/**
 * 'wait': nothing yet. 'ask': the warning, with the choice to go on or back. 'show': the content. 'cover': the content
 * stays as it is, but nothing of it shows, until the window is active again.
 */
export type PrivateState = 'wait' | 'ask' | 'show' | 'cover';

/**
 * Whether a recovery code or a locked notebook shows. While the window is hidden, it does. When hiding it fails, also
 * later, it shows only after the person's choice for this one time, and only while its window is active. A choice isn't
 * kept for the next time. Plain logic, so it can be unit tested.
 */
export class PrivateView {
  private agreed: boolean = false;
  private warned: boolean = false;

  /** The person chose to go on. It counts only when the warning was there. */
  agree(): void {
    this.agreed = this.warned;
  }

  state(now: WindowPrivacy): PrivateState {
    if (now.hidden) {
      return 'show';
    }
    if (this.agreed) {
      return now.active ? 'show' : 'cover';
    }
    if (!now.settled) {
      return 'wait';
    }
    this.warned = true;
    return 'ask';
  }

  /** True once, when hiding works again after the warning, so the person can be told. */
  takeWorksNow(now: WindowPrivacy): boolean {
    const works = now.hidden && this.warned;
    if (works) {
      // If it fails again, that is a new warning, and needs a new choice.
      this.warned = false;
      this.agreed = false;
    }
    return works;
  }
}
