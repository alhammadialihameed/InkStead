// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryFolder, LibraryItem, TaskItem } from 'libinkstead_ohos.so';
import { NavItem, SIDEBAR_AFTER_TAGS, SIDEBAR_END, SIDEBAR_KNOWLEDGE, SIDEBAR_TOP } from '../common/Destinations';
import { edges, isolate } from '../common/Format';
import { TagNode, tagTree } from '../common/TextUtil';
import { errorText, homeLibraryPath, isNativeLibrary, libraryRootPath, sharedLibraries } from '../core/CoreBridge';
import { CollabCenter } from '../collab/CollabCenter';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkMotion } from '../design/Motion';
import { SyncStatusCard } from '../sync/SyncStatusCard';
import { InkIcon } from './InkIcon';
import { ItemGlyph } from '../looks/LooksViews';
import { libraryHasLooks } from '../looks/LooksBridge';
import { withoutDocSiblings } from '../document/DocModel';
import { DeviceStore } from '../knowledge/DeviceStore';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { emptyTaskFilter } from '../knowledge/KnowledgeTypes';
import { decodeViews, matchesView, TaskView, VIEWS_KEY } from '../tasks/TaskLine';

const SIDEBAR_TAGS_MAX = 12;

/** A visible row of the folder tree. */
class FolderRow {
  item: LibraryItem;
  depth: number;
  expanded: boolean;

  constructor(item: LibraryItem, depth: number, expanded: boolean) {
    this.item = item;
    this.depth = depth;
    this.expanded = expanded;
  }
}


/** A saved task view as the sidebar lists it. */
class SidebarView {
  name: string;
  count: number;

  constructor(name: string, count: number) {
    this.name = name;
    this.count = count;
  }
}

/**
 * The app sidebar from design/app-frame.md: search field, Recent, Pinned, All notes, the folder
 * tree, Tags with the tag tree, the open library and sharing it, Voice notes, Study, Tasks, Trash,
 * then the sync status card and the settings gear at the bottom.
 */
