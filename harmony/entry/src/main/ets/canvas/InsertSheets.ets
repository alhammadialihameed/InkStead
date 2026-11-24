// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { LinkRef, PageSummary } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { AppSettings } from '../common/AppSettings';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CanvasLibrary, LayerInfo, Sticker, StickerPack } from './CanvasApi';
import { typedLinkTarget, TABLE_MAX_COLS, TABLE_MAX_ROWS } from './Inserts';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkSearchField, InkSwitch, InkTextField } from 'inkdesign';

// Sheets of the Insert menu and the notebook's more menu: the table size picker (PAG-16),
// stickers (PAG-18), links with "Linked from" (PAG-12) and the PDF export (PEN-20). Built from
// design/components.css: sheet header, list rows, chips.

@Component
export struct SheetHeader {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop title: ResourceStr = '';
  onClose: () => void = () => {
  };

  build() {
    Row() {
      Text(this.title)
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(inkColors(this.colorMode).onSurface)
        .layoutWeight(1)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.close, color: inkColors(this.colorMode).onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.canvas_close'))
      .onClick(() => this.onClose())
    }
    .width('100%')
    .padding({ start: LengthMetrics.vp(Spacing.s4), end: LengthMetrics.vp(Spacing.s2), top: LengthMetrics.vp(Spacing.s2) })
  }
}

/** Table size: drag or tap over a grid of cells (PAG-16). */
@Component
export struct TablePicker {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State private rows: number = 3;
  @State private cols: number = 3;
  onPick: (rows: number, cols: number) => void = () => {
  };
  private cell: number = 26;

  build() {
    Column({ space: Spacing.s2 }) {
      Text(`${this.rows} × ${this.cols}`)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
      Column({ space: 3 }) {
        ForEach(this.range(TABLE_MAX_ROWS), (r: number) => {
          Row({ space: 3 }) {
            ForEach(this.range(TABLE_MAX_COLS), (col: number) => {
              Column()
                .width(this.cell)
                .height(this.cell * 0.7)
                .borderRadius(3)
                .backgroundColor(r < this.rows && col < this.cols ? this.c().accentContainer : this.c().surface)
                .border({ width: 1, color: r < this.rows && col < this.cols ? this.c().accent : this.c().outline })
                .onClick(() => {
                  this.rows = r + 1;
                  this.cols = col + 1;
                  this.onPick(this.rows, this.cols);
                })
            }, (col: number) => `${col}`)
          }
        }, (r: number) => `${r}`)
      }
      .onTouch((e: TouchEvent) => {
        if (e.touches.length === 0) {
          return;
        }
        const t = e.touches[0];
        this.cols = Math.max(1, Math.min(TABLE_MAX_COLS, Math.ceil(t.x / (this.cell + 3))));
        this.rows = Math.max(1, Math.min(TABLE_MAX_ROWS, Math.ceil(t.y / (this.cell * 0.7 + 3))));
        if (e.type === TouchType.Up) {
          this.onPick(this.rows, this.cols);
        }
      })
    }
    .padding(Spacing.s3)
  }

