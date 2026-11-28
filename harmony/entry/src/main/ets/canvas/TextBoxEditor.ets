// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { firstStrongIsRtl } from '../common/Format';
import { markdownSpans } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { activeRangeAt, LineEdit, RunStyle, styleRuns, togglePrefix, wrapSelection } from '../markdown/MdRuns';
import { CanvasObject } from './CanvasApi';
import { cellAfterTableOp, parseJson, TableCol, TableModel, tableOf, TableRow, textStyleOf } from './CanvasObjects';
import { CanvasSession } from './CanvasSession';
import { aiTextMenu } from '../ai/AiTextMenu';
import { SelectionTool } from '../selection/SelectionText';
import { SelectionTextMenu } from '../selection/SelectionTools';
import { SelectionTools } from 'libinkstead_ohos.so';
import { inkSheet } from '../design/SheetStyle';
import { FontOption, fontStylePatch, normalizedFont, optionFor, previewWords } from '../fonts/FontChoices';
import { fontMenuOptions, inkFontsOf, MoreFontsSheet } from '../fonts/FontSheets';
import { fontFamilyFor } from './CanvasRenderer';
import { InkButton, InkButtonVariant, InkFont, InkFontMenu, InkFormatTool } from 'inkdesign';

/** Restyle this long after the last keystroke. */
const RESTYLE_MS = 250;

/**
 * Edits a text box or one table cell in place (PAG-15, PAG-16): a RichEditor over the box with
 * the Markdown source styled like the note editor, and a small bar for bold, italic, lists and
 * headings. Every keystroke goes to the core as one edit, which merges per character (Q-PAG-5).
 * Tables get the table bar: next cell, rows and columns, and copying as Markdown or TSV.
 * A text box's bar starts with its font (UI-27, f2-m12 "Text box: font"): System, Monospace,
 * Handwriting, the fonts this library keeps and More fonts…; the pick goes into the box's style
 * as one undo step and the open box shows it.
 */
@Component
export struct TextBoxEditor {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  session: CanvasSession = new CanvasSession();
  @Prop objectId: string = '';
  /** "row:col" of the table cell, '' for a text box. */
  @Prop @Watch('load') cell: string = '';
  /** The box on screen, in vp. */
  @Prop boxX: number = 0;
  @Prop boxY: number = 0;
  @Prop boxW: number = 240;
  @Prop viewW: number = 400;
  onDone: () => void = () => {
  };
  onCell: (cell: string) => void = () => {
  };
  onToast: (message: ResourceStr) => void = () => {
  };
  /** What the core offers for text selected in this box (UI-28: InkLibrary.selectionTools). */
  toolsFor: (text: string) => SelectionTools | undefined = () => undefined;
  /** Look up, Translate or Search the web from the text menu (UI-28); the editor shows it. */
  onSelectionTool: (tool: SelectionTool, text: string) => void = () => {
  };

  @State private isTable: boolean = false;
  /** A text box (not a table, a cell or a sticky note): it has a font in its style. */
  @State private isText: boolean = false;
  /** The box's `font` style: a built-in name or a kept font's catalog id. */
  @State private boxFont: string = 'system';
  @State private fontRows: FontOption[] = [];
  @State private moreFonts: boolean = false;
  private rich: RichEditorStyledStringController = new RichEditorStyledStringController();
  private richReady: boolean = false;
  private text: string = '';
  private applying: boolean = false;
  private restyleTimer: number = -1;
  private fontSize: number = 14;
  /** The text menu: the system's, with Look up, Translate and Search the web (UI-28). */
  private textMenu: EditMenuOptions = aiTextMenu();

  aboutToAppear(): void {
    this.textMenu = new SelectionTextMenu((text: string) => this.toolsFor(text), () => this.selectedText(),
      (start: number, end: number) => this.textIn(start, end),
      (tool: SelectionTool, text: string) => this.onSelectionTool(tool, text)).options();
    this.load();
    if (this.isText) {
      this.fontRows = fontMenuOptions(getContext(this), this.getUIContext());
    }
  }

  aboutToDisappear(): void {
    clearTimeout(this.restyleTimer);
  }

