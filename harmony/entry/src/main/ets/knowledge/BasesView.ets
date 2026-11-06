// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText, libraryRootPath } from '../core/CoreBridge';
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
import { DeviceStore } from './DeviceStore';
import { KIcons } from './KnowledgeIcons';
import { Knowledge } from './KnowledgeCore';
import { BaseResult, BaseRow, BaseView } from 'libinkstead_ohos.so';
import { inkContextMenu, inkSheet } from '../design/SheetStyle';
import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { plural } from '../study/StudyText';
import { langOf } from './Dates';
import {
  BaseFilter,
  BaseSummary,
  CardFields,
  cardFields,
  categoryTone,
  cellValues,
  ColumnKind,
  columnKinds,
  filterChoices,
  filterRows,
  initialOf,
  inGroup,
  nextStatus,
  isStatusKey,
  orderGroups,
  parseDate,
  parseProgress,
  shortDate,
  sortByKind,
  StatusTone,
  statusTone,
  summaryOf
} from './Flow3Logic';

const PAGE = 500;
const DEFAULT_WIDTH = 160;
const KANBAN_WIDTH = 280;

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
  return `\u2068${slash >= 0 ? path.substring(slash + 1) : path}\u2069`;
}

/**
 * A database view (MD-19, Q-MD-10): a `.base` file or a `base` block of a note, shown as a table
 * (fixed header, sort by column, editable property cells, column widths per device), a kanban
 * board (drag a card to another column to change its group property; columns run right to left
 * in Arabic), a list or cards. Expressions outside the supported subset show the notice and no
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
  @State sortColumn: number = -1;
  @State ascending: boolean = true;
  @State widths: number[] = [];
  @State editing: boolean = false;
  @State editRow: string = '';
  @State editColumn: number = -1;
  @State editValue: string = '';
  @State newInGroup: string = '';
  @State newTitle: string = '';
  @State addingCard: boolean = false;
  /** Flow 3, Views A3: filters and hidden columns of the open view (the core keeps the file as it is). */
  @State filters: BaseFilter[] = [];
  @State hidden: number[] = [];
  private dragPath: string = '';
  private resizeBase: number = DEFAULT_WIDTH;

  aboutToAppear(): void {
    this.viewName = DeviceStore.get(getContext(this), `base.view.${this.source}`, '');
    this.reload();
  }

  reload(): void {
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
  }

  build() {
    Column() {
      if (this.result.views.length > 0) {
        this.baseBar()
      }
      if (this.filters.length > 0) {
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
                  .fontColor(this.sortColumn === col.index ? this.c().accent : this.c().onSurfaceMuted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                InkIcon({ path: IconPaths.chevronDown, color: this.c().onSurfaceMuted, iconSize: 12 })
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
          ForEach(this.sortedRows(), (row: BaseRow) => {
            ListItem() {
              Row() {
                ForEach(this.visibleCells(row), (cell: Cell) => {
                  Row() {
                    this.cellView(row, cell.index)
                  }
                  .width(this.widthOf(cell.index))
                  .constraintSize({ minHeight: Size.hitTarget })
                  .padding(edges(Spacing.s2, Spacing.s2, Spacing.s1, Spacing.s1))
                  .onClick(() => this.tapCell(row, cell.index))
                }, (cell: Cell) => cell.key)
              }
              .border({ width: { bottom: 1 }, color: this.c().outline })
            }
          }, (row: BaseRow) => `${row.path}:${row.cells.join('|')}`)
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

  // Kanban

  @Builder
  kanban() {
    List({ space: Spacing.s3 }) {
      ForEach(this.kanbanGroups(), (group: string) => {
        ListItem() {
          Column({ space: Spacing.s2 }) {
            Row({ space: Spacing.s2 }) {
              Circle({ width: 8, height: 8 })
                .fill(this.groupIsStatus() ? this.statusDot(group) : this.c().outlineStrong)
              Text(group.length > 0 ? group : '—')
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.title)
                .fontColor(this.c().onSurface)
                .maxLines(1)
              Text(`${this.groupRows(group).length}`)
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
              Blank()
              if (!this.result.readOnly) {
                Button({ type: ButtonType.Circle }) {
                  InkIcon({ path: IconPaths.plus, color: this.c().onSurfaceMuted, iconSize: 18 })
                }
                .width(Size.hitTarget)
                .height(Size.hitTarget)
                .backgroundColor(Color.Transparent)
                .accessibilityText($r('app.string.f3_kanban_new_in', group.length > 0 ? group : '—'))
                .onClick(() => this.startNew(group))
              }
            }
            .width('100%')
            .padding({ left: Spacing.s2 })
            List({ space: Spacing.s2 }) {
              ForEach(this.groupRows(group), (row: BaseRow) => {
                ListItem() {
                  this.card(row)
                }
                .onDragStart((event: DragEvent, extra?: string): DragItemInfo => {
                  this.dragPath = row.path;
                  const info: DragItemInfo = { extraInfo: row.path };
                  return info;
                })
                .bindContextMenu(this.moveMenu(row), ResponseType.LongPress, inkContextMenu())
              }, (row: BaseRow) => `${row.path}:${row.group}`)
            }
            .layoutWeight(1)
            .width('100%')
          }
          .width(KANBAN_WIDTH)
          .height('100%')
          .padding(Spacing.s2)
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceSunken)
          .onDrop((event: DragEvent, extra?: string) => this.dropInto(group))
        }
      }, (group: string) => `${group}:${this.groupRows(group).length}`)
    }
    .listDirection(Axis.Horizontal)
    .layoutWeight(1)
    .width('100%')
    .padding(Spacing.s4)
    .id('baseKanban')
  }

  @Builder
  card(row: BaseRow) {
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
          this.card(row)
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

  @Builder
  moveMenu(row: BaseRow) {
    Menu() {
      ForEach(this.kanbanGroups().filter((g: string) => !inGroup(row.group, g)), (g: string) => {
        MenuItem({ content: g.length > 0 ? g : '—' })
          .onClick(() => this.moveTo(row.path, g))
      }, (g: string) => g)
    }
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
      if (this.kind === 'table' || this.kind === 'kanban') {
        Button({ type: ButtonType.Circle }) {
          InkIcon({ path: IconPaths.filter, color: this.filters.length > 0 ? this.c().onAccentContainer : this.c().onSurface, iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(this.filters.length > 0 ? this.c().accentContainer : Color.Transparent)
        .accessibilityText($r('app.string.f3_base_filter'))
        .bindMenu(this.filterMenu())
        .id('baseFilter')
      }
      if (this.kind === 'table') {
        Button({ type: ButtonType.Circle }) {
          InkIcon({ path: IconPaths.eye, color: this.hidden.length > 0 ? this.c().onAccentContainer : this.c().onSurface, iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(this.hidden.length > 0 ? this.c().accentContainer : Color.Transparent)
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
          ForEach(this.filters, (f: BaseFilter, i: number) => {
            Row({ space: 4 }) {
              Text() {
                Span(this.filterLabel(f))
                  .fontColor(this.c().onSurfaceMuted)
                Span(` ${f.value}`)
                  .fontColor(this.c().accent)
                  .fontWeight(FontWeights.title)
              }
              .fontSize(TypeSize.caption)
              .onClick(() => this.switchFilter(i))
              Button({ type: ButtonType.Circle }) {
                InkIcon({ path: IconPaths.close, color: this.c().onSurfaceMuted, iconSize: 12 })
              }
              .width(32)
              .height(32)
              .backgroundColor(Color.Transparent)
              .accessibilityText($r('app.string.f3_filter_remove'))
              .onClick(() => this.removeFilter(i))
            }
            .padding({ left: 10 })
            .borderRadius(8)
            .backgroundColor(this.c().surfaceRaised)
            .border({ width: 1, color: this.c().outline })
          }, (f: BaseFilter, i: number) => `${i}:${f.column}:${f.value}:${f.negate}`)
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
      ForEach(this.columns().filter((col: Column2) => this.kindAt(col.index) !== ColumnKind.Name &&
        this.kindAt(col.index) !== ColumnKind.Progress), (col: Column2) => {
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
    }
  }

  @Builder
  headerMenu(column: number) {
    Menu() {
      MenuItem({ content: $r('app.string.f3_col_sort_az') })
        .onClick(() => {
          this.sortColumn = column;
          this.ascending = true;
        })
      MenuItem({ content: $r('app.string.f3_col_sort_za') })
        .onClick(() => {
          this.sortColumn = column;
          this.ascending = false;
        })
      if (this.kindAt(column) !== ColumnKind.Name && this.kindAt(column) !== ColumnKind.Progress) {
        MenuItem({
          content: this.filterByLabel(this.titleAt(column)),
          builder: (): void => this.valuesMenu(column)
        })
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
      TextInput({ text: this.editValue })
        .width('100%')
        .defaultFocus(true)
        .onChange((v: string) => {
          this.editValue = v;
        })
        .onSubmit(() => this.saveCell())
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
      TextInput({ text: this.newTitle, placeholder: $r('app.string.kn_untitled') })
        .width('100%')
        .defaultFocus(true)
        .onChange((v: string) => {
          this.newTitle = v;
        })
        .onSubmit(() => this.addCard())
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

  private sortedRows(): BaseRow[] {
    const rows = this.shownRows();
    return this.sortColumn < 0 ? rows : sortByKind(rows, this.sortColumn, !this.ascending, this.kindAt(this.sortColumn));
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
    this.sortColumn = -1;
    this.filters = [];
    this.hidden = [];
    DeviceStore.put(getContext(this), `base.view.${this.source}`, name);
    this.reload();
  }

  private sortBy(i: number): void {
    if (this.sortColumn === i) {
      this.ascending = !this.ascending;
    } else {
      this.sortColumn = i;
      this.ascending = true;
    }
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

  private tapCell(row: BaseRow, i: number): void {
    const col = i < this.result.columns.length ? this.result.columns[i] : '';
    if (i === 0 || this.result.readOnly || !editableColumn(col)) {
      this.onOpenNote(row.path);
      return;
    }
    if (this.kindAt(i) === ColumnKind.Status) {
      // As Main's table: a tap moves the status on (Planned, Draft, In review, Done).
      const next = nextStatus(this.cellAt(row, i));
      try {
        Knowledge.of(getContext(this)).setNoteProperty(row.path, propertyOfColumn(col), next);
        bumpLibrary();
        promptAction.showToast({ message: `${row.cells.length > 0 ? row.cells[0] : ''}: ${next}`, duration: Motion.toastHold });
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

  private saveCell(): void {
    this.editing = false;
    const col = this.editColumn < this.result.columns.length ? this.result.columns[this.editColumn] : '';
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

  private dropInto(group: string): void {
    this.moveTo(this.dragPath, group);
    this.dragPath = '';
  }

  private moveTo(path: string, group: string): void {
    const v = pickView(this.result.views, this.viewName);
    if (path.length === 0 || v === undefined || this.result.readOnly) {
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
    return i < k.length ? k[i] : ColumnKind.Text;
  }

  private titleAt(i: number): string {
    return i < this.result.titles.length ? this.result.titles[i] : '';
  }

  private cellAt(row: BaseRow, i: number): string {
    return i < row.cells.length ? row.cells[i] : '';
  }

  private isBlank(cell: string): boolean {
    const t = cell.trim();
    return t.length === 0 || t === '[]';
  }

  private isTagColumn(i: number): boolean {
    const c = i < this.result.columns.length ? this.result.columns[i].toLowerCase() : '';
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

  private shownRows(): BaseRow[] {
    return filterRows(this.result.rows, this.filters, '');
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

  /** Main's TONE map: [chip background, chip text, kanban dot], light and dark; '' for others. */
  private statusTones(v: string): string[] {
    const dark = this.c().surface === inkColors(ConfigurationConstant.ColorMode.COLOR_MODE_DARK).surface;
    switch (statusTone(v)) {
      case StatusTone.Planned:
        return dark ? ['#263031', '#E5EDED', '#7B8E90'] : ['#E9EEEE', '#152022', '#9AA9AB'];
      case StatusTone.Draft:
        return dark ? ['#3A2908', '#F3C86E', '#E0A93A'] : ['#FBEDD0', '#5C3B00', '#D99A1E'];
      case StatusTone.Review:
        return dark ? ['#172A47', '#ADC6F2', '#6F95DA'] : ['#DDE7F7', '#173A73', '#3F6FC4'];
      case StatusTone.Done:
        return dark ? ['#143220', '#9AD8AC', '#4CBB6C'] : ['#DCEFE0', '#14462A', '#2A9D4B'];
      default:
        return [this.c().surfaceSunken, this.c().onSurfaceMuted, this.c().outlineStrong];
    }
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

  private kanbanGroups(): string[] {
    return orderGroups(kanbanColumns(this.result), this.groupProp());
  }

  private groupRows(group: string): BaseRow[] {
    return this.shownRows().filter((r: BaseRow) => inGroup(r.group, group));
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

  private filterLabel(f: BaseFilter): string {
    const rm = getContext(this).resourceManager;
    return rm.getStringSync((f.negate ? $r('app.string.f3_filter_is_not') : $r('app.string.f3_filter_is')).id,
      this.titleAt(f.column));
  }

  private filterByLabel(title: string): string {
    return getContext(this).resourceManager.getStringSync($r('app.string.f3_col_filter').id, title);
  }

  private addFilter(column: number, value: string): void {
    if (this.filters.some((f: BaseFilter) => f.column === column && f.value === value)) {
      return;
    }
    this.filters = this.filters.concat([new BaseFilter(column, value, false)]);
  }

  private switchFilter(i: number): void {
    const out = this.filters.slice();
    out[i] = new BaseFilter(out[i].column, out[i].value, !out[i].negate);
    this.filters = out;
  }

  private removeFilter(i: number): void {
    this.filters = this.filters.filter((f: BaseFilter, j: number) => j !== i);
  }

  private toggleHidden(i: number): void {
    this.hidden = this.hidden.indexOf(i) >= 0 ? this.hidden.filter((h: number) => h !== i) : this.hidden.concat([i]);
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
