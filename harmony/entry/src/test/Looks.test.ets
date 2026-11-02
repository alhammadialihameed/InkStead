// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { BuiltinCover, ItemKind, LibraryItem } from 'libinkstead_ohos.so';
import {
  builtinCoverColor,
  builtinCoverIdOf,
  builtinCoverValue,
  coverChoiceOf,
  coverKey,
  coverStringName,
  fitWithin,
  folderColorHex,
  looksMenuFor,
  PALETTE_NAMES,
  showsCover,
  smallIconTint,
  SYMBOL_NAMES,
  symbolGlyphName,
  withAlpha
} from '../main/ets/looks/LooksModel';
import { normItem } from '../main/ets/core/LibraryApi';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  sniffImageExt,
  STUB_FOLDER_COLORS,
  STUB_FOLDER_SYMBOLS,
  stubBuiltinCoverPng,
  stubBuiltinCovers
} from '../main/ets/core/StubLooks';

function item(kind: ItemKind, color: string | undefined, cover: string | undefined): LibraryItem {
  const i: LibraryItem = {
    path: 'x', name: 'x', kind: kind, parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0,
    color: color, cover: cover
  };
  return i;
}

function threw(f: () => void): string {
  try {
    f();
  } catch (e) {
    return (e as Error).message;
  }
  return '';
}

