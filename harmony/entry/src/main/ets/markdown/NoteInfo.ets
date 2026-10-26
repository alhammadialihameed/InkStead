// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, LinkRef, NoteProperty } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { edges, isolate } from '../common/Format';
import { appLibrary, errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { linkMentionIn, OutlineEntry, propertyText } from './MdRuns';

/**
 * The info panel of the Markdown editor (UI-02, MD-08, MD-10): properties, outline, linked
 * mentions (backlinks) and unlinked mentions with a Link button, and the file path.
 */
@Component
export struct NoteInfo {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('loadLinks') libraryVersion: number = 0;
  @Prop @Watch('loadLinks') notePath: string = '';
  @Prop noteTitle: string = '';
  @Prop properties: NoteProperty[] = [];
  @Prop outlineEntries: OutlineEntry[] = [];
  @State backlinks: LinkRef[] = [];
  @State mentions: LinkRef[] = [];
  onJump: (offset: number) => void = () => {
  };
  onOpenNote: (path: string, line: number) => void = () => {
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
    Scroll() {
      Column() {
        this.heading($r('app.string.properties'))
        if (this.properties.length === 0) {
          this.muted($r('app.string.no_properties'))
        }
        ForEach(this.properties, (p: NoteProperty) => {
          Row({ space: Spacing.s3 }) {
            Text(p.key)
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
              .width('35%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(propertyText(p))
              .fontSize(TypeSize.subhead)
              .fontColor(p.key === 'tags' ? this.c().accent : this.c().onSurface)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding(edges(0, 0, Spacing.s1, Spacing.s1))
        }, (p: NoteProperty) => `${p.key}=${p.value}`)

        this.heading($r('app.string.outline'))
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
            .padding(edges((h.level - 1) * Spacing.s3, 0, Spacing.s1 + 2, Spacing.s1 + 2))
            .onClick(() => this.onJump(h.offset))
        }, (h: OutlineEntry) => `${h.offset}|${h.text}`)

        this.heading($r('app.string.linked_mentions'))
        if (this.backlinks.length === 0) {
          this.muted($r('app.string.empty_backlinks'))
        }
        ForEach(this.backlinks, (r: LinkRef) => {
          this.mention(r, false)
        }, (r: LinkRef) => `${r.sourcePath}|${r.line}`)

        this.heading($r('app.string.unlinked_mentions'))
        if (this.mentions.length === 0) {
          this.muted($r('app.string.no_unlinked_mentions'))
        }
        ForEach(this.mentions, (r: LinkRef) => {
          this.mention(r, true)
        }, (r: LinkRef) => `${r.sourcePath}|${r.line}|${r.context}`)

        this.heading($r('app.string.file_path'))
        Text(isolate(this.notePath))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Auto)
    .backgroundColor(this.c().surface)
    .id('noteInfo')
  }

  @Builder
  heading(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding(edges(0, 0, Spacing.s6, Spacing.s2))
  }

  @Builder
  muted(label: Resource) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
  }

  @Builder
  mention(r: LinkRef, unlinked: boolean) {
    Column({ space: Spacing.s1 }) {
      Row() {
        Text(r.sourceTitle)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().accent)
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
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s3)
    .margin({ bottom: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceRaised)
    .onClick(() => this.onOpenNote(r.sourcePath, r.line))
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
