// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { FontWeights, Radius, Spacing, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkSelectedButton, InkSelectedColumn, InkSelectedRow } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import {
  InkAddPageOptionsLook,
  InkLayersPanelLook,
  InkLockBadgeLook,
  InkOutlineLook,
  InkPageStripLook,
  InkPageThumbnailLook,
  InkZoomWindowLook
} from './InkToolLooks';
import { InkPanelIconButton, InkToolPanelKind } from './InkToolPanels';
import { InkOverlay } from '../containers/InkOverlay';

/**
 * Layers panel (group 5, element 12), one layer: the drag handle, the name, its eye and lock, and
 * ⋯ for the layer menu (the screen binds it). The current layer has the accent container fill and
 * its 1.5 vp edge; a hidden layer's name is muted with the eye crossed out. HarmonyOS ladder step:
 * own-style, the content of a ListItem in the screen's List (editMode drag). The screen reader
 * says "Ink, selected, layer 2 of 4" (`spoken`); the eye says "Show, on".
 */
@Component
export struct InkLayerRow {
  @Prop name: ResourceStr = '';
  @Prop spoken: ResourceStr = '';
  @Prop current: boolean = false;
  @Prop shown: boolean = true;
  @Prop locked: boolean = false;
  @Prop showLabel: ResourceStr = '';
  @Prop lockLabel: ResourceStr = '';
  @Prop moreLabel: ResourceStr = '';
  @Prop lifted: boolean = false;
  /** A line under the name ("Hidden on this page", "50 %"). */
  @Prop meta: ResourceStr = '';
  /** Shown in the notebook but hidden on this page: the eye stays open, muted. */
  @Prop dimEye: boolean = false;
  @Prop hasMenu: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State menuShown: boolean = false;
  /** The layer menu (Rename, Duplicate, Merge down, Hide on this page, Delete layer last). */
  @BuilderParam menu: () => void = this.noMenu;
  onChoose: () => void = () => {};
  onShow: (shown: boolean) => void = () => {};
  onLock: (locked: boolean) => void = () => {};
  onMore: () => void = () => {};

  @Builder
  noMenu() {
  }

