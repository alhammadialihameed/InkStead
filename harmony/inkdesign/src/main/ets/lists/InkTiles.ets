// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import {
  CoverPickerTokens,
  FolderLookPickerTokens,
  NotebookTileTokens,
  QuickCaptureTokens,
  TemplateTileTokens
} from '../ElementTokens';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkRadioCard, InkRadioStack, InkSelectedColumn } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import { inkIsSet } from '../feedback/InkNotices';

/** The colors of a Notebook tile (design/elements/notebook-tile.json). Pure, for the tests. */
export class InkNotebookTileLook {
  page: string = '';
  line: string = '';
  edge: string = '';
  title: string = '';
  meta: string = '';
  badgeFill: string = '';
  badge: string = '';
  newFill: string = '';
  newText: string = '';
  addEdge: string = '';
  add: string = '';
  selectFill: string = '';
  selectEdge: string = '';
  selected: string = '';
  check: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkNotebookTileLook {
    const look = new InkNotebookTileLook();
    look.page = NotebookTileTokens.page(c);
    look.line = NotebookTileTokens.line(c);
    look.edge = NotebookTileTokens.edge(c);
    look.title = NotebookTileTokens.title(c);
    look.meta = NotebookTileTokens.meta(c);
    look.badgeFill = NotebookTileTokens.badgeFill(c);
    look.badge = NotebookTileTokens.badge(c);
    look.newFill = NotebookTileTokens.newFill(c);
    look.newText = NotebookTileTokens.newColor(c);
    look.addEdge = NotebookTileTokens.addEdge(c);
    look.add = NotebookTileTokens.add(c);
    look.selectFill = NotebookTileTokens.selectFill(c);
    look.selectEdge = NotebookTileTokens.selectEdge(c);
    look.selected = NotebookTileTokens.selected(c);
    look.check = NotebookTileTokens.check(c);
    look.disabled = NotebookTileTokens.disabled(c);
    return look;
  }
}

/**
 * Notebook tile (group 4, element 3): one item in the library grid: its cover (the screen's
 * `cover`: the first page, a colored cover, a PDF's page, a folder), a badge on it, the title and
 * its status line. In select mode the round mark at the corner, filled with the check and the
 * accent ring when chosen. HarmonyOS ladder step: none, our own tile in a GridItem; the screen adds
 * bindContextMenu for the long press. `add` draws the dashed New notebook tile instead.
 */
@Component
export struct InkNotebookTile {
  @Prop title: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop badge: ResourceStr = '';
  @Prop isNew: boolean = false;
  @Prop newLabel: ResourceStr = $r('app.string.ink_tile_new');
  @Prop selecting: boolean = false;
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop add: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam cover: () => void = this.plainCover;
  onTap: () => void = () => {};

  @Builder
  plainCover() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor(this.look().page)
  }

  build() {
    Column({ space: Spacing.s2 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.add) {
          Stack() {
            InkIcon({ path: 'M 12 5 L 12 19 M 5 12 L 19 12', color: this.look().add, iconSize: 28 })
          }
          .width('100%')
          .height('100%')
          .border({ width: 1.5, color: this.look().addEdge, style: BorderStyle.Dashed })
          .borderRadius(Radius.m)
        } else {
          Stack() {
            this.cover()
          }
          .width('100%')
          .height('100%')
          .borderRadius(Radius.m)
          .clip(true)
          // The tile is tapped: its edge must be seen, so outlineStrong (3.8:1), not `outline` (1.3:1), which is
          // decoration only (contrast audit).
          .border({ width: this.selected ? 2.5 : 1,
            color: this.selected ? this.look().selected : InkTheme.colors(this.mode()).outlineStrong })
        }
        if (this.isNew) {
          Text(this.newLabel)
            .fontSize(TypeSize.caption)
            .fontWeight(FontWeights.caption)
            .fontColor(this.look().newText)
            .backgroundColor(this.look().newFill)
            .borderRadius(Radius.full)
            .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
            .margin(Spacing.s1)
        } else if (inkIsSet(this.badge)) {
          Text(this.badge)
            .fontSize(TypeSize.caption)
            .fontColor(this.look().badge)
            .backgroundColor(this.look().badgeFill)
            .borderRadius(Radius.full)
            .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
            .margin(Spacing.s1)
        }
        if (this.selecting && !this.add) {
          Stack() {
            if (this.selected) {
              InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 16 })
            }
          }
          .width(26)
          .height(26)
          .borderRadius(Radius.full)
          .backgroundColor(this.selected ? this.look().selected : this.look().selectFill)
          .border({ width: 1.5, color: this.selected ? this.look().selected : this.look().selectEdge })
          .margin(Spacing.s1)
        }
      }
      .width('100%')
      .aspectRatio(0.77)
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.available ? this.look().title : this.look().disabled)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (inkIsSet(this.meta)) {
          Text(this.meta)
            .fontSize(TypeSize.caption)
            .fontColor(this.available ? this.look().meta : this.look().disabled)
            .maxLines(1)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
    .width('100%')
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    // A button; "selected" only in Select mode.
    .attributeModifier(new InkSelectedColumn(this.selecting && !this.add ? this.selected : undefined))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkNotebookTileLook {
    return InkNotebookTileLook.of(InkTheme.colors(this.mode()));
  }
}

