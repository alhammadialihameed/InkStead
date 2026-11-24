// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { ToolbarTokens } from '../ElementTokens';
import { FontWeights, LineHeight, Radius, Size, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkSelectedButton } from '../InkA11y';
import { InkOverlay } from './InkOverlay';

/** The colors of the Toolbar (design/elements/toolbar.json). Pure, for the tests. */
export class InkToolbarLook {
  bar: string = '';
  edge: string = '';
  divider: string = '';
  title: string = '';
  context: string = '';
  icon: string = '';
  action: string = '';
  danger: string = '';
  onFill: string = '';
  onEdge: string = '';
  onIcon: string = '';
  iconDisabled: string = '';

  static of(c: ThemeColors): InkToolbarLook {
    const look = new InkToolbarLook();
    look.bar = ToolbarTokens.bar(c);
    look.edge = ToolbarTokens.edge(c);
    look.divider = ToolbarTokens.divider(c);
    look.title = ToolbarTokens.title(c);
    look.context = ToolbarTokens.context(c);
    look.icon = ToolbarTokens.icon(c);
    look.action = ToolbarTokens.action(c);
    look.danger = ToolbarTokens.danger(c);
    look.onFill = ToolbarTokens.onFill(c);
    look.onEdge = ToolbarTokens.onEdge(c);
    look.onIcon = ToolbarTokens.onIcon(c);
    look.iconDisabled = ToolbarTokens.iconDisabled(c);
    return look;
  }
}

/** A path from the app's line icons for Back (24-unit grid, as IconPaths writes them). */
const BACK_PATH: string = 'M 15 5 L 8 12 L 15 19';

/**
 * Toolbar (group 2, element 1): the bar at the top of a screen, where you are and what you can do.
 * HarmonyOS ladder step: native in shape (the title bar of Navigation, 56 vp), drawn by us so it
 * takes the element tokens: Back (mirrored in Arabic), the context line above the title, and the
 * screen's buttons in `actions` (InkToolbarButton). The title truncates before any button goes.
 */
@Component
export struct InkToolbar {
  @Prop title: ResourceStr = '';
  /** The line above the title: where the screen lives ("Library", the folder). */
  @Prop context: ResourceStr = '';
  @Prop showBack: boolean = false;
  @Prop backLabel: ResourceStr = $r('app.string.ink_toolbar_back');
  /** A larger title on its own (a library screen without context). */
  @Prop large: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam actions: () => void = this.noActions;
  onBack: () => void = () => {};

  @Builder
  noActions() {
  }

  build() {
    Row({ space: Spacing.s1 }) {
      if (this.showBack) {
        InkToolbarButton({
          icon: BACK_PATH,
          label: this.backLabel,
          directional: true,
          theme: this.theme,
          controlId: `${this.controlId}Back`,
          onTap: () => this.onBack()
        })
      }
      Column() {
        if (InkToolbar.isSet(this.context)) {
          Text(this.context)
            .fontSize(TypeSize.caption)
            .lineHeight(LineHeight.caption)
            .fontColor(this.look().context)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Text(this.title)
          .fontSize(this.large && !InkToolbar.isSet(this.context) ? TypeSize.title : TypeSize.headline)
          .fontWeight(this.large ? FontWeights.title : FontWeights.headline)
          .fontColor(this.look().title)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .accessibilityLevel('yes')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .padding({ start: LengthMetrics.vp(this.showBack ? 0 : Spacing.s3) })
      this.actions()
    }
    .width('100%')
    .constraintSize({ minHeight: Size.toolbarHeight })
    .padding({ left: Spacing.s1, right: Spacing.s1 })
    .backgroundColor(this.look().bar)
    .border({ width: { bottom: 1 }, color: { bottom: this.look().edge } })
    .id(this.controlId)
  }

  private static isSet(s: ResourceStr): boolean {
    return typeof s !== 'string' || s.length > 0;
  }

  private look(): InkToolbarLook {
    return InkToolbarLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * A Toolbar button: one line icon (a path from the app's IconPaths), its name for the screen
 * reader, and an on state (Draw with finger on) with the accent container, its edge and icon.
 * `danger` for Delete. The target is the full 48 vp (56 in e-ink mode).
 */
@Component
export struct InkToolbarButton {
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  /** A toggle in the bar: undefined for an action, true or false for its state. */
  @Prop on: boolean | undefined = undefined;
  @Prop available: boolean = true;
  @Prop danger: boolean = false;
  /** Back and forward mirror in Arabic; others don't. */
  @Prop directional: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  /** A button that opens a menu (More): the menu's items, opened on the button itself. */
  @Prop hasMenu: boolean = false;
  @BuilderParam menu: () => void = this.noMenu;
  @State menuShown: boolean = false;
  onTap: () => void = () => {};

  @Builder
  noMenu() {
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      InkIcon({ path: this.icon, color: this.iconColor(), directional: this.directional })
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .borderRadius(Radius.m)
    .backgroundColor(this.on === true ? this.look().onFill : '#00000000')
    .border(this.on === true ? { width: 1.5, color: this.look().onEdge } : { width: 0 })
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedButton(this.on))
    .id(this.controlId)
    .bindMenu(this.menuShown, this.menu, InkOverlay.menu({
      onDisappear: () => {
        this.menuShown = false;
      }
    }))
    .onClick(() => {
      if (this.hasMenu) {
        this.menuShown = true;
      }
      this.onTap();
    })
  }

  private iconColor(): string {
    if (!this.available) {
      return this.look().iconDisabled;
    }
    if (this.on === true) {
      return this.look().onIcon;
    }
    return this.danger ? this.look().danger : this.look().icon;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkToolbarLook {
    return InkToolbarLook.of(InkTheme.colors(this.mode()));
  }
}
