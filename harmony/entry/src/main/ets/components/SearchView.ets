// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem, SearchResults, SourceHit } from 'libinkstead_ohos.so';
import { edges, isolate, SnippetRun, snippetRuns } from '../common/Format';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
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
import { InkIcon } from './InkIcon';
import { iconForKind } from './LibraryView';
import { EmptyState } from './Overlays';
import { shownName } from '../encryption/AppLockView';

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
  new KindChip('note', $r('app.string.filter_notes'), 'kind:note'),
  new KindChip('notebook', $r('app.string.filter_notebooks'), 'kind:notebook'),
  new KindChip('file', $r('app.string.filter_files'), 'kind:file')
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
 * (words, "phrase", OR, -word, tag:, path:, kind:, title:, in:handwriting, in:audio, in:pdf),
 * source tabs with counts, kind chips, and results grouped per item with where each hit is. A
 * hit opens where it was found. Results update as you type, after a short pause.
 */
@Component
export struct SearchView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('runSearch') libraryVersion: number = 0;
  @State query: string = '';
  @State kind: string = 'all';
  @State tab: string = 'all';
  @State hits: SourceHit[] = [];
  @State rows: GroupRow[] = [];
  @State pendingPages: number = 0;
  @State searched: boolean = false;
  @State expanded: string[] = [];
  /** Opens the hit's item; `line` is the matched line (0-based) for notes, the page for PDFs. */
  onOpenHit: (path: string, line: number) => void = () => {
  };
  private timer: number = -1;

  aboutToDisappear(): void {
    clearTimeout(this.timer);
  }

  build() {
    Column() {
      Search({ value: this.query, placeholder: $r('app.string.search_placeholder_everywhere') })
        .height(Size.hitTarget)
        .margin(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
        .backgroundColor(this.c().surfaceSunken)
        .placeholderColor(this.c().onSurfaceMuted)
        .fontColor(this.c().onSurface)
        .defaultFocus(true)
        .onChange((value: string) => {
          this.query = value;
          this.schedule();
        })
        .onSubmit(() => this.runSearch())
        .id('searchField')

      if (this.hits.length > 0) {
        Scroll() {
          Row({ space: Spacing.s2 }) {
            ForEach(SEARCH_TABS, (t: SearchTab) => {
              Text($r('app.string.search_tab_count', this.tabText(t.id), t.count(this.hits)))
                .fontSize(TypeSize.footnote)
                .fontWeight(FontWeights.caption)
                .fontColor(this.tab === t.id ? this.c().onAccentContainer :
                  (t.count(this.hits) > 0 ? this.c().onSurface : this.c().outlineStrong))
                .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1 + 2, Spacing.s1 + 2))
                .borderRadius(Radius.full)
                .backgroundColor(this.tab === t.id ? this.c().accentContainer : this.c().surfaceSunken)
                .onClick(() => {
                  this.tab = t.id;
                  this.expanded = [];
                  this.regroup();
                })
                .id(`tab-${t.id}`)
            }, (t: SearchTab) => t.id)
          }
          .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      Row({ space: Spacing.s2 }) {
        ForEach(KIND_CHIPS, (chip: KindChip) => {
          Text(chip.label)
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.caption)
            .fontColor(this.kind === chip.id ? this.c().onAccentContainer : this.c().onSurface)
            .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1 + 2, Spacing.s1 + 2))
            .borderRadius(Radius.full)
            .backgroundColor(this.kind === chip.id ? this.c().accentContainer : this.c().surfaceSunken)
            .onClick(() => {
              this.kind = chip.id;
              this.runSearch();
            })
        }, (chip: KindChip) => chip.id)
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))

      if (this.pendingPages > 0) {
        Text($r('app.plural.search_pending_pages', this.pendingPages, this.pendingPages))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
          .margin(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
          .borderRadius(Radius.m)
          .backgroundColor(this.c().surfaceSunken)
          .id('searchPending')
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
        List() {
          ForEach(this.rows, (row: GroupRow) => {
            ListItem() {
              this.groupRow(row)
            }
          }, (row: GroupRow) => `${row.group.path}|${row.lines.length}|${row.more}|${this.tab}`)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: this.c().outline, startMargin: Spacing.s4 })
        .id('searchResults')
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  groupRow(row: GroupRow) {
    Column({ space: Spacing.s1 }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: iconForKind(row.group.kind), color: this.c().onSurfaceMuted })
        Column({ space: 2 }) {
          Text(row.group.title)
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(isolate(row.group.path))
            .fontSize(TypeSize.caption)
            .fontColor(this.c().outlineStrong)
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .onClick(() => this.open(row.group.hits[0]))
      .id(`hit-${row.group.title}`)

      ForEach(row.lines, (line: HitLine) => {
        this.hitLine(line)
      }, (line: HitLine) => line.key)

      if (row.more > 0) {
        Text($r('app.plural.search_more', row.more, row.more))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().accent)
          .padding(edges(36, 0, Spacing.s1, Spacing.s1))
          .onClick(() => {
            this.expanded = this.expanded.concat([row.group.path]);
            this.regroup();
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
  }

  @Builder
  hitLine(line: HitLine) {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: sourceIcon(line.hit), color: this.c().onSurfaceMuted, iconSize: 16 })
      Column({ space: 2 }) {
        Text(placeLabel(line.hit))
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.caption)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
        if (line.runs.length > 0) {
          Text() {
            ForEach(line.runs, (run: SnippetRun, i: number) => {
              Span(run.text)
                .fontColor(run.hit ? this.c().onAccentContainer : this.c().onSurface)
                .fontWeight(run.hit ? FontWeights.headline : FontWeights.body)
                .textBackgroundStyle({
                  color: run.hit ? this.c().accentContainer : Color.Transparent,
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
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(edges(36, 0, Spacing.s1, Spacing.s1))
    .onClick(() => this.open(line.hit))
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

  runSearch(): void {
    const q = this.query.trim();
    if (q.length === 0) {
      this.hits = [];
      this.rows = [];
      this.pendingPages = 0;
      this.searched = false;
      return;
    }
    const chip = KIND_CHIPS.find((k: KindChip) => k.id === this.kind);
    const full = chip !== undefined && chip.filter.length > 0 ? `${q} ${chip.filter}` : q;
    try {
      const r: SearchResults = LibraryApi.of(getContext(this)).searchAll(full, SEARCH_LIMIT);
      this.hits = r.hits;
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
        TextInput({ text: this.query, placeholder: $r('app.string.switcher_placeholder') })
          .height(Size.hitTarget + 8)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .placeholderColor(this.c().onSurfaceMuted)
          .backgroundColor(Color.Transparent)
          .defaultFocus(true)
          .onChange((value: string) => {
            this.query = value;
            this.highlighted = 0;
            this.refresh();
          })
          .onSubmit(() => this.choose(this.highlighted))
          .id('switcherField')
        Divider().color(this.c().outline)
        List() {
          ForEach(this.items, (item: LibraryItem, i: number) => {
            ListItem() {
              Row({ space: Spacing.s3 }) {
                InkIcon({ path: iconForKind(item.kind), color: this.c().onSurfaceMuted, iconSize: 20 })
                Text(shownName(item))
                  .fontSize(TypeSize.body)
                  .fontColor(this.c().onSurface)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(isolate(item.parent))
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
                  .maxLines(1)
              }
              .width('100%')
              .height(Size.hitTarget + 4)
              .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
              .borderRadius(Radius.m)
              .backgroundColor(i === this.highlighted ? this.c().accentContainer : Color.Transparent)
              .onClick(() => this.choose(i))
            }
          }, (item: LibraryItem) => item.path)
          if (this.query.trim().length > 0 && !this.exactMatch()) {
            ListItem() {
              Row({ space: Spacing.s3 }) {
                InkIcon({ path: IconPaths.plus, color: this.c().accent, iconSize: 20 })
                Text($r('app.string.create_note_named', this.query.trim()))
                  .fontSize(TypeSize.body)
                  .fontColor(this.c().accent)
                  .maxLines(1)
                  .layoutWeight(1)
              }
              .width('100%')
              .height(Size.hitTarget + 4)
              .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
              .borderRadius(Radius.m)
              .backgroundColor(this.highlighted >= this.items.length ? this.c().accentContainer : Color.Transparent)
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
      .backgroundColor(this.c().surfaceRaised)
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
}
