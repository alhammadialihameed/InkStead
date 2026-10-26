// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem, SearchHit } from 'libinkstead_ohos.so';
import { edges, isolate, SnippetRun, snippetRuns } from '../common/Format';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';
import { iconForKind } from './LibraryView';
import { EmptyState } from './Overlays';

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

/** Search hit with its runs split for highlighting. */
class HitRow {
  hit: SearchHit;
  runs: SnippetRun[];

  constructor(hit: SearchHit) {
    this.hit = hit;
    this.runs = snippetRuns(hit.snippet);
  }
}

/**
 * ORG-08 to ORG-10: full-text search over titles, text and tags, with the query syntax of the
 * core (words, "phrase", OR, -word, tag:#a/b, path:folder, kind:, title:) and kind chips.
 * Results update as you type, after a short pause.
 */
@Component
export struct SearchView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('runSearch') libraryVersion: number = 0;
  @State query: string = '';
  @State kind: string = 'all';
  @State rows: HitRow[] = [];
  @State searched: boolean = false;
  /** Opens the hit's item; `line` is the matched line (0-based) for notes. */
  onOpenHit: (path: string, line: number) => void = () => {
  };
  private timer: number = -1;

  aboutToDisappear(): void {
    clearTimeout(this.timer);
  }

  build() {
    Column() {
      Search({ value: this.query, placeholder: $r('app.string.search_placeholder') })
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

      if (this.query.trim().length === 0) {
        EmptyState({ icon: IconPaths.search, message: $r('app.string.search_hint') })
      } else if (this.searched && this.rows.length === 0) {
        EmptyState({
          icon: IconPaths.search,
          message: $r('app.string.search_nothing', this.query.trim()),
          secondaryLabel: this.kind !== 'all' ? $r('app.string.clear_filters') : '',
          onSecondary: () => {
            this.kind = 'all';
            this.runSearch();
          }
        })
      } else {
        List() {
          ForEach(this.rows, (row: HitRow) => {
            ListItem() {
              this.hitRow(row)
            }
          }, (row: HitRow) => `${row.hit.path}|${row.hit.line}|${row.hit.snippet}`)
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
  hitRow(row: HitRow) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: iconForKind(row.hit.kind), color: this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text(row.hit.title)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (row.runs.length > 0) {
          Text() {
            ForEach(row.runs, (run: SnippetRun, i: number) => {
              Span(run.text)
                .fontColor(run.hit ? this.c().onAccentContainer : this.c().onSurfaceMuted)
                .fontWeight(run.hit ? FontWeights.headline : FontWeights.body)
                .textBackgroundStyle({
                  color: run.hit ? this.c().accentContainer : Color.Transparent,
                  radius: 3
                })
            }, (run: SnippetRun, i: number) => `${i}`)
          }
          .fontSize(TypeSize.subhead)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Text(isolate(row.hit.path))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().outlineStrong)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(() => this.onOpenHit(row.hit.path, row.hit.line))
  }

  private schedule(): void {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.runSearch(), DEBOUNCE_MS);
  }

  runSearch(): void {
    const q = this.query.trim();
    if (q.length === 0) {
      this.rows = [];
      this.searched = false;
      return;
    }
    const chip = KIND_CHIPS.find((k: KindChip) => k.id === this.kind);
    const full = chip !== undefined && chip.filter.length > 0 ? `${q} ${chip.filter}` : q;
    try {
      this.rows = LibraryApi.of(getContext(this)).search(full, SEARCH_LIMIT).map((h: SearchHit) => new HitRow(h));
    } catch (e) {
      // Invalid syntax falls back to plain words in the core; anything else shows as no results.
      hilog.warn(0x0000, 'Inkstead', 'search failed: %{public}s', errorText(e));
      this.rows = [];
    }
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
                Text(item.name)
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
