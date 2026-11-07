// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Rect, SourceHit } from 'libinkstead_ohos.so';
import {
  boxOnPage,
  isPicture,
  NotebookPlaces,
  PagePicture,
  pageOrder,
  picturesInSvg,
  picturesToRead,
  placeHits,
  unreadPictures
} from '../main/ets/search/NotebookPictures';
import { queueNotebook, QueueNotebook, queueOrder, queueWaiting } from '../main/ets/search/HandwritingQueueRules';
import { HitTarget, targetOf } from '../main/ets/search/SearchModel';
import { picturesReadAtSave } from '../main/ets/scan/ScanModel';

function svg(groups: string): string {
  return '<svg xmlns="http://www.w3.org/2000/svg" width="595.28pt" height="841.89pt" viewBox="0 0 595.28 841.89">\n' +
    '<rect width="595.28" height="841.89" fill="#FFFFFF"/>\n' + groups + '\n</svg>';
}

function image(src: string, rotate: boolean = false): string {
  return `<g data-id="o-1"${rotate ? ' transform="rotate(90 297.64 420.95)"' : ''}><image href="${src}" x="0" y="63.71" ` +
    'width="595.28" height="714.47" preserveAspectRatio="xMidYMid meet"/></g>';
}

function pic(pageId: string, page: number, src: string): PagePicture {
  return new PagePicture(pageId, page, src, 0, 0, 10, 10, false);
}

function rect(r: Rect | undefined): string {
  return r === undefined ? 'none' : `${r.x},${r.y},${r.width},${r.height}`;
}

function scanHit(path: string, target: string, boxes: Rect[]): SourceHit {
  const h: SourceHit = {
    path: path, title: 'Lab', kind: 'notebook', source: 'scan', snippet: 'pendulum', line: 0, target: target,
    boxes: boxes, likely: false
  };
  return h;
}

function paths(list: QueueNotebook[]): string {
  return list.map((b: QueueNotebook) => b.path).join(',');
}

/**
 * Scanned notebook pages read for search: which pictures still wait, the pages they are on, and
 * where a hit's words sit on the page it opens.
 */
export default function scanReadTest() {
  describe('ScanRead', () => {
    it('picturesWithoutTheirTextWait', 0, () => {
      const names = ['a.jpg', 'a.jpg.ocr.json', 'b.JPG', 'c.png', 'd.svg', 'e.inkj', 'f.webp.ocr.json'];
      expect(unreadPictures(names).join(',')).assertEqual('assets/b.JPG,assets/c.png');
      expect(isPicture('assets/scan.jpeg')).assertTrue();
      expect(isPicture('assets/sticker.svg')).assertFalse();
      expect(isPicture('assets/sub/x.jpg')).assertFalse();
    });

    it('pagesComeInBookOrderWithoutDeletedOnes', 0, () => {
      const book = '{"pages":[{"id":"p-b","order":"a1"},{"id":"p-x","order":"a0","deletedAt":17},{"id":"p-a","order":"a0"}]}';
      expect(pageOrder(book).join(',')).assertEqual('p-a,p-b');
    });

    it('theSvgPreviewSaysWhereEachPictureIs', 0, () => {
      const found = picturesInSvg(svg(image('assets/a.jpg') + image('assets/t.jpg', true) + image('assets/s.svg')), 'p-a', 2);
      expect(found.length).assertEqual(2);
      expect(found[0].src).assertEqual('assets/a.jpg');
      expect(found[0].page).assertEqual(2);
      expect(found[0].y).assertEqual(63.71);
      expect(found[0].turned).assertFalse();
      expect(found[1].turned).assertTrue();
    });

    it('eachUnreadPictureIsReadOnceAndCountsItsPage', 0, () => {
      const all = [pic('p-c', 2, 'assets/c.jpg'), pic('p-a', 0, 'assets/a.jpg'), pic('p-a', 0, 'assets/a2.jpg'),
        pic('p-b', 1, 'assets/a.jpg'), pic('p-d', 3, 'assets/done.jpg')];
      const todo = picturesToRead(all, ['assets/a.jpg', 'assets/a2.jpg', 'assets/c.jpg', 'assets/cover.jpg']);
      expect(todo.pictures.map((p: PagePicture) => p.src).join(',')).assertEqual('assets/a.jpg,assets/a2.jpg,assets/c.jpg');
      expect(todo.pages()).assertEqual(2);
      expect(picturesToRead(all, []).pages()).assertEqual(0);
    });

    it('aWordOnThePictureIsBoxedOnThePage', 0, () => {
      // A 1000 by 1200 px scan in a 500 by 800 pt box: half size, 100 pt down to centre it.
      const p = new PagePicture('p-a', 0, 'assets/a.jpg', 50, 0, 500, 800, false);
      const box: Rect = { x: 200, y: 100, width: 100, height: 20 };
      expect(rect(boxOnPage(box, p, 1000, 1200))).assertEqual('150,150,50,10');
      expect(rect(boxOnPage(box, new PagePicture('p-a', 0, 'assets/a.jpg', 50, 0, 500, 800, true), 1000, 1200))).assertEqual('none');
    });

    it('aScanHitOpensThePageItsPictureIsOn', 0, () => {
      const places = new Map<string, PagePicture>();
      places.set('assets/a.jpg', new PagePicture('p-b', 1, 'assets/a.jpg', 0, 0, 500, 600, false));
      const hits = [scanHit('Lab.ink', 'assets/a.jpg', [{ x: 100, y: 100, width: 200, height: 50 }]), scanHit('Lab.ink', 'assets/gone.jpg', [])];
      const placed = placeHits(hits, (path: string): NotebookPlaces | undefined =>
        path === 'Lab.ink' ? new NotebookPlaces(places, (src: string) => [1000, 1200]) : undefined);
      expect(placed[0].pageId).assertEqual('p-b');
      expect(placed[0].page).assertEqual(1);
      expect(rect(placed[0].boxes[0])).assertEqual('50,50,100,25');
      expect(placed[1].pageId).assertUndefined();
      // It opens that page with the words marked.
      const t: HitTarget = targetOf(placed[0]);
      expect(t.jump?.pageId).assertEqual('p-b');
      expect(t.jump?.boxes.length).assertEqual(1);
    });

    it('onlyNotebooksWithWorkAreVisited', 0, () => {
      const a = queueNotebook('A.ink', 'a', 1, false);
      const b = queueNotebook('B.ink', 'b', 2, false);
      const locked = queueNotebook('L.ink', 'l', 3, true);
      const all = [a, b, locked];
      expect(paths(queueWaiting(all, false, ['B.ink', 'L.ink']))).assertEqual('B.ink,L.ink');
      expect(paths(queueWaiting(all, true, []))).assertEqual('A.ink,B.ink,L.ink');
      expect(paths(queueWaiting(all, false, []))).assertEqual('L.ink');
      // A locked notebook is never read, whatever waits in it.
      expect(paths(queueOrder(queueWaiting(all, false, ['B.ink', 'L.ink']), []))).assertEqual('B.ink');
    });

    it('notebookPagesAreReadAtSaveWhenRecognizeTextIsOn', 0, () => {
      expect(picturesReadAtSave('notebook', true, true, 3)).assertEqual(3);
      expect(picturesReadAtSave('notebook', false, true, 3)).assertEqual(0);
      expect(picturesReadAtSave('notebook', true, false, 3)).assertEqual(0);
      expect(picturesReadAtSave('pdf', true, true, 3)).assertEqual(0);
    });
  });
}
