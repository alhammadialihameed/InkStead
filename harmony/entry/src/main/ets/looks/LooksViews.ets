// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { LengthMetrics } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, Radius, ThemeColors, TypeSize } from '../design/Tokens';
import { builtinCovers, notebookCoverPicture } from './LooksBridge';
import {
  builtinCoverColor,
  builtinCoverIdOf,
  COVER_TILE_PX,
  coverKey,
  folderColorHex,
  onSwatch,
  smallIconTint
} from './LooksModel';
import { inkPanelShadow } from 'inkdesign';

// M9 pieces drawn in several places: the folder art of a tile, the small icon of list rows and
// pickers, a notebook's cover picture, and the pin badge.

export function isDark(colorMode: number): boolean {
  return colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
}

/** The system symbol of a folder symbol name (see symbolGlyphName), undefined for none. */
export function symbolResource(name: string | null | undefined): Resource | undefined {
  switch (name) {
    case 'star':
      return $r('sys.symbol.star_fill');
    case 'heart':
      return $r('sys.symbol.heart_fill');
    case 'book':
      return $r('sys.symbol.book_pages_fill');
    case 'briefcase':
      return $r('sys.symbol.briefcase_fill');
    case 'school':
      return $r('sys.symbol.graduationcap_fill');
    case 'science':
      return $r('sys.symbol.laboratories');
    case 'lightbulb':
      return $r('sys.symbol.lightbulb_fill');
    case 'music':
      return $r('sys.symbol.music_fill');
    case 'home':
      return $r('sys.symbol.house_fill');
    case 'globe':
      return $r('sys.symbol.map');
    case 'calendar':
      return $r('sys.symbol.calendar');
    case 'pencil':
      return $r('sys.symbol.square_and_pencil');
    default:
      return undefined;
  }
}

/** Accessibility name of a palette color. */
export function colorLabel(name: string): Resource {
  switch (name) {
    case 'red':
      return $r('app.string.looks_color_red');
    case 'orange':
      return $r('app.string.looks_color_orange');
    case 'yellow':
      return $r('app.string.looks_color_yellow');
    case 'green':
      return $r('app.string.looks_color_green');
    case 'teal':
      return $r('app.string.looks_color_teal');
    case 'blue':
      return $r('app.string.looks_color_blue');
    case 'purple':
      return $r('app.string.looks_color_purple');
    case 'pink':
      return $r('app.string.looks_color_pink');
    case 'brown':
      return $r('app.string.looks_color_brown');
    case 'gray':
      return $r('app.string.looks_color_gray');
    default:
      return $r('app.string.looks_none');
  }
}

/** Accessibility name of a folder symbol. */
export function symbolLabel(name: string): Resource {
  switch (name) {
    case 'star':
      return $r('app.string.looks_symbol_star');
    case 'heart':
      return $r('app.string.looks_symbol_heart');
    case 'book':
      return $r('app.string.looks_symbol_book');
    case 'briefcase':
      return $r('app.string.looks_symbol_briefcase');
    case 'school':
      return $r('app.string.looks_symbol_school');
    case 'science':
      return $r('app.string.looks_symbol_science');
    case 'lightbulb':
      return $r('app.string.looks_symbol_lightbulb');
    case 'music':
      return $r('app.string.looks_symbol_music');
    case 'home':
      return $r('app.string.looks_symbol_home');
    case 'globe':
      return $r('app.string.looks_symbol_globe');
    case 'calendar':
      return $r('app.string.looks_symbol_calendar');
    case 'pencil':
      return $r('app.string.looks_symbol_pencil');
    default:
      return $r('app.string.looks_none');
  }
}

/** Translated name of a built-in cover; "Covers" for an id the app doesn't know. */
export function coverLabel(id: string): Resource {
  switch (id) {
    case 'navy-linen':
      return $r('app.string.looks_cover_navy_linen');
    case 'forest-linen':
      return $r('app.string.looks_cover_forest_linen');
    case 'coral-dots':
      return $r('app.string.looks_cover_coral_dots');
    case 'sand-dots':
      return $r('app.string.looks_cover_sand_dots');
    case 'ocean-stripes':
      return $r('app.string.looks_cover_ocean_stripes');
    case 'plum-stripes':
      return $r('app.string.looks_cover_plum_stripes');
    case 'slate-grid':
      return $r('app.string.looks_cover_slate_grid');
    case 'teal-waves':
      return $r('app.string.looks_cover_teal_waves');
    case 'amber-sun':
      return $r('app.string.looks_cover_amber_sun');
    case 'mint-blocks':
      return $r('app.string.looks_cover_mint_blocks');
    case 'ink-marble':
      return $r('app.string.looks_cover_ink_marble');
    case 'kraft':
      return $r('app.string.looks_cover_kraft');
    default:
      return $r('app.string.looks_covers');
  }
}

function kindIcon(kind: string): string {
  switch (kind) {
    case 'folder':
      return IconPaths.folder;
    case 'notebook':
      return IconPaths.notebook;
    case 'note':
      return IconPaths.note;
    default:
      return IconPaths.image;
  }
}

/**
 * A folder drawn large (grid tiles, the color sheet's preview): with a color or a symbol, a filled
 * folder in the color and the symbol in white over it; otherwise the line icon as before.
 */
