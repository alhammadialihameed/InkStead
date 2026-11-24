// SPDX-License-Identifier: GPL-3.0-or-later

import {
  BacklinksTokens,
  EditorBlocksTokens,
  EpubReaderSettingsTokens,
  ExcerptTokens,
  ExtraMarginTokens,
  FormatBarTokens,
  HighlightColorsTokens,
  KanbanBoardTokens,
  LinkSuggestionsTokens,
  LocalGraphTokens,
  LookUpCardTokens,
  NoteInfoTokens,
  PdfFormFieldTokens,
  PdfSelectionMenuTokens,
  PresenterBarTokens,
  TableViewTokens
} from '../ElementTokens';
import { ThemeColors } from '../Tokens';

// Group 6, Reading and writing: the colors of each element, straight from its element tokens. The components
// pick from these.

/** The colors of Backlinks (design/elements/backlinks.json), one per element token. Pure, for the tests. */
export class InkBacklinksLook {
  title: string = '';
  card: string = '';
  cardEdge: string = '';
  icon: string = '';
  note: string = '';
  snippet: string = '';
  markFill: string = '';
  mark: string = '';
  word: string = '';
  wordLine: string = '';
  action: string = '';
  progress: string = '';
  track: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkBacklinksLook {
    const look = new InkBacklinksLook();
    look.title = BacklinksTokens.title(c);
    look.card = BacklinksTokens.card(c);
    look.cardEdge = BacklinksTokens.cardEdge(c);
    look.icon = BacklinksTokens.icon(c);
    look.note = BacklinksTokens.note(c);
    look.snippet = BacklinksTokens.snippet(c);
    look.markFill = BacklinksTokens.markFill(c);
    look.mark = BacklinksTokens.mark(c);
    look.word = BacklinksTokens.word(c);
    look.wordLine = BacklinksTokens.wordLine(c);
    look.action = BacklinksTokens.action(c);
    look.progress = BacklinksTokens.progress(c);
    look.track = BacklinksTokens.track(c);
    look.disabled = BacklinksTokens.disabled(c);
    look.focus = BacklinksTokens.focus(c);
    return look;
  }
}

