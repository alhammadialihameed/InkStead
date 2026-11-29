// SPDX-License-Identifier: GPL-3.0-or-later

import {
  AddPageOptionsTokens,
  ColorPickerTokens,
  ConnectorTokens,
  FingerChipTokens,
  FormulaGraphTokens,
  GuideLineTokens,
  LaserPointerTokens,
  LassoSelectionTokens,
  LayersPanelTokens,
  LinkChipTokens,
  LiveMathAnswerTokens,
  LockBadgeTokens,
  OutlineTokens,
  PageStripTokens,
  PageThumbnailTokens,
  PresenceCursorTokens,
  QuickPaletteTokens,
  RulerTokens,
  ShapePickerTokens,
  StickerPickerTokens,
  StickyNoteTokens,
  TableTokens,
  TapeStripTokens,
  TextBoxTokens,
  ToolOptionsPanelTokens,
  VideoOnPageTokens,
  WhiteboardMinimapTokens,
  ZoomWindowTokens
} from '../ElementTokens';
import { ThemeColors } from '../Tokens';

// Group 5, Canvas and ink tools: the colors of each element that the canvas draws or that a panel
// shows, straight from its element tokens. The drawing helpers and panels pick from these.

/** The colors of Color picker (design/elements/color-picker.json), one per element token. Pure, for the tests. */
export class InkColorPickerLook {
  panel: string = '';
  edge: string = '';
  title: string = '';
  label: string = '';
  icon: string = '';
  onFill: string = '';
  onEdge: string = '';
  onIcon: string = '';
  track: string = '';
  thumb: string = '';
  tabEdge: string = '';
  ring: string = '';
  chosen: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkColorPickerLook {
    const look = new InkColorPickerLook();
    look.panel = ColorPickerTokens.panel(c);
    look.edge = ColorPickerTokens.edge(c);
    look.title = ColorPickerTokens.title(c);
    look.label = ColorPickerTokens.label(c);
    look.icon = ColorPickerTokens.icon(c);
    look.onFill = ColorPickerTokens.onFill(c);
    look.onEdge = ColorPickerTokens.onEdge(c);
    look.onIcon = ColorPickerTokens.onIcon(c);
    look.track = ColorPickerTokens.track(c);
    look.thumb = ColorPickerTokens.thumb(c);
    look.tabEdge = ColorPickerTokens.tabEdge(c);
    look.ring = ColorPickerTokens.ring(c);
    look.chosen = ColorPickerTokens.chosen(c);
    look.highlight = ColorPickerTokens.highlight(c);
    look.disabled = ColorPickerTokens.disabled(c);
    look.focus = ColorPickerTokens.focus(c);
    return look;
  }
}

/** The colors of Quick palette (design/elements/quick-palette.json), one per element token. Pure, for the tests. */
export class InkQuickPaletteLook {
  item: string = '';
  edge: string = '';
  icon: string = '';
  inkEdge: string = '';
  current: string = '';
  currentRing: string = '';
  currentIcon: string = '';
  track: string = '';
  tip: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkQuickPaletteLook {
    const look = new InkQuickPaletteLook();
    look.item = QuickPaletteTokens.item(c);
    look.edge = QuickPaletteTokens.edge(c);
    look.icon = QuickPaletteTokens.icon(c);
    look.inkEdge = QuickPaletteTokens.inkEdge(c);
    look.current = QuickPaletteTokens.current(c);
    look.currentRing = QuickPaletteTokens.currentRing(c);
    look.currentIcon = QuickPaletteTokens.currentIcon(c);
    look.track = QuickPaletteTokens.track(c);
    look.tip = QuickPaletteTokens.tip(c);
    look.highlight = QuickPaletteTokens.highlight(c);
    look.disabled = QuickPaletteTokens.disabled(c);
    look.focus = QuickPaletteTokens.focus(c);
    return look;
  }
}

