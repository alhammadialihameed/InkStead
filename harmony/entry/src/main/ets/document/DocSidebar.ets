// SPDX-License-Identifier: GPL-3.0-or-later

import { image } from '@kit.ImageKit';
import { LengthMetrics } from '@kit.ArkUI';
import { DocBookmark, Highlight, OutlineEntry } from 'libinkstead_ohos.so';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { arkColor, currentOutlineIndex, fromCorePage, hasChildren, highlightPage, visibleOutline } from './DocModel';
import { PdfSession } from './PdfSession';

// The reader's sidebar (DOC-04 step 1, flow 4 Nav A1 to A4): Contents (the outline as a
// collapsible tree, the section being read marked "Here"), Pages (thumbnails with All, Annotated
// and Bookmarked, rendered only when they scroll into view), Bookmarks, and Notes (highlights and
// notes by page). The EPUB reader shows Contents, Highlights and Bookmarks.

@Component
export struct DocSidebar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  session: PdfSession | undefined = undefined;
  @Prop entries: OutlineEntry[] = [];
  @Prop highlights: Highlight[] = [];
  @Prop currentPage: number = 0;
  @Prop pageCount: number = 0;
  /** False for EPUB: no Pages tab. */
  @Prop showPages: boolean = true;
  /** EPUB: the href of the current chapter, to mark it in Contents. */
  @Prop currentHref: string = '';
  /** Bookmarks of the document (pages for a PDF, places for an EPUB). */
  @Prop bookmarks: DocBookmark[] = [];
  @State tab: number = 0;
  @State collapsed: number[] = [];
  /** Pages filter: 0 all, 1 annotated, 2 bookmarked (Nav A2). */
  @State pageFilter: number = 0;
  onOpenEntry: (entry: OutlineEntry) => void = () => {
  };
  onOpenPage: (page: number) => void = () => {
  };
  onOpenHighlight: (h: Highlight) => void = () => {
  };
  onOpenBookmark: (b: DocBookmark) => void = () => {
  };

  build() {
    Column() {
      // Tabs as names in a row, the open one in the accent over a 2 vp line (Nav A1).
      Row({ space: Spacing.s1 }) {
        this.tabButton($r('app.string.doc_tab_contents'), 0)
        if (this.showPages) {
          this.tabButton($r('app.string.doc_tab_pages'), 1)
          this.tabButton($r('app.string.doc_tab_bookmarks'), 3)
          this.tabButton($r('app.string.doc_tab_notes'), 2)
        } else {
          this.tabButton($r('app.string.reader_tab_highlights'), 2)
          this.tabButton($r('app.string.doc_tab_bookmarks'), 3)
        }
      }
      .width('100%')
      .padding({ left: Spacing.s2, right: Spacing.s2 })

      Divider().color(this.c().outline)

      if (this.tab === 0) {
        this.contents()
      } else if (this.tab === 1 && this.showPages) {
        this.pageFilters()
        this.pages()
      } else if (this.tab === 3) {
        this.bookmarkList()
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
    Column() {
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontWeight(this.tab === index ? FontWeights.headline : FontWeights.subhead)
        .fontColor(this.tab === index ? this.c().accent : this.c().onSurfaceMuted)
        .maxLines(1)
        .padding({ left: Spacing.s2, right: Spacing.s2, top: Spacing.s3, bottom: Spacing.s3 })
      Divider()
        .strokeWidth(2)
        .color(this.tab === index ? this.c().accent : Color.Transparent)
    }
    .constraintSize({ minHeight: Size.hitTarget })
    .onClick(() => {
      this.tab = index;
    })
    .accessibilityText(label)
    .accessibilitySelected(this.tab === index)
  }

  @Builder
  pageFilters() {
    Row({ space: 2 }) {
      this.filterButton($r('app.string.reader_filter_all'), 0)
      this.filterButton($r('app.string.reader_filter_annotated'), 1)
      this.filterButton($r('app.string.reader_filter_bookmarked'), 2)
    }
    .padding(3)
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceSunken)
    .margin({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2 })
  }

  @Builder
  filterButton(label: Resource, index: number) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(this.pageFilter === index ? FontWeights.headline : FontWeights.footnote)
      .fontColor(this.pageFilter === index ? this.c().accent : this.c().onSurface)
      .backgroundColor(this.pageFilter === index ? this.c().surfaceRaised : Color.Transparent)
      .borderRadius(Radius.s)
      .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
      .accessibilitySelected(this.pageFilter === index)
      .onClick(() => {
        this.pageFilter = index;
      })
  }

  @Builder
  bookmarkList() {
    if (this.bookmarks.length === 0) {
      this.empty($r('app.string.reader_no_bookmarks'))
    } else {
      List() {
        ForEach(this.bookmarks, (b: DocBookmark) => {
          ListItem() {
            Row({ space: Spacing.s3 }) {
              Text(b.title.length > 0 ? b.title : `${fromCorePage(b.page) + 1}`)
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (fromCorePage(b.page) >= 0) {
                Text(`${fromCorePage(b.page) + 1}`)
                  .fontSize(TypeSize.subhead)
                  .fontColor(this.c().onSurfaceMuted)
              }
            }
            .width('100%')
            .constraintSize({ minHeight: Size.hitTarget })
            .padding({ left: Spacing.s4, right: Spacing.s4 })
            .onClick(() => this.onOpenBookmark(b))
          }
        }, (b: DocBookmark) => b.id)
      }
      .layoutWeight(1)
      .width('100%')
    }
  }

  @Builder
  contents() {
    if (this.entries.length === 0) {
      this.empty($r('app.string.doc_no_outline'))
    } else {
      List() {
        ForEach(visibleOutline(this.entries, new Set<number>(this.collapsed)), (i: number) => {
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
      if (hasChildren(this.entries, i)) {
        Text(this.isCollapsed(i) ? '▸' : '▾')
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width(20)
          .onClick(() => this.toggle(i))
      } else {
        Blank().width(20)
      }
      Text(this.entries[i].title)
        .fontSize(TypeSize.subhead)
        .fontWeight(this.isCurrent(i) ? FontWeights.headline : FontWeights.subhead)
        .fontColor(this.entryBroken(i) ? this.c().outlineStrong : (this.isCurrent(i) ? this.c().accent : this.c().onSurface))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.isCurrent(i)) {
        Text($r('app.string.reader_here'))
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .borderRadius(Radius.s)
          .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
      }
      if (this.entries[i].page !== undefined && this.entries[i].page !== null) {
        Text(`${Number(this.entries[i].page) + 1}`)
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({
      start: LengthMetrics.vp(Spacing.s2 + Number(this.entries[i].level) * Spacing.s4),
      end: LengthMetrics.vp(Spacing.s3)
    })
    .borderRadius(Radius.m)
    .backgroundColor(this.isCurrent(i) ? this.c().surfaceRaised : Color.Transparent)
    .enabled(!this.entryBroken(i))
    .onClick(() => this.onOpenEntry(this.entries[i]))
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
            marked: this.highlights.some((h: Highlight) => highlightPage(h) === page),
            bookmarked: this.bookmarks.some((b: DocBookmark) => fromCorePage(b.page) === page)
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
      if (this.pageFilter === 1 && !this.highlights.some((h: Highlight) => highlightPage(h) === i)) {
        continue;
      }
      if (this.pageFilter === 2 && !this.bookmarks.some((b: DocBookmark) => fromCorePage(b.page) === i)) {
        continue;
      }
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
      const href = this.entries[i].href ?? '';
      return href.length > 0 && href.split('#')[0] === this.currentHref;
    }
    return currentOutlineIndex(this.entries, this.currentPage) === i;
  }

  /** DOC-04: entries that point to a page that does not exist are grayed out. */
  private entryBroken(i: number): boolean {
    const e = this.entries[i];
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
  @Prop bookmarked: boolean = false;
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
        if (this.bookmarked) {
          // A ribbon in the corner of a bookmarked page (Nav A2).
          Path()
            .commands(`M0 0 L${vp2px(12)} 0 L${vp2px(12)} ${vp2px(18)} L${vp2px(6)} ${vp2px(13)} L0 ${vp2px(18)} Z`)
            .fill(this.c().danger)
            .width(12)
            .height(18)
            .margin({ right: Spacing.s2 })
        } else if (this.marked) {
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
      .border({ width: this.current ? 2.5 : 1, color: this.current ? this.c().accent : this.c().outline })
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
