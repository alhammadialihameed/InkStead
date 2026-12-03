// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * What runs just before another library becomes the app's library, while the old one is still open (TIM-2, REM-18):
 * the study timer ends the focus mode it turned on, in the library it was turned on in. Plain logic.
 */
export class LibrarySwitch {
  private static before: () => void = () => {
  };

  /** Set once by the study timer; a later call replaces it. */
  static setBefore(run: () => void): void {
    LibrarySwitch.before = run;
  }

  /**
   * Makes another library the app's library with `swap`. When it is another one (`changing`), `before` runs first, with
   * the old library still the app's library. A failed `before` never stops the switch.
   */
  static run(changing: boolean, swap: () => void): void {
    if (changing) {
      try {
        LibrarySwitch.before();
      } catch (e) {
        // The switch goes on.
      }
    }
    swap();
  }
}