/** The colors of a picker's swatch: Cover picker and Folder look picker. Pure, for the tests. */
export class InkSwatchLook {
  edge: string = '';
  ring: string = '';
  check: string = '';
  gap: string = '';
  tile: string = '';
  symbol: string = '';
  selectedFill: string = '';
  selectedSymbol: string = '';
  label: string = '';

  static cover(c: ThemeColors): InkSwatchLook {
    const look = new InkSwatchLook();
    look.edge = CoverPickerTokens.edge(c);
    look.ring = CoverPickerTokens.ring(c);
    look.check = CoverPickerTokens.check(c);
    look.gap = CoverPickerTokens.gap(c);
    look.tile = CoverPickerTokens.photoFill(c);
    look.symbol = CoverPickerTokens.photoIcon(c);
    look.selectedFill = CoverPickerTokens.photoFill(c);
    look.selectedSymbol = CoverPickerTokens.photoIcon(c);
    look.label = CoverPickerTokens.label(c);
    return look;
  }

  static folder(c: ThemeColors): InkSwatchLook {
    const look = new InkSwatchLook();
    look.edge = FolderLookPickerTokens.edge(c);
    look.ring = FolderLookPickerTokens.ring(c);
    look.check = FolderLookPickerTokens.check(c);
    look.gap = FolderLookPickerTokens.gap(c);
    look.tile = FolderLookPickerTokens.tile(c);
    look.symbol = FolderLookPickerTokens.symbol(c);
    look.selectedFill = FolderLookPickerTokens.selectedFill(c);
    look.selectedSymbol = FolderLookPickerTokens.selectedSymbol(c);
    look.label = FolderLookPickerTokens.label(c);
    return look;
  }
}

/**
 * A swatch of the Cover picker (group 4, element 4) and the Folder look picker (element 5): a color
 * (`fill`) or a symbol (`symbol`, a path), its edge, and when chosen the accent ring outside a gap
 * with the check. HarmonyOS ladder step: none, a GridItem with the radio role; `label` is what the
 * screen reader says ("Red, radio button, selected").
 */
@Component
export struct InkSwatch {
  @Prop fill: string = '';
  @Prop symbol: string = '';
  @Prop label: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop folder: boolean = false;
  @Prop swatchSize: number = 44;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Stack() {
      Stack() {
        if (this.symbol.length > 0) {
          InkIcon({ path: this.symbol, color: this.selected ? this.look().selectedSymbol : this.look().symbol })
        } else if (this.selected) {
          InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 18 })
        }
      }
      .width(this.swatchSize)
      .height(this.swatchSize)
      .borderRadius(Radius.full)
      .backgroundColor(this.fill.length > 0 ? this.fill : (this.selected ? this.look().selectedFill : this.look().tile))
      .border({ width: 1, color: this.look().edge })
    }
    .width(this.swatchSize + 8)
    .height(this.swatchSize + 8)
    .borderRadius(Radius.full)
    .border(this.selected ? { width: 2, color: this.look().ring } : { width: 0 })
    .backgroundColor(this.selected ? this.look().gap : '#00000000')
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkRadioStack(this.selected))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSwatchLook {
    const c = InkTheme.colors(this.mode());
    return this.folder ? InkSwatchLook.folder(c) : InkSwatchLook.cover(c);
  }
}

/** The colors of a Quick capture tile (design/elements/quick-capture.json). Pure, for the tests. */
export class InkQuickCaptureLook {
  tile: string = '';
  edge: string = '';
  icon: string = '';
  title: string = '';
  line: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkQuickCaptureLook {
    const look = new InkQuickCaptureLook();
    look.tile = QuickCaptureTokens.tile(c);
    look.edge = QuickCaptureTokens.edge(c);
    look.icon = QuickCaptureTokens.icon(c);
    look.title = QuickCaptureTokens.title(c);
    look.line = QuickCaptureTokens.line(c);
    look.disabled = QuickCaptureTokens.disabled(c);
    return look;
  }
}

/**
 * Quick capture (group 4, element 9), one tile: Notebook, Note or Whiteboard at the top of the New
 * sheet: its icon, its name and one line. HarmonyOS ladder step: none, a Column with the button
 * role. `asRow` lays it out as a row (phones, large text).
 */
