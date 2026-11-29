// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { BannerTokens, ContextBarTokens, TipTokens, ToastTokens } from '../ElementTokens';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkAnnounce } from '../InkAnnounce';
import { InkGlyphs } from './InkGlyphs';

/** A Banner's kind: what happened. */
export enum InkBannerKind {
  DANGER = 'danger',
  WARNING = 'warning',
  SUCCESS = 'success',
  QUIET = 'quiet'
}

/** The colors of a Banner (design/elements/banner.json). Pure, for the tests. */
export class InkBannerLook {
  container: string = '';
  edge: string = '';
  icon: string = '';
  title: string = '';
  message: string = '';
  action: string = '';
  close: string = '';
  disabled: string = '';

  static of(c: ThemeColors, kind: InkBannerKind): InkBannerLook {
    const look = new InkBannerLook();
    look.edge = BannerTokens.edge(c);
    look.title = BannerTokens.title(c);
    look.message = BannerTokens.message(c);
    look.close = BannerTokens.close(c);
    look.disabled = BannerTokens.actionDisabled(c);
    look.action = kind === InkBannerKind.QUIET ? BannerTokens.quietAction(c) : BannerTokens.action(c);
    switch (kind) {
      case InkBannerKind.DANGER:
        look.container = BannerTokens.dangerContainer(c);
        look.icon = BannerTokens.dangerIcon(c);
        break;
      case InkBannerKind.WARNING:
        look.container = BannerTokens.warningContainer(c);
        look.icon = BannerTokens.warningIcon(c);
        break;
      case InkBannerKind.SUCCESS:
        look.container = BannerTokens.successContainer(c);
        look.icon = BannerTokens.successIcon(c);
        break;
      default:
        look.container = BannerTokens.quietContainer(c);
        look.icon = BannerTokens.quietIcon(c);
        break;
    }
    return look;
  }

  /** The kind's icon: never color alone (#237). */
  static glyph(kind: InkBannerKind): string {
    switch (kind) {
      case InkBannerKind.DANGER:
        return InkGlyphs.danger;
      case InkBannerKind.WARNING:
        return InkGlyphs.warning;
      case InkBannerKind.SUCCESS:
        return InkGlyphs.check;
      default:
        return InkGlyphs.info;
    }
  }
}

/**
 * Banner (group 3, element 1): something happened that the person should know, in the screen,
 * above the content: danger, warning, success or quiet, always with the kind's icon and the words.
 * HarmonyOS ladder step: none, our own component. One action (`actionLabel`) and Close
 * (`closable`; a banner that stays has none).
 */
@Component
export struct InkBanner {
  @Prop kind: InkBannerKind = InkBannerKind.QUIET;
  @Prop title: ResourceStr = '';
  @Prop message: ResourceStr = '';
  @Prop actionLabel: ResourceStr = '';
  @Prop actionAvailable: boolean = true;
  @Prop closable: boolean = true;
  @Prop closeLabel: ResourceStr = $r('app.string.ink_close');
  @Prop icon: string = '';
  /** Said to the screen reader when it appears; false when the screen says it itself. */
  @Prop announce: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: () => void = () => {};
  onClose: () => void = () => {};

  aboutToAppear(): void {
    if (this.announce) {
      const ctx = this.getUIContext().getHostContext();
      const words: string[] = [];
      if (inkIsSet(this.title)) {
        words.push(inkString(ctx, this.title));
      }
      if (inkIsSet(this.message)) {
        words.push(inkString(ctx, this.message));
      }
      InkAnnounce.say(ctx, words.join(', '));
    }
  }

  build() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: this.icon.length > 0 ? this.icon : InkBannerLook.glyph(this.kind), color: this.look().icon })
      Column({ space: Spacing.s1 }) {
        if (inkIsSet(this.title)) {
          Text(this.title)
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().title)
        }
        if (inkIsSet(this.message)) {
          Text(this.message)
            .fontSize(TypeSize.subhead)
            .lineHeight(LineHeight.subhead)
            .fontColor(this.look().message)
        }
        if (inkIsSet(this.actionLabel)) {
          Row() {
            inkTextAction(this.actionLabel, this.actionAvailable ? this.look().action : this.look().disabled,
              this.actionAvailable, () => this.onAction())
          }
          .id(`${this.controlId}Action`)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.closable) {
        inkCloseButton(this.look().close, inkString(this.getUIContext().getHostContext(), this.closeLabel),
          () => this.onClose())
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(Spacing.s3)
    .backgroundColor(this.look().container)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.l)
    .accessibilityGroup(false)
    .id(this.controlId)
  }

  private look(): InkBannerLook {
    return InkBannerLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.kind);
  }
}

