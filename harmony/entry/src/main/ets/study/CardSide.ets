// SPDX-License-Identifier: GPL-3.0-or-later

import { fileIo as fs } from '@kit.CoreFileKit';
import { InkLibrary, OcclusionMask, StudyCard } from 'libinkstead_ohos.so';
import { firstStrongIsRtl, folderOf } from '../common/Format';
import { appLibrary, libraryRootPath } from '../core/CoreBridge';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CardPiece, cardPieces, InlineRun, inlineRuns, scaledPath } from './StudyFormat';

/** The file of an embed, next to its note or from the library root; '' when it is not there. */
export function cardImageUri(target: string, notePath: string, revision: number = 0,
  lib: InkLibrary | undefined = undefined): string {
  const root = libraryRootPath();
  if (root.length === 0 || target.length === 0) {
    return '';
  }
  const folder = folderOf(notePath);
  const tries: string[] = folder.length > 0 ? [`${folder}/${target}`, target] : [target];
  // A deck quiz has no note to look next to: the library's links find the file.
  try {
    const linked = lib?.resolveLink(target, notePath);
    if (linked !== undefined && linked !== null && tries.indexOf(linked) < 0) {
      tries.push(linked);
    }
  } catch (e) {
    // No link of that name.
  }
  for (const rel of tries) {
    const abs = `${root}/${rel}`;
    try {
      if (fs.accessSync(abs)) {
        return revision > 0 ? `file://${abs}?v=${revision}` : `file://${abs}`;
      }
    } catch (e) {
      // Not readable: try the next place.
    }
  }
  return '';
}

/** One paragraph of a side, with its own text direction (an Arabic question, a Dutch answer). */
class Paragraph {
  key: string;
  runs: InlineRun[];
  rtl: boolean;

  constructor(key: string, text: string, cloze: boolean) {
    this.key = key;
    this.runs = inlineRuns(text, cloze);
    this.rtl = firstStrongIsRtl(text);
  }
}

class SidePiece {
  key: string;
  kind: string;
  image: string;
  paragraphs: Paragraph[];

  constructor(key: string, kind: string, image: string, paragraphs: Paragraph[]) {
    this.key = key;
    this.kind = kind;
    this.image = image;
    this.paragraphs = paragraphs;
  }
}

function sidePieces(markdown: string, notePath: string, cloze: boolean, revision: number,
  lib: InkLibrary | undefined): SidePiece[] {
  return cardPieces(markdown).map((p: CardPiece, i: number): SidePiece => {
    if (p.kind === 'image') {
      return new SidePiece(`${i}:${p.value}:${revision}`, 'image', cardImageUri(p.value, notePath, revision, lib), []);
    }
    const paragraphs = p.value.split('\n').map((line: string, j: number) => new Paragraph(`${i}.${j}`, line, cloze));
    return new SidePiece(`${i}:t`, 'text', '', paragraphs);
  });
}

/**
 * One side of a card: Markdown in the reading font, image embeds (handwriting snapshots as SVG,
 * pictures) drawn inline, and cloze gaps shown as a soft box or filled in. `prominent` is a front.
 */
@Component
export struct CardSide {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop @Watch('rebuild') markdown: string = '';
  @Prop notePath: string = '';
  @Prop prominent: boolean = true;
  @Prop cloze: boolean = false;
  /** On a deck tile of the shelf: centred, in the size of a headline. */
  @Prop tile: boolean = false;
  /** Bumped when the card's pictures were drawn again. */
  @Prop @Watch('rebuild') revision: number = 0;
  @State pieces: SidePiece[] = [];

  aboutToAppear(): void {
    this.rebuild();
  }

  rebuild(): void {
    let lib: InkLibrary | undefined = undefined;
    if (cardPieces(this.markdown).some((p: CardPiece) => p.kind === 'image')) {
      try {
        lib = appLibrary(getContext(this));
      } catch (e) {
        lib = undefined;
      }
    }
    this.pieces = sidePieces(this.markdown, this.notePath, this.cloze, this.revision, lib);
  }

