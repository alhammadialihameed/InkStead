// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  adaptiveThreshold,
  cleanScanName,
  cropSize,
  deletePage,
  embedAtEnd,
  fitSize,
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
  });
}