/** The colors of Editor blocks (design/elements/editor-blocks.json), one per element token. Pure, for the tests. */
export class InkEditorBlocksLook {
  heading: string = '';
  body: string = '';
  link: string = '';
  noteFill: string = '';
  noteIcon: string = '';
  noteText: string = '';
  tipFill: string = '';
  tipIcon: string = '';
  warningFill: string = '';
  warningIcon: string = '';
  dangerFill: string = '';
  dangerIcon: string = '';
  calloutText: string = '';
  quoteBar: string = '';
  quoteText: string = '';
  box: string = '';
  boxOn: string = '';
  check: string = '';
  doneText: string = '';
  codeFill: string = '';
  code: string = '';
  codeMeta: string = '';
  copy: string = '';
  activeEdge: string = '';
  embedEdge: string = '';
  embedTitle: string = '';
  inkPage: string = '';
  inkLines: string = '';
  ink: string = '';
  label: string = '';
  handle: string = '';
  handleRing: string = '';
  node: string = '';
  nodeEdge: string = '';
  nodeText: string = '';
  arrow: string = '';
  formula: string = '';
  error: string = '';
  photoA: string = '';
  photoB: string = '';
  disabled: string = '';
  checkDisabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkEditorBlocksLook {
    const look = new InkEditorBlocksLook();
    look.heading = EditorBlocksTokens.heading(c);
    look.body = EditorBlocksTokens.body(c);
    look.link = EditorBlocksTokens.link(c);
    look.noteFill = EditorBlocksTokens.noteFill(c);
    look.noteIcon = EditorBlocksTokens.noteIcon(c);
    look.noteText = EditorBlocksTokens.noteText(c);
    look.tipFill = EditorBlocksTokens.tipFill(c);
    look.tipIcon = EditorBlocksTokens.tipIcon(c);
    look.warningFill = EditorBlocksTokens.warningFill(c);
    look.warningIcon = EditorBlocksTokens.warningIcon(c);
    look.dangerFill = EditorBlocksTokens.dangerFill(c);
    look.dangerIcon = EditorBlocksTokens.dangerIcon(c);
    look.calloutText = EditorBlocksTokens.calloutText(c);
    look.quoteBar = EditorBlocksTokens.quoteBar(c);
    look.quoteText = EditorBlocksTokens.quoteText(c);
    look.box = EditorBlocksTokens.box(c);
    look.boxOn = EditorBlocksTokens.boxOn(c);
    look.check = EditorBlocksTokens.check(c);
    look.doneText = EditorBlocksTokens.doneText(c);
    look.codeFill = EditorBlocksTokens.codeFill(c);
    look.code = EditorBlocksTokens.code(c);
    look.codeMeta = EditorBlocksTokens.codeMeta(c);
    look.copy = EditorBlocksTokens.copy(c);
    look.activeEdge = EditorBlocksTokens.activeEdge(c);
    look.embedEdge = EditorBlocksTokens.embedEdge(c);
    look.embedTitle = EditorBlocksTokens.embedTitle(c);
    look.inkPage = EditorBlocksTokens.inkPage(c);
    look.inkLines = EditorBlocksTokens.inkLines(c);
    look.ink = EditorBlocksTokens.ink(c);
    look.label = EditorBlocksTokens.label(c);
    look.handle = EditorBlocksTokens.handle(c);
    look.handleRing = EditorBlocksTokens.handleRing(c);
    look.node = EditorBlocksTokens.node(c);
    look.nodeEdge = EditorBlocksTokens.nodeEdge(c);
    look.nodeText = EditorBlocksTokens.nodeText(c);
    look.arrow = EditorBlocksTokens.arrow(c);
    look.formula = EditorBlocksTokens.formula(c);
    look.error = EditorBlocksTokens.error(c);
    look.photoA = EditorBlocksTokens.photoA(c);
    look.photoB = EditorBlocksTokens.photoB(c);
    look.disabled = EditorBlocksTokens.disabled(c);
    look.checkDisabled = EditorBlocksTokens.checkDisabled(c);
    look.focus = EditorBlocksTokens.focus(c);
    return look;
  }
}

/** The colors of ePub reader settings (design/elements/epub-reader-settings.json), one per element token. Pure, for the tests. */
export class InkEpubReaderSettingsLook {
  panel: string = '';
  edge: string = '';
  label: string = '';
  text: string = '';
  track: string = '';
  fill: string = '';
  option: string = '';
  chosen: string = '';
  swatchEdge: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkEpubReaderSettingsLook {
    const look = new InkEpubReaderSettingsLook();
    look.panel = EpubReaderSettingsTokens.panel(c);
    look.edge = EpubReaderSettingsTokens.edge(c);
    look.label = EpubReaderSettingsTokens.label(c);
    look.text = EpubReaderSettingsTokens.text(c);
    look.track = EpubReaderSettingsTokens.track(c);
    look.fill = EpubReaderSettingsTokens.fill(c);
    look.option = EpubReaderSettingsTokens.option(c);
    look.chosen = EpubReaderSettingsTokens.chosen(c);
    look.swatchEdge = EpubReaderSettingsTokens.swatchEdge(c);
    look.disabled = EpubReaderSettingsTokens.disabled(c);
    look.focus = EpubReaderSettingsTokens.focus(c);
    return look;
  }
}

/** The colors of Excerpt (design/elements/excerpt.json), one per element token. Pure, for the tests. */
export class InkExcerptLook {
  clip: string = '';
  edge: string = '';
  footer: string = '';
  source: string = '';
  highlight: string = '';
  select: string = '';
  selectHalo: string = '';
  title: string = '';
  meta: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkExcerptLook {
    const look = new InkExcerptLook();
    look.clip = ExcerptTokens.clip(c);
    look.edge = ExcerptTokens.edge(c);
    look.footer = ExcerptTokens.footer(c);
    look.source = ExcerptTokens.source(c);
    look.highlight = ExcerptTokens.highlight(c);
    look.select = ExcerptTokens.select(c);
    look.selectHalo = ExcerptTokens.selectHalo(c);
    look.title = ExcerptTokens.title(c);
    look.meta = ExcerptTokens.meta(c);
    look.disabled = ExcerptTokens.disabled(c);
    look.focus = ExcerptTokens.focus(c);
    return look;
  }
}