/** The colors of Tool options panel (design/elements/tool-options-panel.json), one per element token. Pure, for the tests. */
export class InkToolOptionsPanelLook {
  fill: string = '';
  edge: string = '';
  title: string = '';
  label: string = '';
  text: string = '';
  track: string = '';
  thumb: string = '';
  choiceEdge: string = '';
  check: string = '';
  ring: string = '';
  chosen: string = '';
  danger: string = '';
  highlight: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkToolOptionsPanelLook {
    const look = new InkToolOptionsPanelLook();
    look.fill = ToolOptionsPanelTokens.fill(c);
    look.edge = ToolOptionsPanelTokens.edge(c);
    look.title = ToolOptionsPanelTokens.title(c);
    look.label = ToolOptionsPanelTokens.label(c);
    look.text = ToolOptionsPanelTokens.text(c);
    look.track = ToolOptionsPanelTokens.track(c);
    look.thumb = ToolOptionsPanelTokens.thumb(c);
    look.choiceEdge = ToolOptionsPanelTokens.choiceEdge(c);
    look.check = ToolOptionsPanelTokens.check(c);
    look.ring = ToolOptionsPanelTokens.ring(c);
    look.chosen = ToolOptionsPanelTokens.chosen(c);
    look.danger = ToolOptionsPanelTokens.danger(c);
    look.highlight = ToolOptionsPanelTokens.highlight(c);
    look.disabled = ToolOptionsPanelTokens.disabled(c);
    look.focus = ToolOptionsPanelTokens.focus(c);
    return look;
  }
}

/** The colors of Shape picker (design/elements/shape-picker.json), one per element token. Pure, for the tests. */
export class InkShapePickerLook {
  panel: string = '';
  edge: string = '';
  label: string = '';
  icon: string = '';
  hover: string = '';
  selected: string = '';
  selectedEdge: string = '';
  selectedIcon: string = '';
  optionEdge: string = '';
  disabled: string = '';
  focus: string = '';
  line: string = '';
  handle: string = '';
  halo: string = '';
  chip: string = '';
  chipLabel: string = '';

  static of(c: ThemeColors): InkShapePickerLook {
    const look = new InkShapePickerLook();
    look.panel = ShapePickerTokens.panel(c);
    look.edge = ShapePickerTokens.edge(c);
    look.label = ShapePickerTokens.label(c);
    look.icon = ShapePickerTokens.icon(c);
    look.hover = ShapePickerTokens.hover(c);
    look.selected = ShapePickerTokens.selected(c);
    look.selectedEdge = ShapePickerTokens.selectedEdge(c);
    look.selectedIcon = ShapePickerTokens.selectedIcon(c);
    look.optionEdge = ShapePickerTokens.optionEdge(c);
    look.disabled = ShapePickerTokens.disabled(c);
    look.focus = ShapePickerTokens.focus(c);
    look.line = ShapePickerTokens.line(c);
    look.handle = ShapePickerTokens.handle(c);
    look.halo = ShapePickerTokens.halo(c);
    look.chip = ShapePickerTokens.chip(c);
    look.chipLabel = ShapePickerTokens.chipLabel(c);
    return look;
  }
}

/** The colors of Layers panel (design/elements/layers-panel.json), one per element token. Pure, for the tests. */
export class InkLayersPanelLook {
  title: string = '';
  text: string = '';
  icon: string = '';
  muted: string = '';
  action: string = '';
  divider: string = '';
  hover: string = '';
  selected: string = '';
  selectedEdge: string = '';
  selectedText: string = '';
  lift: string = '';
  liftEdge: string = '';
  menu: string = '';
  menuEdge: string = '';
  danger: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkLayersPanelLook {
    const look = new InkLayersPanelLook();
    look.title = LayersPanelTokens.title(c);
    look.text = LayersPanelTokens.text(c);
    look.icon = LayersPanelTokens.icon(c);
    look.muted = LayersPanelTokens.muted(c);
    look.action = LayersPanelTokens.action(c);
    look.divider = LayersPanelTokens.divider(c);
    look.hover = LayersPanelTokens.hover(c);
    look.selected = LayersPanelTokens.selected(c);
    look.selectedEdge = LayersPanelTokens.selectedEdge(c);
    look.selectedText = LayersPanelTokens.selectedText(c);
    look.lift = LayersPanelTokens.lift(c);
    look.liftEdge = LayersPanelTokens.liftEdge(c);
    look.menu = LayersPanelTokens.menu(c);
    look.menuEdge = LayersPanelTokens.menuEdge(c);
    look.danger = LayersPanelTokens.danger(c);
    look.disabled = LayersPanelTokens.disabled(c);
    look.focus = LayersPanelTokens.focus(c);
    return look;
  }
}

