// SPDX-License-Identifier: GPL-3.0-or-later

import { WindowCenter } from '../workspace/WindowCenter';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ExportFormat, ImportReport, LibraryFolder, LibraryItem, Mount, SortField, TrashEntry } from 'libinkstead_ohos.so';
import { AppSettings, FolderView } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { edges, formatDate, formatSize, lastSegment } from '../common/Format';
import { errorText, shareItemAsLibrary, sharedLibraries, switchLibrary } from '../core/CoreBridge';
import {
  exportFormatsOf, importFindings, ImportFinding, libraryExchanges, libraryImportsAppExports, ONENOTE_SUFFIXES
} from '../core/ExchangeBridge';
import { freshCacheDir, pickFile, pickFolder, pickZip, removeDir, saveExports, writeTextFile } from '../core/ExchangeFiles';
import { LibraryApi } from '../core/LibraryApi';
import { IconPaths } from '../design/IconPaths';
import { InkOpen } from '../design/Motion';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { ReadingFont } from '../design/ReadingFont';
import {
  importNotebook,
  isNotebookName,
  libraryImportsNotebooks,
  NOTEBOOK_IMPORT_SUFFIXES,
  notebookSummary
} from '../core/NotebookImport';
import { DOC_IMPORT_SUFFIXES, isDocPath, normalizeWebUrl, WebImportFailure, withoutDocSiblings } from '../document/DocModel';
import { DocThumb } from '../document/DocThumb';
import {
  importOffice, isOfficeName, libraryImportsOffice, OFFICE_IMPORT_SUFFIXES, officeFailureOf, OfficeOutcome, officeSummary
} from '../document/OfficeImport';
import { WebPageImport } from '../document/WebPageImport';
import { KnowledgeNewItem } from '../knowledge/KnowledgeNewItem';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { langOf } from '../knowledge/Dates';
import { InkIcon } from './InkIcon';
import { ItemSource, itemKey } from './ItemSource';
import { ExchangeProgress, findingTitle, ImportReportView } from './ImportReportView';
import { EmptyState, FolderPicker, NamePrompt, UndoBar } from './Overlays';
import { LibraryReadyCard } from './LibraryReadyCard';
import { DeviceSettings } from '../common/DeviceSettings';
import { PlannerSpec } from '../canvas/CanvasApi';
import { PlannerBuilder } from '../planner/PlannerBuilder';
import { SamplePage } from './SamplePage';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { lockActionFor } from '../encryption/AppLockModel';
import { EncryptionCenter } from '../encryption/EncryptionCenter';
import {
  encryptionActionFor,
  encryptionConfirmFor,
  encryptionErrorKind,
  ItemEncryptionAction
} from '../encryption/EncryptionModel';
import { CollabCenter } from '../collab/CollabCenter';
import { libraryHasLooks } from '../looks/LooksBridge';
import { folderColorHex, looksMenuFor, showsCover, withAlpha } from '../looks/LooksModel';
import { ColorSymbolSheet, CoverSheet } from '../looks/LooksSheets';
import { FolderArt, isDark, ItemGlyph, NotebookCover, PinBadge, PinMark } from '../looks/LooksViews';
import { shownName, shownNameText } from '../encryption/AppLockView';
import { inkContextMenu, inkDialog, inkMenu } from '../design/SheetStyle';

const UNDO_MS = 10000;
/** Width of a tile in the Pinned section on the library home (M9). */
const PINNED_TILE_WIDTH = 120;
const IMPORT_SUFFIXES: string[] = ['.md', '.markdown', '.txt', '.png', '.jpg', '.jpeg', '.heic', '.webp'];

/** A crumb of the breadcrumb: the folder path and its label. */
class Crumb {
  path: string;
  label: string;

  constructor(path: string, label: string) {
    this.path = path;
    this.label = label;
  }
}

/** Icon for an item kind. */
export function iconForKind(kind: string): string {
  switch (kind) {
    case 'folder':
      return IconPaths.folder;
    case 'notebook':
      return IconPaths.notebook;
    case 'note':
      return IconPaths.note;
    default:
      return IconPaths.image;
  }
}

/** Short badge on a tile: MD for notes, the extension for files. */
export function badgeFor(item: LibraryItem): string {
  if (item.kind === 'note') {
    return 'MD';
  }
  if (item.kind === 'file') {
    const dot = item.path.lastIndexOf('.');
    return dot > 0 ? item.path.substring(dot + 1).toUpperCase() : '';
  }
  return '';
}

/**
 * One folder of the library (ORG-01, 03, 04, 05, 15): breadcrumb, sort menu, grid or list
 * toggle, the "+" menu (Notebook, Markdown note, Folder, Import), a context menu per item
 * (Open, Rename, Move to..., Move to trash), swipe to delete in the list, and an Undo bar.
 * View and sort are remembered per folder.
 */
