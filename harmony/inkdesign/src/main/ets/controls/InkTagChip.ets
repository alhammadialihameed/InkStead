// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { TagChipTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';
import { InkSelectedButton } from '../InkA11y';

/** The colors of a Tag chip (design/elements/tag-chip.json). Pure, for the tests. */
export class InkTagChipLook {
  fill: string = '';
  edge: string = '';
  label: string = '';
  /** The check of a selected chip; with the accent edge it is the selection mark. */
  check: string = '';
  clear: string = '';
  meta: string = '';

  static of(c: ThemeColors, selected: boolean, enabled: boolean): InkTagChipLook {
    const look = new InkTagChipLook();
    if (!enabled) {
      const off = TagChipTokens.disabledLabel(c);
      look.fill = TagChipTokens.disabledFill(c);
      look.edge = TagChipTokens.disabledEdge(c);
      look.label = off;
      look.check = off;
      look.clear = off;
      look.meta = off;
    } else if (selected) {
      look.fill = TagChipTokens.selectedFill(c);
      look.edge = TagChipTokens.selectedEdge(c);
      look.label = TagChipTokens.selectedLabel(c);
      look.check = TagChipTokens.check(c);
      look.clear = TagChipTokens.selectedLabel(c);
      look.meta = TagChipTokens.selectedLabel(c);
    } else {
      look.fill = TagChipTokens.fill(c);
      look.edge = TagChipTokens.edge(c);
      look.label = TagChipTokens.label(c);
      look.check = TagChipTokens.check(c);
      look.clear = TagChipTokens.clear(c);
      look.meta = TagChipTokens.meta(c);
    }
    return look;
  }
}

/** The chip's drawn height; its touch target stays the full target size. */
const CHIP_HEIGHT: number = 32;

/**
 * Tag chip (group 1, element 10): a tag, a filter that is on or off, a speaker, a parsed date or
 * project, another reading of a word. HarmonyOS ladder step: own-style, the ArkUI capsule Button in
 * the element's colors (the Chip component has no edge color). Selected shows the check and the
 * accent edge, and the screen reader says "selected". `clearable` adds the × as its own button
 * with its own label; `count` the speaker's passages; `dot` the user's tag color. A long press
 * calls `onHold` (rename a speaker).
 */
@Component
export struct InkTagChip {
  @Prop label: ResourceStr = '';
  @Prop selected: boolean = false;
  /** Shows the check when selected; false for a plain tag. */
  @Prop selectable: boolean = true;
  @Prop clearable: boolean = false;
  @Prop count: number = -1;
  /** The user's tag color as a dot before the label; '' for none. */
  @Prop dot: string = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};
  onClear: () => void = () => {};
  onHold: () => void = () => {};

  build() {
    Row() {
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Row({ space: Spacing.s1 }) {
          if (this.selectable && this.selected) {
            Image($r('sys.media.ohos_ic_public_ok'))
              .width(TypeSize.body)
              .height(TypeSize.body)
              .fillColor(this.look().check)
              .accessibilityLevel('no')
          }
          if (this.dot.length > 0) {
            Circle({ width: Spacing.s2, height: Spacing.s2 })
              .fill(this.dot)
              .accessibilityLevel('no')
          }
          Text(this.label)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.callout)
            .fontColor(this.look().label)
          if (this.count >= 0) {
            Text(`${this.count}`)
              .fontSize(TypeSize.footnote)
              .fontColor(this.look().meta)
          }
        }
        .padding({ left: Spacing.s3, right: this.clearable ? Spacing.s1 : Spacing.s3 })
      }
      .height(CHIP_HEIGHT)
      .backgroundColor('#00000000')
      .responseRegion({ x: 0, y: -(InkTheme.hitTarget(this.mode()) - CHIP_HEIGHT) / 2, width: '100%',
        height: InkTheme.hitTarget(this.mode()) })
      .enabled(this.available)
      .accessibilityText(this.spoken())
      .attributeModifier(new InkSelectedButton(this.selectable ? this.selected : undefined))
      .id(this.controlId)
      .onClick(() => this.onTap())
      .gesture(LongPressGesture({ repeat: false }).onAction(() => this.onHold()))

      if (this.clearable) {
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
        .responseRegion({ x: -Spacing.s2, y: -Spacing.s2, width: CHIP_HEIGHT + Spacing.s3, height: CHIP_HEIGHT +
        Spacing.s3 })
        .enabled(this.available)
        .accessibilityText(this.clearLabel())
        .onClick(() => this.onClear())
      }
    }
    .height(CHIP_HEIGHT)
    .backgroundColor(this.look().fill)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.full)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
  }

  private spoken(): string {
    const label = inkString(this.getUIContext().getHostContext(), this.label);
    return this.count >= 0 ? `${label}, ${this.count}` : label;
  }

  private clearLabel(): string {
    const ctx = this.getUIContext().getHostContext();
    return `${inkString(ctx, $r('app.string.ink_chip_remove'))}, ${inkString(ctx, this.label)}`;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkTagChipLook {
    return InkTagChipLook.of(InkTheme.colors(this.mode()), this.selectable && this.selected, this.available);
  }
}

/**
 * The "New" chip: a small accent label next to something new in this version. Not a control; the
 * screen reader reads it with its heading.
 */
@Component
export struct InkNewChip {
  @Prop label: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Text(this.label)
      .fontSize(TypeSize.caption)
      .fontWeight(FontWeights.caption)
      .fontColor(TagChipTokens.newLabel(this.colors()))
      .backgroundColor(TagChipTokens.newFill(this.colors()))
      .borderRadius(Radius.full)
      .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
  }

  private colors(): ThemeColors {
    return InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode));
  }
}
