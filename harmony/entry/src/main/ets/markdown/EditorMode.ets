// SPDX-License-Identifier: GPL-3.0-or-later

import { LineEdit } from './MdRuns';

// The Simple and Advanced editors of #184 (owner decision 10A). Both edit the same plain
// Markdown file; the mode is only how the editor shows it. Pure code, so it is unit tested.

/** Simple: like a notes app, no marks, worded buttons (the default). Advanced: today's editor. */
export type MdEditorMode = 'simple' | 'advanced';

export function editorModeOf(value: string): MdEditorMode | undefined {
  return value === 'simple' || value === 'advanced' ? value as MdEditorMode : undefined;
}

/**
 * Which editor a note opens in: its own choice if it has one, else the device default, else
 * Simple. Both are preferences on this device, keyed by the note's library path; read gives ''
 * for a missing key, and write with '' removes it.
 */
export class EditorModeStore {
  static readonly KEY_DEFAULT: string = 'md.editorMode';
  static readonly KEY_NOTE: string = 'md.editorMode.';

  private read: (key: string) => string;
  private write: (key: string, value: string) => void;

  constructor(read: (key: string) => string, write: (key: string, value: string) => void) {
    this.read = read;
    this.write = write;
  }

  /** The device default from More › Editor with "Use for every note", or Settings › Markdown. */
  deviceDefault(): MdEditorMode {
    return editorModeOf(this.read(EditorModeStore.KEY_DEFAULT)) ?? 'simple';
  }

  setDeviceDefault(mode: MdEditorMode): void {
    this.write(EditorModeStore.KEY_DEFAULT, mode);
  }

  /** This note's own choice, undefined when it follows the device default. */
  override(path: string): MdEditorMode | undefined {
    return editorModeOf(this.read(EditorModeStore.KEY_NOTE + path));
  }

  /** The mode a note opens in. */
  openMode(path: string): MdEditorMode {
    return this.override(path) ?? this.deviceDefault();
  }

  /**
   * The choice from the mode sheet. With "Use for every note" on it becomes the device default
   * and this note follows it again; with it off it holds for this note only.
   */
  choose(mode: MdEditorMode, path: string, forEveryNote: boolean): void {
    if (forEveryNote) {
      this.setDeviceDefault(mode);
      this.write(EditorModeStore.KEY_NOTE + path, '');
    } else {
      this.write(EditorModeStore.KEY_NOTE + path, mode);
    }
  }

  /** Settings › Markdown › Restore defaults: Simple again; notes switched on their own keep theirs. */
  restoreDefault(): void {
    this.write(EditorModeStore.KEY_DEFAULT, '');
  }
}

/** The text styles of the Aa button in Simple, as the heading control of the full bar offers them. */
export type SimpleTextStyle = 'title' | 'heading' | 'subheading' | 'body' | 'quote';

export const SIMPLE_TEXT_STYLES: SimpleTextStyle[] = ['title', 'heading', 'subheading', 'body', 'quote'];

function prefixOf(style: SimpleTextStyle): string {
  switch (style) {
    case 'title':
      return '# ';
    case 'heading':
      return '## ';
    case 'subheading':
      return '### ';
    case 'quote':
      return '> ';
    default:
      return '';
  }
}

const STYLE_MARK: RegExp = /^(#{1,6} |> )/;

/** The style of a line. */
export function textStyleOfLine(line: string): SimpleTextStyle {
  const m = STYLE_MARK.exec(line);
  if (m === null) {
    return 'body';
  }
  switch (m[0]) {
    case '> ':
      return 'quote';
    case '# ':
      return 'title';
    case '## ':
      return 'heading';
    default:
      return 'subheading';
  }
}

/** The style of the line with the caret. */
export function currentTextStyle(text: string, caret: number): SimpleTextStyle {
  const c = Math.max(0, Math.min(caret, text.length));
  const start = text.lastIndexOf('\n', c - 1) + 1;
  let end = text.indexOf('\n', c);
  if (end < 0) {
    end = text.length;
  }
  return textStyleOfLine(text.substring(start, end));
}

/** Sets the caret's line to [style], in place of the heading or quote marker it had. */
export function applyTextStyle(text: string, caret: number, style: SimpleTextStyle): LineEdit {
  const c = Math.max(0, Math.min(caret, text.length));
  const start = text.lastIndexOf('\n', c - 1) + 1;
  let end = text.indexOf('\n', c);
  if (end < 0) {
    end = text.length;
  }
  const line = text.substring(start, end);
  const m = STYLE_MARK.exec(line);
  const old = m === null ? 0 : m[0].length;
  const insert = prefixOf(style) + line.substring(old);
  const shift = insert.length - line.length;
  return new LineEdit(start, line.length, insert, Math.max(start, c + shift));
}
