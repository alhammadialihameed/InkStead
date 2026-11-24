// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { FontPickerTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';

/** The colors of the Font picker (design/elements/font-picker.json). Pure, for the tests. */
export class InkFontPickerLook {
  name: string = '';
  preview: string = '';
  meta: string = '';
  check: string = '';
  more: string = '';
  get: string = '';
  progress: string = '';
  track: string = '';
  remove: string = '';
  divider: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkFontPickerLook {
    const look = new InkFontPickerLook();
    const T = FontPickerTokens;
    look.name = T.nameColor(c);
    look.preview = T.preview(c);
    look.meta = T.meta(c);
    look.check = T.check(c);
    look.more = T.more(c);
    look.get = T.get(c);
    look.progress = T.progress(c);
    look.track = T.track(c);
    look.remove = T.remove(c);
    look.divider = T.divider(c);
    look.disabled = T.disabled(c);
    return look;
  }
}

/** A font in the menu: its name and the family it is drawn in. */
export class InkFont {
  name: string = '';
  family: string = '';
  /** Built into the app (top of the menu); otherwise downloaded into this library. */
  builtIn: boolean = true;

  constructor(name: string, family: string, builtIn: boolean = true) {
    this.name = name;
    this.family = family;
    this.builtIn = builtIn;
  }
}

/**
 * Font picker (group 1, element 17), the font menu: the font button shows the font in use, in its
 * own font; a tap opens the menu with the built-in fonts, then the fonts in this library, then
 * More fonts…. HarmonyOS ladder step: native, ArkUI Menu with MenuItem on bindMenu; the tick at the
 * end of the chosen row is the menu's own.
 */
@Component
export struct InkFontMenu {
  @Prop fonts: InkFont[] = [];
  @Prop current: string = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State open: boolean = false;
  onPick: (font: InkFont) => void = () => {};
  onMore: () => void = () => {};

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Row({ space: Spacing.s1 }) {
        Text(this.currentFont().name)
          .fontSize(TypeSize.body)
          .fontFamily(this.currentFont().family)
          .fontColor(this.look().name)
        Image($r('sys.media.ohos_ic_public_arrow_down'))
          .width(TypeSize.body)
          .height(TypeSize.body)
          .fillColor(this.colors().onSurfaceMuted)
          .accessibilityLevel('no')
      }
      .padding({ left: Spacing.s3, right: Spacing.s2 })
    }
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .backgroundColor(this.colors().surfaceRaised)
    .border({ width: 1, color: this.colors().outlineStrong })
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(this.colors()))
    .bindMenu(this.open, this.menu(), {
      onAppear: () => {
        this.open = true;
      },
      onDisappear: () => {
        this.open = false;
      }
    })
    .onClick(() => {
      this.open = !this.open;
    })
  }

  @Builder
  menu() {
    Menu() {
      MenuItemGroup() {
        ForEach(this.fonts.filter((f: InkFont) => f.builtIn), (f: InkFont) => {
          this.fontItem(f)
        }, (f: InkFont) => f.name)
      }
      if (this.fonts.some((f: InkFont) => !f.builtIn)) {
        MenuItemGroup() {
          ForEach(this.fonts.filter((f: InkFont) => !f.builtIn), (f: InkFont) => {
            this.fontItem(f)
          }, (f: InkFont) => f.name)
        }
      }
      MenuItem({ content: $r('app.string.ink_font_more') })
        .contentFontColor(this.look().more)
        .onClick(() => this.onMore())
    }
    .backgroundColor(this.colors().surfaceRaised)
    .radius(Radius.l)
  }

  @Builder
  fontItem(f: InkFont) {
    MenuItem({ content: f.name })
      .selected(f.name === this.current)
      .selectIcon(true)
      .contentFont({ family: f.family, size: TypeSize.body })
      .contentFontColor(this.look().name)
      .onChange((on: boolean) => {
        if (on) {
          this.onPick(f);
        }
      })
  }

  private currentFont(): InkFont {
    const found = this.fonts.find((f: InkFont) => f.name === this.current);
    return found ?? new InkFont(this.current, '');
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private colors(): ThemeColors {
    return InkTheme.colors(this.mode());
  }

  private look(): InkFontPickerLook {
    return InkFontPickerLook.of(this.colors());
  }
}

