// SPDX-License-Identifier: GPL-3.0-or-later

import { SectionHeaderTokens } from '../ElementTokens';
import { FontWeights, LineHeight, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';

/** The colors of a Section header (design/elements/section-header.json). Pure, for the tests. */
export class InkSectionHeaderLook {
  title: string = '';
  count: string = '';
  chevron: string = '';
  action: string = '';
  group: string = '';
  divider: string = '';

  /** `overdue`: the title in danger (always with the word); `small`: a Settings group's title. */
  static of(c: ThemeColors, overdue: boolean, small: boolean): InkSectionHeaderLook {
    const look = new InkSectionHeaderLook();
    look.title = overdue ? SectionHeaderTokens.overdue(c) : small ? SectionHeaderTokens.small(c) :
      SectionHeaderTokens.title(c);
    look.count = SectionHeaderTokens.count(c);
    look.chevron = SectionHeaderTokens.chevron(c);
    look.action = SectionHeaderTokens.action(c);
    look.group = SectionHeaderTokens.group(c);
    look.divider = SectionHeaderTokens.divider(c);
    return look;
  }
}

/** The header's variants. */
export enum InkSectionHeaderKind {
  /** Today, Tomorrow, This week; the dates in Recent. */
  GROUP = 'group',
  /** The Overdue group: its name in danger. */
  OVERDUE = 'overdue',
  /** A Settings group's small muted title over its rounded group. */
  SETTINGS = 'settings'
}

/**
 * Section header (group 2, element 16): names a group of rows. HarmonyOS ladder step: native, the
 * header builder of a ListItemGroup (sticky in a List), our Text, count, chevron and one quiet
 * action. `foldable` adds the chevron at the trailing end (up when open, down when folded); the
 * count stays when folded. The screen reader says "Overdue, 2 tasks, heading, expanded".
 */
@Component
export struct InkSectionHeader {
  @Prop title: ResourceStr = '';
  @Prop kind: InkSectionHeaderKind = InkSectionHeaderKind.GROUP;
  /** How many rows; -1 for no count. */
  @Prop count: number = -1;
  /** What the count counts, for the screen reader ("2 tasks"); '' reads the number alone. */
  @Prop countText: ResourceStr = '';
  @Prop foldable: boolean = false;
  @Prop folded: boolean = false;
  /** The group's one quiet action ("Move to today"); '' for none. */
  @Prop actionLabel: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onFold: (folded: boolean) => void = () => {};
  onAction: () => void = () => {};

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.SpaceBetween }) {
      Row({ space: Spacing.s2 }) {
        Text(this.title)
          .fontSize(this.small() ? TypeSize.footnote : TypeSize.headline)
          .lineHeight(this.small() ? LineHeight.footnote : LineHeight.headline)
          .fontWeight(this.small() ? FontWeights.caption : FontWeights.headline)
          .fontColor(this.look().title)
        if (this.count >= 0) {
          Text(`${this.count}`)
            .fontSize(TypeSize.subhead)
            .fontColor(this.look().count)
        }
        if (this.foldable) {
          Image($r('sys.media.ohos_ic_public_arrow_up'))
            .width(TypeSize.body)
            .height(TypeSize.body)
            .fillColor(this.look().chevron)
            .rotate({ angle: this.folded ? 180 : 0 })
            .animation({ duration: InkTheme.duration(120, this.mode()) })
        }
      }
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .accessibilityGroup(true)
      .accessibilityText(this.spoken())
      .accessibilityDescription(this.foldState())
      .focusable(this.foldable)
      .focusBox(InkTheme.focusBox(this.colors()))
      .onClick(() => {
        if (this.foldable) {
          this.onFold(!this.folded);
        }
      })

      if (InkSectionHeader.isSet(this.actionLabel)) {
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.actionLabel)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.callout)
            .fontColor(this.look().action)
            .padding({ left: Spacing.s2, right: Spacing.s2 })
        }
        .backgroundColor('#00000000')
        .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
        .onClick(() => this.onAction())
      }
    }
    .width('100%')
    .padding({ top: this.small() ? Spacing.s4 : Spacing.s2 })
    .id(this.controlId)
  }

  /** "Overdue, 2 tasks". */
  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    const title = inkString(ctx, this.title);
    if (this.count < 0) {
      return title;
    }
    const counted = InkSectionHeader.isSet(this.countText) ? inkString(ctx, this.countText) : `${this.count}`;
    return `${title}, ${counted}`;
  }

  /** "expanded" or "collapsed" for a foldable group; nothing otherwise. */
  private foldState(): string {
    if (!this.foldable) {
      return '';
    }
    return inkString(this.getUIContext().getHostContext(),
      this.folded ? $r('app.string.ink_section_folded') : $r('app.string.ink_section_expanded'));
  }

  private small(): boolean {
    return this.kind === InkSectionHeaderKind.SETTINGS;
  }

  private static isSet(s: ResourceStr): boolean {
    return typeof s !== 'string' || s.length > 0;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private colors(): ThemeColors {
    return InkTheme.colors(this.mode());
  }

  private look(): InkSectionHeaderLook {
    return InkSectionHeaderLook.of(this.colors(), this.kind === InkSectionHeaderKind.OVERDUE, this.small());
  }
}