/** The colors of Add page options (design/elements/add-page-options.json), one per element token. Pure, for the tests. */
export class InkAddPageOptionsLook {
  label: string = '';
  text: string = '';
  edge: string = '';
  ring: string = '';
  track: string = '';
  segmentFill: string = '';
  switchOn: string = '';
  knob: string = '';
  tilePage: string = '';
  tileLine: string = '';
  importColor: string = '';
  button: string = '';
  buttonLabel: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkAddPageOptionsLook {
    const look = new InkAddPageOptionsLook();
    look.label = AddPageOptionsTokens.label(c);
    look.text = AddPageOptionsTokens.text(c);
    look.edge = AddPageOptionsTokens.edge(c);
    look.ring = AddPageOptionsTokens.ring(c);
    look.track = AddPageOptionsTokens.track(c);
    look.segmentFill = AddPageOptionsTokens.segmentFill(c);
    look.switchOn = AddPageOptionsTokens.switchOn(c);
    look.knob = AddPageOptionsTokens.knob(c);
    look.tilePage = AddPageOptionsTokens.tilePage(c);
    look.tileLine = AddPageOptionsTokens.tileLine(c);
    look.importColor = AddPageOptionsTokens.importColor(c);
    look.button = AddPageOptionsTokens.button(c);
    look.buttonLabel = AddPageOptionsTokens.buttonLabel(c);
    look.disabled = AddPageOptionsTokens.disabled(c);
    look.focus = AddPageOptionsTokens.focus(c);
    return look;
  }
}

/** The colors of Sticker picker (design/elements/sticker-picker.json), one per element token. Pure, for the tests. */
export class InkStickerPickerLook {
  track: string = '';
  tab: string = '';
  tabFill: string = '';
  tabEdge: string = '';
  tabLabel: string = '';
  tile: string = '';
  tileEdge: string = '';
  frame: string = '';
  handle: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkStickerPickerLook {
    const look = new InkStickerPickerLook();
    look.track = StickerPickerTokens.track(c);
    look.tab = StickerPickerTokens.tab(c);
    look.tabFill = StickerPickerTokens.tabFill(c);
    look.tabEdge = StickerPickerTokens.tabEdge(c);
    look.tabLabel = StickerPickerTokens.tabLabel(c);
    look.tile = StickerPickerTokens.tile(c);
    look.tileEdge = StickerPickerTokens.tileEdge(c);
    look.frame = StickerPickerTokens.frame(c);
    look.handle = StickerPickerTokens.handle(c);
    look.disabled = StickerPickerTokens.disabled(c);
    look.focus = StickerPickerTokens.focus(c);
    return look;
  }
}

/** The colors of Lock badge (design/elements/lock-badge.json), one per element token. Pure, for the tests. */
export class InkLockBadgeLook {
  plate: string = '';
  icon: string = '';
  word: string = '';

  static of(c: ThemeColors): InkLockBadgeLook {
    const look = new InkLockBadgeLook();
    look.plate = LockBadgeTokens.plate(c);
    look.icon = LockBadgeTokens.icon(c);
    look.word = LockBadgeTokens.word(c);
    return look;
  }
}

