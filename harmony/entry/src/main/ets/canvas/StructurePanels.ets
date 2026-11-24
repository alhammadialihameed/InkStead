// SPDX-License-Identifier: GPL-3.0-or-later

import { LengthMetrics } from '@kit.ArkUI';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CanvasNotebook, LayerInfo, OutlineItem } from './CanvasApi';
import { HandwritingHeading } from 'libinkstead_ohos.so';
import { CanvasIcons } from './CanvasIcons';
import { CanvasSession } from './CanvasSession';
import {
  canAddLayer,
  canDelete,
  canMergeDown,
  daysLeft,
  deletedLayers,
  eyeState,
  liveLayers,
  withLayer
} from './LayerModel';
import { indent, outdent, OutlineRow, outlineRows, rowIndent, shift } from './OutlineModel';
import { inkMenu } from '../design/SheetStyle';
import { InkButton, InkButtonVariant } from 'inkdesign';

// The notebook sidebar's Outline and Layers tabs (PAG-11, PEN-20), built from
// design/components.css (list rows, chips, the raised surface) since they have no screen yet.

/** The sidebar tabs: Pages, Outline, Layers. */
@Component
export struct SidebarTabs {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop selected: string = 'pages';
  onSelect: (tab: string) => void = () => {
  };

  build() {
    Row({ space: 2 }) {
      this.tab($r('app.string.pages'), 'pages')
      this.tab($r('app.string.outline'), 'outline')
      this.tab($r('app.string.canvas_layers'), 'layers')
    }
    .padding(3)
    .margin({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceSunken)
  }

  @Builder
  tab(label: Resource, id: string) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontWeight(this.selected === id ? FontWeights.headline : FontWeights.callout)
      // The open tab raised in the accent, as in the prototype (flow 2, Pages A1 and A4).
      .fontColor(this.selected === id ? this.c().accent : this.c().onSurface)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .constraintSize({ minHeight: 32 })
      // A 48 vp touch target around the smaller visual (design/accessibility.md).
      .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
      .borderRadius(Radius.s)
      .backgroundColor(this.selected === id ? this.c().surfaceRaised : Color.Transparent)
      .shadow(this.selected === id ? { radius: 3, color: '#1F102022', offsetY: 1 } : { radius: 0, color: Color.Transparent })
      .id(`sidebar-${id}`)
      .onClick(() => this.onSelect(id))
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Layers (PEN-20): top first; eye, lock, active layer, per-page hiding, and recently deleted. */
@Component
export struct LayersPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  session: CanvasSession = new CanvasSession();
  /** Bumped by the editor when layers changed. */
  @Prop @Watch('reload') revision: number = 0;
  /** Rename asks the editor for a name prompt. */
  onRename: (layer: LayerInfo) => void = () => {
  };
  onChanged: () => void = () => {
  };
  @State private live: LayerInfo[] = [];
  @State private deleted: LayerInfo[] = [];
  @State private active: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.live = liveLayers(this.session.layers);
    this.deleted = deletedLayers(this.session.layers, Date.now());
    this.active = this.session.activeLayer;
  }

