// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { LengthMetrics } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GraphNode, InkLibrary, LinkRef, MdSpan, NoteProperty } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { edges, isolate } from '../common/Format';
import { appLibrary, errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { IconPaths } from '../design/IconPaths';
import { InkIcon } from '../components/InkIcon';
import { NoteGraphView } from '../graph/NoteGraphView';
import { linkMentionIn, OutlineEntry, propertyText } from './MdRuns';

/** The Details of the info panel and the note's tags, read from the text and its spans. */
export class NoteStats {
  words: number = 0;
  tasksDone: number = 0;
  tasks: number = 0;
  linksOut: number = 0;
  tags: string[] = [];
}

/** Words outside the front matter, tasks, links out and tags (text and the tags property). */
export function noteStats(text: string, spans: MdSpan[], props: NoteProperty[]): NoteStats {
  const stats = new NoteStats();
  let body = text;
  const front = spans.find((s: MdSpan) => s.kind === 'frontmatter' && s.end <= text.length);
  if (front !== undefined) {
    body = text.substring(0, front.start) + text.substring(front.end);
  }
  stats.words = body.split(/\s+/).filter((w: string) => /[0-9A-Za-z\u00C0-\uFFFF]/.test(w)).length;
  const seen = new Set<string>();
  const addTag = (raw: string): void => {
    const tag = raw.startsWith('#') ? raw.substring(1) : raw;
    if (tag.length > 0 && !seen.has(tag.toLowerCase())) {
      seen.add(tag.toLowerCase());
      stats.tags.push(tag);
    }
  };
  props.filter((p: NoteProperty) => p.key === 'tags' || p.key === 'tag')
    .forEach((p: NoteProperty) => propertyText(p).split(',').forEach((t: string) => addTag(t.trim())));
  spans.forEach((s: MdSpan) => {
    if (s.kind === 'taskdone') {
      stats.tasksDone++;
      stats.tasks++;
    } else if (s.kind === 'taskopen') {
      stats.tasks++;
    } else if (s.kind === 'link' || s.kind === 'wikilink' || s.kind === 'embed') {
      stats.linksOut++;
    } else if (s.kind === 'tag' && s.end <= text.length) {
      addTag(text.substring(s.start, s.end));
    }
  });
  return stats;
}

/**
 * The info panel of the Markdown editor (UI-02, MD-08, MD-10), as flow 3 draws it: "Note info"
 * and close, Properties with "Edit as YAML" on a card of name and value rows, the tags, the
 * outline, linked and unlinked mentions as cards, Details and the file path; and the local graph
 * (MD-22, M9) on its own tab.
 */
@Component
export struct NoteInfo {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('loadLinks') libraryVersion: number = 0;
  @Prop @Watch('loadLinks') notePath: string = '';
  @Prop noteTitle: string = '';
  @Prop properties: NoteProperty[] = [];
  @Prop outlineEntries: OutlineEntry[] = [];
  @Prop stats: NoteStats = new NoteStats();
  @State backlinks: LinkRef[] = [];
  @State mentions: LinkRef[] = [];
  /** 'info' or 'graph'. */
  @Prop tab: string = 'info';
  onTab: (tab: string) => void = () => {
  };
  onOpenGraphNode: (node: GraphNode) => void = () => {
  };
  onExpandGraph: () => void = () => {
  };
  onJump: (offset: number) => void = () => {
  };
  onOpenNote: (path: string, line: number) => void = () => {
  };
  onEditYaml: () => void = () => {
  };
  onClose: () => void = () => {
  };

  aboutToAppear(): void {
    this.loadLinks();
  }

  loadLinks(): void {
    const api = LibraryApi.of(getContext(this));
    try {
      this.backlinks = api.backlinks(this.notePath);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'backlinks failed: %{public}s', errorText(e));
      this.backlinks = [];
    }
    try {
      this.mentions = api.unlinkedMentions(this.notePath);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'unlinkedMentions failed: %{public}s', errorText(e));
      this.mentions = [];
    }
  }

  build() {
    Column() {
      Row() {
        Text(this.tab === 'graph' ? $r('app.string.graph') : $r('app.string.note_info'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .accessibilityLevel('yes')
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurface, iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.close'))
        .onClick(() => this.onClose())
        .id('infoClose')
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, 0))
      Row() {
        Row({ space: 2 }) {
          this.tabButton('info', $r('app.string.graph_info_tab'))
          this.tabButton('graph', $r('app.string.graph'))
        }
        .padding(3)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(11)
        .id('infoTabs')
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s3))
      if (this.tab === 'graph') {
        NoteGraphView({
          notePath: this.notePath,
          onOpen: (node: GraphNode) => this.onOpenGraphNode(node),
          onExpand: () => this.onExpandGraph()
        })
          .layoutWeight(1)
      } else {
        this.details()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  /** One of the two tabs on their sunken track, the open one raised. */
  @Builder
  tabButton(value: string, label: Resource) {
    Button(label, { type: ButtonType.Normal })
      .height(32)
      .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.headline)
      .fontColor(this.tab === value ? this.c().accent : this.c().onSurface)
      .backgroundColor(this.tab === value ? this.c().surfaceRaised : Color.Transparent)
      .borderRadius(8)
      .shadow(this.tab === value ? { radius: 3, color: '#1F000000', offsetY: 1 } : { radius: 0, color: Color.Transparent })
      // A 48 vp touch target around the smaller visual (design/accessibility.md).
      .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
      .accessibilitySelected(this.tab === value)
      .onClick(() => this.onTab(value))
      .id(`infoTab-${value}`)
  }

  @Builder
  details() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        Row() {
          this.label($r('app.string.properties'))
          Blank()
          Text($r('app.string.info_edit_yaml'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().accent)
            .constraintSize({ minHeight: Size.hitTarget })
            .onClick(() => this.onEditYaml())
            .id('infoEditYaml')
        }
        .width('100%')
        Column() {
          if (this.properties.length === 0) {
            this.muted($r('app.string.no_properties'))
          }
          ForEach(this.properties, (p: NoteProperty) => {
            this.row(p.key, propertyText(p), p.key === 'tags')
          }, (p: NoteProperty) => `${p.key}=${p.value}`)
        }
        .width('100%')
        .padding(edges(14, 14, 6, 6))
        .borderRadius(14)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline, radius: 14 })

        if (this.stats.tags.length > 0) {
          this.label($r('app.string.tags'))
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            ForEach(this.stats.tags, (tag: string) => {
              Text(isolate(`#${tag}`))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onAccentContainer)
                .backgroundColor(this.c().accentContainer)
                .borderRadius(6)
                .padding(edges(7, 7, 2, 2))
            }, (tag: string) => tag)
          }
          .width('100%')
        }

        this.label($r('app.string.outline'))
        Column() {
          if (this.outlineEntries.length === 0) {
            this.muted($r('app.string.no_headings'))
          }
          ForEach(this.outlineEntries, (h: OutlineEntry) => {
            Text(h.text)
              .fontSize(TypeSize.subhead)
              .fontWeight(h.level <= 2 ? FontWeights.headline : FontWeights.body)
              .fontColor(this.c().onSurface)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .constraintSize({ minHeight: 38 })
              .padding(edges((h.level - 1) * Spacing.s3, 0, Spacing.s1 + 2, Spacing.s1 + 2))
              .onClick(() => this.onJump(h.offset))
          }, (h: OutlineEntry) => `${h.offset}|${h.text}`)
        }
        .width('100%')
        .padding(edges(14, 14, 6, 6))
        .borderRadius(14)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline, radius: 14 })

        this.label($r('app.string.linked_mentions'))
        if (this.backlinks.length === 0) {
          this.muted($r('app.string.empty_backlinks'))
        }
        ForEach(this.backlinks, (r: LinkRef) => {
          this.mention(r, false)
        }, (r: LinkRef) => `${r.sourcePath}|${r.line}`)

        if (this.mentions.length > 0) {
          this.label($r('app.string.unlinked_mentions'))
          ForEach(this.mentions, (r: LinkRef) => {
            this.mention(r, true)
          }, (r: LinkRef) => `${r.sourcePath}|${r.line}|${r.context}`)
        }

        this.label($r('app.string.info_details'))
        Column() {
          this.row(this.str('info_words'), `${this.stats.words}`, false)
          if (this.stats.tasks > 0) {
            this.row(this.str('tasks'), this.str('info_tasks_done', this.stats.tasksDone, this.stats.tasks), false)
          }
          this.row(this.str('info_links_out'), `${this.stats.linksOut}`, false)
        }
        .width('100%')
        .padding(edges(14, 14, 6, 6))
        .borderRadius(14)
        .backgroundColor(this.c().surfaceRaised)
        .border({ width: 1, color: this.c().outline, radius: 14 })

        Row({ space: Spacing.s2 }) {
          InkIcon({ path: IconPaths.folder, color: this.c().onSurfaceMuted, iconSize: 16 })
          Text(isolate(this.notePath))
            .fontSize(TypeSize.caption)
            .fontFamily('monospace')
            .fontColor(this.c().onSurfaceMuted)
            .copyOption(CopyOptions.LocalDevice)
            .maxLines(2)
            .layoutWeight(1)
        }
        .width('100%')
        .padding(edges(12, 12, 10, 10))
        .borderRadius(12)
        .backgroundColor(this.c().surfaceSunken)
        .accessibilityGroup(true)
        .accessibilityText($r('app.string.file_path'))
      }
      .alignItems(HorizontalAlign.Start)
      .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s4))
    }
    .width('100%')
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .backgroundColor(this.c().surface)
    .id('noteInfo')
  }

  /** A small capital label over a group. */
  @Builder
  label(text: Resource) {
    Text(text)
      .fontSize(TypeSize.caption)
      .fontWeight(FontWeights.headline)
      .letterSpacing(0.6)
      .textCase(TextCase.UpperCase)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(2, 2, Spacing.s1, 0))
  }

  /** The name in a 96 wide column, the value beside it. */
  @Builder
  row(name: string, value: string, accent: boolean) {
    Row({ space: 10 }) {
      Text(name)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width(96)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(value)
        .fontSize(TypeSize.subhead)
        .fontColor(accent ? this.c().accent : this.c().onSurface)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .constraintSize({ minHeight: 40 })
    .accessibilityGroup(true)
  }

  @Builder
  muted(label: Resource) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .constraintSize({ minHeight: 40 })
  }

  @Builder
  mention(r: LinkRef, unlinked: boolean) {
    Column({ space: Spacing.s1 }) {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.note, color: this.c().onSurfaceMuted, iconSize: 16 })
        Text(r.sourceTitle)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .layoutWeight(1)
        if (unlinked) {
          Button($r('app.string.link_action'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().accent)
            .backgroundColor(this.c().accentContainer)
            .height(Size.hitTarget - 12)
            .borderRadius(Radius.full)
            .onClick(() => this.linkMention(r))
        }
      }
      .width('100%')
      Text(r.context)
        .fontSize(TypeSize.footnote)
        .fontFamily(ReadingFont.REGULAR)
        .fontColor(this.c().onSurface)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(14, 14, 12, 12))
    .borderRadius(12)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline, radius: 12 })
    .onClick(() => this.onOpenNote(r.sourcePath, r.line))
  }

  private str(name: string, ...args: number[]): string {
    try {
      return this.hostContext().resourceManager.getStringByNameSync(name, ...args);
    } catch (e) {
      return '';
    }
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  /** MD-08 step 3: replaces the mention with a link in the other note and saves it. */
  private linkMention(r: LinkRef): void {
    const lib: InkLibrary = appLibrary(getContext(this));
    try {
      const note = lib.openNote(r.sourcePath);
      const updated = linkMentionIn(note.text(), r.line, this.noteTitle);
      if (updated.length > 0) {
        note.setText(updated);
        note.save();
        bumpLibrary();
      }
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'link mention failed: %{public}s', errorText(e));
    }
    this.loadLinks();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
