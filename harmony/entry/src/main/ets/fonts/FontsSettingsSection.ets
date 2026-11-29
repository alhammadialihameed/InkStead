// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { CatalogFont, KeptFont } from 'libinkstead_ohos.so';
import { CatalogFonts } from '../canvas/CatalogFonts';
import { Breakpoints } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { AppSettings } from '../common/AppSettings';
import { appLibrary } from '../core/CoreBridge';
import { InkIcon } from '../components/InkIcon';
import { SettingsSectionHeader } from '../components/SettingsGroups';
import { IconPaths } from '../design/IconPaths';
import { inkSheet } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { canRemove, groupOf, keptFontDetails, SYSTEM_FAMILY } from './FontChoices';
import { FontLibrary } from './FontLibrary';
import { fontGroupText, fontsCount, fontsText, MoreFontsSheet } from './FontSheets';
import { InkFont, InkFontRow, InkFontState, InkSwitch } from 'inkdesign';

/**
 * Settings › Appearance: the fonts this library keeps and the catalog (f8-m12 "Settings: fonts in this library").
 * Each kept font as "Serif · 412 KB · Used in 3 notes", or "Not used" with its own Remove; More fonts with the
 * catalog's count; "Download over mobile data" (off by default, synced per library).
 */
@Component
export struct FontsSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.LG;
  @StorageProp('inkstead.eink') eink: boolean = false;
  @State private kept: KeptFont[] = [];
  @State private total: number = 0;
  @State private overMobileData: boolean = false;
  @State private catalogOpen: boolean = false;
  @State private shows: boolean = false;
  private catalog: CatalogFont[] = [];
  private fonts: FontLibrary = new FontLibrary(undefined);

  aboutToAppear(): void {
    this.fonts = new FontLibrary(appLibrary(getContext(this)));
    // A core without the catalog has nothing to show here.
    this.shows = this.fonts.hasCatalog();
    this.reload();
  }

  build() {
    Column() {
      if (this.shows) {
        this.keptGroup()
        SettingsSectionHeader({ title: $r('app.string.fonts_catalog') })
        Column() {
          Row({ space: Spacing.s3 }) {
            Column({ space: 2 }) {
              Text($r('app.string.fonts_more_title'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
              Text(this.catalogDetail())
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
          }
          .width('100%')
          .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
          .accessibilityGroup(true)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .id('settingsFontsCatalog')
          .onClick(() => {
            this.catalogOpen = true;
          })
          if (this.fonts.canSetOverMobileData()) {
            Divider().color(this.c().outline)
            Row() {
              Text($r('app.string.fonts_mobile_data'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              InkSwitch({
                isOn: this.overMobileData,
                label: $r('app.string.fonts_mobile_data'),
                controlId: 'settingsFontsMobileData',
                onToggle: (on: boolean) => this.setOverMobileData(on)
              })
            }
            .width('100%')
            .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
            .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
          }
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
      }
    }
    .width('100%')
    .bindSheet($$this.catalogOpen, this.catalogSheet(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      title: { title: $r('app.string.fonts_more_title') },
      onDisappear: () => {
        this.catalogOpen = false;
        this.reload();
      }
    }))
  }

  @Builder
  keptGroup() {
    // "Fonts in this library", with where it lives: in this library, on every device that has it.
    Row() {
      Text($r('app.string.fonts_in_library'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
        .accessibilityLevel('yes')
      Text($r('app.string.fonts_this_library'))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .alignItems(VerticalAlign.Bottom)
    .padding(edges(Spacing.s1, Spacing.s1, Spacing.s6, Spacing.s2))
    Column() {
      if (this.kept.length === 0) {
        Text($r('app.string.fonts_none_yet'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding(edges(0, 0, Spacing.s3, Spacing.s3))
          .id('settingsFontsEmpty')
      }
      ForEach(this.kept, (f: KeptFont, i: number) => {
        InkFontRow({
          font: new InkFont(f.name, CatalogFonts.isRegistered(f.id) ? f.id : SYSTEM_FAMILY, false),
          details: this.details(f),
          state: canRemove(f) && this.fonts.canRemoveOne() ? InkFontState.REMOVABLE : InkFontState.USED,
          divider: i < this.kept.length - 1,
          onRemove: () => this.remove(f)
        })
      }, (f: KeptFont) => `${f.id}:${f.notes}:${f.used}:${f.size}`)
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .id('settingsFonts')
    Text(Breakpoints.isPhone(this.breakpoint) ? $r('app.string.fonts_in_library_hint_phone') :
      $r('app.string.fonts_in_library_hint'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s3))
  }

  @Builder
  catalogSheet() {
    if (this.catalogOpen) {
      MoreFontsSheet({
        preview: '',
        picks: false,
        onChanged: () => this.reload()
      })
    }
  }

  /** "Serif · 412 KB · Used in 3 notes" or "Handwriting · 380 KB · Not used". */
  private details(f: KeptFont): string {
    const context = getContext(this);
    const notUsed = fontsText(context, $r('app.string.fonts_not_used'));
    return keptFontDetails(f, fontGroupText(context, groupOf(this.catalog, f.id)), AppSettings.localeTag(),
      (n: number): string => {
        try {
          return context.resourceManager.getPluralStringValueSync($r('app.plural.fonts_used_in_notes').id, n);
        } catch (e) {
          return `${n}`;
        }
      }, notUsed);
  }

  /** Tablet: "1,200 open fonts from Inkstead's own catalog"; phone: "1,200 open fonts". */
  private catalogDetail(): string {
    const r = Breakpoints.isPhone(this.breakpoint) ? $r('app.string.fonts_catalog_count_phone') :
      $r('app.string.fonts_catalog_count');
    try {
      return getContext(this).resourceManager.getStringSync(r.id, fontsCount(this.total));
    } catch (e) {
      return fontsCount(this.total);
    }
  }

  private reload(): void {
    this.kept = this.fonts.register(this.getUIContext());
    this.catalog = this.fonts.catalog();
    this.total = this.catalog.length;
    this.overMobileData = this.fonts.overMobileData();
  }

  private setOverMobileData(on: boolean): void {
    try {
      this.fonts.setOverMobileData(on);
      this.overMobileData = on;
    } catch (e) {
      this.overMobileData = this.fonts.overMobileData();
      this.toast($r('app.string.toast_failed'));
    }
  }

  private remove(f: KeptFont): void {
    try {
      this.fonts.remove(f.id);
    } catch (e) {
      // A note started using it meanwhile: it stays.
      this.toast($r('app.string.fonts_remove_failed'));
    }
    this.reload();
  }

  private toast(message: Resource): void {
    try {
      promptAction.showToast({ message: message });
    } catch (e) {
      // The list shows what is kept.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
