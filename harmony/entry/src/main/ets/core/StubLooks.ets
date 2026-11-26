// SPDX-License-Identifier: GPL-3.0-or-later

import { BuiltinCover, LibraryItem } from 'libinkstead_ohos.so';
import { StubNode, StubTree } from './StubTree';

// M9 in the in-memory stub: folder colors and symbols, notebook covers and pins, with the same
// names and checks as the core (core/crates/inkstead-core/src/looks.rs). The stub draws no
// pictures: built-in covers and first pages come back empty, so the app shows their colors.

export const STUB_FOLDER_COLORS: string[] =
  ['red', 'orange', 'yellow', 'green', 'teal', 'blue', 'purple', 'pink', 'brown', 'gray'];

export const STUB_FOLDER_SYMBOLS: string[] =
  ['star', 'heart', 'book', 'briefcase', 'school', 'science', 'lightbulb', 'music', 'home', 'globe', 'calendar',
    'pencil'];

const MAX_COVER_IMAGE = 8 * 1024 * 1024;

function cover(id: string, name: string, color: string): BuiltinCover {
  const c: BuiltinCover = { id: id, name: name, color: color };
  return c;
}

const STUB_COVERS: BuiltinCover[] = [
  // ink-content-begin: the built-in cover art colors (stub of the core's covers)
  cover('navy-linen', 'Navy linen', '#1F3A5F'),
  cover('forest-linen', 'Forest linen', '#2F5D46'),
  cover('coral-dots', 'Coral dots', '#E06A55'),
  cover('sand-dots', 'Sand dots', '#D8C3A0'),
  cover('ocean-stripes', 'Ocean stripes', '#2A6FA8'),
  cover('plum-stripes', 'Plum stripes', '#6B3F69'),
  cover('slate-grid', 'Slate grid', '#4A5560'),
  cover('teal-waves', 'Teal waves', '#2C8C88'),
  cover('amber-sun', 'Amber sun', '#E3A33B'),
  cover('mint-blocks', 'Mint blocks', '#8CC7AE'),
  cover('ink-marble', 'Ink marble', '#22252B'),
  cover('kraft', 'Kraft', '#B88A5A')
  // ink-content-end
];

export function stubBuiltinCovers(): BuiltinCover[] {
  return STUB_COVERS.map((c: BuiltinCover) => cover(c.id, c.name, c.color));
}

/** The stub has no renderer: always empty, like an unknown id in the core. */
export function stubBuiltinCoverPng(id: string, widthPx: number): Uint8Array {
  return new Uint8Array(0);
}

function invalid(message: string): Error {
  return new Error(`invalid argument: ${message}`);
}

function validCover(value: string): boolean {
  if (value === 'page') {
    return true;
  }
  if (value.startsWith('builtin:')) {
    const id = value.substring('builtin:'.length);
    return STUB_COVERS.some((c: BuiltinCover) => c.id === id);
  }
  return false;
}

/** 'png', 'jpg' or 'webp' from the first bytes, '' when it is none of them. */
export function sniffImageExt(bytes: Uint8Array): string {
  if (bytes.length >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) {
    return 'png';
  }
  if (bytes.length >= 3 && bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) {
    return 'jpg';
  }
  if (bytes.length >= 12 && bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
    bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
    return 'webp';
  }
  return '';
}

/** The looks of the stub library's items; the values live on the tree's nodes. */
export class StubLooks {
  private tree: StubTree;
  private nextPin: number = 1;
  private nextImage: number = 1;

  constructor(tree: StubTree) {
    this.tree = tree;
  }

  setFolderColor(path: string, color: string | null): LibraryItem {
    const node = this.ofKind(path, 'folder', 'a folder');
    const value = color === null ? '' : color.trim();
    if (value.length > 0 && STUB_FOLDER_COLORS.indexOf(value) < 0) {
      throw invalid(`"${value}" is not a folder color`);
    }
    node.color = value;
    return this.tree.toItem(node);
  }

  setFolderSymbol(path: string, symbol: string | null): LibraryItem {
    const node = this.ofKind(path, 'folder', 'a folder');
    const value = symbol === null ? '' : symbol.trim();
    if (value.length > 0 && STUB_FOLDER_SYMBOLS.indexOf(value) < 0) {
      throw invalid(`"${value}" is not a folder symbol`);
    }
    node.symbol = value;
    return this.tree.toItem(node);
  }

  setPinned(path: string, pinned: boolean): LibraryItem {
    if (path.length === 0) {
      throw invalid('the library can\'t be pinned');
    }
    const node = this.tree.get(path);
    if ((node.pinnedAt > 0) !== pinned) {
      node.pinnedAt = pinned ? this.nextPin++ : 0;
    }
    return this.tree.toItem(node);
  }

  /** The pinned items, in the order they were pinned (trashed items are not in the tree). */
  pinnedItems(): LibraryItem[] {
    return this.tree.under('')
      .filter((n: StubNode) => n.pinnedAt > 0)
      .sort((a: StubNode, b: StubNode) => a.pinnedAt - b.pinnedAt)
      .map((n: StubNode) => this.tree.toItem(n));
  }

  setNotebookCover(path: string, value: string | null): LibraryItem {
    const node = this.coverTarget(path);
    const v = value === null ? '' : value.trim();
    if (v.length > 0 && !validCover(v)) {
      throw invalid(`"${v}" is not a cover`);
    }
    node.cover = v;
    node.coverBytes = null;
    return this.tree.toItem(node);
  }

  setNotebookCoverImage(path: string, bytes: Uint8Array, ext: string): LibraryItem {
    const node = this.coverTarget(path);
    let e = ext.replace(/^\./, '').toLowerCase();
    if (e === '') {
      e = sniffImageExt(bytes);
    } else if (e === 'jpeg') {
      e = 'jpg';
    }
    if (e !== 'png' && e !== 'jpg' && e !== 'webp') {
      throw invalid(`a cover is a PNG, JPEG or WebP picture, not "${e}"`);
    }
    if (bytes.length === 0 || bytes.length > MAX_COVER_IMAGE) {
      throw invalid(`a cover picture must be 1 byte to ${MAX_COVER_IMAGE} bytes`);
    }
    node.cover = `image:assets/stub-${this.nextImage++}.${e}`;
    node.coverBytes = bytes.slice();
    return this.tree.toItem(node);
  }

  /** The stored picture for a picture cover; null otherwise (the stub draws no pages or covers). */
  notebookCover(path: string, widthPx: number): Uint8Array | null {
    if (!this.tree.has(path) || path.length === 0) {
      return null;
    }
    const node = this.tree.get(path);
    if (node.kind !== 'notebook' || node.encrypted || node.coverBytes === null) {
      return null;
    }
    return node.coverBytes.slice();
  }

  private ofKind(path: string, kind: string, what: string): StubNode {
    const node = this.tree.get(path);
    if (node.kind !== kind) {
      throw invalid(`${path} is not ${what}`);
    }
    return node;
  }

  private coverTarget(path: string): StubNode {
    const node = this.ofKind(path, 'notebook', 'a notebook');
    if (node.encrypted) {
      throw invalid('an encrypted notebook keeps its plain cover');
    }
    return node;
  }
}
