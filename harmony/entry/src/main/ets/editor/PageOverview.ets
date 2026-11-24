// SPDX-License-Identifier: GPL-3.0-or-later

import { EditorBuilds } from './EditorBuilds';
import { LengthMetrics } from '@kit.ArkUI';
import { DeletedPage, PageSummary } from 'libinkstead_ohos.so';
import { OutlineItem } from '../canvas/CanvasApi';
import { plural } from '../study/StudyText';
import { groupPages, headingOf, orderTemplates, PageGroup, paperSizeName } from './EditorFlow2';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { EditorController } from './EditorController';
import { drawTemplate, templateLabel } from './TemplateRenderer';
import { PagePaper } from 'libinkstead_ohos.so';
import { arkColor, DARK_LINE, ENDLESS, isDarkPaper, normalizedPaperColor, PAPER_COLOR_NAMES, PAPER_SIZES,
  paperColorHex, paperColorName } from './Paper';
import { inkContextMenu, inkSheet } from '../design/SheetStyle';
import { PageMenuSheet, PageMenuPopup } from './PageMenu';
import {
  HoldTap,
  menuSheetShown,
  PageMenuActions,
  PageMenuEntry,
  pageMenuEntries,
  PageMenuState
} from './PageMenuItems';
import { pageItemKey } from './PageItemKey';
import { InkSwitch } from 'inkdesign';

/** A cell of the pages grid: a heading over its group, or a page. */
interface OverviewCell {
  key: string;
  heading: string;
  index: number;
}

/**
 * Page overview (PAG-08) with a Bookmarks tab (PAG-10). On tablets it is the document panel on
 * the leading side; on phones it fills a sheet. Long press a page for duplicate, move, delete,
 * bookmark and paper.
 */
