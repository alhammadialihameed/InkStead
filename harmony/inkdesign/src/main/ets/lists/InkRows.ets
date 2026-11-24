// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import {
  ListRowTokens,
  SearchResultTokens,
  SettingsRowsTokens,
  TrashRowTokens,
  VersionHistoryTokens
} from '../ElementTokens';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkRadioCard, InkRadioRow, InkSelectedColumn } from '../InkA11y';
import { InkSwitch } from '../controls/InkSwitch';
import { InkGlyphs } from '../feedback/InkGlyphs';
import { inkIsSet, inkTextAction } from '../feedback/InkNotices';

/** The colors of a List row (design/elements/list-row.json). Pure, for the tests. */
export class InkListRowLook {
  title: string = '';
  meta: string = '';
  icon: string = '';
  divider: string = '';
  selectedFill: string = '';
  selectedEdge: string = '';
  selectedText: string = '';
  action: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkListRowLook {
    const look = new InkListRowLook();
    look.title = ListRowTokens.title(c);
    look.meta = ListRowTokens.meta(c);
    look.icon = ListRowTokens.icon(c);
    look.divider = ListRowTokens.divider(c);
    look.selectedFill = ListRowTokens.selectedFill(c);
    look.selectedEdge = ListRowTokens.selectedEdge(c);
    look.selectedText = ListRowTokens.selectedText(c);
    look.action = ListRowTokens.action(c);
    look.disabled = ListRowTokens.disabled(c);
    return look;
  }
}

/**
 * List row (group 4, element 1): one item in a list: an icon, the title, one line of metadata and
 * what sits at the end (`trailing`). HarmonyOS ladder step: own-style, a ListItem with our content;
 * selected shows the accent container with the accent edge. The screen reader says "Organic
 * chemistry, notebook, yesterday, 24 pages, selected".
 */
@Component
export struct InkListRow {
  @Prop icon: string = '';
  @Prop title: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop divider: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam trailing: () => void = this.none;
  onTap: () => void = () => {};

  @Builder
  none() {
  }