  build() {
    Row({ space: Spacing.s1 }) {
      InkIcon({ path: InkGlyphs.grip, color: this.iconColor(), iconSize: 20 })
        .accessibilityLevel('no')
      Column() {
        Text(this.name)
          .fontSize(TypeSize.body)
          .fontWeight(this.current ? FontWeights.headline : FontWeights.body)
          .fontColor(this.current ? this.look().selectedText : (this.shown ? this.look().text : this.look().muted))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (typeof this.meta !== 'string' || this.meta.length > 0) {
          Text(this.meta)
            .fontSize(TypeSize.caption)
            .fontColor(this.current ? this.look().selectedText : this.look().muted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .accessibilityGroup(true)
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.words()))
      .onClick(() => this.onChoose())
      this.toggle(this.shown ? InkGlyphs.eye : InkGlyphs.eyeOff, this.showLabel, this.shown, 'Show',
        () => this.onShow(!this.shown), this.dimEye || !this.shown)
      this.toggle(this.locked ? InkGlyphs.lock : InkGlyphs.unlock, this.lockLabel, this.locked, 'Lock',
        () => this.onLock(!this.locked), !this.locked)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: InkGlyphs.more, color: this.iconColor(), iconSize: 20 })
      }
      .width(InkTheme.hitTarget(this.mode()))
      .height(InkTheme.hitTarget(this.mode()))
      .backgroundColor('#00000000')
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.moreLabel))
      .id(`${this.controlId}More`)
      .bindMenu(this.menuShown, this.menu, InkOverlay.menu({
        onDisappear: () => {
          this.menuShown = false;
        }
      }))
      .onClick(() => {
        if (this.hasMenu) {
          this.menuShown = true;
        }
        this.onMore();
      })
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .padding({ start: LengthMetrics.vp(Spacing.s2) })
    .borderRadius(Radius.m)
    .backgroundColor(this.current ? this.look().selected : (this.lifted ? this.look().lift : '#00000000'))
    .border(this.current ? { width: 1.5, color: this.look().selectedEdge } :
      (this.lifted ? { width: 1, color: this.look().liftEdge } : { width: 0 }))
    .attributeModifier(new InkSelectedRow(this.current))
    .id(this.controlId)
  }

  @Builder
  toggle(icon: string, label: ResourceStr, on: boolean, id: string, tap: () => void, muted: boolean) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: icon, color: muted && !this.current ? this.look().muted : this.iconColor(), iconSize: 20 })
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .accessibilityText(inkString(this.getUIContext().getHostContext(), label))
    .attributeModifier(new InkSelectedButton(on))
    .id(`${this.controlId}${id}`)
    .onClick(tap)
  }

  private words(): ResourceStr {
    return typeof this.spoken === 'string' && this.spoken.length === 0 ? this.name : this.spoken;
  }

  private iconColor(): string {
    return this.current ? this.look().selectedText : this.look().icon;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkLayersPanelLook {
    return InkLayersPanelLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Add page options (group 5, element 20), one paper color: a round swatch in the stored paper
 * color with its 1 vp edge, and the accent ring with a 2 vp gap around the chosen one. The screen
 * reader says "Dark, selected". The sheet's size, orientation, switch and Add page are the group 1
 * Segmented control, Switch row and Button.
 */
@Component
export struct InkPaperSwatch {
  @Prop paper: string = '#FFFFFF';
  @Prop label: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onChoose: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack() {
        if (this.selected) {
          Circle({ width: 40, height: 40 }).fill('#00000000').stroke(this.look().ring).strokeWidth(2)
        }
        Circle({ width: 32, height: 32 }).fill(this.paper).stroke(this.look().edge).strokeWidth(1)
      }
    }
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .backgroundColor('#00000000')
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedButton(this.selected))
    .id(this.controlId)
    .onClick(() => this.onChoose())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkAddPageOptionsLook {
    return InkAddPageOptionsLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Lock badge (group 5, element 28): the lock and "Locked" on a small capsule that carries its own
 * contrast (it sits on any cover color). Not focusable on its own: the item around it says
 * "Journal, locked".
 */
@Component
export struct InkLockBadge {
  @Prop word: ResourceStr = $r('app.string.ink_locked');
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Row({ space: 4 }) {
      InkIcon({ path: InkGlyphs.lock, color: this.look().icon, iconSize: TypeSize.caption * 1.2 })
      Text(this.word)
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.headline)
        .fontColor(this.look().word)
    }
    .padding({ left: Spacing.s2, right: Spacing.s2, top: 2, bottom: 2 })
    .borderRadius(Radius.full)
    .backgroundColor(this.look().plate)
    .accessibilityLevel('no')
  }

  private look(): InkLockBadgeLook {
    return InkLockBadgeLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}

/**
 * Page thumbnail (group 5, element 19), and a page in the Page strip (element 18) with `strip`: the
 * page the screen draws (`page`, its paper, lines and ink) on its 1 vp edge, its number under it,
 * the ring around the page you are on (3 vp; 2.5 vp with a 2 vp gap in the strip) with the number
 * in accent, the bookmark ribbon or the notes dot, Find's match count, and the check while choosing
 * pages. The screen reader says "Page 47, current page, bookmarked" (`spoken`).
 */
@Component
export struct InkPageThumb {
  @Prop pageNumber: string = '';
  @Prop spoken: ResourceStr = '';
  @Prop current: boolean = false;
  @Prop bookmarked: boolean = false;
  @Prop notes: boolean = false;
  @Prop matches: number = 0;
  /** Choosing pages in the overview: undefined when not choosing. */
  @Prop chosen: boolean | undefined = undefined;
  @Prop strip: boolean = false;
  @Prop pageWidth: number = 72;
  @Prop pageHeight: number = 96;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam page: () => void = this.blankPage;
  onTap: () => void = () => {};

  @Builder
  blankPage() {
  }

  build() {
    Column({ space: Spacing.s1 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          this.page()
        }
        .width(this.pageWidth)
        .height(this.pageHeight)
        .clip(true)
        .backgroundColor(this.thumb().page)
        .border({ width: 1, color: this.strip ? this.stripLook().pageEdge : this.thumb().edge })
        .outline(this.current || this.chosen === true ?
          { width: this.strip ? 2.5 : 3, color: this.thumb().ring, radius: 4 } : { width: 0 })
        if (this.bookmarked) {
          Path()
            .commands('M 0 0 L 24 0 L 24 36 L 12 26 L 0 36 Z')
            .fill(this.strip ? this.stripLook().mark : '#D62828')
            .width(10)
            .height(16)
            .margin({ end: LengthMetrics.vp(6) })
        } else if (this.notes) {
          Circle({ width: 8, height: 8 }).fill(this.stripLook().mark).margin(6)
        }
        if (this.matches > 0) {
          Text(`${this.matches}`)
            .fontSize(TypeSize.caption)
            .fontColor(this.stripLook().badgeLabel)
            .backgroundColor(this.stripLook().badge)
            .borderRadius(Radius.full)
            .padding({ left: 5, right: 5 })
            .margin(4)
        }
        if (this.chosen !== undefined) {
          Stack() {
            if (this.chosen) {
              InkIcon({ path: InkGlyphs.check, color: this.thumb().check, iconSize: 14 })
            }
          }
          .width(22)
          .height(22)
          .borderRadius(Radius.full)
          .backgroundColor(this.chosen ? this.thumb().checkFill : this.thumb().page)
          .border({ width: 1.5, color: this.chosen ? this.thumb().checkFill : this.thumb().edge })
          .margin(4)
        }
      }
      Text(this.pageNumber)
        .fontSize(TypeSize.caption)
        .fontWeight(this.current ? FontWeights.headline : FontWeights.caption)
        .fontColor(this.current ? this.thumb().numberCurrent : this.thumb().number)
    }
    .padding(Spacing.s1)
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.words()))
    .attributeModifier(new InkSelectedColumn(this.chosen !== undefined ? this.chosen : this.current))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private words(): ResourceStr {
    return typeof this.spoken === 'string' && this.spoken.length === 0 ? this.pageNumber : this.spoken;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private thumb(): InkPageThumbnailLook {
    return InkPageThumbnailLook.of(InkTheme.colors(this.mode()));
  }

  private stripLook(): InkPageStripLook {
    return InkPageStripLook.of(InkTheme.colors(this.mode()));
  }
}

