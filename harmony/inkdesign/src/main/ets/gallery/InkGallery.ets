// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { LengthMetrics } from '@kit.ArkUI';
import { InkTheme } from '../InkTheme';
import { InkButton, InkButtonVariant } from '../controls/InkButton';
import { InkCheckbox, InkCheckboxRow } from '../controls/InkCheckbox';
import { InkSwitch, InkSwitchRow } from '../controls/InkSwitch';
import { InkSegment, InkSegmentedControl } from '../controls/InkSegmentedControl';
import { InkTabs } from '../controls/InkTabs';
import { InkSlider, InkSliderRow } from '../controls/InkSlider';
import { InkStepper, InkStepperRow } from '../controls/InkStepper';
import { InkTextField, InkTextFieldKind } from '../controls/InkTextField';
import { InkSearchField } from '../controls/InkSearchField';
import { InkNewChip, InkTagChip } from '../controls/InkTagChip';
import { InkFilterMenuChip, InkFilterValue } from '../controls/InkFilterMenuChip';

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
    new InkGalleryEntry('checkbox', 'Checkbox', 1),
    new InkGalleryEntry('segmented-control', 'Segmented control', 1),
    new InkGalleryEntry('tabs', 'Tabs', 1),
    new InkGalleryEntry('slider', 'Slider', 1),
    new InkGalleryEntry('stepper', 'Stepper', 1),
    new InkGalleryEntry('text-field', 'Text field', 1),
    new InkGalleryEntry('search-field', 'Search field', 1),
    new InkGalleryEntry('tag-chip', 'Tag chip', 1),
    new InkGalleryEntry('filter-menu-chip', 'Filter menu chip', 1)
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
  @State segment: number = 0;
  @State tab: number = 0;
  @State retention: number = 90;
  @State textSize: number = 3;
  @State perDay: number = 20;
  @State server: string = 'sync.inkstead.org';
  @State query: string = '';
  @State homework: boolean = true;
  @State tags: string[] = ['biology', 'exam'];
  @State folders: InkFilterValue[] = [new InkFilterValue('Biology', 12), new InkFilterValue('Chemistry', 4),
    new InkFilterValue('Very long folder name from last year', 2)];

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
      } else if (this.entry === 'segmented-control') {
        InkSegmentedControl({
          segments: [new InkSegment('Pages'), new InkSegment('Outline'), new InkSegment('Bookmarks')],
          selected: this.segment,
          theme: this.theme,
          onSelect: (i: number) => {
            this.segment = i;
          }
        })
          .id(`gallery-segmented-${this.theme}`)
        InkSegmentedControl({
          segments: [new InkSegment('Short'), new InkSegment('Detailed'), new InkSegment('Key points'),
            new InkSegment('Action items')],
          selected: 1,
          theme: this.theme
        })
        InkSegmentedControl({
          segments: [new InkSegment('Grid', $r('sys.media.ohos_ic_public_albums')),
            new InkSegment('List', $r('sys.media.ohos_ic_public_text'))],
          selected: 0,
          theme: this.theme
        })
        InkSegmentedControl({
          segments: [new InkSegment('Pages'), new InkSegment('Outline')],
          selected: 0,
          available: false,
          theme: this.theme
        })
      } else if (this.entry === 'tabs') {
        InkTabs({
          labels: ['Decks', 'Statistics'],
          selected: this.tab,
          theme: this.theme,
          onSelect: (i: number) => {
            this.tab = i;
          },
          view: (i: number) => {
            this.tabView(i)
          }
        })
          .height(160)
          .id(`gallery-tabs-${this.theme}`)
        InkTabs({ labels: ['Decks', 'Statistics', 'Review'], selected: 0, available: false, theme: this.theme,
          view: (i: number) => {
            this.tabView(i)
          }
        })
          .height(120)
      } else if (this.entry === 'slider') {
        InkSliderRow({
          label: 'Target retention',
          hint: 'You remember 9 in 10 cards; about 40 reviews a day.',
          valueText: `${this.retention} %`,
          value: this.retention,
          min: 70,
          max: 97,
          theme: this.theme,
          onValue: (v: number) => {
            this.retention = Math.round(v);
          }
        })
          .id(`gallery-slider-${this.theme}`)
        InkSliderRow({
          label: 'Text size',
          value: this.textSize,
          min: 1,
          max: 5,
          step: 1,
          stops: true,
          theme: this.theme,
          onValue: (v: number) => {
            this.textSize = v;
          }
        })
        Row({ space: Spacing.s3 }) {
          Text('g = 2')
            .fontSize(TypeSize.body)
            .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurface)
          InkSlider({ value: 2, min: -5, max: 5, step: 0.1, label: 'g', theme: this.theme })
            .layoutWeight(1)
        }
        .width('100%')
        InkSliderRow({ label: 'Eye comfort', value: 40, available: false, theme: this.theme })
      } else if (this.entry === 'stepper') {
        InkStepperRow({
          label: 'New cards a day',
          value: this.perDay,
          min: 0,
          max: 100,
          theme: this.theme,
          onValue: (v: number) => {
            this.perDay = v;
          }
        })
          .id(`gallery-stepper-${this.theme}`)
        Text(`${this.perDay}`)
          .fontSize(TypeSize.caption)
          .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurfaceMuted)
          .id(`gallery-stepper-value-${this.theme}`)
        InkStepperRow({ label: 'Maximum reviews', hint: 'In steps of 10', value: 200, min: 10, max: 200, step: 10,
          theme: this.theme })
        Row({ space: Spacing.s4 }) {
          InkStepper({ value: 0, min: 0, max: 10, label: 'At the limit', theme: this.theme })
          InkStepper({ value: 5, label: 'Disabled', available: false, theme: this.theme })
        }
      } else if (this.entry === 'text-field') {
        InkTextField({
          label: 'Server address',
          value: this.server,
          placeholder: 'sync.example.org',
          hint: 'Your own Inkstead Sync server.',
          theme: this.theme,
          onValue: (v: string) => {
            this.server = v;
          }
        })
          .id(`gallery-text-field-${this.theme}`)
        InkTextField({ label: 'Notebook name', value: '', error: 'A notebook needs a name.', theme: this.theme })
        InkTextField({ label: 'New password', value: 'correct horse', kind: InkTextFieldKind.NEW_PASSWORD, strength: 2,
          strengthText: 'Fair', theme: this.theme })
        InkTextField({ label: 'Cue', value: 'What does the mitochondrion do?', kind: InkTextFieldKind.MULTI_LINE,
          theme: this.theme })
        InkTextField({ label: 'Due date', optional: true, placeholder: 'Tomorrow', theme: this.theme })
        InkTextField({ label: 'Server address', value: 'sync.inkstead.org', available: false, theme: this.theme })
      } else if (this.entry === 'search-field') {
        InkSearchField({
          value: this.query,
          placeholder: 'Search notes and handwriting',
          theme: this.theme,
          onQuery: (q: string) => {
            this.query = q;
          }
        })
          .id(`gallery-search-${this.theme}`)
        InkSearchField({ placeholder: 'Search templates', action: 'Search', theme: this.theme })
        InkSearchField({ placeholder: 'Search settings', available: false, theme: this.theme })
      } else if (this.entry === 'tag-chip') {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, space: { main: LengthMetrics.vp(Spacing.s2),
          cross: LengthMetrics.vp(Spacing.s2) } }) {
          InkTagChip({ label: 'homework', selected: this.homework, theme: this.theme,
            onTap: () => {
              this.homework = !this.homework;
            } })
            .id(`gallery-tag-chip-${this.theme}`)
          InkTagChip({ label: 'lab', selectable: false, dot: '#2A9D4B', theme: this.theme })
          ForEach(this.tags, (t: string) => {
            InkTagChip({ label: t, selectable: false, clearable: true, theme: this.theme,
              onClear: () => {
                this.tags = this.tags.filter((x: string) => x !== t);
              } })
          }, (t: string) => t)
          InkTagChip({ label: 'Speaker 1', count: 14, selected: true, theme: this.theme })
          InkTagChip({ label: 'tomorrow', selectable: false, theme: this.theme })
          InkTagChip({ label: 'mitochondria', selected: true, theme: this.theme })
          InkTagChip({ label: 'archived', available: false, theme: this.theme })
          InkNewChip({ label: 'New', theme: this.theme })
        }
      } else if (this.entry === 'filter-menu-chip') {
        Scroll() {
          Row({ space: Spacing.s2 }) {
            InkFilterMenuChip({ name: 'Kind', values: [new InkFilterValue('Notebooks', 30),
              new InkFilterValue('PDFs', 8)], theme: this.theme })
            InkFilterMenuChip({
              name: 'Folder',
              values: this.folders,
              theme: this.theme,
              onToggle: (i: number, on: boolean) => {
                const next = this.folders.map((v: InkFilterValue) => new InkFilterValue(v.label, v.count, v.checked));
                next[i].checked = on;
                this.folders = next;
              },
              onClear: () => {
                this.folders = this.folders.map((v: InkFilterValue) => new InkFilterValue(v.label, v.count, false));
              }
            })
              .id(`gallery-filter-chip-${this.theme}`)
            InkFilterMenuChip({ name: 'Tag', values: [new InkFilterValue('homework', 3, true),
              new InkFilterValue('exam', 5, true)], theme: this.theme })
            InkFilterMenuChip({ name: 'Date', values: [], available: false, theme: this.theme })
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
  }

  @Builder
  tabView(i: number) {
    Column() {
      Text(i === 0 ? 'The decks' : i === 1 ? 'The statistics' : 'The reviews')
        .fontSize(TypeSize.body)
        .fontColor(InkTheme.colors(InkTheme.modeOf(this.theme)).onSurface)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
