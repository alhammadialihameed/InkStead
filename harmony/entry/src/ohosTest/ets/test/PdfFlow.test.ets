// SPDX-License-Identifier: GPL-3.0-or-later

// Phase 4, flow 4 (PDF) on HarmonyOS, the prototype's main path as Android's PdfFlowTest and Apple's
// testFlow4PDFHighlightIsKeptAfterClosing walk it, in English and in Arabic: All notes → the PDF opens in the reader →
// a long press on a line selects a word → a highlight color marks it → Back to the library → the PDF again → a tap on
// the mark opens it as a highlight → Done. The test writes its own printed PDF ("Mechanics", lines of text from top to
// bottom) into the library folder before the app comes to the front, which indexes it, and takes it out at the end.
// A device test: tools/gate/run-harmony.sh, under "Before release".

import { afterAll, beforeAll, describe, expect, it } from '@ohos/hypium';
import { Driver } from '@kit.TestKit';
import { Rect } from '@ohos.UiTest';
import { fileIo } from '@kit.CoreFileKit';
import {
  find, FLOW_LANGUAGES, gone, libraryFolder, openAllNotes, shows, startApp, toLibraryRoot
} from './GateSupport';

const FILE = 'Mechanics.pdf';

/** One US Letter page of printed lines from top to bottom, so a press anywhere in the text lands on a word. */
function printedPdf(): string {
  const lines: string[] = ['BT', '/F1 30 Tf', '36 TL', '40 740 Td'];
  for (let y = 740; y > 60; y -= 36) {
    lines.push('(pendulum period depends on length) Tj', 'T*');
  }
  lines.push('ET');
  const content = lines.join('\n');
  const objects: string[] = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Times-Roman >>',
    `<< /Length ${content.length} >>\nstream\n${content}\nendstream`
  ];
  // All ASCII, so a character is a byte and the offsets of the cross-reference table are string lengths.
  let pdf = '%PDF-1.4\n';
  const offsets: number[] = [];
  objects.forEach((body: string, i: number) => {
    offsets.push(pdf.length);
    pdf += `${i + 1} 0 obj\n${body}\nendobj\n`;
  });
  const xref = pdf.length;
  pdf += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  offsets.forEach((o: number) => {
    pdf += `${o.toString().padStart(10, '0')} 00000 n \n`;
  });
  pdf += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`;
  return pdf;
}

async function writePdf(): Promise<void> {
  const path = `${await libraryFolder()}/${FILE}`;
  const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
  fileIo.writeSync(file.fd, printedPdf());
  fileIo.closeSync(file);
}

/** All notes, then the PDF's tile; waits for its page. */
async function openMechanics(driver: Driver): Promise<void> {
  await openAllNotes(driver);
  await (await find(driver, `item-${FILE}`, 20000)).click();
  await find(driver, 'docBack', 20000);
  await find(driver, 'pdfCanvas', 20000);
  // The page is drawn and its text read before a press can land on a word.
  await driver.delayMs(1500);
}

/** Where the text is: the middle of the page view, a third of the way down (the page fills the width). */
async function onTheText(driver: Driver): Promise<number[]> {
  const r: Rect = await (await find(driver, 'pdfCanvas')).getBounds();
  return [Math.round((r.left + r.right) / 2), r.top + Math.round((r.bottom - r.top) * 0.35)];
}

export default function pdfFlowTest() {
  describe('PdfFlow', () => {
    const driver = Driver.create();
    beforeAll(async () => {
      await writePdf();
    });
    afterAll(async () => {
      await toLibraryRoot(driver);
      try {
        fileIo.unlinkSync(`${await libraryFolder()}/${FILE}`);
      } catch (e) {
        // Already gone.
      }
      // The device's language again; coming to the front indexes the folder without the PDF.
      await startApp(driver, 'system');
    });

    for (const lang of FLOW_LANGUAGES) {
      it(`aHighlightIsKeptAfterClosing_${lang}`, 0, async () => {
        await startApp(driver, lang);
        await openMechanics(driver);

        // A finger's long press on a line selects its word; the menu offers the highlight colors.
        const at = await onTheText(driver);
        await driver.longClick(at[0], at[1]);
        await find(driver, 'selCopy');
        await (await find(driver, 'highlight-0')).click();
        await gone(driver, 'selCopy');

        // Closed and opened again: the mark is kept, and a tap opens it as a highlight.
        await (await find(driver, 'docBack')).click();
        await find(driver, 'newButton');
        await openMechanics(driver);
        await driver.click(at[0], at[1]);
        await find(driver, 'hlDone');
        expect(await shows(driver, 'markKind-highlight')).assertTrue();
        expect(await shows(driver, 'highlight-0')).assertTrue();
        // Delete leaves the PDF as it came for the next language's walk; Done is the path's last step on the other.
        if (lang === FLOW_LANGUAGES[FLOW_LANGUAGES.length - 1]) {
          await (await find(driver, 'hlDone')).click();
        } else {
          await (await find(driver, 'hlDelete')).click();
        }
        await gone(driver, 'hlDone');
        await (await find(driver, 'docBack')).click();
      });
    }
  });
}
