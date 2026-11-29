// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { ButtonTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { inkString } from '../InkText';
import { InkIcon } from '../InkIcon';

/** The Button's variants (design/elements/button.json). */
export enum InkButtonVariant {
  /** The one main action of a screen or sheet. At most one per view. */
  PRIMARY = 'primary',
  /** Other actions next to a primary one. */
  SECONDARY = 'secondary',
  /** Cancel, Done, the text buttons in sheet headers and bars. */
  QUIET = 'quiet',
  /** Delete forever, Erase, Sign out; always after a Dialog that asks first. */
  DANGER = 'danger',
  /** A destructive action among quiet ones (Remove, Delete this recording): red text, no fill. */
  QUIET_DANGER = 'quiet-danger',
  /** A known action without a label (More, Close); the label is still read out. */
  ICON = 'icon'
}

/** The colors of a Button in one variant and state. Pure, for the local tests. */
export class InkButtonLook {
  fill: string = '';
  /** The 1 vp edge; '' for none. */
  edge: string = '';
  label: string = '';

  static of(c: ThemeColors, variant: InkButtonVariant, enabled: boolean): InkButtonLook {
    const look = new InkButtonLook();
    look.fill = InkButtonLook.TRANSPARENT;
    if (!enabled) {
      look.label = ButtonTokens.disabledLabel(c);
      if (variant === InkButtonVariant.PRIMARY || variant === InkButtonVariant.DANGER) {
        look.fill = ButtonTokens.disabledFill(c);
      } else if (variant === InkButtonVariant.SECONDARY) {
        look.fill = ButtonTokens.disabledFill(c);
        look.edge = ButtonTokens.disabledEdge(c);
      }
      return look;
    }
    switch (variant) {
      case InkButtonVariant.PRIMARY:
        look.fill = ButtonTokens.primaryFill(c);
        look.label = ButtonTokens.primaryLabel(c);
        break;
      case InkButtonVariant.SECONDARY:
        look.fill = ButtonTokens.secondaryFill(c);
        look.edge = ButtonTokens.secondaryEdge(c);
        look.label = ButtonTokens.secondaryLabel(c);
        break;
      case InkButtonVariant.QUIET:
        look.label = ButtonTokens.quietLabel(c);
        break;
      case InkButtonVariant.QUIET_DANGER:
        look.label = ButtonTokens.quietDangerLabel(c);
        break;
      case InkButtonVariant.DANGER:
        look.fill = ButtonTokens.dangerFill(c);
        look.label = ButtonTokens.dangerLabel(c);
        break;
      default:
        look.label = ButtonTokens.icon(c);
        break;
    }
    return look;
  }

  static readonly TRANSPARENT: string = '#00000000';
}

/**
 * Button (group 1, element 2). HarmonyOS ladder step: native, the ArkUI capsule Button with the
 * element's colors; the press effect and the button role are the system's. The label grows with the
 * text size and never truncates; the height never drops under the touch target. The icon variant
 * shows only `icon` and gives `label` to the screen reader.
 */
