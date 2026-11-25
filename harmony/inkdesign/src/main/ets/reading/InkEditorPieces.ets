// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { FontWeights, LineHeight, Radius, Spacing, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { InkOverlay } from '../containers/InkOverlay';
import { inkPanelShadow } from '../tools/InkToolPanels';
import { inkString } from '../InkText';
import { InkCheckedButton, InkSelectedButton, InkSelectedRow } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import {
  InkBacklinksLook,
  InkEditorBlocksLook,
  InkFormatBarLook,
  InkHighlightColorsLook,
  InkLinkSuggestionsLook,
  InkNoteInfoLook
} from './InkReadingLooks';

/** The kinds of callout in Editor blocks, each with its own icon so the color is never alone. */
export enum InkCalloutKind {
  NOTE = 'note',
  TIP = 'tip',
  WARNING = 'warning',
  DANGER = 'danger'
}

/** A callout's fill and icon color. Pure, for the tests. */
export class InkCalloutLook {
  fill: string = '';
  icon: string = '';
  text: string = '';

  static of(look: InkEditorBlocksLook, kind: InkCalloutKind): InkCalloutLook {
    const c = new InkCalloutLook();
    c.text = look.calloutText;
    if (kind === InkCalloutKind.TIP) {
      c.fill = look.tipFill;
      c.icon = look.tipIcon;
    } else if (kind === InkCalloutKind.WARNING) {
      c.fill = look.warningFill;
      c.icon = look.warningIcon;
    } else if (kind === InkCalloutKind.DANGER) {
      c.fill = look.dangerFill;
      c.icon = look.dangerIcon;
    } else {
      c.fill = look.noteFill;
      c.icon = look.noteIcon;
    }
    return c;
  }

  static glyph(kind: InkCalloutKind): string {
    if (kind === InkCalloutKind.WARNING) {
      return InkGlyphs.warning;
    }
    if (kind === InkCalloutKind.DANGER) {
      return InkGlyphs.danger;
    }
    return kind === InkCalloutKind.TIP ? InkGlyphs.lightbulb : InkGlyphs.info;
  }
}

/**
 * Editor blocks (group 6, element 1), a callout: its type's icon, title and text on the type's
 * fill. HarmonyOS ladder step: none, a builder span in the screen's RichEditor. The screen reader
 * reads the title with its type ("Warning, Check the units").
 */
@Component
export struct InkCallout {
  @Prop kind: InkCalloutKind = InkCalloutKind.NOTE;
  @Prop title: ResourceStr = '';
  @Prop text: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: InkCalloutLook.glyph(this.kind), color: this.look().icon, iconSize: 20 })
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().text)
        Text(this.text)
          .fontSize(TypeSize.body)
          .lineHeight(LineHeight.body)
          .fontColor(this.look().text)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.look().fill)
    .accessibilityGroup(true)
  }

  private look(): InkCalloutLook {
    return InkCalloutLook.of(InkEditorBlocksLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))),
      this.kind);
  }
}