/** Where a font in the catalog or in Settings stands. */
export enum InkFontState {
  /** In the catalog, not downloaded: Get. */
  GET = 'get',
  DOWNLOADING = 'downloading',
  /** In this library: the check. */
  HERE = 'here',
  /** In Settings, used by no note: Remove. */
  REMOVABLE = 'removable',
  /** In Settings, used by notes: stays. */
  USED = 'used'
}

/**
 * A row of the More fonts catalog and of Fonts in this library: the name in its own font, a line
 * of the person's own note in it, the details (licence and size, or how many notes use it), and
 * Get, the download ring, the check or Remove. With reduced motion or in e-ink mode the ring is a
 * percentage.
 */
@Component
export struct InkFontRow {
  @Prop font: InkFont = new InkFont('', '');
  @Prop preview: string = '';
  @Prop details: ResourceStr = '';
  @Prop state: InkFontState = InkFontState.GET;
  /** 0 to 100 while downloading. */
  @Prop progress: number = 0;
  @Prop divider: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onGet: () => void = () => {};
  onRemove: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s3 }) {
        Column({ space: 2 }) {
          Text(this.font.name)
            .fontSize(TypeSize.headline)
            .fontFamily(this.font.family)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().name)
          if (this.preview.length > 0) {
            Text(this.preview)
              .fontSize(TypeSize.body)
              .lineHeight(LineHeight.body)
              .fontFamily(this.font.family)
              .fontColor(this.look().preview)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Text(this.details)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().meta)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        this.trailing()
      }
      .width('100%')
      .padding({ top: Spacing.s3, bottom: Spacing.s3 })
      if (this.divider) {
        Divider().color(this.look().divider).strokeWidth(1)
      }
    }
    .width('100%')
  }

  @Builder
  trailing() {
    if (this.state === InkFontState.GET) {
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Text($r('app.string.ink_font_get'))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().get)
          .padding({ left: Spacing.s3, right: Spacing.s3 })
      }
      .backgroundColor('#00000000')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .accessibilityText(`${inkString(this.getUIContext().getHostContext(), $r('app.string.ink_font_get'))}, ${this.font.name}`)
      .onClick(() => this.onGet())
    } else if (this.state === InkFontState.DOWNLOADING) {
      if (InkTheme.isEink(this.mode())) {
        Text(`${Math.round(this.progress)} %`)
          .fontSize(TypeSize.subhead)
          .fontColor(this.look().meta)
      } else {
        Progress({ value: this.progress, total: 100, type: ProgressType.Ring })
          .color(this.look().progress)
          .backgroundColor(this.look().track)
          .style({ strokeWidth: 3 })
          .width(Spacing.s6)
          .height(Spacing.s6)
          .accessibilityText(`${Math.round(this.progress)} %`)
      }
    } else if (this.state === InkFontState.HERE) {
      Image($r('sys.media.ohos_ic_public_ok'))
        .width(TypeSize.title)
        .height(TypeSize.title)
        .fillColor(this.look().check)
        .accessibilityText($r('app.string.ink_font_here'))
    } else if (this.state === InkFontState.REMOVABLE) {
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Text($r('app.string.ink_font_remove'))
          .fontSize(TypeSize.body)
          .fontColor(this.look().remove)
          .padding({ left: Spacing.s3, right: Spacing.s3 })
      }
      .backgroundColor('#00000000')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .accessibilityText(`${inkString(this.getUIContext().getHostContext(), $r('app.string.ink_font_remove'))}, ${this.font.name}`)
      .onClick(() => this.onRemove())
    }
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkFontPickerLook {
    return InkFontPickerLook.of(InkTheme.colors(this.mode()));
  }
}
