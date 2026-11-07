// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  adaptiveThreshold,
  cleanScanName,
  cropSize,
  deletePage,
  embedAtEnd,
  fitSize,
  folderOfPath,
  insertedRange,
  insertIndex,
  isRtlWord,
  NoteChoice,
  noteChoices,
  OcrBox,
  ocrLanguages,
  OcrLine,
  ocrLines,
  ocrRenderScale,
  OcrState,
  OcrWordBox,
  saveProblem,
  scanBarAsks,
  homography,
  isWhole,
  mapPoint,
  moveCorner,
  movePage,
  ocrCurrent,
  ocrSeconds,
  pdfPageSize,
  PdfScanPage,
  pdfText,
  rotatedLeft,
  scanPathLine,
  scanPdf,
  ScanPage,
  ScanPoint,
  selectionAfterDelete,
  usableQuad,
  wholeQuad
} from '../main/ets/scan/ScanModel';

function pages(): ScanPage[] {
  return [1, 2, 3, 4].map((id: number) => new ScanPage(id, 'file://scan/' + id + '.jpg', 3000, 4000));
}

function ids(list: ScanPage[]): number[] {
  return list.map((p: ScanPage) => p.id);
}

export default function scanTest() {
  describe('Flow 10: scan', () => {
    it('moves, deletes and turns pages', 0, () => {
      expect(ids(movePage(pages(), 0, 2)).join(',')).assertEqual('2,3,1,4');
      expect(ids(movePage(pages(), 3, 0)).join(',')).assertEqual('4,1,2,3');
      expect(ids(movePage(pages(), 1, 1)).join(',')).assertEqual('1,2,3,4');
      expect(ids(movePage(pages(), 0, 4)).join(',')).assertEqual('1,2,3,4');
      expect(ids(deletePage(pages(), 1)).join(',')).assertEqual('1,3,4');
      expect(selectionAfterDelete(3, 4)).assertEqual(2);
      expect(selectionAfterDelete(1, 4)).assertEqual(1);
      expect(selectionAfterDelete(0, 1)).assertEqual(0);
      expect(rotatedLeft(0)).assertEqual(270);
      expect(rotatedLeft(rotatedLeft(rotatedLeft(rotatedLeft(0))))).assertEqual(0);
    });

    it('keeps the crop corners in the photo and straightens to the longer edges', 0, () => {
      const q = moveCorner(wholeQuad(), 0, -0.3, 0.2);
      expect(q[0].x).assertEqual(0);
      expect(q[0].y).assertEqual(0.2);
      expect(isWhole(q)).assertFalse();
      expect(isWhole(wholeQuad())).assertTrue();
      const angled = [new ScanPoint(0.2, 0.1), new ScanPoint(0.8, 0.1), new ScanPoint(0.9, 0.9), new ScanPoint(0.1, 0.9)];
      expect(cropSize(angled, 3000, 4000, 0).join('x')).assertEqual('2400x3214');
      expect(cropSize(angled, 3000, 4000, 90).join('x')).assertEqual('3214x2400');
      expect(fitSize(3000, 4000, 2200).join('x')).assertEqual('1650x2200');
      expect(usableQuad(wholeQuad())).assertTrue();
      const crossed = [new ScanPoint(0, 0), new ScanPoint(1, 1), new ScanPoint(1, 0), new ScanPoint(0, 1)];
      expect(usableQuad(crossed)).assertFalse();
    });

    it('maps the straightened page onto the corners of the crop', 0, () => {
      const quad = [[600, 400], [2400, 400], [2700, 3600], [300, 3600]];
      const hm = homography(2400, 3214, quad);
      const corners = [[0, 0], [2400, 0], [2400, 3214], [0, 3214]];
      corners.forEach((c: number[], i: number) => {
        const p = mapPoint(hm, c[0], c[1]);
        expect(Math.abs(p[0] - quad[i][0]) < 0.01).assertTrue();
        expect(Math.abs(p[1] - quad[i][1]) < 0.01).assertTrue();
      });
    });

    it('turns dark ink black and the paper around it white', 0, () => {
      const w = 40;
      const h = 40;
      const gray = new Uint8Array(w * h).fill(220);
      gray[20 * w + 20] = 40;
      const bw = adaptiveThreshold(gray, w, h);
      expect(bw[20 * w + 20]).assertEqual(0);
      expect(bw[5 * w + 5]).assertEqual(255);
    });

    it('plans the save', 0, () => {
      expect(scanPathLine('School', 'Lab 4 worksheet')).assertEqual('School/Lab 4 worksheet.pdf');
      expect(scanPathLine('', 'Lab 4 a/b')).assertEqual('Lab 4 a b.pdf');
      expect(cleanScanName('   ')).assertEqual('');
      expect(ocrSeconds(4)).assertEqual(20);
      expect(ocrCurrent(1, 4)).assertEqual(2);
      expect(ocrCurrent(4, 4)).assertEqual(4);
      expect(embedAtEnd('# Lab 4\n\nText.\n\n', 'Scan.pdf')).assertEqual('# Lab 4\n\nText.\n\n![[Scan.pdf]]\n');
      expect(embedAtEnd('', 'Scan.pdf')).assertEqual('![[Scan.pdf]]\n');
    });

    it('writes a PDF whose cross-reference finds every object', 0, () => {
      expect(pdfPageSize(1700, 2406).join('x')).assertEqual('595x842.1');
      expect(pdfPageSize(2406, 1700).join('x')).assertEqual('842.1x595');
      const jpeg = new Uint8Array([0xFF, 0xD8, 1, 2, 0xFF, 0xD9]);
      const bytes = scanPdf([new PdfScanPage(jpeg, 1700, 2406), new PdfScanPage(jpeg, 2406, 1700)], 'Lab 4');
      let text = '';
      for (let i = 0; i < bytes.length; i++) {
        text += String.fromCharCode(bytes[i]);
      }
      expect(text.startsWith('%PDF-1.4\n')).assertTrue();
      expect(text.indexOf('/Count 2') > 0).assertTrue();
      expect(text.indexOf('/MediaBox [0 0 842.1 595]') > 0).assertTrue();
      const start = Number(text.substring(text.lastIndexOf('startxref\n') + 10).split('\n')[0]);
      expect(text.substring(start).startsWith('xref\n0 10\n')).assertTrue();
      const lines = text.substring(start).split('\n').slice(3, 12);
      lines.forEach((line: string, i: number) => {
        const offset = Number(line.substring(0, 10));
        expect(text.substring(offset).startsWith((i + 1) + ' 0 obj\n')).assertTrue();
      });
      expect(pdfText('a (b)')).assertEqual('(a \\(b\\))');
      expect(pdfText('م1')).assertEqual('<FEFF06450031>');
    });

    it('places scanned pages in the open notebook', 0, () => {
      // Physics lab has 48 pages, page 48 open (index 47).
      expect(insertIndex('before', 47, 48)).assertEqual(47);
      expect(insertIndex('after', 47, 48)).assertEqual(48);
      expect(insertIndex('end', 0, 48)).assertEqual(48);
      expect(insertIndex('after', 3, 48)).assertEqual(4);
      expect(insertIndex('before', 0, 0)).assertEqual(0);
      expect(insertIndex('after', 0, 0)).assertEqual(0);
      expect(insertedRange('after', 47, 48, 4).join('-')).assertEqual('49-52');
      expect(insertedRange('before', 0, 48, 1).join('-')).assertEqual('1-1');
      expect(insertedRange('end', 10, 48, 2).join('-')).assertEqual('49-50');
    });

    it('lists the notes a scan can be attached to', 0, () => {
      const paths = ['Physics/Lab notes/Lab 4.md', 'Physics', 'Physics/Lab 4.ink', 'Secret.md.age', 'Physics/Lab notes/Lab 4.md', 'Daily.md'];
      const names = ['Lab 4', 'Physics', 'Lab 4', 'Secret', 'Lab 4', 'Daily'];
      const kinds = ['note', 'folder', 'notebook', 'note', 'note', 'note'];
      const locked = [false, false, false, true, false, false];
      const all = noteChoices(paths, names, kinds, locked, '', 10);
      expect(all.map((n: NoteChoice) => n.path).join('|')).assertEqual('Physics/Lab notes/Lab 4.md|Daily.md');
      expect(all[0].folder).assertEqual('Physics/Lab notes');
      expect(all[1].folder).assertEqual('');
      expect(noteChoices(paths, names, kinds, locked, ' LAB', 10).length).assertEqual(1);
      expect(noteChoices(paths, names, kinds, locked, '', 1).length).assertEqual(1);
      expect(folderOfPath('a/b/c.md')).assertEqual('a/b');
      expect(saveProblem('note', 'Lab 4 worksheet', '')).assertEqual('note');
      expect(saveProblem('note', 'Lab 4 worksheet', 'Lab 4.md')).assertEqual('');
      expect(saveProblem('pdf', ' ', '')).assertEqual('name');
      expect(saveProblem('notebook', 'Scan', '')).assertEqual('');
    });

    it('offers recognition for a PDF that looks like a scan', 0, () => {
      expect(scanBarAsks(3, 0, 0, false)).assertTrue();
      expect(scanBarAsks(3, 1, 0, false)).assertFalse();
      expect(scanBarAsks(3, 0, 2, false)).assertFalse();
      expect(scanBarAsks(3, 0, 0, true)).assertFalse();
      expect(scanBarAsks(0, 0, 0, false)).assertFalse();
    });

    it('says how far recognition is', 0, () => {
      const s = new OcrState(1, 4, true, false);
      expect(s.current()).assertEqual(2);
      expect(s.fraction()).assertEqual(0.375);
      expect(s.finished()).assertFalse();
      expect(new OcrState(1, 4, true, true).fraction()).assertEqual(0.25);
      const done = new OcrState(4, 4, false, false);
      expect(done.finished()).assertTrue();
      expect(done.current()).assertEqual(4);
      expect(done.fraction()).assertEqual(1);
      expect(new OcrState(0, 0, false, false).fraction()).assertEqual(0);
      expect(ocrRenderScale(595, 842)).assertEqual(2800 / 842);
      expect(ocrRenderScale(100, 100)).assertEqual(4);
      expect(ocrRenderScale(5000, 5000)).assertEqual(1);
      expect(ocrLanguages('nl-NL').join(',')).assertEqual('nl-NL,en');
      expect(ocrLanguages('en-GB').join(',')).assertEqual('en-GB');
      expect(ocrLanguages('').join(',')).assertEqual('en');
    });

    it('turns recognized words into lines to select and search', 0, () => {
      const words = [
        new OcrWordBox('Lab', new OcrBox(100, 50, 30, 12), 0),
        new OcrWordBox('4:', new OcrBox(140, 50, 20, 12), 0),
        new OcrWordBox('the', new OcrBox(100, 80, 30, 12), 1),
        new OcrWordBox('  ', new OcrBox(0, 0, 1, 1), 1),
        new OcrWordBox('pendulum', new OcrBox(140, 82, 80, 12), 1)
      ];
      const lines = ocrLines(words);
      expect(lines.length).assertEqual(2);
      expect(lines[0].text).assertEqual('Lab 4:');
      expect(lines[1].text).assertEqual('the pendulum');
      lines.forEach((l: OcrLine) => expect(l.boxes.length).assertEqual(l.text.length));
      // The space is the gap between the words.
      expect(lines[0].boxes[3].x).assertEqual(130);
      expect(lines[0].boxes[3].width).assertEqual(10);
      expect(lines[0].boxes[1].x).assertEqual(110);
      expect(lines[1].boxes[4].y).assertEqual(82);
      // Right to left: the first letter is at the right edge, the next word to the left.
      expect(isRtlWord('مرحبا')).assertTrue();
      expect(isRtlWord('4 Lab')).assertFalse();
      const ar = ocrLines([new OcrWordBox('اب', new OcrBox(200, 10, 20, 10), 0), new OcrWordBox('ج', new OcrBox(170, 10, 10, 10), 0)]);
      expect(ar[0].text).assertEqual('اب ج');
      expect(ar[0].boxes[0].x).assertEqual(210);
      expect(ar[0].boxes[1].x).assertEqual(200);
      expect(ar[0].boxes[2].x).assertEqual(180);
      expect(ar[0].boxes[2].width).assertEqual(20);
      expect(ar[0].boxes[3].x).assertEqual(170);
    });
  });
}
