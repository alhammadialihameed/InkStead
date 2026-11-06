// SPDX-License-Identifier: GPL-3.0-or-later

import { fileIo as fs } from '@kit.CoreFileKit';
import { PageCardMark, StudyCard } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { libraryRootPath } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { cardImageUri } from './CardSide';
import { Study } from './StudyCore';
import { strArgs } from './StudyText';

/*
 * "Source" in a review (flow 6 "Review" A3): the page a handwriting card was made from, beside
 * the card, with its strokes marked. A card typed in a note has no page to show.
 */

/** Where a handwriting card came from: the notebook and its page. */
export class CardSource {
  notebook: string;
  page: string;

  constructor(notebook: string, page: string) {
    this.notebook = notebook;
    this.page = page;
  }

  /** "Physics lab" for `School/Physics lab.ink`. */
  title(): string {
    const leaf = this.notebook.substring(this.notebook.lastIndexOf('/') + 1);
    return leaf.endsWith('.ink') ? leaf.substring(0, leaf.length - 4) : leaf;
  }

  /** The page as the core keeps it next to the notebook's pages, for drawing. */
  svg(): string {
    return `${this.notebook}/${this.page}.svg`;
  }
}

/** `Biology.ink#page=p-…`, or undefined for anything else. */
export function parseCardSource(link: string | null | undefined): CardSource | undefined {
  if (link === null || link === undefined) {
    return undefined;
  }
  const l = link.trim();
  const hash = l.indexOf('#page=');
  if (hash <= 0) {
    return undefined;
  }
  const notebook = l.substring(0, hash);
  let page = l.substring(hash + 6);
  const amp = page.indexOf('&');
  if (amp >= 0) {
    page = page.substring(0, amp);
  }
  if (!notebook.endsWith('.ink') || page.length === 0) {
    return undefined;
  }
  return new CardSource(notebook, page);
}

class BookPage {
  id: string = '';
  order: string = '';
}

class Book {
  pages: BookPage[] = [];
}

/** The page's number (from 1) in the notebook's `book.json`, or 0. */
export function pageNumber(bookJson: string, page: string): number {
  try {
    const book = JSON.parse(bookJson) as Book;
    const ids = (book.pages ?? []).slice()
      .sort((a: BookPage, b: BookPage) => a.order < b.order ? -1 : a.order > b.order ? 1 : 0)
      .map((p: BookPage) => p.id);
    const i = ids.indexOf(page);
    return i >= 0 ? i + 1 : 0;
  } catch (e) {
    return 0;
  }
}

class MarkBox {
  key: string;
  x: number;
  y: number;
  w: number;
  h: number;

  constructor(key: string, x: number, y: number, w: number, h: number) {
    this.key = key;
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }
}

@Component
export struct SourcePanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop @Watch('load') card: StudyCard;
  @State uri: string = '';
  @State pageW: number = 595.28;
  @State pageH: number = 841.89;
  @State number: number = 0;
  @State boxes: MarkBox[] = [];
  @State shownWidth: number = 0;
  onOpen: () => void = () => {
  };
  onClose: () => void = () => {
  };

  aboutToAppear(): void {
    this.load();
  }

  load(): void {
    const src = parseCardSource(this.card.source);
    if (src === undefined) {
      return;
    }
    const ctx = getContext(this);
    this.uri = cardImageUri(src.svg(), '');
    const root = libraryRootPath();
    try {
      const svg = fs.readTextSync(`${root}/${src.svg()}`);
      const m = /viewBox="0 0 ([0-9.]+) ([0-9.]+)"/.exec(svg);
      if (m !== null) {
        this.pageW = Number(m[1]);
        this.pageH = Number(m[2]);
      }
    } catch (e) {
      // The default A4 size.
    }
    try {
      this.number = pageNumber(fs.readTextSync(`${root}/${src.notebook}/book.json`), src.page);
    } catch (e) {
      this.number = 0;
    }
    try {
      const id = LibraryApi.of(ctx).item(src.notebook).notebookId ?? '';
      this.boxes = id.length === 0 ? [] : Study.of(ctx).pageCardMarks(id, src.page)
        .filter((m: PageCardMark) => m.block === this.card.block && m.bbox.length === 4)
        .map((m: PageCardMark, i: number) => new MarkBox(`${i}`, m.bbox[0], m.bbox[1], m.bbox[2] - m.bbox[0],
          m.bbox[3] - m.bbox[1]));
    } catch (e) {
      this.boxes = [];
    }
  }

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.rename, color: this.c().onSurfaceMuted, iconSize: 16 })
        Column() {
          Text(this.heading())
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
          Text($r('app.string.study_source_line')).fontSize(TypeSize.caption).fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        this.iconButton(IconPaths.link, $r('app.string.study_open_source'), 'studySourceOpen', () => this.onOpen())
        this.iconButton(IconPaths.close, $r('app.string.study_close'), 'studySourceClose', () => this.onClose())
      }
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s1, top: Spacing.s2, bottom: Spacing.s2 })

      Scroll() {
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.uri.length > 0) {
            Image(this.uri).objectFit(ImageFit.Fill).width('100%').height('100%')
          }
          // The card's strokes, boxed with a dashed line as in the prototype.
          ForEach(this.boxes, (b: MarkBox) => {
            Column()
              .position({ x: (b.x - 6) * this.pageScale(), y: (b.y - 6) * this.pageScale() })
              .width((b.w + 12) * this.pageScale())
              .height((b.h + 12) * this.pageScale())
              .border({ width: 1.5, color: this.c().accent, radius: 4, style: BorderStyle.Dashed })
          }, (b: MarkBox) => `${b.key}:${this.shownWidth}`)
        }
        .width('100%')
        .aspectRatio(this.pageW / this.pageH)
        .backgroundColor(this.c().page)
        .border({ width: 1, color: this.c().outline, radius: Radius.s })
        .clip(true)
        .direction(Direction.Ltr)
        .onAreaChange((o: Area, n: Area) => {
          this.shownWidth = Number(n.width);
        })
        .accessibilityText(strArgs(getContext(this), $r('app.string.study_source_page_label'),
          [parseCardSource(this.card.source)?.title() ?? '']))
        .accessibilityGroup(true)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s2 })
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surfaceSunken)
    .id('studySource')
  }

  @Builder
  iconButton(icon: string, label: Resource, id: string, action: () => void) {
    Button({ type: ButtonType.Circle }) {
      InkIcon({ path: icon, color: this.c().onSurface })
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .backgroundColor(Color.Transparent)
    .accessibilityText(label)
    .onClick(action)
    .id(id)
  }

  private pageScale(): number {
    return this.pageW > 0 ? this.shownWidth / this.pageW : 0;
  }

  private heading(): string {
    const ctx = getContext(this);
    const title = parseCardSource(this.card.source)?.title() ?? '';
    return this.number > 0 ? strArgs(ctx, $r('app.string.study_source_page'), [title, this.number]) :
      strArgs(ctx, $r('app.string.study_source_of'), [title]);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