/** Editor blocks, a quote: the bar at the leading edge and the quoted words. */
@Component
export struct InkQuote {
  @Prop text: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: Spacing.s3 }) {
      Column().width(3).alignSelf(ItemAlign.Stretch).borderRadius(Radius.full).backgroundColor(this.look().quoteBar)
      Text(this.text)
        .fontSize(TypeSize.body)
        .lineHeight(LineHeight.body)
        .fontStyle(FontStyle.Italic)
        .fontColor(this.look().quoteText)
        .layoutWeight(1)
    }
    .width('100%')
  }

  private look(): InkEditorBlocksLook {
    return InkEditorBlocksLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Editor blocks, a task: its box (filled with the check when done, the mark that it is done) and the
 * text, drawn through when done. The box is a 48 vp target and says "checkbox, checked".
 */
@Component
export struct InkTaskLine {
  @Prop text: ResourceStr = '';
  @Prop done: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: () => void = () => {};

  build() {
    Row({ space: Spacing.s1 }) {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Stack() {
          if (this.done) {
            InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 14 })
          }
        }
        .width(20)
        .height(20)
        .borderRadius(Radius.s - 2)
        .backgroundColor(this.done ? (this.available ? this.look().boxOn : this.look().checkDisabled) : '#00000000')
        .border({ width: 1.5, color: !this.available ? this.look().disabled : (this.done ? this.look().boxOn : this.look().box) })
      }
      .width(InkTheme.hitTarget(this.mode()))
      .height(InkTheme.hitTarget(this.mode()))
      .backgroundColor('#00000000')
      .enabled(this.available)
      .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.text))
      .attributeModifier(new InkCheckedButton(this.done))
      .id(this.controlId)
      .onClick(() => this.onToggle())
      Text(this.text)
        .fontSize(TypeSize.body)
        .fontColor(this.done ? this.look().doneText : this.look().body)
        .decoration({ type: this.done ? TextDecorationType.LineThrough : TextDecorationType.None })
        .layoutWeight(1)
        .accessibilityLevel('no')
    }
    .width('100%')
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkEditorBlocksLook {
    return InkEditorBlocksLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Editor blocks, a code block: the sunken box with the code in a monospaced face (long lines scroll
 * inside it), the language name, and Copy ("Copy code, button").
 */
@Component
export struct InkCodeBlock {
  @Prop code: string = '';
  @Prop language: string = '';
  @Prop copyLabel: ResourceStr = '';
  @Prop active: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onCopy: () => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      Row() {
        Text(this.language)
          .fontSize(TypeSize.caption)
          .fontColor(this.look().codeMeta)
          .layoutWeight(1)
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Text(this.copyLabel).fontSize(TypeSize.footnote).fontColor(this.look().copy)
        }
        .height(InkTheme.hitTarget(this.mode()))
        .backgroundColor('#00000000')
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .id(`${this.controlId}Copy`)
        .onClick(() => this.onCopy())
      }
      .width('100%')
      Scroll() {
        Text(this.code)
          .fontFamily('monospace')
          .fontSize(TypeSize.footnote)
          .fontColor(this.look().code)
          .textAlign(TextAlign.Start)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      // Code reads left to right in every language.
      .direction(Direction.Ltr)
    }
    .width('100%')
    .padding({ start: LengthMetrics.vp(Spacing.s3), end: LengthMetrics.vp(Spacing.s1), bottom: LengthMetrics.vp(Spacing.s3) })
    .borderRadius(Radius.m)
    .backgroundColor(this.look().codeFill)
    .border(this.active ? { width: 1.5, color: this.look().activeEdge } : { width: 0 })
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkEditorBlocksLook {
    return InkEditorBlocksLook.of(InkTheme.colors(this.mode()));
  }
}

/** Editor blocks, an embedded note: one box with its edge and title around the screen's `content`. */
@Component
export struct InkEmbedBox {
  @Prop title: ResourceStr = '';
  @Prop active: boolean = false;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam content: () => void = this.noContent;

  @Builder
  noContent() {
  }

  build() {
    Column({ space: Spacing.s2 }) {
      Text(this.title)
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().embedTitle)
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .border({ width: this.active ? 1.5 : 1, color: this.active ? this.look().activeEdge : this.look().embedEdge })
  }

