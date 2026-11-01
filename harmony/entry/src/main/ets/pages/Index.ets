// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Handoff, LibraryItem } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { DisplaySettings } from '../common/DisplaySettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { PhoneFrame } from '../components/PhoneFrame';
import { ReadingFont } from '../design/ReadingFont';
import { QuickSwitcher } from '../components/SearchView';
import { SettingsView } from '../components/SettingsView';
import { TabletFrame } from '../components/TabletFrame';
import { appLibrary, errorText, libraryFolderUnreachable, refreshIndex, repairRecordings } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { SyncCenter } from '../core/SyncCenter';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Spacing } from '../design/Tokens';
import { NotebookEditor } from '../editor/NotebookEditor';
import { MarkdownEditor } from '../markdown/MarkdownEditor';
import { isDocPath } from '../document/DocModel';
import { DocumentView } from '../document/DocumentView';
import { HandoffBar } from '../sync/HandoffBar';
import { PairingPanel } from '../sync/SyncPanels';
import { SyncSettingsView } from '../sync/SyncSettingsView';
import { BackupCenter } from '../backup/BackupCenter';
import { BackupSettingsView } from '../backup/BackupSettingsView';
import { IntentOutcome, runIntent } from '../capture/IntentRouter';
import { dailyOnLaunch, KnowledgeItemView, knowledgeKindOf } from '../knowledge/KnowledgeItemView';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { langOf } from '../knowledge/Dates';
import { SpeechCenter } from '../speech/SpeechCenter';
import { EncryptionCenter, EncryptionPurpose, EncryptionSheetMode } from '../encryption/EncryptionCenter';
import { EncryptionSheet } from '../encryption/EncryptionSheet';
import { EncryptionSettingsView } from '../encryption/EncryptionSettingsView';
import { LocationSettingsView } from '../location/LocationSettingsView';
import { CollabCenter } from '../collab/CollabCenter';
import { ShareSheet } from '../collab/ShareSheet';

/** How long after start or return to the app the index is brought up to date. */
const REINDEX_DELAY_MS = 600;
/** A scheduled backup waits a little longer, so it does not slow down the start. */
const BACKUP_DELAY_MS = 3000;

/**
 * The app frame: sidebar on tablets, tabs on phones, chosen by the width breakpoint. Opening a
 * notebook or a note replaces the frame with its editor; Back returns to the library (or to the
 * previous note after following a link). Ctrl+O opens the quick switcher anywhere.
 */
@Entry
@Component
struct Index {
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.SM;
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** M9: the eye comfort overlay, '#AARRGGBB'. */
  @StorageProp('inkstead.eyeTint') eyeTint: string = '#00000000';
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp('inkstead.languageEpoch') languageEpoch: number = 0;
  @StorageProp('inkstead.foregroundAt') @Watch('onForeground') foregroundAt: number = 0;
  @State showSettings: boolean = false;
  @State showSync: boolean = false;
  /** 'main', 'join', 'recover', 'libraries' or 'joinLink' inside Sync and devices. */
  @State syncPage: string = 'main';
  /** M8: the share sheet of the open library (CollabCenter.openShareSheet). */
  @State shareSheet: boolean = false;
  @StorageProp('inkstead.shareSheet') @Watch('onShareSheet') shareSheetRequest: number = 0;
  @StorageProp('inkstead.librarySwitched') @Watch('libraryReplaced') librarySwitched: number = 0;
  /** Settings › Backup (M8), and 'main' or 'restore' inside it. */
  @State showBackup: boolean = false;
  @State backupPage: string = 'main';
  /** Settings › Encrypted notes (M8, SYN-23). */
  @State showEncryption: boolean = false;
  /** Settings › Library location (M8, a library in a cloud folder). */
  @State showLocation: boolean = false;
  /** The sheet for encrypted notes that a screen asked for (EncryptionCenter.ask). */
  @State encSheet: boolean = false;
  @State encMode: EncryptionSheetMode = 'setup';
  @State encPurpose: EncryptionPurpose = 'settings';
  @State encRequest: number = 0;
  @StorageProp('inkstead.encryptionSheet') @Watch('onEncryptionSheet') encryptionSheet: number = 0;
  @StorageProp('inkstead.encryptionLocked') @Watch('onEncryptionLocked') encryptionLocked: number = 0;
  @State showSwitcher: boolean = false;
  @State openNotebook: string = '';
  @State openNotebookPath: string = '';
  @State openNotebookPage: string = '';
  @State openNote: string = '';
  @State openNoteLine: number = -1;
  @State place: string = 'allNotes';
  @State folderPath: string = '';
  @State selectedTag: string = '';
  @StorageProp('inkstead.syncVersion') @Watch('checkPairing') syncVersion: number = 0;
  /** A device asks to be added while Add a device is closed (own cloud, SYN-29). */
  @State askPairing: boolean = false;
  /** The PDF or EPUB open in its reader (M3). */
  @State openDocument: string = '';
  @State openDocumentPage: number = -1;
  /** M6: a .base, todo.txt or calendar.txt opened from the library. */
  @State openKnowledge: string = '';
  /** M6: quick capture, a shortcut or a reminder button, set by the ability (capture/IntentRouter). */
  @StorageLink('inkstead.intent') @Watch('onIntent') intent: string = '';
  /** Notes to go back to after following links. */
  private noteHistory: string[] = [];