/** The colors of Page strip (design/elements/page-strip.json), one per element token. Pure, for the tests. */
export class InkPageStripLook {
  fill: string = '';
  edge: string = '';
  page: string = '';
  pageEdge: string = '';
  number: string = '';
  current: string = '';
  hover: string = '';
  mark: string = '';
  badge: string = '';
  badgeLabel: string = '';
  add: string = '';
  addEdge: string = '';
  addIcon: string = '';
  liftEdge: string = '';
  drop: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkPageStripLook {
    const look = new InkPageStripLook();
    look.fill = PageStripTokens.fill(c);
    look.edge = PageStripTokens.edge(c);
    look.page = PageStripTokens.page(c);
    look.pageEdge = PageStripTokens.pageEdge(c);
    look.number = PageStripTokens.number(c);
    look.current = PageStripTokens.current(c);
    look.hover = PageStripTokens.hover(c);
    look.mark = PageStripTokens.mark(c);
    look.badge = PageStripTokens.badge(c);
    look.badgeLabel = PageStripTokens.badgeLabel(c);
    look.add = PageStripTokens.add(c);
    look.addEdge = PageStripTokens.addEdge(c);
    look.addIcon = PageStripTokens.addIcon(c);
    look.liftEdge = PageStripTokens.liftEdge(c);
    look.drop = PageStripTokens.drop(c);
    look.disabled = PageStripTokens.disabled(c);
    look.focus = PageStripTokens.focus(c);
    return look;
  }
}

/** The colors of Page thumbnail (design/elements/page-thumbnail.json), one per element token. Pure, for the tests. */
export class InkPageThumbnailLook {
  page: string = '';
  line: string = '';
  edge: string = '';
  number: string = '';
  title: string = '';
  ring: string = '';
  numberCurrent: string = '';
  checkFill: string = '';
  check: string = '';
  chevron: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkPageThumbnailLook {
    const look = new InkPageThumbnailLook();
    look.page = PageThumbnailTokens.page(c);
    look.line = PageThumbnailTokens.line(c);
    look.edge = PageThumbnailTokens.edge(c);
    look.number = PageThumbnailTokens.number(c);
    look.title = PageThumbnailTokens.title(c);
    look.ring = PageThumbnailTokens.ring(c);
    look.numberCurrent = PageThumbnailTokens.numberCurrent(c);
    look.checkFill = PageThumbnailTokens.checkFill(c);
    look.check = PageThumbnailTokens.check(c);
    look.chevron = PageThumbnailTokens.chevron(c);
    look.disabled = PageThumbnailTokens.disabled(c);
    look.focus = PageThumbnailTokens.focus(c);
    return look;
  }
}

/** The colors of Outline (design/elements/outline.json), one per element token. Pure, for the tests. */
export class InkOutlineLook {
  caption: string = '';
  heading: string = '';
  page: string = '';
  disclosure: string = '';
  indent: string = '';
  currentFill: string = '';
  currentEdge: string = '';
  currentText: string = '';
  cover: string = '';
  track: string = '';
  progress: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkOutlineLook {
    const look = new InkOutlineLook();
    look.caption = OutlineTokens.caption(c);
    look.heading = OutlineTokens.heading(c);
    look.page = OutlineTokens.page(c);
    look.disclosure = OutlineTokens.disclosure(c);
    look.indent = OutlineTokens.indent(c);
    look.currentFill = OutlineTokens.currentFill(c);
    look.currentEdge = OutlineTokens.currentEdge(c);
    look.currentText = OutlineTokens.currentText(c);
    look.cover = OutlineTokens.cover(c);
    look.track = OutlineTokens.track(c);
    look.progress = OutlineTokens.progress(c);
    look.disabled = OutlineTokens.disabled(c);
    look.focus = OutlineTokens.focus(c);
    return look;
  }
}

/** The colors of Zoom window (design/elements/zoom-window.json), one per element token. Pure, for the tests. */
export class InkZoomWindowLook {
  box: string = '';
  halo: string = '';
  panel: string = '';
  edge: string = '';
  area: string = '';
  areaEdge: string = '';
  line: string = '';
  icon: string = '';
  hover: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkZoomWindowLook {
    const look = new InkZoomWindowLook();
    look.box = ZoomWindowTokens.box(c);
    look.halo = ZoomWindowTokens.halo(c);
    look.panel = ZoomWindowTokens.panel(c);
    look.edge = ZoomWindowTokens.edge(c);
    look.area = ZoomWindowTokens.area(c);
    look.areaEdge = ZoomWindowTokens.areaEdge(c);
    look.line = ZoomWindowTokens.line(c);
    look.icon = ZoomWindowTokens.icon(c);
    look.hover = ZoomWindowTokens.hover(c);
    look.disabled = ZoomWindowTokens.disabled(c);
    look.focus = ZoomWindowTokens.focus(c);
    return look;
  }
}

