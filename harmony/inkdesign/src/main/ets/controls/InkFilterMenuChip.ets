// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { FilterMenuChipTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';

/** The colors of a Filter menu chip (design/elements/filter-menu-chip.json). Pure, for the tests. */
export class InkFilterMenuChipLook {
  fill: string = '';
  edge: string = '';
  label: string = '';
  chevron: string = '';
  count: string = '';
  clear: string = '';

  static of(c: ThemeColors, isSet: boolean, enabled: boolean): InkFilterMenuChipLook {
    const look = new InkFilterMenuChipLook();
    if (!enabled) {
      const off = FilterMenuChipTokens.disabled(c);
      look.fill = FilterMenuChipTokens.fill(c);
      look.edge = off;
      look.label = off;
      look.chevron = off;
      look.count = off;
      look.clear = off;
    } else if (isSet) {
      look.fill = FilterMenuChipTokens.setFill(c);
      look.edge = FilterMenuChipTokens.setEdge(c);
      look.label = FilterMenuChipTokens.setLabel(c);
      look.chevron = FilterMenuChipTokens.setLabel(c);
      look.count = FilterMenuChipTokens.setLabel(c);
      look.clear = FilterMenuChipTokens.clear(c);
    } else {
      look.fill = FilterMenuChipTokens.fill(c);
      look.edge = FilterMenuChipTokens.edge(c);
      look.label = FilterMenuChipTokens.label(c);
      look.chevron = FilterMenuChipTokens.chevron(c);
      look.count = FilterMenuChipTokens.count(c);
      look.clear = FilterMenuChipTokens.chevron(c);
    }
    return look;
  }

  /** A long value is cut in the middle at 24 characters (and read in full). */
  static shortened(value: string, max: number = 24): string {
    if (value.length <= max) {
      return value;
    }
    const head = Math.ceil((max - 1) / 2);
    const tail = Math.floor((max - 1) / 2);
    return `${value.slice(0, head)}…${value.slice(value.length - tail)}`;
  }
}

/** One value in a filter's menu, with how many results it has. */
export class InkFilterValue {
  label: string = '';
  count: number = -1;
  checked: boolean = false;

  constructor(label: string, count: number = -1, checked: boolean = false) {
    this.label = label;
    this.count = count;
    this.checked = checked;
  }
}

const CHIP_HEIGHT: number = 32;

/**
 * Filter menu chip (group 1, element 11): a filter's name and a chevron; a tap opens its menu with
 * tick boxes and a count per value. Set, it names what it shows ("Folder: Biology, +2") in the
 * accent container with the accent edge, and has its own clear button. HarmonyOS ladder step:
 * own-style, the ArkUI capsule Button with bindMenu (Select has no edge color).
 */
@Component
export struct InkFilterMenuChip {
  @Prop name: ResourceStr = '';
  @Prop values: InkFilterValue[] = [];
  @Prop available: boolean = true;
  @Prop theme: string = '';
  /** The id of the chip's button, for tests; its clear button gets `-clear` after it. */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State open: boolean = false;
  onToggle: (index: number, checked: boolean) => void = () => {};
  onClear: () => void = () => {};

  build() {
    Row() {
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Row({ space: Spacing.s1 }) {
          Text(this.shown())
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.callout)
            .fontColor(this.look().label)
          if (!this.isSet()) {
            Image($r('sys.media.ohos_ic_public_arrow_down'))
              .width(TypeSize.body)
              .height(TypeSize.body)
              .fillColor(this.look().chevron)
              .rotate({ angle: this.open ? 180 : 0 })
              .animation({ duration: InkTheme.duration(200, this.mode()) })
              .accessibilityLevel('no')
          }
        }
        .padding({ left: Spacing.s3, right: this.isSet() ? Spacing.s1 : Spacing.s2 })
      }
      .height(CHIP_HEIGHT)
      .backgroundColor('#00000000')
      .responseRegion({ x: 0, y: -(InkTheme.hitTarget(this.mode()) - CHIP_HEIGHT) / 2, width: '100%',
        height: InkTheme.hitTarget(this.mode()) })
      .enabled(this.available)
      .accessibilityText(this.spoken())
      .accessibilityDescription($r('app.string.ink_filter_menu'))
      .id(this.controlId)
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

      if (this.isSet()) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image($r('sys.media.ohos_ic_public_cancel'))
            .width(TypeSize.body)
            .height(TypeSize.body)
            .fillColor(this.look().clear)
            .accessibilityLevel('no')
        }
        .width(CHIP_HEIGHT - Spacing.s1)
        .height(CHIP_HEIGHT - Spacing.s1)
        .margin({ right: Spacing.s1 / 2 })
        .backgroundColor('#00000000')
        .enabled(this.available)
        .accessibilityText($r('app.string.ink_filter_clear'))
        .id(this.controlId.length > 0 ? `${this.controlId}-clear` : '')
        .onClick(() => this.onClear())
      }
    }
    .height(CHIP_HEIGHT)
    .backgroundColor(this.look().fill)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.full)
    .focusBox(InkTheme.focusBox(this.colors()))
  }

  @Builder
  menu() {
    Menu() {
      ForEach(this.values, (v: InkFilterValue, i: number) => {
        MenuItem({ content: v.label, labelInfo: v.count >= 0 ? `${v.count}` : undefined })
          .selected(v.checked)
          .selectIcon(true)
          .contentFontColor(this.colors().onSurface)
          .labelFontColor(this.colors().onSurfaceMuted)
          .onChange((checked: boolean) => this.onToggle(i, checked))
      }, (v: InkFilterValue, i: number) => `${i}-${v.label}-${v.checked}`)
    }
    .backgroundColor(this.colors().surfaceRaised)
    .radius(Radius.l)
    .fontColor(this.colors().onSurface)
  }

  private checked(): InkFilterValue[] {
    return this.values.filter((v: InkFilterValue) => v.checked);
  }

  private isSet(): boolean {
    return this.checked().length > 0;
  }

  /** "Folder" when nothing is set; "Folder: Biology" or "Folder: Biology, +2". */
  private shown(): string {
    const name = inkString(this.getUIContext().getHostContext(), this.name);
    const on = this.checked();
    if (on.length === 0) {
      return name;
    }
    const first = InkFilterMenuChipLook.shortened(on[0].label);
    return on.length === 1 ? `${name}: ${first}` : `${name}: ${first}, +${on.length - 1}`;
  }

  private spoken(): string {
    const name = inkString(this.getUIContext().getHostContext(), this.name);
    const on = this.checked();
    return on.length === 0 ? name : `${name}, ${on.map((v: InkFilterValue) => v.label).join(', ')}`;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private colors(): ThemeColors {
    return InkTheme.colors(this.mode());
  }

  private look(): InkFilterMenuChipLook {
    return InkFilterMenuChipLook.of(this.colors(), this.isSet(), this.available);
  }
}