  build() {
    Column({ space: Spacing.s3 }) {
      ForEach(this.pieces, (p: SidePiece) => {
        if (p.kind === 'image') {
          if (p.image.length > 0) {
            Image(p.image)
              .objectFit(ImageFit.Contain)
              .width('100%')
              .constraintSize({ maxHeight: this.prominent ? 220 : 180 })
              .backgroundColor(this.c().page)
              .borderRadius(Radius.s)
              .alt($r('app.string.study_handwriting'))
          } else {
            Text($r('app.string.study_handwriting'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
        } else {
          ForEach(p.paragraphs, (para: Paragraph) => {
            this.paragraph(para)
          }, (para: Paragraph) => para.key)
        }
      }, (p: SidePiece) => p.key)
    }
    .width('100%')
    .alignItems(this.tile ? HorizontalAlign.Center : HorizontalAlign.Start)
  }

  @Builder
  paragraph(para: Paragraph) {
    Text() {
      ForEach(para.runs, (r: InlineRun, i: number) => {
        Span(r.text)
          .fontFamily(r.code ? 'monospace' : ReadingFont.family(this.weight(r), r.italic))
          .fontWeight(this.weight(r))
          .fontColor(r.gap ? this.c().onAccentContainer : this.c().onSurface)
          .textBackgroundStyle({ color: r.gap ? this.c().accentContainer : Color.Transparent, radius: 4 })
      }, (r: InlineRun, i: number) => `${i}:${r.text}`)
    }
    .width('100%')
    // A question as the prototype sets it, an answer a little smaller, a tile a headline.
    .fontSize(this.tile ? 17 : this.prominent ? 28 : 22)
    .lineHeight(this.tile ? 23 : this.prominent ? 37 : 30)
    .direction(para.rtl ? Direction.Rtl : Direction.Ltr)
    .textAlign(this.tile ? TextAlign.Center : TextAlign.Start)
  }

  private weight(r: InlineRun): number {
    return r.bold ? 700 : 600;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** An occlusion card: the picture with its shapes covered, the asked one in red; turned, it comes off. */
@Component
export struct OcclusionPicture {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop card: StudyCard;
  @Prop revealed: boolean = false;
  @State boxWidth: number = 0;
  @State boxHeight: number = 0;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(cardImageUri(this.card.image ?? '', this.card.path, 0, appLibrary(getContext(this))))
        .objectFit(ImageFit.Fill)
        .width('100%')
        .onAreaChange((o: Area, n: Area) => {
          this.boxWidth = Number(n.width);
          this.boxHeight = Number(n.height);
        })
      ForEach(this.shown(), (m: OcclusionMask) => {
        if (m.shape === 'path') {
          Path()
            .commands(scaledPath(m.d, vp2px(this.boxWidth), vp2px(this.boxHeight)))
            .fill(this.maskColor(m))
            .fillOpacity(0.85)
            .width(this.boxWidth)
            .height(this.boxHeight)
        } else {
          // Tape A3: the covers are numbered, so "Shape 4 of 6" can be found on the picture.
          Stack() {
            if (m.height * this.boxHeight >= 14 && m.width * this.boxWidth >= 14) {
              Text(`${this.numberOf(m)}`).fontSize(TypeSize.caption).fontWeight(600).fontColor(this.onMask(m))
            }
          }
          .position({ x: m.x * this.boxWidth, y: m.y * this.boxHeight })
          .width(m.width * this.boxWidth)
          .height(m.height * this.boxHeight)
          .backgroundColor(this.maskColor(m))
          .opacity(0.85)
          .borderRadius(3)
        }
      }, (m: OcclusionMask) => `${m.id}:${this.revealed}:${this.boxWidth}`)
    }
    .width('100%')
    .constraintSize({ maxHeight: 360 })
    .backgroundColor(this.c().page)
    .borderRadius(Radius.s)
    .clip(true)
    .direction(Direction.Ltr)
  }

  private shown(): OcclusionMask[] {
    return this.card.masks.filter((m: OcclusionMask) => {
      const asked = m.id === this.card.asked;
      return !((this.revealed && asked) || (this.card.mode === 'hide-one-guess-one' && !asked));
    });
  }

  private numberOf(m: OcclusionMask): number {
    return this.card.masks.map((x: OcclusionMask) => x.id).sort((a: number, b: number) => a - b).indexOf(m.id) + 1;
  }

  /** The asked cover in danger, the others muted (as Android); drawn at 85 % so the picture's edges show. */
  private maskColor(m: OcclusionMask): string {
    return m.id === this.card.asked ? this.c().danger : this.c().onSurfaceMuted;
  }

  private onMask(m: OcclusionMask): string {
    return m.id === this.card.asked ? this.c().onDanger : this.c().surface;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
