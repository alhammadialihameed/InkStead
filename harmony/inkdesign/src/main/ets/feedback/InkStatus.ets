// SPDX-License-Identifier: GPL-3.0-or-later

import {
  BadgeTokens,
  NumberedStepsTokens,
  ProgressTokens,
  StatTileTokens,
  SyncStatusTokens
} from '../ElementTokens';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkLocale, inkString } from '../InkText';
import { InkGlyphs } from './InkGlyphs';
import { inkIsSet, inkTextAction } from './InkNotices';

/** Where sync stands. */
export enum InkSyncState {
  SYNCED = 'synced',
  SYNCING = 'syncing',
  OFFLINE = 'offline',
  ATTENTION = 'attention',
  INDEXING = 'indexing'
}

/** The colors of Sync status (design/elements/sync-status.json). Pure, for the tests. */
export class InkSyncStatusLook {
  container: string = '';
  edge: string = '';
  label: string = '';
  detail: string = '';
  icon: string = '';
  track: string = '';
  bar: string = '';

  static of(c: ThemeColors, state: InkSyncState): InkSyncStatusLook {
    const look = new InkSyncStatusLook();
    look.container = SyncStatusTokens.container(c);
    look.edge = SyncStatusTokens.edge(c);
    look.label = SyncStatusTokens.label(c);
    look.detail = SyncStatusTokens.detail(c);
    look.track = SyncStatusTokens.track(c);
    look.bar = SyncStatusTokens.bar(c);
    look.icon = state === InkSyncState.SYNCED ? SyncStatusTokens.syncedIcon(c) :
      state === InkSyncState.OFFLINE ? SyncStatusTokens.offlineIcon(c) :
        state === InkSyncState.ATTENTION ? SyncStatusTokens.attentionIcon(c) : SyncStatusTokens.syncingIcon(c);
    return look;
  }

  static glyph(state: InkSyncState): string {
    return state === InkSyncState.SYNCED ? InkGlyphs.check : state === InkSyncState.OFFLINE ? InkGlyphs.cloudOff :
      state === InkSyncState.ATTENTION ? InkGlyphs.warning : InkGlyphs.sync;
  }
}

/**
 * Sync status (group 3, element 4): where sync stands, always as a word with its icon (Synced, Up
 * to date). HarmonyOS ladder step: none, a Button holding our Row; while indexing, a thin linear
 * bar with its percent. A tap opens Sync. The screen reader says "Sync, Synced, Up to date, button".
 */
@Component
export struct InkSyncStatus {
  @Prop state: InkSyncState = InkSyncState.SYNCED;
  @Prop label: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  /** 0 to 100 while indexing. */
  @Prop percent: number = -1;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Column({ space: Spacing.s1 }) {
        Row({ space: Spacing.s2 }) {
          InkIcon({ path: InkSyncStatusLook.glyph(this.state), color: this.look().icon, iconSize: 20 })
          Column() {
            Text(this.label)
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.headline)
              .fontColor(this.look().label)
            if (inkIsSet(this.detail)) {
              Text(this.detail)
                .fontSize(TypeSize.footnote)
                .fontColor(this.look().detail)
                .maxLines(2)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        if (this.state === InkSyncState.INDEXING && this.percent >= 0) {
          Progress({ value: this.percent, total: 100, type: ProgressType.Linear })
            .color(this.look().bar)
            .backgroundColor(this.look().track)
            .style({ strokeWidth: 3 })
            .width('100%')
        }
      }
      .padding(Spacing.s3)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.look().container)
    .border({ width: 1, color: this.look().edge })
    .accessibilityText(this.spoken())
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    const parts: string[] = [inkString(ctx, $r('app.string.ink_sync')), inkString(ctx, this.label)];
    if (inkIsSet(this.detail)) {
      parts.push(inkString(ctx, this.detail));
    }
    if (this.state === InkSyncState.INDEXING && this.percent >= 0) {
      parts.push(`${Math.round(this.percent)} %`);
    }
    return parts.join(', ');
  }

  private look(): InkSyncStatusLook {
    return InkSyncStatusLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.state);
  }
}

/** The colors of Progress (design/elements/progress.json). Pure, for the tests. */
export class InkProgressLook {
  track: string = '';
  fill: string = '';
  label: string = '';
  detail: string = '';
  action: string = '';
  actionDisabled: string = '';

  static of(c: ThemeColors): InkProgressLook {
    const look = new InkProgressLook();
    look.track = ProgressTokens.track(c);
    look.fill = ProgressTokens.fill(c);
    look.label = ProgressTokens.label(c);
    look.detail = ProgressTokens.detail(c);
    look.action = ProgressTokens.action(c);
    look.actionDisabled = ProgressTokens.actionDisabled(c);
    return look;
  }
}

