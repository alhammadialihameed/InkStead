// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { DeviceSettings } from '../common/DeviceSettings';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText, libraryRootPath, noteProperties } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import {
  cellText,
  decodeWidths,
  editableColumn,
  encodeWidths,
  groupProperty,
  kanbanColumns,
  pickView,
  propertyOfColumn
} from './BasesLogic';
import { BaseFile, BaseFilterChip, BaseSortKey, FilterOp } from './BaseFile';
import { DeviceStore } from './DeviceStore';
import { KIcons } from './KnowledgeIcons';
import { Knowledge } from './KnowledgeCore';
import { NoteProperty, BaseResult, BaseRow, BaseView } from 'libinkstead_ohos.so';
import { inkContextMenu, inkSheet } from '../design/SheetStyle';
import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { withAlpha } from '../markdown/Callouts';
import { plural } from '../study/StudyText';
import { langOf } from './Dates';
import {
  BaseSummary,
  CardFields,
  cardFields,
  categoryTone,
  cellValues,
  chipFor,
  columnKey,
  ColumnKind,
  columnKinds,
  columnOf,
  filterByChips,
  filterChoices,
  groupRows,
  initialOf,
  inGroup,
  nextStatus,
  isStatusKey,
  orderGroups,
  parseDate,
  parseProgress,
  RowGroup,
  shortDate,
  sortByKind,
  statusColors,
  summaryOf
} from './Flow3Logic';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkTextField } from 'inkdesign';

const PAGE = 500;
const DEFAULT_WIDTH = 160;
const KANBAN_WIDTH = 280;
/** How long the one-time tip over the table stays (flow 11). */
const TIP_MS = 8000;
/** How many notes are read for the properties a hidden column can come back from. */
const PROPERTY_SAMPLE = 40;

class Column2 {
  index: number;
  title: string;
  key: string;

  constructor(index: number, title: string, key: string) {
    this.index = index;
    this.title = title;
    this.key = key;
  }
}

class Cell {
  index: number;
  text: string;
  key: string;

  constructor(index: number, text: string, key: string) {
    this.index = index;
    this.text = text;
    this.key = key;
  }
}

/** One line of the table: a group's heading (row undefined) or a note. */
class TableLine {
  key: string;
  group: string;
  count: number;
  row: BaseRow | undefined;

  constructor(key: string, group: string, count: number, row: BaseRow | undefined) {
    this.key = key;
    this.group = group;
    this.count = count;
    this.row = row;
  }
}

function viewIcon(kind: string): string {
  switch (kind) {
    case 'kanban':
      return KIcons.kanban;
    case 'cards':
      return KIcons.cards;
    case 'list':
      return KIcons.list;
    default:
      return KIcons.table;
  }
}

function isolateName(path: string): string {
  const slash = path.lastIndexOf('/');
  return `⁨${slash >= 0 ? path.substring(slash + 1) : path}⁩`;
}

/**
 * A database view (MD-19, Q-MD-10): a `.base` file or a `base` block of a note, shown as a table
 * (fixed header, sort, filter and group by column, editable property cells, column widths per
 * device), a kanban board (drag a card to another column to change its group property; columns
 * run right to left in Arabic), a list or cards. A `.base` file keeps the view's filters, sort,
 * grouping and columns in its own keys (BaseFile) and the core runs the query with them; a block
 * keeps them while it is open. Expressions outside the supported subset show the notice and no
 * rows.
 */
