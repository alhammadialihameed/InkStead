// SPDX-License-Identifier: GPL-3.0-or-later

import { LockState } from './LockState';

/** The part of the library that answers a device that asks to be added (SYN-06). */
export interface PairingAnswers {
  answerPairing(accept: boolean): void;
}

/**
 * Adds the waiting device, or turns it away, with the lock checked right before the core's call (UI-26). While Inkstead
 * is locked it does neither: false, and the device still waits. `where` is the context of the window that the person
 * tapped in: its own time away counts. Plain logic, so it can be unit tested.
 */
export function answerWhileUnlocked(answers: () => PairingAnswers, accept: boolean, where: Object): boolean {
  return LockState.guard(() => answers().answerPairing(accept), where);
}