/** The colors of a Toast (design/elements/toast.json): the inverse of the surface. Pure, for the tests. */
export class InkToastLook {
  container: string = '';
  text: string = '';
  action: string = '';

  static of(c: ThemeColors): InkToastLook {
    const look = new InkToastLook();
    look.container = ToastTokens.container(c);
    look.text = ToastTokens.text(c);
    look.action = ToastTokens.action(c);
    return look;
  }
}

/**
 * Toast (group 3, element 2): a short word that something was done, with at most one action
 * (Undo). HarmonyOS ladder step: own-control: a plain toast is the system's (InkToast.plain), a toast
 * with an action is this overlay, at the bottom above the tray. The screen shows it for
 * Motion.toastHold and takes it away; the action is never disabled (a toast without one is plain).
 */
@Component
export struct InkToastView {
  @Prop text: ResourceStr = '';
  @Prop actionLabel: ResourceStr = '';
  /** Said to the screen reader when it appears; false when the screen says it itself. */
  @Prop announce: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: () => void = () => {};

  aboutToAppear(): void {
    if (this.announce) {
      const ctx = this.getUIContext().getHostContext();
      const words: string[] = [inkString(ctx, this.text)];
      if (inkIsSet(this.actionLabel)) {
        words.push(inkString(ctx, this.actionLabel));
      }
      InkAnnounce.say(ctx, words.join(', '));
    }
  }

  build() {
    Row({ space: Spacing.s3 }) {
      Text(this.text)
        .fontSize(TypeSize.subhead)
        .fontColor(this.look().text)
        .layoutWeight(1)
      if (inkIsSet(this.actionLabel)) {
        inkTextAction(this.actionLabel, this.look().action, true, () => this.onAction())
      }
    }
    .constraintSize({ maxWidth: 560, minHeight: InkTheme.hitTarget(this.mode()) })
    .padding({ start: LengthMetrics.vp(Spacing.s4), end: LengthMetrics.vp(Spacing.s2) })
    .backgroundColor(this.look().container)
    .borderRadius(Radius.full)
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkToastLook {
    return InkToastLook.of(InkTheme.colors(this.mode()));
  }
}

/** The plain Toast: the system's, read out by the screen reader. */
export class InkToast {
  static plain(ui: UIContext, message: string): void {
    ui.getPromptAction().showToast({ message: message, duration: 4000 } as promptAction.ShowToastOptions);
  }
}

/** The colors of a Tip (design/elements/tip.json). Pure, for the tests. */
export class InkTipLook {
  container: string = '';
  edge: string = '';
  label: string = '';
  text: string = '';
  close: string = '';
  divider: string = '';
  action: string = '';
  quietAction: string = '';

