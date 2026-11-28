// SPDX-License-Identifier: GPL-3.0-or-later

import { image } from '@kit.ImageKit';
import { LengthMetrics } from '@kit.ArkUI';
import { DocBookmark, Highlight, OutlineEntry, OwnOutlineEntry, ReadingPage } from 'libinkstead_ohos.so';
import { inkContextMenu, inkSheet } from '../design/SheetStyle';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { drawTemplate } from '../editor/TemplateRenderer';
import { INSERTED_PAPER, isLineMark, MARK_STRIKETHROUGH, ReaderPageEntry, readerPageEntries } from './MarkKinds';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { arkColor, currentOutlineIndex, fromCorePage, hasChildren, highlightPage, visibleOutline } from './DocModel';
import { PdfSession } from './PdfSession';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkSelection, InkTextField } from 'inkdesign';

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
  /** Flow 4 P6 (Ali, 26 Nov 2026): the Notes tab by kind: 0 all, 1 highlights, 2 notes (ink comes later). */
  @State notesFilter: number = 0;
  onOpenEntry: (entry: OutlineEntry) => void = () => {
  };
  onOpenPage: (page: number) => void = () => {
  };
  onOpenHighlight: (h: Highlight) => void = () => {
  };
  onOpenBookmark: (b: DocBookmark) => void = () => {
  };

  // "Your outline" (flow 4, Nav A1): your own headings under the book's contents.
  @Prop own: OwnOutlineEntry[] = [];
  /** "Add this page" or "Add this chapter". */
  @Prop ownAddLabel: ResourceStr = '';
  /** What a new heading is called at first: the section on screen. */
  ownSuggested: () => string = () => '';
  /** The page beside a heading; '' where there is none (ePub). */
  ownPlace: (e: OwnOutlineEntry) => string = () => '';
  onAddOwn: (title: string) => void = () => {
  };
  onUpdateOwn: (e: OwnOutlineEntry, title: string, level: number) => void = () => {
  };
  onRemoveOwn: (e: OwnOutlineEntry) => void = () => {
  };
  onOpenOwn: (e: OwnOutlineEntry) => void = () => {
  };
  @State naming: boolean = false;
  @State namingId: string = '';
  @State namingDraft: string = '';
  @State namingLevel: number = 1;

  // "Insert page after" (flow 4, Main and Nav A2): the pages in reading order.
  @Prop readingOrder: ReadingPage[] = [];
  /** The inserted page on screen, '' for the PDF. */
  @Prop insertedShown: string = '';
  onInsertAfter: (page: number) => void = () => {
  };
  onOpenInserted: (id: string) => void = () => {
  };
  onDeleteInserted: (id: string) => void = () => {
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
        this.notesFilters()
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
      this.filterButton($r('app.string.reader_filter_all'), 0, false)
      this.filterButton($r('app.string.reader_filter_annotated'), 1, false)
      this.filterButton($r('app.string.reader_filter_bookmarked'), 2, false)
    }
    .padding(3)
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceSunken)
    .margin({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2 })
  }

  /** Flow 4 P6: All, Highlights (no note) and Notes (with a note) over the Notes tab. */
  @Builder
  notesFilters() {
    if (this.highlights.length > 0) {
      Row({ space: 2 }) {
        this.filterButton($r('app.string.reader_filter_all'), 0, true)
        this.filterButton($r('app.string.reader_filter_highlights'), 1, true)
        this.filterButton($r('app.string.reader_filter_notes'), 2, true)
      }
      .padding(3)
      .borderRadius(Radius.m)
      .backgroundColor(this.c().surfaceSunken)
      .margin({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2 })
      .id('notesFilter')
    }
  }

  @Builder
  filterButton(label: Resource, index: number, notes: boolean) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(this.filterIs(index, notes) ? FontWeights.headline : FontWeights.footnote)
      .fontColor(this.filterIs(index, notes) ? this.c().accent : this.c().onSurface)
      .backgroundColor(this.filterIs(index, notes) ? this.c().surfaceRaised : Color.Transparent)
      .border(InkSelection.edge(this.c(), this.filterIs(index, notes)))
      .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(Radius.s)
      .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
      .accessibilitySelected(this.filterIs(index, notes))
      .onClick(() => {
        if (notes) {
          this.notesFilter = index;
        } else {
          this.pageFilter = index;
        }
      })
  }

  private filterIs(index: number, notes: boolean): boolean {
    return (notes ? this.notesFilter : this.pageFilter) === index;
  }

  /** The marks the Notes filter shows. */
  private shownMarks(): Highlight[] {
    return this.highlights.filter((h: Highlight) => this.notesFilter === 0 ||
      (this.notesFilter === 1 ? h.note.trim().length === 0 : h.note.trim().length > 0));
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
    List() {
      if (this.entries.length === 0) {
        ListItem() {
          this.empty($r('app.string.doc_no_outline'))
        }
      }
      ForEach(visibleOutline(this.entries, new Set<number>(this.collapsed)), (i: number) => {
        ListItem() {
          this.outlineRow(i)
        }
      }, (i: number) => `${i}-${this.isCollapsed(i)}`)
      ListItem() {
        this.ownOutline()
      }
    }
    .layoutWeight(1)
    .width('100%')
    .bindSheet($$this.naming, this.namingContent(), inkSheet({
      height: SheetSize.FIT_CONTENT,
      title: { title: this.namingId.length === 0 ? $r('app.string.reader_outline_add_title') : $r('app.string.reader_outline_rename') },
      onDisappear: () => {
        this.naming = false;
      }
    }))
  }

  /** "Your outline" (Nav A1): the add button, your headings with their menus, and the note. */
  @Builder
  ownOutline() {
    Column({ space: Spacing.s1 }) {
      Row() {
        Text($r('app.string.reader_your_outline'))
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
        InkButton({
          label: this.ownAddLabel,
          variant: InkButtonVariant.QUIET,
          controlId: 'ownOutlineAdd',
          onTap: () => this.startNaming('', this.ownSuggested(), 1)
        })
      }
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s2 })
      ForEach(this.own, (e: OwnOutlineEntry) => {
        Row({ space: Spacing.s2 }) {
          Text(e.title)
            .fontSize(e.level <= 1 ? TypeSize.subhead : TypeSize.footnote)
            .fontWeight(e.level <= 1 ? FontWeights.headline : FontWeights.subhead)
            .fontColor(this.c().onSurface)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.ownPlace(e).length > 0) {
            Text(this.ownPlace(e))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding({
          start: LengthMetrics.vp(Spacing.s4 + (Math.min(5, Math.max(1, e.level)) - 1) * Spacing.s4),
          end: LengthMetrics.vp(Spacing.s3)
        })
        .onClick(() => this.onOpenOwn(e))
        .bindContextMenu(this.ownMenu(e), ResponseType.LongPress, inkContextMenu())
        .id('ownOutlineEntry')
      }, (e: OwnOutlineEntry) => `${e.id}-${e.title}-${e.level}`)
      Text($r('app.string.reader_outline_hint'))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s1, bottom: Spacing.s3 })
    }
    .width('100%')
    .padding({ top: Spacing.s3 })
    .id('ownOutline')
  }

  @Builder
  ownMenu(e: OwnOutlineEntry) {
    Menu() {
      MenuItem({ content: $r('app.string.reader_outline_rename') })
        .onClick(() => this.startNaming(e.id, e.title, e.level))
      if (e.level <= 1) {
        MenuItem({ content: $r('app.string.reader_outline_subheading') })
          .onClick(() => this.onUpdateOwn(e, e.title, 2))
      } else {
        MenuItem({ content: $r('app.string.reader_outline_heading') })
          .onClick(() => this.onUpdateOwn(e, e.title, 1))
      }
      MenuItem({ content: $r('app.string.reader_outline_remove') })
        .onClick(() => this.onRemoveOwn(e))
    }
  }

  @Builder
  namingContent() {
    Column({ space: Spacing.s3 }) {
      InkTextField({
        value: this.namingDraft,
        placeholder: $r('app.string.reader_outline_title'),
        controlId: 'ownOutlineTitle',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.namingDraft = v;
        }
      })
        .width('100%')
      Row({ space: Spacing.s2 }) {
        Blank()
        InkButton({
          label: $r('app.string.cancel'),
          variant: InkButtonVariant.QUIET,
          onTap: () => {
            this.naming = false;
          }
        })
        InkButton({
          label: $r('app.string.cg_correct_save'),
          variant: InkButtonVariant.PRIMARY,
          available: this.namingDraft.trim().length > 0,
          controlId: 'ownOutlineSave',
          onTap: () => this.finishNaming()
        })
      }
      .width('100%')
    }
    .padding(Spacing.s4)
    .width('100%')
  }

  private startNaming(id: string, title: string, level: number): void {
    this.namingId = id;
    this.namingDraft = title;
    this.namingLevel = level;
    this.naming = true;
  }

  private finishNaming(): void {
    const title = this.namingDraft.trim();
    this.naming = false;
    if (title.length === 0) {
      return;
    }
    if (this.namingId.length === 0) {
      this.onAddOwn(title);
      return;
    }
    const e = this.own.find((x: OwnOutlineEntry) => x.id === this.namingId);
    if (e !== undefined) {
      this.onUpdateOwn(e, title, this.namingLevel);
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
          // A 48 vp target around the 20 vp arrow.
          .responseRegion({ x: -14, y: -12, width: 48, height: 48 })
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
      ForEach(this.pageEntries(), (e: ReaderPageEntry) => {
        GridItem() {
          if (e.inserted.length > 0) {
            // Nav A2: an inserted page after the PDF page it follows, "112 +1".
            InsertedThumbnail({ session: this.session, entry: e, current: e.inserted === this.insertedShown })
              .onClick(() => this.onOpenInserted(e.inserted))
              .bindContextMenu(this.insertedMenu(e.inserted), ResponseType.LongPress, inkContextMenu())
          } else {
            DocThumbnail({
              session: this.session,
              page: e.pdfPage,
              current: e.pdfPage === this.currentPage && this.insertedShown.length === 0,
              marked: this.highlights.some((h: Highlight) => highlightPage(h) === e.pdfPage),
              bookmarked: this.bookmarks.some((b: DocBookmark) => fromCorePage(b.page) === e.pdfPage)
            })
              .onClick(() => this.onOpenPage(e.pdfPage))
              .bindContextMenu(this.pageMenu(e.pdfPage), ResponseType.LongPress, inkContextMenu())
          }
        }
      }, (e: ReaderPageEntry) => e.key())
      if (this.pageFilter === 0) {
        GridItem() {
          // Main: a page of your own after the page on screen.
          Column() {
            InkIcon({ path: IconPaths.plus, iconSize: 22, color: this.c().onSurfaceMuted })
          }
          .width('100%')
          .aspectRatio(0.7)
          .justifyContent(FlexAlign.Center)
          .borderRadius(Radius.s)
          .border({ width: 1, color: this.c().outlineStrong })
          .accessibilityText($r('app.string.reader_insert_after_this'))
          .onClick(() => this.onInsertAfter(this.currentPage))
          .id('insertPage')
        }
      }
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
        ForEach(this.shownMarks(), (h: Highlight) => {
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
                  // Mark A1: an underline or strikethrough reads as one here too.
                  .decoration({
                    type: isLineMark(h.kind ?? '') ? (h.kind === MARK_STRIKETHROUGH ? TextDecorationType.LineThrough :
                      TextDecorationType.Underline) : TextDecorationType.None
                  })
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
        }, (h: Highlight) => `${h.id}-${h.color}-${h.note.length}-${h.kind ?? ''}`)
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

  @Builder
  pageMenu(page: number) {
    Menu() {
      MenuItem({ content: $r('app.string.reader_insert_page_after') })
        .onClick(() => this.onInsertAfter(page))
        .id('insertPageAfter')
    }
  }

  @Builder
  insertedMenu(id: string) {
    Menu() {
      MenuItem({ content: $r('app.string.reader_delete_page') })
        .onClick(() => this.onDeleteInserted(id))
    }
  }

  /** All pages in reading order with the inserted ones; the filters show PDF pages only. */
  private pageEntries(): ReaderPageEntry[] {
    if (this.pageFilter === 0 && this.readingOrder.length > 0) {
      return readerPageEntries(this.readingOrder, this.pageCount);
    }
    return this.pageNumbers().map((p: number) => {
      const e = new ReaderPageEntry();
      e.pdfPage = p;
      return e;
    });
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

/** The lined paper of an inserted page, drawn at the shape of the PDF page it follows. */
@Component
export struct InsertedPaper {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop pageWidth: number = 595;
  @Prop pageHeight: number = 842;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Canvas(this.ctx)
      .width('100%')
      .aspectRatio(Math.min(3, Math.max(0.3, this.pageWidth / Math.max(1, this.pageHeight))))
      .backgroundColor('#FFFFFF') // ink-content: a page thumbnail's white paper
      .onReady(() => this.draw())
      .onAreaChange(() => this.draw())
      .accessibilityLevel('no')
  }

  private draw(): void {
    const w = this.ctx.width;
    if (w <= 0) {
      return;
    }
    const k = w / Math.max(1, this.pageWidth);
    this.ctx.clearRect(0, 0, w, this.ctx.height);
    this.ctx.save();
    this.ctx.scale(k, k);
    drawTemplate(this.ctx, INSERTED_PAPER, this.pageWidth, this.pageHeight, inkColors(this.colorMode).templateLine, 1 / k);
    this.ctx.restore();
  }
}

@Component
struct InsertedThumbnail {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  session: PdfSession | undefined = undefined;
  entry: ReaderPageEntry = new ReaderPageEntry();
  @Prop current: boolean = false;

  build() {
    Column({ space: Spacing.s1 }) {
      InsertedPaper({
        pageWidth: this.session?.sizes[this.entry.after]?.width ?? 595,
        pageHeight: this.session?.sizes[this.entry.after]?.height ?? 842
      })
        .border({ width: this.current ? 2.5 : 1, color: this.current ? this.c().accent : this.c().outline })
        .borderRadius(Radius.s)
        .clip(true)
      Text(this.entry.label())
        .fontSize(TypeSize.caption)
        .fontColor(this.current ? this.c().accent : this.c().onSurfaceMuted)
    }
    .accessibilityText($r('app.string.reader_page_inserted_after', this.entry.after + 1))
    .accessibilitySelected(this.current)
    .id('insertedTile')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
