// SPDX-License-Identifier: GPL-3.0-or-later

import { UIContext } from '@kit.ArkUI';

/**
 * Inkstead Text, the bundled reading font (Literata with the Arabic of Markazi Text). Used for
 * document titles, Markdown and the reader; the interface keeps HarmonyOS Sans.
 * See design/fonts/README.md.
 *
 * ArkUI registers one file per family name, so each face gets its own name and
 * readingFamily() picks the face for a weight.
 */
export class ReadingFont {
  static readonly REGULAR: string = 'Inkstead Text';
  static readonly ITALIC: string = 'Inkstead Text Italic';
  static readonly SEMIBOLD: string = 'Inkstead Text SemiBold';
  static readonly BOLD: string = 'Inkstead Text Bold';

  private static registered: boolean = false;

  static register(ui: UIContext): void {
    if (ReadingFont.registered) {
      return;
    }
    ReadingFont.registered = true;
    const font = ui.getFont();
    font.registerFont({ familyName: ReadingFont.REGULAR, familySrc: $rawfile('fonts/InksteadText-Regular.ttf') });
    font.registerFont({ familyName: ReadingFont.ITALIC, familySrc: $rawfile('fonts/InksteadText-Italic.ttf') });
    font.registerFont({ familyName: ReadingFont.SEMIBOLD, familySrc: $rawfile('fonts/InksteadText-SemiBold.ttf') });
    font.registerFont({ familyName: ReadingFont.BOLD, familySrc: $rawfile('fonts/InksteadText-Bold.ttf') });
    // Caveat for "handwriting" text boxes (canvas/CanvasRenderer.ets, design/fonts); the canvas
    // draws bold runs from it too.
    font.registerFont({ familyName: 'Caveat', familySrc: $rawfile('fonts/Caveat-Medium.ttf') });
  }

  /** The face for a numeric weight (100 to 900). Bold italic has no face; italic wins. */
  static family(weight: number, italic: boolean): string {
    if (italic) {
      return ReadingFont.ITALIC;
    }
    if (weight >= 700) {
      return ReadingFont.BOLD;
    }
    if (weight >= 600) {
      return ReadingFont.SEMIBOLD;
    }
    return ReadingFont.REGULAR;
  }
}
