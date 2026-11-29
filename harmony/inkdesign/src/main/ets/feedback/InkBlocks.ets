// SPDX-License-Identifier: GPL-3.0-or-later

import { ConsentSheetTokens, EmptyStateTokens, ReminderCardTokens } from '../ElementTokens';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { InkGlyphs } from './InkGlyphs';
import { inkString } from '../InkText';
import { InkAnnounce } from '../InkAnnounce';
import { inkIsSet, inkTextAction } from './InkNotices';
import { InkCheckboxRow } from '../controls/InkCheckbox';

/** The colors of an Empty state (design/elements/empty-state.json). Pure, for the tests. */
export class InkEmptyStateLook {
  dots: string = '';
  stroke: string = '';
  title: string = '';
  text: string = '';
  primaryFill: string = '';
  primaryLabel: string = '';
  quietLabel: string = '';
  disabledFill: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkEmptyStateLook {
    const look = new InkEmptyStateLook();
    look.dots = EmptyStateTokens.dots(c);
    look.stroke = EmptyStateTokens.stroke(c);
    look.title = EmptyStateTokens.title(c);
    look.text = EmptyStateTokens.text(c);
    look.primaryFill = EmptyStateTokens.primaryFill(c);
    look.primaryLabel = EmptyStateTokens.primaryLabel(c);
    look.quietLabel = EmptyStateTokens.quietLabel(c);
    look.disabledFill = EmptyStateTokens.disabledFill(c);
    look.disabled = EmptyStateTokens.disabledLabel(c);
    return look;
  }
}

/**
 * Empty state (group 3, element 6): a place with nothing in it yet, and how to fill it. HarmonyOS
 * ladder step: none, a centred Column: a dotted page with one accent stroke, the title (a heading
 * for the screen reader), one line, and up to two actions (the main one filled). In a read-only
 * library there is no action.
 */
@Component
export struct InkEmptyState {
  @Prop title: ResourceStr = '';
  @Prop line: ResourceStr = '';
  @Prop mainLabel: ResourceStr = '';
  @Prop quietLabel: ResourceStr = '';
  /** Lists, panels and search: the title in the sans at headline size. */
  @Prop small: boolean = false;
  /** The big empty states' title font (the app's reading font); the sans when empty. */
  @Prop titleFont: string = '';
  /** False in a read-only library: the actions show and read as unavailable. */
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onMain: () => void = () => {};
  onQuiet: () => void = () => {};

  build() {
    Column({ space: Spacing.s3 }) {
      // The e-ink theme leaves the drawing out.
      if (!InkTheme.isEink(this.mode())) {
      Stack() {
        // A page of dots with one stroke on it: decoration.
        Grid() {
          ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], (i: number) => {
            GridItem() {
              Circle({ width: 3, height: 3 }).fill(this.look().dots)
            }
          }, (i: number) => `${i}`)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr')
        .rowsTemplate('1fr 1fr 1fr 1fr')
        .width(72)
        .height(72)
        Path()
          .commands('M 14 50 C 26 30 38 58 58 22')
          .stroke(this.look().stroke)
          .strokeWidth(3)
          .strokeLineCap(LineCapStyle.Round)
          .fill('#00000000')
          .width(72)
          .height(72)
      }
      .width(72)
      .height(72)
      .direction(Direction.Ltr)
      .accessibilityLevel('no')
      }
      Text(this.title)
        .fontSize(this.small ? TypeSize.headline : TypeSize.title)
        .lineHeight(this.small ? LineHeight.headline : LineHeight.title)
        .fontWeight(this.small ? FontWeights.headline : FontWeights.title)
        .fontFamily(this.small || this.titleFont.length === 0 ? 'HarmonyOS Sans' : this.titleFont)
        .fontColor(this.look().title)
        .textAlign(TextAlign.Center)
      if (inkIsSet(this.line)) {
        Text(this.line)
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontColor(this.look().text)
          .textAlign(TextAlign.Center)
      }
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
        if (inkIsSet(this.mainLabel)) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text(this.mainLabel)
              .fontSize(TypeSize.body)
              .fontWeight(FontWeights.headline)
              .fontColor(this.available ? this.look().primaryLabel : this.look().disabled)
              .padding({ left: Spacing.s4, right: Spacing.s4 })
          }
          .backgroundColor(this.available ? this.look().primaryFill : this.look().disabledFill)
          .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
          .margin(Spacing.s1)
          .enabled(this.available)
          .id(`${this.controlId}Main`)
          .onClick(() => this.onMain())
        }
        if (inkIsSet(this.quietLabel)) {
          Row() {
            inkTextAction(this.quietLabel, this.available ? this.look().quietLabel : this.look().disabled,
              this.available, () => this.onQuiet())
          }
          .id(`${this.controlId}Quiet`)
        }
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 420 })
    .padding(Spacing.s6)
    .alignItems(HorizontalAlign.Center)
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkEmptyStateLook {
    return InkEmptyStateLook.of(InkTheme.colors(this.mode()));
  }
}