/** The colors of Lasso selection (design/elements/lasso-selection.json), one per element token. Pure, for the tests. */
export class InkLassoSelectionLook {
  line: string = '';
  halo: string = '';
  handle: string = '';
  handleEdge: string = '';
  handleActive: string = '';
  chip: string = '';
  chipLabel: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkLassoSelectionLook {
    const look = new InkLassoSelectionLook();
    look.line = LassoSelectionTokens.line(c);
    look.halo = LassoSelectionTokens.halo(c);
    look.handle = LassoSelectionTokens.handle(c);
    look.handleEdge = LassoSelectionTokens.handleEdge(c);
    look.handleActive = LassoSelectionTokens.handleActive(c);
    look.chip = LassoSelectionTokens.chip(c);
    look.chipLabel = LassoSelectionTokens.chipLabel(c);
    look.focus = LassoSelectionTokens.focus(c);
    return look;
  }
}

/** The colors of Ruler (design/elements/ruler.json), one per element token. Pure, for the tests. */
export class InkRulerLook {
  body: string = '';
  mark: string = '';
  chip: string = '';
  chipLabel: string = '';
  focusPage: string = '';
  panel: string = '';
  panelEdge: string = '';
  field: string = '';
  fieldEdge: string = '';
  text: string = '';
  muted: string = '';
  optionEdge: string = '';
  selected: string = '';
  selectedEdge: string = '';
  selectedText: string = '';
  action: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkRulerLook {
    const look = new InkRulerLook();
    look.body = RulerTokens.body(c);
    look.mark = RulerTokens.mark(c);
    look.chip = RulerTokens.chip(c);
    look.chipLabel = RulerTokens.chipLabel(c);
    look.focusPage = RulerTokens.focusPage(c);
    look.panel = RulerTokens.panel(c);
    look.panelEdge = RulerTokens.panelEdge(c);
    look.field = RulerTokens.field(c);
    look.fieldEdge = RulerTokens.fieldEdge(c);
    look.text = RulerTokens.text(c);
    look.muted = RulerTokens.muted(c);
    look.optionEdge = RulerTokens.optionEdge(c);
    look.selected = RulerTokens.selected(c);
    look.selectedEdge = RulerTokens.selectedEdge(c);
    look.selectedText = RulerTokens.selectedText(c);
    look.action = RulerTokens.action(c);
    look.disabled = RulerTokens.disabled(c);
    look.focus = RulerTokens.focus(c);
    return look;
  }
}

/** The colors of Guide line (design/elements/guide-line.json), one per element token. Pure, for the tests. */
export class InkGuideLineLook {
  line: string = '';
  halo: string = '';
  handle: string = '';
  handleIcon: string = '';
  chip: string = '';
  chipLabel: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkGuideLineLook {
    const look = new InkGuideLineLook();
    look.line = GuideLineTokens.line(c);
    look.halo = GuideLineTokens.halo(c);
    look.handle = GuideLineTokens.handle(c);
    look.handleIcon = GuideLineTokens.handleIcon(c);
    look.chip = GuideLineTokens.chip(c);
    look.chipLabel = GuideLineTokens.chipLabel(c);
    look.focus = GuideLineTokens.focus(c);
    return look;
  }
}

/** The colors of Laser pointer (design/elements/laser-pointer.json), one per element token. Pure, for the tests. */
export class InkLaserPointerLook {
  halo: string = '';

  static of(c: ThemeColors): InkLaserPointerLook {
    const look = new InkLaserPointerLook();
    look.halo = LaserPointerTokens.halo(c);
    return look;
  }
}