export default function looksTest() {
  describe('LooksModel', () => {
    it('mapsPaletteNamesToColors', 0, () => {
      expect(folderColorHex('red', false)).assertEqual('#D62828');
      expect(folderColorHex('red', true)).assertEqual('#F06A6A');
      expect(folderColorHex('teal', false)).assertEqual('#14968C');
      expect(folderColorHex('gray', true)).assertEqual('#A0A0A0');
      expect(folderColorHex('chartreuse', false)).assertUndefined();
      expect(folderColorHex(undefined, false)).assertUndefined();
      expect(folderColorHex(null, true)).assertUndefined();
      expect(PALETTE_NAMES.length).assertEqual(10);
      PALETTE_NAMES.forEach((n: string) => {
        expect(folderColorHex(n, false) !== undefined).assertTrue();
        expect(folderColorHex(n, true) !== undefined).assertTrue();
      });
    });

    it('tintsWithAlpha', 0, () => {
      expect(withAlpha('#D62828', 0.15)).assertEqual('#26D62828');
      expect(withAlpha('#1f5fbf', 1)).assertEqual('#FF1F5FBF');
      expect(withAlpha('#123456', 0)).assertEqual('#00123456');
      expect(withAlpha('red', 0.5)).assertEqual('red');
    });

    it('mapsSymbolNamesToSystemSymbols', 0, () => {
      expect(SYMBOL_NAMES.length).assertEqual(12);
      SYMBOL_NAMES.forEach((n: string) => expect(symbolGlyphName(n).length > 0).assertTrue());
      expect(symbolGlyphName('star')).assertEqual('star_fill');
      expect(symbolGlyphName('home')).assertEqual('house_fill');
      expect(symbolGlyphName('school')).assertEqual('graduationcap_fill');
      expect(symbolGlyphName('rocket')).assertEqual('');
      expect(symbolGlyphName(undefined)).assertEqual('');
    });

    it('readsCoverValues', 0, () => {
      expect(coverChoiceOf(undefined)).assertEqual('plain');
      expect(coverChoiceOf('')).assertEqual('plain');
      expect(coverChoiceOf('page')).assertEqual('page');
      expect(coverChoiceOf('builtin:kraft')).assertEqual('builtin');
      expect(coverChoiceOf('image:assets/ab12.jpg')).assertEqual('image');
      expect(coverChoiceOf('something')).assertEqual('plain');
      expect(builtinCoverIdOf('builtin:navy-linen')).assertEqual('navy-linen');
      expect(builtinCoverIdOf('page')).assertEqual('');
      expect(builtinCoverValue('kraft')).assertEqual('builtin:kraft');
      expect(coverStringName('navy-linen')).assertEqual('looks_cover_navy_linen');
    });

    it('drawsCoversOnlyOnOpenNotebooks', 0, () => {
      expect(showsCover(item('notebook', undefined, 'page'))).assertTrue();
      expect(showsCover(item('notebook', undefined, undefined))).assertFalse();
      expect(showsCover(item('folder', undefined, 'page'))).assertFalse();
      const locked = item('notebook', undefined, 'builtin:kraft');
      locked.encrypted = true;
      expect(showsCover(locked)).assertFalse();
    });

    it('keysTheCoverCache', 0, () => {
      expect(coverKey('A.ink', 'page', 5, 480)).assertEqual('A.ink|page|5|480');
      expect(coverKey('A.ink', undefined, 5, 480)).assertEqual('A.ink||5|480');
      expect(coverKey('A.ink', 'page', 5, 480) !== coverKey('A.ink', 'builtin:kraft', 5, 480)).assertTrue();
      expect(coverKey('A.ink', 'page', 5, 480) !== coverKey('A.ink', 'page', 6, 480)).assertTrue();
    });

    it('tintsSmallIcons', 0, () => {
      const covers: BuiltinCover[] = [{ id: 'kraft', name: 'Kraft', color: '#B88A5A' }];
      expect(smallIconTint(item('folder', 'blue', undefined), covers, false)).assertEqual('#1F5FBF');
      expect(smallIconTint(item('folder', undefined, undefined), covers, false)).assertUndefined();
      expect(smallIconTint(item('notebook', undefined, 'builtin:kraft'), covers, true)).assertEqual('#B88A5A');
      expect(smallIconTint(item('notebook', undefined, 'page'), covers, false)).assertUndefined();
      expect(smallIconTint(item('note', 'red', undefined), covers, false)).assertUndefined();
      expect(builtinCoverColor(covers, 'nope')).assertEqual('');
    });

    it('fitsPicturesWithin', 0, () => {
      const big = fitWithin(4000, 3000, 1200);
      expect(big.width).assertEqual(1200);
      expect(big.height).assertEqual(900);
      const tall = fitWithin(1000, 2400, 1200);
      expect(tall.width).assertEqual(500);
      expect(tall.height).assertEqual(1200);
      const small = fitWithin(800, 600, 1200);
      expect(small.width).assertEqual(800);
      expect(small.height).assertEqual(600);
    });

    it('buildsTheItemMenu', 0, () => {
      const folder = item('folder', undefined, undefined);
      expect(looksMenuFor(folder).pinLabel).assertEqual('pin');
      expect(looksMenuFor(folder).colorAndSymbol).assertTrue();
      expect(looksMenuFor(folder).cover).assertFalse();
      const book = item('notebook', undefined, undefined);
      book.pinned = true;
      expect(looksMenuFor(book).pinLabel).assertEqual('unpin');
      expect(looksMenuFor(book).cover).assertTrue();
      book.encrypted = true;
      expect(looksMenuFor(book).cover).assertFalse();
      expect(looksMenuFor(item('note', undefined, undefined)).colorAndSymbol).assertFalse();
    });

    it('normalizesLooks', 0, () => {
      const raw: LibraryItem = {
        path: 'F', name: 'F', kind: 'folder', parent: '', modifiedMs: 1, createdMs: 1, size: 0, childCount: 0,
        color: 'red', symbol: null, cover: null, pinned: true
      };
      const n = normItem(raw);
      expect(n.color).assertEqual('red');
      expect(n.symbol).assertUndefined();
      expect(n.cover).assertUndefined();
      expect(n.pinned).assertTrue();
      const bare: LibraryItem = {
        path: 'G', name: 'G', kind: 'folder', parent: '', modifiedMs: 1, createdMs: 1, size: 0, childCount: 0
      };
      expect(normItem(bare).pinned).assertFalse();
    });
  });

  describe('StubLooks', () => {
    it('matchesTheModel', 0, () => {
      expect(STUB_FOLDER_COLORS.join(',')).assertEqual(PALETTE_NAMES.join(','));
      expect(STUB_FOLDER_SYMBOLS.join(',')).assertEqual(SYMBOL_NAMES.join(','));
      expect(stubBuiltinCovers().length).assertEqual(12);
      expect(stubBuiltinCovers()[0].id).assertEqual('navy-linen');
      expect(stubBuiltinCoverPng('kraft', 240).length).assertEqual(0);
    });

    it('setsFolderColorsAndSymbols', 0, () => {
      const lib = new StubLibrary();
      const folder = lib.createFolder('', 'School');
      expect(lib.setFolderColor(folder.path, 'green').color).assertEqual('green');
      expect(lib.setFolderSymbol(folder.path, 'school').symbol).assertEqual('school');
      expect(lib.item(folder.path).color).assertEqual('green');
      expect(lib.setFolderColor(folder.path, null).color).assertUndefined();
      expect(threw(() => lib.setFolderColor(folder.path, 'chartreuse')).length > 0).assertTrue();
      expect(threw(() => lib.setFolderSymbol(folder.path, 'rocket')).length > 0).assertTrue();
      const note = lib.createNote('', 'Plain');
      expect(threw(() => lib.setFolderColor(note.path, 'red')).length > 0).assertTrue();
      // The color follows a rename.
      const renamed = lib.renameItem(folder.path, 'College');
      expect(renamed.symbol).assertEqual('school');
    });

    it('ordersPinnedItems', 0, () => {
      const lib = new StubLibrary();
      const a = lib.createNote('', 'Alpha');
      const b = lib.createNote('', 'Bravo');
      const c = lib.createFolder('', 'Charlie');
      lib.setPinned(b.path, true);
      lib.setPinned(c.path, true);
      lib.setPinned(a.path, true);
      // Pinning a pinned item keeps its place.
      lib.setPinned(b.path, true);
      expect(lib.pinnedItems().map((i: LibraryItem) => i.name).join(',')).assertEqual('Bravo,Charlie,Alpha');
      lib.setPinned(c.path, false);
      expect(lib.pinnedItems().map((i: LibraryItem) => i.name).join(',')).assertEqual('Bravo,Alpha');
      // A trashed item is not pinned on the home screen.
      lib.trashItem(a.path);
      expect(lib.pinnedItems().map((i: LibraryItem) => i.name).join(',')).assertEqual('Bravo');
      expect(threw(() => lib.setPinned('', true)).length > 0).assertTrue();
    });

    it('listsPinnedItemsFirst', 0, () => {
      const lib = new StubLibrary();
      lib.createFolder('', 'Folder');
      lib.createNote('', 'Apple');
      lib.createNote('', 'Zebra');
      lib.setPinned('Zebra.md', true);
      const names = lib.listFolder('', { field: 'name', ascending: true, foldersFirst: true })
        .map((i: LibraryItem) => i.name);
      expect(names.join(',')).assertEqual('Zebra,Folder,Apple');
      expect(lib.item('Zebra.md').pinned).assertTrue();
      expect(lib.item('Apple.md').pinned).assertFalse();
    });

    it('setsNotebookCovers', 0, () => {
      const lib = new StubLibrary();
      const book = lib.createNotebookIn('', 'Lectures');
      expect(lib.notebookCover(book.path, 480)).assertNull();
      expect(lib.setNotebookCover(book.path, 'page').cover).assertEqual('page');
      expect(lib.setNotebookCover(book.path, 'builtin:kraft').cover).assertEqual('builtin:kraft');
      expect(threw(() => lib.setNotebookCover(book.path, 'builtin:nope')).length > 0).assertTrue();
      expect(lib.setNotebookCover(book.path, null).cover).assertUndefined();
      const jpeg = new Uint8Array([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
      const pictured = lib.setNotebookCoverImage(book.path, jpeg, '');
      expect(coverChoiceOf(pictured.cover)).assertEqual('image');
      expect((pictured.cover ?? '').endsWith('.jpg')).assertTrue();
      expect(lib.notebookCover(book.path, 480)?.length).assertEqual(7);
      expect(threw(() => lib.setNotebookCoverImage(book.path, new Uint8Array([1, 2, 3]), '')).length > 0).assertTrue();
      expect(threw(() => lib.setNotebookCoverImage(book.path, new Uint8Array(0), 'png')).length > 0).assertTrue();
      const folder = lib.createFolder('', 'Folder');
      expect(threw(() => lib.setNotebookCover(folder.path, 'page')).length > 0).assertTrue();
    });

    it('sniffsPictureTypes', 0, () => {
      expect(sniffImageExt(new Uint8Array([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))).assertEqual('png');
      expect(sniffImageExt(new Uint8Array([0xFF, 0xD8, 0xFF]))).assertEqual('jpg');
      expect(sniffImageExt(new Uint8Array([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50])))
        .assertEqual('webp');
      expect(sniffImageExt(new Uint8Array([1, 2, 3]))).assertEqual('');
    });
  });
}
