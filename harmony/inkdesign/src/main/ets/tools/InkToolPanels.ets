// SPDX-License-Identifier: GPL-3.0-or-later

import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkCheckedButton, InkSelectedButton } from '../InkA11y';
import { InkGlyphs } from '../feedback/InkGlyphs';
import {
  InkColorPickerLook,
  InkQuickPaletteLook,
  InkShapePickerLook,
  InkStickerPickerLook,
  InkToolOptionsPanelLook,
  InkZoomWindowLook
} from './InkToolLooks';

/** A panel's shadow: none in e-ink (or inside a card that draws its own). */
export function inkPanelShadow(none: boolean, radius: number): ShadowOptions {
  if (none) {
    return { radius: 0 };
  }
  return { radius: radius, color: '#29000000', offsetY: radius / 4 };
}

/** Which group 5 panel a shared part belongs to, so it takes that element's tokens. */
export enum InkToolPanelKind {
  COLOR_PICKER = 'color-picker',
  TOOL_OPTIONS = 'tool-options-panel',
  SHAPE_PICKER = 'shape-picker',
  STICKER_PICKER = 'sticker-picker',
  ZOOM_WINDOW = 'zoom-window'
}

/** The colors a panel's shared parts take from their element. Pure, for the tests. */
export class InkPanelLook {
  fill: string = '';
  edge: string = '';
  title: string = '';
  label: string = '';
  icon: string = '';
  track: string = '';
  thumb: string = '';
  thumbEdge: string = '';
  choice: string = '';
  chosen: string = '';
  onFill: string = '';
  onEdge: string = '';
  onIcon: string = '';
  disabled: string = '';

  static of(c: ThemeColors, kind: InkToolPanelKind): InkPanelLook {
    const look = new InkPanelLook();
    if (kind === InkToolPanelKind.COLOR_PICKER) {
      const p = InkColorPickerLook.of(c);
      look.fill = p.panel;
      look.edge = p.edge;
      look.title = p.title;
      look.label = p.label;
      look.icon = p.icon;
      look.track = p.track;
      look.thumb = p.thumb;
      look.thumbEdge = p.tabEdge;
      look.choice = p.label;
      look.chosen = p.title;
      look.onFill = p.onFill;
      look.onEdge = p.onEdge;
      look.onIcon = p.onIcon;
      look.disabled = p.disabled;
    } else if (kind === InkToolPanelKind.SHAPE_PICKER) {
      const p = InkShapePickerLook.of(c);
      look.fill = p.panel;
      look.edge = p.edge;
      look.title = p.icon;
      look.label = p.label;
      look.icon = p.icon;
      look.track = p.hover;
      look.thumb = p.panel;
      look.thumbEdge = p.optionEdge;
      look.choice = p.icon;
      look.chosen = p.icon;
      look.onFill = p.selected;
      look.onEdge = p.selectedEdge;
      look.onIcon = p.selectedIcon;
      look.disabled = p.disabled;
    } else if (kind === InkToolPanelKind.STICKER_PICKER) {
      const p = InkStickerPickerLook.of(c);
      look.fill = p.tile;
      look.edge = p.tileEdge;
      look.title = p.tabLabel;
      look.label = p.tab;
      look.icon = p.tabLabel;
      look.track = p.track;
      look.thumb = p.tabFill;
      look.thumbEdge = p.tabEdge;
      look.choice = p.tab;
      look.chosen = p.tabLabel;
      look.onFill = p.tile;
      look.onEdge = p.frame;
      look.onIcon = p.tabLabel;
      look.disabled = p.disabled;
    } else if (kind === InkToolPanelKind.ZOOM_WINDOW) {
      const p = InkZoomWindowLook.of(c);
      look.fill = p.panel;
      look.edge = p.edge;
      look.title = p.icon;
      look.label = p.icon;
      look.icon = p.icon;
      look.track = p.hover;
      look.thumb = p.panel;
      look.thumbEdge = p.areaEdge;
      look.choice = p.icon;
      look.chosen = p.icon;
      look.onFill = p.hover;
      look.onEdge = p.areaEdge;
      look.onIcon = p.icon;
      look.disabled = p.disabled;
    } else {
      const p = InkToolOptionsPanelLook.of(c);
      look.fill = p.fill;
      look.edge = p.edge;
      look.title = p.title;
      look.label = p.label;
      look.icon = p.text;
      look.track = p.track;
      look.thumb = p.thumb;
      look.thumbEdge = p.choiceEdge;
      look.choice = p.label;
      look.chosen = p.text;
      look.onFill = p.track;
      look.onEdge = p.chosen;
      look.onIcon = p.check;
      look.disabled = p.disabled;
    }
    return look;
  }
}