  private range(n: number): number[] {
    const out: number[] = [];
    for (let i = 0; i < n; i++) {
      out.push(i);
    }
    return out;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Stickers (PAG-18): packs as tabs, a search field and a grid; a tap places one. */
@Component
export struct StickerSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  library: CanvasLibrary | undefined = undefined;
  onPick: (pack: StickerPack, sticker: Sticker) => void = () => {
  };
  onClose: () => void = () => {
  };
  @State private packs: StickerPack[] = [];
  @State private pack: string = '';
  @State private query: string = '';
  @State private items: Sticker[] = [];

  aboutToAppear(): void {
    try {
      this.packs = (this.library?.stickerPacks() ?? []).filter((p: StickerPack) => !p.hidden);
    } catch (e) {
      this.packs = [];
    }
    this.pack = this.packs.length > 0 ? this.packs[0].id : '';
    this.load();
  }

  build() {
    Column({ space: Spacing.s2 }) {
      SheetHeader({ title: $r('app.string.insert_sticker'), onClose: () => this.onClose() })
      InkSearchField({
        value: this.query,
        placeholder: $r('app.string.sticker_search'),
        editMenu: aiTextMenu(),
        onQuery: (v: string) => {
          this.query = v;
          this.load();
        }
      })
        .margin({ left: Spacing.s4, right: Spacing.s4 })
      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(this.packs, (p: StickerPack) => {
            Text(p.name)
              .fontSize(TypeSize.subhead)
              .fontColor(this.pack === p.id ? this.c().onAccentContainer : this.c().onSurface)
              .padding({ left: Spacing.s3, right: Spacing.s3 })
              .constraintSize({ minHeight: 32 })
              // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
              .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
              .borderRadius(Radius.full)
              .backgroundColor(this.pack === p.id ? this.c().accentContainer : this.c().surface)
              .border({ width: 1, color: this.c().outline })
              .onClick(() => {
                this.pack = p.id;
                this.load();
              })
          }, (p: StickerPack) => p.id)
        }
        .padding({ left: Spacing.s4, right: Spacing.s4 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      if (this.items.length === 0) {
        Text($r('app.string.sticker_none'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding(Spacing.s4)
      }
      Grid() {
        ForEach(this.items, (s: Sticker) => {
          GridItem() {
            Column({ space: 2 }) {
              if (s.kind === 'inkj') {
                Text(s.name)
                  .fontSize(TypeSize.caption)
                  .fontColor(this.c().onSurface)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .textAlign(TextAlign.Center)
              } else {
                Image(`file://${s.path}`)
                  .width(56)
                  .height(56)
                  .objectFit(ImageFit.Contain)
                  .alt($r('app.string.sticker_loading'))
              }
            }
            .justifyContent(FlexAlign.Center)
            .width('100%')
            .height(72)
            .borderRadius(Radius.m)
            .backgroundColor(this.c().surface)
            .accessibilityText(s.name)
            .onClick(() => {
              const p = this.packs.find((x: StickerPack) => x.id === this.pack);
              if (p !== undefined) {
                this.onPick(p, s);
              }
            })
          }
        }, (s: Sticker) => s.id)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr')
      .rowsGap(Spacing.s2)
      .columnsGap(Spacing.s2)
      .padding({ left: Spacing.s4, right: Spacing.s4 })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  private load(): void {
    try {
      this.items = this.pack.length === 0 || this.library === undefined ? [] :
        this.library.stickers(this.pack, this.query, AppSettings.languageTag().substring(0, 2));
    } catch (e) {
      this.items = [];
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * A link on the selection or a link area (PAG-12): a page of this notebook, a note or notebook
 * by name, or a web address; and the notes that link to this page ("Linked from").
 */
@Component
export struct LinkSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop pages: PageSummary[] = [];
  @Prop currentPage: string = '';
  /** Library path of this notebook, for the `[[Path/Notebook.ink#p-id]]` page links (PAG-12). */
  @Prop notebookPath: string = '';
  @Prop backlinks: LinkRef[] = [];
  @Prop canLink: boolean = true;
  @State private target: string = '';
  onLink: (target: string) => void = () => {
  };
  onOpenBacklink: (ref: LinkRef) => void = () => {
  };
  onClose: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s2 }) {
      SheetHeader({ title: $r('app.string.link_title'), onClose: () => this.onClose() })
      if (this.canLink) {
        Row({ space: Spacing.s2 }) {
          InkTextField({
            value: this.target,
            placeholder: $r('app.string.link_placeholder'),
            editMenu: aiTextMenu(),
            onValue: (v: string) => {
              this.target = v;
            },
            onDone: () => this.submit()
          })
            .layoutWeight(1)
          InkButton({
            label: $r('app.string.link_add'),
            variant: InkButtonVariant.PRIMARY,
            available: this.target.trim().length > 0,
            onTap: () => this.submit()
          })
        }
        .padding({ left: Spacing.s4, right: Spacing.s4 })

        Text($r('app.string.link_pages'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ start: LengthMetrics.vp(Spacing.s4), top: LengthMetrics.vp(Spacing.s2) })
        Scroll() {
          Row({ space: Spacing.s2 }) {
            ForEach(this.pages.filter((p: PageSummary) => p.id !== this.currentPage), (p: PageSummary) => {
              Text($r('app.string.canvas_page_number', p.index + 1))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
                .padding({ left: Spacing.s3, right: Spacing.s3 })
                .constraintSize({ minHeight: 32 })
                // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
                .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
                .borderRadius(Radius.full)
                .backgroundColor(this.c().surface)
                .border({ width: 1, color: this.c().outline })
                .onClick(() => this.onLink(`[[${this.notebookPath}#${p.id}]]`))
            }, (p: PageSummary) => p.id)
          }
          .padding({ left: Spacing.s4, right: Spacing.s4 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      Text($r('app.string.link_linked_from'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ start: LengthMetrics.vp(Spacing.s4), top: LengthMetrics.vp(Spacing.s3) })
      if (this.backlinks.length === 0) {
        Text($r('app.string.link_no_backlinks'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ start: LengthMetrics.vp(Spacing.s4) })
      }
      List() {
        ForEach(this.backlinks, (ref: LinkRef) => {
          ListItem() {
            Column({ space: 2 }) {
              Text(ref.sourceTitle)
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(ref.context)
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
            .onClick(() => this.onOpenBacklink(ref))
          }
        }, (ref: LinkRef) => `${ref.sourcePath}:${ref.line}`)
      }
      .layoutWeight(1)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .height('100%')
  }

  private submit(): void {
    const t = typedLinkTarget(this.target);
    if (t.length > 0) {
      this.onLink(t);
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Notebook PDF export (PEN-20): which pages, which layers, tape shown or left out. */
@Component
export struct PdfExportSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop layers: LayerInfo[] = [];
  @Prop pageCount: number = 1;
  @State private allPages: boolean = true;
  @State private chosen: string[] = [];
  @State private tape: boolean = true;
  onExport: (allPages: boolean, layerIds: string[], tape: boolean) => void = () => {
  };
  onClose: () => void = () => {
  };

  aboutToAppear(): void {
    this.chosen = this.layers.filter((l: LayerInfo) => l.visible).map((l: LayerInfo) => l.id);
  }

  build() {
    Column({ space: Spacing.s3 }) {
      SheetHeader({ title: $r('app.string.export_pdf'), onClose: () => this.onClose() })
      Row({ space: Spacing.s2 }) {
        this.choice($r('app.string.export_all_pages', this.pageCount), true)
        this.choice($r('app.string.export_this_page'), false)
      }
      .padding({ left: Spacing.s4, right: Spacing.s4 })
      Text($r('app.string.canvas_layers'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ start: LengthMetrics.vp(Spacing.s4) })
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(Spacing.s2), cross: LengthMetrics.vp(Spacing.s2) } }) {
        ForEach(this.layers, (l: LayerInfo) => {
          Text(l.name)
            .fontSize(TypeSize.subhead)
            .fontColor(this.chosen.indexOf(l.id) >= 0 ? this.c().onAccentContainer : this.c().onSurface)
            .padding({ left: Spacing.s3, right: Spacing.s3 })
            .constraintSize({ minHeight: 32 })
            // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
            .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .borderRadius(Radius.full)
            .backgroundColor(this.chosen.indexOf(l.id) >= 0 ? this.c().accentContainer : this.c().surface)
            .border({ width: 1, color: this.c().outline })
            .onClick(() => {
              const at = this.chosen.indexOf(l.id);
              this.chosen = at >= 0 ? this.chosen.filter((id: string) => id !== l.id) : this.chosen.concat([l.id]);
            })
        }, (l: LayerInfo) => l.id)
      }
      .padding({ left: Spacing.s4, right: Spacing.s4 })
      Row() {
        Text($r('app.string.export_tape'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkSwitch({
          isOn: this.tape,
          label: $r('app.string.export_tape'),
          onToggle: (on: boolean) => {
            this.tape = on;
          }
        })
      }
      .padding({ left: Spacing.s4, right: Spacing.s4 })
      Text($r('app.string.export_outline_note'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: Spacing.s4, right: Spacing.s4 })
      InkButton({
        label: $r('app.string.export_pdf_action'),
        variant: InkButtonVariant.PRIMARY,
        available: this.chosen.length > 0,
        controlId: 'exportPdf',
        onTap: () => this.onExport(this.allPages, this.chosen, this.tape)
      })
        .margin({ start: LengthMetrics.vp(Spacing.s4) })
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  choice(label: Resource, all: boolean) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.allPages === all ? this.c().onAccentContainer : this.c().onSurface)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .constraintSize({ minHeight: 32 })
      // A 48 vp touch target around the smaller visual, and the whole chip once large text makes it taller (design/accessibility.md).
      .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(Radius.full)
      .backgroundColor(this.allPages === all ? this.c().accentContainer : this.c().surface)
      .border({ width: 1, color: this.c().outline })
      .onClick(() => {
        this.allPages = all;
      })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
