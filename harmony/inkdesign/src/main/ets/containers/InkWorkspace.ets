// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import {
  DocumentTabsTokens,
  EditBarTokens,
  FloatingWindowTokens,
  PagePositionPillTokens,
  QuickSwitcherTokens,
  SplitViewTokens
} from '../ElementTokens';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkSelectedRow } from '../InkA11y';

/** Edit bar (group 2, element 8): the labeled actions for a selection. Pure, for the tests. */
export class InkEditBarLook {
  bar: string = '';
  edge: string = '';
  label: string = '';
  divider: string = '';
  open: string = '';
  openEdge: string = '';
  openLabel: string = '';
  meta: string = '';
  highlight: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkEditBarLook {
    const look = new InkEditBarLook();
    look.bar = EditBarTokens.bar(c);
    look.edge = EditBarTokens.edge(c);
    look.label = EditBarTokens.label(c);
    look.divider = EditBarTokens.divider(c);
    look.open = EditBarTokens.open(c);
    look.openEdge = EditBarTokens.openEdge(c);
    look.openLabel = EditBarTokens.openLabel(c);
    look.meta = EditBarTokens.meta(c);
    look.highlight = EditBarTokens.highlight(c);
    look.disabled = EditBarTokens.disabled(c);
    return look;
  }
}

/** Document tabs (group 2, element 9): the strip of open notes. Pure, for the tests. */
export class InkDocumentTabsLook {
  strip: string = '';
  label: string = '';
  open: string = '';
  openEdge: string = '';
  openLabel: string = '';
  close: string = '';
  button: string = '';
  pill: string = '';
  pillEdge: string = '';
  pillLabel: string = '';
  pillAction: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkDocumentTabsLook {
    const look = new InkDocumentTabsLook();
    look.strip = DocumentTabsTokens.strip(c);
    look.label = DocumentTabsTokens.label(c);
    look.open = DocumentTabsTokens.open(c);
    look.openEdge = DocumentTabsTokens.openEdge(c);
    look.openLabel = DocumentTabsTokens.openLabel(c);
    look.close = DocumentTabsTokens.close(c);
    look.button = DocumentTabsTokens.button(c);
    look.pill = DocumentTabsTokens.pill(c);
    look.pillEdge = DocumentTabsTokens.pillEdge(c);
    look.pillLabel = DocumentTabsTokens.pillLabel(c);
    look.pillAction = DocumentTabsTokens.pillAction(c);
    look.disabled = DocumentTabsTokens.disabled(c);
    return look;
  }
}

/** Split view (group 2, element 10): two panes and the divider between them. Pure, for the tests. */
export class InkSplitViewLook {
  pane: string = '';
  bar: string = '';
  title: string = '';
  divider: string = '';
  edge: string = '';
  grip: string = '';
  gripActive: string = '';
  check: string = '';

  static of(c: ThemeColors): InkSplitViewLook {
    const look = new InkSplitViewLook();
    look.pane = SplitViewTokens.pane(c);
    look.bar = SplitViewTokens.bar(c);
    look.title = SplitViewTokens.title(c);
    look.divider = SplitViewTokens.divider(c);
    look.edge = SplitViewTokens.edge(c);
    look.grip = SplitViewTokens.grip(c);
    look.gripActive = SplitViewTokens.gripActive(c);
    look.check = SplitViewTokens.check(c);
    return look;
  }
}

/** Floating window (group 2, element 11): a tab lifted over the others. Pure, for the tests. */
export class InkFloatingWindowLook {
  fill: string = '';
  edge: string = '';
  grab: string = '';
  grabActive: string = '';
  title: string = '';
  button: string = '';
  corner: string = '';

  static of(c: ThemeColors): InkFloatingWindowLook {
    const look = new InkFloatingWindowLook();
    look.fill = FloatingWindowTokens.fill(c);
    look.edge = FloatingWindowTokens.edge(c);
    look.grab = FloatingWindowTokens.grab(c);
    look.grabActive = FloatingWindowTokens.grabActive(c);
    look.title = FloatingWindowTokens.title(c);
    look.button = FloatingWindowTokens.button(c);
    look.corner = FloatingWindowTokens.corner(c);
    return look;
  }
}

/** Quick switcher (group 2, element 12): go to anything by name. Pure, for the tests. */
export class InkQuickSwitcherLook {
  panel: string = '';
  edge: string = '';
  field: string = '';
  name: string = '';
  place: string = '';
  icon: string = '';
  /** The top result: its fill, its edge (the selection mark) and its text. */
  top: string = '';
  topEdge: string = '';
  topText: string = '';
  shortcut: string = '';
  action: string = '';
  divider: string = '';

  static of(c: ThemeColors): InkQuickSwitcherLook {
    const look = new InkQuickSwitcherLook();
    look.panel = QuickSwitcherTokens.panel(c);
    look.edge = QuickSwitcherTokens.edge(c);
    look.field = QuickSwitcherTokens.field(c);
    look.name = QuickSwitcherTokens.nameColor(c);
    look.place = QuickSwitcherTokens.place(c);
    look.icon = QuickSwitcherTokens.icon(c);
    look.top = QuickSwitcherTokens.top(c);
    look.topEdge = QuickSwitcherTokens.topEdge(c);
    look.topText = QuickSwitcherTokens.topText(c);
    look.shortcut = QuickSwitcherTokens.shortcut(c);
    look.action = QuickSwitcherTokens.action(c);
    look.divider = QuickSwitcherTokens.divider(c);
    return look;
  }
}

/** Page position pill (group 2, element 14): "47 / 48" while scrolling. Pure, for the tests. */
export class InkPagePillLook {
  fill: string = '';
  edge: string = '';
  label: string = '';
  muted: string = '';
  indicator: string = '';
  indicatorActive: string = '';