  build() {
    Column() {
      Row({ space: Spacing.s3 }) {
        if (this.icon.length > 0) {
          InkIcon({ path: this.icon, color: this.selected ? this.look().selectedText : this.look().icon })
        }
        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(TypeSize.body)
            .fontColor(this.textColor(this.look().title))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (inkIsSet(this.meta)) {
            Text(this.meta)
              .fontSize(TypeSize.footnote)
              .fontColor(this.textColor(this.look().meta))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        this.trailing()
      }
      .width('100%')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) + Spacing.s2 })
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .backgroundColor(this.selected ? this.look().selectedFill : '#00000000')
      .border(this.selected ? { width: 1.5, color: this.look().selectedEdge } : { width: 0 })
      .borderRadius(Radius.m)
      if (this.divider) {
        Divider().color(this.look().divider).margin({ start: LengthMetrics.vp(this.icon.length > 0 ? Spacing.s12 : Spacing.s3) })
      }
    }
    .width('100%')
    .enabled(this.available)
    .focusable(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .attributeModifier(new InkSelectedColumn(this.selected))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private textColor(normal: string): string {
    return !this.available ? this.look().disabled : this.selected ? this.look().selectedText : normal;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkListRowLook {
    return InkListRowLook.of(InkTheme.colors(this.mode()));
  }
}

/** The colors of Settings rows (design/elements/settings-rows.json). Pure, for the tests. */
export class InkSettingsRowsLook {
  header: string = '';
  group: string = '';
  tile: string = '';
  tileSymbol: string = '';
  title: string = '';
  hint: string = '';
  value: string = '';
  chevron: string = '';
  divider: string = '';
  check: string = '';
  radio: string = '';
  action: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkSettingsRowsLook {
    const look = new InkSettingsRowsLook();
    look.header = SettingsRowsTokens.header(c);
    look.group = SettingsRowsTokens.group(c);
    look.tile = SettingsRowsTokens.tile(c);
    look.tileSymbol = SettingsRowsTokens.tileSymbol(c);
    look.title = SettingsRowsTokens.title(c);
    look.hint = SettingsRowsTokens.hint(c);
    look.value = SettingsRowsTokens.value(c);
    look.chevron = SettingsRowsTokens.chevron(c);
    look.divider = SettingsRowsTokens.divider(c);
    look.check = SettingsRowsTokens.check(c);
    look.radio = SettingsRowsTokens.radio(c);
    look.action = SettingsRowsTokens.action(c);
    look.disabled = SettingsRowsTokens.disabled(c);
    return look;
  }
}

/** What sits at the end of a Settings row. */
export enum InkSettingsRowKind {
  /** A value and a chevron: opens a page or a list. */
  VALUE = 'value',
  /** A switch: the whole row flips it. */
  SWITCH = 'switch',
  /** One of a choice list: the radio at the end (HarmonyOS), the chosen one filled. */
  CHOICE = 'choice',
  /** An action in accent (Restore defaults). */
  ACTION = 'action'
}

/**
 * Settings rows (group 4, element 2), one row: the title, an optional hint, and at the end a value
 * with a chevron, a switch, the choice radio or an action. HarmonyOS ladder step: native, a
 * ListItem in a ListItemGroup in card style, with Radio for a choice and the Switch element. Put
 * rows in an InkSettingsGroup. The screen reader says "Lock after, Immediately, button" or
 * "Immediately, radio button, selected".
 */
@Component
export struct InkSettingsRow {
  @Prop kind: InkSettingsRowKind = InkSettingsRowKind.VALUE;
  @Prop title: ResourceStr = '';
  @Prop hint: ResourceStr = '';
  @Prop value: ResourceStr = '';
  /** A switch's state, or whether a choice is the chosen one. */
  @Prop on: boolean = false;
  @Prop available: boolean = true;
  /** An icon tile before the title (a path); '' for none. */
  @Prop tileIcon: string = '';
  @Prop divider: boolean = true;
  /** A choice row's radio group. */
  @Prop group: string = 'ink-settings';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};
  onToggle: (on: boolean) => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s3 }) {
        if (this.tileIcon.length > 0) {
          Stack() {
            InkIcon({ path: this.tileIcon, color: this.look().tileSymbol, iconSize: 18 })
          }
          .width(28)
          .height(28)
          .borderRadius(Radius.s)
          .backgroundColor(this.look().tile)
        }
        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(TypeSize.body)
            .fontColor(this.available ? (this.kind === InkSettingsRowKind.ACTION ? this.look().action :
              this.look().title) : this.look().disabled)
          if (inkIsSet(this.hint)) {
            Text(this.hint)
              .fontSize(TypeSize.footnote)
              .fontColor(this.available ? this.look().hint : this.look().disabled)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (this.kind === InkSettingsRowKind.VALUE) {
          if (inkIsSet(this.value)) {
            Text(this.value)
              .fontSize(TypeSize.subhead)
              .fontColor(this.available ? this.look().value : this.look().disabled)
              .maxLines(1)
          }
          InkIcon({ path: 'M 9 6 L 15 12 L 9 18', color: this.look().chevron, iconSize: 16, directional: true })
        } else if (this.kind === InkSettingsRowKind.SWITCH) {
          InkSwitch({ isOn: this.on, available: this.available, label: this.title, hint: this.hint,
            theme: this.theme, controlId: this.controlId, onToggle: (on: boolean) => this.onToggle(on) })
        } else if (this.kind === InkSettingsRowKind.CHOICE) {
          Radio({ value: inkString(this.getUIContext().getHostContext(), this.title), group: this.group })
            .checked(this.on)
            .radioStyle({ checkedBackgroundColor: this.look().check, uncheckedBorderColor: this.look().radio,
              indicatorColor: SettingsRowsTokens.switchKnob(InkTheme.colors(this.mode())) })
            .enabled(this.available)
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
        }
      }
      .width('100%')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
      if (this.divider) {
        Divider().color(this.look().divider).margin({ start: LengthMetrics.vp(Spacing.s4) })
      }
    }
    .width('100%')
    .enabled(this.available)
    .focusable(this.kind !== InkSettingsRowKind.SWITCH)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(this.kind !== InkSettingsRowKind.SWITCH)
    .accessibilityText(this.kind === InkSettingsRowKind.SWITCH ? '' : this.spoken())
    .attributeModifier(new InkRadioCard(this.on, this.kind === InkSettingsRowKind.CHOICE))
    .id(this.kind === InkSettingsRowKind.SWITCH ? '' : this.controlId)
    .onClick(() => {
      if (!this.available) {
        return;
      }
      if (this.kind === InkSettingsRowKind.SWITCH) {
        this.onToggle(!this.on);
      } else {
        this.onTap();
      }
    })
  }

  private spoken(): string {
    const ctx = this.getUIContext().getHostContext();
    const parts: string[] = [inkString(ctx, this.title)];
    if (this.kind === InkSettingsRowKind.VALUE && inkIsSet(this.value)) {
      parts.push(inkString(ctx, this.value));
    }
    return parts.join(', ');
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkSettingsRowsLook {
    return InkSettingsRowsLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * The rounded raised group that holds Settings rows, under its header and with where it lives
 * (Follows you, This device only).
 */
@Component
export struct InkSettingsGroup {
  @Prop header: ResourceStr = '';
  @Prop where: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam rows: () => void = this.none;

  @Builder
  none() {
  }

  build() {
    Column({ space: Spacing.s1 }) {
      if (inkIsSet(this.header) || inkIsSet(this.where)) {
        Row() {
          Text(this.header)
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.caption)
            .fontColor(this.look().header)
            .layoutWeight(1)
          if (inkIsSet(this.where)) {
            Text(this.where)
              .fontSize(TypeSize.caption)
              .fontColor(this.look().header)
          }
        }
        .width('100%')
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s4 })
      }
      Column() {
        this.rows()
      }
      .width('100%')
      .backgroundColor(this.look().group)
      .borderRadius(Radius.l)
      .clip(true)
    }
    .width('100%')
    .id(this.controlId)
  }

  private look(): InkSettingsRowsLook {
    return InkSettingsRowsLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** The colors of a Trash row (design/elements/trash-row.json). Pure, for the tests. */
export class InkTrashRowLook {
  fill: string = '';
  divider: string = '';
  icon: string = '';
  name: string = '';
  meta: string = '';
  days: string = '';
  restore: string = '';
  remove: string = '';

  /** `soon`: under a week left, the days in danger. */
  static of(c: ThemeColors, soon: boolean): InkTrashRowLook {
    const look = new InkTrashRowLook();
    look.fill = TrashRowTokens.fill(c);
    look.divider = TrashRowTokens.divider(c);
    look.icon = TrashRowTokens.icon(c);
    look.name = TrashRowTokens.nameColor(c);
    look.meta = TrashRowTokens.meta(c);
    look.days = soon ? TrashRowTokens.daysSoon(c) : TrashRowTokens.days(c);
    look.restore = TrashRowTokens.restore(c);
    look.remove = TrashRowTokens.deleteColor(c);
    return look;
  }
}

/**
 * Trash row (group 4, element 7): a deleted item: what it is, where it came from and when, the
 * days left (in danger under a week), Restore and Delete permanently. HarmonyOS ladder step: native,
 * a ListItem; the screen's swipeAction holds the same two actions.
 */
@Component
export struct InkTrashRow {
  @Prop icon: string = '';
  @Prop name: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop days: ResourceStr = '';
  @Prop soon: boolean = false;
  @Prop restoreLabel: ResourceStr = $r('app.string.ink_trash_restore');
  @Prop deleteLabel: ResourceStr = $r('app.string.ink_trash_delete');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onRestore: () => void = () => {};
  onDelete: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: this.icon.length > 0 ? this.icon : InkGlyphs.info, color: this.look().icon })
        Column({ space: 2 }) {
          Text(this.name)
            .fontSize(TypeSize.body)
            .fontColor(this.look().name)
          Text(this.meta)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().meta)
          Text(this.days)
            .fontSize(TypeSize.footnote)
            .fontWeight(this.soon ? FontWeights.headline : FontWeights.footnote)
            .fontColor(this.look().days)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .accessibilityGroup(true)
      }
      .width('100%')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
        inkTextAction(this.restoreLabel, this.look().restore, true, () => this.onRestore())
        inkTextAction(this.deleteLabel, this.look().remove, true, () => this.onDelete())
      }
      .width('100%')
      Divider().color(this.look().divider)
    }
    .width('100%')
    .padding({ start: LengthMetrics.vp(Spacing.s4), end: LengthMetrics.vp(Spacing.s3), top: LengthMetrics.vp(Spacing.s2) })
    .backgroundColor(this.look().fill)
    .id(this.controlId)
  }

  private look(): InkTrashRowLook {
    return InkTrashRowLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.soon);
  }
}