@Component
export struct Sidebar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @Prop selected: string = 'allNotes';
  @Prop folderPath: string = '';
  @Prop selectedTag: string = '';
  @State folderRows: FolderRow[] = [];
  @State tagRows: TagNode[] = [];
  @StorageProp('inkstead.librarySwitched') @Watch('reload') librarySwitched: number = 0;
  /** M8: "My library" or the name of the shared library that is open; '' without sharing. */
  @State openLibraryName: string = '';
  @State ownLibraryOpen: boolean = true;
  /** The open folders; a new array on every change, so the chevrons follow it. */
  @State expanded: string[] = [];
  /** Flow 1: counts beside All notes (what its grid shows) and Pinned. */
  @State allCount: number = -1;
  @State pinnedCount: number = 0;
  /** Flow 9: the saved task views under Tasks, with their open counts, and Tasks' own count. */
  @State taskViews: SidebarView[] = [];
  @State openTasks: number = -1;
  @StorageLink('inkstead.taskView') taskView: string = '';
  onSelect: (id: string) => void = () => {
  };
  onSelectFolder: (path: string) => void = () => {
  };
  onSelectTag: (tag: string) => void = () => {
  };
  onOpenSettings: () => void = () => {
  };
  onOpenSync: () => void = () => {
  };
  /** M8: the libraries on this tablet, in Sync and devices. */
  onOpenLibraries: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const api = LibraryApi.of(getContext(this));
    const rows: FolderRow[] = [];
    try {
      this.addFolders(api, '', 0, rows);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'sidebar folders failed: %{public}s', errorText(e));
    }
    this.folderRows = rows;
    try {
      this.allCount = withoutDocSiblings(api.list('', { field: 'name', ascending: true, foldersFirst: true })).length;
      this.pinnedCount = libraryHasLooks(api.raw()) ? withoutDocSiblings(api.pinnedItems()).length : 0;
    } catch (e) {
      this.allCount = -1;
      this.pinnedCount = 0;
    }
    try {
      this.tagRows = tagTree(api.tags()).filter((t: TagNode) => t.depth <= 1).slice(0, SIDEBAR_TAGS_MAX);
    } catch (e) {
      this.tagRows = [];
    }
    this.readOpenLibrary();
    this.readTaskViews();
  }

  private readTaskViews(): void {
    try {
      const context = getContext(this);
      const views = decodeViews(DeviceStore.get(context, VIEWS_KEY, ''));
      const open = Knowledge.of(context).tasks(emptyTaskFilter()).filter((t: TaskItem) => !t.done);
      this.openTasks = open.length;
      this.taskViews = views.map((v: TaskView): SidebarView => {
        const plain = new TaskView();
        plain.sources = v.sources;
        plain.folders = v.folders;
        plain.tags = v.tags;
        plain.priorities = v.priorities;
        return new SidebarView(v.name, open.filter((t: TaskItem) => matchesView(t, plain)).length);
      });
    } catch (e) {
      this.taskViews = [];
      this.openTasks = -1;
    }
  }

  private readOpenLibrary(): void {
    if (!CollabCenter.available()) {
      this.openLibraryName = '';
      return;
    }
    const context = getContext(this);
    const open = libraryRootPath();
    this.ownLibraryOpen = !isNativeLibrary() || open === homeLibraryPath(context);
    if (this.ownLibraryOpen) {
      this.openLibraryName = '-';
      return;
    }
    const found = sharedLibraries(context).find((f: LibraryFolder) => f.path === open);
    this.openLibraryName = found !== undefined && found.name.length > 0 ? found.name : '-';
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          this.searchField()
          ForEach(SIDEBAR_TOP, (item: NavItem) => {
            this.navRow(item)
          }, (item: NavItem) => item.id)

          this.sectionHeader($r('app.string.folders'))
          if (this.folderRows.length === 0) {
            Text($r('app.string.no_folders'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
              .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
          }
          // Keyed without the open state, so the tapped row stays while the ones under it fade
          // in or out (design/motion.md, "Disclosure").
          ForEach(this.folderRows, (row: FolderRow) => {
            this.folderRow(row)
          }, (row: FolderRow) =>
            `${row.item.path}|${row.item.childCount}|${row.item.color ?? ''}|${row.item.symbol ?? ''}`)

          this.navRow({ id: 'tags', label: $r('app.string.tags'), icon: IconPaths.tag })
          ForEach(this.tagRows, (t: TagNode) => {
            this.tagRow(t)
          }, (t: TagNode) => `${t.tag}|${t.count}`)
          if (this.openLibraryName.length > 0) {
            this.librariesBlock()
          }

          ForEach(SIDEBAR_AFTER_TAGS, (item: NavItem) => {
            this.navRow(item)
            if (item.id === 'tasks') {
              ForEach(this.taskViews, (v: SidebarView) => {
                this.viewRow(v)
              }, (v: SidebarView) => `${v.name}|${v.count}|${this.taskView === v.name}`)
            }
          }, (item: NavItem) => `${item.id}|${this.taskViews.length}`)
          ForEach(SIDEBAR_KNOWLEDGE, (item: NavItem) => {
            this.navRow(item)
          }, (item: NavItem) => item.id)
          ForEach(SIDEBAR_END, (item: NavItem) => {
            this.navRow(item)
          }, (item: NavItem) => item.id)
        }
        .alignItems(HorizontalAlign.Start)
        .padding(Spacing.s3)
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)

      Divider().color(this.c().outline)
      this.footer()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('sidebar')
  }

  /** design/app-frame.md: which library is open and sharing it, under Tags on every platform. */
  @Builder
  librariesBlock() {
    this.actionRow(this.ownLibraryOpen ? IconPaths.notebook : IconPaths.folder,
      this.ownLibraryOpen || this.openLibraryName === '-' ? $r('app.string.collab_my_library') : this.openLibraryName,
      'sidebarLibraries', () => this.onOpenLibraries())
    this.actionRow(IconPaths.plus, $r('app.string.collab_share_entry'), 'sidebarShare',
      () => CollabCenter.openShareSheet())
  }

  @Builder
  actionRow(icon: string, label: ResourceStr, id: string, action: () => void) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.c().onSurface })
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
    .borderRadius(Radius.m)
    .onClick(action)
    .id(id)
  }

  @Builder
  sectionHeader(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s3, Spacing.s3, Spacing.s4, Spacing.s1))
  }

  @Builder
  searchField() {
    Row({ space: Spacing.s2 }) {
      InkIcon({
        path: IconPaths.search,
        iconSize: 20,
        color: this.isSelected('search') ? this.c().onAccentContainer : this.c().onSurfaceMuted
      })
      Text($r('app.string.search'))
        .fontSize(TypeSize.body)
        .fontColor(this.isSelected('search') ? this.c().onAccentContainer : this.c().onSurfaceMuted)
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
    .margin({ bottom: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(this.isSelected('search') ? this.c().accentContainer : this.c().surfaceSunken)
    .onClick(() => this.onSelect('search'))
    .id('sidebarSearch')
  }

  @Builder
  navRow(item: NavItem) {
    Row({ space: Spacing.s3 }) {
      InkIcon({
        path: item.icon,
        color: this.isSelected(item.id) ? this.c().onAccentContainer : this.c().onSurface
      })
      Text(item.label)
        .fontSize(TypeSize.body)
        .fontColor(this.isSelected(item.id) ? this.c().onAccentContainer : this.c().onSurface)
        .layoutWeight(1)
      if (this.countOf(item.id).length > 0) {
        Text(this.countOf(item.id))
          .fontSize(TypeSize.footnote)
          .fontColor(this.isSelected(item.id) ? this.c().onAccentContainer : this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
    .borderRadius(Radius.m)
    .backgroundColor(this.isSelected(item.id) ? this.c().accentContainer : Color.Transparent)
    .onClick(() => {
      if (item.id === 'tasks') {
        this.taskView = '';
      }
      this.onSelect(item.id);
    })
    .id(`nav-${item.id}`)
  }

  /** A saved task view under Tasks (flow 9), with its open count. */
  @Builder
  viewRow(v: SidebarView) {
    Row({ space: Spacing.s3 }) {
      InkIcon({
        path: IconPaths.bookmark,
        color: this.viewOpen(v.name) ? this.c().onAccentContainer : this.c().onSurfaceMuted,
        iconSize: 20
      })
      Text(v.name)
        .fontSize(TypeSize.body)
        .fontColor(this.viewOpen(v.name) ? this.c().onAccentContainer : this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(`${v.count}`)
        .fontSize(TypeSize.footnote)
        .fontColor(this.viewOpen(v.name) ? this.c().onAccentContainer : this.c().onSurfaceMuted)
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding(edges(Spacing.s8, Spacing.s3, 0, 0))
    .borderRadius(Radius.m)
    .backgroundColor(this.viewOpen(v.name) ? this.c().accentContainer : Color.Transparent)
    .onClick(() => {
      this.taskView = v.name;
      this.onSelect('tasks');
    })
    .id(`savedView-${v.name}`)
  }

  private viewOpen(name: string): boolean {
    return this.selected === 'tasks' && this.taskView === name;
  }

  @Builder
  folderRow(row: FolderRow) {
    Row({ space: Spacing.s2 }) {
      if (row.item.childCount > 0) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({
            path: this.isOpen(row.item.path) ? IconPaths.chevronDown : IconPaths.chevronRight,
            color: this.c().onSurfaceMuted,
            iconSize: 16,
            directional: !this.isOpen(row.item.path)
          })
        }
        .width(28)
        .height(28)
        // A 48 vp touch target around the smaller visual (design/accessibility.md).
        .responseRegion({ x: -10, y: -10, width: 48, height: 48 })
        .backgroundColor(Color.Transparent)
        .accessibilityText(this.isOpen(row.item.path) ? $r('app.string.collapse') : $r('app.string.expand'))
        .onClick(() => this.toggle(row.item.path))
      } else {
        Blank().width(28)
      }
      // M9: the folder's symbol and color when it has them.
      ItemGlyph({ item: row.item, glyphSize: 20, fallback: this.folderColor(row.item.path) })
      Text(row.item.name)
        .fontSize(TypeSize.body)
        .fontColor(this.folderColor(row.item.path))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(`${row.item.childCount}`)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding(edges(Spacing.s1 + row.depth * Spacing.s4, Spacing.s3, 0, 0))
    .borderRadius(Radius.m)
    .backgroundColor(this.isFolderSelected(row.item.path) ? this.c().accentContainer : Color.Transparent)
    .onClick(() => this.onSelectFolder(row.item.path))
    .transition(InkMotion.fade(Motion.disclosure))
  }

  private countOf(id: string): string {
    if (id === 'allNotes' && this.allCount >= 0) {
      return `${this.allCount}`;
    }
    if (id === 'tasks' && this.openTasks > 0) {
      return `${this.openTasks}`;
    }
    return id === 'pinned' && this.pinnedCount > 0 ? `${this.pinnedCount}` : '';
  }

  private isOpen(path: string): boolean {
    return this.expanded.indexOf(path) >= 0;
  }

  @Builder
  tagRow(t: TagNode) {
    Row() {
      Text(isolate(`#${t.tag.substring(t.tag.lastIndexOf('/') + 1)}`))
        .fontSize(TypeSize.subhead)
        .fontColor(this.isTagSelected(t.tag) ? this.c().onAccentContainer : this.c().onSurfaceMuted)
        .maxLines(1)
        .layoutWeight(1)
      if (t.count > 0) {
        Text(`${t.count}`)
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .height(Size.hitTarget - 8)
    .padding(edges(Spacing.s8 + 4 + t.depth * Spacing.s4, Spacing.s3, 0, 0))
    .borderRadius(Radius.m)
    .backgroundColor(this.isTagSelected(t.tag) ? this.c().accentContainer : Color.Transparent)
    .onClick(() => this.onSelectTag(t.tag))
  }

  @Builder
  footer() {
    Row({ space: Spacing.s2 }) {
      SyncStatusCard({ onOpen: () => this.onOpenSync() })
        .layoutWeight(1)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.settings, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.settings'))
      .id('openSettings')
      .onClick(() => this.onOpenSettings())
    }
    .width('100%')
    .padding(edges(Spacing.s3, Spacing.s2, Spacing.s2, Spacing.s2))
  }

  private addFolders(api: LibraryApi, path: string, depth: number, rows: FolderRow[]): void {
    const items = api.list(path, { field: 'name', ascending: true, foldersFirst: true });
    for (const item of items) {
      if (item.kind !== 'folder') {
        continue;
      }
      const open = this.expanded.indexOf(item.path) >= 0;
      rows.push(new FolderRow(item, depth, open));
      if (open && depth < 30) {
        this.addFolders(api, item.path, depth + 1, rows);
      }
    }
  }

  private toggle(path: string): void {
    const open = this.isOpen(path);
    InkMotion.animate(Motion.disclosure, () => {
      this.expanded = open ? this.expanded.filter((p: string) => p !== path) : this.expanded.concat([path]);
      this.reload();
    });
  }

  private isSelected(id: string): boolean {
    return this.selected === id && !(id === 'allNotes' && this.folderPath.length > 0) &&
      !(id === 'tasks' && this.taskView.length > 0);
  }

  private isFolderSelected(path: string): boolean {
    return this.selected === 'allNotes' && this.folderPath === path;
  }

  private isTagSelected(tag: string): boolean {
    return this.selected === 'tags' && this.selectedTag === tag;
  }

  private folderColor(path: string): string {
    return this.isFolderSelected(path) ? this.c().onAccentContainer : this.c().onSurface;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