  static of(c: ThemeColors): InkPagePillLook {
    const look = new InkPagePillLook();
    look.fill = PagePositionPillTokens.fill(c);
    look.edge = PagePositionPillTokens.edge(c);
    look.label = PagePositionPillTokens.label(c);
    look.muted = PagePositionPillTokens.muted(c);
    look.indicator = PagePositionPillTokens.indicator(c);
    look.indicatorActive = PagePositionPillTokens.indicatorActive(c);
    return look;
  }
}

/**
 * Document tabs (group 2, element 9), one tab: its kind's icon, the name, and Close as its own
 * button. The open tab is raised with its edge; a tab shown in the other pane or floating carries
 * `badge` (an icon path). HarmonyOS ladder step: none, our own strip (ArkUI Tabs switch TabContent,
 * not open documents); the menu comes from the screen's bindContextMenu.
 */
@Component
export struct InkDocumentTab {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop open: boolean = false;
  @Prop badge: string = '';
  @Prop badgeLabel: ResourceStr = '';
  @Prop closeLabel: ResourceStr = '';
  /** Where the tab's menu is, for the screen reader (ArkUI has no named actions). */
  @Prop hint: ResourceStr = '';
  @Prop maxWidth: number = 200;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};
  onClose: () => void = () => {};

  build() {
    Row({ space: Spacing.s1 }) {
      InkIcon({ path: this.icon, color: this.open ? this.look().openLabel : this.look().label, iconSize: 16 })
      Text(this.label)
        .fontSize(TypeSize.footnote)
        .fontWeight(this.open ? FontWeights.title : FontWeights.callout)
        .fontColor(this.open ? this.look().openLabel : this.look().label)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
      if (this.badge.length > 0) {
        InkIcon({ path: this.badge, color: this.look().pillAction, iconSize: 14 })
          .accessibilityLevel('yes')
          .accessibilityText(inkString(this.getUIContext().getHostContext(), this.badgeLabel))
      }
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: 'M 6 6 L 18 18 M 18 6 L 6 18', color: this.look().close, iconSize: 14 })
      }
      .width(24)
      .height(24)
      // A full touch target around the smaller visual.
      .responseRegion({ x: -12, y: -12, width: 48, height: 48 })
      .backgroundColor('#00000000')
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.closeLabel))
      .id(`${this.controlId}Close`)
      .onClick(() => this.onClose())
    }
    .height(InkTheme.hitTarget(this.mode()) - Spacing.s2)
    .constraintSize({ maxWidth: this.maxWidth })
    .padding({ start: LengthMetrics.vp(Spacing.s2), end: LengthMetrics.vp(Spacing.s1) })
    .borderRadius(Radius.m)
    .backgroundColor(this.open ? this.look().open : '#00000000')
    .border(this.open ? { width: 1, color: this.look().openEdge } : { width: 0 })
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(this.label)
    .accessibilityDescription(inkString(this.getUIContext().getHostContext(), this.hint))
    .attributeModifier(new InkSelectedRow(this.open))
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkDocumentTabsLook {
    return InkDocumentTabsLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Split view (group 2, element 10), the divider: a sunken strip with its grip, the grip in accent
 * while it is dragged. HarmonyOS ladder step: own-control (RowSplit draws a plain line that takes
 * no color and no grip); the screen adds the PanGesture and the snap points.
 */
@Component
export struct InkSplitDivider {
  @Prop dragging: boolean = false;
  @Prop dividerWidth: number = 12;
  @Prop label: ResourceStr = '';
  /** The leading pane's share, 0 to 100, read as "Divider, 50 percent". */
  @Prop percent: number = 50;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  /** A keyboard step: -1 toward the start, +1 toward the end (the arrow keys follow the reading direction). */
  onStep: (direction: number) => void = () => {};

  build() {
    Stack() {
      Column()
        .width(4)
        .height(48)
        .borderRadius(Radius.full)
        .backgroundColor(this.dragging ? this.look().gripActive : this.look().grip)
    }
    .width(this.dividerWidth)
    .height('100%')
    .backgroundColor(this.look().divider)
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))))
    .onKeyEvent((event: KeyEvent) => {
      if (event.type !== KeyType.Down) {
        return;
      }
      if (event.keyCode === KeyCode.KEYCODE_DPAD_LEFT) {
        this.onStep(-1);
        event.stopPropagation();
      } else if (event.keyCode === KeyCode.KEYCODE_DPAD_RIGHT) {
        this.onStep(1);
        event.stopPropagation();
      }
    })
    .accessibilityText(`${inkString(this.getUIContext().getHostContext(), this.label)}, ${Math.round(this.percent)} %`)
    .id(this.controlId)
  }

  private look(): InkSplitViewLook {
    return InkSplitViewLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Page position pill (group 2, element 14): where you are while scrolling or zooming, "47 / 48" or
 * "150 %". HarmonyOS ladder step: none, our own pill. A tap opens Go to page where the screen offers
 * it (`onTap`); the screen reader says "Page 47 of 48, button".
 */
@Component
export struct InkPagePill {
  @Prop label: string = '';
  @Prop spoken: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    // A Button, so the screen reader says "button" and a keyboard reaches it.
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Text(this.label)
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().label)
    }
    .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
    .backgroundColor(this.look().fill)
    .border({ width: 1, color: this.look().edge })
    .focusBox(InkTheme.focusBox(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))))
    .accessibilityText(typeof this.spoken === 'string' && this.spoken.length === 0 ? this.label :
      inkString(this.getUIContext().getHostContext(), this.spoken))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private look(): InkPagePillLook {
    return InkPagePillLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}
