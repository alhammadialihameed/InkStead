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
          GridItem() {
            this.addTile()
          }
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
  addTile() {
    Column({ space: Spacing.s1 }) {
      Column() {
        InkIcon({ path: IconPaths.plus, color: this.c().accent })
      }
      .width('100%')
      .aspectRatio(0.707)
      .justifyContent(FlexAlign.Center)
      .borderRadius(Radius.s)
      .border({ width: 1, color: this.c().outline, style: BorderStyle.Dashed })

      Text($r('app.string.add_page'))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().accent)
    }
    .onClick(() => this.onAdd())
    .id('overviewAddPage')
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
  onPick: (template: string) => void = () => {
  };
  onConfirm: (template: string, atEnd: boolean) => void = () => {
  };
  onCancel: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s4 }) {
      Text(this.adding ? $r('app.string.add_page') : $r('app.string.change_paper'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .width('100%')

      Grid() {
        ForEach(this.templates, (t: string) => {
          GridItem() {
            Column({ space: Spacing.s2 }) {
              TemplatePreview({ template: t, previewWidth: 88 })
                .borderRadius(Radius.s)
                .border({ width: this.selected === t ? 3 : 1, color: this.selected === t ? this.c().accent : this.c().outline })
              Text(templateLabel(t))
                .fontSize(TypeSize.footnote)
                .fontColor(this.selected === t ? this.c().accent : this.c().onSurface)
            }
            .onClick(() => this.onPick(t))
            .id(`template-${t}`)
          }
        }, (t: string) => t)
      }
      .columnsTemplate('1fr 1fr 1fr')
      .rowsGap(Spacing.s4)
      .layoutWeight(1)

      if (this.adding) {
        Row({ space: Spacing.s2 }) {
          this.positionRow($r('app.string.after_this_page'), false)
          this.positionRow($r('app.string.at_the_end'), true)
        }
        .width('100%')
      }

      Row({ space: Spacing.s3 }) {
        Blank()
        Button($r('app.string.cancel'))
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceSunken)
          .onClick(() => this.onCancel())
        Button(this.adding ? $r('app.string.add_page') : $r('app.string.apply'))
          .fontColor(this.c().onAccent)
          .backgroundColor(this.c().accent)
          .id('confirmPaper')
          .onClick(() => this.onConfirm(this.selected, this.atEnd))
      }
      .width('100%')
    }
    .padding(Spacing.s6)
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  positionRow(label: Resource, atEnd: boolean) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.atEnd === atEnd ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .height(36)
      // A 48 vp touch target around the smaller visual (design/accessibility.md).
      .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
      .borderRadius(Radius.full)
      .backgroundColor(this.atEnd === atEnd ? this.c().accentContainer : this.c().surfaceRaised)
      .border({ width: 1, color: this.atEnd === atEnd ? this.c().accentContainer : this.c().outline })
      .onClick(() => {
        this.atEnd = atEnd;
      })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
