// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { intl } from '@kit.LocalizationKit';
import { CatalogFont } from 'libinkstead_ohos.so';
import { CatalogFonts } from '../canvas/CatalogFonts';
import { AppSettings } from '../common/AppSettings';
import { edges } from '../common/Format';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import {
  builtInOptions,
  CATALOG_GROUPS,
  DOWNLOAD_OFFLINE,
  DOWNLOAD_OK,
  DOWNLOAD_WIFI,
  FontOption,
  keptOptions,
  menuOptions,
  previewLine,
  SYSTEM_FAMILY
} from './FontChoices';
import { FontLibrary, FontsNetwork } from './FontLibrary';
import { InkFont, InkFontRow, InkFontState, InkSearchField, InkTagChip } from 'inkdesign';
import { inkToast } from '../design/SheetStyle';

// More fonts (UI-27), to f2-m12 "Text box: font", f3-m12 "Markdown: font" and "More fonts": the font menu's
// choices and the catalog of open fonts from Inkstead's own mirror, with search, the design's groups and a preview
// in the person's own words. Picking a catalog font downloads it once into the library (`.inkstead/fonts/`), so
// other devices and exports show it too. Offline only the kept fonts can be picked ("Needs a connection"); on
// mobile data with "Download over mobile data" off, none downloads ("Needs Wi-Fi", provisional wording).

export function fontsText(context: common.Context, r: Resource): string {
  try {
    return context.resourceManager.getStringSync(r.id);
  } catch (e) {
    return '';
  }
}

/** "1,200" in the person's locale. */
export function fontsCount(n: number): string {
  try {
    return new intl.NumberFormat(AppSettings.localeTag()).format(n);
  } catch (e) {
    return `${n}`;
  }
}

/** The title of a catalog group by the core's id. */
export function fontGroupTitle(id: string): ResourceStr {
  switch (id) {
    case '':
      return $r('app.string.filter_all');
    case 'serif':
      return $r('app.string.fonts_group_serif');
    case 'sans':
      return $r('app.string.fonts_group_sans');
    case 'handwriting':
      return $r('app.string.fonts_handwriting');
    case 'display':
      return $r('app.string.fonts_group_display');
    case 'mono':
      return $r('app.string.fonts_group_mono');
    case 'arabic':
      return $r('app.string.fonts_group_arabic');
    case 'cjk':
      return $r('app.string.fonts_group_cjk');
    default:
      return id;
  }
}

/** A group's title as text, for a details line. */
export function fontGroupText(context: common.Context, id: string): string {
  const title = fontGroupTitle(id);
  return typeof title === 'string' ? title : fontsText(context, title as Resource);
}

/**
 * The font menu's rows: System, Monospace, Handwriting, then the fonts this library keeps (registered for this
 * run, so each name draws in its own font).
 */
export function fontMenuOptions(context: common.Context, ui: UIContext): FontOption[] {
  const kept = new FontLibrary(appLibrary(context)).register(ui);
  const names = [
    fontsText(context, $r('app.string.fonts_system')),
    fontsText(context, $r('app.string.fonts_monospace')),
    fontsText(context, $r('app.string.fonts_handwriting'))
  ];
  return menuOptions(builtInOptions(names), keptOptions(kept, (id: string) => CatalogFonts.isRegistered(id)));
}

/** The menu's rows for the design system's font menu. */
export function inkFontsOf(options: FontOption[]): InkFont[] {
  return options.map((o: FontOption) => new InkFont(o.name, o.family, o.builtIn));
}

/** The catalog's rows for LazyForEach. */
class CatalogSource implements IDataSource {
  private items: CatalogFont[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): CatalogFont {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const i = this.listeners.indexOf(listener);
    if (i >= 0) {
      this.listeners.splice(i, 1);
    }
  }

  setItems(items: CatalogFont[]): void {
    this.items = items;
    this.listeners.forEach((l: DataChangeListener) => l.onDataReloaded());
  }
}

/** The download ring stands still: the core reports no progress, only the end (as on the iPad). */
const DOWNLOAD_RING = 35;

/**
 * More fonts (f3-m12): search, the groups, each family with a line of the person's words in it, and Get.
 * A tap on a kept family picks it; a family just downloaded is picked at once.
 */