@Component
export struct FolderArt {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop color: string = '';
  @Prop symbol: string = '';
  @Prop artSize: number = 48;

  build() {
    if (this.tint() === undefined && symbolResource(this.symbol) === undefined) {
      InkIcon({ path: IconPaths.folder, color: this.c().outlineStrong, iconSize: this.artSize * 2 / 3 })
    } else {
      Stack() {
        SymbolGlyph($r('sys.symbol.folder_fill'))
          .fontSize(this.artSize)
          .fontColor([this.tint() ?? this.c().outlineStrong])
        if (symbolResource(this.symbol) !== undefined) {
          SymbolGlyph(symbolResource(this.symbol))
            .fontSize(this.artSize * 0.4)
            .fontColor([onSwatch(this.tint() ?? this.c().outlineStrong)])
            .margin({ top: this.artSize * 0.1 })
        }
      }
      .accessibilityLevel('no')
    }
  }

  private tint(): string | undefined {
    return folderColorHex(this.color, isDark(this.colorMode));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * The small icon of an item in lists, the sidebar and the folder picker: a folder's symbol if it has
 * one, else the kind's icon; tinted with the folder's color or a built-in cover's color, else `fallback`.
 */
@Component
export struct ItemGlyph {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop item: LibraryItem = {
    path: '', name: '', kind: 'note', parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0
  };
  @Prop fallback: string = Ink.inkBlack;
  @Prop glyphSize: number = 24;

  build() {
    if (this.item.kind === 'folder' && symbolResource(this.item.symbol) !== undefined) {
      SymbolGlyph(symbolResource(this.item.symbol))
        .fontSize(this.glyphSize * 0.85)
        .fontColor([this.color()])
        .width(this.glyphSize)
        .height(this.glyphSize)
        .accessibilityLevel('no')
    } else {
      InkIcon({ path: kindIcon(this.item.kind), color: this.color(), iconSize: this.glyphSize })
    }
  }

  private color(): string {
    return smallIconTint(this.item, builtinCovers(), isDark(this.colorMode)) ?? this.fallback;
  }
}

/**
 * A notebook's cover filling its tile, drawn over the plain tile once the picture is ready. A built-in
 * cover without a picture (an older core, the stub) shows its color.
 */
@Component
export struct NotebookCover {
  @Prop @Watch('load') item: LibraryItem = {
    path: '', name: '', kind: 'notebook', parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0
  };
  @Prop widthPx: number = COVER_TILE_PX;
  @State map: image.PixelMap | undefined = undefined;
  private loadedKey: string = '';

  aboutToAppear(): void {
    this.load();
  }

  load(): void {
    const key = coverKey(this.item.path, this.item.cover, this.item.modifiedMs, this.widthPx);
    if (key === this.loadedKey) {
      return;
    }
    this.loadedKey = key;
    this.map = undefined;
    notebookCoverPicture(getContext(this), this.item, this.widthPx).then((m: image.PixelMap | undefined) => {
      if (this.loadedKey === key) {
        this.map = m;
      }
    });
  }

  build() {
    if (this.map !== undefined) {
      Image(this.map)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .borderRadius(Radius.m)
        .accessibilityLevel('no')
    } else if (this.builtinColor().length > 0) {
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(Radius.m)
        .backgroundColor(this.builtinColor())
    }
  }

  private builtinColor(): string {
    return builtinCoverColor(builtinCovers(), builtinCoverIdOf(this.item.cover));
  }
}

/** The small pin on a pinned tile, in a surface circle; "Pinned" for screen readers. */
@Component
export struct PinBadge {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop badgeSize: number = 24;
  /** The pin and the word "Pinned" (status as icon and words, flow 1 tile); the pin alone where space is short. */
  @Prop withWord: boolean = false;

  build() {
    if (this.withWord) {
      Row({ space: 2 }) {
        SymbolGlyph($r('sys.symbol.pin_fill'))
          .fontSize(this.badgeSize * 0.5)
          .fontColor([inkColors(this.colorMode).onSurfaceMuted])
        Text($r('app.string.lib4_pinned_badge'))
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.caption)
          .fontColor(inkColors(this.colorMode).onSurface)
          .maxLines(1)
      }
      .height(this.badgeSize)
      .padding({ start: LengthMetrics.vp(6), end: LengthMetrics.vp(8) })
      .borderRadius(this.badgeSize / 2)
      .backgroundColor(inkColors(this.colorMode).surfaceRaised)
      .shadow(inkPanelShadow(false, 4))
      .accessibilityGroup(true)
    } else {
      Stack() {
        SymbolGlyph($r('sys.symbol.pin_fill'))
          .fontSize(this.badgeSize * 0.6)
          .fontColor([inkColors(this.colorMode).onSurfaceMuted])
      }
      .width(this.badgeSize)
      .height(this.badgeSize)
      .borderRadius(this.badgeSize / 2)
      .backgroundColor(inkColors(this.colorMode).surfaceRaised)
      .shadow(inkPanelShadow(false, 4))
      .accessibilityText($r('app.string.pinned'))
    }
  }
}

/** The pin after a name in list rows. */
@Component
export struct PinMark {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;

  build() {
    SymbolGlyph($r('sys.symbol.pin_fill'))
      .fontSize(14)
      .fontColor([inkColors(this.colorMode).onSurfaceMuted])
      .accessibilityText($r('app.string.pinned'))
  }
}