/**
 * Progress (group 3, element 5): how far an import, an export or a download is. HarmonyOS ladder
 * step: native, ArkUI Progress (linear) in the element's colors, with the label, a count or size
 * (`detail`) and one action (Cancel, Pause). `value` below 0 runs without an end. The screen reader
 * says "Importing from Goodnotes, progress, 30 percent".
 */
@Component
export struct InkProgress {
  @Prop label: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  /** 0 to 100; below 0 for a bar without an end. */
  @Prop value: number = -1;
  @Prop actionLabel: ResourceStr = '';
  @Prop actionAvailable: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onAction: () => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      Row({ space: Spacing.s2 }) {
        Text(this.label)
          .fontSize(TypeSize.subhead)
          .fontColor(this.look().label)
          .layoutWeight(1)
        if (inkIsSet(this.detail)) {
          Text(this.detail)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().detail)
        }
        if (inkIsSet(this.actionLabel)) {
          inkTextAction(this.actionLabel, this.actionAvailable ? this.look().action : this.look().actionDisabled,
            this.actionAvailable, () => this.onAction())
        }
      }
      .width('100%')
      // Without an end: the bar's scan effect shows it is working (none in e-ink mode).
      Progress({ value: this.value < 0 ? 0 : this.value, total: 100, type: ProgressType.Linear })
        .color(this.look().fill)
        .backgroundColor(this.look().track)
        .style({ strokeWidth: 4, enableScanEffect: this.value < 0 && !InkTheme.isEink(this.mode()) })
        .width('100%')
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    }
    .width('100%')
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkProgressLook {
    return InkProgressLook.of(InkTheme.colors(this.mode()));
  }
}

/** A Badge's kind. */
export enum InkBadgeKind {
  /** How many: accent with its number. */
  COUNT = 'count',
  /** Pinned, Sample, Encrypted: neutral words. */
  NEUTRAL = 'neutral',
  NEW = 'new',
  /** Leaves this device. */
  WARNING = 'warning'
}

/** The colors of a Badge (design/elements/badge.json). Pure, for the tests. */
export class InkBadgeLook {
  fill: string = '';
  text: string = '';

  static of(c: ThemeColors, kind: InkBadgeKind): InkBadgeLook {
    const look = new InkBadgeLook();
    switch (kind) {
      case InkBadgeKind.COUNT:
        look.fill = BadgeTokens.countFill(c);
        look.text = BadgeTokens.countText(c);
        break;
      case InkBadgeKind.NEW:
        look.fill = BadgeTokens.newFill(c);
        look.text = BadgeTokens.newText(c);
        break;
      case InkBadgeKind.WARNING:
        look.fill = BadgeTokens.warningFill(c);
        look.text = BadgeTokens.warningText(c);
        break;
      default:
        look.fill = BadgeTokens.neutralFill(c);
        look.text = BadgeTokens.neutralText(c);
        break;
    }
    return look;
  }
}

/**
 * Badge (group 3, element 8): a count or a word on a row or a tile (3, Pinned, New, Leaves this
 * device). HarmonyOS ladder step: native for the count, our Row for the words. Not a control: the
 * row or tile it sits on reads it in its own label ("Inbox, 3 items").
 */
@Component
export struct InkBadge {
  @Prop kind: InkBadgeKind = InkBadgeKind.COUNT;
  @Prop text: ResourceStr = '';
  @Prop icon: string = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: 2 }) {
      if (this.icon.length > 0) {
        InkIcon({ path: this.icon, color: this.look().text, iconSize: 12 })
      }
      Text(this.text)
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.look().text)
    }
    .constraintSize({ minWidth: Spacing.s6 - 4, minHeight: Spacing.s6 - 4 })
    .justifyContent(FlexAlign.Center)
    .padding({ left: Spacing.s2 - 2, right: Spacing.s2 - 2 })
    .backgroundColor(this.look().fill)
    .borderRadius(Radius.full)
    .accessibilityLevel('no')
  }

  private look(): InkBadgeLook {
    return InkBadgeLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.kind);
  }
}

/** The colors of a Stat tile (design/elements/stat-tile.json). Pure, for the tests. */
export class InkStatTileLook {
  fill: string = '';
  edge: string = '';
  number: string = '';
  label: string = '';

  static of(c: ThemeColors, inSheet: boolean, warning: boolean): InkStatTileLook {
    const look = new InkStatTileLook();
    look.fill = inSheet ? StatTileTokens.fillInSheet(c) : StatTileTokens.fill(c);
    look.edge = StatTileTokens.edge(c);
    look.number = warning ? StatTileTokens.warning(c) : StatTileTokens.number(c);
    look.label = StatTileTokens.label(c);
    return look;
  }
}

/**
 * Stat tile (group 3, element 10): one number and what it counts (Streak 12 days, Retention 91 %).
 * HarmonyOS ladder step: none, our own Column; one focus for the screen reader ("Streak, 12 days").
 * `warning` for a number that needs a look (in the warning color, always with its words).
 */
