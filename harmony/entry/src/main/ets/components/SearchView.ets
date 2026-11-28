// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem, SearchResults, SourceHit, TagCount } from 'libinkstead_ohos.so';
import { edges, isolate, SnippetRun, snippetRuns } from '../common/Format';
import { appLibrary, errorText, libraryRootPath } from '../core/CoreBridge';
import { clearHitInk, hitInkOf, HitInkShape, HitInkView } from '../search/HitInk';
import { LibraryApi } from '../core/LibraryApi';
import { AppSettings } from '../common/AppSettings';
import { Breakpoints } from '../common/Breakpoints';
import { inkSheet } from '../design/SheetStyle';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import {
  GROUP_SHOWN,
  groupHits,
  HitPlace,
  HitTarget,
  placeOf,
  SEARCH_TABS,
  SearchGroup,
  SearchTab,
  setSearchJump,
  tabById,
  targetOf
} from '../search/SearchModel';
import { notebookPlaces, NotebookPlaces, placeHits } from '../search/NotebookPictures';
import { InkIcon } from './InkIcon';
import { iconForKind } from './LibraryView';
import { EmptyState } from './Overlays';
import { shownName } from '../encryption/AppLockView';
import { aiTextMenu } from '../ai/AiTextMenu';
import {
  InkButton, InkButtonVariant, InkFilterMenuChip, InkFilterValue, inkPanelShadow, InkQuickSwitcherLook, InkSearchField,
  InkSelection, InkSettingsGroup, InkSettingsRow, InkSettingsRowKind
} from 'inkdesign';

const DEBOUNCE_MS = 80;
const SEARCH_LIMIT = 200;
const SWITCH_LIMIT = 12;

/** A kind filter chip and the query text it adds (ORG-10). */
class KindChip {
  id: string;
  label: Resource;
  filter: string;

  constructor(id: string, label: Resource, filter: string) {
    this.id = id;
    this.label = label;
    this.filter = filter;
  }
}

const KIND_CHIPS: KindChip[] = [
  new KindChip('all', $r('app.string.filter_all'), ''),
  new KindChip('note', $r('app.string.filter_notes'), 'type:note'),
  new KindChip('notebook', $r('app.string.filter_notebooks'), 'type:notebook'),
  new KindChip('file', $r('app.string.filter_files'), 'type:file')
];

/** A hit with its snippet split for highlighting. */
class HitLine {
  hit: SourceHit;
  runs: SnippetRun[];
  key: string;

  constructor(hit: SourceHit, index: number) {
    this.hit = hit;
    this.runs = snippetRuns(hit.snippet);
    this.key = `${index}|${hit.source}|${hit.line}|${hit.page ?? -1}|${hit.atMs ?? -1}`;
  }
}

/** One item's rows: its hits, the ones shown, and how many more there are. */
class GroupRow {
  group: SearchGroup;
  lines: HitLine[];
  more: number;

  constructor(group: SearchGroup, expanded: boolean) {
    this.group = group;
    const shown = expanded ? group.hits : group.hits.slice(0, GROUP_SHOWN);
    this.lines = shown.filter((h: SourceHit) => !(h.source === 'title' && h.snippet.length === 0))
      .map((h: SourceHit, i: number) => new HitLine(h, i));
    this.more = group.hits.length - shown.length;
  }
}

function tabLabel(id: string): Resource {
  switch (id) {
    case 'handwriting':
      return $r('app.string.search_tab_handwriting');
    case 'audio':
      return $r('app.string.search_tab_audio');
    case 'pdf':
      return $r('app.string.search_tab_pdf');
    case 'typed':
      return $r('app.string.search_tab_typed');
    case 'scans':
      return $r('app.string.search_tab_scans');
    default:
      return $r('app.string.search_tab_all');
  }
}

/** "Handwriting, p. 3", "Audio, 16:44", "Scan, photo", "PDF, p. 113", "Text, line 14". */
function placeLabel(hit: SourceHit): Resource {
  const p: HitPlace = placeOf(hit);
  switch (p.kind) {
    case 'handwriting':
      return p.num > 0 ? $r('app.string.search_place_handwriting_page', p.num) : $r('app.string.search_tab_handwriting');
    case 'scan':
      return p.num > 0 ? $r('app.string.search_place_scan_page', p.num) : $r('app.string.search_place_scan_photo');
    case 'pdf':
      return p.num > 0 ? $r('app.string.search_place_pdf_page', p.num) : $r('app.string.search_tab_pdf');
    case 'audio':
      return $r('app.string.search_place_audio', p.time);
    case 'text':
      return $r('app.string.search_place_text_line', p.num);
    default:
      return $r('app.string.search_place_name');
  }
}