@Component
export struct LibraryView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  /** Flow 11: "Your library is ready" under the library's notebooks after the first run. */
  @StorageProp('inkstead.readyCard') readyCard: boolean = DeviceSettings.readyCard();
  /** The sample notebook while it is in the library's root, for the card. */
  @State sampleItem: LibraryItem | null = null;
  /** M8: lock badges and the item menu follow encryption changes (SYN-23). */
  @StorageProp('inkstead.encryptionVersion') @Watch('onEncryptionChange') encryptionVersion: number = 0;
  @State encryptionAvailable: boolean = false;
  @Link @Watch('onFolderChange') folderPath: string;
  @Prop columns: number = 2;
  onOpenItem: (item: LibraryItem) => void = () => {
  };

  @State grid: boolean = true;
  @State sortField: SortField = 'name';
  @State ascending: boolean = true;
  @State foldersFirst: boolean = true;
  @State itemCount: number = 0;
  @State crumbs: Crumb[] = [];

  // Overlays
  @State promptMode: string = '';
  @State promptInitial: string = '';
  @State moveFolders: LibraryItem[] = [];
  @State movePath: string = '';
  @State moveParent: string = '';
  @State undoVisible: boolean = false;
  @State undoMessage: ResourceStr = '';
  /** Web page to PDF (DOC-12): the address prompt, then the page being saved. */
  @State webPromptOpen: boolean = false;
  @State plannerOpen: boolean = false;
  @State webImportUrl: string = '';
  /** DOC-12: print the whole page (web view PDF) instead of the core's text PDF. */
  @State webImportFull: boolean = false;
  /** M6 "+" entries: 'checklist', 'template' or 'base' while its sheet is open. */
  @State knowledgeAction: string = '';
  /** M8: the progress card's message while an export or import runs, and the last import's report. */
  @State exchangeBusy: ResourceStr = '';
  @State importReport: ImportReport | null = null;
  /** M9: folder colors, covers and pins (a core from M9 on); the pinned items on the library home. */
  @State looksAvailable: boolean = false;
  @State pinned: LibraryItem[] = [];
  /** M8: shared items shown in this folder. */
  @State private mounts: Mount[] = [];
  /** M9: the folder whose "Color and symbol" sheet is open, the notebook whose "Cover" sheet is open. */
  @State colorSheetItem: LibraryItem | null = null;
  @State coverSheetItem: LibraryItem | null = null;

  private source: ItemSource = new ItemSource();
  private items: LibraryItem[] = [];
  private promptPath: string = '';
  private lastTrashed: TrashEntry | undefined = undefined;
  private undoTimer: number = -1;

  aboutToAppear(): void {
    this.encryptionAvailable = EncryptionCenter.available();
    this.onFolderChange();
  }

  onEncryptionChange(): void {
    this.encryptionAvailable = EncryptionCenter.available();
  }

  aboutToDisappear(): void {
    clearTimeout(this.undoTimer);
  }

  onFolderChange(): void {
    const view = AppSettings.folderView(this.folderPath);
    this.grid = view.grid;
    this.sortField = view.sort.field;
    this.ascending = view.sort.ascending;
    this.foldersFirst = view.sort.foldersFirst;
    this.reload();
  }

  reload(): void {
    const api = this.api();
    try {
      this.items = api.list(this.folderPath, {
        field: this.sortField,
        ascending: this.ascending,
        foldersFirst: this.foldersFirst
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'listFolder failed: %{public}s', errorText(e));
      if (this.folderPath.length > 0) {
        // The folder is gone (moved or trashed); go back to the root.
        this.folderPath = '';
        return;
      }
      this.items = [];
    }
    // A PDF's File.pdf.md and File.pdf.ink/ belong to it and are not shown on their own.
    this.items = withoutDocSiblings(this.items);
    this.source.setItems(this.items);
    this.itemCount = this.items.length;
    const sample = DeviceSettings.sampleFolder();
    this.sampleItem = this.folderPath.length === 0 && sample.length > 0 ?
      (this.items.find((i: LibraryItem) => i.path === sample) ?? null) : null;
    this.crumbs = this.buildCrumbs();
    this.reloadPinned(api);
    this.mounts = CollabCenter.mountsIn(this.folderPath);
  }

  /** M8: shared items shown in this folder (mounts). */
  @Builder
  mountSection() {
    Column({ space: Spacing.s2 }) {
      ForEach(this.mounts, (m: Mount) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.folder, color: this.c().accent })
          Column({ space: 2 }) {
            Text(m.name)
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .maxLines(1)
            Text(this.mountPath(m).length > 0 ? $r('app.string.collab_mount_shared') : $r('app.string.collab_mount_not_here'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(Spacing.s3)
        .borderRadius(Radius.m)
        .backgroundColor(this.c().surfaceSunken)
        .onClick(() => this.openMount(m))
        .bindContextMenu(this.mountMenu(m), ResponseType.LongPress, inkContextMenu())
        .id(`mount-${m.name}`)
      }, (m: Mount) => `${m.id}|${m.name}`)
    }
    .width('100%')
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
  }

  @Builder
  mountMenu(m: Mount) {
    Menu() {
      MenuItem({ content: $r('app.string.collab_mount_remove') })
        .onClick(() => {
          CollabCenter.removeMount(m.id);
          this.reload();
        })
    }
  }

  /** The shared library of a mount on this device, '' when it never joined it. */
  private mountPath(m: Mount): string {
    const found = sharedLibraries(getContext(this)).find((f: LibraryFolder) => f.id === m.libraryId);
    return found === undefined ? '' : found.path;
  }

  /** Opens a mount's library; a folder in it opens too. */
  private openMount(m: Mount): void {
    const path = this.mountPath(m);
    if (path.length === 0) {
      try {
        promptAction.showToast({ message: $r('app.string.collab_mount_elsewhere', m.name), duration: Motion.toastHold });
      } catch (e) {
        // Toasts are best effort.
      }
      return;
    }
    const context = getContext(this);
    try {
      switchLibrary(context, path);
      CollabCenter.librarySwitched(context);
      if (m.kind === 'folder' && m.item.length > 0) {
        this.folderPath = m.item;
      }
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'opening a mount failed: %{public}s', errorText(e));
    }
  }

  /** M9: the Pinned section above the items, on the library home only. */
  private reloadPinned(api: LibraryApi): void {
    this.looksAvailable = libraryHasLooks(api.raw());
    if (!this.looksAvailable || this.folderPath.length > 0) {
      this.pinned = [];
      return;
    }
    try {
      this.pinned = withoutDocSiblings(api.pinnedItems());
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'pinnedItems failed: %{public}s', errorText(e));
      this.pinned = [];
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.toolbarRow()
        if (this.pinned.length > 0 && this.folderPath.length === 0) {
          this.pinnedSection()
        }
        if (this.mounts.length > 0) {
          this.mountSection()
        }
        if (this.itemCount === 0 && this.mounts.length === 0) {
          if (this.folderPath.length === 0) {
            if (this.showsReadyCard()) {
              Column() {
                this.readyCardView()
              }
              .padding(Spacing.s4)
            }
            EmptyState({
              icon: IconPaths.notebook,
              message: $r('app.string.empty_library'),
              primaryLabel: $r('app.string.new_notebook'),
              secondaryLabel: $r('app.string.import'),
              onPrimary: () => this.newNotebook(),
              onSecondary: () => this.importFiles()
            })
          } else {
            EmptyState({
              icon: IconPaths.folder,
              message: $r('app.string.empty_folder'),
              primaryLabel: $r('app.string.new_notebook'),
              secondaryLabel: $r('app.string.import'),
              onPrimary: () => this.newNotebook(),
              onSecondary: () => this.importFiles()
            })
          }
        } else if (this.grid) {
          this.gridView()
        } else {
          this.listView()
        }
      }
      .width('100%')
      .height('100%')

      if (this.undoVisible) {
        UndoBar({
          message: this.undoMessage,
          actionLabel: $r('app.string.undo'),
          onAction: () => this.undoTrash()
        })
      }

      if (this.promptMode.length > 0) {
        NamePrompt({
          heading: this.promptMode === 'rename' ? $r('app.string.rename') :
            this.promptMode === 'share' ? $r('app.string.collab_your_name') : $r('app.string.new_folder'),
          initial: this.promptInitial,
          confirmLabel: this.promptMode === 'rename' ? $r('app.string.rename') :
            this.promptMode === 'share' ? $r('app.string.collab_share_item_button') : $r('app.string.create'),
          onDone: (name: string) => this.finishPrompt(name),
          onCancel: () => {
            this.promptMode = '';
          }
        })
      }

      if (this.plannerOpen) {
        PlannerBuilder({
          title: this.text($r('app.string.planner_default_title'), 'Planner'),
          onCreate: (spec: PlannerSpec) => this.newPlanner(spec),
          onClose: () => {
            this.plannerOpen = false;
          }
        })
      }

      if (this.webPromptOpen) {
        NamePrompt({
          heading: this.webImportFull ? $r('app.string.web_import_full_heading') : $r('app.string.web_import_heading'),
          initial: '',
          confirmLabel: $r('app.string.web_import_action'),
          onDone: (text: string) => this.startWebImport(text),
          onCancel: () => {
            this.webPromptOpen = false;
          }
        })
      }

      if (this.knowledgeAction.length > 0) {
        KnowledgeNewItem({
          action: this.knowledgeAction,
          parent: this.folderPath,
          onDone: (item: LibraryItem) => {
            this.knowledgeAction = '';
            this.onOpenItem(item);
          },
          onCancel: () => {
            this.knowledgeAction = '';
          }
        })
      }

      if (this.webImportUrl.length > 0) {
        WebPageImport({
          url: this.webImportUrl,
          parent: this.folderPath,
          fullPage: this.webImportFull,
          onDone: (item: LibraryItem) => {
            this.webImportUrl = '';
            bumpLibrary();
            this.toast($r('app.string.web_import_done'));
            this.onOpenItem(item);
          },
          onFail: (reason: WebImportFailure, message: string) => {
            this.webImportUrl = '';
            hilog.warn(0x0000, 'Inkstead', 'web import failed (%{public}s): %{public}s', reason, message);
            this.toast(reason === 'load' ? $r('app.string.web_import_load_failed') :
              reason === 'empty' ? $r('app.string.web_import_empty') : $r('app.string.web_import_failed'));
          },
          onCancel: () => {
            this.webImportUrl = '';
          }
        })
      }

      if (this.importReport !== null) {
        ImportReportView({
          report: this.importReport,
          onClose: () => {
            this.importReport = null;
          },
          onShow: (folder: string) => {
            this.importReport = null;
            this.folderPath = folder;
          },
          onSave: () => this.saveReport()
        })
      }

      if (this.exchangeBusy !== '') {
        ExchangeProgress({ message: this.exchangeBusy })
      }

      if (this.colorSheetItem !== null) {
        ColorSymbolSheet({
          item: this.colorSheetItem,
          onDone: () => {
            this.colorSheetItem = null;
          }
        })
      }

      if (this.coverSheetItem !== null) {
        CoverSheet({
          item: this.coverSheetItem,
          onDone: () => {
            this.coverSheetItem = null;
          }
        })
      }

      if (this.movePath.length > 0) {
        FolderPicker({
          folders: this.moveFolders,
          movingPath: this.movePath,
          currentParent: this.moveParent,
          onPick: (target: string) => this.finishMove(target),
          onCancel: () => {
            this.movePath = '';
          }
        })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  // Toolbar: breadcrumb, sort, view, new

  @Builder
  toolbarRow() {
    Row({ space: Spacing.s1 }) {
      Scroll() {
        Row() {
          ForEach(this.crumbs, (crumb: Crumb, i: number) => {
            if (i > 0) {
              InkIcon({ path: IconPaths.chevronRight, color: this.c().outlineStrong, iconSize: 16, directional: true })
            }
            Text(i === 0 ? $r('app.string.all_notes') : crumb.label)
              .fontSize(TypeSize.subhead)
              .fontWeight(i === this.crumbs.length - 1 ? FontWeights.headline : FontWeights.subhead)
              .fontColor(i === this.crumbs.length - 1 ? this.c().onSurface : this.c().accent)
              .maxLines(1)
              .padding(edges(Spacing.s1, Spacing.s1, Spacing.s2, Spacing.s2))
              .onClick(() => {
                this.folderPath = crumb.path;
              })
              .id(`crumb-${i}`)
          }, (crumb: Crumb) => crumb.path)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .align(Alignment.Start)

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.sort, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.sort'))
      .bindMenu(this.sortMenu(), inkMenu())
      .id('sortButton')

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: this.grid ? IconPaths.listView : IconPaths.grid, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText(this.grid ? $r('app.string.view_list') : $r('app.string.view_grid'))
      .onClick(() => this.toggleView())
      .id('viewToggle')

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.plus, color: this.c().accent })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(this.c().accentContainer)
      .accessibilityText($r('app.string.new_item'))
      .bindMenu(this.newMenu(), inkMenu())
      .id('newButton')
    }
    .width('100%')
    .height(Size.hitTarget + Spacing.s2)
    .padding(edges(Spacing.s3, Spacing.s2, 0, 0))
  }

  @Builder
  sortMenu() {
    Menu() {
      MenuItemGroup({ header: $r('app.string.sort_by') }) {
        this.sortItem($r('app.string.sort_name'), 'name')
        this.sortItem($r('app.string.sort_modified'), 'modified')
        this.sortItem($r('app.string.sort_created'), 'created')
        this.sortItem($r('app.string.sort_size'), 'size')
        this.sortItem($r('app.string.sort_kind'), 'kind')
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.sort_ascending') })
          .selected(this.ascending)
          .selectIcon(true)
          .onClick(() => this.setSort(this.sortField, true, this.foldersFirst))
        MenuItem({ content: $r('app.string.sort_descending') })
          .selected(!this.ascending)
          .selectIcon(true)
          .onClick(() => this.setSort(this.sortField, false, this.foldersFirst))
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.folders_first') })
          .selected(this.foldersFirst)
          .selectIcon(true)
          .onClick(() => this.setSort(this.sortField, this.ascending, !this.foldersFirst))
      }
    }
  }

  @Builder
  sortItem(label: Resource, field: SortField) {
    MenuItem({ content: label })
      .selected(this.sortField === field)
      .selectIcon(true)
      .onClick(() => this.setSort(field, field === 'name' || field === 'kind' ? true : false, this.foldersFirst))
  }

  @Builder
  newMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.notebook'), labelInfo: $r('app.string.notebook_hint') })
        .onClick(() => this.newNotebook())
      MenuItem({ content: $r('app.string.markdown_note'), labelInfo: $r('app.string.markdown_note_hint') })
        .onClick(() => this.newNote())
      MenuItem({ content: $r('app.string.whiteboard'), labelInfo: $r('app.string.whiteboard_hint') })
        .onClick(() => this.newWhiteboard())
      MenuItem({ content: $r('app.string.planner'), labelInfo: $r('app.string.planner_hint') })
        .onClick(() => {
          this.plannerOpen = true;
        })
      MenuItem({ content: $r('app.string.folder') })
        .onClick(() => this.startPrompt('newFolder', '', this.newFolderName()))
      MenuItem({ content: $r('app.string.import'), labelInfo: $r('app.string.import_hint') })
        .onClick(() => this.importFiles())
      if (this.exchanges()) {
        MenuItem({ content: $r('app.string.ex_import_vault') })
          .onClick(() => this.importFromFolder())
          .id('importVault')
        MenuItem({ content: $r('app.string.ex_import_zip') })
          .onClick(() => this.importFromZip())
          .id('importZip')
        if (this.importsAppExports()) {
          MenuItemGroup({ header: $r('app.string.ex_import_apps') }) {
            MenuItem({ content: 'Evernote', labelInfo: $r('app.string.ex_import_evernote_hint') })
              .onClick(() => this.importAppExport(['.enex']))
              .id('importEvernote')
            MenuItem({ content: 'OneNote', labelInfo: $r('app.string.ex_import_onenote_hint') })
              .onClick(() => this.importAppExport(ONENOTE_SUFFIXES))
              .id('importOneNote')
            MenuItem({ content: 'Niman', labelInfo: $r('app.string.ex_import_niman_hint') })
              .onClick(() => this.importFromFolder())
              .id('importNiman')
            MenuItem({ content: 'Noteful', labelInfo: $r('app.string.ex_import_noteful_hint') })
              .onClick(() => this.importFiles(['.pdf']))
              .id('importNoteful')
            MenuItem({ content: 'StarNote', labelInfo: $r('app.string.ex_import_starnote_hint') })
              .onClick(() => this.importFiles(['.pdf']))
              .id('importStarNote')
          }
        }
        MenuItem({ content: this.folderPath.length === 0 ? $r('app.string.ex_export_library') : $r('app.string.ex_export_folder') })
          .onClick(() => this.exportItem(this.folderPath, 'zip'))
          .id('exportFolder')
      }
      MenuItem({ content: $r('app.string.web_import'), labelInfo: $r('app.string.web_import_hint') })
        .onClick(() => {
          this.webImportFull = false;
          this.webPromptOpen = true;
        })
      MenuItem({ content: $r('app.string.web_import_full'), labelInfo: $r('app.string.web_import_full_hint') })
        .onClick(() => {
          this.webImportFull = true;
          this.webPromptOpen = true;
        })
      MenuItem({ content: $r('app.string.kn_new_checklist'), labelInfo: $r('app.string.kn_new_checklist_hint') })
        .onClick(() => {
          this.knowledgeAction = 'checklist';
        })
      MenuItem({ content: $r('app.string.kn_new_from_template'), labelInfo: $r('app.string.kn_new_from_template_hint') })
        .onClick(() => {
          this.knowledgeAction = 'template';
        })
      MenuItem({ content: $r('app.string.kn_new_base'), labelInfo: $r('app.string.kn_new_base_hint') })
        .onClick(() => {
          this.knowledgeAction = 'base';
        })
    }
  }

  // Grid and list

  /** M9: the pinned items in pin order, the same tiles as the grid, scrolling sideways. */
  @Builder
  pinnedSection() {
    Column({ space: Spacing.s2 }) {
      Text($r('app.string.pinned'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurfaceMuted)
        .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
      Scroll() {
        Row({ space: Spacing.s4 }) {
          ForEach(this.pinned, (item: LibraryItem) => {
            Column() {
              this.tile(item)
            }
            .width(PINNED_TILE_WIDTH)
          }, (item: LibraryItem) => `pin|${itemKey(item)}`)
        }
        .alignItems(VerticalAlign.Top)
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s2))
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .align(Alignment.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: Spacing.s2 })
    .border({ width: { bottom: 1 }, color: this.c().outline })
    .id('pinnedSection')
  }

  @Builder
  gridView() {
    Grid() {
      LazyForEach(this.source, (item: LibraryItem) => {
        GridItem() {
          this.tile(item)
        }
      }, (item: LibraryItem) => itemKey(item))
      if (this.showsReadyCard()) {
        GridItem() {
          this.readyCardView()
        }
        .columnStart(0)
        .columnEnd(Math.max(0, this.columns - 1))
      }
    }
    .columnsTemplate(this.template())
    .columnsGap(Spacing.s4)
    .rowsGap(Spacing.s6)
    .padding(Spacing.s4)
    .width('100%')
    .layoutWeight(1)
    .cachedCount(8)
    .id('libraryGrid')
  }

  @Builder
  tile(item: LibraryItem) {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.BottomStart }) {
          if (item.kind === 'note' && item.encrypted === true) {
            // No preview for an encrypted note: a lock and "Encrypted".
            Column({ space: Spacing.s2 }) {
              InkIcon({ path: IconPaths.lock, color: this.c().outlineStrong, iconSize: 32 })
              Text($r('app.string.enc_encrypted'))
                .fontSize(TypeSize.caption)
                .fontWeight(FontWeights.caption)
                .fontColor(this.c().onSurfaceMuted)
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
          } else if (item.kind === 'notebook' && item.encrypted === true) {
            // No cover or page preview for an encrypted notebook: a plain cover colour with a lock,
            // a shield lock for a locked notebook (PAG-25).
            Column() {
              InkIcon({
                path: item.locked === true ? IconPaths.lockShield : IconPaths.lock,
                color: this.c().onAccentContainer,
                iconSize: 32
              })
                .accessibilityText(item.locked === true ? $r('app.string.applock_locked_notebook') : $r('app.string.enc_encrypted'))
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.c().accentContainer)
            .borderRadius(Radius.m)
            .id(`lockedCover-${item.path}`)
          } else if (item.kind === 'folder') {
            // M9: the folder in its color, with its symbol.
            Column() {
              FolderArt({ color: item.color ?? '', symbol: item.symbol ?? '', artSize: 48 })
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
          } else {
            Column() {
              InkIcon({ path: iconForKind(item.kind), color: this.c().outlineStrong, iconSize: 32 })
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
          }
          if (item.kind === 'notebook' && item.path === DeviceSettings.sampleFolder() && item.encrypted !== true) {
            // The sample shows its first page (flow 1, Q-UI-14).
            SamplePage({ path: item.path, modifiedMs: item.modifiedMs })
          } else if (showsCover(item)) {
            // M9: the notebook's cover over the plain tile, once it is drawn.
            NotebookCover({ item: item })
          }
          if (item.kind === 'file' && isDocPath(item.path)) {
            DocThumb({ path: item.path, modifiedMs: item.modifiedMs })
          }
          if (badgeFor(item).length > 0) {
            Text(badgeFor(item))
              .fontSize(TypeSize.caption)
              .fontWeight(FontWeights.caption)
              .fontColor(this.c().onSurfaceMuted)
              .padding(edges(Spacing.s1, Spacing.s1, 2, 2))
              .margin(Spacing.s2)
              .borderRadius(Radius.s)
              .backgroundColor(this.c().surfaceSunken)
          }
        }
        .width('100%')
        .aspectRatio(item.kind === 'folder' ? 1.2 : 0.75)
        .borderRadius(Radius.m)
        .border({ width: 1, color: this.tileBorder(item) })
        .backgroundColor(this.tileBackground(item))
        // Open notebook (design/motion.md): the page grows out of this tile.
        .onAreaChange((_old: Area, area: Area) => InkOpen.place(item.path, area))
        if (item.pinned === true) {
          PinBadge()
            .margin(Spacing.s1 + 2)
        }
      }
      .width('100%')

      Row({ space: Spacing.s1 }) {
        if (item.encrypted === true) {
          InkIcon({ path: IconPaths.lock, iconSize: 14, color: this.c().onSurfaceMuted })
            .margin({ top: 2 })
            .accessibilityText($r('app.string.enc_encrypted'))
        }
        Text(shownName(item))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontFamily(ReadingFont.family(FontWeights.headline, false))
          .fontColor(this.c().onSurface)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .margin({ top: Spacing.s2 })
      this.metaText(item)
    }
    .alignItems(HorizontalAlign.Start)
    .onClick(() => this.onOpenItem(item))
    .bindContextMenu(this.itemMenu(item), ResponseType.LongPress, inkContextMenu())
    .accessibilityText(shownNameText(getContext(this), item))
    // ArkUI has no named screen reader actions: say where the menu is (UI-20 item 4).
    .accessibilityDescription($r('app.string.a11y_item_actions'))
    .id(`item-${item.path}`)
  }

  @Builder
  metaText(item: LibraryItem) {
    if (item.kind === 'folder') {
      Text($r('app.plural.items_count', item.childCount, item.childCount))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    } else {
      Text(formatDate(item.modifiedMs, AppSettings.localeTag()))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
  }

  private showsReadyCard(): boolean {
    return this.folderPath.length === 0 && this.readyCard;
  }

  @Builder
  readyCardView() {
    LibraryReadyCard({
      hasSample: this.sampleItem !== null,
      onOpenSample: () => {
        if (this.sampleItem !== null) {
          this.onOpenItem(this.sampleItem);
        }
      },
      onNewNotebook: () => this.newNotebook(),
      onDeleteSample: () => {
        if (this.sampleItem !== null) {
          this.moveToTrash(this.sampleItem);
        }
      },
      onHide: () => DeviceSettings.setReadyCard(false)
    })
  }

  @Builder
  listView() {
    List() {
      LazyForEach(this.source, (item: LibraryItem) => {
        ListItem() {
          this.listRow(item)
        }
        .swipeAction({ end: this.swipeDelete(item) })
      }, (item: LibraryItem) => itemKey(item))
      if (this.showsReadyCard()) {
        ListItem() {
          Column() {
            this.readyCardView()
          }
          .padding(Spacing.s4)
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
    .divider({ strokeWidth: 1, color: this.c().outline, startMargin: Spacing.s4 + 32, endMargin: Spacing.s4 })
    .cachedCount(12)
    .id('libraryList')
  }

  @Builder
  listRow(item: LibraryItem) {
    Row({ space: Spacing.s3 }) {
      ItemGlyph({ item: item, fallback: this.c().onSurfaceMuted })
      Column() {
        Row({ space: Spacing.s1 }) {
          Text(shownName(item))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (item.pinned === true) {
            PinMark()
          }
          if (item.encrypted === true) {
            InkIcon({ path: IconPaths.lock, iconSize: 14, color: this.c().onSurfaceMuted })
              .accessibilityText($r('app.string.enc_encrypted'))
          }
        }
        this.metaText(item)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (item.kind !== 'folder') {
        Text(formatSize(item.size, AppSettings.localeTag()))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + Spacing.s3 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
    .backgroundColor(this.c().surface)
    .onClick(() => this.onOpenItem(item))
    .bindContextMenu(this.itemMenu(item), ResponseType.LongPress, inkContextMenu())
    .accessibilityDescription($r('app.string.a11y_item_actions'))
    .id(`row-${item.path}`)
  }

  @Builder
  swipeDelete(item: LibraryItem) {
    Button($r('app.string.delete'))
      .fontColor(this.c().onDanger)
      .backgroundColor(this.c().danger)
      .type(ButtonType.Normal)
      .height('100%')
      .padding(edges(Spacing.s6, Spacing.s6, 0, 0))
      .onClick(() => this.moveToTrash(item))
  }

  @Builder
  itemMenu(item: LibraryItem) {
    Menu() {
      MenuItem({ content: $r('app.string.open') })
        .onClick(() => this.onOpenItem(item))
      // M9: a window of its own, on tablets and 2-in-1 devices.
      if (item.kind !== 'folder' && WindowCenter.canOpen()) {
        MenuItem({ content: $r('app.string.tabs_new_window') })
          .onClick(() => {
            WindowCenter.open(getContext(this) as common.UIAbilityContext, item.path);
          })
          .id('itemNewWindow')
      }
      // A hidden title isn't shown in the rename field either (PAG-25).
      if (item.titleHidden !== true) {
        MenuItem({ content: $r('app.string.rename') })
          .onClick(() => this.startPrompt('rename', item.path, item.name))
      }
      MenuItem({ content: $r('app.string.move_to_ellipsis') })
        .onClick(() => this.startMove(item))
      if (this.looksAvailable) {
        MenuItem((): void => this.symbolMenuRow($r('sys.symbol.pin_fill'),
          looksMenuFor(item).pinLabel === 'unpin' ? $r('app.string.looks_unpin') : $r('app.string.looks_pin')))
          .onClick(() => this.togglePin(item))
          .id('pinItem')
        if (looksMenuFor(item).colorAndSymbol) {
          MenuItem((): void => this.symbolMenuRow($r('sys.symbol.paintpalette'), $r('app.string.looks_color_symbol_menu')))
            .onClick(() => {
              this.colorSheetItem = item;
            })
            .id('colorSymbolItem')
        }
        if (looksMenuFor(item).cover) {
          MenuItem((): void => this.symbolMenuRow($r('sys.symbol.book_pages'), $r('app.string.looks_cover_menu')))
            .onClick(() => {
              this.coverSheetItem = item;
            })
            .id('coverItem')
        }
      }
      if (this.exchanges()) {
        ForEach(exportFormatsOf(item.kind), (format: ExportFormat) => {
          MenuItem({ content: exportLabel(format) })
            .onClick(() => this.exportItem(item.path, format))
            .id(`export-${format}`)
        }, (format: ExportFormat) => format)
      }
      if (this.encryptionAvailable && this.encryptionAction(item) === 'encrypt') {
        MenuItem((): void => this.iconMenuRow(IconPaths.lock, $r('app.string.enc_encrypt_menu')))
          .onClick(() => this.startEncrypt(item))
          .id('encryptItem')
      } else if (this.encryptionAvailable && this.encryptionAction(item) === 'decrypt') {
        MenuItem((): void => this.iconMenuRow(IconPaths.lockOpen, $r('app.string.enc_remove_menu')))
          .onClick(() => this.startDecrypt(item))
          .id('decryptItem')
      }
      // M9: Lock notebook and Remove lock (PAG-25).
      if (this.encryptionAvailable && AppLockCenter.lib() !== undefined && lockActionFor(item) === 'lock') {
        MenuItem((): void => this.iconMenuRow(IconPaths.lock, $r('app.string.applock_lock_notebook')))
          .onClick(() => this.startLock(item))
          .id('lockNotebook')
      } else if (this.encryptionAvailable && AppLockCenter.lib() !== undefined && lockActionFor(item) === 'removeLock') {
        MenuItem((): void => this.iconMenuRow(IconPaths.lockOpen, $r('app.string.applock_remove_lock')))
          .onClick(() => this.startRemoveLock(item))
          .id('removeLock')
      }
      if (this.canShareItem(item)) {
        MenuItem((): void => this.iconMenuRow(IconPaths.link, $r('app.string.collab_share_item_menu')))
          .onClick(() => this.confirmShareItem(item))
          .id('shareItem')
      }
      MenuItem({ content: $r('app.string.move_to_trash') })
        .onClick(() => this.moveToTrash(item))
    }
  }

  /** A menu entry with one of the app's line icons, which plain MenuItems can't tint. */
  @Builder
  iconMenuRow(icon: string, label: Resource) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, iconSize: 20, color: this.c().onSurface })
      Text(label)
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurface)
    }
    .constraintSize({ minWidth: 160, minHeight: 48 })
    .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
  }

  /** A menu entry with a system symbol (M9). */
  @Builder
  symbolMenuRow(symbol: Resource, label: Resource) {
    Row({ space: Spacing.s3 }) {
      SymbolGlyph(symbol)
        .fontSize(20)
        .fontColor([this.c().onSurface])
      Text(label)
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurface)
    }
    .constraintSize({ minWidth: 160, minHeight: 48 })
    .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
  }

  // Actions

  private togglePin(item: LibraryItem): void {
    try {
      this.api().setPinned(item.path, item.pinned !== true);
      bumpLibrary();
    } catch (e) {
      this.fail('setPinned', e);
    }
  }

  /** M9: a colored folder's tile is tinted with its color at 15% and has a border in it. */
  private tileBackground(item: LibraryItem): string {
    if (item.kind !== 'folder') {
      return this.c().surfaceRaised;
    }
    const color = folderColorHex(item.color, isDark(this.colorMode));
    return color === undefined ? this.c().surfaceSunken : withAlpha(color, 0.15);
  }

  private tileBorder(item: LibraryItem): string {
    const color = item.kind === 'folder' ? folderColorHex(item.color, isDark(this.colorMode)) : undefined;
    return color ?? this.c().outline;
  }

  private setSort(field: SortField, ascending: boolean, foldersFirst: boolean): void {
    this.sortField = field;
    this.ascending = ascending;
    this.foldersFirst = foldersFirst;
    this.saveView();
    this.reload();
  }

  private toggleView(): void {
    this.grid = !this.grid;
    this.saveView();
  }

  private saveView(): void {
    const view = new FolderView();
    view.grid = this.grid;
    view.sort = { field: this.sortField, ascending: this.ascending, foldersFirst: this.foldersFirst };
    AppSettings.setFolderView(this.folderPath, view);
  }

  private newNotebook(): void {
    try {
      const item = this.api().createNotebook(this.folderPath, this.text($r('app.string.untitled_notebook'), 'Notebook'));
      bumpLibrary();
      this.onOpenItem(item);
    } catch (e) {
      this.fail('createNotebookIn', e);
    }
  }

  private newWhiteboard(): void {
    try {
      const item = this.api().raw().createWhiteboard(this.folderPath, this.text($r('app.string.untitled_whiteboard'), 'Whiteboard'));
      bumpLibrary();
      this.onOpenItem(item);
    } catch (e) {
      this.fail('createWhiteboard', e);
    }
  }

  private newPlanner(spec: PlannerSpec): void {
    this.plannerOpen = false;
    try {
      const item = this.api().raw().createPlanner(this.folderPath, spec);
      bumpLibrary();
      this.onOpenItem(item);
    } catch (e) {
      this.fail('createPlanner', e);
    }
  }

  private newNote(): void {
    try {
      const title = this.text($r('app.string.untitled_note'), 'Untitled');
      // A folder with a default template starts its notes from it (MD-11 step 7).
      const item = Knowledge.of(getContext(this)).createNoteWithFolderDefault(this.folderPath, title,
        langOf(AppSettings.languageTag())) ?? this.api().createNote(this.folderPath, title);
      bumpLibrary();
      this.onOpenItem(item);
    } catch (e) {
      // A note in an encrypted folder is encrypted at once, which needs the key (SYN-23).
      if (this.encryptionAvailable && encryptionErrorKind(errorText(e)) === 'locked') {
        EncryptionCenter.ask('unlock', 'encrypt', () => this.newNote());
        return;
      }
      this.fail('createNote', e);
    }
  }

  private newFolderName(): string {
    return this.text($r('app.string.new_folder'), 'New folder');
  }

  private startPrompt(mode: string, path: string, initial: string): void {
    this.promptPath = path;
    this.promptInitial = initial;
    this.promptMode = mode;
  }

  private finishPrompt(name: string): void {
    const mode = this.promptMode;
    this.promptMode = '';
    if (mode === 'share') {
      this.shareItem(this.promptPath, name.trim());
      return;
    }
    const api = this.api();
    try {
      if (mode === 'rename') {
        const current = this.items.find((i: LibraryItem) => i.path === this.promptPath);
        if (current !== undefined && current.name === name) {
          return;
        }
        const clash = this.items.find((i: LibraryItem) => i.path !== this.promptPath &&
          i.name.toLowerCase() === name.toLowerCase() && current !== undefined && i.kind === current.kind);
        if (clash !== undefined) {
          this.toast($r('app.string.name_taken', name));
          return;
        }
        api.rename(this.promptPath, name);
      } else {
        api.createFolder(this.folderPath, name);
      }
      bumpLibrary();
    } catch (e) {
      this.fail(mode === 'rename' ? 'renameItem' : 'createFolder', e);
    }
  }

  private startMove(item: LibraryItem): void {
    try {
      this.moveFolders = this.api().allFolders({ field: 'name', ascending: true, foldersFirst: true });
    } catch (e) {
      this.moveFolders = [];
    }
    this.moveParent = item.parent;
    this.movePath = item.path;
  }

  private finishMove(target: string): void {
    const path = this.movePath;
    this.movePath = '';
    try {
      this.api().move(path, target);
      bumpLibrary();
      this.toast($r('app.string.toast_moved'));
    } catch (e) {
      this.fail('moveItem', e);
    }
  }

  private moveToTrash(item: LibraryItem): void {
    try {
      this.lastTrashed = this.api().trash(item.path);
      bumpLibrary();
      this.showUndo($r('app.string.toast_moved_to_trash'));
    } catch (e) {
      this.fail('trashItem', e);
    }
  }

  private undoTrash(): void {
    const entry = this.lastTrashed;
    this.undoVisible = false;
    clearTimeout(this.undoTimer);
    if (entry === undefined) {
      return;
    }
    this.lastTrashed = undefined;
    try {
      this.api().restore(entry.id);
      bumpLibrary();
    } catch (e) {
      this.fail('restoreTrash', e);
    }
  }

  private showUndo(message: ResourceStr): void {
    clearTimeout(this.undoTimer);
    this.undoMessage = message;
    this.undoVisible = true;
    this.undoTimer = setTimeout(() => {
      this.undoVisible = false;
    }, UNDO_MS);
  }

  /** ORG-15 single files: copies each picked file into the app cache, then into this folder. */
  /** `suffixes` narrows the picker, for example to the PDF exports of Noteful and StarNote. */
  private importFiles(suffixes?: string[]): void {
    const context = getContext(this) as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 20;
    options.fileSuffixFilters = suffixes ??
      IMPORT_SUFFIXES.concat(DOC_IMPORT_SUFFIXES).concat(NOTEBOOK_IMPORT_SUFFIXES).concat(OFFICE_IMPORT_SUFFIXES);
    const documentPicker = new picker.DocumentViewPicker(context);
    documentPicker.select(options).then((uris: string[]) => {
      let imported = 0;
      const api = this.api();
      const summaries: string[] = [];
      const office: OfficeOutcome[] = [];
      const tmpDir = `${context.cacheDir}/import`;
      try {
        if (!fs.accessSync(tmpDir)) {
          fs.mkdirSync(tmpDir, true);
        }
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'import: no temp folder: %{public}s', errorText(e));
      }
      for (const uri of uris) {
        const name = decodeURIComponent(lastSegment(uri));
        const tmp = `${tmpDir}/${name}`;
        try {
          const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
          fs.copyFileSync(file.fd, tmp);
          fs.closeSync(file);
          if (isNotebookName(name) && libraryImportsNotebooks(api.raw())) {
            // M8: Goodnotes and Notability notebooks are converted, with the ink as strokes.
            const report = importNotebook(api.raw(), tmp, this.folderPath);
            summaries.push(notebookSummary(context.resourceManager, report));
          } else if (isOfficeName(name) && libraryImportsOffice(api.raw())) {
            // DOC-11: a text PDF from the core, with the original next to it.
            try {
              importOffice(api.raw(), tmp, this.folderPath);
              office.push({ name: name, failure: '' });
            } catch (e) {
              const message = errorText(e);
              hilog.warn(0x0000, 'Inkstead', 'office import of %{public}s: %{public}s', name, message);
              office.push({ name: name, failure: officeFailureOf(message) });
            }
            api.importFile(tmp, this.folderPath);
          } else {
            api.importFile(tmp, this.folderPath);
          }
          imported++;
        } catch (e) {
          hilog.error(0x0000, 'Inkstead', 'import of %{public}s failed: %{public}s', name, errorText(e));
        }
        try {
          fs.unlinkSync(tmp);
        } catch (e) {
          // Already gone.
        }
      }
      const officeFailed = office.some((o: OfficeOutcome) => o.failure !== '');
      if (uris.length > 0) {
        bumpLibrary();
        if (imported === uris.length && office.length > 0 && !officeFailed) {
          this.toast($r('app.string.office_converted'));
        } else {
          this.toast(imported === uris.length ? $r('app.plural.files_imported', imported, imported) :
            $r('app.string.import_partial', imported, uris.length));
        }
      }
      if (officeFailed) {
        promptAction.showDialog(inkDialog({
          title: $r('app.string.office_title'),
          message: officeSummary(context.resourceManager, office),
          buttons: [{ text: $r('app.string.done'), color: this.c().accent }]
        })).catch(() => {
        });
      }
      if (summaries.length > 0) {
        promptAction.showDialog(inkDialog({
          title: $r('app.string.nbi_title'),
          message: summaries.join('\n\n'),
          buttons: [{ text: $r('app.string.done'), color: this.c().accent }]
        })).catch(() => {
        });
      }
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'document picker failed: %{public}s', e.message);
    });
  }

  // M8: encrypted notes, notebooks and folders (SYN-23)

  private encryptionAction(item: LibraryItem): ItemEncryptionAction {
    // M9: a locked notebook loses its encryption with its lock ("Remove lock").
    if (item.locked === true) {
      return 'none';
    }
    // Files that belong to a PDF (File.pdf.md) are never shown; the rest follows the model.
    return isDocPath(item.path) ? 'none' : encryptionActionFor(item);
  }

  /** Set-up sheet when there is no password yet, the unlock screen when locked, then encrypt. */
  // M8: "Share with people…" makes a new library of a folder, note or notebook, shared from here.

  private canShareItem(item: LibraryItem): boolean {
    return (item.kind === 'folder' || item.kind === 'note' || item.kind === 'notebook') && item.encrypted !== true &&
      CollabCenter.canShare();
  }

  private confirmShareItem(item: LibraryItem): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.collab_share_item_title', item.name),
      message: $r('app.string.collab_share_item_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.collab_continue'), color: this.c().accent }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        this.startPrompt('share', item.path, CollabCenter.displayName());
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private shareItem(path: string, name: string): void {
    const lib = CollabCenter.library();
    if (lib === undefined || name.length === 0) {
      return;
    }
    const context = getContext(this);
    this.exchangeBusy = $r('app.string.collab_sharing');
    shareItemAsLibrary(context, lib, path, name).then(() => {
      this.exchangeBusy = '';
      this.folderPath = '';
      CollabCenter.librarySwitched(context);
      CollabCenter.openShareSheet();
    }).catch((e: Error) => {
      this.exchangeBusy = '';
      hilog.error(0x0000, 'Inkstead', 'shareItem failed: %{public}s', errorText(e));
      this.toast($r('app.string.collab_failed', errorText(e)));
    });
  }

  private startEncrypt(item: LibraryItem): void {
    const v = EncryptionCenter.view();
    const go = () => this.confirmEncrypt(item);
    if (!v.setUp) {
      EncryptionCenter.ask('setup', 'encrypt', go);
    } else if (!v.unlocked) {
      EncryptionCenter.ask('unlock', 'encrypt', go);
    } else {
      go();
    }
  }

  /** A note is encrypted at once; a notebook or a folder asks first. */
  private confirmEncrypt(item: LibraryItem): void {
    const confirm = encryptionConfirmFor(item);
    if (confirm === 'note') {
      this.runEncryption(item, true);
      return;
    }
    promptAction.showDialog(inkDialog({
      title: confirm === 'folder' ? $r('app.string.enc_folder_title') : $r('app.string.enc_notebook_title'),
      message: confirm === 'folder' ? $r('app.string.enc_folder_body') : $r('app.string.enc_notebook_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.enc_encrypt'), color: this.c().accent }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        this.runEncryption(item, true);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  /** "Lock notebook": a password first if there is none, then the warning. */
  private startLock(item: LibraryItem): void {
    const v = EncryptionCenter.view();
    const go = () => this.confirmLock(item);
    if (!v.setUp) {
      EncryptionCenter.ask('setup', 'encrypt', go);
    } else if (!v.unlocked) {
      EncryptionCenter.ask('unlock', 'encrypt', go);
    } else {
      go();
    }
  }

  private confirmLock(item: LibraryItem): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.applock_lock_confirm_title'),
      message: $r('app.string.applock_lock_confirm_text'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.applock_lock'), color: this.c().accent }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        this.runLock(item, true);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  /** "Remove lock": the face, finger or PIN (or the password while locked), then the confirm. */
  private startRemoveLock(item: LibraryItem): void {
    const reason = getContext(this).resourceManager.getStringSync($r('app.string.applock_check_remove').id);
    if (AppLockCenter.openLocked(item, reason, () => this.confirmRemoveLock(item))) {
      this.confirmRemoveLock(item);
    }
  }

  private confirmRemoveLock(item: LibraryItem): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.applock_remove_confirm_title'),
      message: $r('app.string.applock_remove_confirm_text'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.applock_remove_lock'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        this.runLock(item, false);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private runLock(item: LibraryItem, lock: boolean): void {
    this.exchangeBusy = lock ? $r('app.string.enc_encrypting') : $r('app.string.enc_removing');
    const call = lock ? AppLockCenter.lockNotebook(item.path) : AppLockCenter.removeLock(item.path);
    call.then(() => {
      this.exchangeBusy = '';
      bumpLibrary();
      this.toast(lock ? $r('app.string.applock_toast_locked') : $r('app.string.applock_toast_removed'));
    }).catch((e: Error) => {
      this.exchangeBusy = '';
      hilog.warn(0x0000, 'Inkstead', 'app lock: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    });
  }

  private startDecrypt(item: LibraryItem): void {
    EncryptionCenter.whenUnlocked('encrypt', () => this.confirmDecrypt(item));
  }

  private confirmDecrypt(item: LibraryItem): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.enc_remove_title'),
      message: this.removeBody(item),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.enc_remove_menu'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        this.runEncryption(item, false);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private removeBody(item: LibraryItem): Resource {
    switch (encryptionConfirmFor(item)) {
      case 'folder':
        return $r('app.string.enc_remove_folder_body');
      case 'notebook':
        return $r('app.string.enc_remove_notebook_body');
      default:
        return $r('app.string.enc_remove_note_body');
    }
  }

  /** Encrypts or decrypts with the progress card; a lock in between asks to unlock and tries again. */
  private runEncryption(item: LibraryItem, encrypt: boolean): void {
    this.exchangeBusy = encrypt ? $r('app.string.enc_encrypting') : $r('app.string.enc_removing');
    const call = encrypt ? EncryptionCenter.encrypt(item.path) : EncryptionCenter.decrypt(item.path);
    call.then(() => {
      this.exchangeBusy = '';
      bumpLibrary();
      this.toast(encrypt ? $r('app.string.enc_encrypted') : $r('app.string.enc_removed'));
    }).catch((e: Error) => {
      this.exchangeBusy = '';
      if (encryptionErrorKind(e.message) === 'locked') {
        EncryptionCenter.ask('unlock', 'encrypt', () => this.runEncryption(item, encrypt));
        return;
      }
      this.fail(encrypt ? 'encryptItem' : 'decryptItem', e);
    });
  }

  // M8: export and import (SYN-21, SYN-22, ORG-15, ORG-16)

  private importsAppExports(): boolean {
    return libraryImportsAppExports(this.api().raw());
  }

  private exchanges(): boolean {
    return libraryExchanges(this.api().raw());
  }

  /** Writes the export into the cache, then lets the user save it (DocumentViewPicker.save). */
  private exportItem(path: string, format: ExportFormat): void {
    const context = getContext(this) as common.UIAbilityContext;
    this.exchangeBusy = $r('app.string.ex_exporting');
    // The core call blocks; the next frame shows the progress card first.
    setTimeout(() => {
      let dir = '';
      let files: string[] = [];
      try {
        dir = freshCacheDir(context, 'export');
        files = this.api().raw().exportItem(path, format, dir, 300, false);
      } catch (e) {
        this.exchangeBusy = '';
        this.fail('exportItem', e);
        return;
      }
      this.exchangeBusy = '';
      saveExports(context, files).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'save picker failed: %{public}s', e.message);
      }).finally(() => removeDir(dir));
    }, 50);
  }

  private importFromZip(): void {
    const context = getContext(this) as common.UIAbilityContext;
    const dir = freshCacheDir(context, 'import');
    pickZip(context, dir).then((zip: string | undefined) => {
      if (zip !== undefined) {
        this.runImport(dir, () => this.api().raw().importArchive(zip, this.folderPath));
      } else {
        removeDir(dir);
      }
    }).catch((e: Error) => {
      removeDir(dir);
      this.fail('importArchive', e);
    });
  }

  /** An Evernote `.enex` or a OneNote `.one`, `.onepkg` or `.mht` (ORG-19). */
  private importAppExport(suffixes: string[]): void {
    const context = getContext(this) as common.UIAbilityContext;
    const dir = freshCacheDir(context, 'import');
    pickFile(context, dir, suffixes).then((file: string | undefined) => {
      if (file !== undefined) {
        this.runImport(dir, () => this.api().raw().importAppExport(file, this.folderPath));
      } else {
        removeDir(dir);
      }
    }).catch((e: Error) => {
      removeDir(dir);
      this.fail('importAppExport', e);
    });
  }

  private importFromFolder(): void {
    const context = getContext(this) as common.UIAbilityContext;
    const dir = freshCacheDir(context, 'import');
    pickFolder(context, dir).then((folder: string | undefined) => {
      if (folder !== undefined) {
        this.runImport(dir, () => this.api().raw().importFolder(folder, this.folderPath));
      } else {
        removeDir(dir);
      }
    }).catch((e: Error) => {
      removeDir(dir);
      this.fail('importFolder', e);
    });
  }

  private runImport(dir: string, call: () => ImportReport): void {
    this.exchangeBusy = $r('app.string.ex_importing');
    setTimeout(() => {
      try {
        this.importReport = call();
        bumpLibrary();
      } catch (e) {
        this.fail('import', e);
      }
      this.exchangeBusy = '';
      removeDir(dir);
    }, 50);
  }

  /** The report as a text file, saved where the user picks. */
  private saveReport(): void {
    const report = this.importReport;
    if (report === null) {
      return;
    }
    const context = getContext(this) as common.UIAbilityContext;
    const res = context.resourceManager;
    const name = report.folder.substring(report.folder.lastIndexOf('/') + 1);
    const lines: string[] = [res.getStringSync($r('app.string.ex_report_title').id, name), ''];
    lines.push(`${res.getStringSync($r('app.string.ex_stat_notes').id)}: ${report.notes}`);
    lines.push(`${res.getStringSync($r('app.string.ex_stat_notebooks').id)}: ${report.notebooks}`);
    lines.push(`${res.getStringSync($r('app.string.ex_stat_files').id)}: ${report.files}`);
    lines.push(`${res.getStringSync($r('app.string.ex_stat_relinked').id)}: ${report.relinked}`);
    importFindings(report).forEach((f: ImportFinding) => {
      lines.push('');
      const title = findingTitle(f);
      lines.push(f.count > 0 && (f.id === 'links' || f.id === 'unsafe' || f.id === 'encrypted' || f.id === 'unreadable' ||
        f.id === 'encryptedText' || f.id === 'missing' || f.id === 'unsupported' || f.id === 'appLinks') ?
        res.getStringSync(title.id, f.count) : res.getStringSync(title.id));
      f.entries.forEach((e: string) => lines.push(`  ${e}`));
    });
    try {
      const dir = freshCacheDir(context, 'export');
      const file = writeTextFile(dir, `${res.getStringSync($r('app.string.ex_report_file').id)} ${name}.txt`, lines.join('\n'));
      saveExports(context, [file]).finally(() => removeDir(dir));
    } catch (e) {
      this.fail('saveReport', e);
    }
  }

  /** DOC-12: checks the address, then saves the page as a PDF in this folder. */
  private startWebImport(text: string): void {
    this.webPromptOpen = false;
    const url = normalizeWebUrl(text);
    if (url.length === 0) {
      this.toast($r('app.string.web_import_bad_url'));
      return;
    }
    this.webImportUrl = url;
  }

  // Helpers

  private buildCrumbs(): Crumb[] {
    const crumbs: Crumb[] = [new Crumb('', '')];
    if (this.folderPath.length === 0) {
      return crumbs;
    }
    let path = '';
    for (const part of this.folderPath.split('/')) {
      path = path.length === 0 ? part : `${path}/${part}`;
      crumbs.push(new Crumb(path, part));
    }
    return crumbs;
  }

  private template(): string {
    const parts: string[] = [];
    for (let i = 0; i < this.columns; i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }

  private text(res: Resource, fallback: string): string {
    try {
      return getContext(this).resourceManager.getStringSync(res.id);
    } catch (e) {
      return fallback;
    }
  }

  private fail(call: string, e: Object): void {
    hilog.error(0x0000, 'Inkstead', '%{public}s failed: %{public}s', call, errorText(e));
    this.toast($r('app.string.toast_failed'));
  }

  private toast(message: ResourceStr): void {
    try {
      promptAction.showToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'toast failed');
    }
  }

  private api(): LibraryApi {
    return LibraryApi.of(getContext(this));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

function exportLabel(format: ExportFormat): Resource {
  switch (format) {
    case 'pdf':
      return $r('app.string.ex_export_pdf');
    case 'png':
      return $r('app.string.ex_export_png');
    case 'markdown':
      return $r('app.string.ex_export_markdown');
    default:
      return $r('app.string.ex_export_zip');
  }
}