  private look(): InkEditorBlocksLook {
    return InkEditorBlocksLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Format bar (group 6, element 2): the floating bar above the keyboard with its hairline, holding
 * the screen's tools (`content`: InkFormatTool and InkFormatSeparator). HarmonyOS ladder step: our
 * Row above the keyboard.
 */
@Component
export struct InkFormatBar {
  @Prop theme: string = '';
  @Prop controlId: string = '';
  /** Floating over the text (iPad style, and HarmonyOS above the keyboard): lifted by a shadow. */
  @Prop floating: boolean = false;
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam content: () => void = this.noContent;

  @Builder
  noContent() {
  }

  build() {
    Scroll() {
      Row({ space: 2 }) {
        this.content()
      }
      .padding({ left: Spacing.s1, right: Spacing.s1 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .borderRadius(Radius.l)
    .backgroundColor(this.look().bar)
    .border({ width: 1, color: this.look().edge })
    .shadow(inkPanelShadow(!this.floating || InkTheme.isEink(this.mode()), 18))
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkFormatBarLook {
    return InkFormatBarLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * A Format bar tool: a style that is on or off (Bold: `on` true or false, read as "Bold, selected")
 * or an insert (`on` undefined: Heading, Link). Its icon (a path) or `letter` (H, Aa); `label`
 * under it in the Simple bar. The style that is on has its fill and edge.
 */
@Component
export struct InkFormatTool {
  @Prop icon: string = '';
  @Prop letter: string = '';
  @Prop label: ResourceStr = '';
  @Prop showLabel: boolean = false;
  @Prop on: boolean | undefined = undefined;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  /** A letter drawn as its style looks (B bold, I italic, the link in the code face): '' is the app's face. */
  @Prop letterFont: string = '';
  @Prop letterWeight: number = FontWeights.headline;
  @Prop letterItalic: boolean = false;
  /** The letter struck through (Strikethrough's S). */
  @Prop letterStrike: boolean = false;
  /** A tool that opens a menu (Callout, More formatting): the menu's items, opened on the tool. */
  @Prop hasMenu: boolean = false;
  @BuilderParam menu: () => void = this.noMenu;
  @State menuShown: boolean = false;
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  @Builder
  noMenu() {
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Column({ space: 2 }) {
        if (this.letter.length > 0) {
          Text(this.letter)
            .fontSize(TypeSize.headline)
            .fontWeight(this.letterWeight)
            .fontStyle(this.letterItalic ? FontStyle.Italic : FontStyle.Normal)
            .decoration({ type: this.letterStrike ? TextDecorationType.LineThrough : TextDecorationType.None })
            .fontFamily(this.letterFont.length > 0 ? this.letterFont : 'HarmonyOS Sans')
            .fontColor(this.toolColor())
        } else {
          InkIcon({ path: this.icon, color: this.toolColor(), iconSize: 20 })
        }
        if (this.showLabel) {
          Text(this.label).fontSize(TypeSize.caption).fontColor(this.available ? this.look().label : this.look().disabled)
        }
      }
    }
    .constraintSize({ minWidth: InkTheme.hitTarget(this.mode()) })
    .height(InkTheme.hitTarget(this.mode()) + (this.showLabel ? Spacing.s3 : 0))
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
      } else {
        this.onTap();
      }
    })
  }

  private toolColor(): string {
    if (!this.available) {
      return this.look().disabled;
    }
    return this.on === true ? this.look().onTool : this.look().tool;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkFormatBarLook {
    return InkFormatBarLook.of(InkTheme.colors(this.mode()));
  }
}

/** The thin line between groups of Format bar tools. */
@Component
export struct InkFormatSeparator {
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column()
      .width(1)
      .height(24)
      .margin({ left: Spacing.s1, right: Spacing.s1 })
      .backgroundColor(InkFormatBarLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode))).separator)
      .accessibilityLevel('no')
  }
}

/** A suggestion's name split where the typed letters match: before, the match, after. Pure, for the tests. */
export class InkMatch {
  before: string = '';
  match: string = '';
  after: string = '';

