// SPDX-License-Identifier: GPL-3.0-or-later

import {
  ItemRestriction,
  SegmentButton,
  SegmentButtonIconItem,
  SegmentButtonOptions,
  SegmentButtonTextItem
} from '@kit.ArkUI';
import { SegmentedControlTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';

/** The colors of a Segmented control (design/elements/segmented-control.json). Pure, for the tests. */
export class InkSegmentedLook {
  track: string = '';
  /** The selected segment's pill: the selection mark. */
  pill: string = '';
  label: string = '';
  labelOnPill: string = '';

  static of(c: ThemeColors, enabled: boolean): InkSegmentedLook {
    const look = new InkSegmentedLook();
    look.track = SegmentedControlTokens.track(c);
    look.pill = enabled ? SegmentedControlTokens.pill(c) : SegmentedControlTokens.pillDisabled(c);
    look.label = enabled ? SegmentedControlTokens.label(c) : SegmentedControlTokens.labelDisabled(c);
    look.labelOnPill = enabled ? SegmentedControlTokens.labelOnPill(c) : SegmentedControlTokens.labelOnPillDisabled(c);
    return look;
  }
}

/** One segment: a short noun, or an icon with its name for the screen reader. */
export class InkSegment {
  label: ResourceStr = '';
  icon: ResourceStr = '';

  constructor(label: ResourceStr, icon: ResourceStr = '') {
    this.label = label;
    this.icon = icon;
  }
}

/** Past this font scale the text is at accessibility sizes (UI-21, as the toolbar's long-press names). */
export const SEGMENTED_MENU_SCALE: number = 1.5;

/**
 * segmented-control.json large_text (#741, decided): at accessibility sizes, three or more segments
 * no longer fit side by side, so the choice becomes a menu. Pure, for the tests.
 */
export function segmentsAsMenu(count: number, fontScale: number): boolean {
  return count >= 3 && fontScale > SEGMENTED_MENU_SCALE;
}

const CHEVRON_DOWN: string = 'M 6 9.5 L 12 15.5 L 18 9.5';

/**
 * Segmented control (group 1, element 4): two to four choices of equal width, one selected.
 * HarmonyOS ladder step: native, the ArkUI SegmentButton in its capsule type, our colors; the
 * sliding pill, press effect, haptic and the screen reader's role are the system's. More than four
 * choices, or labels that no longer fit, belong in a menu (Filter menu chip).
 */
@Component
export struct InkSegmentedControl {
  @Prop @Watch('rebuild') segments: InkSegment[] = [];
  @Prop @Watch('follow') selected: number = 0;
  @Prop @Watch('rebuild') available: boolean = true;
  @Prop @Watch('rebuild') theme: string = '';
  @StorageProp('inkstead.colorMode') @Watch('rebuild') appColorMode: number = InkTheme.LIGHT;
  onSelect: (index: number) => void = () => {};
  @State options: SegmentButtonOptions = SegmentButtonOptions.capsule({ buttons: [{ text: '' }, { text: '' }] });
  @State @Watch('picked') selectedIndexes: number[] = [0];
  @StorageProp('inkstead.fontScale') fontScale: number = 1;

  aboutToAppear(): void {
    this.selectedIndexes = [this.selected];
    this.rebuild();
  }

  build() {
    if (segmentsAsMenu(this.segments.length, this.fontScale)) {
      this.menuForm()
    } else {
      Row() {
        SegmentButton({ options: this.options, selectedIndexes: $selectedIndexes })
      }
      .width('100%')
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(this.colors()))
    }
  }

  /** At accessibility sizes: the chosen segment's name on a full-width button; a tap lists the choices. */
  @Builder
  menuForm() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: Spacing.s2 }) {
        Text(this.chosenLabel())
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.callout)
          .fontColor(this.available ? this.colors().onSurface : this.colors().onSurfaceDisabled)
          .layoutWeight(1)
        InkIcon({ path: CHEVRON_DOWN, color: this.colors().onSurfaceMuted, iconSize: 18 })
      }
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(InkTheme.modeFor(this.theme, this.appColorMode)) })
    .borderRadius(Radius.m)
    .backgroundColor(SegmentedControlTokens.track(this.colors()))
    .border({ width: 1, color: SegmentedControlTokens.edge(this.colors()) })
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(this.colors()))
    .bindMenu(this.choicesMenu())
  }

  @Builder
  choicesMenu() {
    Menu() {
      ForEach(this.segments, (s: InkSegment, i: number) => {
        MenuItem({ content: s.label })
          .selected(i === this.selected)
          .selectIcon(true)
          .onClick(() => {
            if (i !== this.selected) {
              this.onSelect(i);
            }
          })
      }, (s: InkSegment, i: number) => `${i}`)
    }
  }

  private chosenLabel(): ResourceStr {
    const i = Math.max(0, Math.min(this.selected, this.segments.length - 1));
    return this.segments.length > 0 ? this.segments[i].label : '';
  }

  private follow(): void {
    if (this.selectedIndexes.length !== 1 || this.selectedIndexes[0] !== this.selected) {
      this.selectedIndexes = [this.selected];
    }
  }

  private picked(): void {
    const index = this.selectedIndexes.length > 0 ? this.selectedIndexes[0] : this.selected;
    if (index !== this.selected) {
      this.onSelect(index);
    }
  }

  private rebuild(): void {
    const look = InkSegmentedLook.of(this.colors(), this.available);
    this.options = SegmentButtonOptions.capsule({
      buttons: this.items(),
      multiply: false,
      backgroundColor: look.track,
      selectedBackgroundColor: look.pill,
      fontColor: look.label,
      selectedFontColor: look.labelOnPill
    });
  }

  private items(): ItemRestriction<SegmentButtonTextItem> | ItemRestriction<SegmentButtonIconItem> {
    const icons = this.segments.length > 0 && InkSegmentedControl.isSet(this.segments[0].icon);
    if (icons) {
      const all: SegmentButtonIconItem[] = this.segments.map((s: InkSegment): SegmentButtonIconItem => {
        return { icon: s.icon, selectedIcon: s.icon, iconAccessibilityText: s.label };
      });
      return InkSegmentedControl.restrict<SegmentButtonIconItem>(all);
    }
    const all: SegmentButtonTextItem[] = this.segments.map((s: InkSegment): SegmentButtonTextItem => {
      return { text: s.label };
    });
    return InkSegmentedControl.restrict<SegmentButtonTextItem>(all);
  }

  /** SegmentButton takes two to five segments as a tuple; the element allows two to four. */
  private static restrict<T>(all: T[]): ItemRestriction<T> {
    if (all.length >= 4) {
      return [all[0], all[1], all[2], all[3]];
    }
    if (all.length === 3) {
      return [all[0], all[1], all[2]];
    }
    return [all[0], all[all.length > 1 ? 1 : 0]];
  }

  private static isSet(s: ResourceStr): boolean {
    return typeof s !== 'string' || s.length > 0;
  }

  private colors(): ThemeColors {
    return InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
  }
}