/**
 * The card a group 5 panel sits on (Color picker, Tool options panel, Shape picker): its fill, 1 vp
 * edge and shadow (none in e-ink), the title and, when `closeLabel` is set, Close. HarmonyOS ladder
 * step: the content of the screen's bindPopup above the tray (popupColor InkPanelLook.fill) or its
 * bindSheet on phones; this draws what is inside.
 */
@Component
export struct InkToolPanel {
  @Prop kind: InkToolPanelKind = InkToolPanelKind.TOOL_OPTIONS;
  @Prop title: ResourceStr = '';
  @Prop closeLabel: ResourceStr = '';
  /** Inside a popup or sheet that draws its own card: no fill, edge or shadow here. */
  @Prop bare: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam content: () => void = this.noContent;
  onClose: () => void = () => {};

  @Builder
  noContent() {
  }

  build() {
    Column({ space: Spacing.s3 }) {
      if (typeof this.title !== 'string' || this.title.length > 0 || this.closeLabel !== '') {
        Row() {
          Text(this.title)
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.look().title)
            .layoutWeight(1)
          if (typeof this.closeLabel !== 'string' || this.closeLabel.length > 0) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              InkIcon({ path: InkGlyphs.close, color: this.look().icon, iconSize: 18 })
            }
            .width(InkTheme.hitTarget(this.mode()))
            .height(InkTheme.hitTarget(this.mode()))
            .backgroundColor('#00000000')
            .accessibilityText(inkString(this.getUIContext().getHostContext(), this.closeLabel))
            .id(`${this.controlId}Close`)
            .onClick(() => this.onClose())
          }
        }
        .width('100%')
      }
      this.content()
    }
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.bare ? '#00000000' : this.look().fill)
    .border(this.bare ? { width: 0 } : { width: 1, color: this.look().edge })
    .shadow(inkPanelShadow(this.bare || InkTheme.isEink(this.mode()), 16))
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPanelLook {
    return InkPanelLook.of(InkTheme.colors(this.mode()), this.kind);
  }
}

/**
 * Two to four choices on a sunken track with the chosen one on a raised thumb and its 1 vp edge
 * (the selection mark): the Color picker's Palette, Spectrum and Sliders, the Tool options panel's
 * Whole stroke and Part, the Sticker picker's groups. Each choice is a button that says selected.
 * `dots` draws the eraser's sizes as dots instead of words (small, medium, large).
 */
@Component
export struct InkPanelChoice {
  @Prop kind: InkToolPanelKind = InkToolPanelKind.TOOL_OPTIONS;
  @Prop labels: ResourceStr[] = [];
  @Prop selected: number = 0;
  @Prop dots: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onSelect: (index: number) => void = () => {};