/** The colors of Extra margin (design/elements/extra-margin.json), one per element token. Pure, for the tests. */
export class InkExtraMarginLook {
  paper: string = '';
  lines: string = '';
  join: string = '';
  handle: string = '';
  handleEdge: string = '';
  grip: string = '';
  label: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkExtraMarginLook {
    const look = new InkExtraMarginLook();
    look.paper = ExtraMarginTokens.paper(c);
    look.lines = ExtraMarginTokens.lines(c);
    look.join = ExtraMarginTokens.join(c);
    look.handle = ExtraMarginTokens.handle(c);
    look.handleEdge = ExtraMarginTokens.handleEdge(c);
    look.grip = ExtraMarginTokens.grip(c);
    look.label = ExtraMarginTokens.label(c);
    look.disabled = ExtraMarginTokens.disabled(c);
    look.focus = ExtraMarginTokens.focus(c);
    return look;
  }
}

/** The colors of Format bar (design/elements/format-bar.json), one per element token. Pure, for the tests. */
export class InkFormatBarLook {
  bar: string = '';
  edge: string = '';
  tool: string = '';
  label: string = '';
  onFill: string = '';
  onEdge: string = '';
  onTool: string = '';
  separator: string = '';
  style: string = '';
  styleQuiet: string = '';
  check: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkFormatBarLook {
    const look = new InkFormatBarLook();
    look.bar = FormatBarTokens.bar(c);
    look.edge = FormatBarTokens.edge(c);
    look.tool = FormatBarTokens.tool(c);
    look.label = FormatBarTokens.label(c);
    look.onFill = FormatBarTokens.onFill(c);
    look.onEdge = FormatBarTokens.onEdge(c);
    look.onTool = FormatBarTokens.onTool(c);
    look.separator = FormatBarTokens.separator(c);
    look.style = FormatBarTokens.style(c);
    look.styleQuiet = FormatBarTokens.styleQuiet(c);
    look.check = FormatBarTokens.check(c);
    look.disabled = FormatBarTokens.disabled(c);
    look.focus = FormatBarTokens.focus(c);
    return look;
  }
}

/** The colors of Highlight colors (design/elements/highlight-colors.json), one per element token. Pure, for the tests. */
export class InkHighlightColorsLook {
  label: string = '';
  edge: string = '';
  nameColor: string = '';
  check: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkHighlightColorsLook {
    const look = new InkHighlightColorsLook();
    look.label = HighlightColorsTokens.label(c);
    look.edge = HighlightColorsTokens.edge(c);
    look.nameColor = HighlightColorsTokens.nameColor(c);
    look.check = HighlightColorsTokens.check(c);
    look.highlight = HighlightColorsTokens.highlight(c);
    look.disabled = HighlightColorsTokens.disabled(c);
    look.focus = HighlightColorsTokens.focus(c);
    return look;
  }
}

/** The colors of Kanban board (design/elements/kanban-board.json), one per element token. Pure, for the tests. */
export class InkKanbanBoardLook {
  column: string = '';
  columnIcon: string = '';
  columnTitle: string = '';
  count: string = '';
  card: string = '';
  cardEdge: string = '';
  cardTitle: string = '';
  cardMeta: string = '';
  liftedEdge: string = '';
  dropEdge: string = '';
  dropNote: string = '';
  newColor: string = '';
  dot: string = '';
  dotOn: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkKanbanBoardLook {
    const look = new InkKanbanBoardLook();
    look.column = KanbanBoardTokens.column(c);
    look.columnIcon = KanbanBoardTokens.columnIcon(c);
    look.columnTitle = KanbanBoardTokens.columnTitle(c);
    look.count = KanbanBoardTokens.count(c);
    look.card = KanbanBoardTokens.card(c);
    look.cardEdge = KanbanBoardTokens.cardEdge(c);
    look.cardTitle = KanbanBoardTokens.cardTitle(c);
    look.cardMeta = KanbanBoardTokens.cardMeta(c);
    look.liftedEdge = KanbanBoardTokens.liftedEdge(c);
    look.dropEdge = KanbanBoardTokens.dropEdge(c);
    look.dropNote = KanbanBoardTokens.dropNote(c);
    look.newColor = KanbanBoardTokens.newColor(c);
    look.dot = KanbanBoardTokens.dot(c);
    look.dotOn = KanbanBoardTokens.dotOn(c);
    look.disabled = KanbanBoardTokens.disabled(c);
    look.focus = KanbanBoardTokens.focus(c);
    return look;
  }
}

