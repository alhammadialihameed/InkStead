// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { LengthMetrics } from '@kit.ArkUI';
import { InkTheme } from '../InkTheme';
import { InkButton, InkButtonVariant } from '../controls/InkButton';
import { InkCheckbox, InkCheckboxRow } from '../controls/InkCheckbox';
import { InkSwitch, InkSwitchRow } from '../controls/InkSwitch';

/** One element in the gallery: its id in design/elements and its name there. */
export class InkGalleryEntry {
  id: string = '';
  name: string = '';
  group: number = 1;

  constructor(id: string, name: string, group: number) {
    this.id = id;
    this.name = name;
    this.group = group;
  }
}

/** The widths the gallery shows an element at (vp). */
export class InkGalleryDevice {
  id: string = '';
  name: string = '';
  /** 0: the whole window. */
  width: number = 0;

  constructor(id: string, name: string, width: number) {
    this.id = id;
    this.name = name;
    this.width = width;
  }
}

/**
 * The component gallery (Phase 3 gate: "a component gallery per platform matches its own design").
 * Every element of the library has an entry, drawn in each of the six themes, in its states from
 * its element page, at the width of a phone (and a foldable's outer screen), a foldable's inner
 * screen or a tablet. Debug builds open it from Settings › Crash reports.
 */
export class InkGalleryCatalog {
  static readonly ENTRIES: InkGalleryEntry[] = [
    new InkGalleryEntry('switch', 'Switch', 1),
    new InkGalleryEntry('button', 'Button', 1),
    new InkGalleryEntry('checkbox', 'Checkbox', 1)
  ];

  static readonly DEVICES: InkGalleryDevice[] = [
    new InkGalleryDevice('phone', 'Phone · foldable outer', 360),
    new InkGalleryDevice('foldable', 'Foldable inner', 720),
    new InkGalleryDevice('tablet', 'Tablet', 0)
  ];

  static readonly THEME_NAMES: string[] = ['Light', 'Dark', 'Paper', 'High contrast light', 'High contrast dark',
    'E-ink'];
}

@Component
export struct InkGallery {
  @State device: string = 'phone';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onClose: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        InkButton({
          label: 'Close',
          variant: InkButtonVariant.ICON,
          icon: $r('sys.media.ohos_ic_public_cancel'),
          onTap: () => this.onClose()
        })
          .id('gallery-close')
        ForEach(InkGalleryCatalog.DEVICES, (d: InkGalleryDevice) => {
          InkButton({
            label: d.name,
            variant: d.id === this.device ? InkButtonVariant.PRIMARY : InkButtonVariant.SECONDARY,
            onTap: () => {
              this.device = d.id;
            }
          })
            .id(`gallery-device-${d.id}`)
        }, (d: InkGalleryDevice) => d.id)
      }
      .padding(Spacing.s4)

      List({ space: Spacing.s8 }) {
        ForEach(InkGalleryCatalog.ENTRIES, (e: InkGalleryEntry) => {
          ListItem() {
            Column({ space: Spacing.s3 }) {
              Text(`${e.group}. ${e.name}`)
                .fontSize(TypeSize.title)
                .lineHeight(LineHeight.title)
                .fontWeight(FontWeights.title)
                .fontColor(this.c().onSurface)
                .accessibilityLevel('yes')
              ForEach(InkTheme.IDS, (theme: string, i: number) => {
                Column({ space: Spacing.s2 }) {
                  Text(InkGalleryCatalog.THEME_NAMES[i])
                    .fontSize(TypeSize.footnote)
                    .fontColor(InkTheme.colors(InkTheme.modeOf(theme)).onSurfaceMuted)
                  InkGallerySamples({ entry: e.id, theme: theme })
                }
                .width(this.panelWidth())
                .padding(Spacing.s4)
                .borderRadius(Radius.l)
                .backgroundColor(InkTheme.colors(InkTheme.modeOf(theme)).surface)
                .alignItems(HorizontalAlign.Start)
                .id(`gallery-${e.id}-${theme}`)
              }, (theme: string) => theme)
            }
            .alignItems(HorizontalAlign.Start)
            .id(`gallery-${e.id}`)
          }
        }, (e: InkGalleryEntry) => e.id)
      }
      .layoutWeight(1)
      .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
      .id('gallery-list')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  private panelWidth(): Length {
    for (const d of InkGalleryCatalog.DEVICES) {
      if (d.id === this.device && d.width > 0) {
        return d.width;
      }
    }
    return '100%';
  }

  private c(): ThemeColors {
    return InkTheme.colors(this.appColorMode);
  }
}