  load(): void {
    const o = this.object();
    this.isTable = o !== undefined && o.kind === 'table';
    this.isText = o !== undefined && o.kind === 'text' && this.cell.length === 0;
    if (o !== undefined && o.kind === 'text') {
      const style = textStyleOf(parseJson(o.json));
      this.fontSize = style.size;
      this.boxFont = style.font;
    }
    this.text = this.session.objectText(this.objectId, this.cellOrUndefined());
    this.restyle(this.text.length);
  }

  build() {
    Column({ space: Spacing.s1 }) {
      this.formatBar()
      RichEditor({ controller: this.rich })
        .editMenuOptions(this.textMenu)
        .width('100%')
        .constraintSize({ minHeight: 44, maxHeight: 280 })
        .padding(Spacing.s2)
        .backgroundColor(this.c().surface)
        .borderRadius(Radius.s)
        .border({ width: 1, color: this.c().accent })
        .caretColor(this.c().accent)
        .selectedBackgroundColor(this.c().accentContainer)
        .placeholder($r('app.string.text_box_placeholder'), { fontColor: this.c().onSurfaceMuted })
        .enableDataDetector(false)
        .defaultFocus(true)
        .onReady(() => {
          this.rich.onContentChanged({
            onWillChange: (value: StyledStringChangeValue) => this.onWillChange(value),
            onDidChange: () => this.onDidChange()
          });
          this.richReady = true;
          this.restyle(this.text.length);
        })
        .id('textBoxEditor')
      if (this.isTable) {
        this.tableBar()
      }
    }
    .width(Math.max(240, Math.min(this.boxW + 16, this.viewW - 2 * Spacing.s4)))
    .position({ x: Math.max(Spacing.s4, Math.min(this.boxX - 8, this.viewW - Math.max(240, this.boxW + 16) -
      Spacing.s4)), y: Math.max(Spacing.s2, this.boxY - Size.hitTarget - Spacing.s2) })
    .padding(Spacing.s1)
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a toolbar container
    .shadow(ShadowStyle.OUTER_DEFAULT_MD)
    .bindSheet($$this.moreFonts, this.moreFontsSheet(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      title: { title: $r('app.string.fonts_more_title') },
      onDisappear: () => {
        this.moreFonts = false;
      }
    }))
  }

  @Builder
  moreFontsSheet() {
    if (this.moreFonts) {
      MoreFontsSheet({
        preview: previewWords(this.text),
        onPick: (id: string) => {
          this.moreFonts = false;
          this.pickFont(id);
        }
      })
    }
  }

  @Builder
  formatBar() {
    Row({ space: 0 }) {
      // The tools scroll on a narrow box; Done stays at the end.
      Scroll() {
        Row({ space: 0 }) {
          if (this.isText) {
            // UI-27: the font button shows the box's font in itself and opens the font menu.
            InkFontMenu({
              fonts: inkFontsOf(this.fontRows),
              current: this.currentFontName(),
              onPick: (f: InkFont) => this.pickFontNamed(f.name),
              onMore: () => {
                this.moreFonts = true;
              }
            })
          }
          this.fmt('B', $r('app.string.format_bold'), () => this.wrap('**', '**'))
          this.fmt('I', $r('app.string.format_italic'), () => this.wrap('*', '*'))
          this.fmt('S', $r('app.string.format_strike'), () => this.wrap('~~', '~~'))
          this.fmt('H', $r('app.string.format_heading'), () => this.prefix('## '))
          this.fmt('•', $r('app.string.format_list'), () => this.prefix('- '))
          this.fmt('☐', $r('app.string.format_task'), () => this.prefix('- [ ] '))
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .layoutWeight(1)
      InkButton({
        label: $r('app.string.done'),
        variant: InkButtonVariant.QUIET,
        controlId: 'textBoxDone',
        onTap: () => this.onDone()
      })
    }
    .width('100%')
  }

  @Builder
  fmt(glyph: string, label: Resource, action: () => void) {
    // A Format bar tool: the letter drawn as its style looks (B bold, I italic, S struck through).
    InkFormatTool({
      letter: glyph,
      label: label,
      letterWeight: glyph === 'B' ? FontWeights.title : FontWeights.callout,
      letterItalic: glyph === 'I',
      letterStrike: glyph === 'S',
      onTap: action
    })
  }

  @Builder
  tableBar() {
    Scroll() {
      Row({ space: 0 }) {
        this.tableAction($r('app.string.table_next_cell'), () => this.nextCell())
        this.tableAction($r('app.string.table_row_below'), () => this.tableOp('insertRow', 1))
        this.tableAction($r('app.string.table_col_after'), () => this.tableOp('insertCol', 1))
        this.tableAction($r('app.string.table_delete_row'), () => this.tableOp('deleteRow', 0))
        this.tableAction($r('app.string.table_delete_col'), () => this.tableOp('deleteCol', 0))
        this.tableAction($r('app.string.table_copy_markdown'), () => this.copy(this.session.tableMarkdown(
          this.objectId)))
        this.tableAction($r('app.string.table_copy_tsv'), () => this.copy(this.session.tableTsv(this.objectId)))
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  tableAction(label: Resource, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET
    })
      // A 48 vp touch target around the smaller visual (design/accessibility.md).
      .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
      .onClick(action)
  }

  // The font (UI-27)

  private currentFontName(): string {
    const row = optionFor(this.fontRows, this.boxFont);
    return row !== undefined ? row.name : '';
  }

  private pickFontNamed(name: string): void {
    const row = this.fontRows.find((o: FontOption) => o.name === name);
    if (row !== undefined) {
      this.pickFont(row.id);
    }
  }

  /** Puts the font in the box's style (one undo step) and shows the box in it. */
  private pickFont(id: string): void {
    // A font just downloaded joins the menu.
    this.fontRows = fontMenuOptions(getContext(this), this.getUIContext());
    if (normalizedFont(id) === normalizedFont(this.boxFont)) {
      return;
    }
    this.session.updateObject(this.objectId, fontStylePatch(id));
    this.boxFont = id;
    this.restyle(this.richReady ? this.rich.getCaretOffset() : this.text.length);
  }

  /** The family the box's text draws in; undefined for the system font. */
  private boxFamily(): string | undefined {
    const family = this.isText ? fontFamilyFor(normalizedFont(this.boxFont), '') : '';
    return family.length > 0 ? family : undefined;
  }

  // Editing

  private onWillChange(value: StyledStringChangeValue): boolean {
    if (this.applying) {
      return true;
    }
    const start = Math.min(value.range.start ?? 0, value.range.end ?? 0);
    const end = Math.max(value.range.start ?? 0, value.range.end ?? 0);
    const insert = value.replacementString.getString();
    this.session.editText(this.objectId, this.cellOrUndefined(), start, end - start, insert);
    this.text = this.text.substring(0, start) + insert + this.text.substring(end);
    return true;
  }

  private onDidChange(): void {
    if (this.applying) {
      return;
    }
    clearTimeout(this.restyleTimer);
    this.restyleTimer = setTimeout(() => {
      if (!this.richReady) {
        return;
      }
      // Follow what is shown if the input method and the copy drifted apart.
      const shown = this.rich.getStyledString().getString();
      if (shown !== this.text) {
        this.session.editText(this.objectId, this.cellOrUndefined(), 0, this.text.length, shown);
        this.text = shown;
      }
      this.restyle(this.rich.getCaretOffset());
    }, RESTYLE_MS);
  }

  private apply(edit: LineEdit): void {
    this.session.editText(this.objectId, this.cellOrUndefined(), edit.start, edit.len, edit.insert);
    this.text = this.text.substring(0, edit.start) + edit.insert + this.text.substring(edit.start + edit.len);
    this.restyle(edit.caret);
  }

  private wrap(open: string, close: string): void {
    if (!this.richReady) {
      return;
    }
    const sel = this.rich.getSelection();
    const s = sel.start ?? this.rich.getCaretOffset();
    const e = sel.end ?? s;
    this.apply(wrapSelection(this.text, s, e, open, close));
  }

  private prefix(p: string): void {
    if (!this.richReady) {
      return;
    }
    this.apply(togglePrefix(this.text, this.rich.getCaretOffset(), p));
  }

  /** Styles the source like the note editor's source view; paragraphs align to their direction. */
  private restyle(caret: number): void {
    if (!this.richReady) {
      return;
    }
    const text = this.text;
    const spans = markdownSpans(text);
    const runs = styleRuns(text, spans, 'source', activeRangeAt(text, caret, spans));
    const styles: StyleOptions[] = [];
    let at = 0;
    for (const run of runs) {
      if (run.start > at) {
        styles.push(this.font(at, run.start, new RunStyle()));
      }
      styles.push(this.font(run.start, run.end, run.style));
      at = run.end;
    }
    if (at < text.length) {
      styles.push(this.font(at, text.length, new RunStyle()));
    }
    let start = 0;
    while (start < text.length) {
      let end = text.indexOf('\n', start);
      if (end < 0) {
        end = text.length;
      }
      if (end > start && firstStrongIsRtl(text.substring(start, end))) {
        styles.push({
          start: start,
          length: end - start,
          styledKey: StyledStringKey.PARAGRAPH_STYLE,
          styledValue: new ParagraphStyle({ textAlign: TextAlign.End })
        });
      }
      start = end + 1;
    }
    this.applying = true;
    try {
      this.rich.setStyledString(new MutableStyledString(text, styles));
      this.rich.setCaretOffset(Math.max(0, Math.min(text.length, caret)));
    } catch (e) {
      // The plain text stays; styling is a nicety.
    }
    this.applying = false;
  }

  private font(start: number, end: number, style: RunStyle): StyleOptions {
    const c = this.c();
    let size = this.fontSize;
    if (style.heading === 1) {
      size = this.fontSize * 1.6;
    } else if (style.heading === 2) {
      size = this.fontSize * 1.35;
    } else if (style.heading === 3) {
      size = this.fontSize * 1.15;
    }
    return {
      start: start,
      length: end - start,
      styledKey: StyledStringKey.FONT,
      styledValue: new TextStyle({
        fontColor: style.tone === 'muted' ? c.onSurfaceMuted : (style.tone === 'accent' ? c.accent : c.onSurface),
        fontSize: LengthMetrics.fp(size),
        fontWeight: style.bold || style.heading > 0 ? FontWeights.title : FontWeights.body,
        fontStyle: style.italic ? FontStyle.Italic : FontStyle.Normal,
        fontFamily: style.code ? 'monospace' : this.boxFamily()
      })
    };
  }

  // Tables

  private table(): TableModel | undefined {
    const o = this.object();
    return o === undefined || o.kind !== 'table' ? undefined : tableOf(parseJson(o.json));
  }

  private cellIndex(t: TableModel): number[] {
    const parts = this.cell.split(':');
    const row = t.rows.findIndex((r: TableRow) => r.id === parts[0]);
    const col = t.cols.findIndex((c: TableCol) => c.id === parts[1]);
    return [Math.max(0, row), Math.max(0, col)];
  }

  private nextCell(): void {
    const t = this.table();
    if (t === undefined || t.rows.length === 0 || t.cols.length === 0) {
      return;
    }
    const at = this.cellIndex(t);
    let row = at[0];
    let col = at[1] + 1;
    if (col >= t.cols.length) {
      col = 0;
      row = (row + 1) % t.rows.length;
    }
    this.onCell(t.cellKey(row, col));
  }

  private tableOp(op: string, after: number): void {
    const t = this.table();
    if (t === undefined) {
      return;
    }
    const at = this.cellIndex(t);
    const index = op.endsWith('Row') ? at[0] + after : at[1] + after;
    this.session.tableEdit(this.objectId, op, index, 0);
    const fresh = this.table();
    if (fresh === undefined || fresh.rows.length === 0 || fresh.cols.length === 0) {
      this.onDone();
      return;
    }
    // Editing goes on in the new row or column (#173), so a finger can add several one after another.
    const next = cellAfterTableOp(op, at[0], at[1], fresh.rows.length, fresh.cols.length);
    this.onCell(fresh.cellKey(next[0], next[1]));
    this.load();
  }

  private copy(text: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.onToast($r('app.string.canvas_toast_copied'));
    } catch (e) {
      this.onToast($r('app.string.toast_failed'));
    }
  }

  /** The box's text between two offsets, as shown (UI-28). */
  private textIn(start: number, end: number): string {
    if (!this.richReady || end <= start) {
      return '';
    }
    return this.rich.getStyledString().getString().substring(start, end);
  }

  private selectedText(): string {
    if (!this.richReady) {
      return '';
    }
    const caret = this.rich.getCaretOffset();
    const sel = this.rich.getSelection();
    const a = sel.start ?? caret;
    const b = sel.end ?? caret;
    return this.textIn(Math.min(a, b), Math.max(a, b));
  }

  private object(): CanvasObject | undefined {
    return this.session.objectById(this.objectId);
  }

  private cellOrUndefined(): string | undefined {
    return this.cell.length > 0 ? this.cell : undefined;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