/** The colors of Version history (design/elements/version-history.json). Pure, for the tests. */
export class InkVersionLook {
  line: string = '';
  day: string = '';
  node: string = '';
  nodeFill: string = '';
  time: string = '';
  detail: string = '';
  current: string = '';
  nameFill: string = '';
  name: string = '';
  chosenFill: string = '';
  chosenEdge: string = '';
  chosenText: string = '';
  added: string = '';
  removed: string = '';

  static of(c: ThemeColors): InkVersionLook {
    const look = new InkVersionLook();
    look.line = VersionHistoryTokens.line(c);
    look.day = VersionHistoryTokens.day(c);
    look.node = VersionHistoryTokens.node(c);
    look.nodeFill = VersionHistoryTokens.nodeFill(c);
    look.time = VersionHistoryTokens.time(c);
    look.detail = VersionHistoryTokens.detail(c);
    look.current = VersionHistoryTokens.current(c);
    look.nameFill = VersionHistoryTokens.nameFill(c);
    look.name = VersionHistoryTokens.nameColor(c);
    look.chosenFill = VersionHistoryTokens.chosenFill(c);
    look.chosenEdge = VersionHistoryTokens.chosenEdge(c);
    look.chosenText = VersionHistoryTokens.chosenText(c);
    look.added = VersionHistoryTokens.addedText(c);
    look.removed = VersionHistoryTokens.removedText(c);
    return look;
  }
}

