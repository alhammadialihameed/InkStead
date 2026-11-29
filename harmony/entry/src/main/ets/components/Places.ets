// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem, TrashEntry } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { edges, formatDate, isolate } from '../common/Format';
import { TagNode, tagTree } from '../common/TextUtil';
import { errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { InkIcon } from './InkIcon';
import { iconForKind } from './LibraryView';
import { EmptyState } from './Overlays';
import { ItemGlyph, PinMark } from '../looks/LooksViews';
import { shownName } from '../encryption/AppLockView';
import { inkDialog, inkToast } from '../design/SheetStyle';
import { InkButton, InkButtonVariant, InkToolbarButton } from 'inkdesign';

const RECENT_LIMIT = 50;

/** One item in a list: icon, name, folder and date. */
@Component
export struct ItemRow {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop item: LibraryItem = {
    path: '', name: '', kind: 'note', parent: '', modifiedMs: 0, createdMs: 0, size: 0, childCount: 0
  };
  onTap: () => void = () => {
  };

  build() {
    Row({ space: Spacing.s3 }) {
      ItemGlyph({ item: this.item, fallback: this.c().onSurfaceMuted })
      Column() {
        Row({ space: Spacing.s1 }) {
          Text(shownName(this.item))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (this.item.pinned === true) {
            PinMark()
          }
        }
        Text(this.item.parent.length > 0 ?
          `${isolate(this.item.parent)} · ${formatDate(this.item.modifiedMs, AppSettings.localeTag())}` :
          formatDate(this.item.modifiedMs, AppSettings.localeTag()))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + Spacing.s3 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
    .onClick(() => this.onTap())
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** ORG-13: the last opened items, newest first. */
@Component
export struct RecentView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @State items: LibraryItem[] = [];
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  /** Go to All notes, from the empty state. */
  onPlace: (id: string) => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    try {
      this.items = LibraryApi.of(getContext(this)).recent(RECENT_LIMIT);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'recent failed: %{public}s', errorText(e));
      this.items = [];
    }
  }

  build() {
    Column() {
      if (this.items.length === 0) {
        // Flow 1 `recent-empty`: what shows up here, and one way on.
        EmptyState({
          icon: IconPaths.recent,
          message: $r('app.string.lib4_recent_empty'),
          detail: $r('app.string.lib4_recent_empty_line'),
          secondaryLabel: $r('app.string.lib4_go_all_notes'),
          onSecondary: () => this.onPlace('allNotes')
        })
      } else {
        List() {
          ForEach(this.items, (item: LibraryItem) => {
            ListItem() {
              ItemRow({ item: item, onTap: () => this.onOpenItem(item) })
            }
          }, (item: LibraryItem) => `${item.path}|${item.modifiedMs}`)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: inkColors(this.colorMode).outline, startMargin: Spacing.s4 })
        .id('recentList')
      }
    }
    .width('100%')
    .layoutWeight(1)
  }
}

/** M9: the sidebar's Pinned place, the pinned items in the order they were pinned. */
@Component
export struct PinnedView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @State items: LibraryItem[] = [];
  onOpenItem: (item: LibraryItem) => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    try {
      this.items = LibraryApi.of(getContext(this)).pinnedItems();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'pinnedItems failed: %{public}s', errorText(e));
      this.items = [];
    }
  }

  build() {
    Column() {
      if (this.items.length === 0) {
        // Flow 1 `pinned-empty`.
        EmptyState({
          icon: IconPaths.pin,
          message: $r('app.string.lib4_pinned_empty'),
          detail: $r('app.string.lib4_pinned_empty_line')
        })
      } else {
        List() {
          ForEach(this.items, (item: LibraryItem) => {
            ListItem() {
              ItemRow({ item: item, onTap: () => this.onOpenItem(item) })
            }
          }, (item: LibraryItem) => `${item.path}|${item.modifiedMs}|${item.color ?? ''}|${item.symbol ?? ''}|${item.cover ?? ''}`)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: inkColors(this.colorMode).outline, startMargin: Spacing.s4 })
        .id('pinnedList')
      }
    }
    .width('100%')
    .layoutWeight(1)
  }
}