  static of(c: ThemeColors): InkTipLook {
    const look = new InkTipLook();
    look.container = TipTokens.container(c);
    look.edge = TipTokens.edge(c);
    look.label = TipTokens.label(c);
    look.text = TipTokens.text(c);
    look.close = TipTokens.close(c);
    look.divider = TipTokens.divider(c);
    look.action = TipTokens.action(c);
    look.quietAction = TipTokens.quietAction(c);
    return look;
  }
}

/**
 * Tip (group 3, element 3): a short hint at the thing it is about. HarmonyOS ladder step:
 * own-style, the content of a bindPopup (popupColor InkTipLook.container): "Tip", the words, Got it
 * and Turn off tips, Close. The screen reader says "Tip. Tap with two fingers to undo."
 */
@Component
export struct InkTip {
  @Prop label: ResourceStr = $r('app.string.ink_tip');
  /** The tip's title above its words ("Undo with two fingers"); empty for none. */
  @Prop title: ResourceStr = '';
  @Prop text: ResourceStr = '';
  @Prop gotIt: ResourceStr = $r('app.string.ink_tip_got_it');
  @Prop turnOff: ResourceStr = '';
  @Prop closeLabel: ResourceStr = $r('app.string.ink_close');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onGotIt: () => void = () => {};
  onTurnOff: () => void = () => {};
  onClose: () => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: InkGlyphs.lightbulb, color: this.look().label, iconSize: 18 })
        Text(this.label)
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().label)
          .layoutWeight(1)
        inkCloseButton(this.look().close, inkString(this.getUIContext().getHostContext(), this.closeLabel),
          () => this.onClose())
      }
      .width('100%')
      if (inkIsSet(this.title)) {
        Text(this.title)
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().text)
      }
      Text(this.text)
        .fontSize(TypeSize.subhead)
        .lineHeight(LineHeight.subhead)
        .fontColor(this.look().text)
      Divider().color(this.look().divider)
      Row({ space: Spacing.s2 }) {
        if (inkIsSet(this.turnOff)) {
          Row() {
            inkTextAction(this.turnOff, this.look().quietAction, true, () => this.onTurnOff())
          }
          .id(`${this.controlId}TurnOff`)
        }
        Blank()
        Row() {
          inkTextAction(this.gotIt, this.look().action, true, () => this.onGotIt())
        }
        .id(`${this.controlId}GotIt`)
      }
      .width('100%')
    }
    .width(300)
    .padding(Spacing.s3)
    .backgroundColor(this.look().container)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.l)
    .id(this.controlId)
  }

  private look(): InkTipLook {
    return InkTipLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** The colors of a Context bar (design/elements/context-bar.json). Pure, for the tests. */
export class InkContextBarLook {
  fill: string = '';
  edge: string = '';
  icon: string = '';
  words: string = '';
  action: string = '';
  mainFill: string = '';
  mainText: string = '';

  static of(c: ThemeColors): InkContextBarLook {
    const look = new InkContextBarLook();
    look.fill = ContextBarTokens.fill(c);
    look.edge = ContextBarTokens.edge(c);
    look.icon = ContextBarTokens.icon(c);
    look.words = ContextBarTokens.words(c);
    look.action = ContextBarTokens.action(c);
    look.mainFill = ContextBarTokens.mainFill(c);
    look.mainText = ContextBarTokens.mainText(c);
    return look;
  }
}

/**
 * Context bar (group 3, element 7): a mode or an offer about what is on screen, under the title
 * bar (Focus mode, Recognize this scan, Read-only). HarmonyOS ladder step: none, our own Row on the
 * accent container with its edge: the icon, the words, a quiet action and the main one.
 */
@Component
export struct InkContextBar {
  @Prop icon: string = '';
  @Prop words: ResourceStr = '';
  /** Said to the screen reader when it appears; false when the screen says it itself. */
  @Prop announce: boolean = true;
  @Prop quietLabel: ResourceStr = '';
  @Prop mainLabel: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onQuiet: () => void = () => {};
  onMain: () => void = () => {};

  aboutToAppear(): void {
    if (this.announce) {
      const ctx = this.getUIContext().getHostContext();
      InkAnnounce.say(ctx, inkString(ctx, this.words));
    }
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center, justifyContent: FlexAlign.SpaceBetween }) {
      Row({ space: Spacing.s2 }) {
        if (this.icon.length > 0) {
          InkIcon({ path: this.icon, color: this.look().icon, iconSize: 20 })
        }
        Text(this.words)
          .fontSize(TypeSize.subhead)
          .fontColor(this.look().words)
          .flexShrink(1)
      }
      .flexShrink(1)
      .accessibilityGroup(true)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.words))
      Row({ space: Spacing.s1 }) {
        if (inkIsSet(this.quietLabel)) {
          inkTextAction(this.quietLabel, this.look().action, true, () => this.onQuiet())
        }
        if (inkIsSet(this.mainLabel)) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text(this.mainLabel)
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.headline)
              .fontColor(this.look().mainText)
              .padding({ left: Spacing.s3, right: Spacing.s3 })
          }
          .backgroundColor(this.look().mainFill)
          .constraintSize({ minHeight: Spacing.s8 + Spacing.s1 })
          .onClick(() => this.onMain())
        }
      }
    }
    .width('100%')
    .padding({ start: LengthMetrics.vp(Spacing.s3), end: LengthMetrics.vp(Spacing.s2), top: LengthMetrics.vp(Spacing.s1), bottom: LengthMetrics.vp(Spacing.s1) })
    .backgroundColor(this.look().fill)
    .border({ width: { bottom: 1 }, color: { bottom: this.look().edge } })
    .id(this.controlId)
  }

  private look(): InkContextBarLook {
    return InkContextBarLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** Whether a string or resource has words. */
export function inkIsSet(s: ResourceStr): boolean {
  return typeof s !== 'string' || s.length > 0;
}

/** A text action in the color its element gives it. */
@Builder
export function inkTextAction(label: ResourceStr, color: string, available: boolean, tap: () => void) {
  Button({ type: ButtonType.Capsule, stateEffect: true }) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontWeight(FontWeights.headline)
      .fontColor(color)
      .padding({ left: Spacing.s2, right: Spacing.s2 })
  }
  .backgroundColor('#00000000')
  .constraintSize({ minHeight: Spacing.s12 })
  .enabled(available)
  .onClick(tap)
}

/** Close, in the color its element gives it. */
@Builder
export function inkCloseButton(color: string, label: string, tap: () => void) {
  Button({ type: ButtonType.Circle, stateEffect: true }) {
    InkIcon({ path: InkGlyphs.close, color: color, iconSize: 18 })
  }
  .width(Spacing.s12)
  .height(Spacing.s12)
  .backgroundColor('#00000000')
  .accessibilityText(label)
  .onClick(tap)
}
