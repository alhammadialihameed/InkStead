// SPDX-License-Identifier: GPL-3.0-or-later

import { WindowCenter } from '../workspace/WindowCenter';
import { common } from '@kit.AbilityKit';
import { LengthMetrics, promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ExportFormat, LibraryFolder, LibraryItem, Mount, SortField, WebNote } from 'libinkstead_ohos.so';
import { AppSettings, FolderView } from '../common/AppSettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { edges, formatDate, formatSize, isolate } from '../common/Format';
import { errorText, shareItemAsLibrary, sharedLibraries, switchLibrary } from '../core/CoreBridge';
import { exportFormatsOf, exportWholeLibrary, libraryExchanges } from '../core/ExchangeBridge';
import { freshCacheDir, removeDir, saveExports } from '../core/ExchangeFiles';
import { LibraryApi } from '../core/LibraryApi';
import { LibraryMemory } from './LibraryMemory';
import { NOW_PLAYING_ON, NOW_PLAYING_TITLE, NowPlaying } from '../audio/NowPlaying';
import { IconPaths } from '../design/IconPaths';
import { InkMotion, InkOpen, shelfReordered } from '../design/Motion';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { ReadingFont } from '../design/ReadingFont';
import { isDocPath, WebImportFailure, withoutDocSiblings } from '../document/DocModel';
import { DocThumb } from '../document/DocThumb';
import { WebPageImport } from '../document/WebPageImport';
import { WebPageSheet } from '../document/WebPageSheet';
import { WebNoteSaver } from '../document/WebNoteSaver';
import { nextAfterNoteFailure, rememberedChoice, WebSaveChoice } from '../document/WebNoteModel';
import { SHARED_WEB_PAGE, takeSharedWebPage } from '../document/SharedWebPage';
import { KnowledgeNewItem } from '../knowledge/KnowledgeNewItem';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { langOf } from '../knowledge/Dates';
import { InkIcon } from './InkIcon';
import { freeName, ItemSource, itemKey, LibraryDrag, NO_MOVE_TARGET, pinnedFirst } from './ItemSource';
import { appLibrary, libraryFolderUnreachable } from '../core/CoreBridge';
import { aiOf } from '../ai/AiDevice';
import { ExchangeProgress } from './ImportReportView';
import { EmptyLibrary } from './EmptyLibrary';
import { availableImportApps, ImportSheet, importToast } from './ImportSheet';
import { ImportApp, ImportOutcome } from '../core/ImportFlow';
import { ImportRunner, showsInterrupted } from '../core/ImportRunner';
import { SyncCenter } from '../core/SyncCenter';
import { hasSpeech } from '../speech/SpeechCenter';
import { EmptyState, FolderPicker, NamePrompt } from './Overlays';
import { NotesHome } from './NotesHome';
import { FrameHeader } from './FrameHeader';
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
import { folderColorHex, looksMenuFor, showsCover } from '../looks/LooksModel';
import { ColorSymbolSheet, CoverSheet } from '../looks/LooksSheets';
import { FolderArt, isDark, ItemGlyph, NotebookCover, PinBadge, PinMark } from '../looks/LooksViews';
import { shownName, shownNameText } from '../encryption/AppLockView';
import { inkContextMenu, inkDialog, inkMenu, inkSheet, inkToast } from '../design/SheetStyle';
import {
  InkBanner, InkBannerKind, InkButton, InkButtonVariant, InkDialog, InkDialogContent, inkPanelShadow, InkToolbarButton
} from 'inkdesign';
import { solidMix } from '../design/ColorMix';

const RECENT_STRIP = 4;

/** One row of a phone action sheet (flow 1 `item-menu-phone`, `new-menu-phone`). */
class SheetAction {
  id: string;
  label: Resource;
  hint: Resource | undefined;
  icon: string;
  danger: boolean;
  act: () => void;

  constructor(id: string, label: Resource, icon: string, act: () => void, hint?: Resource, danger: boolean = false) {
    this.id = id;
    this.label = label;
    this.hint = hint;
    this.icon = icon;
    this.danger = danger;
    this.act = act;
  }
}

/**
 * Back closes what the library has open over it first (HDS: system back works on every page, and a sheet or a dialog
 * closes before the page under it moves). The shown LibraryView registers itself; Index asks it before going up.
 */
export class LibraryOverlays {
  static closer: (() => boolean) | null = null;