/** The Page strip's last tile: a sunken page with its 1 vp edge and a plus (Add page); off in a read-only library. */
@Component
export struct InkAddPageTile {
  @Prop label: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop pageWidth: number = 72;
  @Prop pageHeight: number = 96;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      InkIcon({ path: InkGlyphs.plus, color: this.available ? this.look().addIcon : this.look().disabled })
    }
    .width(this.pageWidth)
    .height(this.pageHeight)
    .borderRadius(Radius.s)
    .backgroundColor(this.look().add)
    .border({ width: 1, color: this.available ? this.look().addEdge : this.look().disabled })
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPageStripLook {
    return InkPageStripLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Outline (group 5, element 21), one heading: level 1 in semibold with its disclosure when it has
 * headings under it, level 2 indented beside the thin indent line; the page (p. 47) or reading time
 * at the end. The heading you are in has the tinted fill and its 1.5 vp edge. HarmonyOS ladder
 * step: own-style, a row in the screen's List with a ListItemGroup per level 1 heading. The screen
 * reader says "Lab 3: springs, page 41, collapsed" (`spoken`).
 */
@Component
export struct InkOutlineRow {
  @Prop words: ResourceStr = '';
  @Prop page: string = '';
  @Prop spoken: ResourceStr = '';
  @Prop level: number = 1;
  /** A level 1 heading with headings under it: true open, false closed; undefined for none. */
  @Prop open: boolean | undefined = undefined;
  @Prop current: boolean = false;
  /** A heading on a deleted page: muted and drawn through, and it opens nothing. */
  @Prop struck: boolean = false;
  @Prop hasMenu: boolean = false;
  @Prop moreLabel: ResourceStr = '';
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @State menuShown: boolean = false;
  /** The heading's menu (Rename, Indent, Outdent, Move up, Move down, Delete). */
  @BuilderParam menu: () => void = this.noMenu;
  onTap: () => void = () => {};
  onToggle: () => void = () => {};

  @Builder
  noMenu() {
  }

  build() {
    Row({ space: Spacing.s2 }) {
      if (this.level > 1) {
        Column()
          .width(1)
          .height(InkTheme.hitTarget(this.mode()) - Spacing.s2)
          .backgroundColor(this.look().indent)
          .margin({ start: LengthMetrics.vp(Spacing.s4 + (this.level - 2) * Spacing.s4) })
      }
      if (this.open !== undefined) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: InkGlyphs.chevron, color: this.look().disclosure, iconSize: 16, directional: !this.open })
            .rotate({ angle: this.open ? 90 : 0 })
        }
        .width(32)
        .height(32)
        .responseRegion({ x: -8, y: -8, width: 48, height: 48 })
        .backgroundColor('#00000000')
        .accessibilityLevel('no')
        .onClick(() => this.onToggle())
      }
      Text(this.words)
        .fontSize(this.level === 1 ? TypeSize.body : TypeSize.subhead)
        .fontWeight(this.level === 1 ? FontWeights.headline : FontWeights.body)
        .fontColor(this.struck ? this.look().disabled : (this.current ? this.look().currentText : this.look().heading))
        .decoration({ type: this.struck ? TextDecorationType.LineThrough : TextDecorationType.None })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (this.page.length > 0) {
        Text(this.page)
          .fontSize(TypeSize.footnote)
          .fontColor(this.current ? this.look().currentText : this.look().page)
      }
      if (this.hasMenu) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: InkGlyphs.more, color: this.look().disclosure, iconSize: 20 })
        }
        .width(36)
        .height(36)
        .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
        .backgroundColor('#00000000')
        .accessibilityText(inkString(this.getUIContext().getHostContext(), this.moreLabel))
        .id(`${this.controlId}More`)
        .bindMenu(this.menuShown, this.menu, InkOverlay.menu({
          onDisappear: () => {
            this.menuShown = false;
          }
        }))
        .onClick(() => {
          this.menuShown = true;
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: InkTheme.hitTarget(this.mode()) })
    .padding({ start: LengthMetrics.vp(Spacing.s2), end: LengthMetrics.vp(Spacing.s3) })
    .borderRadius(Radius.m)
    .backgroundColor(this.current ? this.look().currentFill : '#00000000')
    .border(this.current ? { width: 1.5, color: this.look().currentEdge } : { width: 0 })
    .focusable(true)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    // With a menu the row isn't one item, so the screen reader reaches ⋯ too.
    .accessibilityGroup(!this.hasMenu)
    .accessibilityText(inkString(this.getUIContext().getHostContext(),
      typeof this.spoken === 'string' && this.spoken.length === 0 ? this.words : this.spoken))
    .attributeModifier(new InkSelectedRow(this.current))
    .id(this.controlId)
    .onClick(() => {
      if (!this.struck) {
        this.onTap();
      }
    })
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkOutlineLook {
    return InkOutlineLook.of(InkTheme.colors(this.mode()));
  }
}