@Component
export struct BasesView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  /** "x.base" or "note.md#<block index>". */
  @Prop source: string = '';
  onOpenNote: (path: string) => void = () => {
  };

  @State result: BaseResult = {
    views: [], columns: [], titles: [], rows: [], groups: [], unsupported: null, readOnly: true
  };
  @State viewName: string = '';
  @State kind: string = 'table';
  @State widths: number[] = [];
  @State editing: boolean = false;
  @State editRow: string = '';
  @State editColumn: number = -1;
  @State editValue: string = '';
  @State newInGroup: string = '';
  @State newTitle: string = '';
  @State addingCard: boolean = false;
  /** The `.base` file's text; '' for a block, whose settings stay in memory. */
  @State baseText: string = '';
  /** Flow 3, Views A3, for a block: filters, sort, grouping and hidden columns while it is open. */
  @State memFilters: BaseFilterChip[] = [];
  @State memSort: number = -1;
  @State memDescending: boolean = false;
  @State memGroup: number = -1;
  @State hidden: number[] = [];
  /** Property keys a `.base` view can show again ("Visible columns"). */
  @State moreKeys: string[] = [];
  /** The one-time tip over the table (flow 11). */
  @State tipShowing: boolean = false;
  // Views A4: the card being dragged, the column it came from and the one under it.
  @State dragPath: string = '';
  @State dragFrom: number = -1;
  @State dragOver: number = -1;
  private resizeBase: number = DEFAULT_WIDTH;
  private tipTimer: number = -1;
  private hiddenKeys: string[] = [];
  /** The properties the base's notes have (read once), for "Visible columns". */
  private propertyKeys: string[] = [];

  aboutToAppear(): void {
    this.viewName = DeviceStore.get(getContext(this), `base.view.${this.source}`, '');
    this.reload();
    setTimeout(() => this.readProperties(), 0);
  }

  aboutToDisappear(): void {
    clearTimeout(this.tipTimer);
    if (this.tipShowing) {
      DeviceSettings.tips.dismiss();
    }
  }

  reload(): void {
    this.readFile();
    try {
      const r = Knowledge.of(getContext(this)).baseQuery(this.source, this.viewName, 0, PAGE);
      this.result = r;
      const v = pickView(r.views, this.viewName);
      this.kind = v !== undefined ? v.kind : 'table';
      if (v !== undefined && this.viewName.length === 0) {
        this.viewName = v.name;
      }
      this.widths = decodeWidths(DeviceStore.get(getContext(this), this.widthKey(), ''), r.columns.length,
        DEFAULT_WIDTH);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'base query failed: %{public}s', errorText(e));
    }
    this.moreKeys = this.isFile() ? this.missingKeys(this.propertyKeys.concat(this.hiddenKeys)) : [];
    this.offerTip();
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        if (this.result.views.length > 0) {
          this.baseBar()
        }
        if (this.chips().length > 0) {
          this.filtersLine()
        }
        if (this.result.unsupported !== undefined && this.result.unsupported !== null) {
          Row({ space: Spacing.s2 }) {
            InkIcon({ path: KIcons.alert, color: this.c().warning, iconSize: 20 })
            Column() {
              Text($r('app.string.kn_base_unsupported'))
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.title)
                .fontColor(this.c().onSurface)
              Text(this.unsupportedText())
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
                .fontFamily('monospace')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding(Spacing.s3)
          .margin(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
          .borderRadius(Radius.m)
          .backgroundColor(this.c().warningContainer)
        }
        if (this.kind === 'kanban') {
          this.kanban()
        } else if (this.kind === 'cards') {
          this.cards()
        } else if (this.kind === 'list') {
          this.list()
        } else {
          this.table()
        }
      }
      .width('100%')
      .height('100%')

      if (this.tipShowing && this.kind === 'table') {
        this.pill(this.str($r('app.string.f3_base_tip')), KIcons.info, 'baseTip', () => this.hideTip())
      } else if (this.dropTarget() >= 0) {
        this.pill(this.dropText(), '', 'kanbanDrop', () => {
        })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .bindSheet($$this.editing, this.editSheet(), inkSheet({
      height: 240,
      onDisappear: () => {
        this.editing = false;
      }
    }))
    .bindSheet($$this.addingCard, this.addSheet(), inkSheet({
      height: 240,
      onDisappear: () => {
        this.addingCard = false;
      }
    }))
  }

  // Table

  @Builder
  table() {
    Scroll() {
      Column() {
        Row() {
          ForEach(this.visibleColumns(), (col: Column2) => {
            Stack({ alignContent: Alignment.End }) {
              Row({ space: 6 }) {
                InkIcon({ path: this.kindIcon(this.kindAt(col.index)), color: this.c().onSurfaceMuted, iconSize: 14 })
                Text(col.title)
                  .fontSize(TypeSize.footnote)
                  .fontWeight(FontWeights.title)
                  .fontColor(this.sortColumn() === col.index ? this.c().accent : this.c().onSurfaceMuted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                // Sorted A to Z the chevron points up.
                Row() {
                  InkIcon({
                    path: IconPaths.chevronDown,
                    color: this.sortColumn() === col.index ? this.c().accent : this.c().onSurfaceMuted,
                    iconSize: 12
                  })
                }
                .rotate({ angle: this.sortColumn() === col.index && !this.sortDescending() ? 180 : 0 })
              }
              .width('100%')
              .height('100%')
              .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
              .bindMenu(this.headerMenu(col.index))
              .accessibilityText(col.title)
              .accessibilityDescription($r('app.string.f3_col_menu'))
              // Drag the edge to resize; the width is kept per device.
              Divider()
                .vertical(true)
                .strokeWidth(3)
                .color(this.c().outline)
                .height('60%')
                .gesture(PanGesture({ direction: PanDirection.Horizontal })
                  .onActionStart(() => {
                    this.resizeBase = this.widthOf(col.index);
                  })
                  .onActionUpdate((e: GestureEvent) => this.resize(col.index, e.offsetX))
                  .onActionEnd(() => this.saveWidths()))
            }
            .width(this.widthOf(col.index))
            .height(Size.hitTarget)
          }, (col: Column2) => col.key)
        }
        .backgroundColor(this.c().surfaceSunken)
        .border({ width: { bottom: 1 }, color: this.c().outline })

        List() {
          ForEach(this.tableLines(), (line: TableLine) => {
            ListItem() {
              if (line.row === undefined) {
                this.groupHeading(line)
              } else {
                Row() {
                  ForEach(this.visibleCells(line.row as BaseRow), (cell: Cell) => {
                    Row() {
                      this.cellView(line.row as BaseRow, cell.index)
                    }
                    .width(this.widthOf(cell.index))
                    .constraintSize({ minHeight: Size.hitTarget })
                    .padding(edges(Spacing.s2, Spacing.s2, Spacing.s1, Spacing.s1))
                    .accessibilityDescription(this.cellHint(cell.index))
                    .onClick(() => this.tapCell(line.row as BaseRow, cell.index))
                  }, (cell: Cell) => cell.key)
                }
                .border({ width: { bottom: 1 }, color: this.c().outline })
              }
            }
          }, (line: TableLine) => line.key)
          if (!this.result.readOnly) {
            ListItem() {
              Row({ space: Spacing.s2 }) {
                InkIcon({ path: IconPaths.plus, color: this.c().onSurfaceMuted, iconSize: 16 })
                Text($r('app.string.kn_new_card'))
                  .fontSize(TypeSize.subhead)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .height(Size.hitTarget)
              .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
              .onClick(() => this.startNew(''))
              .id('baseNewRow')
            }
          }
          ListItem() {
            Row() {
              ForEach(this.visibleColumns(), (col: Column2) => {
                Text(this.summaryText(col.index))
                  .fontSize(TypeSize.caption)
                  .fontColor(this.c().onSurfaceMuted)
                  .maxLines(1)
                  .width(this.widthOf(col.index))
                  .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
              }, (col: Column2) => col.key)
            }
            .height(Size.hitTarget)
            .backgroundColor(this.c().surfaceSunken)
            .id('baseSummary')
          }
        }
        .layoutWeight(1)
        .edgeEffect(EdgeEffect.None)
      }
      .height('100%')
    }
    .scrollable(ScrollDirection.Horizontal)
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.TopStart)
    .id('baseTable')
  }

  /** A group of a grouped table: its value as the column draws it, and the count. */
  @Builder
  groupHeading(line: TableLine) {
    Row({ space: Spacing.s2 }) {
      if (line.group.length === 0) {
        Text($r('app.string.f3_no_value'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurfaceMuted)
      } else if (this.kindAt(this.groupColumn()) === ColumnKind.Status) {
        this.chip(line.group, this.statusBg(line.group), this.statusFg(line.group))
      } else if (this.kindAt(this.groupColumn()) === ColumnKind.Category) {
        this.chip(line.group, this.categoryBg(line.group), this.categoryFg(line.group))
      } else {
        Text(line.group)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
      }
      Text(`${line.count}`)
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
    .backgroundColor(withAlpha(this.c().surfaceSunken, 0.5))
    .border({ width: { bottom: 1 }, color: this.c().outline })
    .accessibilityGroup(true)
    .id(`baseGroup-${line.group}`)
  }

  // Kanban

  @Builder
  kanban() {
    List({ space: Spacing.s3 }) {
      ForEach(this.kanbanGroups(), (group: string, gi: number) => {
        ListItem() {
          Column({ space: Spacing.s2 }) {
            Row({ space: Spacing.s2 }) {
              Circle({ width: 8, height: 8 })
                .fill(this.groupIsStatus() ? this.statusDot(group) : this.c().outlineStrong)
              Row({ space: Spacing.s2 }) {
                Text(this.groupName(group))
                  .fontSize(TypeSize.subhead)
                  .fontWeight(FontWeights.title)
                  .fontColor(this.c().onSurface)
                  .maxLines(1)
                Text(`${this.groupRows(group).length}`)
                  .fontSize(TypeSize.caption)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .layoutWeight(1)
              .accessibilityGroup(true)
              if (!this.result.readOnly) {
                Button({ type: ButtonType.Circle }) {
                  InkIcon({ path: IconPaths.plus, color: this.c().onSurfaceMuted, iconSize: 18 })
                }
                .width(Size.hitTarget)
                .height(Size.hitTarget)
                .backgroundColor(Color.Transparent)
                .accessibilityText($r('app.string.f3_kanban_new_in', this.groupName(group)))
                .onClick(() => this.startNew(group))
              }
            }
            .width('100%')
            .padding({ left: Spacing.s2 })
            List({ space: Spacing.s2 }) {
              ForEach(this.groupRows(group), (row: BaseRow) => {
                ListItem() {
                  Column() {
                    this.card(row, false)
                  }
                  .width('100%')
                  .borderRadius(12)
                  .border(this.dragPath === row.path ?
                    { width: 1.5, color: this.c().outlineStrong, style: BorderStyle.Dashed, radius: 12 } :
                    { width: 0, radius: 12 })
                }
                .draggable(this.canMove())
                .onDragStart((event: DragEvent, extra?: string): DragItemInfo => {
                  this.dragPath = row.path;
                  this.dragFrom = gi;
                  this.dragOver = gi;
                  const info: DragItemInfo = {
                    builder: () => {
                      this.liftedCard(row)
                    },
                    extraInfo: row.path
                  };
                  return info;
                })
                .onDragEnd(() => this.endDrag())
                .bindContextMenu(this.moveMenu(row), ResponseType.LongPress, inkContextMenu())
              }, (row: BaseRow) => `${row.path}:${row.group}`)
            }
            .layoutWeight(1)
            .width('100%')
          }
          .width(KANBAN_WIDTH)
          .height('100%')
          .padding(Spacing.s2)
          .borderRadius(14)
          .backgroundColor(this.isDropTarget(gi) ? withAlpha(this.c().accentContainer, 0.5) : this.c().surfaceSunken)
          .border(this.isDropTarget(gi) ? { width: 2, color: this.c().accent, radius: 14 } : { width: 0, radius: 14 })
          .onDragEnter(() => {
            this.dragOver = gi;
          })
          .onDragLeave(() => {
            if (this.dragOver === gi) {
              this.dragOver = -1;
            }
          })
          .onDrop((event: DragEvent, extra?: string) => this.dropInto(group))
          .id(`kanbanColumn-${this.groupName(group)}`)
        }
      }, (group: string) => `${group}:${this.groupRows(group).length}`)
    }
    .listDirection(Axis.Horizontal)
    .layoutWeight(1)
    .width('100%')
    .padding(Spacing.s4)
    .id('baseKanban')
  }

  /** The card under the finger while it is dragged: lifted, tilted and shadowed (Views A4). */
  @Builder
  liftedCard(row: BaseRow) {
    Column() {
      Column() {
        this.card(row, true)
      }
      .width(KANBAN_WIDTH - Spacing.s2 * 2)
      .rotate({ angle: AppSettings.isRtl() ? -2.5 : 2.5 })
      .scale({ x: 1.03, y: 1.03 })
      .shadow({ radius: 18, color: '#33102022', offsetY: 8 })
    }
    .padding(20)
  }

  /** A card; while it is dragged its place shows only the dashed outline (lifted is the one under the finger). */
  @Builder
  card(row: BaseRow, lifted: boolean) {
    Column({ space: Spacing.s1 }) {
      if (row.cover !== undefined && row.cover !== null && row.cover.length > 0) {
        Image(this.coverUri(row))
          .width('100%')
          .height(96)
          .objectFit(ImageFit.Cover)
          .borderRadius(Radius.s)
      }
      Text(row.cells.length > 0 ? cellText(row.cells[0]) : row.path)
        .fontSize(TypeSize.body)
        .fontFamily(ReadingFont.family(FontWeights.title, false))
        .fontColor(this.c().onSurface)
        .maxLines(2)
      if (this.hasCardFields()) {
        Row({ space: Spacing.s2 }) {
          if (this.cardCell(row, this.fields().chip).length > 0) {
            this.chip(this.cardCell(row, this.fields().chip), this.categoryBg(this.cardCell(row, this.fields().chip)),
              this.categoryFg(this.cardCell(row, this.fields().chip)))
          }
          Blank()
          if (parseDate(this.cardCell(row, this.fields().date)).length > 0) {
            Text(this.dateText(this.cardCell(row, this.fields().date)))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
          }
          if (this.cardCell(row, this.fields().person).length > 0) {
            Text(initialOf(this.cardCell(row, this.fields().person)))
              .fontSize(11)
              .fontWeight(FontWeights.title)
              .fontColor(this.c().onSurface)
              .textAlign(TextAlign.Center)
              .width(20)
              .height(20)
              .borderRadius(10)
              .backgroundColor(this.c().surfaceSunken)
              .accessibilityText(this.cardCell(row, this.fields().person))
          }
        }
        .width('100%')
        if (parseProgress(this.cardCell(row, this.fields().progress)) !== undefined) {
          this.progress(this.cardCell(row, this.fields().progress), true)
        }
      } else {
        ForEach(this.cells(row).slice(1, 4), (cell: Cell) => {
          if (cell.text.length > 0) {
            Text(`${this.result.titles[cell.index] ?? ''}: ${cell.text}`)
              .fontSize(TypeSize.caption)
              .fontColor(this.c().onSurfaceMuted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }, (cell: Cell) => cell.key)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(12)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .shadow({ radius: 2, color: '#14102022', offsetY: 1 })
    .opacity(!lifted && this.dragPath === row.path ? 0 : 1)
    .onClick(() => this.onOpenNote(row.path))
  }

  // List and cards

  @Builder
  list() {
    List() {
      ForEach(this.sortedRows(), (row: BaseRow) => {
        ListItem() {
          Column({ space: 2 }) {
            Text(row.cells.length > 0 ? cellText(row.cells[0]) : row.path)
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
            Text(this.cells(row).slice(1).map((c: Cell) => c.text).filter((t: string) => t.length > 0).join(' · '))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding(edges(0, 0, Spacing.s2, Spacing.s2))
          .border({ width: { bottom: 1 }, color: this.c().outline })
          .onClick(() => this.onOpenNote(row.path))
        }
      }, (row: BaseRow) => row.path)
    }
    .layoutWeight(1)
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
  }

  @Builder
  cards() {
    Grid() {
      ForEach(this.sortedRows(), (row: BaseRow) => {
        GridItem() {
          this.card(row, false)
        }
      }, (row: BaseRow) => row.path)
    }
    .columnsTemplate('repeat(auto-fill, 200)')
    .columnsGap(Spacing.s3)
    .rowsGap(Spacing.s3)
    .layoutWeight(1)
    .width('100%')
    .padding(Spacing.s4)
  }

  /** "Move to <column>" for each other column: the long press, and the screen reader's way to move a card. */
  @Builder
  moveMenu(row: BaseRow) {
    Menu() {
      if (this.canMove()) {
        ForEach(this.kanbanGroups().filter((g: string) => !inGroup(row.group, g)), (g: string) => {
          MenuItem({ content: this.str($r('app.string.f3_kanban_move_to'), this.groupName(g)) })
            .onClick(() => this.moveTo(row.path, g))
        }, (g: string) => g)
      }
    }
  }

  /** A dark pill at the foot: the one-time tip, and the kanban's "Drop to set …". */
  @Builder
  pill(text: string, icon: string, id: string, action: () => void) {
    Row({ space: Spacing.s2 }) {
      if (icon.length > 0) {
        InkIcon({ path: icon, color: this.c().surface, iconSize: 14 })
      }
      Text(text)
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().surface)
    }
    .padding(edges(14, 14, 8, 8))
    .margin({ bottom: Spacing.s6 })
    .borderRadius(Radius.full)
    .backgroundColor(this.c().onSurface)
    .shadow({ radius: 12, color: '#33102022', offsetY: 4 })
    .accessibilityGroup(true)
    .onClick(action)
    .id(id)
  }

  // Flow 3: the bar, filters, cells and menus

  @Builder
  baseBar() {
    Row({ space: Spacing.s1 }) {
      Scroll() {
        Row() {
          ForEach(this.result.views, (v: BaseView) => {
            Row({ space: 6 }) {
              InkIcon({ path: viewIcon(v.kind), color: this.viewName === v.name ? this.c().accent : this.c().onSurfaceMuted,
                iconSize: 16 })
              Text(v.name)
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.title)
                .fontColor(this.viewName === v.name ? this.c().accent : this.c().onSurface)
            }
            .height(36)
            .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
            .borderRadius(8)
            .backgroundColor(this.viewName === v.name ? this.c().surfaceRaised : Color.Transparent)
            .shadow(this.viewName === v.name ? { radius: 2, color: '#1F102022', offsetY: 1 } : { radius: 0, color: Color.Transparent })
            .accessibilitySelected(this.viewName === v.name)
            .onClick(() => this.useView(v.name))
          }, (v: BaseView) => v.name)
        }
        .padding(3)
        .borderRadius(10)
        .backgroundColor(this.c().surfaceSunken)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .align(Alignment.Start)
      if (this.kind === 'kanban' && this.groupProp().length > 0) {
        Row({ space: 6 }) {
          InkIcon({ path: KIcons.kanban, color: this.c().onSurfaceMuted, iconSize: 14 })
          Text($r('app.string.f3_base_grouped_by', this.groupTitle()))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurface)
            .maxLines(1)
        }
        .padding(edges(10, 10, 6, 6))
        .borderRadius(8)
        .border({ width: 1, color: this.c().outline })
        .id('baseGroupedBy')
      }
      if ((this.kind === 'table' || this.kind === 'kanban') && this.canFilter()) {
        Button({ type: ButtonType.Circle }) {
          InkIcon({ path: IconPaths.filter, color: this.chips().length > 0 ? this.c().onAccentContainer : this.c().onSurface,
            iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(this.chips().length > 0 ? this.c().accentContainer : Color.Transparent)
        .accessibilityText($r('app.string.f3_base_filter'))
        .bindMenu(this.filterMenu())
        .id('baseFilter')
      }
      if (this.kind === 'table') {
        Button({ type: ButtonType.Circle }) {
          InkIcon({ path: IconPaths.eye, color: this.someHidden() ? this.c().onAccentContainer : this.c().onSurface,
            iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(this.someHidden() ? this.c().accentContainer : Color.Transparent)
        .accessibilityText($r('app.string.f3_base_columns'))
        .bindMenu(this.columnsMenu())
        .id('baseColumns')
      }
      if (!this.result.readOnly && (this.result.unsupported === undefined || this.result.unsupported === null)) {
        Button() {
          Row({ space: 6 }) {
            InkIcon({ path: IconPaths.plus, color: this.c().onAccent, iconSize: 16 })
            Text($r('app.string.kn_new_card'))
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.title)
              .fontColor(this.c().onAccent)
          }
        }
        .type(ButtonType.Capsule)
        .height(40)
        .padding(edges(14, 14, 0, 0))
        .backgroundColor(this.c().accent)
        .onClick(() => this.startNew(''))
        .id('baseNewNote')
      }
    }
    .width('100%')
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
  }

  @Builder
  filtersLine() {
    Row({ space: Spacing.s2 }) {
      Text($r('app.string.f3_base_filters'))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.chips(), (f: BaseFilterChip) => {
            Row({ space: 4 }) {
              Text() {
                Span(this.filterLabel(f))
                  .fontColor(this.c().onSurfaceMuted)
                Span(` ${f.value}`)
                  .fontColor(this.c().accent)
                  .fontWeight(FontWeights.title)
              }
              .fontSize(TypeSize.caption)
              .onClick(() => this.switchFilter(f))
              Button({ type: ButtonType.Circle }) {
                InkIcon({ path: IconPaths.close, color: this.c().onSurfaceMuted, iconSize: 12 })
              }
              .width(32)
              .height(32)
              .backgroundColor(Color.Transparent)
              .accessibilityText($r('app.string.f3_filter_remove'))
              .onClick(() => this.removeFilter(f))
            }
            .padding({ left: 10 })
            .borderRadius(8)
            .backgroundColor(this.c().surfaceRaised)
            .border({ width: 1, color: this.c().outline })
          }, (f: BaseFilterChip) => f.expression())
          if (this.canFilter()) {
            Row({ space: 4 }) {
              InkIcon({ path: IconPaths.plus, color: this.c().accent, iconSize: 14 })
              Text($r('app.string.f3_base_add_filter'))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().accent)
            }
            .height(32)
            .padding(edges(8, 8, 0, 0))
            .bindMenu(this.filterMenu())
          }
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .align(Alignment.Start)
      if (this.source.endsWith('.base')) {
        Text(isolateName(this.source))
          .fontSize(TypeSize.caption)
          .fontFamily('monospace')
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      }
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
    .id('baseFilters')
  }

  @Builder
  filterMenu() {
    Menu() {
      ForEach(this.columns().filter((col: Column2) => this.canFilterColumn(col.index)), (col: Column2) => {
        MenuItem({
          content: this.filterByLabel(col.title),
          builder: (): void => this.valuesMenu(col.index)
        })
      }, (col: Column2) => col.key)
    }
  }

  @Builder
  valuesMenu(column: number) {
    Menu() {
      ForEach(filterChoices(this.result.rows, column), (v: string) => {
        MenuItem({ content: v })
          .onClick(() => this.addFilter(column, v))
      }, (v: string) => v)
    }
  }

  @Builder
  columnsMenu() {
    Menu() {
      ForEach(this.columns().filter((col: Column2) => col.index > 0), (col: Column2) => {
        MenuItem({ content: col.title })
          .selected(this.hidden.indexOf(col.index) < 0)
          .selectIcon(true)
          .onClick(() => this.toggleHidden(col.index))
      }, (col: Column2) => col.key)
      ForEach(this.moreKeys, (key: string) => {
        MenuItem({ content: this.keyTitle(key) })
          .selected(false)
          .selectIcon(true)
          .accessibilityText(this.str($r('app.string.f3_base_show_column'), this.keyTitle(key)))
          .onClick(() => this.showKey(key))
      }, (key: string) => `more:${key}`)
    }
  }

  @Builder
  headerMenu(column: number) {
    Menu() {
      MenuItem({ content: $r('app.string.f3_col_sort_az') })
        .onClick(() => this.sortBy(column, false))
      MenuItem({ content: $r('app.string.f3_col_sort_za') })
        .onClick(() => this.sortBy(column, true))
      if (this.canFilter() && this.canFilterColumn(column)) {
        MenuItem({
          content: this.filterByLabel(this.titleAt(column)),
          builder: (): void => this.valuesMenu(column)
        })
      }
      if (column > 0 && this.kind === 'table') {
        if (this.groupColumn() === column) {
          MenuItem({ content: $r('app.string.f3_col_ungroup') })
            .onClick(() => this.groupBy(-1))
        } else {
          MenuItem({ content: this.str($r('app.string.f3_col_group'), this.titleAt(column)) })
            .onClick(() => this.groupBy(column))
        }
      }
      if (column > 0) {
        MenuItem({ content: $r('app.string.f3_col_hide') })
          .onClick(() => this.toggleHidden(column))
      }
    }
  }

  @Builder
  cellView(row: BaseRow, i: number) {
    if (i > 0 && this.isBlank(this.cellAt(row, i))) {
      Text($r('app.string.f3_base_empty'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .opacity(0.7)
    } else if (this.kindAt(i) === ColumnKind.Name) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.note, color: this.c().onSurfaceMuted, iconSize: 16 })
        Text(this.cellAt(row, i))
          .fontSize(TypeSize.body)
          .fontFamily(ReadingFont.family(FontWeights.title, false))
          .fontColor(this.c().onSurface)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
    } else if (this.kindAt(i) === ColumnKind.Status) {
      this.chip(this.cellAt(row, i).trim(), this.statusBg(this.cellAt(row, i)), this.statusFg(this.cellAt(row, i)))
    } else if (this.kindAt(i) === ColumnKind.Category) {
      this.chip(this.cellAt(row, i).trim(), this.categoryBg(this.cellAt(row, i)), this.categoryFg(this.cellAt(row, i)))
    } else if (this.kindAt(i) === ColumnKind.Progress && parseProgress(this.cellAt(row, i)) !== undefined) {
      this.progress(this.cellAt(row, i), false)
    } else if (this.kindAt(i) === ColumnKind.Date) {
      Text(this.dateText(this.cellAt(row, i)))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
    } else if (this.kindAt(i) === ColumnKind.List) {
      Row({ space: 4 }) {
        ForEach(cellValues(this.cellAt(row, i)).slice(0, 3), (v: string) => {
          this.chip(this.isTagColumn(i) ? `#${v}` : v, this.c().accentContainer, this.c().onAccentContainer)
        }, (v: string) => v)
      }
    } else {
      Text(cellText(this.cellAt(row, i)))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurface)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
  }

  @Builder
  chip(text: string, bg: string, fg: string) {
    Text(text)
      .fontSize(TypeSize.caption)
      .fontWeight(FontWeights.title)
      .fontColor(fg)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .padding(edges(8, 8, 2, 2))
      .constraintSize({ minHeight: 24 })
      .borderRadius(7)
      .backgroundColor(bg)
  }

  @Builder
  progress(cell: string, wide: boolean) {
    Row({ space: Spacing.s2 }) {
      Stack({ alignContent: Alignment.Start }) {
        Column()
          .width('100%')
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.c().surfaceSunken)
        Column()
          .width(`${Math.round(this.fraction(cell) * 100)}%`)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.fraction(cell) >= 1 ? this.c().success : this.c().accent)
      }
      .width(wide ? undefined : 72)
      .layoutWeight(wide ? 1 : 0)
      Text(cell.trim())
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width(wide ? '100%' : undefined)
  }

  // Sheets

  @Builder
  editSheet() {
    Column({ space: Spacing.s3 }) {
      Text(this.editColumn >= 0 && this.editColumn < this.result.titles.length ?
        this.result.titles[this.editColumn] : '')
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
      InkTextField({
        value: this.editValue,
        focusFirst: true,
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.editValue = v;
        },
        onDone: () => this.saveCell()
      })
        .width('100%')
      Row({ space: Spacing.s2 }) {
        Blank()
        Button($r('app.string.cancel'), { type: ButtonType.Capsule })
          .backgroundColor(Color.Transparent)
          .fontColor(this.c().accent)
          .onClick(() => {
            this.editing = false;
          })
        Button($r('app.string.kn_save'), { type: ButtonType.Capsule })
          .backgroundColor(this.c().accent)
          .fontColor(this.c().onAccent)
          .onClick(() => this.saveCell())
      }
      .width('100%')
    }
    .padding(Spacing.s4)
    .width('100%')
  }

  @Builder
  addSheet() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.kn_new_card'))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
      InkTextField({
        value: this.newTitle,
        placeholder: $r('app.string.kn_untitled'),
        focusFirst: true,
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.newTitle = v;
        },
        onDone: () => this.addCard()
      })
        .width('100%')
      Row({ space: Spacing.s2 }) {
        Blank()
        Button($r('app.string.kn_create'), { type: ButtonType.Capsule })
          .backgroundColor(this.c().accent)
          .fontColor(this.c().onAccent)
          .enabled(this.newTitle.trim().length > 0)
          .onClick(() => this.addCard())
      }
      .width('100%')
    }
    .padding(Spacing.s4)
    .width('100%')
  }

  // The view's settings: in the `.base` file, or in memory for a block

  /** True for a `.base` file, whose view keeps its settings in its own keys. */
  private isFile(): boolean {
    return this.source.toLowerCase().endsWith('.base') && this.source.indexOf('#') < 0;
  }

  private readFile(): void {
    if (!this.isFile()) {
      this.baseText = '';
      return;
    }
    try {
      this.baseText = Knowledge.of(getContext(this)).openText(this.source).text();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'base file read failed: %{public}s', errorText(e));
      this.baseText = '';
    }
  }

  private baseFile(): BaseFile {
    return new BaseFile(this.baseText);
  }

  /** The open view's index in the file; -1 for a block or a view the file does not have. */
  private fileView(): number {
    return this.isFile() && this.baseText.length > 0 ? this.baseFile().viewIndex(this.viewName) : -1;
  }

  /** True when the view's settings are written into the file (and the core applies them). */
  private persisted(): boolean {
    return this.fileView() >= 0;
  }

  /** Rewrites the open view's keys in the file; the core then runs the query with them. */
  private editFile(change: (f: BaseFile) => void): void {
    const view = this.fileView();
    if (view < 0) {
      return;
    }
    const next = this.baseFile();
    change(next);
    if (next.text === this.baseText) {
      return;
    }
    try {
      const note = Knowledge.of(getContext(this)).openText(this.source);
      note.setText(next.text);
      note.save();
      this.baseText = next.text;
      bumpLibrary();
      this.reload();
    } catch (e) {
      this.fail(e);
    }
  }

  /** The filter chips: the file's "and" expressions these screens can show, or the block's. */
  private chips(): BaseFilterChip[] {
    if (!this.persisted()) {
      return this.memFilters;
    }
    const found = this.baseFile().filterExpressions(this.fileView());
    const expressions: string[] = found !== undefined ? found : [];
    const out: BaseFilterChip[] = [];
    for (const e of expressions) {
      const chip = BaseFilterChip.parse(e);
      if (chip !== undefined) {
        out.push(chip);
      }
    }
    return out;
  }

  /** False when the file's filters use `or`, `not` or nesting: they stay, and the filter button goes. */
  private canFilter(): boolean {
    return !this.persisted() || this.baseFile().filterExpressions(this.fileView()) !== undefined;
  }

  private canFilterColumn(i: number): boolean {
    const kind = this.kindAt(i);
    return kind !== ColumnKind.Name && kind !== ColumnKind.Progress && BaseFilterChip.canFilter(columnKey(this.columnAt(i)));
  }

  private fileSort(): BaseSortKey | undefined {
    return this.persisted() ? this.baseFile().sort(this.fileView()) : undefined;
  }

  private sortColumn(): number {
    if (!this.persisted()) {
      return this.memSort;
    }
    const s = this.fileSort();
    return s !== undefined ? columnOf(this.result.columns, s.property) : -1;
  }

  private sortDescending(): boolean {
    if (!this.persisted()) {
      return this.memDescending;
    }
    const s = this.fileSort();
    return s !== undefined && s.descending;
  }

  /** The column a table is grouped by, -1 when it is not. */
  private groupColumn(): number {
    if (this.kind !== 'table') {
      return -1;
    }
    if (!this.persisted()) {
      return this.memGroup;
    }
    const g = this.baseFile().groupBy(this.fileView());
    return g !== undefined && g.length > 0 ? columnOf(this.result.columns, g) : -1;
  }

  private sortBy(column: number, descending: boolean): void {
    if (this.persisted()) {
      const property = this.columnAt(column);
      this.editFile((f: BaseFile) => f.setSort(this.fileView(), property, descending));
      return;
    }
    this.memSort = column;
    this.memDescending = descending;
  }

  private groupBy(column: number): void {
    if (this.persisted()) {
      const property = column >= 0 ? columnKey(this.columnAt(column)) : undefined;
      this.editFile((f: BaseFile) => f.setGroupBy(this.fileView(), property));
      return;
    }
    this.memGroup = column;
  }

  private setChips(change: (now: string[]) => string[]): void {
    this.editFile((f: BaseFile) => {
      const now = f.filterExpressions(this.fileView());
      if (now !== undefined) {
        f.setFilterExpressions(this.fileView(), change(now));
      }
    });
  }

  private addFilter(column: number, value: string): void {
    const chip = chipFor(this.columnAt(column), this.kindAt(column), value);
    if (this.persisted()) {
      this.setChips((now: string[]) => now.indexOf(chip.expression()) >= 0 ? now : now.concat([chip.expression()]));
      return;
    }
    if (!this.memFilters.some((f: BaseFilterChip) => f.equals(chip))) {
      this.memFilters = this.memFilters.concat([chip]);
    }
  }

  /** A tap on a chip switches "is" and "is not" ("has" stays as it is). */
  private switchFilter(chip: BaseFilterChip): void {
    if (chip.op === FilterOp.Contains) {
      return;
    }
    const other = new BaseFilterChip(chip.property, chip.op === FilterOp.Equals ? FilterOp.NotEquals : FilterOp.Equals,
      chip.value);
    if (this.persisted()) {
      this.setChips((now: string[]) => now.map((e: string) => e === chip.expression() ? other.expression() : e));
      return;
    }
    this.memFilters = this.memFilters.map((f: BaseFilterChip) => f.equals(chip) ? other : f);
  }

  private removeFilter(chip: BaseFilterChip): void {
    if (this.persisted()) {
      this.setChips((now: string[]) => now.filter((e: string) => e !== chip.expression()));
      return;
    }
    this.memFilters = this.memFilters.filter((f: BaseFilterChip) => !f.equals(chip));
  }

  private toggleHidden(i: number): void {
    if (this.persisted()) {
      // A `.base` view shows the columns in its `order`: hiding takes one out.
      const key = this.columnAt(i);
      if (key.length === 0) {
        return;
      }
      if (this.hiddenKeys.indexOf(key) < 0) {
        this.hiddenKeys.push(key);
      }
      this.editFile((f: BaseFile) => {
        const view = this.fileView();
        const order = f.order(view);
        f.setOrder(view, (order.length > 0 ? order : this.result.columns).filter((c: string) => c !== key));
      });
      return;
    }
    this.hidden = this.hidden.indexOf(i) >= 0 ? this.hidden.filter((h: number) => h !== i) : this.hidden.concat([i]);
    if (this.memGroup === i) {
      this.memGroup = -1;
    }
  }

  /** Puts a property back at the end of the view's columns. */
  private showKey(key: string): void {
    this.editFile((f: BaseFile) => {
      const view = this.fileView();
      const order = f.order(view);
      const now = order.length > 0 ? order : this.result.columns;
      f.setOrder(view, now.indexOf(key) >= 0 ? now : now.concat([key]));
    });
  }

  private someHidden(): boolean {
    if (!this.persisted()) {
      return this.hidden.length > 0;
    }
    return this.hiddenKeys.some((key: string) => columnOf(this.result.columns, key) < 0);
  }

  /** The properties of the base's notes that its view does not show, for "Visible columns". */
  private readProperties(): void {
    if (!this.isFile()) {
      return;
    }
    const keys: string[] = [];
    const k = Knowledge.of(getContext(this));
    for (const r of this.result.rows.slice(0, PROPERTY_SAMPLE)) {
      try {
        noteProperties(k.openText(r.path).text()).forEach((p: NoteProperty) => {
          if (keys.indexOf(p.key) < 0) {
            keys.push(p.key);
          }
        });
      } catch (e) {
        // A note that cannot be read adds nothing.
      }
    }
    this.propertyKeys = keys;
    this.moreKeys = this.missingKeys(keys.concat(this.hiddenKeys));
  }

  private missingKeys(keys: string[]): string[] {
    return keys.filter((key: string, i: number) => keys.indexOf(key) === i && columnOf(this.result.columns, key) < 0 &&
      BaseFilterChip.canFilter(key));
  }

  private keyTitle(key: string): string {
    const k = columnKey(key);
    return k.length > 0 ? k.charAt(0).toUpperCase() + k.substring(1) : k;
  }

  // Data

  private widthKey(): string {
    return `base.widths.${this.source}#${this.viewName}`;
  }

  private columns(): Column2[] {
    return this.result.titles.map((t: string, i: number): Column2 => new Column2(i, t, `${i}:${t}`));
  }

  private cells(row: BaseRow): Cell[] {
    return row.cells.map((c: string, i: number): Cell => new Cell(i, cellText(c), `${i}`));
  }

  /** The rows shown: the core's (already filtered and sorted for a file), or the block's choices applied. */
  private shownRows(): BaseRow[] {
    if (this.persisted()) {
      return this.result.rows;
    }
    return filterByChips(this.result.rows, this.result.columns, this.memFilters, '');
  }

  private sortedRows(): BaseRow[] {
    const rows = this.shownRows();
    if (this.persisted() || this.memSort < 0) {
      return rows;
    }
    return sortByKind(rows, this.memSort, this.memDescending, this.kindAt(this.memSort));
  }

  /** The table's lines: the rows, under their group's heading when the table is grouped. */
  private tableLines(): TableLine[] {
    const rows = this.sortedRows();
    const g = this.groupColumn();
    if (g < 0) {
      return rows.map((r: BaseRow): TableLine => new TableLine(`r:${r.path}:${r.cells.join('|')}`, '', 0, r));
    }
    const out: TableLine[] = [];
    groupRows(rows, g, this.kindAt(g)).forEach((group: RowGroup) => {
      out.push(new TableLine(`g:${group.value}:${group.rows.length}`, group.value, group.rows.length, undefined));
      group.rows.forEach((r: BaseRow) => out.push(new TableLine(`r:${r.path}:${r.cells.join('|')}`, group.value, 0, r)));
    });
    return out;
  }

  private widthOf(i: number): number {
    return i < this.widths.length ? this.widths[i] : DEFAULT_WIDTH;
  }

  private unsupportedText(): string {
    const u = this.result.unsupported;
    return u !== undefined && u !== null ? u : '';
  }

  private coverUri(row: BaseRow): string {
    const c = row.cover ?? '';
    if (c.startsWith('http') || c.startsWith('file:')) {
      return c;
    }
    const root = libraryRootPath();
    return root.length > 0 ? `file://${root}/${c}` : c;
  }

  private useView(name: string): void {
    this.viewName = name;
    this.memSort = -1;
    this.memFilters = [];
    this.memGroup = -1;
    this.hidden = [];
    this.hiddenKeys = [];
    DeviceStore.put(getContext(this), `base.view.${this.source}`, name);
    this.reload();
    this.readProperties();
  }

  private resize(i: number, dx: number): void {
    const w = this.widths.slice();
    while (w.length <= i) {
      w.push(DEFAULT_WIDTH);
    }
    // In right-to-left layouts the column edge moves the other way.
    w[i] = Math.max(64, Math.min(800, this.resizeBase + (AppSettings.isRtl() ? -dx : dx)));
    this.widths = w;
  }

  private saveWidths(): void {
    DeviceStore.put(getContext(this), this.widthKey(), encodeWidths(this.widths));
  }

  private writable(): boolean {
    return !this.result.readOnly && (this.result.unsupported === undefined || this.result.unsupported === null);
  }

  private tapCell(row: BaseRow, i: number): void {
    this.hideTip();
    const col = this.columnAt(i);
    if (i === 0 || !this.writable() || !editableColumn(col)) {
      this.onOpenNote(row.path);
      return;
    }
    if (this.kindAt(i) === ColumnKind.Status) {
      // As Main's table: a tap moves the status on (Planned, Draft, In review, Done).
      const next = nextStatus(this.cellAt(row, i));
      try {
        Knowledge.of(getContext(this)).setNoteProperty(row.path, propertyOfColumn(col), next);
        bumpLibrary();
        promptAction.showToast({
          message: this.str($r('app.string.f3_status_set'), row.cells.length > 0 ? row.cells[0] : '', next),
          duration: Motion.toastHold
        });
      } catch (e) {
        this.fail(e);
      }
      return;
    }
    this.editRow = row.path;
    this.editColumn = i;
    this.editValue = i < row.cells.length ? cellText(row.cells[i]) : '';
    this.editing = true;
  }

  /** What a tap on a cell does, for screen readers. */
  private cellHint(i: number): string {
    if (i === 0 || !this.writable() || !editableColumn(this.columnAt(i))) {
      return '';
    }
    return this.str($r('app.string.f3_base_edit_cell'), this.titleAt(i));
  }

  private saveCell(): void {
    this.editing = false;
    const col = this.columnAt(this.editColumn);
    if (!editableColumn(col)) {
      return;
    }
    try {
      Knowledge.of(getContext(this)).setNoteProperty(this.editRow, propertyOfColumn(col), this.editValue);
      bumpLibrary();
    } catch (e) {
      this.fail(e);
    }
  }

  // Flow 11: "Tap a cell to change the property in the note itself", once.

  private offerTip(): void {
    if (this.tipShowing || this.kind !== 'table' || !this.isFile() || !this.writable() || this.result.rows.length === 0) {
      return;
    }
    if (DeviceSettings.tips.offer('baseCellEdit')) {
      this.tipShowing = true;
      clearTimeout(this.tipTimer);
      this.tipTimer = setTimeout(() => this.hideTip(), TIP_MS);
    }
  }

  private hideTip(): void {
    if (!this.tipShowing) {
      return;
    }
    clearTimeout(this.tipTimer);
    this.tipShowing = false;
    DeviceSettings.tips.dismiss();
  }

  // Kanban: moving cards (Views A4)

  private canMove(): boolean {
    return this.writable() && this.groupProp().length > 0;
  }

  private isDropTarget(gi: number): boolean {
    return this.dragPath.length > 0 && this.dragOver === gi && gi !== this.dragFrom;
  }

  /** The column the dragged card would go to, -1 while it is over its own or none. */
  private dropTarget(): number {
    return this.dragPath.length > 0 && this.dragOver >= 0 && this.dragOver !== this.dragFrom ? this.dragOver : -1;
  }

  /** "Drop to set Status to In review". */
  private dropText(): string {
    const groups = this.kanbanGroups();
    const t = this.dropTarget();
    const to = t >= 0 && t < groups.length ? this.groupName(groups[t]) : '';
    return this.str($r('app.string.f3_kanban_drop'), this.groupTitle(), to);
  }

  private endDrag(): void {
    this.dragPath = '';
    this.dragFrom = -1;
    this.dragOver = -1;
  }

  private dropInto(group: string): void {
    const path = this.dragPath;
    this.endDrag();
    const row = this.result.rows.find((r: BaseRow) => r.path === path);
    if (row !== undefined && !inGroup(row.group, group)) {
      this.moveTo(path, group);
    }
  }

  /** Writes the group's value into the note's property ("status: In review"). */
  private moveTo(path: string, group: string): void {
    const v = pickView(this.result.views, this.viewName);
    if (path.length === 0 || v === undefined || !this.writable()) {
      return;
    }
    const prop = groupProperty(v);
    if (prop.length === 0) {
      return;
    }
    try {
      Knowledge.of(getContext(this)).setNoteProperty(path, prop, group);
      bumpLibrary();
    } catch (e) {
      this.fail(e);
    }
  }

  private addCard(): void {
    const title = this.newTitle.trim();
    this.addingCard = false;
    if (title.length === 0) {
      return;
    }
    try {
      const item = Knowledge.of(getContext(this)).createNoteInGroup(this.source, this.viewName, this.newInGroup, title);
      bumpLibrary();
      this.onOpenNote(item.path);
    } catch (e) {
      this.fail(e);
    }
  }

  private kinds(): ColumnKind[] {
    return columnKinds(this.result.columns, this.result.rows);
  }

  private kindAt(i: number): ColumnKind {
    const k = this.kinds();
    return i >= 0 && i < k.length ? k[i] : ColumnKind.Text;
  }

  private titleAt(i: number): string {
    return i >= 0 && i < this.result.titles.length ? this.result.titles[i] : '';
  }

  private columnAt(i: number): string {
    return i >= 0 && i < this.result.columns.length ? this.result.columns[i] : '';
  }

  private cellAt(row: BaseRow, i: number): string {
    return i < row.cells.length ? row.cells[i] : '';
  }

  private isBlank(cell: string): boolean {
    const t = cell.trim();
    return t.length === 0 || t === '[]';
  }

  private isTagColumn(i: number): boolean {
    const c = this.columnAt(i).toLowerCase();
    return c === 'tags' || c === 'note.tags' || c === 'file.tags';
  }

  private kindIcon(kind: ColumnKind): string {
    switch (kind) {
      case ColumnKind.Name:
        return IconPaths.note;
      case ColumnKind.Status:
        return KIcons.check;
      case ColumnKind.Date:
        return KIcons.calendar;
      case ColumnKind.Progress:
        return KIcons.checklist;
      case ColumnKind.List:
        return IconPaths.tag;
      default:
        return IconPaths.text;
    }
  }

  private visibleColumns(): Column2[] {
    return this.columns().filter((col: Column2) => this.hidden.indexOf(col.index) < 0);
  }

  private visibleCells(row: BaseRow): Cell[] {
    return this.cells(row).filter((cell: Cell) => this.hidden.indexOf(cell.index) < 0);
  }

  private summaryText(i: number): string {
    const s: BaseSummary | undefined = summaryOf(this.kindAt(i), this.shownRows().map((r: BaseRow) => this.cellAt(r, i)));
    if (s === undefined) {
      return '';
    }
    const ctx = getContext(this);
    const rm = ctx.resourceManager;
    switch (s.kind) {
      case 'count':
        return plural(ctx, $r('app.plural.f3_sum_notes'), s.a);
      case 'distinct':
        return plural(ctx, $r('app.plural.f3_sum_values'), s.a);
      case 'done':
        return rm.getStringSync($r('app.string.f3_sum_done').id, s.a, s.b);
      case 'dates':
        return rm.getStringSync($r('app.string.f3_sum_dates').id, this.dateText(s.from), this.dateText(s.to));
      default:
        return rm.getStringSync($r('app.string.f3_sum_tasks').id, s.a, s.b);
    }
  }

  private dateText(cell: string): string {
    const iso = parseDate(cell);
    return iso.length > 0 ? shortDate(iso, langOf(AppSettings.languageTag()), new Date().getFullYear()) : cell;
  }

  private fraction(cell: string): number {
    const p = parseProgress(cell);
    return p !== undefined ? p[0] / p[1] : 0;
  }

  /** Main's TONE map: [chip background, chip text, kanban dot]; the theme's neutrals for others. */
  private statusTones(v: string): string[] {
    const dark = this.c().surface === inkColors(ConfigurationConstant.ColorMode.COLOR_MODE_DARK).surface;
    const tones = statusColors(v, dark);
    return tones.length > 0 ? tones : [this.c().surfaceSunken, this.c().onSurfaceMuted, this.c().outlineStrong];
  }

  private statusBg(v: string): string {
    return this.statusTones(v)[0];
  }

  private statusFg(v: string): string {
    return this.statusTones(v)[1];
  }

  private statusDot(v: string): string {
    return this.statusTones(v)[2];
  }

  private categoryBg(v: string): string {
    const t = categoryTone(v);
    return t === 0 ? this.c().accentContainer : (t === 1 ? this.c().successContainer :
      (t === 2 ? this.c().warningContainer : this.c().dangerContainer));
  }

  private categoryFg(v: string): string {
    const t = categoryTone(v);
    return t === 0 ? this.c().onAccentContainer : (t === 1 ? this.c().success : (t === 2 ? this.c().warning : this.c().danger));
  }

  private groupProp(): string {
    const v = pickView(this.result.views, this.viewName);
    return v !== undefined ? groupProperty(v) : '';
  }

  private groupIsStatus(): boolean {
    return isStatusKey(this.groupProp());
  }

  private groupTitle(): string {
    const g = this.groupProp();
    for (let i = 0; i < this.result.columns.length; i++) {
      if (propertyOfColumn(this.result.columns[i]) === g) {
        return this.titleAt(i);
      }
    }
    return g.length > 0 ? g.charAt(0).toUpperCase() + g.substring(1) : g;
  }

  /** A kanban column's name; "No value" for the notes without one. */
  private groupName(group: string): string {
    return group.length > 0 ? group : this.str($r('app.string.f3_no_value'));
  }

  private kanbanGroups(): string[] {
    return orderGroups(kanbanColumns(this.result), this.groupProp());
  }

  private groupRows(group: string): BaseRow[] {
    return this.sortedRows().filter((r: BaseRow) => inGroup(r.group, group));
  }

  private fields(): CardFields {
    return cardFields(this.kinds(), this.result.columns, this.groupProp());
  }

  private hasCardFields(): boolean {
    const f = this.fields();
    return f.chip >= 0 || f.date >= 0 || f.progress >= 0;
  }

  private cardCell(row: BaseRow, i: number): string {
    return i >= 0 ? this.cellAt(row, i).trim() : '';
  }

  private filterLabel(f: BaseFilterChip): string {
    const i = columnOf(this.result.columns, f.property);
    const title = i >= 0 ? this.titleAt(i) : this.keyTitle(f.property);
    switch (f.op) {
      case FilterOp.NotEquals:
        return this.str($r('app.string.f3_filter_is_not'), title);
      case FilterOp.Contains:
        return this.str($r('app.string.f3_filter_has'), title);
      default:
        return this.str($r('app.string.f3_filter_is'), title);
    }
  }

  private filterByLabel(title: string): string {
    return this.str($r('app.string.f3_col_filter'), title);
  }

  /** A string with its arguments ("Move to %s"). */
  private str(r: Resource, ...args: string[]): string {
    try {
      return getContext(this).resourceManager.getStringSync(r.id, ...args);
    } catch (e) {
      return '';
    }
  }

  private startNew(group: string): void {
    this.newInGroup = group;
    this.newTitle = '';
    this.addingCard = true;
  }

  private fail(e: Object): void {
    hilog.error(0x0000, 'Inkstead', 'base change failed: %{public}s', errorText(e));
    try {
      promptAction.showToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    } catch (err) {
      // Nothing more to do.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