  build() {
    Row({ space: 2 }) {
      ForEach(this.labels, (label: ResourceStr, i: number) => {
        Button({ type: ButtonType.Capsule, stateEffect: true }) {
          if (this.dots) {
            Circle({ width: 6 + 4 * i, height: 6 + 4 * i })
              .fill(this.available ? this.look().chosen : this.look().disabled)
          } else {
            Text(label)
              .fontSize(TypeSize.footnote)
              .fontWeight(i === this.selected ? FontWeights.headline : FontWeights.body)
              .fontColor(!this.available ? this.look().disabled :
                (i === this.selected ? this.look().chosen : this.look().choice))
              .maxLines(1)
          }
        }
        .layoutWeight(1)
        .height(36)
        // 48 vp to tap around the 36 vp segment; the chosen one has an accent edge (contrast audit).
        .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
        .backgroundColor(i === this.selected ? this.look().thumb : '#00000000')
        .border(i === this.selected ? { width: 1.5, color: InkTheme.colors(this.mode()).accent } : { width: 0 })
        .enabled(this.available)
        .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
        .accessibilityText(inkString(this.getUIContext().getHostContext(), label))
        .attributeModifier(new InkSelectedButton(i === this.selected))
        .id(`${this.controlId}-${i}`)
        .onClick(() => {
          if (i !== this.selected) {
            this.onSelect(i);
          }
        })
      }, (label: ResourceStr, i: number) => `${i}`)
    }
    .width('100%')
    .padding(2)
    .borderRadius(Radius.full)
    .backgroundColor(this.look().track)
    .id(this.controlId)
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPanelLook {
    return InkPanelLook.of(InkTheme.colors(this.mode()), this.kind);
  }
}

/** A group's name in a panel (Size, Erases, Color; Recent, My palettes). */
@Component
export struct InkPanelLabel {
  @Prop kind: InkToolPanelKind = InkToolPanelKind.TOOL_OPTIONS;
  @Prop text: ResourceStr = '';
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Text(this.text)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(InkPanelLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)), this.kind).label)
      .width('100%')
  }
}

/**
 * A Tool options row that toggles (Pen ink, Highlighter, Shapes and images): its icon and name, and
 * the accent check at the trailing end while it is on. The screen reader says "Highlighter,
 * checked".
 */
@Component
export struct InkOptionsRow {
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  @Prop on: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onToggle: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: Spacing.s3 }) {
        if (this.icon.length > 0) {
          InkIcon({ path: this.icon, color: this.available ? this.look().text : this.look().disabled, iconSize: 20 })
        }
        Text(this.label)
          .fontSize(TypeSize.body)
          .fontColor(this.available ? this.look().text : this.look().disabled)
          .layoutWeight(1)
        if (this.on) {
          InkIcon({ path: InkGlyphs.check, color: this.available ? this.look().check : this.look().disabled,
            iconSize: 20 })
        }
      }
      .width('100%')
      .padding({ left: Spacing.s2, right: Spacing.s2 })
    }
    .width('100%')
    .height(InkTheme.hitTarget(this.mode()))
    .borderRadius(Radius.m)
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkCheckedButton(this.on))
    .id(this.controlId)
    .onClick(() => this.onToggle())
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkToolOptionsPanelLook {
    return InkToolOptionsPanelLook.of(InkTheme.colors(this.mode()));
  }
}

/** The Tool options panel's destructive action at its foot (Clear page), in danger with its icon. */
@Component
export struct InkOptionsDangerRow {
  @Prop label: ResourceStr = '';
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: InkGlyphs.trash, color: this.color(), iconSize: 20 })
        Text(this.label)
          .fontSize(TypeSize.body)
          .fontColor(this.color())
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: Spacing.s2, right: Spacing.s2 })
    }
    .width('100%')
    .height(InkTheme.hitTarget(this.mode()))
    .borderRadius(Radius.m)
    .backgroundColor('#00000000')
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private color(): string {
    const look = InkToolOptionsPanelLook.of(InkTheme.colors(this.mode()));
    return this.available ? look.danger : look.disabled;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }
}

/**
 * A panel's icon button that can be on: the Color picker's eyedropper (on while it picks, with the
 * accent container fill and its edge), the Zoom window's Move back, New line and Close.
 */