/** The colors of Finger chip (design/elements/finger-chip.json), one per element token. Pure, for the tests. */
export class InkFingerChipLook {
  pill: string = '';
  label: string = '';
  halo: string = '';
  ring: string = '';

  static of(c: ThemeColors): InkFingerChipLook {
    const look = new InkFingerChipLook();
    look.pill = FingerChipTokens.pill(c);
    look.label = FingerChipTokens.label(c);
    look.halo = FingerChipTokens.halo(c);
    look.ring = FingerChipTokens.ring(c);
    return look;
  }
}

/** The colors of Text box (design/elements/text-box.json), one per element token. Pure, for the tests. */
export class InkTextBoxLook {
  frame: string = '';
  handle: string = '';
  cursor: string = '';
  offer: string = '';
  offerLabel: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkTextBoxLook {
    const look = new InkTextBoxLook();
    look.frame = TextBoxTokens.frame(c);
    look.handle = TextBoxTokens.handle(c);
    look.cursor = TextBoxTokens.cursor(c);
    look.offer = TextBoxTokens.offer(c);
    look.offerLabel = TextBoxTokens.offerLabel(c);
    look.focus = TextBoxTokens.focus(c);
    return look;
  }
}

/** The colors of Table (design/elements/table.json), one per element token. Pure, for the tests. */
export class InkTableLook {
  selected: string = '';
  cursor: string = '';
  add: string = '';
  addIcon: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkTableLook {
    const look = new InkTableLook();
    look.selected = TableTokens.selected(c);
    look.cursor = TableTokens.cursor(c);
    look.add = TableTokens.add(c);
    look.addIcon = TableTokens.addIcon(c);
    look.focus = TableTokens.focus(c);
    return look;
  }
}

/** The colors of Link chip (design/elements/link-chip.json), one per element token. Pure, for the tests. */
export class InkLinkChipLook {
  fill: string = '';
  edge: string = '';
  text: string = '';
  pressedFill: string = '';
  pressedText: string = '';
  pill: string = '';
  pillText: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkLinkChipLook {
    const look = new InkLinkChipLook();
    look.fill = LinkChipTokens.fill(c);
    look.edge = LinkChipTokens.edge(c);
    look.text = LinkChipTokens.text(c);
    look.pressedFill = LinkChipTokens.pressedFill(c);
    look.pressedText = LinkChipTokens.pressedText(c);
    look.pill = LinkChipTokens.pill(c);
    look.pillText = LinkChipTokens.pillText(c);
    look.focus = LinkChipTokens.focus(c);
    return look;
  }
}

/** The colors of Whiteboard minimap (design/elements/whiteboard-minimap.json), one per element token. Pure, for the tests. */
export class InkWhiteboardMinimapLook {
  fill: string = '';
  edge: string = '';
  content: string = '';
  frame: string = '';
  zoom: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkWhiteboardMinimapLook {
    const look = new InkWhiteboardMinimapLook();
    look.fill = WhiteboardMinimapTokens.fill(c);
    look.edge = WhiteboardMinimapTokens.edge(c);
    look.content = WhiteboardMinimapTokens.content(c);
    look.frame = WhiteboardMinimapTokens.frame(c);
    look.zoom = WhiteboardMinimapTokens.zoom(c);
    look.disabled = WhiteboardMinimapTokens.disabled(c);
    look.focus = WhiteboardMinimapTokens.focus(c);
    return look;
  }
}

/** The colors of Connector (design/elements/connector.json), one per element token. Pure, for the tests. */
export class InkConnectorLook {
  labelPlate: string = '';
  pointFill: string = '';
  point: string = '';
  pointActive: string = '';
  handle: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkConnectorLook {
    const look = new InkConnectorLook();
    look.labelPlate = ConnectorTokens.labelPlate(c);
    look.pointFill = ConnectorTokens.pointFill(c);
    look.point = ConnectorTokens.point(c);
    look.pointActive = ConnectorTokens.pointActive(c);
    look.handle = ConnectorTokens.handle(c);
    look.focus = ConnectorTokens.focus(c);
    return look;
  }
}