  /** The first place `typed` appears in `name`, ignoring case; no match leaves it all in `before`. */
  static of(name: string, typed: string): InkMatch {
    const m = new InkMatch();
    const at = typed.length > 0 ? name.toLocaleLowerCase().indexOf(typed.toLocaleLowerCase()) : -1;
    if (at < 0) {
      m.before = name;
      return m;
    }
    m.before = name.substring(0, at);
    m.match = name.substring(at, at + typed.length);
    m.after = name.substring(at + typed.length);
    return m;
  }
}

/**
 * Link suggestions (group 6, element 3), one row: what it links to (icon), the name with the typed
 * letters bold in accent, and the folder. The ready row (Return takes it) has its fill and edge;
 * `create` is the last row ("Create note Pendulum"). HarmonyOS ladder step: the rows of the
 * screen's list in a bindPopup at the caret. The screen reader says "Pendulum, Physics, selected".
 */
@Component
export struct InkSuggestionRow {
  @Prop icon: string = '';
  @Prop name: string = '';
  @Prop typed: string = '';
  @Prop folder: string = '';
  @Prop ready: boolean = false;
  @Prop create: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: this.create ? InkGlyphs.plus : this.icon,
        color: this.ready ? this.look().readyText : (this.create ? this.look().create : this.look().icon), iconSize: 20 })
      Column({ space: 2 }) {
        Text() {
          Span(InkMatch.of(this.name, this.typed).before)
          Span(InkMatch.of(this.name, this.typed).match)
            .fontWeight(FontWeights.headline)
            .fontColor(this.ready ? this.look().readyText : this.look().match)
          Span(InkMatch.of(this.name, this.typed).after)
        }
        .fontSize(TypeSize.body)
        .fontColor(this.ready ? this.look().readyText : (this.create ? this.look().create : this.look().nameColor))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.folder.length > 0) {
          Text(this.folder)
            .fontSize(TypeSize.caption)
            .fontColor(this.ready ? this.look().readyText : this.look().folder)
            .maxLines(1)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .borderRadius(Radius.m)
    .backgroundColor(this.ready ? this.look().readyFill : '#00000000')
    .border(this.ready ? { width: 1.5, color: this.look().readyEdge } : { width: 0 })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(this.folder.length > 0 ? `${this.name}, ${this.folder}` : this.name)
    .attributeModifier(new InkSelectedRow(this.ready))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkLinkSuggestionsLook {
    return InkLinkSuggestionsLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Backlinks (group 6, element 4), one mention card: what links here (icon and title) and the
 * sentence around it with the link bold on its fill, or an unlinked word bold with a dotted
 * underline and Link. HarmonyOS ladder step: own-control, a Column read as one button: "Lab 5:
 * damping, We repeat the method from Pendulum …".
 */
@Component
export struct InkBacklinkCard {
  @Prop icon: string = '';
  @Prop title: ResourceStr = '';
  @Prop before: string = '';
  @Prop link: string = '';
  @Prop after: string = '';
  /** A mention that isn't a link yet: the word dotted, and Link (`linkLabel`). */
  @Prop unlinked: boolean = false;
  @Prop linkLabel: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onOpen: () => void = () => {};
  onLink: () => void = () => {};

  build() {
    Column({ space: Spacing.s1 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: this.icon, color: this.look().icon, iconSize: 18 })
        Text(this.title)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().note)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.unlinked) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text(this.linkLabel).fontSize(TypeSize.footnote).fontColor(this.available ? this.look().action : this.look().disabled)
          }
          .height(InkTheme.hitTarget(this.mode()))
          .backgroundColor('#00000000')
          .enabled(this.available)
          .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
          .id(`${this.controlId}Link`)
          .onClick(() => this.onLink())
        }
      }
      .width('100%')
      Text() {
        Span(this.before)
        Span(this.link)
          .fontWeight(FontWeights.headline)
          .fontColor(this.unlinked ? this.look().word : this.look().mark)
          .textBackgroundStyle({ color: this.unlinked ? '#00000000' : this.look().markFill, radius: 3 })
          .decoration({ type: this.unlinked ? TextDecorationType.Underline : TextDecorationType.None,
            color: this.look().wordLine, style: TextDecorationStyle.DOTTED })
        Span(this.after)
      }
      .fontSize(TypeSize.footnote)
      .lineHeight(LineHeight.footnote)
      .fontColor(this.look().snippet)
      .maxLines(3)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.look().card)
    .border({ width: 1, color: this.look().cardEdge })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(`${inkString(this.getUIContext().getHostContext(), this.title)}, ${this.before}${this.link}${this.after}`)
    .id(this.controlId)
    .onClick(() => this.onOpen())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkBacklinksLook {
    return InkBacklinksLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Note info (group 6, element 5), one property: its type icon, its name and its value as text, a
 * link, tags (`tags`) or a checkbox (`box` true or false). HarmonyOS ladder step: own-style, a row
 * in the screen's List. The screen reader says "Tags, physics, lab" or "Done, checkbox, checked".
 */
@Component
export struct InkNoteInfoRow {
  @Prop icon: string = '';
  @Prop keyName: ResourceStr = '';
  @Prop value: string = '';
  @Prop tags: string[] = [];
  @Prop box: boolean | undefined = undefined;
  @Prop isLink: boolean = false;
  @Prop divider: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Column() {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: this.icon, color: this.look().keyIcon, iconSize: 18 })
        Text(this.keyName)
          .fontSize(TypeSize.subhead)
          .fontColor(this.look().key)
          .constraintSize({ minWidth: 96, maxWidth: 140 })
        if (this.box !== undefined) {
          Stack() {
            if (this.box) {
              InkIcon({ path: InkGlyphs.check, color: this.look().check, iconSize: 14 })
            }
          }
          .width(20)
          .height(20)
          .borderRadius(Radius.s - 2)
          .backgroundColor(this.box ? this.look().boxOn : '#00000000')
          .border({ width: 1.5, color: this.box ? this.look().boxOn : this.look().box })
        } else if (this.tags.length > 0) {
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(4), cross: LengthMetrics.vp(4) } }) {
            ForEach(this.tags, (tag: string) => {
              Text(tag)
                .fontSize(TypeSize.footnote)
                .fontColor(this.look().value)
                .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
                .borderRadius(Radius.full)
                .border({ width: 1, color: this.look().tagEdge })
            }, (tag: string) => tag)
          }
          .layoutWeight(1)
        } else {
          Text(this.value)
            .fontSize(TypeSize.subhead)
            .fontColor(this.isLink ? this.look().link : this.look().value)
            .decoration({ type: this.isLink ? TextDecorationType.Underline : TextDecorationType.None })
            .layoutWeight(1)
        }
      }
      .width('100%')
      .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      if (this.divider) {
        Divider().color(this.look().divider).margin({ start: LengthMetrics.vp(Spacing.s3) })
      }
    }
    .width('100%')
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(this.spoken())
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private spoken(): string {
    const key = inkString(this.getUIContext().getHostContext(), this.keyName);
    if (this.box !== undefined) {
      return key;
    }
    return this.tags.length > 0 ? `${key}, ${this.tags.join(', ')}` : `${key}, ${this.value}`;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkNoteInfoLook {
    return InkNoteInfoLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Highlight colors (group 6, element 11), one row: the stored highlight color as a swatch with its
 * edge, its name, and the check on the current color (the selection mark). The whole row is the
 * target; the screen reader says "Yellow, selected".
 */
@Component
export struct InkHighlightColorRow {
  @Prop color: string = '#FFE45C';
  @Prop name: ResourceStr = '';
  @Prop chosen: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: Spacing.s3 }) {
        Column()
          .width(24)
          .height(24)
          .borderRadius(Radius.s)
          .backgroundColor(this.color)
          .border({ width: 1, color: this.available ? this.look().edge : this.look().disabled })
        Text(this.name)
          .fontSize(TypeSize.body)
          .fontColor(this.available ? this.look().nameColor : this.look().disabled)
          .layoutWeight(1)
        if (this.chosen) {
          InkIcon({ path: InkGlyphs.check, color: this.available ? this.look().check : this.look().disabled, iconSize: 20 })
        }
      }
      .width('100%')
      .padding({ left: Spacing.s3, right: Spacing.s3 })
    }
    .width('100%')
    .height(InkTheme.hitTarget(this.mode()))
    .borderRadius(Radius.m)
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.name))
    .attributeModifier(new InkSelectedButton(this.chosen))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkHighlightColorsLook {
    return InkHighlightColorsLook.of(InkTheme.colors(this.mode()));
  }
}