@Component
export struct InkStatTile {
  @Prop number: string = '';
  @Prop label: ResourceStr = '';
  @Prop note: ResourceStr = '';
  @Prop inSheet: boolean = false;
  @Prop warning: boolean = false;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column({ space: 2 }) {
      Text(this.number)
        .fontSize(TypeSize.title)
        .lineHeight(LineHeight.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.look().number)
      Text(this.label)
        .fontSize(TypeSize.footnote)
        .fontColor(this.look().label)
      if (inkIsSet(this.note)) {
        Text(this.note)
          .fontSize(TypeSize.caption)
          .fontColor(this.look().label)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .backgroundColor(this.look().fill)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.l)
    .accessibilityGroup(true)
  }

  private look(): InkStatTileLook {
    return InkStatTileLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.inSheet,
      this.warning);
  }
}

/** Where a step stands. */
export enum InkStepState {
  TODO = 'todo',
  CURRENT = 'current',
  DONE = 'done'
}

/** The colors of Numbered steps (design/elements/numbered-steps.json). Pure, for the tests. */
export class InkStepsLook {
  edge: string = '';
  number: string = '';
  fill: string = '';
  check: string = '';
  text: string = '';
  line: string = '';

  static of(c: ThemeColors, state: InkStepState): InkStepsLook {
    const look = new InkStepsLook();
    look.edge = state === InkStepState.CURRENT ? NumberedStepsTokens.currentEdge(c) :
      state === InkStepState.DONE ? NumberedStepsTokens.doneFill(c) : NumberedStepsTokens.todoEdge(c);
    look.number = state === InkStepState.CURRENT ? NumberedStepsTokens.currentNumber(c) :
      NumberedStepsTokens.todoNumber(c);
    look.fill = state === InkStepState.DONE ? NumberedStepsTokens.doneFill(c) : '#00000000';
    look.check = NumberedStepsTokens.doneCheck(c);
    look.text = state === InkStepState.DONE ? NumberedStepsTokens.textDone(c) : NumberedStepsTokens.text(c);
    look.line = state === InkStepState.DONE ? NumberedStepsTokens.lineDone(c) : NumberedStepsTokens.line(c);
    return look;
  }
}

/**
 * Numbered steps (group 3, element 11): what to do, in order, ticking as each is done (join a
 * library, pair a device). HarmonyOS ladder step: none, our own list: a circle with the number (a
 * check when done, the accent edge when current) and the words. The screen reader says "Step 2 of
 * 3, current, Point this camera at the code";.
 */
@Component
export struct InkNumberedSteps {
  @Prop steps: ResourceStr[] = [];
  /** The step being done now; the ones before it are done. -1: instructions, nothing ticks. */
  @Prop current: number = 0;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column({ space: Spacing.s2 }) {
      ForEach(this.steps, (step: ResourceStr, i: number) => {
        Row({ space: Spacing.s3 }) {
          Stack() {
            if (this.stateOf(i) === InkStepState.DONE) {
              InkIcon({ path: InkGlyphs.check, color: this.look(i).check, iconSize: 16 })
            } else {
              Text(new Intl.NumberFormat(inkLocale()).format(i + 1))
                .fontSize(TypeSize.footnote)
                .fontWeight(FontWeights.headline)
                .fontColor(this.look(i).number)
            }
          }
          .width(28)
          .height(28)
          .borderRadius(Radius.full)
          .backgroundColor(this.look(i).fill)
          .border({ width: 1.5, color: this.look(i).edge })
          Text(step)
            .fontSize(TypeSize.body)
            .lineHeight(LineHeight.body)
            .fontColor(this.look(i).text)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .accessibilityGroup(true)
        .accessibilityText(this.stepSpoken(step, i))
      }, (step: ResourceStr, i: number) => `${i}`)
    }
    .width('100%')
  }

  /** "Step 2 of 3, current, Point this camera at the code"; instructions read the words only. */
  private stepSpoken(step: ResourceStr, i: number): string {
    const ctx = this.getUIContext().getHostContext();
    const words = inkString(ctx, step);
    if (this.current < 0) {
      return words;
    }
    const parts: string[] = [inkString(ctx, $r('app.string.ink_step', i + 1, this.steps.length))];
    const state = this.stateOf(i);
    if (state === InkStepState.CURRENT) {
      parts.push(inkString(ctx, $r('app.string.ink_step_current')));
    } else if (state === InkStepState.DONE) {
      parts.push(inkString(ctx, $r('app.string.ink_step_done')));
    }
    parts.push(words);
    return parts.join(', ');
  }

  private stateOf(i: number): InkStepState {
    if (this.current < 0 || i > this.current) {
      return InkStepState.TODO;
    }
    return i === this.current ? InkStepState.CURRENT : InkStepState.DONE;
  }

  private look(i: number): InkStepsLook {
    return InkStepsLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.stateOf(i));
  }
}