/** The colors of Link suggestions (design/elements/link-suggestions.json), one per element token. Pure, for the tests. */
export class InkLinkSuggestionsLook {
  panel: string = '';
  edge: string = '';
  icon: string = '';
  nameColor: string = '';
  match: string = '';
  folder: string = '';
  hover: string = '';
  readyFill: string = '';
  readyEdge: string = '';
  readyText: string = '';
  create: string = '';
  section: string = '';
  field: string = '';
  fieldEdge: string = '';
  fieldText: string = '';
  placeholder: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkLinkSuggestionsLook {
    const look = new InkLinkSuggestionsLook();
    look.panel = LinkSuggestionsTokens.panel(c);
    look.edge = LinkSuggestionsTokens.edge(c);
    look.icon = LinkSuggestionsTokens.icon(c);
    look.nameColor = LinkSuggestionsTokens.nameColor(c);
    look.match = LinkSuggestionsTokens.match(c);
    look.folder = LinkSuggestionsTokens.folder(c);
    look.hover = LinkSuggestionsTokens.hover(c);
    look.readyFill = LinkSuggestionsTokens.readyFill(c);
    look.readyEdge = LinkSuggestionsTokens.readyEdge(c);
    look.readyText = LinkSuggestionsTokens.readyText(c);
    look.create = LinkSuggestionsTokens.create(c);
    look.section = LinkSuggestionsTokens.section(c);
    look.field = LinkSuggestionsTokens.field(c);
    look.fieldEdge = LinkSuggestionsTokens.fieldEdge(c);
    look.fieldText = LinkSuggestionsTokens.fieldText(c);
    look.placeholder = LinkSuggestionsTokens.placeholder(c);
    look.disabled = LinkSuggestionsTokens.disabled(c);
    look.focus = LinkSuggestionsTokens.focus(c);
    return look;
  }
}

/** The colors of Local graph (design/elements/local-graph.json), one per element token. Pure, for the tests. */
export class InkLocalGraphLook {
  current: string = '';
  currentLabel: string = '';
  node: string = '';
  nodeEdge: string = '';
  line: string = '';
  label: string = '';
  hover: string = '';
  ring: string = '';
  card: string = '';
  cardEdge: string = '';
  cardTitle: string = '';
  cardMeta: string = '';
  open: string = '';
  openLabel: string = '';
  legend: string = '';
  legendMark: string = '';
  depthEdge: string = '';
  depth: string = '';
  icon: string = '';
  disabled: string = '';
  disabledFill: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkLocalGraphLook {
    const look = new InkLocalGraphLook();
    look.current = LocalGraphTokens.current(c);
    look.currentLabel = LocalGraphTokens.currentLabel(c);
    look.node = LocalGraphTokens.node(c);
    look.nodeEdge = LocalGraphTokens.nodeEdge(c);
    look.line = LocalGraphTokens.line(c);
    look.label = LocalGraphTokens.label(c);
    look.hover = LocalGraphTokens.hover(c);
    look.ring = LocalGraphTokens.ring(c);
    look.card = LocalGraphTokens.card(c);
    look.cardEdge = LocalGraphTokens.cardEdge(c);
    look.cardTitle = LocalGraphTokens.cardTitle(c);
    look.cardMeta = LocalGraphTokens.cardMeta(c);
    look.open = LocalGraphTokens.open(c);
    look.openLabel = LocalGraphTokens.openLabel(c);
    look.legend = LocalGraphTokens.legend(c);
    look.legendMark = LocalGraphTokens.legendMark(c);
    look.depthEdge = LocalGraphTokens.depthEdge(c);
    look.depth = LocalGraphTokens.depth(c);
    look.icon = LocalGraphTokens.icon(c);
    look.disabled = LocalGraphTokens.disabled(c);
    look.disabledFill = LocalGraphTokens.disabledFill(c);
    look.focus = LocalGraphTokens.focus(c);
    return look;
  }
}

