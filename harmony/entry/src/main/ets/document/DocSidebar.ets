// SPDX-License-Identifier: GPL-3.0-or-later

import { image } from '@kit.ImageKit';
import { LengthMetrics } from '@kit.ArkUI';
import { Highlight, OutlineEntry } from 'libinkstead_ohos.so';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { arkColor, currentOutlineIndex, hasChildren, highlightPage, visibleOutline } from './DocModel';
import { PdfSession } from './PdfSession';

// The reader's sidebar (DOC-04 step 1): Contents (the outline as a collapsible tree), Pages
// (thumbnails, rendered only when they scroll into view) and Annotations (highlights and notes
// by page). The EPUB reader uses the same Contents and Annotations lists without Pages.

@Component
export struct DocSidebar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  session: PdfSession | undefined = undefined;
  @Prop outline: OutlineEntry[] = [];
  @Prop highlights: Highlight[] = [];
  @Prop currentPage: number = 0;
  @Prop pageCount: number = 0;
  /** False for EPUB: no Pages tab. */
  @Prop showPages: boolean = true;
  /** EPUB: the href of the current chapter, to mark it in Contents. */
  @Prop currentHref: string = '';
  @State tab: number = 0;
  @State collapsed: number[] = [];
  onOpenEntry: (entry: OutlineEntry) => void = () => {
  };
  onOpenPage: (page: number) => void = () => {
  };
  onOpenHighlight: (h: Highlight) => void = () => {
  };

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        this.tabButton($r('app.string.doc_tab_contents'), 0)
        if (this.showPages) {
          this.tabButton($r('app.string.doc_tab_pages'), 1)
        }
        this.tabButton($r('app.string.doc_tab_annotations'), 2)
      }
      .width('100%')
      .padding(Spacing.s2)

      Divider().color(this.c().outline)

      if (this.tab === 0) {
        this.contents()
      } else if (this.tab === 1 && this.showPages) {
        this.pages()
      } else {
        this.annotations()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  @Builder
  tabButton(label: Resource, index: number) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(this.tab === index ? FontWeights.headline : FontWeights.footnote)
      .fontColor(this.tab === index ? this.c().onAccentContainer : this.c().onSurfaceMuted)
      .backgroundColor(this.tab === index ? this.c().accentContainer : Color.Transparent)
      .borderRadius(Radius.full)
      .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
      .onClick(() => {
        this.tab = index;
      })
      .accessibilityText(label)
  }

  @Builder
  contents() {
    if (this.outline.length === 0) {
      this.empty($r('app.string.doc_no_outline'))
    } else {
      List() {
        ForEach(visibleOutline(this.outline, new Set<number>(this.collapsed)), (i: number) => {
          ListItem() {
            this.outlineRow(i)
          }
        }, (i: number) => `${i}-${this.isCollapsed(i)}`)
      }
      .layoutWeight(1)
      .width('100%')
    }
  }

  @Builder
  outlineRow(i: number) {
    Row({ space: Spacing.s1 }) {
      if (hasChildren(this.outline, i)) {
        Text(this.isCollapsed(i) ? '▸' : '▾')
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width(20)
          .onClick(() => this.toggle(i))
      } else {
        Blank().width(20)
      }
      Text(this.outline[i].title)
        .fontSize(TypeSize.subhead)
        .fontWeight(this.isCurrent(i) ? FontWeights.headline : FontWeights.subhead)
        .fontColor(this.entryBroken(i) ? this.c().outlineStrong : this.c().onSurface)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.outline[i].page !== undefined && this.outline[i].page !== null) {
        Text(`${Number(this.outline[i].page) + 1}`)
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({
      start: LengthMetrics.vp(Spacing.s2 + Number(this.outline[i].level) * Spacing.s4),
      end: LengthMetrics.vp(Spacing.s3)
    })
    .backgroundColor(this.isCurrent(i) ? this.c().surfaceSunken : Color.Transparent)
    .enabled(!this.entryBroken(i))
    .onClick(() => this.onOpenEntry(this.outline[i]))
  }

  @Builder
  pages() {
    Grid() {
      ForEach(this.pageNumbers(), (page: number) => {
        GridItem() {
          DocThumbnail({
            session: this.session,
            page: page,
            current: page === this.currentPage,
            marked: this.highlights.some((h: Highlight) => highlightPage(h) === page)
          })
            .onClick(() => this.onOpenPage(page))
        }
      }, (page: number) => `${page}`)
    }
    .columnsTemplate('1fr 1fr')
    .columnsGap(Spacing.s3)
    .rowsGap(Spacing.s3)
    .padding(Spacing.s3)
    .cachedCount(4)
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  annotations() {
    if (this.highlights.length === 0) {
      this.empty($r('app.string.doc_no_annotations'))
    } else {
      List({ space: Spacing.s1 }) {
        ForEach(this.highlights, (h: Highlight) => {
          ListItem() {
            Row({ space: Spacing.s2 }) {
              Column()
                .width(4)
                .height('100%')
                .borderRadius(2)
                .backgroundColor(arkColor(h.color))
              Column({ space: 2 }) {
                if (highlightPage(h) >= 0) {
                  Text($r('app.string.doc_page_short', highlightPage(h) + 1))
                    .fontSize(TypeSize.caption)
                    .fontColor(this.c().onSurfaceMuted)
                }
                Text(h.quote)
                  .fontSize(TypeSize.subhead)
                  .fontColor(this.c().onSurface)
                  .maxLines(3)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (h.note.length > 0) {
                  Text(h.note)
                    .fontSize(TypeSize.footnote)
                    .fontColor(this.c().onSurfaceMuted)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding(Spacing.s3)
            .onClick(() => this.onOpenHighlight(h))
          }
        }, (h: Highlight) => `${h.id}-${h.color}-${h.note.length}`)
      }
      .layoutWeight(1)
      .width('100%')
    }
  }

  @Builder
  empty(message: Resource) {
    Text(message)
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .padding(Spacing.s6)
      .textAlign(TextAlign.Center)
      .width('100%')
  }

  private pageNumbers(): number[] {
    const out: number[] = [];
    for (let i = 0; i < this.pageCount; i++) {
      out.push(i);
    }
    return out;
  }

  private isCollapsed(i: number): boolean {
    return this.collapsed.indexOf(i) >= 0;
  }

  private toggle(i: number): void {
    this.collapsed = this.isCollapsed(i) ? this.collapsed.filter((x: number) => x !== i) : this.collapsed.concat([i]);
  }

  private isCurrent(i: number): boolean {
    if (this.currentHref.length > 0) {
      const href = this.outline[i].href ?? '';
      return href.length > 0 && href.split('#')[0] === this.currentHref;
    }
    return currentOutlineIndex(this.outline, this.currentPage) === i;
  }

  /** DOC-04: entries that point to a page that does not exist are grayed out. */
  private entryBroken(i: number): boolean {
    const e = this.outline[i];
    if (e.page !== undefined && e.page !== null) {
      return Number(e.page) < 0 || (this.pageCount > 0 && Number(e.page) >= this.pageCount);
    }
    return (e.href ?? '').length === 0;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

@Component
struct DocThumbnail {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  session: PdfSession | undefined = undefined;
  page: number = 0;
  @Prop current: boolean = false;
  @Prop marked: boolean = false;
  @State map: image.PixelMap | undefined = undefined;

  aboutToAppear(): void {
    this.session?.thumbnail(this.page, 240).then((m: image.PixelMap | undefined) => {
      this.map = m;
    });
  }

  build() {
    Column({ space: Spacing.s1 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.map !== undefined) {
          Image(this.map)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
        }
        if (this.marked) {
          Circle()
            .width(8)
            .height(8)
            .fill(this.c().accent)
            .margin(Spacing.s1)
        }
      }
      .width('100%')
      .aspectRatio(this.aspect())
      .backgroundColor(this.c().page)
      .border({ width: this.current ? 2 : 1, color: this.current ? this.c().accent : this.c().outline })
      .borderRadius(Radius.s)
      .clip(true)
      Text(`${this.page + 1}`)
        .fontSize(TypeSize.caption)
        .fontColor(this.current ? this.c().accent : this.c().onSurfaceMuted)
    }
    .accessibilityText(`${this.page + 1}`)
  }

  private aspect(): number {
    const size = this.session?.sizes[this.page];
    return size === undefined ? 0.7 : size.width / Math.max(1, size.height);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