/** An element's states from its element page, in one theme. */
@Component
struct InkGallerySamples {
  @Prop entry: string = '';
  @Prop theme: string = '';
  @State switchOn: boolean = true;
  @State checked: boolean = true;
  @State taskDone: boolean = false;
  @State taps: number = 0;

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.entry === 'switch') {
        Row({ space: Spacing.s4 }) {
          InkSwitch({ isOn: false, label: 'Off', theme: this.theme })
          InkSwitch({ isOn: true, label: 'On', theme: this.theme })
          InkSwitch({ isOn: false, available: false, label: 'Disabled, off', theme: this.theme })
          InkSwitch({ isOn: true, available: false, label: 'Disabled, on', theme: this.theme })
        }
        InkSwitchRow({
          title: 'Show streak',
          hint: 'On the Study screen',
          isOn: this.switchOn,
          theme: this.theme,
          onToggle: (on: boolean) => {
            this.switchOn = on;
          }
        })
          .id(`gallery-switch-row-${this.theme}`)
        InkSwitchRow({ title: 'Sync over mobile data', isOn: false, available: false, theme: this.theme })
      } else if (this.entry === 'button') {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s2),
          cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkButton({ label: 'Import PDF', variant: InkButtonVariant.PRIMARY, theme: this.theme,
            onTap: () => { this.taps++; } })
            .id(`gallery-button-primary-${this.theme}`)
          InkButton({ label: 'Choose folder', variant: InkButtonVariant.SECONDARY, theme: this.theme })
          InkButton({ label: 'Cancel', variant: InkButtonVariant.QUIET, theme: this.theme })
          InkButton({ label: 'Delete forever', variant: InkButtonVariant.DANGER, theme: this.theme })
          InkButton({ label: 'More', variant: InkButtonVariant.ICON, icon: $r('sys.media.ohos_ic_public_more'),
            theme: this.theme })
        }
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s2),
          cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkButton({ label: 'Import PDF', variant: InkButtonVariant.PRIMARY, available: false, theme: this.theme })
          InkButton({ label: 'Choose folder', variant: InkButtonVariant.SECONDARY, available: false,
            theme: this.theme })
          InkButton({ label: 'Cancel', variant: InkButtonVariant.QUIET, available: false, theme: this.theme })
          InkButton({ label: 'Delete forever', variant: InkButtonVariant.DANGER, available: false, theme: this.theme })
          InkButton({ label: 'More', variant: InkButtonVariant.ICON, icon: $r('sys.media.ohos_ic_public_more'),
            available: false, theme: this.theme })
        }
        Text(`${this.taps}`)
          .fontSize(TypeSize.caption)
          .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurfaceMuted)
          .id(`gallery-button-taps-${this.theme}`)
      } else if (this.entry === 'checkbox') {
        Row({ space: Spacing.s4 }) {
          InkCheckbox({ isOn: false, label: 'Off', theme: this.theme })
          InkCheckbox({ isOn: true, label: 'On', theme: this.theme })
          InkCheckbox({ isOn: false, available: false, label: 'Disabled, off', theme: this.theme })
          InkCheckbox({ isOn: true, available: false, label: 'Disabled, on', theme: this.theme })
        }
        InkCheckboxRow({
          label: 'Hand in the lab report',
          meta: 'Tomorrow · Biology',
          task: true,
          isOn: this.taskDone,
          theme: this.theme,
          onToggle: (on: boolean) => {
            this.taskDone = on;
          }
        })
          .id(`gallery-checkbox-task-${this.theme}`)
        InkCheckboxRow({
          label: 'Back up recordings',
          isOn: this.checked,
          theme: this.theme,
          onToggle: (on: boolean) => {
            this.checked = on;
          }
        })
        InkCheckboxRow({ label: 'Back up the models', isOn: false, available: false, theme: this.theme })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }
}