  build() {
    Column() {
      Row() {
        Text($r('app.string.canvas_layers'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.plus, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .enabled(canAddLayer(this.live))
        .accessibilityText($r('app.string.layer_add'))
        .id('layerAdd')
        .onClick(() => this.act('add layer', (b: CanvasNotebook) => {
          const top = this.live.length > 0 ? this.live[0].id : null;
          const l = b.addLayer(this.newName(), top);
          this.session.setActiveLayer(l.id);
        }))
      }
      .width('100%')
      .padding({ start: LengthMetrics.vp(Spacing.s4), end: LengthMetrics.vp(Spacing.s2) })

      List() {
        ForEach(this.live, (l: LayerInfo) => {
          ListItem() {
            this.layerRow(l)
          }
        }, (l: LayerInfo) => `${l.id}-${l.name}-${l.visible}-${l.locked}-${l.hiddenOnPage}-${l.opacity}`)
        if (this.deleted.length > 0) {
          ListItem() {
            Text($r('app.string.layers_recently_deleted'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .padding({ start: LengthMetrics.vp(Spacing.s4), top: LengthMetrics.vp(Spacing.s4), bottom: LengthMetrics.vp(Spacing.s1) })
          }
          ForEach(this.deleted, (l: LayerInfo) => {
            ListItem() {
              this.deletedRow(l)
            }
          }, (l: LayerInfo) => `deleted-${l.id}`)
        }
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  layerRow(l: LayerInfo) {
    Row({ space: Spacing.s1 }) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: eyeState(l) === 'closed' ? CanvasIcons.eyeOff : CanvasIcons.eye,
          color: eyeState(l) === 'open' ? this.c().onSurface : this.c().onSurfaceMuted })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .opacity(eyeState(l) === 'half' ? 0.5 : 1)
      .backgroundColor(Color.Transparent)
      .accessibilityText(l.visible ? $r('app.string.layer_hide') : $r('app.string.layer_show'))
      .onClick(() => this.act('show layer', (b: CanvasNotebook) => b.updateLayer(withLayer(l, l.name, !l.visible,
        l.locked, l.opacity))))

      Column() {
        Text(l.name)
          .fontSize(TypeSize.body)
          .fontWeight(l.id === this.active ? FontWeights.headline : FontWeights.callout)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (l.hiddenOnPage || l.opacity < 1) {
          Text(l.hiddenOnPage ? $r('app.string.layer_hidden_here') :
            $r('app.string.layer_opacity', `${Math.round(l.opacity * 100)} %`))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        this.session.setActiveLayer(l.id);
        this.active = l.id;
        this.onChanged();
      })

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: CanvasIcons.lock, color: l.locked ? this.c().onSurface : this.c().outlineStrong })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText(l.locked ? $r('app.string.layer_unlock') : $r('app.string.layer_lock'))
      .onClick(() => this.act('lock layer', (b: CanvasNotebook) => b.updateLayer(withLayer(l, l.name, l.visible,
        !l.locked, l.opacity))))

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.more, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.more'))
      .bindMenu(this.layerMenu(l), inkMenu())
    }
    .width('100%')
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(l.id === this.active ? this.c().accentContainer : Color.Transparent)
  }

  @Builder
  layerMenu(l: LayerInfo) {
    Menu() {
      MenuItem({ content: $r('app.string.rename') })
        .onClick(() => this.onRename(l))
      MenuItem({ content: $r('app.string.canvas_duplicate') })
        .onClick(() => this.act('duplicate layer', (b: CanvasNotebook) => {
          b.duplicateLayer(l.id);
        }))
      MenuItem({ content: $r('app.string.layer_merge_down') })
        .enabled(canMergeDown(this.session.layers, l.id))
        .onClick(() => this.act('merge layer', (b: CanvasNotebook) => b.mergeLayerDown(l.id)))
      MenuItem({ content: l.hiddenOnPage ? $r('app.string.layer_show_here') : $r('app.string.layer_hide_here') })
        .onClick(() => this.act('hide layer on page', (b: CanvasNotebook) => b.setLayerHiddenOn(l.id,
          this.session.pageId, !l.hiddenOnPage)))
      MenuItem({ content: $r('app.string.layer_move_up') })
        .onClick(() => this.move(l, -1))
      MenuItem({ content: $r('app.string.layer_move_down') })
        .onClick(() => this.move(l, 1))
      MenuItemGroup({ header: $r('app.string.layer_opacity_title') }) {
        ForEach([1, 0.75, 0.5, 0.25], (k: number) => {
          MenuItem({ content: `${Math.round(k * 100)} %` })
            .selected(Math.abs(l.opacity - k) < 0.01)
            .selectIcon(true)
            .onClick(() => this.act('layer opacity', (b: CanvasNotebook) => b.updateLayer(withLayer(l, l.name,
              l.visible, l.locked, k))))
        }, (k: number) => `${k}`)
      }
      MenuItem({ content: $r('app.string.delete') })
        .enabled(canDelete(this.session.layers))
        .contentFontColor(this.c().danger)
        .onClick(() => this.act('delete layer', (b: CanvasNotebook) => b.deleteLayer(l.id)))
    }
  }

  @Builder
  deletedRow(l: LayerInfo) {
    Row({ space: Spacing.s2 }) {
      Column() {
        Text(l.name)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text($r('app.plural.days_left', daysLeft(l, Date.now()), daysLeft(l, Date.now())))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkButton({
        label: $r('app.string.restore'),
        variant: InkButtonVariant.QUIET,
        onTap: () => this.act('restore layer', (b: CanvasNotebook) => b.restoreLayer(l.id))
      })
    }
    .width('100%')
    .padding({ start: LengthMetrics.vp(Spacing.s4), end: LengthMetrics.vp(Spacing.s2) })
  }

  /** Layers are listed top first; the core counts from the bottom. */
  private move(l: LayerInfo, up: number): void {
    const at = this.live.findIndex((x: LayerInfo) => x.id === l.id);
    const target = at + up;
    if (at < 0 || target < 0 || target >= this.live.length) {
      return;
    }
    const fromBottom = this.live.length - 1 - target;
    this.act('move layer', (b: CanvasNotebook) => b.moveLayer(l.id, fromBottom));
  }

  private act(what: string, action: (b: CanvasNotebook) => void): void {
    this.session.layerAction(what, action);
    this.reload();
    this.onChanged();
  }

  private newName(): string {
    const n = this.live.length + 1;
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.layer_default_name').id, n);
    } catch (e) {
      return `${n}`;
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The outline (PAG-11): headings that jump to a page and a place on it. */
@Component
export struct OutlinePanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  session: CanvasSession = new CanvasSession();
  @Prop @Watch('reload') revision: number = 0;
  /** Open levels by default (the PAG-11 setting). */
  @Prop expandedLevels: number = 2;
  onOpen: (item: OutlineItem) => void = () => {
  };
  /** Add an entry for the current page (the editor asks for the title). */
  onAdd: () => void = () => {
  };
  onRename: (item: OutlineItem) => void = () => {
  };
  /** Headings found in the handwriting (flow 2, Pages A4), under the outline's own. */
  @Prop found: HandwritingHeading[] = [];
  @Prop currentPageId: string = '';
  onFound: (h: HandwritingHeading) => void = () => {
  };
  @State private rows: OutlineRow[] = [];
  private toggled: Set<string> = new Set();

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.rows = outlineRows(this.session.outline, this.expandedLevels, this.toggled);
  }

  build() {
    Column() {
      Row() {
        Text($r('app.string.outline'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.plus, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.outline_add'))
        .id('outlineAdd')
        .onClick(() => this.onAdd())
      }
      .width('100%')
      .padding({ start: LengthMetrics.vp(Spacing.s4), end: LengthMetrics.vp(Spacing.s2) })

      if (this.rows.length === 0 && this.found.length === 0) {
        Text($r('app.string.outline_empty'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding(Spacing.s4)
      }
      List() {
        ForEach(this.rows, (row: OutlineRow) => {
          ListItem() {
            this.outlineRow(row)
          }
        }, (row: OutlineRow) => `${row.item.id}-${row.item.title}-${row.level}-${row.collapsed}-${row.item.order}`)
        if (this.found.length > 0) {
          if (this.rows.length > 0) {
            ListItem() {
              Text($r('app.string.outline_in_handwriting'))
                .fontSize(TypeSize.footnote)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurfaceMuted)
                .accessibilityRole(AccessibilityRoleType.TITLE_BAR)
                .padding({ start: LengthMetrics.vp(Spacing.s4), top: LengthMetrics.vp(Spacing.s4), bottom: LengthMetrics.vp(Spacing.s2) })
            }
          }
          ListItem() {
            Row({ space: Spacing.s2 }) {
              InkIcon({ path: IconPaths.pencil, color: this.c().onAccentContainer, iconSize: 16 })
              Text($r('app.string.outline_found_hint'))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onAccentContainer)
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: Spacing.s2, bottom: Spacing.s2 })
            .borderRadius(10)
            .backgroundColor(this.c().accentContainer)
            .margin({ left: Spacing.s3, right: Spacing.s3, bottom: Spacing.s2 })
            .id('foundHint')
          }
          ForEach(this.found, (h: HandwritingHeading) => {
            ListItem() {
              this.foundRow(h)
            }
          }, (h: HandwritingHeading) => `${h.pageId}-${h.y}-${h.title}-${h.pageIndex}`)
        }
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  /** A heading found in the handwriting, in Caveat as on the board, indented by level, with its page. */
  @Builder
  foundRow(h: HandwritingHeading) {
    Row({ space: Spacing.s2 }) {
      Text(h.title)
        .fontSize(h.level === 0 ? 22 : 20)
        .fontFamily('Caveat')
        .lineHeight(24)
        .fontColor(h.level === 0 && h.pageId === this.currentPageId ? this.c().accent : this.c().onSurface)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(`${h.pageIndex + 1}`)
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ start: LengthMetrics.vp(12 + h.level * 20 + Spacing.s3), end: LengthMetrics.vp(Spacing.s4) })
    .borderRadius(10)
    .backgroundColor(h.level === 0 && h.pageId === this.currentPageId ? this.c().surfaceRaised : Color.Transparent)
    .accessibilityGroup(true)
    .accessibilityText(getContext(this).resourceManager.getStringSync($r('app.string.outline_found_row').id, h.title,
      h.pageIndex + 1))
    .onClick(() => this.onFound(h))
    .id('foundHeading')
  }

  @Builder
  outlineRow(row: OutlineRow) {
    Row({ space: Spacing.s1 }) {
      if (row.hasChildren) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: row.collapsed ? IconPaths.chevronRight : IconPaths.chevronDown, directional: row.collapsed,
            color: this.c().onSurfaceMuted, iconSize: 18 })
        }
        .width(32)
        .height(32)
        // A 48 vp touch target around the smaller visual (design/accessibility.md).
        .responseRegion({ x: -8, y: -8, width: 48, height: 48 })
        .backgroundColor(Color.Transparent)
        .onClick(() => this.toggle(row.item.id))
      } else {
        Blank().width(32)
      }
      Text(row.item.title)
        .fontSize(row.level === 0 ? TypeSize.body : TypeSize.subhead)
        .fontWeight(row.level === 0 ? FontWeights.headline : FontWeights.callout)
        .fontColor(row.item.pageDeleted ? this.c().onSurfaceMuted : this.c().onSurface)
        .decoration({ type: row.item.pageDeleted ? TextDecorationType.LineThrough : TextDecorationType.None })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .onClick(() => {
          if (!row.item.pageDeleted) {
            this.onOpen(row.item);
          }
        })
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.more, color: this.c().onSurfaceMuted, iconSize: 20 })
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.more'))
      .bindMenu(this.rowMenu(row.item), inkMenu())
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding({ start: LengthMetrics.vp(Spacing.s2 + rowIndent(row.level, 16)), end: LengthMetrics.vp(Spacing.s1) })
  }

  @Builder
  rowMenu(item: OutlineItem) {
    Menu() {
      MenuItem({ content: $r('app.string.rename') })
        .onClick(() => this.onRename(item))
      MenuItem({ content: $r('app.string.outline_indent') })
        .onClick(() => this.update(indent(this.session.outline, item.id)))
      MenuItem({ content: $r('app.string.outline_outdent') })
        .onClick(() => this.update(outdent(this.session.outline, item.id)))
      MenuItem({ content: $r('app.string.outline_move_up') })
        .onClick(() => this.update(shift(this.session.outline, item.id, -1)))
      MenuItem({ content: $r('app.string.outline_move_down') })
        .onClick(() => this.update(shift(this.session.outline, item.id, 1)))
      MenuItem({ content: $r('app.string.outline_sort') })
        .onClick(() => this.act('sort outline', (b: CanvasNotebook) => b.sortOutlineByPage()))
      MenuItem({ content: $r('app.string.delete') })
        .contentFontColor(this.c().danger)
        .onClick(() => this.act('delete outline', (b: CanvasNotebook) => b.deleteOutline(item.id)))
    }
  }

  private toggle(id: string): void {
    if (this.toggled.has(id)) {
      this.toggled.delete(id);
    } else {
      this.toggled.add(id);
    }
    this.reload();
  }

  private update(item: OutlineItem | undefined): void {
    if (item !== undefined) {
      this.act('move outline', (b: CanvasNotebook) => b.updateOutline(item));
    }
  }

  private act(what: string, action: (b: CanvasNotebook) => void): void {
    this.session.outlineAction(what, action);
    this.reload();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