@Component
export struct MoreFontsSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The person's own words for the previews. */
  @Prop preview: string = '';
  /** Picking is off in Settings: there the sheet only downloads. */
  @Prop picks: boolean = true;
  onPick: (id: string) => void = () => {
  };
  onChanged: () => void = () => {
  };
  @State private query: string = '';
  @State private group: string = '';
  @State private total: number = 0;
  @State private downloading: string = '';
  @State private block: string = DOWNLOAD_OK;
  private source: CatalogSource = new CatalogSource();
  private fonts: FontLibrary = new FontLibrary(undefined);

  aboutToAppear(): void {
    this.fonts = new FontLibrary(appLibrary(getContext(this)));
    this.fonts.register(this.getUIContext());
    this.checkNetwork();
    this.load();
    // The signed list from the mirror, once per sheet; the one kept on the device works offline.
    if (this.block !== DOWNLOAD_OFFLINE) {
      this.fonts.refresh().then(() => this.load());
    }
  }

  build() {
    Column({ space: Spacing.s2 }) {
      InkSearchField({
        value: this.query,
        placeholder: this.searchPlaceholder(),
        controlId: 'fontsSearch',
        onQuery: (q: string) => {
          this.query = q;
          this.filter();
        }
      })
      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(CATALOG_GROUPS, (g: string) => {
            InkTagChip({
              label: fontGroupTitle(g),
              selected: this.group === g,
              controlId: `fontsGroup-${g.length > 0 ? g : 'all'}`,
              onTap: () => {
                this.group = g;
                this.filter();
              }
            })
          }, (g: string) => g)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      List() {
        LazyForEach(this.source, (f: CatalogFont) => {
          ListItem() {
            this.row(f)
          }
        }, (f: CatalogFont) => `${f.id}:${f.kept}:${this.downloading === f.id}:${this.block}:${this.preview}`)
        ListItem() {
          Text($r('app.string.fonts_catalog_footer'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
            .padding(edges(0, 0, Spacing.s3, Spacing.s6))
        }
      }
      .layoutWeight(1)
      .width('100%')
      .id('fontsCatalog')
    }
    .width('100%')
    .height('100%')
    .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
  }

  @Builder
  row(f: CatalogFont) {
    Column() {
      InkFontRow({
        font: new InkFont(f.name, f.kept && CatalogFonts.isRegistered(f.id) ? f.id : SYSTEM_FAMILY, false),
        preview: previewLine(this.preview, f),
        details: this.details(f),
        state: this.stateOf(f),
        progress: DOWNLOAD_RING,
        onGet: () => this.get(f)
      })
    }
    .width('100%')
    .id(`fontsRow-${f.id}`)
    .onClick(() => {
      if (f.kept && this.picks) {
        this.onPick(f.id);
      }
    })
  }

  private stateOf(f: CatalogFont): InkFontState {
    if (f.kept) {
      return InkFontState.HERE;
    }
    if (this.downloading === f.id) {
      return InkFontState.DOWNLOADING;
    }
    // Offline or on mobile data without the setting: no Get, the reason in the details.
    return this.block === DOWNLOAD_OK ? InkFontState.GET : InkFontState.USED;
  }

  /** "Serif" under the name, and why it can't download now. */
  private details(f: CatalogFont): string {
    const context = getContext(this);
    const parts: string[] = [fontGroupText(context, f.group)];
    if (!f.kept && this.block === DOWNLOAD_OFFLINE) {
      parts.push(fontsText(context, $r('app.string.fonts_needs_connection')));
    } else if (!f.kept && this.block === DOWNLOAD_WIFI) {
      parts.push(fontsText(context, $r('app.string.fonts_needs_wifi')));
    }
    return parts.filter((s: string) => s.length > 0).join(' · ');
  }

  private searchPlaceholder(): string {
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.fonts_search').id, fontsCount(this.total));
    } catch (e) {
      return '';
    }
  }

  private checkNetwork(): void {
    this.block = FontsNetwork.now().block(this.fonts.overMobileData());
  }

  /** The catalog's size, for "Search 1,200 open fonts", and the list shown. */
  private load(): void {
    this.total = this.fonts.catalog().length;
    this.filter();
  }

  /** The core searches and filters by group (`fontCatalog(query, group)`). */
  private filter(): void {
    this.source.setItems(this.fonts.catalog(this.query, this.group));
  }

  private get(f: CatalogFont): void {
    if (this.downloading.length > 0 || f.kept) {
      return;
    }
    this.checkNetwork();
    if (this.block !== DOWNLOAD_OK) {
      this.filter();
      return;
    }
    this.downloading = f.id;
    this.filter();
    this.fonts.download(f.id).then(() => {
      this.downloading = '';
      this.fonts.register(this.getUIContext());
      this.load();
      this.onChanged();
      if (this.picks) {
        this.onPick(f.id);
      }
    }).catch(() => {
      this.downloading = '';
      this.filter();
      try {
        inkToast({ message: $r('app.string.fonts_download_failed') });
      } catch (e) {
        // The row shows Get again.
      }
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