/** The colors of Tape strip (design/elements/tape-strip.json), one per element token. Pure, for the tests. */
export class InkTapeStripLook {
  numberPlate: string = '';
  number: string = '';
  peeledEdge: string = '';
  focus: string = '';
  cover: string = '';
  coverNumber: string = '';

  static of(c: ThemeColors): InkTapeStripLook {
    const look = new InkTapeStripLook();
    look.numberPlate = TapeStripTokens.numberPlate(c);
    look.number = TapeStripTokens.number(c);
    look.peeledEdge = TapeStripTokens.peeledEdge(c);
    look.focus = TapeStripTokens.focus(c);
    look.cover = TapeStripTokens.cover(c);
    look.coverNumber = TapeStripTokens.coverNumber(c);
    return look;
  }
}

/** The colors of Presence cursor (design/elements/presence-cursor.json), one per element token. Pure, for the tests. */
export class InkPresenceCursorLook {
  pointerEdge: string = '';
  tag: string = '';
  nameColor: string = '';
  bar: string = '';
  barEdge: string = '';
  avatar: string = '';
  initial: string = '';
  avatarEdgeOffline: string = '';
  who: string = '';
  where: string = '';
  offline: string = '';
  follow: string = '';
  followingFill: string = '';
  followingEdge: string = '';
  followingLabel: string = '';
  disabled: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkPresenceCursorLook {
    const look = new InkPresenceCursorLook();
    look.pointerEdge = PresenceCursorTokens.pointerEdge(c);
    look.tag = PresenceCursorTokens.tag(c);
    look.nameColor = PresenceCursorTokens.nameColor(c);
    look.bar = PresenceCursorTokens.bar(c);
    look.barEdge = PresenceCursorTokens.barEdge(c);
    look.avatar = PresenceCursorTokens.avatar(c);
    look.initial = PresenceCursorTokens.initial(c);
    look.avatarEdgeOffline = PresenceCursorTokens.avatarEdgeOffline(c);
    look.who = PresenceCursorTokens.who(c);
    look.where = PresenceCursorTokens.where(c);
    look.offline = PresenceCursorTokens.offline(c);
    look.follow = PresenceCursorTokens.follow(c);
    look.followingFill = PresenceCursorTokens.followingFill(c);
    look.followingEdge = PresenceCursorTokens.followingEdge(c);
    look.followingLabel = PresenceCursorTokens.followingLabel(c);
    look.disabled = PresenceCursorTokens.disabled(c);
    look.focus = PresenceCursorTokens.focus(c);
    return look;
  }
}

/** The colors of Sticky note (design/elements/sticky-note.json), one per element token. Pure, for the tests. */
export class InkStickyNoteLook {
  handle: string = '';
  handleRing: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkStickyNoteLook {
    const look = new InkStickyNoteLook();
    look.handle = StickyNoteTokens.handle(c);
    look.handleRing = StickyNoteTokens.handleRing(c);
    look.focus = StickyNoteTokens.focus(c);
    return look;
  }
}

/** The colors of Video on the page (design/elements/video-on-page.json), one per element token. Pure, for the tests. */
export class InkVideoOnPageLook {
  plate: string = '';
  icon: string = '';
  time: string = '';
  track: string = '';
  played: string = '';
  elapsed: string = '';
  linkChip: string = '';
  linkText: string = '';
  message: string = '';
  action: string = '';
  disabled: string = '';
  handle: string = '';
  handleRing: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkVideoOnPageLook {
    const look = new InkVideoOnPageLook();
    look.plate = VideoOnPageTokens.plate(c);
    look.icon = VideoOnPageTokens.icon(c);
    look.time = VideoOnPageTokens.time(c);
    look.track = VideoOnPageTokens.track(c);
    look.played = VideoOnPageTokens.played(c);
    look.elapsed = VideoOnPageTokens.elapsed(c);
    look.linkChip = VideoOnPageTokens.linkChip(c);
    look.linkText = VideoOnPageTokens.linkText(c);
    look.message = VideoOnPageTokens.message(c);
    look.action = VideoOnPageTokens.action(c);
    look.disabled = VideoOnPageTokens.disabled(c);
    look.handle = VideoOnPageTokens.handle(c);
    look.handleRing = VideoOnPageTokens.handleRing(c);
    look.focus = VideoOnPageTokens.focus(c);
    return look;
  }
}