@Component
export struct InkQuickCaptureTile {
  @Prop icon: string = '';
  @Prop title: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop asRow: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Flex({ direction: this.asRow ? FlexDirection.Row : FlexDirection.Column,
      alignItems: this.asRow ? ItemAlign.Center : ItemAlign.Start }) {
      InkIcon({ path: this.icon, color: this.available ? this.look().icon : this.look().disabled, iconSize: 28 })
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.available ? this.look().title : this.look().disabled)
        if (inkIsSet(this.line)) {
          Text(this.line)
            .fontSize(TypeSize.footnote)
            .fontColor(this.available ? this.look().line : this.look().disabled)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .margin(this.asRow ? { start: LengthMetrics.vp(Spacing.s3) } : { top: LengthMetrics.vp(Spacing.s2) })
    }
    .padding(Spacing.s3)
    .backgroundColor(this.look().tile)
    .border({ width: 1, color: this.available ? this.look().edge : this.look().disabled })
    .borderRadius(Radius.l)
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkQuickCaptureLook {
    return InkQuickCaptureLook.of(InkTheme.colors(this.mode()));
  }
}

/** The colors of a Template tile (design/elements/template-tile.json). Pure, for the tests. */
export class InkTemplateTileLook {
  page: string = '';
  line: string = '';
  edge: string = '';
  name: string = '';
  card: string = '';
  cardTitle: string = '';
  cardLine: string = '';
  selectedFill: string = '';
  selectedText: string = '';
  ring: string = '';
  checkFill: string = '';
  check: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkTemplateTileLook {
    const look = new InkTemplateTileLook();
    look.page = TemplateTileTokens.page(c);
    look.line = TemplateTileTokens.line(c);
    look.edge = TemplateTileTokens.edge(c);
    look.name = TemplateTileTokens.nameColor(c);
    look.card = TemplateTileTokens.card(c);
    look.cardTitle = TemplateTileTokens.cardTitle(c);
    look.cardLine = TemplateTileTokens.cardLine(c);
    look.selectedFill = TemplateTileTokens.selectedFill(c);
    look.selectedText = TemplateTileTokens.selectedText(c);
    look.ring = TemplateTileTokens.ring(c);
    look.checkFill = TemplateTileTokens.checkFill(c);
    look.check = TemplateTileTokens.check(c);
    look.disabled = TemplateTileTokens.disabled(c);
    return look;
  }
}

/**
 * Template tile (group 4, element 10): one template to choose: a paper template's small page (the
 * screen's `preview`) with its name, or a Markdown template's card; the chosen one has the accent
 * ring and the check badge, its name on the accent container. HarmonyOS ladder step: none, a Column
 * with the radio role. The screen reader says "Lined, selected".
 */
@Component
export struct InkTemplateTile {
  @Prop name: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop card: boolean = false;
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam preview: () => void = this.plainPage;
  onChoose: () => void = () => {};

  @Builder
  plainPage() {
    Column({ space: 6 }) {
      ForEach([0, 1, 2, 3, 4], (i: number) => {
        Row().width('80%').height(1).backgroundColor(this.look().line)
      }, (i: number) => `${i}`)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.look().page)
  }

  build() {
    Column({ space: Spacing.s1 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.card) {
          Column({ space: 2 }) {
            Text(this.name)
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.headline)
              .fontColor(this.look().cardTitle)
            Text(this.line)
              .fontSize(TypeSize.caption)
              .fontColor(this.look().cardLine)
              .maxLines(3)
          }
          .alignItems(HorizontalAlign.Start)
          .padding(Spacing.s2)
          .width('100%')
          .height('100%')
          .backgroundColor(this.look().card)
        } else {
          this.preview()
        }
        if (this.selected) {
          Stack() {
            InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 14 })
          }
          .width(22)
          .height(22)
          .borderRadius(Radius.full)
          .backgroundColor(this.look().checkFill)
          .margin(Spacing.s1)
        }
      }
      .width('100%')
      .aspectRatio(this.card ? 1.2 : 0.77)
      .borderRadius(Radius.m)
      .clip(true)
      .border({ width: this.selected ? 2.5 : 1, color: this.selected ? this.look().ring : this.look().edge })
      if (!this.card) {
        Text(this.name)
          .fontSize(TypeSize.footnote)
          .fontColor(!this.available ? this.look().disabled :
            (this.selected ? this.look().selectedText : this.look().name))
          .backgroundColor(this.selected ? this.look().selectedFill : '#00000000')
          .borderRadius(Radius.full)
          .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
      }
    }
    .width('100%')
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.name))
    .attributeModifier(new InkRadioCard(this.selected))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkTemplateTileLook {
    return InkTemplateTileLook.of(InkTheme.colors(this.mode()));
  }
}