/** The colors of a Reminder card (design/elements/reminder-card.json). Pure, for the tests. */
export class InkReminderCardLook {
  container: string = '';
  edge: string = '';
  bell: string = '';
  when: string = '';
  task: string = '';
  source: string = '';
  doneFill: string = '';
  doneText: string = '';
  laterFill: string = '';
  laterText: string = '';

  static of(c: ThemeColors): InkReminderCardLook {
    const look = new InkReminderCardLook();
    look.container = ReminderCardTokens.container(c);
    look.edge = ReminderCardTokens.edge(c);
    look.bell = ReminderCardTokens.bell(c);
    look.when = ReminderCardTokens.when(c);
    look.task = ReminderCardTokens.task(c);
    look.source = ReminderCardTokens.source(c);
    look.doneFill = ReminderCardTokens.doneFill(c);
    look.doneText = ReminderCardTokens.doneText(c);
    look.laterFill = ReminderCardTokens.laterFill(c);
    look.laterText = ReminderCardTokens.laterText(c);
    return look;
  }
}

/**
 * Reminder card (group 3, element 9): a task's reminder while the app is open, at the top: the
 * bell, when, the task, where it lives, Later and Done. HarmonyOS ladder step: none, our own Column
 * in an overlay (the system's notification can't be shown inside the app in our colors). Later
 * opens the screen's menu (`onLater`). With the app lock on the screen passes no task words.
 */
@Component
export struct InkReminderCard {
  @Prop when: ResourceStr = '';
  @Prop task: ResourceStr = '';
  @Prop source: ResourceStr = '';
  @Prop laterLabel: ResourceStr = $r('app.string.ink_reminder_later');
  @Prop doneLabel: ResourceStr = $r('app.string.ink_reminder_done');
  /** Said to the screen reader when it appears; false when the screen says it itself. */
  @Prop announce: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onLater: () => void = () => {};
  onDone: () => void = () => {};

  aboutToAppear(): void {
    if (this.announce) {
      const ctx = this.getUIContext().getHostContext();
      const words: string[] = [inkString(ctx, $r('app.string.ink_reminder')), inkString(ctx, this.when)];
      if (inkIsSet(this.task)) {
        words.push(inkString(ctx, this.task));
      }
      InkAnnounce.say(ctx, words.join(', '));
    }
  }

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: InkGlyphs.bell, color: this.look().bell, iconSize: 20 })
        Text(this.when)
          .fontSize(TypeSize.footnote)
          .fontColor(this.look().when)
          .layoutWeight(1)
      }
      .width('100%')
      // "Reminder, Today 9:00": the bell says it on screen.
      .accessibilityGroup(true)
      .accessibilityText(`${inkString(this.getUIContext().getHostContext(), $r('app.string.ink_reminder'))}, ${inkString(this.getUIContext().getHostContext(), this.when)}`)
      Text(this.task)
        .fontSize(TypeSize.body)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().task)
      if (inkIsSet(this.source)) {
        Text(this.source)
          .fontSize(TypeSize.footnote)
          .fontColor(this.look().source)
      }
      Row({ space: Spacing.s2 }) {
        this.cardButton(this.laterLabel, this.look().laterFill, this.look().laterText, () => this.onLater())
        this.cardButton(this.doneLabel, this.look().doneFill, this.look().doneText, () => this.onDone())
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 420 })
    .padding(Spacing.s3)
    .backgroundColor(this.look().container)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.l)
    .id(this.controlId)
  }

  @Builder
  cardButton(label: ResourceStr, fill: string, text: string, tap: () => void) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Text(label)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(text)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .backgroundColor(fill)
    .onClick(tap)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkReminderCardLook {
    return InkReminderCardLook.of(InkTheme.colors(this.mode()));
  }
}

