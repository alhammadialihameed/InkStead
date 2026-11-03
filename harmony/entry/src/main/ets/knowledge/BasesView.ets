// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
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
  propertyOfColumn,
  rowsInGroup,
  sortRows
} from './BasesLogic';
import { DeviceStore } from './DeviceStore';
import { KIcons } from './KnowledgeIcons';
import { Knowledge } from './KnowledgeCore';
import { BaseResult, BaseRow, BaseView } from 'libinkstead_ohos.so';
import { inkContextMenu, inkSheet } from '../design/SheetStyle';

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
      if (this.result.views.length > 1) {
        Scroll() {
          Row({ space: Spacing.s2 }) {
            ForEach(this.result.views, (v: BaseView) => {
              Row({ space: Spacing.s1 }) {
                InkIcon({ path: viewIcon(v.kind), color: this.viewName === v.name ? this.c().onAccentContainer :
                  this.c().onSurfaceMuted, iconSize: 16 })
                Text(v.name)
                  .fontSize(TypeSize.subhead)
                  .fontColor(this.viewName === v.name ? this.c().onAccentContainer : this.c().onSurface)
              }
              .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
              .borderRadius(Radius.full)
              .backgroundColor(this.viewName === v.name ? this.c().accentContainer : this.c().surfaceRaised)
              .onClick(() => this.useView(v.name))
            }, (v: BaseView) => v.name)
          }
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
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
          ForEach(this.columns(), (col: Column2) => {
            Stack({ alignContent: Alignment.End }) {
              Row({ space: Spacing.s1 }) {
                Text(col.title)
                  .fontSize(TypeSize.footnote)
                  .fontWeight(FontWeights.title)
                  .fontColor(this.c().onSurfaceMuted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                if (this.sortColumn === col.index) {
                  Text(this.ascending ? '↑' : '↓')
                    .fontSize(TypeSize.footnote)
                    .fontColor(this.c().accent)
                }
              }
              .width('100%')
              .height('100%')
              .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
              .onClick(() => this.sortBy(col.index))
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
                ForEach(this.cells(row), (cell: Cell) => {
                  Text(cell.text)
                    .fontSize(TypeSize.subhead)
                    .fontColor(cell.index === 0 ? this.c().accent : this.c().onSurface)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width(this.widthOf(cell.index))
                    .constraintSize({ minHeight: Size.hitTarget })
                    .padding(edges(Spacing.s2, Spacing.s2, Spacing.s1, Spacing.s1))
                    .onClick(() => this.tapCell(row, cell.index))
                }, (cell: Cell) => cell.key)
              }
              .border({ width: { bottom: 1 }, color: this.c().outline })
            }
          }, (row: BaseRow) => `${row.path}:${row.cells.join('|')}`)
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
      ForEach(kanbanColumns(this.result), (group: string) => {
        ListItem() {
          Column({ space: Spacing.s2 }) {
            Row() {
              Text(group.length > 0 ? group : '—')
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.title)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              Text(`${rowsInGroup(this.result, group).length}`)
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
            }
            .width('100%')
            List({ space: Spacing.s2 }) {
              ForEach(rowsInGroup(this.result, group), (row: BaseRow) => {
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
            if (!this.result.readOnly) {
              Text($r('app.string.kn_new_card'))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().accent)
                .height(Size.hitTarget)
                .onClick(() => {
                  this.newInGroup = group;
                  this.newTitle = '';
                  this.addingCard = true;
                })
            }
          }
          .width(KANBAN_WIDTH)
          .height('100%')
          .padding(Spacing.s2)
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceSunken)
          .onDrop((event: DragEvent, extra?: string) => this.dropInto(group))
        }
      }, (group: string) => `${group}:${rowsInGroup(this.result, group).length}`)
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
        .fontColor(this.c().onSurface)
        .maxLines(2)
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
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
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
      ForEach(kanbanColumns(this.result).filter((g: string) => g !== row.group), (g: string) => {
        MenuItem({ content: g.length > 0 ? g : '—' })
          .onClick(() => this.moveTo(row.path, g))
      }, (g: string) => g)
    }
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
    return this.sortColumn < 0 ? this.result.rows : sortRows(this.result.rows, this.sortColumn, this.ascending);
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
