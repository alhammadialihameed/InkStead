// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryFolder, LibraryItem, TaskItem } from 'libinkstead_ohos.so';
import { NavItem, SIDEBAR_AFTER_TAGS, SIDEBAR_END, SIDEBAR_KNOWLEDGE, SIDEBAR_TOP } from '../common/Destinations';
import { edges, isolate } from '../common/Format';
import { common } from '@kit.AbilityKit';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { TagNode, tagTree } from '../common/TextUtil';
import { LibraryDrag } from './ItemSource';
import {
  errorText, homeLibraryPath, isNativeLibrary, libraryRootPath, sharedLibraries, switchLibrary
} from '../core/CoreBridge';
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
import {
  InkSectionHeader,
  InkSectionHeaderKind,
  InkSelection,
  InkSidebarLook,
  InkSidebarRow,
  InkToolbarButton
} from 'inkdesign';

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
 * The app sidebar (flow 1): the library switcher, search field, Recent, Pinned, All notes, the folder tree, then
 * under More: Tags with the tag tree, Voice notes, Study, Tasks with its saved views, Today, Trash; the sync status
 * card and the settings gear at the bottom.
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
  /** The library switcher's menu, and the other libraries it lists. */
  @State switcherShown: boolean = false;
  @State otherLibraries: LibraryFolder[] = [];
  /** The open folders; a new array on every change, so the chevrons follow it. */
  @State expanded: string[] = [];
  /** The folder a library drag is over (flow 1 `drag-move`). */
  @State dropTarget: string = '';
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
          if (this.openLibraryName.length > 0) {
            this.librarySwitcher()
          }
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

          // Flow 1 sidebar (decided 26 Nov 2026): a "More" header over Tags and the places after it.
          this.sectionHeader($r('app.string.lib4_more_header'))
          this.navRow({ id: 'tags', label: $r('app.string.tags'), icon: IconPaths.tag })
          ForEach(this.tagRows, (t: TagNode) => {
            this.tagRow(t)
          }, (t: TagNode) => `${t.tag}|${t.count}`)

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
    .backgroundColor(InkSidebarLook.of(this.c()).pane)
    .id('sidebar')
  }

  /**
   * Flow 1 `library-switch` (decided 26 Nov 2026): the sidebar's top row names the open library; it opens a menu of
   * the libraries on this device and Manage libraries…, which opens Sync › Libraries.
   */
  @Builder
  librarySwitcher() {
    Column() {
      InkSidebarRow({
        icon: this.ownLibraryOpen ? IconPaths.notebook : IconPaths.folder,
        label: this.openLibraryLabel(),
        controlId: 'librarySwitcher',
        onTap: () => {
          this.otherLibraries = this.readOtherLibraries();
          this.switcherShown = true;
        }
      })
    }
    .margin({ bottom: Spacing.s2 })
    .bindMenu(this.switcherShown, this.switcherMenu(), {
      onDisappear: () => {
        this.switcherShown = false;
      }
    })
  }

  @Builder
  switcherMenu() {
    Menu() {
      MenuItemGroup({ header: $r('app.string.lib4_libraries') }) {
        MenuItem({ content: $r('app.string.collab_my_library') })
          .selected(this.ownLibraryOpen)
          .selectIcon(true)
          .onClick(() => this.openLibrary(homeLibraryPath(getContext(this))))
        ForEach(this.otherLibraries, (f: LibraryFolder) => {
          MenuItem({ content: f.name.length > 0 ? f.name : f.path })
            .selected(!this.ownLibraryOpen && f.path === libraryRootPath())
            .selectIcon(true)
            .onClick(() => this.openLibrary(f.path))
        }, (f: LibraryFolder) => f.path)
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.lib4_manage_libraries') })
          .onClick(() => this.onOpenLibraries())
          .id('manageLibraries')
      }
    }
  }

  private openLibraryLabel(): ResourceStr {
    return this.ownLibraryOpen || this.openLibraryName === '-' ? $r('app.string.collab_my_library') :
      this.openLibraryName;
  }

  private readOtherLibraries(): LibraryFolder[] {
    try {
      return sharedLibraries(getContext(this));
    } catch (e) {
      return [];
    }
  }

  /** Switches to the library in `path` (as Sync › Libraries does); nothing when it is open already. */
  private openLibrary(path: string): void {
    if (path === libraryRootPath() || !isNativeLibrary()) {
      return;
    }
    const context = getContext(this);
    try {
      switchLibrary(context, path);
      CollabCenter.librarySwitched(context);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'switch library failed: %{public}s', errorText(e));
    }
  }

  @Builder
  sectionHeader(label: Resource) {
    InkSectionHeader({ title: label, kind: InkSectionHeaderKind.SETTINGS })
      .padding({ left: Spacing.s3, right: Spacing.s3 })
  }

  @Builder
  searchField() {
    InkSidebarRow({
      icon: IconPaths.search,
      label: $r('app.string.search'),
      selected: this.isSelected('search'),
      field: true,
      controlId: 'sidebarSearch',
      onTap: () => this.onSelect('search')
    })
      .margin({ bottom: Spacing.s2 })
  }

  @Builder
  navRow(item: NavItem) {
    InkSidebarRow({
      icon: item.icon,
      label: item.label,
      count: this.countOf(item.id),
      selected: this.isSelected(item.id),
      controlId: `nav-${item.id}`,
      onTap: () => {
        if (item.id === 'tasks') {
          this.taskView = '';
        }
        this.onSelect(item.id);
      }
    })
  }

  /** A saved task view under Tasks (flow 9), with its open count. */
  @Builder
  viewRow(v: SidebarView) {
    InkSidebarRow({
      icon: IconPaths.bookmark,
      label: v.name,
      count: `${v.count}`,
      selected: this.viewOpen(v.name),
      indent: 1,
      small: true,
      controlId: `savedView-${v.name}`,
      onTap: () => {
        this.taskView = v.name;
        this.onSelect('tasks');
      }
    })
  }

  private viewOpen(name: string): boolean {
    return this.selected === 'tasks' && this.taskView === name;
  }

  @Builder
  folderRow(row: FolderRow) {
    Column() {
    InkSidebarRow({
      label: row.item.name,
      count: `${row.item.childCount}`,
      selected: this.isFolderSelected(row.item.path),
      indent: row.depth,
      grouped: false,
      onTap: () => this.onSelectFolder(row.item.path)
    }) {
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
      }
    }
    }
    .borderRadius(Radius.m)
    .backgroundColor(this.dropTarget === row.item.path ? this.c().accentContainer : Color.Transparent)
    .border(InkSelection.edge(this.c(), this.dropTarget === row.item.path))
    // Flow 1 `drag-move`: library tiles drop on a folder; the folder under them is highlighted.
    .onDragEnter(() => {
      this.dropTarget = LibraryDrag.movableInto(row.item.path).length > 0 ? row.item.path : '';
    })
    .onDragLeave(() => {
      if (this.dropTarget === row.item.path) {
        this.dropTarget = '';
      }
    })
    .onDrop(() => this.dropInto(row.item))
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

  /** Moves what was dragged into `folder`; the toast names where it went. */
  private dropInto(folder: LibraryItem): void {
    this.dropTarget = '';
    const paths = LibraryDrag.movableInto(folder.path);
    LibraryDrag.paths = [];
    if (paths.length === 0) {
      return;
    }
    const api = LibraryApi.of(getContext(this) as common.UIAbilityContext);
    let moved = 0;
    paths.forEach((p: string) => {
      try {
        api.move(p, folder.path);
        moved++;
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'drop move failed: %{public}s', JSON.stringify(e));
      }
    });
    if (moved === 0) {
      return;
    }
    bumpLibrary();
    AppStorage.setOrCreate<number>('inkstead.libraryDropped', Date.now());
    try {
      this.getUIContext().getPromptAction().showToast({
        message: moved === 1 ? $r('app.string.lib4_moved_to', isolate(folder.name)) :
          $r('app.string.lib4_moved_many_to', moved.toLocaleString(AppSettings.localeTag()), isolate(folder.name))
      });
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private isOpen(path: string): boolean {
    return this.expanded.indexOf(path) >= 0;
  }

  @Builder
  tagRow(t: TagNode) {
    InkSidebarRow({
      label: isolate(`#${t.tag.substring(t.tag.lastIndexOf('/') + 1)}`),
      count: t.count > 0 ? `${t.count}` : '',
      selected: this.isTagSelected(t.tag),
      indent: 2 + t.depth,
      small: true,
      onTap: () => this.onSelectTag(t.tag)
    })
  }

  @Builder
  footer() {
    Row({ space: Spacing.s2 }) {
      SyncStatusCard({ onOpen: () => this.onOpenSync() })
        .layoutWeight(1)
      InkToolbarButton({
        icon: IconPaths.settings,
        label: $r('app.string.settings'),
        controlId: 'openSettings',
        onTap: () => this.onOpenSettings()
      })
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
