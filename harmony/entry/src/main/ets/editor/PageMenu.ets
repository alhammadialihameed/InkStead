// SPDX-License-Identifier: GPL-3.0-or-later

import { deviceInfo } from '@kit.BasicServicesKit';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { PageMenuActions, PageMenuEntry, PageMenuSection, pageMenuSections, runPageMenu } from './PageMenuItems';

// The page menu of a held page (note-menu T2): a menu beside the page on a tablet, a bottom sheet on a phone (T7,
// HDS: a half-modal sheet for a list of actions; Back or a swipe down closes it). The rows come from PageMenuItems.

/** The label of a row. */
export function pageMenuLabel(key: string): Resource {
  switch (key) {
    case 'duplicate':
      return $r('app.string.duplicate_page');
    case 'paper':
      return $r('app.string.more_change_paper');
    case 'earlier':
      return $r('app.string.move_earlier');
    case 'later':
      return $r('app.string.move_later');
    case 'bookmark':
      return $r('app.string.bookmark_page');
    case 'unbookmark':
      return $r('app.string.remove_bookmark');
    case 'lock':
      return $r('app.string.canvas_lock_page');
    case 'linkedFrom':
      return $r('app.string.link_linked_from');
    case 'read':
      return $r('app.string.canvas_read_mode');
    case 'tapeShow':
      return $r('app.string.tape_show_all');
    case 'tapeHide':
      return $r('app.string.tape_hide_all');
    case 'liveMath:off':
      return $r('app.string.live_math_off');
    case 'liveMath:page':
      return $r('app.string.live_math_page');
    case 'liveMath:notebook':
      return $r('app.string.live_math_notebook');
    default:
      return $r('app.string.delete_page');
  }
}

/** A row's key in ForEach: it is built again when its check or its dimming changes. */
function rowKey(e: PageMenuEntry): string {
  return `${e.key}:${e.selected}:${e.enabled}`;
}

/** Lock page and the live math choices read out as checked or not (#536 review); API 12 says selected. */
class CheckedRow implements AttributeModifier<RowAttribute> {
  checkable: boolean;
  checked: boolean;

  constructor(checkable: boolean, checked: boolean) {
    this.checkable = checkable;
    this.checked = checked;
  }

  applyNormalAttribute(instance: RowAttribute): void {
    if (!this.checkable) {
      return;
    }
    if (deviceInfo.sdkApiVersion >= CHECKED_API) {
      instance.accessibilityChecked(this.checked);
    } else {
      instance.accessibilitySelected(this.checked);
    }
  }
}

/** accessibilityChecked came with API 13. */
const CHECKED_API: number = 13;

/** A dimmed row, as Material's and HDS's disabled text. */
const DIMMED: number = 0.38;

/** The test id of a row, the same in the menu and the sheet. */
function rowId(key: string): string {
  switch (key) {
    case 'lock':
      return 'pageMenuLock';
    case 'read':
      return 'pageMenuRead';
    case 'delete':
      return 'pageMenuDelete';
    default:
      return `pageMenu-${key}`;
  }
}

/** The menu beside a held page on a tablet (bindContextMenu); a row closes it and acts. */
@Builder
export function PageMenuPopup(entries: PageMenuEntry[], pageId: string, index: number, actions: PageMenuActions,
  danger: ResourceColor) {
  Menu() {
    ForEach(pageMenuSections(entries), (section: PageMenuSection) => {
      if (section.group.length > 0) {
        // M10: Off, This page, Notebook (flow 12, switch A2).
        MenuItemGroup({ header: $r('app.string.live_math') }) {
          ForEach(section.entries, (e: PageMenuEntry) => {
            MenuItem({ content: pageMenuLabel(e.key) })
              .selected(e.selected)
              .selectIcon(true)
              .onClick(() => runPageMenu(e.key, pageId, index, actions))
              .id(rowId(e.key))
          }, (e: PageMenuEntry) => rowKey(e))
        }
      } else {
        ForEach(section.entries, (e: PageMenuEntry) => {
          if (e.danger) {
            MenuItem({ content: pageMenuLabel(e.key) })
              .contentFontColor(danger)
              .enabled(e.enabled)
              .onClick(() => runPageMenu(e.key, pageId, index, actions))
              .id(rowId(e.key))
          } else {
            MenuItem({ content: pageMenuLabel(e.key) })
              .selected(e.selected)
              .selectIcon(e.selected)
              .enabled(e.enabled)
              .onClick(() => runPageMenu(e.key, pageId, index, actions))
              .id(rowId(e.key))
          }
        }, (e: PageMenuEntry) => rowKey(e))
      }
    }, (section: PageMenuSection) => section.entries.map((e: PageMenuEntry) => rowKey(e)).join(','))
  }
}

/** The page menu as a bottom sheet on a phone (T7): "Page 3" over the rows, 48 vp each; a row closes it and acts. */
@Component
export struct PageMenuSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop entries: PageMenuEntry[] = [];
  @Prop pageId: string = '';
  @Prop index: number = 0;
  actions: PageMenuActions = new PageMenuActions();
  onDone: () => void = () => {
  };

  build() {
    Column() {
      Text(getContext(this).resourceManager.getStringSync($r('app.string.canvas_page_number').id, this.index + 1))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .width('100%')
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
        .accessibilityLevel('yes')
      List() {
        ForEach(pageMenuSections(this.entries), (section: PageMenuSection) => {
          if (section.group.length > 0) {
            ListItemGroup({ header: this.heading() }) {
              ForEach(section.entries, (e: PageMenuEntry) => {
                ListItem() {
                  this.row(e)
                }
              }, (e: PageMenuEntry) => rowKey(e))
            }
          } else {
            ForEach(section.entries, (e: PageMenuEntry) => {
              ListItem() {
                this.row(e)
              }
            }, (e: PageMenuEntry) => rowKey(e))
          }
        }, (section: PageMenuSection) => section.entries.map((e: PageMenuEntry) => rowKey(e)).join(','))
      }
      .width('100%')
      .edgeEffect(EdgeEffect.None)
      .padding({ bottom: Spacing.s4 })
    }
    .width('100%')
    .id('pageMenuSheet')
  }

  @Builder
  heading() {
    Text($r('app.string.live_math'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s1 })
  }

  @Builder
  row(e: PageMenuEntry) {
    Row({ space: Spacing.s3 }) {
      Text(pageMenuLabel(e.key))
        .fontSize(TypeSize.body)
        .fontColor(e.danger ? this.c().danger : this.c().onSurface)
        .layoutWeight(1)
      if (e.selected) {
        InkIcon({ path: IconPaths.check, color: this.c().accent, iconSize: 20 })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4 })
    .accessibilityGroup(true)
    // A Move the page can't make stays in its place, dimmed (#536 review).
    .enabled(e.enabled)
    .opacity(e.enabled ? 1 : DIMMED)
    .attributeModifier(new CheckedRow(e.checkable, e.selected))
    .onClick(() => {
      this.onDone();
      runPageMenu(e.key, this.pageId, this.index, this.actions);
    })
    .id(rowId(e.key))
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