function sourceIcon(hit: SourceHit): string {
  switch (hit.source) {
    case 'handwriting':
      return IconPaths.pencil;
    case 'transcript':
      return IconPaths.waveform;
    case 'scan':
      return IconPaths.scan;
    case 'text':
      return IconPaths.text;
    default:
      return iconForKind(hit.kind);
  }
}

/**
 * ORG-08 to ORG-10 and AUD-14 (design flow 5): one field with the query syntax of the core
 * (words, "phrase", OR, -word, tag:, path:, type: (kind: is read too), title:, in:handwriting, in:audio, in:pdf),
 * source tabs with counts, kind chips, and results grouped per item with where each hit is. A
 * hit opens where it was found. Results update as you type, after a short pause.
 */
@Component
export struct SearchView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('runSearch') libraryVersion: number = 0;
  /** Flow 5: pages the background queue read; the results fill in and the count goes down. */
  @StorageProp('inkstead.handwritingFinished') @Watch('refreshSearch') handwritingFinished: number = 0;
  @StorageProp('inkstead.handwritingPause') handwritingPause: string = '';
  @StorageProp('inkstead.handwritingClosed') handwritingClosed: number = 0;
  /** Pages with pictures the queue still has to read; the core's count has only handwriting. */
  @StorageProp('inkstead.picturePagesWaiting') picturePages: number = 0;
  @State query: string = '';
  /** Flow 4 P5: a reader's Look up › Search my notes ("<time>\n<words>"). */
  @StorageProp('inkstead.searchFor') @Watch('onSearchFor') searchFor: string = '';
  @State kind: string = 'all';
  /** Flow 5 R8 (Ali, 26 Nov 2026): Folder and Tag filters beside Kind (Source is the tabs); one value each, since
   *  several of one kind narrow together in the core. */
  @State folderPaths: string[] = [];
  @State folderPick: string = '';
  @State tagNames: string[] = [];
  @State tagPick: string = '';
  /** Flow 5 R9: on a phone the filters are one Filters sheet, with Clear all and Show N results. */
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.LG;
  @State filtersSheet: boolean = false;
  @State tab: string = 'all';
  @State hits: SourceHit[] = [];
  @State rows: GroupRow[] = [];
  @State pendingPages: number = 0;
  @State searched: boolean = false;
  @State expanded: string[] = [];
  @State areaWidth: number = 0;
  /** Opens the hit's item; `line` is the matched line (0-based) for notes, the page for PDFs. */
  onOpenHit: (path: string, line: number) => void = () => {
  };
  private timer: number = -1;

  aboutToDisappear(): void {
    clearTimeout(this.timer);
  }

  aboutToAppear(): void {
    this.loadFilters();
    this.onSearchFor();
  }

  private loadFilters(): void {
    try {
      const api = LibraryApi.of(getContext(this));
      this.folderPaths = api.allFolders({ field: 'name', ascending: true, foldersFirst: true })
        .map((f: LibraryItem) => f.path);
      this.tagNames = api.tags().map((t: TagCount) => t.tag);
    } catch (e) {
      this.folderPaths = [];
      this.tagNames = [];
    }
  }

  private activeFilters(): number {
    return (this.kind !== 'all' ? 1 : 0) + (this.folderPick.length > 0 ? 1 : 0) + (this.tagPick.length > 0 ? 1 : 0);
  }

  /** R9: Kind, Folder and Tag in one sheet; each choice applies at once, Show N results closes it. */
  @Builder
  filtersSheetContent() {
    Column({ space: Spacing.s4 }) {
      Scroll() {
        Column({ space: Spacing.s3 }) {
          InkSettingsGroup({ header: $r('app.string.search_filter_kind'), rows: (): void => this.kindRows() })
          if (this.folderPaths.length > 0) {
            InkSettingsGroup({ header: $r('app.string.search_filter_folder'), rows: (): void => this.folderRows() })
          }
          if (this.tagNames.length > 0) {
            InkSettingsGroup({ header: $r('app.string.search_filter_tag'), rows: (): void => this.tagRows() })
          }
        }
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      Row({ space: Spacing.s3 }) {
        InkButton({
          label: $r('app.string.search_clear_all'),
          variant: InkButtonVariant.QUIET,
          available: this.activeFilters() > 0,
          controlId: 'searchFiltersClear',
          onTap: () => {
            this.kind = 'all';
            this.folderPick = '';
            this.tagPick = '';
            this.runSearch();
          }
        })
        Blank()
        InkButton({
          label: $r('app.string.search_show_results', this.hits.length.toLocaleString(AppSettings.localeTag())),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'searchFiltersShow',
          onTap: () => {
            this.filtersSheet = false;
          }
        })
      }
      .width('100%')
    }
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s6))
    .height('100%')
    .id('searchFiltersSheet')
  }

  @Builder
  kindRows() {
    ForEach(KIND_CHIPS, (chip: KindChip, i: number) => {
      InkSettingsRow({
        kind: InkSettingsRowKind.CHOICE,
        title: chip.label,
        on: this.kind === chip.id,
        group: 'searchKind',
        divider: i < KIND_CHIPS.length - 1,
        controlId: `filterKind-${chip.id}`,
        onTap: () => {
          this.kind = chip.id;
          this.runSearch();
        }
      })
    }, (chip: KindChip) => `${chip.id}|${this.kind === chip.id}`)
  }

  @Builder
  folderRows() {
    ForEach(this.folderPaths, (f: string, i: number) => {
      InkSettingsRow({
        kind: InkSettingsRowKind.CHOICE,
        title: f,
        on: this.folderPick === f,
        group: 'searchFolder',
        divider: i < this.folderPaths.length - 1,
        onTap: () => {
          this.folderPick = this.folderPick === f ? '' : f;
          this.runSearch();
        }
      })
    }, (f: string) => `${f}|${this.folderPick === f}`)
  }

  @Builder
  tagRows() {
    ForEach(this.tagNames, (t: string, i: number) => {
      InkSettingsRow({
        kind: InkSettingsRowKind.CHOICE,
        title: `#${t}`,
        on: this.tagPick === t,
        group: 'searchTag',
        divider: i < this.tagNames.length - 1,
        onTap: () => {
          this.tagPick = this.tagPick === t ? '' : t;
          this.runSearch();
        }
      })
    }, (t: string) => `${t}|${this.tagPick === t}`)
  }

  /** The query the filters add: type:, "path:…" and tag:. */
  private filterTerms(): string {
    const chip = KIND_CHIPS.find((k: KindChip) => k.id === this.kind);
    const terms: string[] = [];
    if (chip !== undefined && chip.filter.length > 0) {
      terms.push(chip.filter);
    }
    if (this.folderPick.length > 0) {
      terms.push(`"path:${this.folderPick}"`);
    }
    if (this.tagPick.length > 0) {
      terms.push(`tag:${this.tagPick}`);
    }
    return terms.join(' ');
  }

  /** The words a reader asked for, if they were asked for just now. */
  onSearchFor(): void {
    const cut = this.searchFor.indexOf('\n');
    if (cut < 0 || Date.now() - Number(this.searchFor.substring(0, cut)) > 10000) {
      return;
    }
    this.query = this.searchFor.substring(cut + 1);
    this.runSearch();
  }

  build() {
    Column() {
      InkSearchField({
        value: this.query,
        placeholder: $r('app.string.search_placeholder_everywhere'),
        controlId: 'searchField',
        focusFirst: true,
        editMenu: aiTextMenu(),
        onQuery: (value: string) => {
          this.query = value;
          this.schedule();
        },
        onSearch: () => this.runSearch()
      })
        .margin(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))

      if (this.hits.length > 0) {
        // The source tabs on one sunken track, the open one raised.
        Scroll() {
          Row() {
            Row({ space: Spacing.s1 }) {
              ForEach(SEARCH_TABS, (t: SearchTab) => {
                Row({ space: 6 }) {
                  Text(this.tabText(t.id))
                    .fontSize(TypeSize.subhead)
                    .fontWeight(FontWeights.headline)
                    .fontColor(this.c().onSurface)
                  Text(`${t.count(this.hits)}`)
                    .fontSize(TypeSize.subhead)
                    .fontWeight(500)
                    .fontColor(this.c().onSurfaceMuted)
                }
                .height(36)
                .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
                .borderRadius(Radius.m)
                .backgroundColor(this.tab === t.id ? this.c().surfaceRaised : Color.Transparent)
                .border(InkSelection.edge(this.c(), this.tab === t.id))
                .responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
                .shadow(inkPanelShadow(this.tab !== t.id, 3))
                .opacity(t.count(this.hits) > 0 || t.id === 'all' || this.tab === t.id ? 1 : 0.5)
                .accessibilityText($r('app.string.search_tab_count', this.tabText(t.id), t.count(this.hits)))
                .accessibilitySelected(this.tab === t.id)
                .onClick(() => {
                  this.tab = t.id;
                  this.expanded = [];
                  this.regroup();
                })
                .id(`tab-${t.id}`)
              }, (t: SearchTab) => `${t.id}:${this.tab === t.id}`)
            }
            .padding(Spacing.s1)
            .borderRadius(13)
            .backgroundColor(this.c().surfaceSunken)
          }
          .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      if (Breakpoints.isPhone(this.breakpoint)) {
        Row() {
          InkButton({
            label: this.activeFilters() > 0 ?
              $r('app.string.search_filters_count', this.activeFilters().toLocaleString(AppSettings.localeTag())) :
              $r('app.string.search_filters'),
            variant: this.activeFilters() > 0 ? InkButtonVariant.PRIMARY : InkButtonVariant.SECONDARY,
            controlId: 'searchFilters',
            onTap: () => {
              this.filtersSheet = true;
            }
          })
        }
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
      } else {
      // Kind chips, then Folder and Tag (R8); the row scrolls when they don't fit.
      Scroll() {
      Row({ space: Spacing.s2 }) {
        ForEach(KIND_CHIPS, (chip: KindChip) => {
          Text(chip.label)
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.caption)
            .fontColor(this.kind === chip.id ? this.c().onAccentContainer : this.c().onSurface)
            .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1 + 2, Spacing.s1 + 2))
            .borderRadius(Radius.full)
            .backgroundColor(this.kind === chip.id ? this.c().accentContainer : this.c().surfaceSunken)
            .border(InkSelection.controlEdge(this.c(), this.kind === chip.id))
            .responseRegion([{ x: 0, y: -10, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
            .accessibilitySelected(this.kind === chip.id)
            .onClick(() => {
              this.kind = chip.id;
              this.runSearch();
            })
        }, (chip: KindChip) => chip.id)
        if (this.folderPaths.length > 0) {
          InkFilterMenuChip({
            name: $r('app.string.search_filter_folder'),
            values: this.folderPaths.map((f: string) => new InkFilterValue(f, -1, f === this.folderPick)),
            controlId: 'searchFolderFilter',
            onToggle: (i: number, checked: boolean) => {
              this.folderPick = checked ? this.folderPaths[i] : '';
              this.runSearch();
            },
            onClear: () => {
              this.folderPick = '';
              this.runSearch();
            }
          })
        }
        if (this.tagNames.length > 0) {
          InkFilterMenuChip({
            name: $r('app.string.search_filter_tag'),
            values: this.tagNames.map((t: string) => new InkFilterValue(`#${t}`, -1, t === this.tagPick)),
            controlId: 'searchTagFilter',
            onToggle: (i: number, checked: boolean) => {
              this.tagPick = checked ? this.tagNames[i] : '';
              this.runSearch();
            },
            onClear: () => {
              this.tagPick = '';
              this.runSearch();
            }
          })
        }
      }
      .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      }

      if (this.waitingPages() > 0) {
        Text() {
          Span($r('app.plural.search_pending_pages', this.waitingPages(), this.waitingPages()))
          if (this.pausedReason() !== undefined) {
            Span(' ')
            Span(this.pausedReason() as Resource)
          }
        }
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurface)
          .width('100%')
          .padding(edges(Spacing.s3, Spacing.s3, 10, 10))
          .margin(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
          .borderRadius(12)
          .backgroundColor(this.c().warningContainer)
          .id('searchPending')
      }

      // Locked and encrypted notebooks are not read for search.
      if (this.handwritingClosed > 0 && this.query.trim().length > 0) {
        Row({ space: 10 }) {
          InkIcon({ path: IconPaths.lock, color: this.c().onSurfaceMuted, iconSize: 16 })
            .accessibilityLevel('no')
          Text($r('app.string.search_queue_locked_note'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
        }
        .width('100%')
        .padding(edges(Spacing.s4 + Spacing.s3, Spacing.s4, 0, Spacing.s2))
        .accessibilityGroup(true)
        .id('searchLocked')
      }

      if (this.query.trim().length === 0) {
        EmptyState({ icon: IconPaths.search, message: $r('app.string.search_hint_everywhere') })
      } else if (this.searched && this.rows.length === 0) {
        EmptyState({
          icon: IconPaths.search,
          message: this.hits.length > 0 ? $r('app.string.search_nothing_in_tab') :
            $r('app.string.search_nothing', this.query.trim()),
          secondaryLabel: this.hits.length > 0 ? $r('app.string.search_tab_all') :
            (this.kind !== 'all' ? $r('app.string.clear_filters') : ''),
          onSecondary: () => {
            if (this.hits.length > 0) {
              this.tab = 'all';
              this.regroup();
              return;
            }
            this.kind = 'all';
            this.runSearch();
          }
        })
      } else {
        // The items as cards in two columns on a wide screen, each filled in turn like the
        // prototype's.
        Scroll() {
          Row({ space: 14 }) {
            ForEach(this.columnIndexes(), (column: number) => {
              Column({ space: 14 }) {
                ForEach(this.rows.filter((_: GroupRow, i: number) => i % this.columnIndexes().length === column), (row: GroupRow) => {
                  this.groupRow(row)
                }, (row: GroupRow) => `${row.group.path}|${row.lines.length}|${row.more}|${this.tab}`)
              }
              .layoutWeight(1)
            }, (column: number) => `${column}/${this.columnIndexes().length}`)
          }
          .alignItems(VerticalAlign.Top)
          .width('100%')
          .padding(edges(28, 28, Spacing.s3, Spacing.s3))
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Auto)
        .id('searchResults')
      }
    }
    .width('100%')
    .layoutWeight(1)
    .onAreaChange((_: Area, area: Area) => {
      this.areaWidth = Number(area.width);
    })
    .bindSheet($$this.filtersSheet, this.filtersSheetContent(), inkSheet({
      height: SheetSize.MEDIUM,
      title: { title: $r('app.string.search_filters') },
      onDisappear: () => {
        this.filtersSheet = false;
      }
    }))
  }

  private columnIndexes(): number[] {
    return this.areaWidth >= 700 ? [0, 1] : [0];
  }

  @Builder
  groupRow(row: GroupRow) {
    Column({ space: 6 }) {
      Row({ space: 10 }) {
        Stack() {
          InkIcon({ path: iconForKind(row.group.kind), color: this.c().accent, iconSize: 18 })
        }
        .width(34)
        .height(34)
        .borderRadius(Radius.m)
        .backgroundColor(this.c().accentContainer)
        Column({ space: 2 }) {
          Text(row.group.title)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(isolate(row.group.path))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (row.more > 0) {
          Text($r('app.plural.search_more', row.more, row.more))
            .fontSize(TypeSize.footnote)
            .fontWeight(500)
            .fontColor(this.c().accent)
            .onClick(() => {
              this.expanded = this.expanded.concat([row.group.path]);
              this.regroup();
            })
        }
      }
      .width('100%')
      .margin({ bottom: Spacing.s1 })
      .onClick(() => this.open(row.group.hits[0]))
      .id(`hit-${row.group.title}`)

      ForEach(row.lines, (line: HitLine) => {
        this.hitLine(line)
      }, (line: HitLine) => line.key)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: Radius.l })
  }

  @Builder
  hitLine(line: HitLine) {
    Column({ space: Spacing.s1 }) {
      Row({ space: Spacing.s1 }) {
        InkIcon({ path: sourceIcon(line.hit), color: this.c().accent, iconSize: 14 })
        Text(placeLabel(line.hit))
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.caption)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      }
      // Search A1: a handwriting hit shows its ink, where the core gave the words a place.
      if (this.inkOf(line.hit) !== undefined) {
        HitInkView({
          shape: this.inkOf(line.hit) as HitInkShape,
          label: line.hit.snippet.split('\u0002').join('').split('\u0003').join(''),
          ring: this.c().onSurface
        })
      }
      if (line.runs.length > 0) {
        Text() {
          ForEach(line.runs, (run: SnippetRun, i: number) => {
            // Dark ink on the highlighter's yellow in every theme, for contrast.
            Span(run.text)
              .fontColor(run.hit ? Ink.inkBlack : this.c().onSurface)
              .fontWeight(run.hit ? FontWeights.headline : FontWeights.body)
              .textBackgroundStyle({
                color: run.hit ? Ink.hlYellow : Color.Transparent,
                radius: 3
              })
          }, (run: SnippetRun, i: number) => `${i}`)
        }
        .fontSize(TypeSize.subhead)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (line.hit.likely) {
        Text($r('app.string.search_likely_reading'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(10, 10, Spacing.s2, Spacing.s2))
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surface)
    .onClick(() => this.open(line.hit))
  }

  private inkOf(hit: SourceHit): HitInkShape | undefined {
    if (hit.source !== 'handwriting') {
      return undefined;
    }
    try {
      return hitInkOf(appLibrary(getContext(this)), hit);
    } catch (e) {
      return undefined;
    }
  }

  private tabText(id: string): string {
    try {
      return getContext(this).resourceManager.getStringSync(tabLabel(id).id);
    } catch (e) {
      return id;
    }
  }

  /** Opens the hit where it was found; a notebook takes the jump when it opens. */
  private open(hit: SourceHit): void {
    const t: HitTarget = targetOf(hit);
    setSearchJump(t.jump);
    this.onOpenHit(t.path, t.line);
  }

  private schedule(): void {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.runSearch(), DEBOUNCE_MS);
  }

  private regroup(): void {
    const tab = tabById(this.tab);
    this.rows = groupHits(tab.filter(this.hits)).map((g: SearchGroup) =>
      new GroupRow(g, this.expanded.indexOf(g.path) >= 0));
  }

  /** Why the count stands still, when the reason lasts. */
  private pausedReason(): Resource | undefined {
    if (this.handwritingPause === 'recording') {
      return $r('app.string.search_queue_paused_recording');
    }
    if (this.handwritingPause === 'powerSave') {
      return $r('app.string.search_queue_paused_power_save');
    }
    if (this.handwritingPause === 'hot') {
      return $r('app.string.search_queue_paused_hot');
    }
    if (this.handwritingPause === 'waitsForCharger') {
      return $r('app.string.search_queue_paused_waits_for_charger');
    }
    return undefined;
  }

  /** Pages finished in the background: the same search again, keeping the items opened with "N more". */
  refreshSearch(): void {
    // Pages read again may have new word places.
    clearHitInk();
    if (this.query.trim().length === 0) {
      return;
    }
    const expanded = this.expanded;
    this.runSearch();
    this.expanded = expanded;
    this.regroup();
  }

  runSearch(): void {
    const q = this.query.trim();
    if (q.length === 0) {
      this.hits = [];
      this.rows = [];
      this.pendingPages = 0;
      this.searched = false;
      return;
    }
    const terms = this.filterTerms();
    const full = terms.length > 0 ? `${q} ${terms}` : q;
    try {
      const r: SearchResults = LibraryApi.of(getContext(this)).searchAll(full, SEARCH_LIMIT);
      // A word on a scanned notebook page opens that page, marked.
      const root = libraryRootPath();
      this.hits = root.length === 0 ? r.hits :
        placeHits(r.hits, (path: string): NotebookPlaces => notebookPlaces(`${root}/${path}`));
      this.pendingPages = r.pendingPages;
    } catch (e) {
      // Invalid syntax falls back to plain words in the core; anything else shows as no results.
      hilog.warn(0x0000, 'Inkstead', 'search failed: %{public}s', errorText(e));
      this.hits = [];
      this.pendingPages = 0;
    }
    this.expanded = [];
    this.regroup();
    this.searched = true;
  }

  /** Pages still to read: handwriting (the core's count) and pictures (the queue's). */
  private waitingPages(): number {
    return this.pendingPages + this.picturePages;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * ORG-11: a floating panel with one field and a fuzzy match on names. An empty field shows the
 * recently opened items; no match offers to create a note with that name.
 */
@Component
export struct QuickSwitcher {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State query: string = '';
  @State items: LibraryItem[] = [];
  @State highlighted: number = 0;
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  onCreateNote: (title: string) => void = () => {
  };
  onClose: () => void = () => {
  };

  aboutToAppear(): void {
    this.refresh();
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.onClose())

      Column() {
        // Quick switcher (group 2): the field, the results with the top one marked, the panel.
        InkSearchField({
          value: this.query,
          placeholder: $r('app.string.switcher_placeholder'),
          focusFirst: true,
          controlId: 'switcherField',
          editMenu: aiTextMenu(),
          onQuery: (value: string) => {
            this.query = value;
            this.highlighted = 0;
            this.refresh();
          },
          onSearch: () => this.choose(this.highlighted)
        })
          .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
        Divider().color(this.look().divider)
        List() {
          ForEach(this.items, (item: LibraryItem, i: number) => {
            ListItem() {
              Row({ space: Spacing.s3 }) {
                InkIcon({ path: iconForKind(item.kind), color: i === this.highlighted ? this.look().topText :
                  this.look().icon, iconSize: 20 })
                Text(shownName(item))
                  .fontSize(TypeSize.body)
                  .fontColor(i === this.highlighted ? this.look().topText : this.look().name)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(isolate(item.parent))
                  .fontSize(TypeSize.footnote)
                  .fontColor(i === this.highlighted ? this.look().topText : this.look().place)
                  .maxLines(1)
              }
              .width('100%')
              .height(Size.hitTarget + 4)
              .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
              .borderRadius(Radius.m)
              .backgroundColor(i === this.highlighted ? this.look().top : Color.Transparent)
              .border(i === this.highlighted ? { width: 1.5, color: this.look().topEdge } : { width: 0 })
              .onClick(() => this.choose(i))
            }
          }, (item: LibraryItem) => item.path)
          if (this.query.trim().length > 0 && !this.exactMatch()) {
            ListItem() {
              Row({ space: Spacing.s3 }) {
                InkIcon({ path: IconPaths.plus, color: this.look().action, iconSize: 20 })
                Text($r('app.string.create_note_named', this.query.trim()))
                  .fontSize(TypeSize.body)
                  .fontColor(this.look().action)
                  .maxLines(1)
                  .layoutWeight(1)
              }
              .width('100%')
              .height(Size.hitTarget + 4)
              .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
              .borderRadius(Radius.m)
              .backgroundColor(this.highlighted >= this.items.length ? this.look().top : Color.Transparent)
              .border(this.highlighted >= this.items.length ? { width: 1.5, color: this.look().topEdge } : { width: 0 })
              .onClick(() => this.onCreateNote(this.query.trim()))
              .id('switcherCreate')
            }
          }
        }
        .constraintSize({ maxHeight: 420 })
        .padding(Spacing.s2)
        if (this.items.length === 0 && this.query.trim().length === 0) {
          Text($r('app.string.empty_recent'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .padding(Spacing.s4)
        }
      }
      .width('90%')
      .constraintSize({ maxWidth: 560 })
      .margin({ top: 72 })
      .padding({ top: Spacing.s1 })
      .borderRadius(Radius.xl)
      .backgroundColor(this.look().panel)
      .border({ width: 1, color: this.look().edge })
      .clip(true)
      .onKeyEvent((event: KeyEvent) => this.onKey(event))
    }
    .width('100%')
    .height('100%')
  }

  private refresh(): void {
    try {
      this.items = LibraryApi.of(getContext(this)).quickSwitch(this.query.trim(), SWITCH_LIMIT)
        .filter((i: LibraryItem) => i.kind !== 'folder');
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'quickSwitch failed: %{public}s', errorText(e));
      this.items = [];
    }
  }

  private exactMatch(): boolean {
    const q = this.query.trim().toLowerCase();
    return this.items.some((i: LibraryItem) => i.name.toLowerCase() === q);
  }

  private choose(index: number): void {
    if (index < this.items.length) {
      this.onOpenItem(this.items[index]);
    } else if (this.query.trim().length > 0) {
      this.onCreateNote(this.query.trim());
    }
  }

  private onKey(event: KeyEvent): void {
    if (event.type !== KeyType.Down) {
      return;
    }
    const last = this.exactMatch() || this.query.trim().length === 0 ? this.items.length - 1 : this.items.length;
    if (event.keyCode === 2013) { // KEYCODE_DPAD_DOWN
      this.highlighted = Math.min(Math.max(0, last), this.highlighted + 1);
    } else if (event.keyCode === 2012) { // KEYCODE_DPAD_UP
      this.highlighted = Math.max(0, this.highlighted - 1);
    } else if (event.keyCode === 2070) { // KEYCODE_ESCAPE
      this.onClose();
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }

  private look(): InkQuickSwitcherLook {
    return InkQuickSwitcherLook.of(this.c());
  }
}