/** The colors of Look up card (design/elements/look-up-card.json), one per element token. Pure, for the tests. */
export class InkLookUpCardLook {
  card: string = '';
  edge: string = '';
  word: string = '';
  meta: string = '';
  text: string = '';
  action: string = '';
  actionEdge: string = '';
  link: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkLookUpCardLook {
    const look = new InkLookUpCardLook();
    look.card = LookUpCardTokens.card(c);
    look.edge = LookUpCardTokens.edge(c);
    look.word = LookUpCardTokens.word(c);
    look.meta = LookUpCardTokens.meta(c);
    look.text = LookUpCardTokens.text(c);
    look.action = LookUpCardTokens.action(c);
    look.actionEdge = LookUpCardTokens.actionEdge(c);
    look.link = LookUpCardTokens.link(c);
    look.highlight = LookUpCardTokens.highlight(c);
    look.disabled = LookUpCardTokens.disabled(c);
    look.focus = LookUpCardTokens.focus(c);
    return look;
  }
}

/** The colors of Note info (design/elements/note-info.json), one per element token. Pure, for the tests. */
export class InkNoteInfoLook {
  key: string = '';
  keyIcon: string = '';
  value: string = '';
  tagEdge: string = '';
  box: string = '';
  boxOn: string = '';
  check: string = '';
  link: string = '';
  divider: string = '';
  action: string = '';
  detail: string = '';
  hover: string = '';
  field: string = '';
  fieldEdge: string = '';
  placeholder: string = '';
  typeCheck: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkNoteInfoLook {
    const look = new InkNoteInfoLook();
    look.key = NoteInfoTokens.key(c);
    look.keyIcon = NoteInfoTokens.keyIcon(c);
    look.value = NoteInfoTokens.value(c);
    look.tagEdge = NoteInfoTokens.tagEdge(c);
    look.box = NoteInfoTokens.box(c);
    look.boxOn = NoteInfoTokens.boxOn(c);
    look.check = NoteInfoTokens.check(c);
    look.link = NoteInfoTokens.link(c);
    look.divider = NoteInfoTokens.divider(c);
    look.action = NoteInfoTokens.action(c);
    look.detail = NoteInfoTokens.detail(c);
    look.hover = NoteInfoTokens.hover(c);
    look.field = NoteInfoTokens.field(c);
    look.fieldEdge = NoteInfoTokens.fieldEdge(c);
    look.placeholder = NoteInfoTokens.placeholder(c);
    look.typeCheck = NoteInfoTokens.typeCheck(c);
    look.disabled = NoteInfoTokens.disabled(c);
    look.focus = NoteInfoTokens.focus(c);
    return look;
  }
}

/** The colors of PDF form field (design/elements/pdf-form-field.json), one per element token. Pure, for the tests. */
export class InkPdfFormFieldLook {
  edge: string = '';
  mark: string = '';
  caret: string = '';
  focus: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkPdfFormFieldLook {
    const look = new InkPdfFormFieldLook();
    look.edge = PdfFormFieldTokens.edge(c);
    look.mark = PdfFormFieldTokens.mark(c);
    look.caret = PdfFormFieldTokens.caret(c);
    look.focus = PdfFormFieldTokens.focus(c);
    look.disabled = PdfFormFieldTokens.disabled(c);
    return look;
  }
}