  /** Closes the library's top sheet, picker or prompt; false when none was open. */
  static closeTop(): boolean {
    const close = LibraryOverlays.closer;
    return close !== null && close();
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
 * One folder of the library (ORG-01, 03, 04, 05, 15): its title bar on tablets, sort menu, grid or list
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
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.LG;
  @StorageProp('inkstead.fontScale') fontScale: number = 1;
  /** The grid's measured width, for its columns (flow 1). */
  @State gridWidth: number = 0;
  @State sampleItem: LibraryItem | null = null;
  /** M8: lock badges and the item menu follow encryption changes (SYN-23). */
  @StorageProp('inkstead.encryptionVersion') @Watch('onEncryptionChange') encryptionVersion: number = 0;
  @State encryptionAvailable: boolean = false;
  @Link @Watch('onFolderChange') folderPath: string;
  @Prop columns: number = 2;
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  /** Flow 1: Record opens Voice notes; "Set up" opens sync. */
  onPlace: (id: string) => void = () => {
  };
  /** Phone: the Notes tab's root shows the Notes home list in place of the grid (flow 1 `library-phone`). */
  @Prop home: boolean = false;
  onOpenLibraries: () => void = () => {
  };
  /** Tablet (flow 1): the title bar is the library's own, with Search, Import and New; Back inside a folder. */
  @Prop ownTitleBar: boolean = false;
  onQuickSwitch: () => void = () => {
  };
  onOpenSync: () => void = () => {
  };

  @State grid: boolean = true;
  /** The New menu, opened from the wide New button. */
  @State newMenuShown: boolean = false;
  @State sortField: SortField = 'name';
  @State ascending: boolean = true;
  @State foldersFirst: boolean = true;
  @State itemCount: number = 0;

  // Overlays
  @State promptMode: string = '';
  @State promptInitial: string = '';
  @State moveFolders: LibraryItem[] = [];
  @State movePaths: string[] = [];
  /** Flow 1 `select`: Select mode, the chosen items, and (from an empty folder's Move here) where Move goes. */
  @State selecting: boolean = false;
  @State selected: string[] = [];
  @State moveHere: string = NO_MOVE_TARGET;
  @State emptyNewMenuShown: boolean = false;
  @State exportMenuShown: boolean = false;
  /** Flow 14 S1: the "Turn on AI features" card. */
  @State aiCard: boolean = false;
  @StorageProp('inkstead.aiSwitched') @Watch('readAiCard') aiSwitched: number = 0;
  @StorageProp(NOW_PLAYING_TITLE) nowPlayingTitle: string = '';
  @StorageProp(NOW_PLAYING_ON) nowPlayingOn: boolean = false;
  /** Phone: the item menu and New as sheets from the bottom (flow 1 `item-menu-phone`, `new-menu-phone`). */
  @State itemSheetShown: boolean = false;
  @State sheetItem: LibraryItem | null = null;
  @State newSheetShown: boolean = false;
  /** A drop on a side bar folder moved the selection: Select ends (flow 1 `drag-move`). */
  @StorageProp('inkstead.libraryDropped') @Watch('onDropped') libraryDropped: number = 0;
  /** Flow 1 `folder-lost`: the picked folder could not be opened; the banner stays until it is closed. */
  @State folderLost: boolean = libraryFolderUnreachable();
  /** The Move sheet's chosen folder, or NO_MOVE_TARGET; and the moving item's name for its title. */
  @State moveTarget: string = NO_MOVE_TARGET;
  @State moveName: string = '';
  @State moveParent: string = '';
  /**
   * DOC-16 "Save this web page": the sheet, and the address shared from another app ('' when typed there); then, for
   * Save as PDF, the page being saved as DOC-12's full page into the Web folder.
   */
  @State webSheetOpen: boolean = false;
  @State webSheetAddress: string = '';
  @State plannerOpen: boolean = false;
  @State webImportUrl: string = '';
  @State webImportParent: string = '';
  /** DOC-16: a link shared from another app (EntryAbility), taken once. */
  @StorageProp(SHARED_WEB_PAGE) @Watch('onSharedWebPage') sharedWebPage: string = '';
  /** DOC-16: back in the app, links kept while offline are saved as notes. */
  @StorageProp('inkstead.foregroundAt') @Watch('saveKeptWebPages') foregroundAt: number = 0;
  /** M6 "+" entries: 'checklist', 'template' or 'base' while its sheet is open. */
  @State knowledgeAction: string = '';
  /** M8: the progress card's message while an export or import runs, and the last import's report. */
  @State exchangeBusy: ResourceStr = '';
  /** Flow 1: the import sheet, the report it opens on after "View report", and its toast. */
  @State importOpen: boolean = false;
  /** Flow 1 `import-interrupted`: Stop import was pressed; the banner says how far it got. */
  @State interrupted: boolean = showsInterrupted(ImportRunner.job);
  /** Flow 1: an import that runs with the sheet closed ends with the toast here. */
  @StorageProp('inkstead.importTick') @Watch('onImportTick') importTick: number = 0;
  /** Flow 11: the first notebook closed with ink under its first name (NotebookEditor sets it). */
  @StorageProp('inkstead.firstNotebookLeft') @Watch('onFirstNotebookLeft') firstNotebookLeft: string = '';
  @State savedAsText: string = '';
  @State importStart: ImportOutcome | null = null;
  @State importApps: ImportApp[] = [];
  @State recent: LibraryItem[] = [];
  @State syncOn: boolean = false;
  private lastOutcome: ImportOutcome | null = null;
  /** M9: folder colors, covers and pins (a core from M9 on). */
  @State looksAvailable: boolean = false;
  /** M8: shared items shown in this folder. */
  @State private mounts: Mount[] = [];
  /** M9: the folder whose "Color and symbol" sheet is open, the notebook whose "Cover" sheet is open. */
  @State colorSheetItem: LibraryItem | null = null;
  @State coverSheetItem: LibraryItem | null = null;

  private source: ItemSource = new ItemSource();
  private items: LibraryItem[] = [];
  private promptPath: string = '';

  private readonly closeTop: () => boolean = () => this.closeOverlay();
  private gridScroller: Scroller = new Scroller();
  private listScroller: Scroller = new Scroller();
  /** The first item in view, for a frame swap to scroll back to. */
  private firstShown: number = 0;

  aboutToAppear(): void {
    this.readAiCard();
    LibraryOverlays.closer = this.closeTop;
    this.encryptionAvailable = EncryptionCenter.available();
    this.onFolderChange();
    this.onImportTick();
    this.restoreAfterSwap();
    this.saveKeptWebPages();
    this.onSharedWebPage();
  }

  /**
   * HDS sizes: crossing 840 vp (rotation, split divider, fold) swaps the tablet and phone frames and
   * builds this view again. What was going on comes back: Select and its choice, the open sheet or
   * prompt, and the place in the list.
   */
  private restoreAfterSwap(): void {
    const m = LibraryMemory.take(this.folderPath);
    if (m === undefined) {
      return;
    }
    if (m.selecting || m.moveHere !== NO_MOVE_TARGET) {
      this.selecting = m.selecting;
      this.selected = m.selected;
      this.moveHere = m.moveHere;
      AppStorage.setOrCreate<boolean>('inkstead.librarySelecting', this.selecting);
    }
    this.sheetItem = m.sheetItem;
    this.itemSheetShown = m.itemSheetShown && m.sheetItem !== null;
    this.newSheetShown = m.newSheetShown;
    this.importOpen = m.importOpen;
    this.promptPath = m.promptPath;
    this.promptInitial = m.promptInitial;
    this.promptMode = m.promptMode;
    const first = m.firstShown;
    if (first > 0) {
      // After the grid or list has its items.
      setTimeout(() => {
        (this.grid ? this.gridScroller : this.listScroller).scrollToIndex(first);
      }, 0);
    }
  }

  /** "Saved as Untitled notebook. Rename it any time." with Rename, for a while. */
  onFirstNotebookLeft(): void {
    const path = this.firstNotebookLeft;
    if (path.length === 0) {
      return;
    }
    AppStorage.setOrCreate<string>('inkstead.firstNotebookLeft', '');
    const cut = path.lastIndexOf('/');
    const name = (cut < 0 ? path : path.substring(cut + 1)).replace(/\.[^.]*$/, '');
    try {
      this.savedAsText = getContext(this).resourceManager.getStringSync($r('app.string.first_notebook_saved_as').id,
        isolate(name));
    } catch (e) {
      return;
    }
    // Only informs (HDS toasts have no buttons): ··· › Rename renames it.
    this.toast(this.savedAsText);
  }

  /** An import that finished with the sheet closed: the toast, with View report. */
  onImportTick(): void {
    const job = ImportRunner.job;
    if (showsInterrupted(job)) {
      this.interrupted = true;
      return;
    }
    if (job === null || !job.finished || job.told || this.importOpen) {
      return;
    }
    job.told = true;
    if (job.failed) {
      this.toast($r('app.string.ex_import_failed'));
    } else {
      this.showImportToast(job.outcome);
    }
  }

  onEncryptionChange(): void {
    this.encryptionAvailable = EncryptionCenter.available();
  }

  aboutToDisappear(): void {
    LibraryMemory.keep(this.folderPath, {
      selecting: this.selecting,
      selected: this.selected,
      moveHere: this.moveHere,
      sheetItem: this.sheetItem,
      itemSheetShown: this.itemSheetShown,
      newSheetShown: this.newSheetShown,
      importOpen: this.importOpen,
      promptMode: this.promptMode,
      promptInitial: this.promptInitial,
      promptPath: this.promptPath,
      firstShown: this.firstShown
    });
    if (this.selecting) {
      AppStorage.setOrCreate<boolean>('inkstead.librarySelecting', false);
    }
    if (LibraryOverlays.closer === this.closeTop) {
      LibraryOverlays.closer = null;
    }
  }

  onFolderChange(): void {
    if (this.moveHere === NO_MOVE_TARGET) {
      this.endSelect();
    }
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
    // Pinned items stay on top of the one grid, with their badge (decided 26 Nov 2026; no Pinned row of its own).
    this.items = pinnedFirst(withoutDocSiblings(this.items));
    this.source.setItems(this.items);
    this.itemCount = this.items.length;
    const sample = DeviceSettings.sampleFolder();
    this.sampleItem = this.folderPath.length === 0 && sample.length > 0 ?
      (this.items.find((i: LibraryItem) => i.path === sample) ?? null) : null;
    this.looksAvailable = libraryHasLooks(api.raw());
    this.importApps = availableImportApps(api);
    this.syncOn = SyncCenter.status().state !== 'off' && SyncCenter.status().state !== 'unavailable';
    let recent: LibraryItem[] = [];
    try {
      recent = this.folderPath.length === 0 && this.items.length > 0 ? withoutDocSiblings(api.recent(RECENT_STRIP)) : [];
    } catch (e) {
      recent = [];
    }
    // Recent shelf: a notebook opened again slides to the front (design/motion.md).
    if (shelfReordered(this.recent.map((i: LibraryItem) => i.path), recent.map((i: LibraryItem) => i.path))) {
      InkMotion.animate(Motion.recentShelf, () => {
        this.recent = recent;
      });
    } else {
      this.recent = recent;
    }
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
        inkToast({ message: $r('app.string.collab_mount_elsewhere', m.name), duration: Motion.toastHold });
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
  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        if (this.selecting) {
          this.selectHeader()
        } else if (this.ownTitleBar) {
          FrameHeader({
            titleId: 'allNotes',
            folderPath: this.folderPath,
            showSettings: false,
            showBack: this.folderPath.length > 0,
            onBack: () => this.goUp(),
            onQuickSwitch: this.onQuickSwitch,
            libraryActions: (): void => this.titleActions()
          })
        } else {
          this.toolbarRow()
        }
        if (this.folderLost && this.folderPath.length === 0) {
          this.folderLostBanner()
        }
        if (this.interrupted && ImportRunner.job !== null) {
          this.interruptedBanner()
        }
        if (this.showsReadyCard()) {
          this.readyBanner()
        } else if (this.aiCard && this.folderPath.length === 0 && !this.selecting) {
          this.aiCardBanner()
        }
        if (this.home && !this.selecting && this.folderPath.length === 0 && (this.itemCount > 0 || this.mounts.length > 0)) {
          NotesHome({
            onPlace: this.onPlace,
            onOpenFolder: (path: string) => {
              this.folderPath = path;
            },
            onOpenLibraries: this.onOpenLibraries
          })
        } else {
        if (this.recent.length > 0 && this.itemCount > 0) {
          this.recentStrip()
        }
        if (this.mounts.length > 0) {
          this.mountSection()
        }
        if (this.itemCount === 0 && this.mounts.length === 0) {
          if (this.folderPath.length === 0) {
            EmptyLibrary({
              syncOn: this.syncOn,
              canRecord: hasSpeech(this.api().raw()),
              place: this.columns >= 3 ? $r('app.string.lib_start_place_tablet') : $r('app.string.lib_start_place_phone'),
              apps: this.importApps,
              wide: this.columns >= 4,
              onNewNotebook: () => this.newNotebook(),
              // Flow 1: Record starts a recording in a new voice note.
              onRecord: () => {
                AppStorage.setOrCreate<boolean>('inkstead.voiceRecordOnOpen', true);
                this.onPlace('voiceNotes');
              },
              onQuickNote: () => this.newNote(),
              onImport: () => this.openImport(),
              onSetUpSync: () => this.onOpenSync()
            })
          } else {
            // Flow 1 `folder-empty`: New in this folder (the New menu), Import, and Move here (Select in the library,
            // with Move going here).
            Column() {
              EmptyState({
                icon: IconPaths.folder,
                message: $r('app.string.empty_folder'),
                detail: $r('app.string.lib4_folder_empty_line'),
                big: true,
                primaryLabel: $r('app.string.lib4_new_in_folder'),
                secondaryLabel: $r('app.string.import'),
                tertiaryLabel: $r('app.string.lib4_move_here'),
                onPrimary: () => {
                  if (this.onPhone()) {
                    this.newSheetShown = true;
                  } else {
                    this.emptyNewMenuShown = true;
                  }
                },
                onSecondary: () => this.openImport(),
                onTertiary: () => this.startMoveHere()
              })
            }
            .width('100%')
            .layoutWeight(1)
            .bindMenu(this.emptyNewMenuShown, this.newMenu(), inkMenu({
              onDisappear: () => {
                this.emptyNewMenuShown = false;
              }
            }))
          }
        } else {
          this.listHeader()
          if (this.grid) {
            this.gridView()
          } else {
            this.listView()
          }
          if (this.selecting) {
            this.selectBar()
          }
        }
        }
      }
      .width('100%')
      .height('100%')
      .bindSheet($$this.itemSheetShown, this.itemSheet(), inkSheet({
        height: SheetSize.FIT_CONTENT,
        onDisappear: () => {
          this.itemSheetShown = false;
        }
      }))
      .bindSheet($$this.newSheetShown, this.newSheet(), inkSheet({
        height: SheetSize.FIT_CONTENT,
        onDisappear: () => {
          this.newSheetShown = false;
        }
      }))

      if (this.promptMode.length > 0 && this.promptMode !== 'moveFolder') {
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

      if (this.webSheetOpen) {
        WebPageSheet({
          address: this.webSheetAddress,
          onSavedNote: (note: WebNote) => {
            this.webSheetOpen = false;
            this.openWebNote(note);
          },
          onSavePdf: (url: string) => {
            this.webSheetOpen = false;
            this.startWebPdf(url);
          },
          onKept: () => {
            this.webSheetOpen = false;
            this.toast($r('app.string.web_note_offline'));
          },
          onCancel: () => {
            this.webSheetOpen = false;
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
          parent: this.webImportParent,
          // DOC-16: Save as PDF keeps how the page looks, the whole page as DOC-12 prints it.
          fullPage: true,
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



      if (this.importOpen) {
        ImportSheet({
          folderPath: this.folderPath,
          apps: this.importApps,
          startOutcome: this.importStart,
          // The report was read: no toast after it. The toast is for an import that finished with the sheet
          // closed (onImportTick).
          onClose: (outcome: ImportOutcome | null) => {
            this.importOpen = false;
            if (outcome !== null) {
              this.lastOutcome = outcome;
            }
          },
          onShow: (outcome: ImportOutcome) => {
            this.importOpen = false;
            this.lastOutcome = outcome;
            this.folderPath = outcome.folder;
          },
          onOpenPath: (path: string) => {
            this.importOpen = false;
            try {
              this.onOpenItem(LibraryApi.of(getContext(this) as common.UIAbilityContext).raw().item(path));
            } catch (e) {
              // The item went away meanwhile.
            }
          },
          onExportLibrary: this.exchanges() ? () => {
            this.importOpen = false;
            // The whole library, also with a folder open: the steps for another device send people here.
            this.exportFiles((dir: string) => exportWholeLibrary(this.api().raw(), dir, false));
          } : undefined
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

      if (this.movePaths.length > 0) {
        FolderPicker({
          itemName: this.moveName,
          folders: this.moveFolders,
          movingPaths: this.movePaths,
          currentParent: this.moveParent,
          selected: this.moveTarget,
          onSelect: (target: string) => {
            this.moveTarget = target;
          },
          onMove: (target: string) => this.finishMove(target),
          onNewFolder: () => this.startPrompt('moveFolder', '', this.newFolderName()),
          onCancel: () => {
            this.movePaths = [];
          }
        })
      }

      if (this.promptMode === 'moveFolder') {
        // Flow 1 `move`: New folder over the Move sheet; the new folder is made here and chosen.
        NamePrompt({
          heading: $r('app.string.new_folder'),
          initial: this.promptInitial,
          confirmLabel: $r('app.string.create'),
          onDone: (name: string) => this.finishPrompt(name),
          onCancel: () => {
            this.promptMode = '';
          }
        })
      }
      // Flow 5 R11 (Ali 2026-11-27): the recording that plays on after its notebook closed.
      if (this.nowPlayingTitle.length > 0 && !this.selecting) {
        this.miniPlayer()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** The mini player: play or pause, the recording's title (opens its notebook) and close. */
  @Builder
  miniPlayer() {
    Row({ space: Spacing.s1 }) {
      InkToolbarButton({
        icon: this.nowPlayingOn ? IconPaths.pause : IconPaths.play,
        label: this.nowPlayingOn ? $r('app.string.audio_pause') : $r('app.string.audio_play'),
        controlId: 'miniPlayerToggle',
        onTap: () => NowPlaying.toggle()
      })
      Text(this.nowPlayingTitle)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .constraintSize({ minHeight: Size.hitTarget })
        .onClick(() => this.openNowPlaying())
        .id('miniPlayerTitle')
      InkToolbarButton({
        icon: IconPaths.close,
        label: $r('app.string.audio_stop'),
        controlId: 'miniPlayerStop',
        onTap: () => NowPlaying.stop()
      })
    }
    .width('100%')
    .constraintSize({ maxWidth: 560 })
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .margin({ left: Spacing.s3, right: Spacing.s3, bottom: Spacing.s3 })
    .borderRadius(Size.hitTarget / 2 + 4)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a floating bar's container
    .shadow(inkPanelShadow(false, 12))
    .id('miniPlayer')
  }

  private openNowPlaying(): void {
    const path = NowPlaying.notebook();
    if (path.length === 0) {
      return;
    }
    try {
      this.onOpenItem(LibraryApi.of(getContext(this) as common.UIAbilityContext).raw().item(path));
    } catch (e) {
      NowPlaying.stop();
    }
  }

  // Title bar actions (tablet) and the row under the title bar (phone)

  /** Phone: the view, Import and New under the title bar (the title bar names the folder and goes back). */
  @Builder
  toolbarRow() {
    Row({ space: Spacing.s1 }) {
      Blank()
      // The Notes home is a list of places: no Grid / List there.
      if (!(this.home && this.folderPath.length === 0)) {
        InkToolbarButton({
          icon: this.grid ? IconPaths.listView : IconPaths.grid,
          label: this.grid ? $r('app.string.view_list') : $r('app.string.view_grid'),
          controlId: 'viewToggle',
          onTap: () => this.toggleView()
        })
      }
      InkToolbarButton({
        icon: IconPaths.importFile,
        label: $r('app.string.import'),
        controlId: 'importButton',
        onTap: () => this.openImport()
      })
      // Phone: New as a sheet from the bottom (flow 1 `new-menu-phone`).
      InkToolbarButton({
        icon: IconPaths.plus,
        label: $r('app.string.new_item'),
        controlId: 'newButton',
        onTap: () => {
          this.newSheetShown = true;
        }
      })
    }
    .width('100%')
    .height(Size.hitTarget + Spacing.s2)
    .padding(edges(Spacing.s3, Spacing.s2, 0, 0))
  }

  /** Tablet title bar (flow 1 `library`): Search, then Import and New with their words (icons when narrow). */
  @Builder
  titleActions() {
    InkToolbarButton({
      icon: IconPaths.search,
      label: $r('app.string.search'),
      controlId: 'librarySearch',
      onTap: () => this.onPlace('search')
    })
    if (this.columns >= 3) {
      Row({ space: Spacing.s2 }) {
        InkButton({
          label: $r('app.string.import'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'importButton',
          onTap: () => this.openImport()
        })
        Column() {
          InkButton({
            label: $r('app.string.new_item'),
            variant: InkButtonVariant.PRIMARY,
            controlId: 'newButton',
            onTap: () => {
              this.newMenuShown = true;
            }
          })
        }
        .bindMenu(this.newMenuShown, this.newMenu(), inkMenu({
          onDisappear: () => {
            this.newMenuShown = false;
          }
        }))
      }
      .padding(edges(Spacing.s1, Spacing.s2, 0, 0))
    } else {
      InkToolbarButton({
        icon: IconPaths.importFile,
        label: $r('app.string.import'),
        controlId: 'importButton',
        onTap: () => this.openImport()
      })
      InkToolbarButton({
        icon: IconPaths.plus,
        label: $r('app.string.new_item'),
        controlId: 'newButton',
        hasMenu: true,
        menu: (): void => this.newMenu()
      })
    }
  }

  // Select (flow 1 `select`, `select-phone`)

  /** What follows the finger while dragging: a tile-sized card with the count. */
  @Builder
  dragStack(count: number) {
    Column({ space: Spacing.s1 }) {
      InkIcon({ path: IconPaths.move, color: this.c().onAccentContainer, iconSize: 28 })
      Text(count > 1 ? count.toLocaleString(AppSettings.localeTag()) : '')
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onAccentContainer)
    }
    .width(96)
    .height(96)
    .justifyContent(FlexAlign.Center)
    .borderRadius(Radius.m)
    .backgroundColor(this.c().accentContainer)
  }

  onDropped(): void {
    this.endSelect();
  }

  /**
   * Flow 1 `folder-lost`: the library's folder can't be reached, so the library on this device is open; the notes in
   * that folder are safe. Grant access again opens the library's place in Settings.
   */
  @Builder
  folderLostBanner() {
    Column() {
      InkBanner({
        kind: InkBannerKind.WARNING,
        title: $r('app.string.lib4_cant_reach'),
        message: $r('app.string.lib4_cant_reach_line'),
        actionLabel: $r('app.string.lib4_grant_again'),
        closable: true,
        controlId: 'folderLost',
        onAction: () => {
          AppStorage.setOrCreate<number>('inkstead.openLocation', Date.now());
        },
        onClose: () => {
          this.folderLost = false;
        }
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, 0))
  }

  /** "3 selected" with Select all and Done, in place of the title bar. */
  @Builder
  selectHeader() {
    Row({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        if (this.moveHere !== NO_MOVE_TARGET) {
          Text($r('app.string.lib4_select_hint', isolate(this.lastPart(this.moveHere))))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(2)
        }
        Text($r('app.string.lib4_selected', this.selected.length.toLocaleString(AppSettings.localeTag())))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .id('selectedTitle')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkButton({
        label: $r('app.string.lib4_select_all'),
        variant: InkButtonVariant.QUIET,
        available: this.selected.length < this.items.length,
        controlId: 'selectAll',
        onTap: () => {
          this.selected = this.items.map((i: LibraryItem) => i.path);
        }
      })
      InkButton({
        label: $r('app.string.done'),
        variant: InkButtonVariant.PRIMARY,
        controlId: 'selectDone',
        onTap: () => this.endSelect()
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
    .id('selectHeader')
  }

  /** The check on a cover (or before a row): filled with the accent when chosen, an outline ring when not. */
  @Builder
  selectCheck(item: LibraryItem) {
    if (this.selecting) {
      Stack() {
        if (this.isSelected(item)) {
          InkIcon({ path: IconPaths.check, color: this.c().onAccent, iconSize: 16 })
        }
      }
      .width(28)
      .height(28)
      .margin(Spacing.s2)
      .borderRadius(14)
      .backgroundColor(this.isSelected(item) ? this.c().accent : this.c().surfaceRaised)
      .border({ width: 2, color: this.isSelected(item) ? this.c().accent : this.c().outlineStrong })
      .accessibilityLevel('no')
    }
  }

  /** Move, Pin, Color, Export and Delete for the chosen items, inside the content (on a phone, in the tab bar's place). */
  @Builder
  selectBar() {
    Row() {
      this.selectAction(IconPaths.move, $r('app.string.lib4_move'), 'selectMove', this.selected.length > 0,
        false, () => this.startMoveSelected())
      this.selectAction(IconPaths.pin, this.allPinned() ? $r('app.string.lib4_unpin') : $r('app.string.lib4_pin'),
        'selectPin', this.selected.length > 0 && this.looksAvailable, false, () => this.pinSelected())
      this.selectAction(IconPaths.palette, $r('app.string.lib4_color'), 'selectColor', this.colorItem() !== undefined,
        false, () => {
          const item = this.colorItem();
          if (item !== undefined) {
            this.colorSheetItem = item;
          }
        })
      Column() {
        this.selectAction(IconPaths.arrowUp, $r('app.string.lib4_export'), 'selectExport',
          this.exchanges() && this.selectedItems().length === 1, false, () => {
            this.exportMenuShown = true;
          })
      }
      .layoutWeight(1)
      .bindMenu(this.exportMenuShown, this.exportMenu(), inkMenu({
        onDisappear: () => {
          this.exportMenuShown = false;
        }
      }))
      this.selectAction(IconPaths.trash, $r('app.string.lib4_delete'), 'selectDelete', this.selected.length > 0, true,
        () => this.trashSelected())
    }
    .width('100%')
    .padding(edges(Spacing.s2, Spacing.s2, Spacing.s1, Spacing.s1))
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: { top: 1 }, color: this.c().outline })
    .id('selectBar')
  }

  @Builder
  selectAction(icon: string, label: Resource, id: string, available: boolean, danger: boolean, act: () => void) {
    Column({ space: 2 }) {
      InkIcon({ path: icon, iconSize: 22,
        color: !available ? this.c().onSurfaceDisabled : danger ? this.c().danger : this.c().accent })
      Text(label)
        .fontSize(TypeSize.caption)
        .fontColor(!available ? this.c().onSurfaceDisabled : danger ? this.c().danger : this.c().accent)
        .maxLines(1)
    }
    .layoutWeight(1)
    .constraintSize({ minHeight: Size.hitTarget + Spacing.s2 })
    .justifyContent(FlexAlign.Center)
    .enabled(available)
    .onClick(act)
    .accessibilityGroup(true)
    .accessibilityText(label)
    .id(id)
  }

  @Builder
  exportMenu() {
    Menu() {
      ForEach(this.selectedItems().length === 1 ? exportFormatsOf(this.selectedItems()[0].kind) : [],
        (format: ExportFormat) => {
          MenuItem({ content: exportLabel(format) })
            .onClick(() => {
              const items = this.selectedItems();
              if (items.length === 1) {
                this.exportItem(items[0].path, format);
              }
            })
        }, (format: ExportFormat) => format)
    }
  }

  private startSelect(): void {
    this.selected = [];
    this.selecting = true;
    AppStorage.setOrCreate<boolean>('inkstead.librarySelecting', true);
  }

  private endSelect(): void {
    if (!this.selecting && this.moveHere === NO_MOVE_TARGET) {
      return;
    }
    this.selecting = false;
    this.selected = [];
    this.moveHere = NO_MOVE_TARGET;
    AppStorage.setOrCreate<boolean>('inkstead.librarySelecting', false);
  }

  /** An empty folder's Move here: Select in the library, and Move goes to this folder. */
  private startMoveHere(): void {
    const target = this.folderPath;
    this.moveHere = target;
    if (this.home) {
      this.onPlace('allNotes');
    }
    this.folderPath = '';
    this.selected = [];
    this.selecting = true;
    AppStorage.setOrCreate<boolean>('inkstead.librarySelecting', true);
  }

  private tapItem(item: LibraryItem): void {
    if (!this.selecting) {
      this.onOpenItem(item);
      return;
    }
    this.selected = this.isSelected(item) ? this.selected.filter((p: string) => p !== item.path) :
      this.selected.concat([item.path]);
  }

  private isSelected(item: LibraryItem): boolean {
    return this.selecting && this.selected.indexOf(item.path) >= 0;
  }

  private selectedItems(): LibraryItem[] {
    return this.items.filter((i: LibraryItem) => this.selected.indexOf(i.path) >= 0);
  }

  private allPinned(): boolean {
    const items = this.selectedItems();
    return items.length > 0 && items.every((i: LibraryItem) => i.pinned === true);
  }

  /** Color and symbol takes one folder or notebook at a time. */
  private colorItem(): LibraryItem | undefined {
    const items = this.selectedItems();
    return this.looksAvailable && items.length === 1 && looksMenuFor(items[0]).colorAndSymbol ? items[0] : undefined;
  }

  private startMoveSelected(): void {
    const items = this.selectedItems();
    if (items.length === 0) {
      return;
    }
    this.loadMoveFolders();
    this.moveParent = this.folderPath;
    this.moveName = items[0].name;
    this.moveTarget = this.moveHere;
    this.movePaths = items.map((i: LibraryItem) => i.path);
  }

  private pinSelected(): void {
    const pin = !this.allPinned();
    try {
      this.selectedItems().forEach((i: LibraryItem) => this.api().setPinned(i.path, pin));
      bumpLibrary();
    } catch (e) {
      this.fail('pinItem', e);
    }
  }

  private trashSelected(): void {
    const items = this.selectedItems();
    try {
      items.forEach((i: LibraryItem) => this.api().trash(i.path));
      bumpLibrary();
      this.endSelect();
      this.toast(items.length === 1 && items[0].titleHidden !== true ?
        $r('app.string.lib4_moved_to_trash', isolate(items[0].name)) :
        $r('app.string.lib4_many_to_trash', items.length.toLocaleString(AppSettings.localeTag())));
    } catch (e) {
      this.fail('trashItem', e);
    }
  }

  /** A phone: menus as sheets from the bottom, the phone's words (Breakpoints, not the window's columns). */
  private onPhone(): boolean {
    return Breakpoints.isPhone(this.breakpoint);
  }

  private lastPart(path: string): string {
    const cut = path.lastIndexOf('/');
    return cut < 0 ? path : path.substring(cut + 1);
  }

  /** Up one folder (the title bar's Back in a folder). */
  private goUp(): void {
    const i = this.folderPath.lastIndexOf('/');
    this.folderPath = i < 0 ? '' : this.folderPath.substring(0, i);
  }

  @Builder
  layoutPart(grid: boolean) {
    // Grid and List side by side: the one in use is on.
    InkToolbarButton({
      icon: grid ? IconPaths.grid : IconPaths.listView,
      label: grid ? $r('app.string.view_grid') : $r('app.string.view_list'),
      on: this.grid === grid,
      controlId: grid ? 'layout-grid' : 'layout-list',
      onTap: () => {
        if (this.grid !== grid) {
          this.toggleView();
        }
      }
    })
  }

  /** "All notes, 16 shown" over the items, with the sort as a text menu ("Last edited ⌄"). */
  @Builder
  listHeader() {
    Row() {
      Text(this.folderPath.length === 0 ? $r('app.plural.lib_shown_all', this.itemCount, this.itemCount) :
        $r('app.plural.lib_shown_folder', this.itemCount, this.itemCount))
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
        .id('shownHeader')
      Row({ space: Spacing.s1 }) {
        Text(this.sortLabel())
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().accent)
        InkIcon({ path: IconPaths.chevronDown, color: this.c().accent, iconSize: 14 })
      }
      .height(Size.hitTarget)
      .padding({ left: Spacing.s2, right: Spacing.s2 })
      .bindMenu(this.sortMenu(), inkMenu())
      .accessibilityGroup(true)
      .accessibilityText($r('app.string.lib_sort_by', this.text(this.sortLabel(), '')))
      .id('sortButton')
      // Flow 1: Select beside the sort.
      if (!this.selecting) {
        InkButton({
          label: $r('app.string.lib4_select'),
          variant: InkButtonVariant.QUIET,
          controlId: 'selectButton',
          onTap: () => this.startSelect()
        })
      }
      // Flow 1: Grid / List beside the sort, as two parts (the phone has its toggle under the title bar).
      if (this.ownTitleBar) {
        Row() {
          this.layoutPart(true)
          this.layoutPart(false)
        }
        .padding(3)
        .margin({ start: LengthMetrics.vp(Spacing.s2) })
        .borderRadius(12)
        .backgroundColor(this.c().surfaceSunken)
        .id('viewSwitch')
      }
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, 0))
  }

  private sortLabel(): Resource {
    switch (this.sortField) {
      case 'modified':
        return $r('app.string.lib_sort_last_edited');
      case 'created':
        return $r('app.string.sort_created');
      case 'size':
        return $r('app.string.sort_size');
      case 'kind':
        return $r('app.string.sort_kind');
      default:
        return $r('app.string.sort_name');
    }
  }

  /**
   * Flow 1 Recent strip: the section "Recent" with Show all, then 4 cards side by side sharing the width (2 on phones
   * and narrow windows), each with the cover, a two-line title and "when · where".
   */
  @Builder
  recentStrip() {
    Column({ space: Spacing.s3 }) {
      Row() {
        Text($r('app.string.recent'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkButton({
          label: $r('app.string.lib4_show_all'),
          variant: InkButtonVariant.QUIET,
          controlId: 'recentShowAll',
          onTap: () => this.onPlace('recent')
        })
      }
      .width('100%')
      Row({ space: this.columns <= 2 ? Spacing.s3 : Spacing.s4 }) {
        ForEach(this.recent.slice(0, this.recentCards()), (item: LibraryItem) => {
          Row({ space: Spacing.s3 }) {
            Stack() {
              if (showsCover(item)) {
                NotebookCover({ item: item })
              } else if (item.kind !== 'notebook') {
                InkIcon({ path: iconForKind(item.kind), color: this.c().outlineStrong, iconSize: 18 })
              }
            }
            .width(44)
            .height(58)
            .borderRadius(item.kind === 'notebook' ? { topStart: LengthMetrics.vp(4), bottomStart: LengthMetrics.vp(4), topEnd: LengthMetrics.vp(8), bottomEnd: LengthMetrics.vp(8) } : 4)
            .backgroundColor(item.kind === 'notebook' ? this.tileBackground(item) : this.c().page)
            .border({ width: 1, color: this.c().outline })
            .clip(true)
            Column({ space: 2 }) {
              Text(shownName(item))
                .fontSize(TypeSize.subhead)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().onSurface)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.recentMeta(item))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .layoutWeight(1)
          .padding(10)
          .borderRadius(14)
          .border({ width: 1, color: this.c().outline })
          .backgroundColor(this.c().surfaceRaised)
          .onClick(() => this.onOpenItem(item))
          .accessibilityGroup(true)
          .id(`recent-${item.path}`)
        }, (item: LibraryItem) => `recent|${itemKey(item)}`)
        // Keep the cards their width when fewer than the row holds.
        ForEach(this.recentFillers(), (n: number) => {
          Blank().layoutWeight(1)
        }, (n: number) => `fill|${n}`)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s4, 0))
    .id('recentStrip')
  }

  /** How many Recent cards fit: 4, or 2 on phones and narrow windows. */
  private recentCards(): number {
    return this.columns <= 2 ? 2 : 4;
  }

  private recentFillers(): number[] {
    const out: number[] = [];
    for (let i = Math.min(this.recent.length, this.recentCards()); i < this.recentCards(); i++) {
      out.push(i);
    }
    return out;
  }

  /** "10 May · Physics": when it was last changed, and where it is ("Library" at the top). */
  private recentMeta(item: LibraryItem): string {
    const when = formatDate(item.modifiedMs, AppSettings.localeTag());
    const cut = item.parent.lastIndexOf('/');
    const where = item.parent.length === 0 ? this.text($r('app.string.lib4_library'), 'Library') :
      cut < 0 ? item.parent : item.parent.substring(cut + 1);
    return `${when} · ${isolate(where)}`;
  }

  @Builder
  sortMenu() {
    Menu() {
      MenuItemGroup({ header: $r('app.string.sort_by') }) {
        this.sortItem($r('app.string.sort_name'), 'name')
        this.sortItem($r('app.string.lib_sort_last_edited'), 'modified')
        this.sortItem($r('app.string.sort_created'), 'created')
        this.sortItem($r('app.string.sort_size'), 'size')
        this.sortItem($r('app.string.sort_kind'), 'kind')
      }
      MenuItemGroup() {
        MenuItem({ content: this.directionLabel(true) })
          .selected(this.ascending)
          .selectIcon(true)
          .onClick(() => this.setSort(this.sortField, true, this.foldersFirst))
        MenuItem({ content: this.directionLabel(false) })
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

  /** The direction in the field's own words (flow 1 `sort-menu`): Newest first, A to Z, Smallest first. */
  private directionLabel(ascending: boolean): Resource {
    switch (this.sortField) {
      case 'modified':
      case 'created':
        return ascending ? $r('app.string.lib4_oldest_first') : $r('app.string.lib4_newest_first');
      case 'size':
        return ascending ? $r('app.string.lib4_smallest_first') : $r('app.string.lib4_largest_first');
      case 'name':
        return ascending ? $r('app.string.lib4_a_to_z') : $r('app.string.lib4_z_to_a');
      default:
        return ascending ? $r('app.string.sort_ascending') : $r('app.string.sort_descending');
    }
  }

  @Builder
  sortItem(label: Resource, field: SortField) {
    MenuItem({ content: label })
      .selected(this.sortField === field)
      .selectIcon(true)
      .onClick(() => this.setSort(field, field === 'name' || field === 'kind' ? true : false, this.foldersFirst))
  }

  /**
   * New (flow 1 `new-menu`): the kinds of note first, each with one line on what it is; then capture (record, scan);
   * then a folder, a template and Import; More holds what the design doesn't draw (Planner, web pages, knowledge).
   */
  @Builder
  newMenu() {
    Menu() {
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.notebook'), labelInfo: $r('app.string.notebook_hint') })
          .onClick(() => this.newNotebook())
          .id('new-notebook')
        MenuItem({ content: $r('app.string.markdown_note'), labelInfo: $r('app.string.markdown_note_hint') })
          .onClick(() => this.newNote())
          .id('new-note')
        MenuItem({ content: $r('app.string.whiteboard'), labelInfo: $r('app.string.whiteboard_hint') })
          .onClick(() => this.newWhiteboard())
          .id('new-whiteboard')
      }
      MenuItemGroup() {
        // Flow 1: Recording starts a recording in a new voice note.
        if (hasSpeech(this.api().raw())) {
          MenuItem({ content: $r('app.string.lib4_recording'), labelInfo: $r('app.string.lib4_recording_hint') })
            .onClick(() => {
              AppStorage.setOrCreate<boolean>('inkstead.voiceRecordOnOpen', true);
              this.onPlace('voiceNotes');
            })
            .id('new-recording')
        }
        // Flow 10: scan paper into this folder (Vision Kit's document scanner), on devices that have it.
        if (canIUse('SystemCapability.AI.Component.DocScan')) {
          MenuItem({ content: $r('app.string.lib4_scan_document'), labelInfo: $r('app.string.lib4_scan_document_hint') })
            .onClick(() => {
              AppStorage.setOrCreate<string>('inkstead.scanFolder', this.folderPath);
              AppStorage.setOrCreate<number>('inkstead.scanRequest', Date.now());
            })
            .id('newScan')
        }
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.folder') })
          .onClick(() => this.startPrompt('newFolder', '', this.newFolderName()))
          .id('new-folder')
        MenuItem({ content: $r('app.string.kn_new_from_template'), labelInfo: $r('app.string.kn_new_from_template_hint') })
          .onClick(() => {
            this.knowledgeAction = 'template';
          })
        MenuItem({ content: $r('app.string.lib4_import_ellipsis') })
          .onClick(() => this.openImport())
          .id('new-import')
      }
      // The entries the design doesn't draw wait one level down, under More (decided 26 Nov 2026).
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.more'), builder: (): void => this.newMoreMenu() })
          .id('new-more')
      }
    }
  }

  /** New › More: Planner, web pages and the knowledge entries. */
  @Builder
  newMoreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.planner'), labelInfo: $r('app.string.planner_hint') })
        .onClick(() => {
          this.plannerOpen = true;
        })
        .id('new-planner')
      // DOC-16: one entry, "Save this web page" asks how to keep it.
      MenuItem({ content: $r('app.string.web_import'), labelInfo: $r('app.string.web_note_new_hint') })
        .onClick(() => this.openWebSheet(''))
        .id('new-web')
      MenuItem({ content: $r('app.string.kn_new_checklist'), labelInfo: $r('app.string.kn_new_checklist_hint') })
        .onClick(() => {
          this.knowledgeAction = 'checklist';
        })
      MenuItem({ content: $r('app.string.kn_new_base'), labelInfo: $r('app.string.kn_new_base_hint') })
        .onClick(() => {
          this.knowledgeAction = 'base';
        })
    }
  }

  // Grid and list

  @Builder
  gridView() {
    Grid(this.gridScroller) {
      LazyForEach(this.source, (item: LibraryItem) => {
        GridItem() {
          this.tile(item)
        }
      }, (item: LibraryItem) => itemKey(item))
    }
    .columnsTemplate(this.template())
    // Flow 1: 24 / 32 vp between tiles on a tablet, 16 / 24 on a phone.
    .columnsGap(this.columns >= 3 ? Spacing.s6 : Spacing.s4)
    .rowsGap(this.columns >= 3 ? Spacing.s8 : Spacing.s6)
    .onAreaChange((_old: Area, area: Area) => {
      const w = Number(area.width);
      if (Math.abs(w - this.gridWidth) >= 1) {
        this.gridWidth = w;
      }
    })
    .padding(Spacing.s4)
    .width('100%')
    .layoutWeight(1)
    .cachedCount(8)
    .onScrollIndex((first: number) => {
      this.firstShown = first;
    })
    .id('libraryGrid')
  }

  @Builder
  tile(item: LibraryItem) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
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
        .overlay(this.selectCheck(item), { align: Alignment.TopStart })
        .borderRadius(Radius.m)
        .border({ width: 1, color: this.tileBorder(item) })
        .backgroundColor(this.tileBackground(item))
        // Open notebook (design/motion.md): the page grows out of this tile.
        .onAreaChange((_old: Area, area: Area) => InkOpen.place(item.path, area))
        // Status as icon and words (flow 1 tile): "Pinned" at the top-end corner.
        if (item.pinned === true) {
          PinBadge({ withWord: true })
            .margin(Spacing.s1 + 2)
            .id(`pinned-${item.path}`)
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
          .margin({ top: Spacing.s1 })
        this.moreButton(item)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .margin({ top: Spacing.s1 })
      this.metaText(item)
    }
    .alignItems(HorizontalAlign.Start)
    .onClick(() => this.tapItem(item))
    .bindContextMenu(this.itemMenu(item), ResponseType.LongPress, inkContextMenu())
    // Flow 1 `drag-move`: a tile (or the selection it is in) drags onto a side bar folder.
    .onDragStart(() => {
      LibraryDrag.paths = this.isSelected(item) ? this.selected.slice() : [item.path];
      return this.dragStack(LibraryDrag.paths.length);
    })
    .accessibilityText(shownNameText(getContext(this), item))
    // ArkUI has no named screen reader actions: say where the menu is (UI-20 item 4).
    .accessibilityDescription($r('app.string.a11y_item_actions'))
    .id(`item-${item.path}`)
  }

  /** ··· (48 vp) beside the title: the item menu without a long press (flow 1 tile). */
  @Builder
  moreButton(item: LibraryItem) {
    if (this.onPhone()) {
      // Phone: an action sheet from the bottom, within thumb reach (flow 1 `item-menu-phone`).
      InkToolbarButton({
        icon: IconPaths.more,
        label: $r('app.string.lib4_more_for', shownNameText(getContext(this), item)),
        controlId: `more-${item.path}`,
        onTap: () => {
          this.sheetItem = item;
          this.itemSheetShown = true;
        }
      })
    } else {
      InkToolbarButton({
        icon: IconPaths.more,
        label: $r('app.string.lib4_more_for', shownNameText(getContext(this), item)),
        controlId: `more-${item.path}`,
        hasMenu: true,
        menu: (): void => this.itemMenu(item)
      })
    }
  }

  /** The item sheet: the item's cover, name and meta on top, then the item menu's groups, then Cancel. */
  @Builder
  itemSheet() {
    Column({ space: Spacing.s4 }) {
      if (this.sheetItem !== null) {
        Row({ space: Spacing.s3 }) {
          ItemGlyph({ item: this.sheetItem, fallback: this.c().onSurfaceMuted })
          Column({ space: 2 }) {
            Text(shownName(this.sheetItem))
              .fontSize(TypeSize.headline)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurface)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            this.metaText(this.sheetItem)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .id('itemSheetHead')
        ForEach(this.itemActions(this.sheetItem), (group: SheetAction[], g: number) => {
          this.sheetGroup(group, () => {
            this.itemSheetShown = false;
          })
        }, (group: SheetAction[], g: number) => `${g}|${group.map((a: SheetAction) => a.id).join(',')}`)
      }
      this.sheetCancel(() => {
        this.itemSheetShown = false;
      })
    }
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s4, Spacing.s6))
    .id('itemSheet')
  }

  /** New on a phone: Notebook, Note and Whiteboard as large tiles, then the rest in the menu's order, then Cancel. */
  @Builder
  newSheet() {
    Column({ space: Spacing.s4 }) {
      Row({ space: Spacing.s3 }) {
        ForEach(this.newActions()[0], (a: SheetAction) => {
          Column({ space: Spacing.s1 }) {
            InkIcon({ path: a.icon, color: this.c().accent, iconSize: 28 })
            Text(a.label)
              .fontSize(TypeSize.subhead)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurface)
              .maxLines(2)
              .textAlign(TextAlign.Center)
          }
          .layoutWeight(1)
          .constraintSize({ minHeight: 96 })
          .justifyContent(FlexAlign.Center)
          .padding(Spacing.s2)
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surface)
          .onClick(() => {
            this.newSheetShown = false;
            a.act();
          })
          .accessibilityGroup(true)
          .accessibilityText(a.label)
          .id(a.id)
        }, (a: SheetAction) => a.id)
      }
      .width('100%')
      ForEach(this.newActions().slice(1), (group: SheetAction[], g: number) => {
        this.sheetGroup(group, () => {
          this.newSheetShown = false;
        })
      }, (group: SheetAction[], g: number) => `${g}|${group.map((a: SheetAction) => a.id).join(',')}`)
      this.sheetCancel(() => {
        this.newSheetShown = false;
      })
    }
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s4, Spacing.s6))
    .id('newSheet')
  }

  @Builder
  sheetGroup(group: SheetAction[], close: () => void) {
    Column() {
      ForEach(group, (a: SheetAction, i: number) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: a.icon, iconSize: 22, color: a.danger ? this.c().danger : this.c().onSurface })
          Column({ space: 2 }) {
            Text(a.label)
              .fontSize(TypeSize.body)
              .fontColor(a.danger ? this.c().danger : this.c().onSurface)
            if (a.hint !== undefined) {
              Text(a.hint)
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget + Spacing.s1 })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
        .border(i < group.length - 1 ? { width: { bottom: 1 }, color: this.c().outline } : { width: 0 })
        .onClick(() => {
          close();
          a.act();
        })
        .accessibilityGroup(true)
        .id(a.id)
      }, (a: SheetAction) => a.id)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surface)
    .clip(true)
  }

  @Builder
  sheetCancel(close: () => void) {
    InkButton({
      label: $r('app.string.cancel'),
      variant: InkButtonVariant.SECONDARY,
      fill: true,
      controlId: 'sheetCancel',
      onTap: () => close()
    })
  }

  /** The item menu's entries in its groups: open; looks, rename, move; share, export, lock; Move to Trash. */
  private itemActions(item: LibraryItem): SheetAction[][] {
    const open: SheetAction[] = [new SheetAction('openItem', $r('app.string.open'), IconPaths.reading,
      () => this.onOpenItem(item))];
    const organize: SheetAction[] = [];
    if (this.looksAvailable) {
      organize.push(new SheetAction('pinItem', looksMenuFor(item).pinLabel === 'unpin' ? $r('app.string.looks_unpin') :
        $r('app.string.looks_pin'), IconPaths.pin, () => this.togglePin(item)));
      if (looksMenuFor(item).colorAndSymbol) {
        organize.push(new SheetAction('colorSymbolItem', $r('app.string.looks_color_symbol_menu'), IconPaths.palette,
          () => {
            this.colorSheetItem = item;
          }));
      }
      if (looksMenuFor(item).cover) {
        organize.push(new SheetAction('coverItem', $r('app.string.looks_cover_menu'), IconPaths.notebook, () => {
          this.coverSheetItem = item;
        }));
      }
    }
    if (item.titleHidden !== true) {
      organize.push(new SheetAction('renameItem', $r('app.string.rename'), IconPaths.rename,
        () => this.startPrompt('rename', item.path, item.name)));
    }
    organize.push(new SheetAction('moveItem', $r('app.string.move_to_ellipsis'), IconPaths.move,
      () => this.startMove(item)));
    const share: SheetAction[] = [];
    if (this.canShareItem(item)) {
      share.push(new SheetAction('shareItem', $r('app.string.collab_share_item_menu'), IconPaths.link,
        () => this.confirmShareItem(item)));
    }
    if (this.exchanges()) {
      exportFormatsOf(item.kind).forEach((format: ExportFormat) => {
        share.push(new SheetAction(`export-${format}`, exportLabel(format), IconPaths.arrowUp,
          () => this.exportItem(item.path, format)));
      });
    }
    if (this.encryptionAvailable && this.encryptionAction(item) === 'encrypt') {
      share.push(new SheetAction('encryptItem', $r('app.string.enc_encrypt_menu'), IconPaths.lock,
        () => this.startEncrypt(item)));
    } else if (this.encryptionAvailable && this.encryptionAction(item) === 'decrypt') {
      share.push(new SheetAction('decryptItem', $r('app.string.enc_remove_menu'), IconPaths.lockOpen,
        () => this.startDecrypt(item)));
    }
    if (this.encryptionAvailable && AppLockCenter.lib() !== undefined && lockActionFor(item) === 'lock') {
      share.push(new SheetAction('lockNotebook', $r('app.string.applock_lock_notebook'), IconPaths.lock,
        () => this.startLock(item)));
    } else if (this.encryptionAvailable && AppLockCenter.lib() !== undefined && lockActionFor(item) === 'removeLock') {
      share.push(new SheetAction('removeLock', $r('app.string.applock_remove_lock'), IconPaths.lockOpen,
        () => this.startRemoveLock(item)));
    }
    const trash: SheetAction[] = [new SheetAction('trashItem', $r('app.string.move_to_trash'), IconPaths.trash,
      () => this.moveToTrash(item), undefined, true)];
    return [open, organize, share, trash].filter((g: SheetAction[]) => g.length > 0);
  }

  /** New's entries: the three kinds; capture; folder, template and import; then the extras under More. */
  private newActions(): SheetAction[][] {
    const kinds: SheetAction[] = [
      new SheetAction('new-notebook', $r('app.string.notebook'), IconPaths.notebook, () => this.newNotebook(),
        $r('app.string.notebook_hint')),
      new SheetAction('new-note', $r('app.string.markdown_note'), IconPaths.note, () => this.newNote(),
        $r('app.string.markdown_note_hint')),
      new SheetAction('new-whiteboard', $r('app.string.whiteboard'), IconPaths.pages, () => this.newWhiteboard(),
        $r('app.string.whiteboard_hint'))
    ];
    const capture: SheetAction[] = [];
    if (hasSpeech(this.api().raw())) {
      capture.push(new SheetAction('new-recording', $r('app.string.lib4_recording'), IconPaths.mic, () => {
        AppStorage.setOrCreate<boolean>('inkstead.voiceRecordOnOpen', true);
        this.onPlace('voiceNotes');
      }, $r('app.string.lib4_recording_hint')));
    }
    if (canIUse('SystemCapability.AI.Component.DocScan')) {
      capture.push(new SheetAction('newScan', $r('app.string.lib4_scan_document'), IconPaths.scan, () => {
        AppStorage.setOrCreate<string>('inkstead.scanFolder', this.folderPath);
        AppStorage.setOrCreate<number>('inkstead.scanRequest', Date.now());
      }, $r('app.string.lib4_scan_document_hint')));
    }
    const organize: SheetAction[] = [
      new SheetAction('new-folder', $r('app.string.folder'), IconPaths.folderPlus,
        () => this.startPrompt('newFolder', '', this.newFolderName())),
      new SheetAction('new-template', $r('app.string.kn_new_from_template'), IconPaths.duplicate, () => {
        this.knowledgeAction = 'template';
      }, $r('app.string.kn_new_from_template_hint')),
      new SheetAction('new-import', $r('app.string.lib4_import_ellipsis'), IconPaths.importFile,
        () => this.openImport())
    ];
    const more: SheetAction[] = [
      new SheetAction('new-planner', $r('app.string.planner'), IconPaths.today, () => {
        this.plannerOpen = true;
      }, $r('app.string.planner_hint')),
      new SheetAction('new-web', $r('app.string.web_import'), IconPaths.link, () => this.openWebSheet(''),
        $r('app.string.web_note_new_hint')),
      new SheetAction('new-checklist', $r('app.string.kn_new_checklist'), IconPaths.check, () => {
        this.knowledgeAction = 'checklist';
      }, $r('app.string.kn_new_checklist_hint')),
      new SheetAction('new-base', $r('app.string.kn_new_base'), IconPaths.grid, () => {
        this.knowledgeAction = 'base';
      }, $r('app.string.kn_new_base_hint'))
    ];
    return [kinds, capture, organize, more].filter((g: SheetAction[]) => g.length > 0);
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

  /**
   * Flow 1 `ready` (decided 26 Nov 2026): a success banner on top says where the library lives, with Got it. The
   * sample notebook's actions are in its own item menu (Open, Move to Trash).
   */
  /**
   * Flow 14 S1 (Ali, 27 Nov 2026): the library card that introduces AI features while they are off: "Turn on AI
   * features for note views, summaries and questions. They run on this tablet." with Turn on / Not now (the core
   * keeps it closed after Not now).
   */
  @Builder
  aiCardBanner() {
    Column() {
      InkBanner({
        kind: InkBannerKind.QUIET,
        title: $r('app.string.ai_turn_on_row'),
        message: this.onPhone() ? $r('app.string.ai_card_phone') : $r('app.string.ai_card_tablet'),
        actionLabel: $r('app.string.ai_turn_on'),
        closable: true,
        closeLabel: $r('app.string.ai_not_now'),
        controlId: 'aiCard',
        onAction: () => {
          const ai = aiOf(appLibrary(getContext(this)));
          try {
            ai?.setAiEnabled(true);
            this.toast($r('app.string.ai_turned_on'));
          } catch (e) {
            this.fail('aiOn', e);
          }
          this.aiCard = false;
          AppStorage.setOrCreate<number>('inkstead.aiSwitched', Date.now());
        },
        onClose: () => {
          try {
            aiOf(appLibrary(getContext(this)))?.closeAiCard();
          } catch (e) {
            // Shown again next time.
          }
          this.aiCard = false;
        }
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, 0))
  }

  /** The AI card shows while AI is off and the core still offers it (not managed off, not closed). */
  private readAiCard(): void {
    try {
      const ai = aiOf(appLibrary(getContext(this)));
      const state = ai?.aiState();
      this.aiCard = state !== undefined && !state.enabled && !state.managedOff && state.showCard;
    } catch (e) {
      this.aiCard = false;
    }
  }

  @Builder
  readyBanner() {
    Column() {
      InkBanner({
        kind: InkBannerKind.SUCCESS,
        title: $r('app.string.ready_title'),
        message: this.onPhone() ? $r('app.string.ready_place_phone') : $r('app.string.ready_place_tablet'),
        actionLabel: $r('app.string.lib4_got_it'),
        closable: false,
        controlId: 'libraryReady',
        onAction: () => DeviceSettings.setReadyCard(false)
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, 0))
  }

  /**
   * Flow 1 `import-interrupted`: after Stop import, how far it got ("18 of 43 from Goodnotes came over."), with Try
   * again (the rest, into the same folder; nothing comes in twice) and Keep what came over (the banner's close).
   */
  @Builder
  interruptedBanner() {
    Column() {
      InkBanner({
        kind: InkBannerKind.WARNING,
        title: $r('app.string.lib4_import_unfinished'),
        message: this.cameOver(),
        actionLabel: $r('app.string.lib4_try_again'),
        closable: true,
        closeLabel: $r('app.string.lib4_keep_what_came'),
        controlId: 'importInterrupted',
        onAction: () => this.tryImportAgain(),
        onClose: () => this.keepWhatCameOver()
      })
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, 0))
  }

  private cameOver(): ResourceStr {
    const job = ImportRunner.job;
    if (job === null) {
      return '';
    }
    const tag = AppSettings.localeTag();
    return $r('app.string.lib4_import_came_over', job.progress.done.toLocaleString(tag),
      job.uris.length.toLocaleString(tag), isolate(job.app.title));
  }

  private tryImportAgain(): void {
    const job = ImportRunner.job;
    this.interrupted = false;
    if (job === null || ImportRunner.running() !== null) {
      return;
    }
    ImportRunner.pending = ImportRunner.resumeOf(job);
    this.importStart = null;
    this.importApps = availableImportApps(this.api());
    this.importOpen = true;
  }

  private keepWhatCameOver(): void {
    const job = ImportRunner.job;
    if (job !== null) {
      job.settled = true;
    }
    this.interrupted = false;
  }

  @Builder
  listView() {
    List({ scroller: this.listScroller }) {
      LazyForEach(this.source, (item: LibraryItem) => {
        ListItem() {
          this.listRow(item)
        }
        .swipeAction({ end: this.swipeDelete(item) })
      }, (item: LibraryItem) => itemKey(item))
    }
    .width('100%')
    .layoutWeight(1)
    .divider({ strokeWidth: 1, color: this.c().outline, startMargin: Spacing.s4 + 32, endMargin: Spacing.s4 })
    .cachedCount(12)
    .onScrollIndex((first: number) => {
      this.firstShown = first;
    })
    .id('libraryList')
  }

  @Builder
  listRow(item: LibraryItem) {
    Row({ space: Spacing.s3 }) {
      if (this.selecting) {
        this.selectCheck(item)
      }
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
      this.moreButton(item)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + Spacing.s3 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
    .backgroundColor(this.isSelected(item) ? this.c().accentContainer : this.c().surface) // selected-edge: the check circle marks it
    .onClick(() => this.tapItem(item))
    .bindContextMenu(this.itemMenu(item), ResponseType.LongPress, inkContextMenu())
    .accessibilityDescription($r('app.string.a11y_item_actions'))
    .id(`row-${item.path}`)
  }

  @Builder
  swipeDelete(item: LibraryItem) {
    InkButton({
      label: $r('app.string.delete'),
      variant: InkButtonVariant.DANGER,
      onTap: () => this.moveToTrash(item)
    })
  }

  /**
   * ··· on a tile, or a long press (flow 1 `item-menu`): the full title on top, then the item's actions in four groups
   * (open, organize, share, delete), Move to Trash last and in red.
   */
  @Builder
  itemMenu(item: LibraryItem) {
    Menu() {
      MenuItemGroup({ header: item.titleHidden === true ? undefined : item.name }) {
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
      }
      MenuItemGroup() {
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
        // A hidden title isn't shown in the rename field either (PAG-25).
        if (item.titleHidden !== true) {
          MenuItem({ content: $r('app.string.rename') })
            .onClick(() => this.startPrompt('rename', item.path, item.name))
            .id('renameItem')
        }
        MenuItem({ content: $r('app.string.move_to_ellipsis') })
          .onClick(() => this.startMove(item))
          .id('moveItem')
      }
      MenuItemGroup() {
        if (this.canShareItem(item)) {
          MenuItem((): void => this.iconMenuRow(IconPaths.link, $r('app.string.collab_share_item_menu')))
            .onClick(() => this.confirmShareItem(item))
            .id('shareItem')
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
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.move_to_trash') })
          .contentFontColor(this.c().danger)
          .onClick(() => this.moveToTrash(item))
          .id('trashItem')
      }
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

  /** The top one of the library's sheets, pickers and prompts closes (Back); false when none is open. */
  private closeOverlay(): boolean {
    if (this.promptMode === 'moveFolder') {
      this.promptMode = '';
    } else if (this.movePaths.length > 0) {
      this.movePaths = [];
    } else if (this.coverSheetItem !== null) {
      this.coverSheetItem = null;
    } else if (this.colorSheetItem !== null) {
      this.colorSheetItem = null;
    } else if (this.importOpen) {
      // As the sheet's own Close: a running import goes on, and its toast comes when it is done.
      this.importOpen = false;
    } else if (this.webSheetOpen) {
      this.webSheetOpen = false;
    } else if (this.knowledgeAction.length > 0) {
      this.knowledgeAction = '';
    } else if (this.plannerOpen) {
      this.plannerOpen = false;
    } else if (this.promptMode.length > 0) {
      this.promptMode = '';
    } else if (this.selecting) {
      this.endSelect();
    } else {
      return false;
    }
    return true;
  }

  private togglePin(item: LibraryItem): void {
    try {
      this.api().setPinned(item.path, item.pinned !== true);
      bumpLibrary();
    } catch (e) {
      this.fail('setPinned', e);
    }
  }

  /** M9: a colored folder's tile is tinted with its color (15% into the raised surface) and has a border in it. */
  private tileBackground(item: LibraryItem): string {
    if (item.kind !== 'folder') {
      return this.c().surfaceRaised;
    }
    const color = folderColorHex(item.color, isDark(this.colorMode));
    return color === undefined ? this.c().surfaceSunken : solidMix(color, this.c().surfaceRaised, 0.15);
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
      // Flow 11, as on the iPad: the first notebook, left with ink under this name, says where it went.
      if (DeviceSettings.firstNotebookHint() && DeviceSettings.tips.on()) {
        AppStorage.setOrCreate<string>('inkstead.firstNotebookPath', item.path);
      }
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
    try {
      const current = mode === 'rename' ? this.items.find((i: LibraryItem) => i.path === this.promptPath) : undefined;
      if (mode === 'rename' && current !== undefined && current.name === name) {
        return;
      }
      const kind = current !== undefined ? current.kind : 'folder';
      const others = this.items.filter((i: LibraryItem) => i.path !== this.promptPath && i.kind === kind);
      if (others.some((i: LibraryItem) => i.name.toLowerCase() === name.toLowerCase())) {
        this.askNameClash(mode, name, freeName(name, others.map((i: LibraryItem) => i.name)));
        return;
      }
      this.applyName(mode, name);
    } catch (e) {
      this.fail(mode === 'rename' ? 'renameItem' : 'createFolder', e);
    }
  }

  /** Renames, or makes the folder and opens it (flow 1 `new-folder`: Create opens the new folder). */
  private applyName(mode: string, name: string): void {
    const api = this.api();
    if (mode === 'rename') {
      api.rename(this.promptPath, name);
      bumpLibrary();
      return;
    }
    api.createFolder(this.folderPath, name);
    bumpLibrary();
    if (mode === 'moveFolder') {
      this.loadMoveFolders();
      this.moveTarget = this.folderPath.length === 0 ? name : `${this.folderPath}/${name}`;
      return;
    }
    this.folderPath = this.folderPath.length === 0 ? name : `${this.folderPath}/${name}`;
  }

  /**
   * Flow 1 `name-clash`: the name is used here already; offer the next free one ("Biology (2)"), or go back to the
   * prompt to choose another. Nothing is overwritten.
   */
  private askNameClash(mode: string, name: string, free: string): void {
    const content = new InkDialogContent();
    content.title = $r('app.string.lib4_name_used', isolate(name));
    content.message = $r('app.string.lib4_name_used_line', isolate(free));
    content.actions = [$r('app.string.lib4_use_name', isolate(free))];
    content.cancel = $r('app.string.lib4_choose_another');
    const path = this.promptPath;
    content.onAnswer = (index: number) => {
      if (index === 0) {
        this.promptPath = path;
        try {
          this.applyName(mode, free);
        } catch (e) {
          this.fail(mode === 'rename' ? 'renameItem' : 'createFolder', e);
        }
      } else {
        this.startPrompt(mode, path, name);
      }
    };
    InkDialog.show(this.getUIContext(), content);
  }

  private startMove(item: LibraryItem): void {
    this.loadMoveFolders();
    this.moveParent = item.parent;
    this.moveName = item.name;
    this.moveTarget = NO_MOVE_TARGET;
    this.movePaths = [item.path];
  }

  private loadMoveFolders(): void {
    try {
      this.moveFolders = this.api().allFolders({ field: 'name', ascending: true, foldersFirst: true });
    } catch (e) {
      this.moveFolders = [];
    }
  }

  private finishMove(target: string): void {
    const paths = this.movePaths;
    this.movePaths = [];
    try {
      paths.forEach((path: string) => this.api().move(path, target));
      bumpLibrary();
      this.endSelect();
      // "Moved to Biology" (flow 1 `move`): the toast names where it went.
      const cut = target.lastIndexOf('/');
      this.toast(target.length === 0 ? $r('app.string.lib4_moved_to_library') :
        $r('app.string.lib4_moved_to', isolate(cut < 0 ? target : target.substring(cut + 1))));
    } catch (e) {
      this.fail('moveItem', e);
    }
  }

  private moveToTrash(item: LibraryItem): void {
    try {
      this.api().trash(item.path);
      bumpLibrary();
      // "“Physics lab” moved to Trash" (flow 1 `trashed`); a hidden title stays hidden.
      // HarmonyOS toasts only inform (HDS: no buttons; the HarmonyOS design hides the toast's Undo): the item comes
      // back out of the Trash.
      this.toast(item.titleHidden === true ? $r('app.string.toast_moved_to_trash') :
        $r('app.string.lib4_moved_to_trash', isolate(item.name)));
    } catch (e) {
      this.fail('trashItem', e);
    }
  }

  /** Flow 1: the import sheet, at its first step. */
  private openImport(): void {
    this.importStart = null;
    this.importApps = availableImportApps(this.api());
    this.importOpen = true;
  }

  /** "12 notebooks imported. 2 items need a look." */
  private showImportToast(outcome: ImportOutcome): void {
    this.lastOutcome = outcome;
    // Only informs (HDS toasts have no buttons).
    this.toast(importToast(outcome).map((r: Resource) => this.text(r, '')).join(' '));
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

  private exchanges(): boolean {
    return libraryExchanges(this.api().raw());
  }

  /** Writes the export into the cache, then lets the user save it (DocumentViewPicker.save). */
  private exportItem(path: string, format: ExportFormat): void {
    this.exportFiles((dir: string) => this.api().raw().exportItem(path, format, dir, 300, false));
  }

  /** Writes an export into a cache folder, then saves it where the person picks. */
  private exportFiles(write: (dir: string) => string[]): void {
    const context = getContext(this) as common.UIAbilityContext;
    this.exchangeBusy = $r('app.string.ex_exporting');
    // The core call blocks; the next frame shows the progress card first.
    setTimeout(() => {
      let dir = '';
      let files: string[] = [];
      try {
        dir = freshCacheDir(context, 'export');
        files = write(dir);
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

  /** DOC-16 "Save this web page", with a shared address or ('') one typed there. */
  private openWebSheet(address: string): void {
    this.webSheetAddress = address;
    this.webSheetOpen = true;
  }

  /** DOC-16 Save as PDF: DOC-12's full page, into the Web folder as the notes go. */
  private startWebPdf(url: string): void {
    try {
      this.webImportParent = WebNoteSaver.webFolder(appLibrary(getContext(this)));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'web folder failed: %{public}s', errorText(e));
      this.webImportParent = this.folderPath;
    }
    this.webImportUrl = url;
  }

  /** A web page saved as a note: it opens, as a new note does. */
  private openWebNote(note: WebNote): void {
    const item = this.api().find(note.path);
    if (item !== undefined) {
      this.onOpenItem(item);
    }
  }

  /** DOC-16: the links kept while offline, saved as notes now (each was the person's own Save). */
  saveKeptWebPages(): void {
    WebNoteSaver.savePending(appLibrary(getContext(this))).then((saved: number) => {
      if (saved > 0) {
        bumpLibrary();
        this.toastPlural('web_notes_saved', saved);
      }
    });
  }

  /**
   * DOC-16: a link shared from another app opens "Save this web page" with its address; with Remember my choice it is
   * saved at once, with a toast. The page is fetched only then.
   */
  onSharedWebPage(): void {
    const url = takeSharedWebPage();
    if (url.length === 0) {
      return;
    }
    const remembered: WebSaveChoice | undefined = rememberedChoice(DeviceSettings.webSaveChoice());
    if (remembered === undefined) {
      this.openWebSheet(url);
    } else if (remembered === 'pdf') {
      this.startWebPdf(url);
    } else {
      this.saveSharedAsNote(url);
    }
  }

  private saveSharedAsNote(url: string): void {
    const lib = appLibrary(getContext(this));
    WebNoteSaver.save(lib, url).then(() => {
      bumpLibrary();
      this.toast($r('app.string.web_note_saved_note'));
    }).catch((e: Error) => {
      const message = errorText(e);
      hilog.warn(0x0000, 'Inkstead', 'shared web page: saveWebNote failed: %{public}s', message);
      if (nextAfterNoteFailure(message) === 'keepForLater' && WebNoteSaver.keepForLater(lib, url)) {
        this.toast($r('app.string.web_note_offline'));
      } else {
        // Asked instead: the sheet says what went wrong and offers the other way.
        this.openWebSheet(url);
      }
    });
  }

  /** A toast with a count ("2 web pages saved as notes."). */
  private toastPlural(name: string, n: number): void {
    try {
      this.toast(getContext(this).resourceManager.getPluralStringByNameSync(name, n));
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'plural %{public}s missing', name);
    }
  }

  // Helpers

  private template(): string {
    const parts: string[] = [];
    const n = Breakpoints.libraryGridColumns(this.columns <= 2, this.gridWidth, this.fontScale, this.columns);
    for (let i = 0; i < n; i++) {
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
      inkToast({ message: message, duration: Motion.toastHold });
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