  aboutToAppear(): void {
    ReadingFont.register(this.getUIContext());
    SyncCenter.start(getContext(this));
    EncryptionCenter.start(getContext(this));
    this.scheduleReindex();
    this.scheduleBackup();
    // AUD-01: a recording interrupted by a crash is repaired at launch.
    if (repairRecordings(appLibrary(getContext(this))) > 0) {
      this.toast($r('app.string.audio_repaired'));
    }
    // AUD-07: the same for voice notes; then the transcription queue starts.
    if (SpeechCenter.repair(getContext(this), appLibrary(getContext(this))) > 0) {
      this.toast($r('app.string.voice_repaired'));
    }
    // M8: the picked folder could not be opened; the library on this tablet stands in.
    if (libraryFolderUnreachable()) {
      this.toast($r('app.string.loc_lost'));
    }
    // M9: offered once on a device the core recognises as e-ink (such as a MatePad Paper).
    if (DisplaySettings.shouldOfferEink()) {
      this.offerEink();
    }
    if (this.intent.length > 0) {
      this.onIntent();
    } else {
      const daily = dailyOnLaunch(getContext(this));
      if (daily !== undefined) {
        this.openItem(daily, -1);
      }
    }
  }

  private offerEink(): void {
    const ink = inkColors(this.colorMode);
    promptAction.showDialog({
      title: $r('app.string.eink_offer_title'),
      message: $r('app.string.eink_offer_body'),
      buttons: [
        { text: $r('app.string.eink_offer_not_now'), color: ink.onSurface },
        { text: $r('app.string.eink_offer_on'), color: ink.accent }
      ]
    }).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        DisplaySettings.setEink(true);
      } else {
        DisplaySettings.setOffered();
      }
    }).catch(() => {
      DisplaySettings.setOffered();
    });
  }

  /** Carries out the intent the ability left in AppStorage, then shows its note or place. */
  onIntent(): void {
    const raw = this.intent;
    if (raw.length === 0) {
      return;
    }
    this.intent = '';
    const out: IntentOutcome = runIntent(getContext(this) as common.UIAbilityContext, raw);
    this.showSettings = false;
    this.showSync = false;
    this.showBackup = false;
    this.showEncryption = false;
    this.showLocation = false;
    this.showSwitcher = false;
    if (out.joinLink.length > 0) {
      // M8: an inkstead://join link opens "Join with a link" with it filled in.
      this.closeEditors();
      CollabCenter.setPendingLink(out.joinLink);
      this.syncPage = 'joinLink';
      this.showSync = true;
      return;
    }
    if (out.item === undefined && out.place.length === 0) {
      return;
    }
    this.closeEditors();
    if (out.item !== undefined) {
      this.openItem(out.item, -1);
    } else {
      this.place = out.place;
    }
  }

  private closeEditors(): void {
    this.noteHistory = [];
    this.openNote = '';
    this.openNotebook = '';
    this.openDocument = '';
    this.openKnowledge = '';
  }

  onForeground(): void {
    this.scheduleReindex();
    this.scheduleBackup();
    // M9: the time may have passed an edge of the eye comfort schedule.
    DisplaySettings.refreshTint();
  }

  checkPairing(): void {
    if (!this.askPairing && !SyncCenter.addDeviceOpen && SyncCenter.pairingRequest() !== undefined) {
      this.askPairing = true;
    }
  }

  onBackPress(): boolean {
    if (this.showSwitcher) {
      this.showSwitcher = false;
      return true;
    }
    if (this.openNotebook.length > 0) {
      this.openNotebook = '';
      return true;
    }
    if (this.openDocument.length > 0) {
      this.openDocument = '';
      return true;
    }
    if (this.openNote.length > 0) {
      this.closeNote();
      return true;
    }
    if (this.openKnowledge.length > 0) {
      this.openKnowledge = '';
      return true;
    }
    if (this.showSync) {
      if (this.syncPage === 'joinLink') {
        this.syncPage = 'libraries';
      } else if (this.syncPage !== 'main') {
        this.syncPage = 'main';
      } else {
        this.showSync = false;
      }
      return true;
    }
    if (this.showEncryption) {
      this.showEncryption = false;
      return true;
    }
    if (this.showLocation) {
      this.showLocation = false;
      return true;
    }
    if (this.showBackup) {
      if (this.backupPage !== 'main') {
        this.backupPage = 'main';
      } else {
        this.showBackup = false;
      }
      return true;
    }
    if (this.showSettings) {
      this.showSettings = false;
      return true;
    }
    if (this.place === 'tags' && this.selectedTag.length > 0) {
      this.selectedTag = '';
      return true;
    }
    if (this.place !== 'allNotes') {
      this.place = 'allNotes';
      return true;
    }
    if (this.folderPath.length > 0) {
      const i = this.folderPath.lastIndexOf('/');
      this.folderPath = i < 0 ? '' : this.folderPath.substring(0, i);
      return true;
    }
    return false;
  }

  build() {
    Stack() {
      // The language epoch alternates two identical branches, so changing the language rebuilds
      // every component and each $r() string is looked up again.
      if (this.languageEpoch % 2 === 0) {
        this.content()
      } else {
        this.content()
      }

      if (this.openNotebook.length === 0 && this.openNote.length === 0 && this.openDocument.length === 0 &&
        this.openKnowledge.length === 0) {
        Column() {
          HandoffBar({
            openPath: '',
            onContinue: (h: Handoff) => this.continueFrom(h)
          })
        }
        .width('100%')
        // Above the tab bar on phones.
        .padding({
          left: Spacing.s4,
          right: Spacing.s4,
          bottom: Breakpoints.usesSidebar(this.breakpoint) ? Spacing.s6 : Spacing.s12 + Spacing.s6
        })
        .alignItems(HorizontalAlign.Center)
        .hitTestBehavior(HitTestMode.Transparent)
        .position({ bottom: 0 })
      }

      // One sheet per component: the share sheet has its own carrier.
      Column()
        .width(1)
        .height(1)
        .hitTestBehavior(HitTestMode.None)
        .position({ x: 0, y: 0 })
        .bindSheet($$this.shareSheet, this.shareSheetContent(), {
          height: SheetSize.LARGE,
          dragBar: true,
          backgroundColor: inkColors(this.colorMode).surface,
          onDisappear: () => {
            this.shareSheet = false;
          }
        })

      if (this.showSwitcher) {
        QuickSwitcher({
          onOpenItem: (item: LibraryItem) => {
            this.showSwitcher = false;
            this.openItem(item, -1);
          },
          onCreateNote: (title: string) => {
            this.showSwitcher = false;
            this.createAndOpenNote(title);
          },
          onClose: () => {
            this.showSwitcher = false;
          }
        })
      }

      // M9: the eye comfort tint over the app; every touch goes through to what is below.
      Column()
        .width('100%')
        .height('100%')
        .position({ x: 0, y: 0 })
        .backgroundColor(this.eyeTint)
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
        .visibility(this.eyeTint.startsWith('#00') ? Visibility.None : Visibility.Visible)
        .id('eyeComfortTint')
    }
    .width('100%')
    .height('100%')
    .direction(this.layoutRtl ? Direction.Rtl : Direction.Ltr)
    .backgroundColor(inkColors(this.colorMode).surface)
    .keyboardShortcut('o', [ModifierKey.CTRL], () => {
      this.showSwitcher = true;
    })
    .bindSheet($$this.encSheet, this.encryptionSheetContent(), {
      height: SheetSize.LARGE,
      dragBar: true,
      backgroundColor: inkColors(this.colorMode).surface,
      onDisappear: () => {
        this.encSheet = false;
        EncryptionCenter.finish(this.encRequest, false);
      }
    })
    .bindSheet($$this.askPairing, this.pairingSheet(), {
      height: SheetSize.LARGE,
      dragBar: true,
      backgroundColor: inkColors(this.colorMode).surface,
      onDisappear: () => {
        this.askPairing = false;
      }
    })
  }

  @Builder
  shareSheetContent() {
    Column() {
      if (this.shareSheet) {
        ShareSheet({
          onClose: () => {
            this.shareSheet = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  onShareSheet(): void {
    this.shareSheet = true;
  }

  @Builder
  pairingSheet() {
    Column() {
      if (this.askPairing) {
        PairingPanel({
          answersOnly: true,
          onDone: () => {
            this.askPairing = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  encryptionSheetContent() {
    Column() {
      // Two identical branches, so a new request starts the sheet afresh even while it is open.
      if (this.encSheet && this.encRequest % 2 === 0) {
        EncryptionSheet({
          mode: this.encMode,
          purpose: this.encPurpose,
          onDone: (ok: boolean) => this.encryptionSheetDone(ok)
        })
      } else if (this.encSheet) {
        EncryptionSheet({
          mode: this.encMode,
          purpose: this.encPurpose,
          onDone: (ok: boolean) => this.encryptionSheetDone(ok)
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  content() {
    if (this.openNotebook.length > 0) {
      NotebookEditor({
        notebookId: this.openNotebook,
        notebookPath: this.openNotebookPath,
        initialPageId: this.openNotebookPage,
        onClose: () => {
          this.openNotebook = '';
          this.openNotebookPage = '';
        },
        onOpenPath: (path: string, pageId: string) => this.openLinked(path, pageId)
      })
    } else if (this.openDocument.length > 0) {
      DocumentView({
        docPath: this.openDocument,
        initialPage: this.openDocumentPage,
        onClose: () => {
          this.openDocument = '';
          this.openDocumentPage = -1;
        },
        onOpenNote: (path: string) => {
          this.openDocument = '';
          this.openPath(path, -1);
        }
      })
    } else if (this.openNote.length > 0) {
      MarkdownEditor({
        notePath: this.openNote,
        initialLine: this.openNoteLine,
        onClose: () => this.closeNote(),
        onOpenNote: (path: string, line: number) => this.followToNote(path, line),
        onOpenTag: (tag: string) => {
          this.noteHistory = [];
          this.openNote = '';
          this.selectedTag = tag;
          this.place = 'tags';
        },
        onRenamed: (path: string) => {
          this.openNote = path;
        }
      })
    } else if (this.openKnowledge.length > 0) {
      KnowledgeItemView({
        path: this.openKnowledge,
        onClose: () => {
          this.openKnowledge = '';
        },
        onOpenNote: (path: string) => this.openPath(path, -1)
      })
    } else if (this.showSync) {
      SyncSettingsView({
        page: $syncPage,
        onBack: () => {
          this.showSync = false;
        },
        onLibraryChanged: () => this.libraryReplaced()
      })
    } else if (this.showEncryption) {
      EncryptionSettingsView({
        onBack: () => {
          this.showEncryption = false;
        }
      })
    } else if (this.showLocation) {
      LocationSettingsView({
        onBack: () => {
          this.showLocation = false;
        },
        onLibraryChanged: () => this.libraryReplaced()
      })
    } else if (this.showBackup) {
      BackupSettingsView({
        page: $backupPage,
        onBack: () => {
          this.showBackup = false;
        },
        onLibraryChanged: () => this.libraryReplaced()
      })
    } else if (this.showSettings) {
      SettingsView({
        onBack: () => {
          this.showSettings = false;
        },
        onOpenSync: () => this.openSync(),
        onOpenBackup: () => {
          this.backupPage = 'main';
          this.showBackup = true;
        },
        onOpenEncryption: () => {
          this.showEncryption = true;
        },
        onOpenLocation: () => {
          this.showLocation = true;
        }
      })
    } else if (Breakpoints.usesSidebar(this.breakpoint)) {
      TabletFrame({
        place: $place,
        folderPath: $folderPath,
        selectedTag: $selectedTag,
        columns: Breakpoints.gridColumns(this.breakpoint),
        onOpenSettings: () => {
          this.showSettings = true;
        },
        onOpenSync: () => this.openSync(),
        onOpenItem: (item: LibraryItem) => this.openItem(item, -1),
        onOpenHit: (path: string, line: number) => this.openPath(path, line),
        onQuickSwitch: () => {
          this.showSwitcher = true;
        }
      })
    } else {
      PhoneFrame({
        place: $place,
        folderPath: $folderPath,
        selectedTag: $selectedTag,
        columns: Breakpoints.gridColumns(this.breakpoint),
        onOpenSettings: () => {
          this.showSettings = true;
        },
        onOpenItem: (item: LibraryItem) => this.openItem(item, -1),
        onOpenHit: (path: string, line: number) => this.openPath(path, line),
        onQuickSwitch: () => {
          this.showSwitcher = true;
        }
      })
    }
  }

  private openSync(): void {
    this.syncPage = 'main';
    this.showSync = true;
  }

  /** A joined, recovered or (M8) switched library replaced the old one: start over at its root. */
  libraryReplaced(): void {
    this.noteHistory = [];
    this.openNote = '';
    this.openNotebook = '';
    this.folderPath = '';
    this.selectedTag = '';
    this.place = 'allNotes';
    this.showSync = false;
    this.showBackup = false;
    this.showEncryption = false;
    this.showLocation = false;
    this.showSettings = false;
    this.scheduleReindex();
  }

  /** A screen asked for a sheet for encrypted notes; a newer request replaces an open one. */
  onEncryptionSheet(): void {
    this.encMode = EncryptionCenter.sheetMode;
    this.encPurpose = EncryptionCenter.sheetPurpose;
    this.encRequest = EncryptionCenter.sheetRequest;
    this.encSheet = true;
  }

  private encryptionSheetDone(ok: boolean): void {
    const request = this.encRequest;
    this.encSheet = false;
    // The asking screen may ask for the next sheet at once (unlock, then a new code).
    EncryptionCenter.finish(request, ok);
  }

  /**
   * The library locked (auto-lock, Lock now, or another device): an open encrypted note or
   * notebook closes back to the library, and notes to go back to that are encrypted are forgotten.
   */
  onEncryptionLocked(): void {
    const api = LibraryApi.of(getContext(this));
    const encrypted = (path: string): boolean => {
      const item = path.length > 0 ? api.find(path) : undefined;
      return item !== undefined && item.encrypted === true;
    };
    this.noteHistory = this.noteHistory.filter((p: string) => !encrypted(p));
    let closed = false;
    if (this.openNote.length > 0 && encrypted(this.openNote)) {
      this.openNoteLine = -1;
      this.openNote = '';
      closed = true;
    }
    if (this.openNotebook.length > 0 && encrypted(this.openNotebookPath)) {
      this.openNotebook = '';
      this.openNotebookPage = '';
      closed = true;
    }
    if (closed) {
      this.toast($r('app.string.enc_locked_toast'));
    }
  }

  /** Opening an encrypted note or notebook while locked shows the unlock screen first, then opens it. */
  private unlockFirst(item: LibraryItem, open: () => void): boolean {
    if (!EncryptionCenter.needsUnlock(item)) {
      return false;
    }
    EncryptionCenter.ask('unlock', 'encrypt', open);
    return true;
  }

  /** "Continue where you left off": the item and page another device had open (SYN-11). */
  private continueFrom(h: Handoff): void {
    const item = LibraryApi.of(getContext(this)).find(h.path);
    if (item === undefined) {
      this.toast($r('app.string.handoff_missing'));
      return;
    }
    const page = h.pageId;
    this.showSync = false;
    this.showBackup = false;
    this.showEncryption = false;
    this.showLocation = false;
    this.showSettings = false;
    this.openItem(item, -1, page === undefined || page === null ? '' : page);
  }

  /** Folders open in the library; notebooks and notes open their editor. */
  private openItem(item: LibraryItem, line: number, pageId: string = ''): void {
    const api = LibraryApi.of(getContext(this));
    if (!isDocPath(item.path)) {
      this.openDocument = '';
    }
    if (knowledgeKindOf(item.path).length > 0 && item.kind !== 'folder') {
      this.openNote = '';
      this.openNotebook = '';
      this.openKnowledge = item.path;
      return;
    }
    if (item.kind === 'folder') {
      this.openKnowledge = '';
    }
    switch (item.kind) {
      case 'folder':
        this.openNote = '';
        this.place = 'allNotes';
        this.folderPath = item.path;
        break;
      case 'notebook': {
        const id = item.notebookId;
        if (id === undefined || id === null || id.length === 0) {
          this.toast($r('app.string.notebook_open_failed'));
          return;
        }
        if (this.unlockFirst(item, () => this.openItem(item, line, pageId))) {
          return;
        }
        api.markOpened(item.path);
        this.openNote = '';
        this.openNotebookPath = item.path;
        this.openNotebookPage = pageId;
        this.openNotebook = id;
        break;
      }
      case 'note':
        if (this.unlockFirst(item, () => this.openItem(item, line, pageId))) {
          return;
        }
        this.noteHistory = [];
        this.openNoteLine = line;
        this.openNote = item.path;
        break;
      default:
        if (isDocPath(item.path)) {
          this.openNote = '';
          this.openDocumentPage = line >= 0 ? line : -1;
          this.openDocument = item.path;
          break;
        }
        this.toast($r('app.string.cannot_open_file'));
    }
  }

  private openPath(path: string, line: number): void {
    const item = LibraryApi.of(getContext(this)).find(path);
    if (item === undefined) {
      this.toast($r('app.string.toast_failed'));
      return;
    }
    this.openItem(item, line);
  }

  /** A link on a notebook page to another notebook, a page in it, a note or a document (PAG-12). */
  private openLinked(path: string, pageId: string): void {
    const item = LibraryApi.of(getContext(this)).find(path);
    if (item === undefined) {
      this.toast($r('app.string.toast_failed'));
      return;
    }
    // The open notebook closes first, so the next editor starts fresh.
    this.openNotebook = '';
    this.openNotebookPage = '';
    setTimeout(() => this.openItem(item, -1, pageId), 0);
  }

  /** A link from one note to another: Back returns to the first note. */
  private followToNote(path: string, line: number): void {
    const item = LibraryApi.of(getContext(this)).find(path);
    if (item === undefined) {
      return;
    }
    if (item.kind !== 'note') {
      this.openItem(item, line);
      return;
    }
    if (this.unlockFirst(item, () => this.followToNote(path, line))) {
      return;
    }
    if (this.openNote.length > 0 && this.openNote !== path) {
      this.noteHistory.push(this.openNote);
    }
    this.openNoteLine = line;
    this.openNote = path;
  }

  private closeNote(): void {
    const previous = this.noteHistory.pop();
    this.openNoteLine = -1;
    this.openNote = previous ?? '';
  }

  private createAndOpenNote(title: string): void {
    try {
      // A folder with a default template starts its notes from it (MD-11 step 7).
      const item = Knowledge.of(getContext(this)).createNoteWithFolderDefault(this.folderPath, title,
        langOf(AppSettings.languageTag())) ?? LibraryApi.of(getContext(this)).createNote(this.folderPath, title);
      bumpLibrary();
      this.openItem(item, -1);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'createNote failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  /** On start and on return to the app: catch up with files changed by other apps (ORG-01). */
  private scheduleReindex(): void {
    setTimeout(() => {
      const status = refreshIndex(appLibrary(getContext(this)));
      hilog.info(0x0000, 'Inkstead', 'index: %{public}d of %{public}d', status.indexed, status.total);
      bumpLibrary();
    }, REINDEX_DELAY_MS);
  }

  /** On start and on return to the app: a daily or weekly backup that is due runs (SYN-19). */
  private scheduleBackup(): void {
    setTimeout(() => BackupCenter.runIfDue(getContext(this)), BACKUP_DELAY_MS);
  }

  private toast(message: ResourceStr): void {
    try {
      promptAction.showToast({ message: message, duration: 2000 });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'toast failed');
    }
  }
}