/** The colors of Live math answer (design/elements/live-math-answer.json), one per element token. Pure, for the tests. */
export class InkLiveMathAnswerLook {
  answer: string = '';
  ring: string = '';
  pageFocus: string = '';
  problemPlate: string = '';
  problem: string = '';
  label: string = '';
  card: string = '';
  cardEdge: string = '';
  result: string = '';
  working: string = '';
  chip: string = '';
  chipText: string = '';
  step: string = '';
  stepDisabled: string = '';
  action: string = '';
  pill: string = '';
  pillText: string = '';
  focus: string = '';

  static of(c: ThemeColors): InkLiveMathAnswerLook {
    const look = new InkLiveMathAnswerLook();
    // Ali's decision 5 (26 Nov 2026): the answer in ink blue (answer-ink), darker in the high-contrast and e-ink themes.
    look.answer = LiveMathAnswerTokens.answer(c);
    look.ring = LiveMathAnswerTokens.ring(c);
    look.pageFocus = LiveMathAnswerTokens.pageFocus(c);
    look.problemPlate = LiveMathAnswerTokens.problemPlate(c);
    look.problem = LiveMathAnswerTokens.problem(c);
    look.label = LiveMathAnswerTokens.label(c);
    look.card = LiveMathAnswerTokens.card(c);
    look.cardEdge = LiveMathAnswerTokens.cardEdge(c);
    look.result = LiveMathAnswerTokens.result(c);
    look.working = LiveMathAnswerTokens.working(c);
    look.chip = LiveMathAnswerTokens.chip(c);
    look.chipText = LiveMathAnswerTokens.chipText(c);
    look.step = LiveMathAnswerTokens.step(c);
    look.stepDisabled = LiveMathAnswerTokens.stepDisabled(c);
    look.action = LiveMathAnswerTokens.action(c);
    look.pill = LiveMathAnswerTokens.pill(c);
    look.pillText = LiveMathAnswerTokens.pillText(c);
    look.focus = LiveMathAnswerTokens.focus(c);
    return look;
  }
}

/** The colors of Formula and graph (design/elements/formula-graph.json), one per element token. Pure, for the tests. */
export class InkFormulaGraphLook {
  sheet: string = '';
  text: string = '';
  label: string = '';
  preview: string = '';
  fieldEdge: string = '';
  error: string = '';
  action: string = '';
  disabled: string = '';
  track: string = '';
  fill: string = '';
  thumb: string = '';
  thumbEdge: string = '';
  focus: string = '';
  grid: string = '';
  handle: string = '';
  handleRing: string = '';

  static of(c: ThemeColors): InkFormulaGraphLook {
    const look = new InkFormulaGraphLook();
    look.sheet = FormulaGraphTokens.sheet(c);
    look.text = FormulaGraphTokens.text(c);
    look.label = FormulaGraphTokens.label(c);
    look.preview = FormulaGraphTokens.preview(c);
    look.fieldEdge = FormulaGraphTokens.fieldEdge(c);
    look.error = FormulaGraphTokens.error(c);
    look.action = FormulaGraphTokens.action(c);
    look.disabled = FormulaGraphTokens.disabled(c);
    look.track = FormulaGraphTokens.track(c);
    look.fill = FormulaGraphTokens.fill(c);
    look.thumb = FormulaGraphTokens.thumb(c);
    look.thumbEdge = FormulaGraphTokens.thumbEdge(c);
    look.focus = FormulaGraphTokens.focus(c);
    look.grid = FormulaGraphTokens.grid(c);
    look.handle = FormulaGraphTokens.handle(c);
    look.handleRing = FormulaGraphTokens.handleRing(c);
    return look;
  }
}