/**
 * Version history (group 4, element 8), one version on the timeline: the node, the time, what made
 * it (autosave, the device), a name tag for a named version, "Current" for the one in use; the
 * chosen one on the accent container with its edge. HarmonyOS ladder step: none, a ListItem in our
 * timeline (in a sheet). The screen reader says "09:15, Before the exam, autosave, iPhone, selected".
 */
@Component
export struct InkVersionRow {
  @Prop time: string = '';
  @Prop detail: ResourceStr = '';
  @Prop name: string = '';
  @Prop current: boolean = false;
  @Prop currentLabel: ResourceStr = $r('app.string.ink_version_current');
  @Prop chosen: boolean = false;
  @Prop last: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Row({ space: Spacing.s3 }) {
      Column() {
        Circle({ width: 12, height: 12 })
          .fill(this.current ? this.look().current : this.look().nodeFill)
          .stroke(this.current ? this.look().current : this.look().node)
          .strokeWidth(2)
        if (!this.last) {
          Column().width(2).layoutWeight(1).backgroundColor(this.look().line)
        }
      }
      .width(16)
      // As tall as the row, so the line reaches the next version.
      .alignSelf(ItemAlign.Stretch)
      .padding({ top: Spacing.s3 })
      Column({ space: 2 }) {
        Row({ space: Spacing.s2 }) {
          Text(this.time)
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.headline)
            .fontColor(this.chosen ? this.look().chosenText : this.look().time)
          if (this.name.length > 0) {
            Text(this.name)
              .fontSize(TypeSize.caption)
              .fontColor(this.look().name)
              .backgroundColor(this.look().nameFill)
              .borderRadius(Radius.full)
              .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
          }
          if (this.current) {
            Text(this.currentLabel)
              .fontSize(TypeSize.caption)
              .fontWeight(FontWeights.caption)
              .fontColor(this.look().current)
          }
        }
        Text(this.detail)
          .fontSize(TypeSize.footnote)
          .fontColor(this.chosen ? this.look().chosenText : this.look().detail)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .padding(Spacing.s2)
      .backgroundColor(this.chosen ? this.look().chosenFill : '#00000000')
      .border(this.chosen ? { width: 1.5, color: this.look().chosenEdge } : { width: 0 })
      .borderRadius(Radius.m)
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(InkTheme.modeFor(this.theme, this.appColorMode)) + Spacing.s4 })
    .accessibilityGroup(true)
    .attributeModifier(new InkRadioRow(this.chosen))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private look(): InkVersionLook {
    return InkVersionLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/** The colors of a Search result (design/elements/search-result.json). Pure, for the tests. */
export class InkSearchResultLook {
  card: string = '';
  edge: string = '';
  kindIcon: string = '';
  title: string = '';
  meta: string = '';
  hit: string = '';
  place: string = '';
  snippet: string = '';
  matchFill: string = '';
  match: string = '';
  play: string = '';
  playIcon: string = '';

  static of(c: ThemeColors): InkSearchResultLook {
    const look = new InkSearchResultLook();
    look.card = SearchResultTokens.card(c);
    look.edge = SearchResultTokens.cardEdge(c);
    look.kindIcon = SearchResultTokens.kindIcon(c);
    look.title = SearchResultTokens.title(c);
    look.meta = SearchResultTokens.meta(c);
    look.hit = SearchResultTokens.hit(c);
    look.place = SearchResultTokens.place(c);
    look.snippet = SearchResultTokens.snippet(c);
    look.matchFill = SearchResultTokens.matchFill(c);
    look.match = SearchResultTokens.match(c);
    look.play = SearchResultTokens.play(c);
    look.playIcon = SearchResultTokens.playIcon(c);
    return look;
  }
}

/** One hit inside a Search result: where (Page 48), the words before, the match, the words after. */
export class InkSearchHit {
  place: string = '';
  before: string = '';
  match: string = '';
  after: string = '';

  constructor(place: string, before: string, match: string, after: string) {
    this.place = place;
    this.before = before;
    this.match = match;
    this.after = after;
  }
}

/**
 * Search result (group 4, element 6): one item found by search: a card with its kind's icon, its
 * name, where it lives and each hit in a sunken box, the match on the accent container. HarmonyOS
 * ladder step: none, our own card with the button role. A tap on a hit opens it there (`onHit`).
 */
@Component
export struct InkSearchResult {
  @Prop icon: string = '';
  @Prop title: ResourceStr = '';
  @Prop meta: ResourceStr = '';
  @Prop hits: InkSearchHit[] = [];
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};
  onHit: (index: number) => void = () => {};

  build() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: this.icon.length > 0 ? this.icon : InkGlyphs.info, color: this.look().kindIcon, iconSize: 20 })
        Column() {
          Text(this.title)
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().title)
          if (inkIsSet(this.meta)) {
            Text(this.meta)
              .fontSize(TypeSize.footnote)
              .fontColor(this.look().meta)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .accessibilityGroup(true)
      .onClick(() => this.onOpen())
      ForEach(this.hits, (h: InkSearchHit, i: number) => {
        Column({ space: 2 }) {
          Text(h.place)
            .fontSize(TypeSize.caption)
            .fontColor(this.look().place)
          Text() {
            Span(h.before).fontColor(this.look().snippet)
            Span(h.match).fontColor(this.look().match).textBackgroundStyle({ color: this.look().matchFill,
              radius: 3 })
            Span(h.after).fontColor(this.look().snippet)
          }
          .fontSize(TypeSize.subhead)
          .maxLines(2)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(Spacing.s2)
        .backgroundColor(this.look().hit)
        .borderRadius(Radius.m)
        .accessibilityGroup(true)
        .onClick(() => this.onHit(i))
      }, (h: InkSearchHit, i: number) => `${i}`)
    }
    .width('100%')
    .padding(Spacing.s3)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().edge })
    .borderRadius(Radius.l)
    .id(this.controlId)
  }

  private look(): InkSearchResultLook {
    return InkSearchResultLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}