@Component
export struct PageOverview {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  controller: EditorController | undefined = undefined;
  @Prop @Watch('countPages') pages: PageSummary[] = [];
  private countPages(): void {
    EditorBuilds.count('pageOverviewPages');
  }
  @Prop currentIndex: number = 0;
  @Prop columns: number = 1;
  /** The notebook's outline: its top-level headings group the pages (flow 2, Pages A1). */
  @Prop headings: OutlineItem[] = [];
  @State tab: number = 0;
  onOpen: (index: number) => void = () => {
  };
  onAdd: () => void = () => {
  };
  onDuplicate: (pageId: string) => void = () => {
  };
  onDelete: (pageId: string) => void = () => {
  };
  onMove: (from: number, to: number) => void = () => {
  };
  onBookmark: (pageId: string, bookmarked: boolean) => void = () => {
  };
  onChangePaper: (pageId: string) => void = () => {
  };
  /** The page menu's canvas rows (flow 2 `e2-page-menu`, flow 12 `f12-toggle`): whether they show. */
  @Prop canvasTools: boolean = false;
  @Prop hasLiveMath: boolean = false;
  @Prop liveMathMode: string = 'off';
  @Prop pageLocked: boolean = false;
  /** A phone: holding a page opens its menu as a bottom sheet (note-menu T7). */
  @Prop @Watch('onPhone') phone: boolean = false;
  @State menuShown: boolean = false;
  /** A hold that opened the sheet is not also a tap that opens the page under it (#536 review). */
  private holdTap: HoldTap = new HoldTap();
  @State menuIndex: number = -1;
  /** A page setting for the page at an index: lock, read, linkedFrom, tapeShow, tapeHide, liveMath:<mode>. */
  onPageSetting: (index: number, what: string) => void = () => {
  };
  /** Deleted pages, kept 30 days at the end of the overview (PAG-08). */
  @Prop deletedPages: DeletedPage[] = [];
  onRestore: (pageId: string) => void = () => {
  };
  /** Opens the page overview, every page full screen (PAG-08, `e2-overview`). */
  onOverview: () => void = () => {
  };

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        this.tabButton($r('app.string.pages'), 0)
        this.tabButton($r('app.string.bookmarks'), 1)
      }
      .padding(Spacing.s1)
      .margin({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
      .borderRadius(Radius.m)
      .backgroundColor(this.c().surfaceSunken)

      if (this.tab === 0) {
        // "48 pages, grouped by your headings", or "4 pages" without headings.
        Row() {
          Text(groupPages(this.pages, this.headings).length > 0 ?
            plural(getContext(this), $r('app.plural.pages_grouped'), this.pages.length) :
            plural(getContext(this), $r('app.plural.pages_count'), this.pages.length))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
            .id('pagesSummary')
          Stack() {
            InkIcon({ path: IconPaths.grid, color: this.c().onSurface, iconSize: 18 })
          }
          .width(Size.hitTarget)
          .height(Size.hitTarget)
          .accessibilityText($r('app.string.more_page_overview'))
          .onClick(() => this.onOverview())
          .id('pagesOverview')
        }
        .width('100%')
        .padding({ start: LengthMetrics.vp(Spacing.s4), end: LengthMetrics.vp(Spacing.s2) })
        Grid() {
          ForEach(this.gridCells(), (cell: OverviewCell) => {
            if (cell.heading.length > 0) {
              GridItem() {
                Row() {
                  Text(cell.heading)
                    .fontSize(TypeSize.headline)
                    .fontFamily('Caveat')
                    .fontColor(this.c().onSurface)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(getContext(this).resourceManager.getStringSync($r('app.string.pages_first_page').id, cell.index + 1))
                    .fontSize(TypeSize.caption)
                    .fontColor(this.c().onSurfaceMuted)
                }
                .width('100%')
                .accessibilityGroup(true)
              }
              .columnStart(0)
              .columnEnd(Math.max(1, this.columns) - 1)
            } else {
              GridItem() {
                this.thumbnail(this.pages[cell.index], cell.index)
              }
            }
          }, (cell: OverviewCell) => cell.key)
        }
        .columnsTemplate(this.template())
        .columnsGap(Spacing.s3)
        .rowsGap(Spacing.s4)
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s6 })
        .layoutWeight(1)
        .cachedCount(4)
        .id('pageGrid')
        if (this.deletedPages.length > 0) {
          DeletedPagesRow({
            controller: this.controller,
            deletedPages: this.deletedPages,
            columns: this.columns,
            onRestore: (id: string) => this.onRestore(id)
          })
            .margin({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2 })
        }
      } else {
        this.bookmarkList()
      }

      // Add page at the foot of the panel (flow 2, Pages A1).
      Divider().color(this.c().surfaceSunken)
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.plus, color: this.c().onSurface, iconSize: 18 })
        Text($r('app.string.add_page'))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
      }
      .justifyContent(FlexAlign.Center)
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .borderRadius(14)
      .border({ width: 1, color: this.c().outline })
      .backgroundColor(this.c().surfaceRaised)
      .margin({ left: 14, right: 14, top: Spacing.s3, bottom: Spacing.s3 })
      .accessibilityText($r('app.string.add_page'))
      .onClick(() => this.onAdd())
      .id('overviewAddPage')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .bindSheet($$this.menuShown, this.menuSheet(), inkSheet({
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      onDisappear: () => {
        this.menuShown = false;
        this.holdTap.reset();
      }
    }))
  }

  @Builder
  tabButton(label: Resource, index: number) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontWeight(this.tab === index ? FontWeights.headline : FontWeights.body)
      .fontColor(this.tab === index ? this.c().accent : this.c().onSurface)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(Size.tabHeight - Spacing.s2)
      .borderRadius(Radius.s)
      .backgroundColor(this.tab === index ? this.c().surfaceRaised : Color.Transparent)
      .shadow(this.tab === index ? { radius: 3, color: '#1F102022', offsetY: 1 } : { radius: 0, color: Color.Transparent })
      .onClick(() => {
        this.tab = index;
      })
  }

  @Builder
  thumbnail(p: PageSummary, i: number) {
    Column({ space: Spacing.s1 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.thumbUri(p).length > 0) {
          Image(this.thumbUri(p))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .backgroundColor(this.c().page)
            .syncLoad(false)
        } else {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(this.c().page)
        }
        if (p.bookmarked) {
          // The ribbon over the page's top edge (flow 2, Pages A1); bookmarks have one color.
          Path()
            .width(12)
            .height(18)
            .commands(`M0 0 L${vp2px(12)} 0 L${vp2px(12)} ${vp2px(18)} L${vp2px(6)} ${vp2px(13)} L0 ${vp2px(18)} Z`)
            .fill(this.c().danger)
            .margin({ end: LengthMetrics.vp(8) })
            .accessibilityText($r('app.string.bookmarks'))
        }
      }
      .width('100%')
      .aspectRatio(p.width > 0 && p.height > 0 ? p.width / p.height : 0.707)
      .borderRadius(Radius.s)
      .clip(true)
      .border({ width: i === this.currentIndex ? 2.5 : 1, color: i === this.currentIndex ? this.c().accent : this.c().outline })

      Text(`${i + 1}`)
        .fontSize(TypeSize.caption)
        .fontWeight(i === this.currentIndex ? FontWeights.headline : FontWeights.body)
        .fontColor(i === this.currentIndex ? this.c().accent : this.c().onSurfaceMuted)
    }
    .onClick(() => {
      if (this.holdTap.tap()) {
        this.onOpen(i);
      }
    })
    // Holding a page opens its menu: beside it on a tablet, as a sheet on a phone (note-menu T2, T7). A right
    // click with a mouse opens the menu beside it on a phone too.
    .bindContextMenu(this.pageMenu(p, i), this.phone ? ResponseType.RightClick : ResponseType.LongPress,
      inkContextMenu())
    .parallelGesture(LongPressGesture().onAction(() => this.holdPage(i)))
    .onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.holdTap.down();
      }
    })
    .accessibilityText(`${i + 1}`)
  }

  /** The page menu beside a held page (flow 2 `e2-page-menu`, flow 12 `f12-toggle`; note-menu T2). */
  @Builder
  pageMenu(p: PageSummary, i: number) {
    PageMenuPopup(this.menuEntries(p, i), p.id, i, this.menuActions(), this.c().danger)
  }

  /** The page menu as a bottom sheet on a phone (T7). */
  @Builder
  menuSheet() {
    if (this.menuIndex >= 0 && this.menuIndex < this.pages.length) {
      PageMenuSheet({
        entries: this.menuEntries(this.pages[this.menuIndex], this.menuIndex),
        pageId: this.pages[this.menuIndex].id,
        index: this.menuIndex,
        actions: this.menuActions(),
        onDone: () => {
          this.menuShown = false;
        }
      })
    }
  }

  /** A window that grows to tablet width closes the sheet; the menu shows beside the page there (#536 review). */
  onPhone(): void {
    this.menuShown = menuSheetShown(this.menuShown, this.phone);
  }

  /** A page held on a phone: its menu as a sheet. On a tablet the context menu shows instead. */
  private holdPage(i: number): void {
    if (this.phone) {
      this.menuIndex = i;
      this.menuShown = true;
      this.holdTap.hold();
    }
  }

  private menuEntries(p: PageSummary, i: number): PageMenuEntry[] {
    const s = new PageMenuState();
    s.index = i;
    s.pageCount = this.pages.length;
    s.currentIndex = this.currentIndex;
    s.bookmarked = p.bookmarked;
    s.canvasTools = this.canvasTools;
    s.hasLiveMath = this.hasLiveMath;
    s.liveMathMode = this.liveMathMode;
    s.pageLocked = this.pageLocked;
    return pageMenuEntries(s);
  }

  private menuActions(): PageMenuActions {
    const a = new PageMenuActions();
    a.duplicate = (id: string) => this.onDuplicate(id);
    a.changePaper = (id: string) => this.onChangePaper(id);
    a.move = (from: number, to: number) => this.onMove(from, to);
    a.bookmark = (id: string, on: boolean) => this.onBookmark(id, on);
    a.setting = (i: number, what: string) => this.onPageSetting(i, what);
    a.remove = (id: string) => this.onDelete(id);
    return a;
  }

  @Builder
  bookmarkList() {
    if (this.pages.filter((p: PageSummary) => p.bookmarked).length === 0) {
      Text($r('app.string.no_bookmarks'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .padding(Spacing.s6)
        .textAlign(TextAlign.Center)
    } else {
      List() {
        ForEach(this.pages, (p: PageSummary, i: number) => {
          if (p.bookmarked) {
            ListItem() {
              Row({ space: Spacing.s3 }) {
                InkIcon({ path: IconPaths.bookmark, color: this.c().danger, iconSize: 20 })
                // By the heading the page sits under where the outline has one.
                Text(headingOf(i, this.pages, this.headings).length > 0 ? headingOf(i, this.pages, this.headings) :
                  templateLabel(p.template))
                  .fontSize(TypeSize.body)
                  .fontColor(i === this.currentIndex ? this.c().accent : this.c().onSurface)
                  .layoutWeight(1)
                Text(`${i + 1}`)
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .width('100%')
              .height(Size.hitTarget)
              .padding({ left: Spacing.s4, right: Spacing.s4 })
              .borderRadius(Radius.m)
              .backgroundColor(i === this.currentIndex ? this.c().surfaceRaised : Color.Transparent)
              .onClick(() => this.onOpen(i))
            }
          }
        }, (p: PageSummary) => `${p.id}-${p.bookmarked}`)
      }
      .layoutWeight(1)
      .padding({ left: Spacing.s2, right: Spacing.s2 })
    }
  }

  /** The grid's cells: a heading over each group, then its pages; the plain pages without headings. */
  private gridCells(): OverviewCell[] {
    const groups = groupPages(this.pages, this.headings);
    if (groups.length === 0) {
      return this.pages.map((p: PageSummary, i: number): OverviewCell => {
        const cell: OverviewCell = { key: `${p.id}-${i}-${p.template}-${p.bookmarked}-${p.modifiedMs}`, heading: '', index: i };
        return cell;
      });
    }
    const cells: OverviewCell[] = [];
    groups.forEach((g: PageGroup) => {
      if (g.title.length > 0) {
        cells.push({ key: `h-${g.firstIndex}-${g.title}`, heading: g.title, index: g.firstIndex });
      }
      g.indices.forEach((i: number) => {
        const p = this.pages[i];
        cells.push({ key: `${p.id}-${i}-${p.template}-${p.bookmarked}-${p.modifiedMs}`, heading: '', index: i });
      });
    });
    return cells;
  }

  private thumbUri(p: PageSummary): string {
    return this.controller === undefined ? '' : this.controller.thumbnailUri(p.id);
  }

  private template(): string {
    const parts: string[] = [];
    for (let i = 0; i < Math.max(1, this.columns); i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * The page strip (flow 2, Writing A3): the pages in a 128 vp column on the leading side while the
 * document panel is closed, the open page ringed in the accent, and a dashed Add page at the end.
 */
@Component
export struct PageStrip {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  controller: EditorController | undefined = undefined;
  @Prop @Watch('countPages') pages: PageSummary[] = [];
  private countPages(): void {
    EditorBuilds.count('pageStripPages');
  }
  @Prop @Watch('scrollToCurrent') currentIndex: number = 0;
  /** Flow 5: how many find matches each page has, in page order; empty when find is closed. */
  @Prop hitCounts: number[] = [];
  /** Holding a page opens the page menu (note-menu T2); the strip is only there beside a tablet's page. */
  @Prop canvasTools: boolean = false;
  @Prop hasLiveMath: boolean = false;
  @Prop liveMathMode: string = 'off';
  @Prop pageLocked: boolean = false;
  menuActions: PageMenuActions = new PageMenuActions();
  private scroller: Scroller = new Scroller();
  onOpen: (index: number) => void = () => {
  };
  onAdd: () => void = () => {
  };

  build() {
    List({ space: Spacing.s3, scroller: this.scroller }) {
      ForEach(this.pages, (p: PageSummary, i: number) => {
        ListItem() {
          Column({ space: Spacing.s1 }) {
            Stack() {
              if (this.thumbUri(p).length > 0) {
                Image(this.thumbUri(p))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Contain)
                  .backgroundColor(this.c().page)
                  .syncLoad(false)
              } else {
                Column()
                  .width('100%')
                  .height('100%')
                  .backgroundColor(this.c().page)
              }
            }
            .width(84)
            .aspectRatio(p.width > 0 && p.height > 0 ? p.width / p.height : 0.707)
            .borderRadius(4)
            .clip(true)
            .border({ width: i === this.currentIndex ? 2.5 : 1, color: i === this.currentIndex ? this.c().accent : this.c().outline })
            .shadow({ radius: 6, color: '#0F102022', offsetY: 2 })
            .overlay(this.hitBadge(i), { align: Alignment.TopEnd, offset: { x: -4, y: 4 } })

            Text(`${i + 1}`)
              .fontSize(TypeSize.caption)
              .fontWeight(i === this.currentIndex ? FontWeights.headline : FontWeights.body)
              .fontColor(i === this.currentIndex ? this.c().accent : this.c().onSurfaceMuted)
          }
          .width('100%')
          .onClick(() => this.onOpen(i))
          .bindContextMenu(this.pageMenu(p, i), ResponseType.LongPress, inkContextMenu())
          .accessibilityText((this.hitCounts[i] ?? 0) > 0 ?
            getContext(this).resourceManager.getStringSync($r('app.string.r2_find_page_hits').id, i + 1, this.hitCounts[i]) :
            `${i + 1}`)
          .id(`stripPage-${i}`)
        }
      }, (p: PageSummary) => pageItemKey(p))
      ListItem() {
        Column() {
          InkIcon({ path: IconPaths.plus, color: this.c().onSurfaceMuted, iconSize: 18 })
        }
        .width(84)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .borderRadius(10)
        .border({ width: 1.5, color: this.c().outline, style: BorderStyle.Dashed })
        .accessibilityText($r('app.string.add_page'))
        .onClick(() => this.onAdd())
        .id('stripAddPage')
      }
      .width('100%')
    }
    .alignListItem(ListItemAlign.Center)
    .padding({ top: 14, bottom: 14 })
    .scrollBar(BarState.Off)
    .width(128)
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('pageStrip')
  }

  /** The page menu beside a held page (note-menu T2). */
  @Builder
  pageMenu(p: PageSummary, i: number) {
    PageMenuPopup(this.menuEntries(p, i), p.id, i, this.menuActions, this.c().danger)
  }

  private menuEntries(p: PageSummary, i: number): PageMenuEntry[] {
    const s = new PageMenuState();
    s.index = i;
    s.pageCount = this.pages.length;
    s.currentIndex = this.currentIndex;
    s.bookmarked = p.bookmarked;
    s.canvasTools = this.canvasTools;
    s.hasLiveMath = this.hasLiveMath;
    s.liveMathMode = this.liveMathMode;
    s.pageLocked = this.pageLocked;
    return pageMenuEntries(s);
  }

  @Builder
  hitBadge(i: number) {
    if ((this.hitCounts[i] ?? 0) > 0) {
      Text(`${this.hitCounts[i]}`)
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.headline)
        .fontColor('#3D2F00')
        .constraintSize({ minHeight: 20, minWidth: 20 })
        .textAlign(TextAlign.Center)
        .padding({ left: 6, right: 6 })
        .borderRadius(10)
        .backgroundColor('#FFE14D')
        .id(`stripHits-${i}`)
    }
  }

  aboutToAppear(): void {
    this.scrollToCurrent();
  }

  scrollToCurrent(): void {
    this.scroller.scrollToIndex(Math.max(0, this.currentIndex - 1), true);
  }

  private thumbUri(p: PageSummary): string {
    return this.controller === undefined ? '' : this.controller.thumbnailUri(p.id);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * The row at the end of a page overview that opens Deleted pages (PAG-08, `e2-overview`), with the
 * sheet of deleted pages and Restore (`e2-deleted-pages`).
 */
@Component
export struct DeletedPagesRow {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  controller: EditorController | undefined = undefined;
  @Prop deletedPages: DeletedPage[] = [];
  @Prop columns: number = 2;
  onRestore: (pageId: string) => void = () => {
  };
  @State showsDeleted: boolean = false;

  build() {
    this.deletedRow()
  }

  /** The row that opens Deleted pages (PAG-08, `e2-overview`): full width, with the count. */
  @Builder
  deletedRow() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.trash, color: this.c().onSurfaceMuted, iconSize: 20 })
      Text($r('app.string.deleted_pages'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(`${this.deletedPages.length}`)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
      InkIcon({ path: IconPaths.chevronRight, directional: true, color: this.c().onSurfaceMuted, iconSize: 16 })
        .direction(Direction.Auto)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: 14, right: 14 })
    .borderRadius(12)
    .border({ width: 1, color: this.c().outline })
    .backgroundColor(this.c().surface)
    .accessibilityGroup(true)
    .onClick(() => {
      this.showsDeleted = true;
    })
    .bindSheet($$this.showsDeleted, this.deletedSheet(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      title: { title: $r('app.string.deleted_pages') },
      onDisappear: () => {
        this.showsDeleted = false;
      }
    }))
    .id('deletedPages')
  }

  /**
   * Deleted pages (PAG-08, `e2-deleted-pages`): each page faded, with its number, the days it has
   * left and Restore, which puts it back in its old place.
   */
  @Builder
  deletedSheet() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.deleted_pages_note'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
      Grid() {
        ForEach(this.deletedPages, (d: DeletedPage) => {
          GridItem() {
            this.deletedTile(d)
          }
        }, (d: DeletedPage) => d.page.id)
      }
      .columnsTemplate(this.template())
      .columnsGap(Spacing.s3)
      .rowsGap(Spacing.s4)
      .layoutWeight(1)
    }
    .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s4 })
    .width('100%')
    .height('100%')
    .id('deletedPagesSheet')
  }

  @Builder
  deletedTile(d: DeletedPage) {
    Column({ space: Spacing.s1 }) {
      Stack() {
        if (this.thumbUri(d.page).length > 0) {
          Image(this.thumbUri(d.page))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .backgroundColor(this.c().page)
            .syncLoad(false)
        } else {
          Column().width('100%').height('100%').backgroundColor(this.c().page)
        }
      }
      .width('100%')
      .aspectRatio(d.page.width > 0 && d.page.height > 0 ? d.page.width / d.page.height : 0.707)
      .opacity(0.45)
      .borderRadius(Radius.s)
      .clip(true)
      .border({ width: 1, color: this.c().outline })
      Text(getContext(this).resourceManager.getStringSync($r('app.string.canvas_page_number').id, d.page.index + 1))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
      Text(plural(getContext(this), $r('app.plural.days_left'), d.daysLeft))
        .fontSize(TypeSize.caption)
        .fontColor(d.daysLeft <= 3 ? this.c().danger : this.c().onSurfaceMuted)
      Button() {
        Row({ space: Spacing.s1 }) {
          InkIcon({ path: IconPaths.undo, directional: true, color: this.c().accent, iconSize: 16 })
          Text($r('app.string.restore'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().accent)
        }
      }
      .type(ButtonType.Capsule)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline })
      .constraintSize({ minHeight: Size.hitTarget })
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .accessibilityText(getContext(this).resourceManager.getStringSync($r('app.string.restore_page').id, d.page.index + 1))
      .onClick(() => {
        if (this.deletedPages.length <= 1) {
          this.showsDeleted = false;
        }
        this.onRestore(d.page.id);
      })
      .id(`restorePage-${d.page.index + 1}`)
    }
  }

  private template(): string {
    const parts: string[] = [];
    for (let i = 0; i < Math.max(1, this.columns); i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }

  private thumbUri(p: PageSummary): string {
    return this.controller === undefined ? '' : this.controller.thumbnailUri(p.id);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** A small drawing of a template, for the paper picker. */
@Component
export struct TemplatePreview {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop @Watch('redraw') template: string = 'blank';
  @Prop previewWidth: number = 88;
  /** '#RRGGBBAA' paper color, '' for the theme's page (flow 2, Templates A1). */
  @Prop @Watch('redraw') paperColor: string = '';
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private readonly pageW: number = 595.28;
  private readonly pageH: number = 841.89;

  build() {
    Canvas(this.ctx)
      .width(this.previewWidth)
      .height(this.previewWidth * this.pageH / this.pageW)
      .backgroundColor(this.paperColor.length > 0 ? arkColor(this.paperColor) : inkColors(this.colorMode).page)
      .onReady(() => this.draw())
  }

  redraw(): void {
    this.draw();
  }

  private draw(): void {
    const k = this.previewWidth / this.pageW;
    this.ctx.setTransform(k, 0, 0, k, 0, 0);
    this.ctx.clearRect(0, 0, this.pageW, this.pageH);
    drawTemplate(this.ctx, this.template, this.pageW, this.pageH,
      isDarkPaper(this.paperColor) ? DARK_LINE : inkColors(this.colorMode).templateLine, px2vp(1) / k);
  }
}

/**
 * Paper picker (PAG-03, PAG-04, PAG-07): used for "Add page" (with a position) and for
 * "Change paper" on an existing page.
 */
@Component
export struct PaperSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop templates: string[] = [];
  @Prop selected: string = 'lined';
  /** True for "Add page", false for "Change paper" and the paper for new pages. */
  @Prop adding: boolean = true;
  /** The notebook's paper for new pages (Notebook settings): no Where, Save. */
  @Prop defaults: boolean = false;
  /** The paper the sheet starts with: color, size and orientation (flow 2, Templates A1). */
  @Prop startColor: string = '';
  @Prop startSize: string = 'A4';
  @Prop startOrientation: string = 'portrait';
  @State chosenColor: string = '';
  @State chosenSize: string = 'A4';
  @State chosenOrientation: string = 'portrait';
  @State useForNew: boolean = false;
  /** Called with the chosen paper, where it goes and "Use for new pages". */
  onConfirmPaper: (paper: PagePaper, atEnd: boolean, useForNew: boolean) => void = () => {
  };
  /** The page the new one takes its size from, for the summary ("Lined, A4 portrait"). */
  @Prop pageWidth: number = 595.28;
  @Prop pageHeight: number = 841.89;
  @State atEnd: boolean = false;
  @State narrow: boolean = false;
  onPick: (template: string) => void = () => {
  };
  onConfirm: (template: string, atEnd: boolean) => void = () => {
  };
  /** Flow 10, Capture A3: Scan beside Paper, for pages from the camera with the scan as the paper. */
  @Prop canScan: boolean = false;
  onScan: () => void = () => {
  };
  onCancel: () => void = () => {
  };

  aboutToAppear(): void {
    this.chosenColor = normalizedPaperColor(this.startColor);
    this.chosenSize = PAPER_SIZES.indexOf(this.startSize) >= 0 ? this.startSize : 'A4';
    this.chosenOrientation = this.startOrientation === 'landscape' ? 'landscape' : 'portrait';
  }

  private choosesSize(): boolean {
    return this.adding || this.defaults;
  }

  private chosen(): PagePaper {
    const p: PagePaper = {
      template: this.selected,
      size: this.chosenSize,
      orientation: this.chosenSize === ENDLESS ? 'portrait' : this.chosenOrientation,
      color: this.chosenColor
    };
    return p;
  }

  build() {
    // Laid out as flow 2's Templates A1: the close button and the title, the papers with the
    // options beside them (under them when narrow), and the summary with the buttons at the foot.
    Column() {
      Row({ space: Spacing.s3 }) {
        Column() {
          InkIcon({ path: IconPaths.close, color: this.c().onSurface, iconSize: 18 })
        }
        .justifyContent(FlexAlign.Center)
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .borderRadius(12)
        .backgroundColor(this.c().surface)
        .accessibilityText($r('app.string.cancel'))
        .onClick(() => this.onCancel())
        Text(this.defaults ? $r('app.string.paper_for_new_pages') : this.adding ? $r('app.string.add_page') :
          $r('app.string.change_paper'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
        Blank().width(Size.hitTarget)
      }
      .width('100%')
      .constraintSize({ minHeight: 64 })
      .padding({ left: Spacing.s4, right: Spacing.s4 })
      Divider().color(this.c().surfaceSunken)
      // The categories with papers: only Paper so far.
      if (this.adding) {
        Row() {
          Text($r('app.string.paper_category'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().surface)
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .borderRadius(Radius.full)
            .backgroundColor(this.c().onSurface)
            .id('paperCategory')
          if (this.canScan) {
            Row({ space: Spacing.s1 }) {
              InkIcon({ path: IconPaths.scan, color: this.c().onSurface, iconSize: 16 })
              Text($r('app.string.sc_scan'))
                .fontSize(TypeSize.footnote)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurface)
            }
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .constraintSize({ minHeight: 44 })
            .margin({ start: LengthMetrics.vp(Spacing.s2) })
            .borderRadius(Radius.full)
            .border({ width: 1, color: this.c().outline, radius: Radius.full })
            .accessibilityGroup(true)
            .accessibilityText($r('app.string.sc_scan_pages'))
            .onClick(() => this.onScan())
            .id('paperScan')
          }
        }
        .width('100%')
        .padding({ left: Spacing.s6, right: Spacing.s6, top: Spacing.s4 })
      }

      if (this.narrow) {
        Scroll() {
          Column({ space: Spacing.s4 }) {
            this.paperGrid('1fr 1fr 1fr')
            this.options()
          }
          .padding({ left: Spacing.s6, right: Spacing.s6, top: Spacing.s4, bottom: Spacing.s4 })
        }
        .layoutWeight(1)
      } else {
        Row() {
          Scroll() {
            this.paperGrid('1fr 1fr 1fr 1fr 1fr')
          }
          .layoutWeight(1)
          .height('100%')
          .padding({ left: Spacing.s6, right: Spacing.s6, top: Spacing.s4, bottom: Spacing.s4 })
          Divider().vertical(true).color(this.c().surfaceSunken)
          Scroll() {
            this.options()
          }
          .width(240)
          .height('100%')
          .align(Alignment.TopStart)
          .padding({ left: 20, right: 20, top: Spacing.s4, bottom: Spacing.s4 })
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Top)
      }

      Divider().color(this.c().surfaceSunken)
      Row({ space: Spacing.s3 }) {
        Text(this.summary())
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
        Button($r('app.string.cancel'))
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceRaised)
          .border({ width: 1, color: this.c().outline })
          .borderRadius(14)
          .constraintSize({ minHeight: 52 })
          .padding({ left: 22, right: 22 })
          .onClick(() => this.onCancel())
        Button(this.defaults ? $r('app.string.paper_save') : this.adding ? $r('app.string.add_page') :
          $r('app.string.apply'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .borderRadius(14)
          .constraintSize({ minHeight: 52 })
          .padding({ left: 26, right: 26 })
          .id('confirmPaper')
          .onClick(() => {
            this.onConfirm(this.selected, this.atEnd);
            this.onConfirmPaper(this.chosen(), this.atEnd, this.useForNew);
          })
      }
      .width('100%')
      .padding({ left: Spacing.s6, right: Spacing.s6, top: 14, bottom: 14 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surfaceRaised)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      this.narrow = (newArea.width as number) < 600;
    })
  }

  @Builder
  paperGrid(columns: string) {
    Grid() {
      ForEach(orderTemplates(this.templates), (t: string) => {
        GridItem() {
          Column({ space: Spacing.s2 }) {
            TemplatePreview({ template: t, previewWidth: 104, paperColor: this.chosenColor })
              .borderRadius(6)
              .padding(this.selected === t ? 3 : 0)
              .border({ width: this.selected === t ? 3 : 1, color: this.selected === t ? this.c().accent : this.c().outline })
            Text(templateLabel(t))
              .fontSize(TypeSize.footnote)
              .fontWeight(FontWeights.callout)
              .fontColor(this.selected === t ? this.c().accent : this.c().onSurface)
          }
          .onClick(() => this.onPick(t))
          .id(`template-${t}`)
        }
      }, (t: string) => t)
    }
    .columnsTemplate(columns)
    .columnsGap(Spacing.s3)
    .rowsGap(20)
    .layoutDirection(GridDirection.Row)
    .maxCount(100)
  }

  @Builder
  options() {
    Column({ space: Spacing.s4 }) {
      Column({ space: Spacing.s2 }) {
        Text($r('app.string.paper_color'))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurfaceMuted)
        Row({ space: Spacing.s1 }) {
          ForEach(PAPER_COLOR_NAMES, (name: string) => {
            this.swatch(name)
          }, (name: string) => name)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      if (this.choosesSize()) {
        Column({ space: Spacing.s2 }) {
          Text($r('app.string.paper_size'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            ForEach(PAPER_SIZES, (size: string) => {
              this.chip(size === ENDLESS ? this.text($r('app.string.paper_size_endless')) : size, this.chosenSize === size,
                `paperSize-${size}`, () => {
                  this.chosenSize = size;
                })
            }, (size: string) => size)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        if (this.chosenSize !== ENDLESS) {
          Column({ space: Spacing.s2 }) {
            Text($r('app.string.paper_orientation'))
              .fontSize(TypeSize.footnote)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurfaceMuted)
            Row({ space: 6 }) {
              this.chip(this.text($r('app.string.paper_portrait_chip')), this.chosenOrientation === 'portrait',
                'paperOrientation-portrait', () => {
                  this.chosenOrientation = 'portrait';
                })
              this.chip(this.text($r('app.string.paper_landscape_chip')), this.chosenOrientation === 'landscape',
                'paperOrientation-landscape', () => {
                  this.chosenOrientation = 'landscape';
                })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
        }
      }
      if (this.adding) {
        Column({ space: Spacing.s1 }) {
          Text($r('app.string.paper_where'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
          this.positionRow($r('app.string.after_this_page'), false)
          this.positionRow($r('app.string.at_the_end'), true)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
      }
      if (this.adding) {
        Row() {
          Text($r('app.string.use_for_new_pages'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          InkSwitch({
            isOn: this.useForNew,
            label: $r('app.string.use_for_new_pages')
          })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .accessibilityGroup(true)
        .accessibilityText($r('app.string.use_for_new_pages'))
        .accessibilityChecked(this.useForNew)
        .onClick(() => {
          this.useForNew = !this.useForNew;
        })
        .id('useForNewPages')
      }
      Text(this.defaults ? $r('app.string.paper_defaults_hint') :
        this.choosesSize() && this.chosenSize === ENDLESS ? $r('app.string.paper_endless_hint') : $r('app.string.paper_note'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  swatch(name: string) {
    Column() {
      Column()
        .width(30)
        .height(30)
        .borderRadius(15)
        .backgroundColor(arkColor(paperColorHex(name)))
        .border({ width: 1, color: (paperColorName(this.chosenColor) || 'white') === name ? Color.Transparent : this.c().outlineStrong })
    }
    .justifyContent(FlexAlign.Center)
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .borderRadius(Size.hitTarget / 2)
    .border({ width: 2, color: (paperColorName(this.chosenColor) || 'white') === name ? this.c().accent : Color.Transparent })
    .accessibilityText(this.text(name === 'cream' ? $r('app.string.paper_cream') : name === 'gray' ?
      $r('app.string.paper_gray') : name === 'dark' ? $r('app.string.paper_dark') : $r('app.string.paper_white')))
    .accessibilitySelected((paperColorName(this.chosenColor) || 'white') === name)
    .onClick(() => {
      this.chosenColor = normalizedPaperColor(name);
    })
    .id(`paperColor-${name}`)
  }

  @Builder
  chip(label: string, on: boolean, id: string, pick: () => void) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontWeight(FontWeights.callout)
      .fontColor(on ? this.c().surface : this.c().onSurface)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .constraintSize({ minHeight: 36 })
      .borderRadius(Radius.full)
      .backgroundColor(on ? this.c().onSurface : this.c().surfaceRaised)
      .border({ width: 1, color: on ? Color.Transparent : this.c().outline, radius: Radius.full })
      .accessibilitySelected(on)
      .onClick(() => pick())
      .id(id)
  }

  private text(r: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(r.id);
    } catch (e) {
      return '';
    }
  }

  /** "Lined, cream, A4 portrait": the paper, its color, then the size and orientation. */
  private summary(): string {
    const rm = getContext(this).resourceManager;
    const name = paperColorName(this.chosenColor);
    const color = this.text(name === 'cream' ? $r('app.string.paper_color_cream') : name === 'gray' ?
      $r('app.string.paper_color_gray') : name === 'dark' ? $r('app.string.paper_color_dark') :
      $r('app.string.paper_color_white'));
    if (this.choosesSize()) {
      const size = this.chosenSize === ENDLESS ? this.text($r('app.string.paper_size_endless')) :
        `${this.chosenSize} ${this.text(this.chosenOrientation === 'landscape' ? $r('app.string.paper_landscape') : $r('app.string.paper_portrait'))}`;
      return rm.getStringSync($r('app.string.paper_summary_full').id, templateLabel(this.selected), color, size);
    }
    const orientation = rm.getStringSync(this.pageHeight >= this.pageWidth ? $r('app.string.paper_portrait').id :
      $r('app.string.paper_landscape').id);
    const size = paperSizeName(this.pageWidth, this.pageHeight);
    return rm.getStringSync($r('app.string.paper_summary_full').id, templateLabel(this.selected), color,
      size.length > 0 ? `${size} ${orientation}` : orientation);
  }

  @Builder
  positionRow(label: Resource, atEnd: boolean) {
    Row({ space: Spacing.s2 }) {
      Radio({ value: atEnd ? 'end' : 'after', group: 'paperWhere' })
        .checked(this.atEnd === atEnd)
        .radioStyle({ checkedBackgroundColor: this.c().accent, uncheckedBorderColor: this.c().outlineStrong })
        .width(20)
        .height(20)
        .hitTestBehavior(HitTestMode.None)
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .accessibilityText(label)
    .onClick(() => {
      this.atEnd = atEnd;
    })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