@Component
export struct InkPanelIconButton {
  @Prop kind: InkToolPanelKind = InkToolPanelKind.COLOR_PICKER;
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  @Prop on: boolean | undefined = undefined;
  @Prop available: boolean = true;
  @Prop directional: boolean = false;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onTap: () => void = () => {};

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
    .onClick(() => this.onTap())
  }

  private iconColor(): string {
    if (!this.available) {
      return this.look().disabled;
    }
    return this.on === true ? this.look().onIcon : this.look().icon;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPanelLook {
    return InkPanelLook.of(InkTheme.colors(this.mode()), this.kind);
  }
}

/**
 * A 44 vp tile in a 48 vp row: a shape in the Shape picker (its line drawing, `icon`) or a sticker
 * in the Sticker picker (`art`, the sticker in its stored colors). The chosen shape has the accent
 * container fill and its 1.5 vp edge and says selected; a sticker tile is a button on its sunken
 * square with its 1 vp edge.
 */
@Component
export struct InkPanelTile {
  @Prop kind: InkToolPanelKind = InkToolPanelKind.SHAPE_PICKER;
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam art: () => void = this.iconArt;
  onTap: () => void = () => {};

  @Builder
  iconArt() {
    InkIcon({ path: this.icon, color: this.iconColor() })
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      this.art()
    }
    // 48 vp to tap (44 plus the margin did not count).
    .width(InkTheme.hitTarget(this.mode()))
    .height(InkTheme.hitTarget(this.mode()))
    .borderRadius(Radius.m)
    .backgroundColor(this.selected ? this.look().onFill :
      (this.kind === InkToolPanelKind.STICKER_PICKER ? this.look().fill : '#00000000'))
    .border(this.selected ? { width: 1.5, color: this.look().onEdge } :
      (this.kind === InkToolPanelKind.STICKER_PICKER ? { width: 1, color: this.look().edge } : { width: 0 }))
    .enabled(this.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedButton(this.kind === InkToolPanelKind.STICKER_PICKER ? undefined : this.selected))
    .id(this.controlId)
    .onClick(() => this.onTap())
  }

  private iconColor(): string {
    if (!this.available) {
      return this.look().disabled;
    }
    return this.selected ? this.look().onIcon : this.look().icon;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkPanelLook {
    return InkPanelLook.of(InkTheme.colors(this.mode()), this.kind);
  }
}

/** One plate of the Quick palette: a tool with its icon and, for a pen, its ink. */
export class InkPaletteItem {
  id: string = '';
  icon: string = '';
  label: ResourceStr = '';
  ink: string = '';
  current: boolean = false;
  available: boolean = true;

  constructor(id: string, icon: string, label: ResourceStr, ink: string = '', current: boolean = false,
    available: boolean = true) {
    this.id = id;
    this.icon = icon;
    this.label = label;
    this.ink = ink;
    this.current = current;
    this.available = available;
  }
}

/** A plate's place on the ring, relative to the ring's box. */
export class InkPalettePoint {
  x: number = 0;
  y: number = 0;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

/**
 * Where the Quick palette's plates go: evenly on a circle around the pen tip, the first at the top,
 * clockwise (counterclockwise in Arabic). Near an edge of the screen the whole ring moves inward so
 * every plate shows. Pure, for the tests.
 */
export class InkPaletteGeometry {
  static readonly PLATE: number = 48;

  /** The ring's centre, moved inward so a ring of `radius` and its plates fit in width × height. */
  static centre(tipX: number, tipY: number, radius: number, width: number, height: number): InkPalettePoint {
    const reach = radius + InkPaletteGeometry.PLATE / 2;
    const x = Math.min(Math.max(tipX, reach), Math.max(reach, width - reach));
    const y = Math.min(Math.max(tipY, reach), Math.max(reach, height - reach));
    return new InkPalettePoint(x, y);
  }