/** The colors of a Consent sheet (design/elements/consent-sheet.json). Pure, for the tests. */
export class InkConsentSheetLook {
  container: string = '';
  title: string = '';
  pointIcon: string = '';
  text: string = '';
  small: string = '';
  action: string = '';
  primaryFill: string = '';
  primaryText: string = '';
  dangerFill: string = '';
  dangerText: string = '';

  static of(c: ThemeColors): InkConsentSheetLook {
    const look = new InkConsentSheetLook();
    look.container = ConsentSheetTokens.container(c);
    look.title = ConsentSheetTokens.title(c);
    look.pointIcon = ConsentSheetTokens.pointIcon(c);
    look.text = ConsentSheetTokens.text(c);
    look.small = ConsentSheetTokens.small(c);
    look.action = ConsentSheetTokens.action(c);
    look.primaryFill = ConsentSheetTokens.primaryFill(c);
    look.primaryText = ConsentSheetTokens.primaryText(c);
    look.dangerFill = ConsentSheetTokens.dangerFill(c);
    look.dangerText = ConsentSheetTokens.dangerText(c);
    return look;
  }
}

/** One point of a Consent sheet: its icon (a path) and its words. */
export class InkConsentPoint {
  icon: string = '';
  text: ResourceStr = '';

  constructor(icon: string, text: ResourceStr) {
    this.icon = icon;
    this.text = text;
  }
}

/**
 * Consent sheet (group 3, element 12): asks before something that records, sends or turns a
 * feature on or off: the title, what happens as points, the small print, an optional tick, Not now
 * and the action (in danger when it removes). HarmonyOS ladder step: native, the content of a
 * bindSheet (InkOverlay.sheet); Back is Not now.
 */
@Component
export struct InkConsentSheet {
  @Prop title: ResourceStr = '';
  @Prop points: InkConsentPoint[] = [];
  @Prop small: ResourceStr = '';
  @Prop tickLabel: ResourceStr = '';
  @Prop ticked: boolean = false;
  @Prop notNowLabel: ResourceStr = $r('app.string.ink_consent_not_now');
  @Prop actionLabel: ResourceStr = '';
  @Prop danger: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTick: (on: boolean) => void = () => {};
  onNotNow: () => void = () => {};
  onAction: () => void = () => {};

  build() {
    Column({ space: Spacing.s4 }) {
      Text(this.title)
        .fontSize(TypeSize.title)
        .lineHeight(LineHeight.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.look().title)
        .width('100%')
      ForEach(this.points, (p: InkConsentPoint, i: number) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: p.icon, color: this.look().pointIcon })
          Text(p.text)
            .fontSize(TypeSize.body)
            .lineHeight(LineHeight.body)
            .fontColor(this.look().text)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      }, (p: InkConsentPoint, i: number) => `${i}`)
      if (inkIsSet(this.small)) {
        Text(this.small)
          .fontSize(TypeSize.footnote)
          .fontColor(this.look().small)
          .width('100%')
      }
      if (inkIsSet(this.tickLabel)) {
        InkCheckboxRow({ label: this.tickLabel, isOn: this.ticked, theme: this.theme,
          onToggle: (on: boolean) => this.onTick(on) })
      }
      Row({ space: Spacing.s2 }) {
        inkTextAction(this.notNowLabel, this.look().action, true, () => this.onNotNow())
        Blank()
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          Text(this.actionLabel)
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.headline)
            .fontColor(this.danger ? this.look().dangerText : this.look().primaryText)
            .padding({ left: Spacing.s4, right: Spacing.s4 })
        }
        .backgroundColor(this.danger ? this.look().dangerFill : this.look().primaryFill)
        .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
        .onClick(() => this.onAction())
      }
      .width('100%')
    }
    .width('100%')
    .padding(Spacing.s6)
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkConsentSheetLook {
    return InkConsentSheetLook.of(InkTheme.colors(this.mode()));
  }
}