/** The colors of PDF selection menu (design/elements/pdf-selection-menu.json), one per element token. Pure, for the tests. */
export class InkPdfSelectionMenuLook {
  bar: string = '';
  edge: string = '';
  colorEdge: string = '';
  label: string = '';
  divider: string = '';
  highlight: string = '';
  open: string = '';
  openEdge: string = '';
  openLabel: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkPdfSelectionMenuLook {
    const look = new InkPdfSelectionMenuLook();
    look.bar = PdfSelectionMenuTokens.bar(c);
    look.edge = PdfSelectionMenuTokens.edge(c);
    look.colorEdge = PdfSelectionMenuTokens.colorEdge(c);
    look.label = PdfSelectionMenuTokens.label(c);
    look.divider = PdfSelectionMenuTokens.divider(c);
    look.highlight = PdfSelectionMenuTokens.highlight(c);
    look.open = PdfSelectionMenuTokens.open(c);
    look.openEdge = PdfSelectionMenuTokens.openEdge(c);
    look.openLabel = PdfSelectionMenuTokens.openLabel(c);
    look.disabled = PdfSelectionMenuTokens.disabled(c);
    look.focus = PdfSelectionMenuTokens.focus(c);
    return look;
  }
}

/** The colors of Presenter bar (design/elements/presenter-bar.json), one per element token. Pure, for the tests. */
export class InkPresenterBarLook {
  bar: string = '';
  edge: string = '';
  icon: string = '';
  end: string = '';
  number: string = '';
  tool: string = '';
  toolEdge: string = '';
  toolIcon: string = '';
  highlight: string = '';
  handle: string = '';
  time: string = '';
  clock: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkPresenterBarLook {
    const look = new InkPresenterBarLook();
    look.bar = PresenterBarTokens.bar(c);
    look.edge = PresenterBarTokens.edge(c);
    look.icon = PresenterBarTokens.icon(c);
    look.end = PresenterBarTokens.end(c);
    look.number = PresenterBarTokens.number(c);
    look.tool = PresenterBarTokens.tool(c);
    look.toolEdge = PresenterBarTokens.toolEdge(c);
    look.toolIcon = PresenterBarTokens.toolIcon(c);
    look.highlight = PresenterBarTokens.highlight(c);
    look.handle = PresenterBarTokens.handle(c);
    look.time = PresenterBarTokens.time(c);
    look.clock = PresenterBarTokens.clock(c);
    look.disabled = PresenterBarTokens.disabled(c);
    look.focus = PresenterBarTokens.focus(c);
    return look;
  }
}

/** The colors of Table view (design/elements/table-view.json), one per element token. Pure, for the tests. */
export class InkTableViewLook {
  container: string = '';
  edge: string = '';
  title: string = '';
  action: string = '';
  filterFill: string = '';
  filterEdge: string = '';
  filterLabel: string = '';
  header: string = '';
  headerSorted: string = '';
  headerLine: string = '';
  cell: string = '';
  meta: string = '';
  divider: string = '';
  hover: string = '';
  selectedFill: string = '';
  selectedEdge: string = '';
  selectedText: string = '';
  progress: string = '';
  track: string = '';
  cardEdge: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkTableViewLook {
    const look = new InkTableViewLook();
    look.container = TableViewTokens.container(c);
    look.edge = TableViewTokens.edge(c);
    look.title = TableViewTokens.title(c);
    look.action = TableViewTokens.action(c);
    look.filterFill = TableViewTokens.filterFill(c);
    look.filterEdge = TableViewTokens.filterEdge(c);
    look.filterLabel = TableViewTokens.filterLabel(c);
    look.header = TableViewTokens.header(c);
    look.headerSorted = TableViewTokens.headerSorted(c);
    look.headerLine = TableViewTokens.headerLine(c);
    look.cell = TableViewTokens.cell(c);
    look.meta = TableViewTokens.meta(c);
    look.divider = TableViewTokens.divider(c);
    look.hover = TableViewTokens.hover(c);
    look.selectedFill = TableViewTokens.selectedFill(c);
    look.selectedEdge = TableViewTokens.selectedEdge(c);
    look.selectedText = TableViewTokens.selectedText(c);
    look.progress = TableViewTokens.progress(c);
    look.track = TableViewTokens.track(c);
    look.cardEdge = TableViewTokens.cardEdge(c);
    look.disabled = TableViewTokens.disabled(c);
    look.focus = TableViewTokens.focus(c);
    return look;
  }
}