@Component
export struct InkButton {
  @Prop label: ResourceStr = '';
  @Prop variant: InkButtonVariant = InkButtonVariant.PRIMARY;
  /** For the icon variant (or a leading icon on the others). */
  @Prop icon: ResourceStr = '';
  /** false: shown and read out as unavailable. */
  @Prop available: boolean = true;
  /** Icons with a direction (back, forward) mirror in Arabic; More and Close don't. */
  @Prop mirrors: boolean = false;
  /** Fills the width it is given (a button across a sheet, buttons of equal width in a row). */
  @Prop fill: boolean = false;
  @Prop theme: string = '';
  /** The id of the control inside, for tests (a custom component's own id is not the control's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    if (this.variant === InkButtonVariant.ICON) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image(this.icon)
          .width(this.iconSize())
          .height(this.iconSize())
          .fillColor(this.look().label)
          .matchTextDirection(this.mirrors)
          .accessibilityLevel('no')
      }
      .width(InkTheme.hitTarget(this.mode()))
      .height(InkTheme.hitTarget(this.mode()))
      .backgroundColor(InkButtonLook.TRANSPARENT)
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(this.colors()))
      .id(this.controlId)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
      .onClick(() => this.onTap())
    } else {
      Button({ type: ButtonType.Capsule, stateEffect: true }) {
        Row({ space: Spacing.s2 }) {
          if (this.hasIcon()) {
            Image(this.icon)
              .width(this.iconSize())
              .height(this.iconSize())
              .fillColor(this.look().label)
              .matchTextDirection(this.mirrors)
              .accessibilityLevel('no')
          }
          Text(this.label)
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().label)
            .textAlign(TextAlign.Center)
        }
        .padding({ left: this.sidePadding(), right: this.sidePadding(), top: Spacing.s2, bottom: Spacing.s2 })
      }
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()), minWidth: InkTheme.hitTarget(this.mode()) })
      .height('auto')
      .width(this.fill ? '100%' : 'auto')
      .backgroundColor(this.look().fill)
      .border(this.hasEdge() ? { width: 1, color: this.look().edge } : { width: 0 })
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(this.colors()))
      .id(this.controlId)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
      .onClick(() => this.onTap())
    }
  }

  private hasIcon(): boolean {
    return typeof this.icon !== 'string' || this.icon.length > 0;
  }

  private hasEdge(): boolean {
    return this.look().edge.length > 0;
  }

  private iconSize(): number {
    return 24;
  }

  /** Quiet buttons sit in headers and bars and need less room. */
  private sidePadding(): number {
    return this.variant === InkButtonVariant.QUIET || this.variant === InkButtonVariant.QUIET_DANGER ? Spacing.s2 :
      Spacing.s4;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private colors(): ThemeColors {
    return InkTheme.colors(this.mode());
  }

  private look(): InkButtonLook {
    return InkButtonLook.of(this.colors(), this.variant, this.available);
  }
}

/**
 * Button (group 1, element 2), the icon variant for a line icon (IconPaths) in any token color: a
 * folder's chevron, a star that fills when it is on. `buttonSize` is the visual size; a smaller one
 * keeps the touch target around it. `toggles` makes it a toggle the screen reader says is selected
 * (`selected`). The label is read out, `description` after it.
 */
@Component
export struct InkLineIconButton {
  @Prop path: string = '';
  @Prop color: string = '';
  /** Fills the shape too; '' for none. */
  @Prop fillColor: string = '';
  @Prop iconSize: number = 24;
  /** Flipped in right-to-left layouts (chevrons). */
  @Prop directional: boolean = false;
  /** 0 for the touch target. */
  @Prop buttonSize: number = 0;
  @Prop label: ResourceStr = '';
  @Prop description: string = '';
  @Prop toggles: boolean = false;
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop controlId: string = '';
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({
        path: this.path,
        color: this.color,
        iconSize: this.iconSize,
        directional: this.directional,
        fillColor: this.fillColor
      })
    }
    .width(this.size())
    .height(this.size())
    .responseRegion(this.touchArea())
    .backgroundColor(InkButtonLook.TRANSPARENT)
    .enabled(this.available)
    .id(this.controlId)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .accessibilityDescription(this.description)
    .attributeModifier(new InkToggleSelected(this.toggles, this.selected))
    .onClick(() => this.onTap())
  }

  private size(): number {
    return this.buttonSize > 0 ? this.buttonSize : Size.hitTarget;
  }

  /** The touch target around a smaller visual (design/accessibility.md). */
  private touchArea(): Rectangle {
    const pad = Math.max(0, (Size.hitTarget - this.size()) / 2);
    return { x: -pad, y: -pad, width: this.size() + 2 * pad, height: this.size() + 2 * pad };
  }
}

/** Says selected or not only for a toggle; other buttons say nothing about it. */
class InkToggleSelected implements AttributeModifier<ButtonAttribute> {
  toggles: boolean = false;
  selected: boolean = false;

  constructor(toggles: boolean, selected: boolean) {
    this.toggles = toggles;
    this.selected = selected;
  }

  applyNormalAttribute(instance: ButtonAttribute): void {
    if (this.toggles) {
      instance.accessibilitySelected(this.selected);
    }
  }
}
