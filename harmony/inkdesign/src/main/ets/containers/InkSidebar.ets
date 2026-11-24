// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { SidebarTokens } from '../ElementTokens';
import { Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkSelectedRow } from '../InkA11y';

/** The colors of the Sidebar (design/elements/sidebar.json). Pure, for the tests. */
export class InkSidebarLook {
  pane: string = '';
  edge: string = '';
  row: string = '';
  rowIcon: string = '';
  count: string = '';
  search: string = '';
  /** The chosen row: its fill (decoration), its edge (the selection mark) and its label. */
  selected: string = '';
  selectedEdge: string = '';
  selectedLabel: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkSidebarLook {
    const look = new InkSidebarLook();
    look.pane = SidebarTokens.pane(c);
    look.edge = SidebarTokens.edge(c);
    look.row = SidebarTokens.row(c);
    look.rowIcon = SidebarTokens.rowIcon(c);
    look.count = SidebarTokens.subtitle(c);
    look.search = SidebarTokens.search(c);
    look.selected = SidebarTokens.selected(c);
    look.selectedEdge = SidebarTokens.selectedEdge(c);
    look.selectedLabel = SidebarTokens.selectedLabel(c);
    look.disabled = SidebarTokens.rowDisabled(c);
    return look;
  }
}

/**
 * Sidebar (group 2, element 3), one row: a place, folder, tag or view. HarmonyOS ladder step:
 * own-style, a row in SideBarContainer's List with the element tokens: the icon (a path from the
 * app's IconPaths) or the screen's own `leading` (a folder's disclosure and symbol), the name, a
 * count, and the chosen row with its accent container fill and accent edge. `indent` steps in a
 * folder's children; `small` is a tag. The screen reader says "Physics, 24, selected".
 */
@Component
export struct InkSidebarRow {
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  @Prop count: string = '';
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop indent: number = 0;
  @Prop small: boolean = false;
  /** The Search row at the top: on the sunken search fill while it isn't chosen. */
  @Prop field: boolean = false;
  /** False when `leading` holds its own control (a folder's disclosure), so the screen reader reaches it. */
  @Prop grouped: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam leading: () => void = this.iconLeading;
  onTap: () => void = () => {};

  @Builder
  iconLeading() {
    if (this.icon.length > 0) {
      InkIcon({ path: this.icon, color: this.iconColor(), iconSize: this.small ? 20 : 24 })
    }
  }

  build() {
    Row({ space: Spacing.s3 }) {
      this.leading()
      Text(this.label)
        .fontSize(this.small ? TypeSize.subhead : TypeSize.body)
        .fontColor(this.labelColor())
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.count.length > 0) {
        Text(this.count)
          .fontSize(TypeSize.footnote)
          .fontColor(this.selected ? this.look().selectedLabel : this.look().count)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) - (this.small ? Spacing.s2 : 0) })
    .padding({ start: LengthMetrics.vp(Spacing.s3 + this.indent * Spacing.s4), end: LengthMetrics.vp(Spacing.s3) })
    .borderRadius(Radius.m)
    .backgroundColor(this.selected ? this.look().selected : this.field ? this.look().search : '#00000000')
    // The chosen row's 1.5 vp accent edge all round: the selection mark (the fill is decoration).
    .border(this.selected ? { width: 1.5, color: this.look().selectedEdge } : { width: 0 })
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(this.grouped)
    .accessibilityText(this.spoken())
    .attributeModifier(new InkSelectedRow(this.selected))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private spoken(): string {
    const label = inkString(this.getUIContext().getHostContext(), this.label);
    return this.count.length > 0 ? `${label}, ${this.count}` : label;
  }

  private labelColor(): string {
    return !this.available ? this.look().disabled : this.selected ? this.look().selectedLabel : this.look().row;
  }

  private iconColor(): string {
    return !this.available ? this.look().disabled : this.selected ? this.look().selectedLabel : this.look().rowIcon;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSidebarLook {
    return InkSidebarLook.of(InkTheme.colors(this.mode()));
  }
}
