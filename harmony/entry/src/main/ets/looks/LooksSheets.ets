// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BuiltinCover, LibraryItem } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import {
  builtinCoverPicture,
  builtinCovers,
  CoverPicture,
  folderColors,
  folderSymbols,
  notebookCoverPicture,
  pickCoverPicture
} from './LooksBridge';
import {
  builtinCoverIdOf,
  builtinCoverValue,
  COVER_SHEET_PX,
  coverChoiceOf,
  folderColorHex,
  ON_COLOR
} from './LooksModel';
import { colorLabel, coverLabel, FolderArt, isDark, symbolLabel, symbolResource } from './LooksViews';
import { InkButton, InkButtonVariant } from 'inkdesign';

// M9 sheets: "Color and symbol" for a folder and "Cover" for a notebook. Changes apply at once;
// Done closes. Drawn as overlays inside the screen, like the folder picker.

const SWATCH = 36;
const SYMBOL_CELL = 44;

/** "Color and symbol": the folder's preview, 10 colors and None, 12 symbols and None. */
@Component
export struct ColorSymbolSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop item: LibraryItem = {
    path: '', name: '', kind: 'folder', parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0
  };
  @State color: string = '';
  @State symbol: string = '';
  private colors: string[] = [];
  private symbols: string[] = [];
  onDone: () => void = () => {
  };

  aboutToAppear(): void {
    this.color = this.item.color ?? '';
    this.symbol = this.item.symbol ?? '';
    this.colors = folderColors();
    this.symbols = folderSymbols();
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.onDone())

      Column() {
        sheetHeader($r('app.string.looks_color_symbol_title'), this.c(), () => this.onDone())
        Scroll() {
          Column({ space: Spacing.s4 }) {
            Column({ space: Spacing.s2 }) {
              FolderArt({ color: this.color, symbol: this.symbol, artSize: 72 })
              Text(this.item.name)
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .padding(Spacing.s3)
            .borderRadius(Radius.l)
            .backgroundColor(this.c().surfaceSunken)
            .id('looksPreview')

            sectionTitle($r('app.string.looks_color'), this.c())
            Flex({ wrap: FlexWrap.Wrap }) {
              this.colorSwatch('')
              ForEach(this.colors, (name: string) => {
                this.colorSwatch(name)
              }, (name: string) => name)
            }
            .width('100%')

            sectionTitle($r('app.string.looks_symbol'), this.c())
            Flex({ wrap: FlexWrap.Wrap }) {
              this.symbolCell('')
              ForEach(this.symbols, (name: string) => {
                this.symbolCell(name)
              }, (name: string) => name)
            }
            .width('100%')
          }
          .padding(Spacing.s4)
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
      .width('90%')
      .height('75%')
      .constraintSize({ maxWidth: 480 })
      .borderRadius(Radius.xl)
      .backgroundColor(this.c().surfaceRaised)
      .clip(true)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  colorSwatch(name: string) {
    Stack() {
      if (name.length === 0) {
        SymbolGlyph($r('sys.symbol.nosign'))
          .fontSize(SWATCH * 0.7)
          .fontColor([this.c().onSurfaceMuted])
      } else {
        Circle({ width: SWATCH, height: SWATCH })
          .fill(folderColorHex(name, isDark(this.colorMode)) ?? this.c().outline)
        if (this.color === name) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(SWATCH * 0.5)
            .fontColor([ON_COLOR])
        }
      }
    }
    .width(SWATCH + 8)
    .height(SWATCH + 8)
    .borderRadius((SWATCH + 8) / 2)
    .border({ width: 2, color: this.color === name ? this.c().onSurface : Color.Transparent })
    .margin(Spacing.s1)
    .onClick(() => this.pickColor(name))
    .accessibilityText(colorLabel(name))
    .id(`looksColor-${name.length > 0 ? name : 'none'}`)
  }

  @Builder
  symbolCell(name: string) {
    Stack() {
      if (name.length === 0) {
        SymbolGlyph($r('sys.symbol.nosign'))
          .fontSize(22)
          .fontColor([this.c().onSurfaceMuted])
      } else {
        SymbolGlyph(symbolResource(name))
          .fontSize(22)
          .fontColor([this.symbol === name ? this.c().onAccentContainer : this.c().onSurface])
      }
    }
    .width(SYMBOL_CELL)
    .height(SYMBOL_CELL)
    .borderRadius(Radius.m)
    .backgroundColor(this.symbol === name ? this.c().accentContainer : Color.Transparent)
    .margin(Spacing.s1)
    .onClick(() => this.pickSymbol(name))
    .accessibilityText(symbolLabel(name))
    .id(`looksSymbol-${name.length > 0 ? name : 'none'}`)
  }

  private pickColor(name: string): void {
    if (name === this.color) {
      return;
    }
    try {
      LibraryApi.of(getContext(this)).setFolderColor(this.item.path, name.length > 0 ? name : null);
      this.color = name;
      bumpLibrary();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'setFolderColor failed: %{public}s', errorText(e));
      toast($r('app.string.toast_failed'));
    }
  }

  private pickSymbol(name: string): void {
    if (name === this.symbol) {
      return;
    }
    try {
      LibraryApi.of(getContext(this)).setFolderSymbol(this.item.path, name.length > 0 ? name : null);
      this.symbol = name;
      bumpLibrary();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'setFolderSymbol failed: %{public}s', errorText(e));
      toast($r('app.string.toast_failed'));
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** One built-in cover of the sheet with its picture once decoded (the stub draws none). */
class CoverTile {
  id: string;
  name: string;
  color: string;
  map: image.PixelMap | undefined = undefined;

  constructor(cover: BuiltinCover) {
    this.id = cover.id;
    this.name = cover.name;
    this.color = cover.color;
  }
}

/** "Cover": Plain color, First page, the built-in covers, a picture of one's own. */
@Component
export struct CoverSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop item: LibraryItem = {
    path: '', name: '', kind: 'notebook', parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0
  };
  @State cover: string = '';
  @State tiles: CoverTile[] = [];
  /** The notebook's own cover picture (first page or picture) once it is chosen and drawn. */
  @State ownMap: image.PixelMap | undefined = undefined;
  @State busy: boolean = false;
  onDone: () => void = () => {
  };

  aboutToAppear(): void {
    this.cover = this.item.cover ?? '';
    this.tiles = builtinCovers().map((c: BuiltinCover) => new CoverTile(c));
    this.tiles.forEach((t: CoverTile, i: number) => {
      builtinCoverPicture(t.id, COVER_SHEET_PX).then((m: image.PixelMap | undefined) => {
        if (m !== undefined && i < this.tiles.length && this.tiles[i].id === t.id) {
          const tile = new CoverTile({ id: t.id, name: t.name, color: t.color });
          tile.map = m;
          this.tiles.splice(i, 1, tile);
        }
      });
    });
    this.loadOwn(this.item);
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.onDone())

      Column() {
        sheetHeader($r('app.string.looks_cover_title'), this.c(), () => this.onDone())
        Scroll() {
          Column({ space: Spacing.s4 }) {
            Grid() {
              GridItem() {
                this.plainTile()
              }

              GridItem() {
                this.pageTile()
              }

              if (coverChoiceOf(this.cover) === 'image') {
                GridItem() {
                  this.pictureTile()
                }
              }
            }
            .columnsTemplate('1fr 1fr 1fr')
            .columnsGap(Spacing.s3)
            .rowsGap(Spacing.s3)
            .width('100%')

            sectionTitle($r('app.string.looks_covers'), this.c())
            Grid() {
              ForEach(this.tiles, (t: CoverTile) => {
                GridItem() {
                  this.builtinTile(t)
                }
              }, (t: CoverTile) => `${t.id}|${t.map === undefined ? 0 : 1}`)
            }
            .columnsTemplate('1fr 1fr 1fr')
            .columnsGap(Spacing.s3)
            .rowsGap(Spacing.s3)
            .width('100%')

            Button({ type: ButtonType.Capsule, stateEffect: true }) {
              Row({ space: Spacing.s2 }) {
                SymbolGlyph($r('sys.symbol.picture'))
                  .fontSize(20)
                  .fontColor([this.c().accent])
                Text($r('app.string.looks_choose_picture'))
                  .fontSize(TypeSize.callout)
                  .fontColor(this.c().accent)
              }
              .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
            }
            .height(Size.hitTarget)
            .backgroundColor(this.c().surfaceSunken)
            .enabled(!this.busy)
            .onClick(() => this.choosePicture())
            .id('looksChoosePicture')
          }
          .padding(Spacing.s4)
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
      .width('90%')
      .height('85%')
      .constraintSize({ maxWidth: 520 })
      .borderRadius(Radius.xl)
      .backgroundColor(this.c().surfaceRaised)
      .clip(true)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  plainTile() {
    this.coverCell(coverChoiceOf(this.cover) === 'plain', $r('app.string.looks_plain_color'), 'looksCover-plain', '',
      'plain', undefined)
  }

  @Builder
  pageTile() {
    this.coverCell(coverChoiceOf(this.cover) === 'page', $r('app.string.looks_first_page'), 'looksCover-page', 'page',
      'page', undefined)
  }

  @Builder
  pictureTile() {
    this.coverCell(true, $r('app.string.looks_choose_picture'), 'looksCover-picture', this.cover, 'picture', undefined)
  }

  @Builder
  builtinTile(t: CoverTile) {
    this.coverCell(builtinCoverIdOf(this.cover) === t.id, coverLabel(t.id), `looksCover-${t.id}`,
      builtinCoverValue(t.id), 'builtin', t)
  }

  /** The picture of a tile: the plain cover, the first page, the own picture or a built-in cover. */
  @Builder
  coverArt(art: string, t: CoverTile | undefined) {
    if (art === 'builtin' && t !== undefined && t.map !== undefined) {
      Image(t.map)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
    } else if (art === 'builtin' && t !== undefined) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(t.color)
    } else if ((art === 'picture' || (art === 'page' && coverChoiceOf(this.cover) === 'page')) &&
      this.ownMap !== undefined) {
      Image(this.ownMap)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
    } else if (art === 'picture') {
      Column() {
        SymbolGlyph($r('sys.symbol.picture'))
          .fontSize(28)
          .fontColor([this.c().outlineStrong])
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.c().surfaceSunken)
    } else if (art === 'page') {
      Column() {
        InkIcon({ path: IconPaths.note, color: this.c().outlineStrong, iconSize: 28 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.c().page)
    } else {
      Column() {
        InkIcon({ path: IconPaths.notebook, color: this.c().outlineStrong, iconSize: 28 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.c().surfaceRaised)
    }
  }

  /** A 3:4 tile with a label under it; the chosen one has a check and a ring. */
  @Builder
  coverCell(selected: boolean, label: Resource, id: string, value: string, art: string, t: CoverTile | undefined) {
    Column({ space: Spacing.s1 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        this.coverArt(art, t)
        if (selected) {
          Stack() {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(14)
              .fontColor([this.c().onAccent])
          }
          .width(24)
          .height(24)
          .borderRadius(12)
          .backgroundColor(this.c().accent)
          .margin(Spacing.s1)
        }
      }
      .width('100%')
      .aspectRatio(0.75)
      .borderRadius(Radius.m)
      .clip(true)
      .border({ width: selected ? 2 : 1, color: selected ? this.c().accent : this.c().outline })
      Text(label)
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .width('100%')
    }
    .onClick(() => this.apply(value))
    .accessibilityGroup(true)
    .accessibilityText(label)
    .id(id)
  }

  private apply(value: string): void {
    if (value === this.cover || this.busy) {
      return;
    }
    try {
      const updated = LibraryApi.of(getContext(this)).setNotebookCover(this.item.path, value.length > 0 ? value : null);
      this.cover = updated.cover ?? '';
      this.loadOwn(updated);
      bumpLibrary();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'setNotebookCover failed: %{public}s', errorText(e));
      toast($r('app.string.toast_failed'));
    }
  }

  private choosePicture(): void {
    this.busy = true;
    pickCoverPicture().then((picture: CoverPicture | undefined) => {
      this.busy = false;
      if (picture === undefined) {
        return;
      }
      try {
        const updated = LibraryApi.of(getContext(this)).setNotebookCoverImage(this.item.path, picture.bytes, picture.ext);
        this.cover = updated.cover ?? '';
        this.loadOwn(updated);
        bumpLibrary();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'setNotebookCoverImage failed: %{public}s', errorText(e));
        toast($r('app.string.looks_bad_picture'));
      }
    }).catch((e: Error) => {
      this.busy = false;
      hilog.warn(0x0000, 'Inkstead', 'cover picture failed: %{public}s', e.message);
      toast($r('app.string.looks_bad_picture'));
    });
  }

  /** Draws the first page or the picture for its tile. */
  private loadOwn(item: LibraryItem): void {
    const choice = coverChoiceOf(item.cover);
    this.ownMap = undefined;
    if (choice !== 'page' && choice !== 'image') {
      return;
    }
    const cover = item.cover;
    notebookCoverPicture(getContext(this), item, COVER_SHEET_PX).then((m: image.PixelMap | undefined) => {
      if (this.cover === (cover ?? '')) {
        this.ownMap = m;
      }
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

@Builder
function sheetHeader(title: Resource, c: ThemeColors, onDone: () => void) {
  Row() {
    Text(title)
      .fontSize(TypeSize.headline)
      .fontWeight(FontWeights.headline)
      .fontColor(c.onSurface)
      .layoutWeight(1)
    InkButton({
      label: $r('app.string.done'),
      variant: InkButtonVariant.QUIET,
      controlId: 'looksDone',
      onTap: () => onDone()
    })
  }
  .width('100%')
  .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, Spacing.s2))
  .border({ width: { bottom: 1 }, color: c.outline })
}

@Builder
function sectionTitle(title: Resource, c: ThemeColors) {
  Text(title)
    .fontSize(TypeSize.footnote)
    .fontWeight(FontWeights.headline)
    .fontColor(c.onSurfaceMuted)
}

function toast(message: Resource): void {
  try {
    promptAction.showToast({ message: message, duration: Motion.toastHold });
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'toast failed');
  }
}