  /** The plates' centres around `centre`. */
  static places(count: number, radius: number, centre: InkPalettePoint, rtl: boolean): InkPalettePoint[] {
    const out: InkPalettePoint[] = [];
    for (let i = 0; i < count; i++) {
      const turn = (rtl ? 0 - i : i) / Math.max(1, count);
      const angle = 2 * Math.PI * turn - Math.PI / 2;
      out.push(new InkPalettePoint(centre.x + radius * Math.cos(angle), centre.y + radius * Math.sin(angle)));
    }
    return out;
  }
}

/**
 * Quick palette (group 5, element 8): a ring of plates at the pen tip, opened by the stylus gesture
 * chosen in Settings › Pen: the last six pens, then eraser, lasso, color picker and undo. HarmonyOS
 * ladder step: none, our ring in an overlay the size of the screen (`areaWidth` × `areaHeight`);
 * the pen in hand has the accent container plate with its 2 vp accent ring. A tap on a plate picks
 * it; a tap outside or Back closes it. The screen reader reads "Quick palette" and then the
 * plates in ring order.
 */
@Component
export struct InkQuickPalette {
  @Prop items: InkPaletteItem[] = [];
  @Prop tipX: number = 0;
  @Prop tipY: number = 0;
  @Prop areaWidth: number = 0;
  @Prop areaHeight: number = 0;
  @Prop radius: number = 84;
  @Prop label: ResourceStr = $r('app.string.ink_quick_palette');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  onPick: (id: string) => void = () => {};
  onClose: () => void = () => {};

  build() {
    Stack() {
      // A tap outside the ring closes it.
      Column()
        .width('100%')
        .height('100%')
        .accessibilityLevel('no')
        .onClick(() => this.onClose())
      Circle({ width: 2 * this.radius, height: 2 * this.radius })
        .fill('#00000000')
        .stroke(this.look().track)
        .strokeWidth(1)
        .position({ x: this.centre().x - this.radius, y: this.centre().y - this.radius })
        .accessibilityLevel('no')
      ForEach(this.items, (item: InkPaletteItem, i: number) => {
        this.plate(item, i)
      }, (item: InkPaletteItem) => `${item.id}:${item.current}:${item.available}:${item.ink}`)
    }
    .width('100%')
    .height('100%')
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .id(this.controlId)
  }

  @Builder
  plate(item: InkPaletteItem, i: number) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Column({ space: 2 }) {
        InkIcon({ path: item.icon, color: this.iconColor(item), iconSize: 20 })
        if (item.ink.length > 0) {
          Column()
            .width(14)
            .height(3)
            .borderRadius(Radius.full)
            .backgroundColor(item.ink)
            .border({ width: 1, color: this.look().inkEdge })
        }
      }
      .justifyContent(FlexAlign.Center)
    }
    .width(InkPaletteGeometry.PLATE)
    .height(InkPaletteGeometry.PLATE)
    .backgroundColor(item.current ? this.look().current : this.look().item)
    .border(item.current ? { width: 2, color: this.look().currentRing } : { width: 1, color: this.look().edge })
    .shadow(inkPanelShadow(InkTheme.isEink(this.mode()), 8))
    .position({ x: this.place(i).x - InkPaletteGeometry.PLATE / 2, y: this.place(i).y - InkPaletteGeometry.PLATE / 2 })
    .enabled(item.available)
    .focusBox(InkTheme.focusBox(InkTheme.colors(this.mode())))
    .accessibilityText(inkString(this.getUIContext().getHostContext(), item.label))
    .attributeModifier(new InkSelectedButton(item.ink.length > 0 ? item.current : undefined))
    .id(`${this.controlId}-${item.id}`)
    .onClick(() => this.onPick(item.id))
  }

  private iconColor(item: InkPaletteItem): string {
    if (!item.available) {
      return this.look().disabled;
    }
    return item.current ? this.look().currentIcon : this.look().icon;
  }

  private centre(): InkPalettePoint {
    return InkPaletteGeometry.centre(this.tipX, this.tipY, this.radius, this.areaWidth, this.areaHeight);
  }

  private place(i: number): InkPalettePoint {
    return InkPaletteGeometry.places(this.items.length, this.radius, this.centre(), this.layoutRtl)[i];
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkQuickPaletteLook {
    return InkQuickPaletteLook.of(InkTheme.colors(this.mode()));
  }
}
