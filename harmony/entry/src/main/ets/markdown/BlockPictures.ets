// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { InkIcon } from '../components/InkIcon';
import { ReadingFont } from '../design/ReadingFont';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { solidMix } from '../design/ColorMix';

// What a rich block looks like in the live view when the caret is elsewhere (MD-16, MD-17,
// MD-18, MD-19). These builders are drawn once into a bitmap (componentSnapshot) that the editor
// puts in place of the block's source; tapping the picture puts the caret back in the source.

export class PictureLine {
  text: string;
  key: string;

  constructor(text: string, key: string) {
    this.text = text;
    this.key = key;
  }
}

export class PictureColumn {
  lines: PictureLine[] = [];
  weight: number = 1;
  key: string = '';
}

/** Everything a picture needs; the editor fills the fields its kind uses. */
export class BlockPictureData {
  kind: string = 'div';
  width: number = 600;
  colors: ThemeColors;
  title: string = '';
  /** Callout: icon path and '#RRGGBB'. */
  icon: string = '';
  color: string = '#027AFF'; // ink-content: a callout's default color, part of the note's Markdown
  /** -1 folded, 0 not foldable, 1 open. */
  fold: number = 0;
  lines: PictureLine[] = [];
  columns: PictureColumn[] = [];
  /** Columns under each other on narrow screens (setting markdown.stackColumns). */
  stack: boolean = false;
  /** Ink block: the SVG as a file:// URI. */
  image: string = '';
  imageHeight: number = 160;
  /** Base block: a few rows of the first view, already as text. */
  rows: PictureLine[] = [];
  caption: string = '';
  /** A chip of the note's property line (flow 3): its colors; the label is the title. */
  chipBg: string = '';
  chipFg: string = '';

  constructor(colors: ThemeColors) {
    this.colors = colors;
  }
}

function lineKeys(lines: string[], prefix: string): PictureLine[] {
  return lines.map((t: string, i: number): PictureLine => new PictureLine(t, `${prefix}${i}`));
}

export function pictureLines(lines: string[]): PictureLine[] {
  return lineKeys(lines, 'l');
}

@Builder
function bodyLines(lines: PictureLine[], colors: ThemeColors) {
  Column({ space: 2 }) {
    ForEach(lines, (l: PictureLine) => {
      Text(l.text.length > 0 ? l.text : ' ')
        .fontSize(TypeSize.mdBody)
        .fontFamily(ReadingFont.REGULAR)
        .fontColor(colors.onSurface)
        .width('100%')
        .textAlign(TextAlign.Start)
    }, (l: PictureLine) => l.key)
  }
  .width('100%')
  .alignItems(HorizontalAlign.Start)
}

@Builder
export function calloutPicture(d: BlockPictureData) {
  Column({ space: Spacing.s2 }) {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: d.icon, color: d.color, iconSize: 18 })
      Text(d.title)
        .fontSize(TypeSize.mdBody)
        .fontWeight(FontWeights.title)
        .fontFamily(ReadingFont.family(FontWeights.title, false))
        .fontColor(d.color)
        .layoutWeight(1)
        .textAlign(TextAlign.Start)
      if (d.fold !== 0) {
        InkIcon({ path: d.fold < 0 ? KIcons.next : KIcons.expand, color: d.color, iconSize: 16, directional: true })
      }
    }
    .width('100%')
    if (d.fold >= 0 && d.lines.length > 0) {
      bodyLines(d.lines, d.colors)
    }
  }
  .width(d.width)
  .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
  .backgroundColor(solidMix(d.color, d.colors.surface, 0.1))
  .borderRadius(Radius.m)
  .border({ width: { start: LengthMetrics.vp(3) }, color: { start: d.color } })
  .direction(Direction.Auto)
}

@Builder
export function columnsPicture(d: BlockPictureData) {
  if (d.stack) {
    Column({ space: Spacing.s3 }) {
      ForEach(d.columns, (c: PictureColumn) => {
        bodyLines(c.lines, d.colors)
      }, (c: PictureColumn) => c.key)
    }
    .width(d.width)
  } else {
    // Row follows the layout direction, so columns run right to left in Arabic (MD-17).
    Row({ space: Spacing.s4 }) {
      ForEach(d.columns, (c: PictureColumn) => {
        Column() {
          bodyLines(c.lines, d.colors)
        }
        .layoutWeight(c.weight)
        .alignItems(HorizontalAlign.Start)
      }, (c: PictureColumn) => c.key)
    }
    .width(d.width)
    .alignItems(VerticalAlign.Top)
    .direction(Direction.Auto)
  }
}

@Builder
export function divPicture(d: BlockPictureData) {
  Column({ space: Spacing.s1 }) {
    if (d.caption.length > 0) {
      Text(d.caption)
        .fontSize(TypeSize.caption)
        .fontColor(d.colors.onSurfaceMuted)
    }
    bodyLines(d.lines, d.colors)
  }
  .width(d.width)
  .padding(Spacing.s3)
  .alignItems(HorizontalAlign.Start)
  .borderRadius(Radius.m)
  .border({ width: 1, color: d.colors.outline })
}

@Builder
export function basePicture(d: BlockPictureData) {
  Column({ space: Spacing.s1 }) {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: KIcons.table, color: d.colors.accent, iconSize: 18 })
      Text(d.title)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.title)
        .fontColor(d.colors.onSurface)
        .layoutWeight(1)
      Text(d.caption)
        .fontSize(TypeSize.caption)
        .fontColor(d.colors.onSurfaceMuted)
    }
    .width('100%')
    ForEach(d.rows, (r: PictureLine) => {
      Text(r.text)
        .fontSize(TypeSize.footnote)
        .fontColor(d.colors.onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ top: 2, bottom: 2 })
        .border({ width: { top: 1 }, color: d.colors.outline })
    }, (r: PictureLine) => r.key)
  }
  .width(d.width)
  .padding(Spacing.s3)
  .borderRadius(Radius.m)
  .backgroundColor(d.colors.surfaceRaised)
  .border({ width: 1, color: d.colors.outline })
}

@Builder
export function inkPicture(d: BlockPictureData) {
  Image(d.image)
    .width(d.width)
    .height(d.imageHeight)
    .objectFit(ImageFit.Contain)
    .borderRadius(Radius.m)
    .backgroundColor(d.colors.page)
}

/** One chip of the property line under the note's title (flow 3, Write A1). */
@Builder
export function chipPicture(d: BlockPictureData) {
  Text(d.title)
    .fontSize(TypeSize.caption)
    .fontWeight(FontWeights.title)
    .fontColor(d.chipFg)
    .maxLines(1)
    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    .constraintSize({ minHeight: 24, maxWidth: d.width })
    .borderRadius(7)
    .backgroundColor(d.chipBg)
    .direction(Direction.Auto)
}

@Builder
export function blockPicture(d: BlockPictureData) {
  if (d.kind === 'chip') {
    chipPicture(d)
  } else if (d.kind === 'callout') {
    calloutPicture(d)
  } else if (d.kind === 'columns') {
    columnsPicture(d)
  } else if (d.kind === 'base' || d.kind === 'dataview') {
    basePicture(d)
  } else if (d.kind === 'inkblock') {
    inkPicture(d)
  } else {
    divPicture(d)
  }
}