/** MD-09: every tag as a tree with counts; a tag lists its notes, child tags included. */
@Component
export struct TagsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @Link @Watch('reload') selectedTag: string;
  @State nodes: TagNode[] = [];
  @State items: LibraryItem[] = [];
  onOpenItem: (item: LibraryItem) => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const api = LibraryApi.of(getContext(this));
    try {
      this.nodes = tagTree(api.tags());
      this.items = this.selectedTag.length > 0 ? api.itemsWithTag(this.selectedTag) : [];
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'tags failed: %{public}s', errorText(e));
      this.nodes = [];
      this.items = [];
    }
  }

  build() {
    Column() {
      if (this.selectedTag.length > 0) {
        Row({ space: Spacing.s2 }) {
          InkToolbarButton({
            icon: IconPaths.back,
            label: $r('app.string.back'),
            directional: true,
            onTap: () => {
              this.selectedTag = '';
            }
          })
          Text(isolate(`#${this.selectedTag}`))
            .fontSize(TypeSize.headline)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().accent)
        }
        .width('100%')
        .padding(edges(Spacing.s2, Spacing.s4, 0, 0))
        List() {
          ForEach(this.items, (item: LibraryItem) => {
            ListItem() {
              ItemRow({ item: item, onTap: () => this.onOpenItem(item) })
            }
          }, (item: LibraryItem) => item.path)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: this.c().outline, startMargin: Spacing.s4 })
      } else if (this.nodes.length === 0) {
        // Flow 1 `tags-empty`.
        EmptyState({
          icon: IconPaths.tag,
          message: $r('app.string.lib4_tags_empty'),
          detail: $r('app.string.lib4_tags_empty_line')
        })
      } else {
        List() {
          ForEach(this.nodes, (node: TagNode) => {
            ListItem() {
              Row({ space: Spacing.s2 }) {
                Text(isolate(`#${node.tag.substring(node.tag.lastIndexOf('/') + 1)}`))
                  .fontSize(TypeSize.body)
                  .fontColor(this.c().onSurface)
                  .layoutWeight(1)
                Text(node.count > 0 ? node.count.toLocaleString(AppSettings.localeTag()) : '')
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
              }
              .width('100%')
              .height(Size.hitTarget + 4)
              .padding(edges(Spacing.s4 + node.depth * Spacing.s6, Spacing.s4, 0, 0))
              .onClick(() => {
                this.selectedTag = node.tag;
              })
            }
          }, (node: TagNode) => `${node.tag}|${node.count}`)
        }
        .width('100%')
        .layoutWeight(1)
        .id('tagList')
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** ORG-05: trashed items with days left, Restore, Delete permanently and Empty trash. */
@Component
export struct TrashView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @State entries: TrashEntry[] = [];

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    try {
      this.entries = LibraryApi.of(getContext(this)).listTrash();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'listTrash failed: %{public}s', errorText(e));
      this.entries = [];
    }
  }

  build() {
    Column() {
      if (this.entries.length === 0) {
        EmptyState({ icon: IconPaths.trash, message: $r('app.string.empty_trash') })
      } else {
        Row() {
          Text($r('app.string.trash_explainer'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
          InkButton({
            label: $r('app.string.empty_trash_action'),
            variant: InkButtonVariant.QUIET_DANGER,
            controlId: 'emptyTrash',
            onTap: () => this.confirmEmpty()
          })
        }
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s2, 0, 0))
        List() {
          ForEach(this.entries, (e: TrashEntry) => {
            ListItem() {
              this.entryRow(e)
            }
          }, (e: TrashEntry) => e.id)
        }
        .width('100%')
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: this.c().outline, startMargin: Spacing.s4 })
        .id('trashList')
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  entryRow(e: TrashEntry) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: iconForKind(e.kind), color: this.c().onSurfaceMuted })
      Column() {
        Text(e.name)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text($r('app.string.trash_meta', e.originalParent.length > 0 ? isolate(e.originalParent) : this.rootName(),
          formatDate(e.trashedMs, AppSettings.localeTag())))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
        Text($r('app.plural.days_left', e.daysLeft, e.daysLeft))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkButton({
        label: $r('app.string.restore'),
        variant: InkButtonVariant.SECONDARY,
        controlId: `restore-${e.name}`,
        onTap: () => this.restore(e)
      })
      InkToolbarButton({
        icon: IconPaths.trash,
        label: $r('app.string.delete_permanently'),
        danger: true,
        onTap: () => this.confirmDelete(e)
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, Spacing.s2))
    // For the flow 13 walk (ohosTest TasksTrashFlow).
    .id(`trash-${e.name}`)
  }

  private rootName(): string {
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.all_notes').id);
    } catch (e) {
      return 'All notes';
    }
  }

  private restore(e: TrashEntry): void {
    try {
      LibraryApi.of(getContext(this)).restore(e.id);
      bumpLibrary();
      inkToast({ message: $r('app.string.toast_restored'), duration: Motion.toastHold });
    } catch (err) {
      hilog.error(0x0000, 'Inkstead', 'restoreTrash failed: %{public}s', errorText(err));
      inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    }
  }

  private confirmDelete(e: TrashEntry): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.delete_permanently_title'),
      message: $r('app.string.delete_permanently_message', e.name),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.delete_permanently'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      try {
        LibraryApi.of(getContext(this)).deleteForever(e.id);
        bumpLibrary();
      } catch (err) {
        hilog.error(0x0000, 'Inkstead', 'deleteTrash failed: %{public}s', errorText(err));
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private confirmEmpty(): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.empty_trash_title'),
      message: $r('app.string.empty_trash_message'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.empty_trash_action'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      try {
        LibraryApi.of(getContext(this)).emptyTrash();
        bumpLibrary();
      } catch (err) {
        hilog.error(0x0000, 'Inkstead', 'emptyTrash failed: %{public}s', errorText(err));
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