/**
 * Zoom window (group 5, element 15): the panel docked at the bottom with the
 * large writing area in the page color (the screen's second Canvas as `area`, with its writing line)
 * and Move back, New line and Close. The dashed box on the page is the canvas's (InkZoomWindowLook.box
 * on its halo). The screen reader says "Zoom window, writing area".
 */
@Component
export struct InkZoomWindow {
  @Prop areaLabel: ResourceStr = $r('app.string.ink_zoom_area');
  @Prop backLabel: ResourceStr = '';
  @Prop newLineLabel: ResourceStr = '';
  @Prop closeLabel: ResourceStr = $r('app.string.ink_close');
  @Prop canGoBack: boolean = true;
  @Prop areaHeight: number = 180;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam area: () => void = this.noArea;
  onBack: () => void = () => {};
  onNewLine: () => void = () => {};
  onClose: () => void = () => {};

  @Builder
  noArea() {
  }

  build() {
    Column({ space: Spacing.s2 }) {
      Stack({ alignContent: Alignment.Bottom }) {
        this.area()
        // The writing line.
        Column()
          .width('100%')
          .height(1)
          .backgroundColor(this.look().line)
          .margin({ bottom: this.areaHeight / 4 })
          .accessibilityLevel('no')
      }
      .width('100%')
      .height(this.areaHeight)
      .clip(true)
      .borderRadius(Radius.m)
      .backgroundColor(this.look().area)
      .border({ width: 1, color: this.look().areaEdge })
      .accessibilityText(inkString(this.getUIContext().getHostContext(), this.areaLabel))
      Row() {
        InkPanelIconButton({ kind: InkToolPanelKind.ZOOM_WINDOW, icon: InkGlyphs.back, label: this.backLabel,
          available: this.canGoBack, directional: true, theme: this.theme, controlId: `${this.controlId}Back`,
          onTap: () => this.onBack() })
        InkPanelIconButton({ kind: InkToolPanelKind.ZOOM_WINDOW, icon: InkGlyphs.newLine, label: this.newLineLabel,
          directional: true, theme: this.theme, controlId: `${this.controlId}NewLine`, onTap: () => this.onNewLine() })
        Blank()
        InkPanelIconButton({ kind: InkToolPanelKind.ZOOM_WINDOW, icon: InkGlyphs.close, label: this.closeLabel,
          theme: this.theme, controlId: `${this.controlId}Close`, onTap: () => this.onClose() })
      }
      .width('100%')
    }
    .width('100%')
    .padding(Spacing.s3)
    .backgroundColor(this.look().panel)
    .border({ width: { top: 1 }, color: { top: this.look().edge } })
    .id(this.controlId)
  }

  private look(): InkZoomWindowLook {
    return InkZoomWindowLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}
