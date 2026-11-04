// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { PageSummary } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { EditorController } from './EditorController';
import { drawTemplate, templateLabel } from './TemplateRenderer';
import { inkContextMenu } from '../design/SheetStyle';

/**
 * Page overview (PAG-08) with a Bookmarks tab (PAG-10). On tablets it is the document panel on
 * the leading side; on phones it fills a sheet. Long press a page for duplicate, move, delete,
 * bookmark and paper.
 */
@Component
export struct PageOverview {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  controller: EditorController | undefined = undefined;
  @Prop pages: PageSummary[] = [];
  @Prop currentIndex: number = 0;
  @Prop columns: number = 1;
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
        Grid() {
          ForEach(this.pages, (p: PageSummary, i: number) => {
            GridItem() {
              this.thumbnail(p, i)
            }
          }, (p: PageSummary) => `${p.id}-${p.index}-${p.template}-${p.bookmarked}-${p.modifiedMs}`)
        }
        .columnsTemplate(this.template())
        .columnsGap(Spacing.s3)
        .rowsGap(Spacing.s4)
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s6 })
        .layoutWeight(1)
        .cachedCount(4)
        .id('pageGrid')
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
          InkIcon({ path: IconPaths.bookmark, color: this.c().danger, iconSize: 18 })
            .margin({ top: LengthMetrics.vp(2), end: LengthMetrics.vp(4) })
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
    .onClick(() => this.onOpen(i))
    .bindContextMenu(this.pageMenu(p, i), ResponseType.LongPress, inkContextMenu())
    .accessibilityText(`${i + 1}`)
  }

  @Builder
  pageMenu(p: PageSummary, i: number) {
    Menu() {
      MenuItem({ content: $r('app.string.duplicate_page') })
        .onClick(() => this.onDuplicate(p.id))
      MenuItem({ content: p.bookmarked ? $r('app.string.remove_bookmark') : $r('app.string.bookmark_page') })
        .onClick(() => this.onBookmark(p.id, !p.bookmarked))
      MenuItem({ content: $r('app.string.change_paper') })
        .onClick(() => this.onChangePaper(p.id))
      if (i > 0) {
        MenuItem({ content: $r('app.string.move_earlier') })
          .onClick(() => this.onMove(i, i - 1))
      }
      if (i < this.pages.length - 1) {
        MenuItem({ content: $r('app.string.move_later') })
          .onClick(() => this.onMove(i, i + 1))
      }
      MenuItem({ content: $r('app.string.delete_page') })
        .contentFontColor(this.c().danger)
        .onClick(() => this.onDelete(p.id))
    }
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
                Text(templateLabel(p.template))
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
  @Prop pages: PageSummary[] = [];
  @Prop @Watch('scrollToCurrent') currentIndex: number = 0;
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

            Text(`${i + 1}`)
              .fontSize(TypeSize.caption)
              .fontWeight(i === this.currentIndex ? FontWeights.headline : FontWeights.body)
              .fontColor(i === this.currentIndex ? this.c().accent : this.c().onSurfaceMuted)
          }
          .width('100%')
          .onClick(() => this.onOpen(i))
          .accessibilityText(`${i + 1}`)
          .id(`stripPage-${i}`)
        }
      }, (p: PageSummary) => `${p.id}-${p.index}-${p.modifiedMs}`)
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

/** A small drawing of a template, for the paper picker. */
@Component
export struct TemplatePreview {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop template: string = 'blank';
  @Prop previewWidth: number = 88;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private readonly pageW: number = 595.28;
  private readonly pageH: number = 841.89;

  build() {
    Canvas(this.ctx)
      .width(this.previewWidth)
      .height(this.previewWidth * this.pageH / this.pageW)
      .backgroundColor(inkColors(this.colorMode).page)
      .onReady(() => this.draw())
  }

  private draw(): void {
    const k = this.previewWidth / this.pageW;
    this.ctx.setTransform(k, 0, 0, k, 0, 0);
    this.ctx.clearRect(0, 0, this.pageW, this.pageH);
    drawTemplate(this.ctx, this.template, this.pageW, this.pageH, inkColors(this.colorMode).templateLine,
      px2vp(1) / k);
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
  /** True for "Add page", false for "Change paper". */
  @Prop adding: boolean = true;
  @State atEnd: boolean = false;
  @State narrow: boolean = false;
  onPick: (template: string) => void = () => {
  };
  onConfirm: (template: string, atEnd: boolean) => void = () => {
  };
  onCancel: () => void = () => {
  };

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
        Text(this.adding ? $r('app.string.add_page') : $r('app.string.change_paper'))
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
        Text(templateLabel(this.selected))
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
        Button(this.adding ? $r('app.string.add_page') : $r('app.string.apply'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .borderRadius(14)
          .constraintSize({ minHeight: 52 })
          .padding({ left: 26, right: 26 })
          .id('confirmPaper')
          .onClick(() => this.onConfirm(this.selected, this.atEnd))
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
      ForEach(this.templates, (t: string) => {
        GridItem() {
          Column({ space: Spacing.s2 }) {
            TemplatePreview({ template: t, previewWidth: 104 })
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
      Text($r('app.string.paper_note'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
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
