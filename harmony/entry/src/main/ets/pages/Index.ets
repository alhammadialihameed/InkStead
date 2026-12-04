// SPDX-License-Identifier: GPL-3.0-or-later

import { HandwritingEdits } from '../common/HandwritingEdits';
import { common } from '@kit.AbilityKit';
import { coveredScreenLevel, settingsCovered } from '../common/A11yRules';
import { componentSnapshot, LengthMetrics, promptAction } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Handoff, LibraryItem, Workspace, WorkspaceTab } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { DisplaySettings } from '../common/DisplaySettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { phoneNotesBack } from '../common/Destinations';
import { DeviceSettings } from '../common/DeviceSettings';
import { FirstRunEnd, FirstRunView } from '../components/FirstRunView';
import { SyncPick } from '../sync/SyncChoice';
import { LibraryOverlays } from '../components/LibraryView';
import { PhoneFrame } from '../components/PhoneFrame';
import { ReadingFont } from '../design/ReadingFont';
import { QuickSwitcher } from '../components/SearchView';
import { SettingsView } from '../components/SettingsView';
import { TabletFrame } from '../components/TabletFrame';
import {
  appLibrary, errorText, libraryOpenFailed, openTabletLibraryForNow, refreshIndex,
  reopenAppLibrary, repairRecordings
} from '../core/CoreBridge';
import { InkButton, InkButtonVariant } from 'inkdesign';
import { ClosedScreen, ClosedScreenActions } from '../core/LibraryChoice';
import { ClosedLibraryRecovery } from '../location/ClosedLibraryRecovery';
import { LibraryLocation, NOT_A_FOLDER, PickedFolder } from '../location/LibraryLocation';
import { ViewsKeeper } from '../ai/ViewsKeeper';
import { LibraryApi } from '../core/LibraryApi';
import { ArrivedTaskBar } from '../tasks/ArrivedTask';
import { SyncCenter } from '../core/SyncCenter';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, Motion, Radius, TypeSize } from '../design/Tokens';
import { ScanView } from '../scan/ScanView';
import { recognizedMessage, SavedScan, savedMessage } from '../scan/ScanSave';
import { centreRect, InkMotion, InkOpen, InkRect, InkScreens, InkThemeSwitch } from '../design/Motion';
import { isDocPath } from '../document/DocModel';
import { HandoffBar } from '../sync/HandoffBar';
import { PairingPanel } from '../sync/SyncPanels';
import { SyncSettingsView } from '../sync/SyncSettingsView';
import { BackupCenter } from '../backup/BackupCenter';
import { BackupSettingsView } from '../backup/BackupSettingsView';
import { asTypedCapture, decodeIntent, IntentOutcome, runIntent } from '../capture/IntentRouter';
import { dailyOnLaunch, knowledgeKindOf } from '../knowledge/KnowledgeItemView';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { langOf } from '../knowledge/Dates';
import { SpeechCenter } from '../speech/SpeechCenter';
import { ReminderScheduler } from '../tasks/ReminderScheduler';
import { PendingQuestionsCenter } from '../ai/PendingQuestionsDisk';
import { EncryptionCenter, EncryptionPurpose, EncryptionSheetMode } from '../encryption/EncryptionCenter';
import { EncryptionSheet } from '../encryption/EncryptionSheet';
import { EncryptionSettingsView } from '../encryption/EncryptionSettingsView';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { AppLockScreen, AppLockSettingsView } from '../encryption/AppLockView';
import { backWhileLocked, LockedBack, lockedIntent } from '../encryption/AppLockModel';
import { WaitingIntents } from '../encryption/WaitingIntents';
import { MarkdownEditor } from '../markdown/MarkdownEditor';
import { LocationSettingsView } from '../location/LocationSettingsView';
import { CollabCenter } from '../collab/CollabCenter';
import { ShareSheet } from '../collab/ShareSheet';
import {
  activateTab, closeTab, closeTabsWhere, emptyWorkspace, openBeside, openTab, renameTab, tabIndex, withoutPages
} from '../workspace/WorkspaceModel';
import { startupPlan } from '../common/SettingsChoices';
import { loadWorkspace, saveWorkspace } from '../workspace/WorkspaceStore';
import { OpenHint, TabsPill, WorkspaceView } from '../workspace/WorkspaceView';
import { WindowCenter } from '../workspace/WindowCenter';
import { FocusMode } from '../study/FocusMode';
import { StudyTimer } from '../study/StudyTimer';
import { LeaveFocusButton, StudyTimerOverlay } from '../study/StudyTimerViews';
import { ComfortTintLayer, inkDialog, inkSheet, inkToast } from '../design/SheetStyle';
import { CrashCenter } from '../crash/CrashCenter';
import { CRASH_PROMPT_KEY, SafeMode } from '../crash/CrashModel';
import { CrashPromptPanel } from '../crash/CrashViews';
import { HandwritingQueue } from '../search/HandwritingQueue';
import { openNotebookPaths } from '../search/HandwritingQueueRules';
import { launchSection, StartupGate } from '../perf/StartupGate';

/** How long after start or return to the app the index is brought up to date. */
const REINDEX_DELAY_MS = 600;
/** A scheduled backup waits a little longer, so it does not slow down the start. */
const BACKUP_DELAY_MS = 3000;

/**
 * The app frame: sidebar on tablets, tabs on phones, chosen by the width breakpoint. Opening a
 * notebook, a note, a document or a knowledge file opens it as a tab in the workspace that covers
 * the frame (M9); Back closes the tab in front, and the Library button shows the frame again with
 * the tabs kept. Ctrl+O opens the quick switcher anywhere.
 */
/** How long a second back swipe in a notebook or reader goes back (P7), and the toast shows. */
const SECOND_BACK_SWIPE_MS: number = 2000;

/** The main window's own storage (EntryAbility): its breakpoint. */
const windowStorage: LocalStorage = LocalStorage.getShared();

@Entry(windowStorage)
@Component
struct Index {
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** M9: the eye comfort overlay, '#AARRGGBB'. */
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp('inkstead.languageEpoch') languageEpoch: number = 0;
  @StorageProp('inkstead.foregroundAt') @Watch('onForeground') foregroundAt: number = 0;
  @State showSettings: boolean = false;
  /** STUB-1: the library couldn't be opened, so only that message shows, with Try again. */
  @State libraryClosed: boolean = false;
  private libraryRecovery: ClosedLibraryRecovery = new ClosedLibraryRecovery();
  /** The page open inside Settings: '', 'pen', 'notes' or 'audio'. */
  @State settingsPage: string = '';
  /** UI-15: the first run, until it is finished or skipped; Settings › General shows it again. */
  @State showFirstRun: boolean = !DeviceSettings.onboardingCompleted();
  @State showSync: boolean = false;
  /** 'main', 'join', 'recover', 'libraries' or 'joinLink' inside Sync and devices. */
  @State syncPage: string = 'main';
  /** Flow 7: the way picked on the first run's "Choose how to sync" ('' when none). */
  @State syncPickMethod: string = '';
  @State syncPickProvider: string = '';
  /** M8: the share sheet of the open library (CollabCenter.openShareSheet). */
  @State shareSheet: boolean = false;
  @StorageProp('inkstead.shareSheet') @Watch('onShareSheet') shareSheetRequest: number = 0;
  /** Flow 5: "Open settings" from the transcript or a voice note waiting for a speech model. */
  @StorageProp('inkstead.openSettings') @Watch('onOpenSettingsRequest') openSettingsRequest: number = 0;
  /** More › Open side by side (flow 2 `e2-narrow`): "<path>|<time>" of the notebook to open beside. */
  @StorageProp('inkstead.openBeside') @Watch('onOpenBesideRequest') openBesideRequest: string = '';
  private besideFrom: string = '';
  @StorageProp('inkstead.librarySwitched') @Watch('libraryReplaced') librarySwitched: number = 0;
  /** Settings › Backup (M8), and 'main' or 'restore' inside it. */
  @State showBackup: boolean = false;
  @State backupPage: string = 'main';
  /** Settings › Encrypted notes (M8, SYN-23). */
  @State showEncryption: boolean = false;
  /** M9: Settings › App lock. */
  @State showAppLock: boolean = false;
  /** M9: the app lock's screen covers everything. */
  @State appLocked: boolean = false;
  /** M9: the quick note shown alone over the lock screen ("Quick capture while locked"), or ''. */
  @State lockedCapture: string = '';
  /** M9: an intent that came while locked and waits for the unlock. */
  /** M9: the lock the quick note was made under; a later lock takes it away. */
  private captureLock: number = -1;
  @StorageProp('inkstead.appLockState') @Watch('onAppLockState') appLockState: number = 0;
  /** Settings › Library location (M8, a library in a cloud folder). */
  @State showLocation: boolean = false;
  /** Flow 4 P5: a reader's Look up › Search my notes: Search opens with the words. */
  @StorageProp('inkstead.searchFor') @Watch('onSearchFor') searchFor: string = '';
  /** Flow 1 `folder-lost`: the library's Grant access again opens the library's place. */
  @StorageProp('inkstead.openLocation') @Watch('onOpenLocation') openLocationTick: number = 0;
  /** The sheet for encrypted notes that a screen asked for (EncryptionCenter.ask). */
  @State encSheet: boolean = false;
  @State encMode: EncryptionSheetMode = 'setup';
  @State encPurpose: EncryptionPurpose = 'settings';
  @State encRequest: number = 0;
  @StorageProp('inkstead.encryptionSheet') @Watch('onEncryptionSheet') encryptionSheet: number = 0;
  @StorageProp('inkstead.encryptionLocked') @Watch('onEncryptionLocked') encryptionLocked: number = 0;
  @State showSwitcher: boolean = false;
  // Flow 10: a scan over the app, started by New › Scan in the library.
  @StorageProp('inkstead.scanRequest') @Watch('onScanRequest') scanRequest: number = 0;
  @State scanOpen: boolean = false;
  @State scanFolder: string = '';
  /** M9: this device's tabs, as the core last kept them, and whether they cover the library. */
  @State workspace: Workspace = emptyWorkspace();
  @State @Watch('onWorkspaceShown') showWorkspace: boolean = false;
  // Open notebook (design/motion.md): the overlay while a tile grows into the page or back.
  @State openActive: boolean = false;
  @State openPicture: image.PixelMap | undefined = undefined;
  @State openFrame: InkRect = new InkRect(0, 0, 0, 0);
  @State openFade: number = 1;
  @State openRadius: number = 0;
  // Theme switch (design/motion.md): the app in the old theme, fading out.
  @StorageLink('inkstead.themeSwitch') @Watch('onThemeSwitch') themeSwitch: number = 0;
  @State themeCover: image.PixelMap | undefined = undefined;
  @State themeFade: number = 1;
  private openRun: number = 0;
  private rootWidth: number = 0;
  private rootHeight: number = 0;
  private docsShown: boolean = false;
  private docsFront: string = '';
  @State openHint: OpenHint = new OpenHint('', -1, '', 0);
  @State place: string = 'allNotes';
  @State folderPath: string = '';
  @State selectedTag: string = '';
  @StorageProp('inkstead.syncVersion') @Watch('checkPairing') syncVersion: number = 0;
  /** M9: last run's crash, asked about once (PLT-14). */
  @StorageProp('inkstead.crashPrompt') @Watch('onCrashPrompt') crashPrompt: number = 0;
  @State crashSheet: boolean = false;
  /** A device asks to be added while Add a device is closed (own cloud, SYN-29). */
  @State askPairing: boolean = false;
  /** M6: quick capture, a shortcut or a reminder button, set by the ability (capture/IntentRouter). */
  @StorageLink('inkstead.intent') @Watch('onIntent') intent: string = '';

  aboutToAppear(): void {
    launchSection('launch: page setup', () => this.setUp());
    // #258: loading the AI models waits until the library is on screen.
    StartupGate.openAfterFirstFrame(this.getUIContext());
  }

  private setUp(): void {
    ReadingFont.register(this.getUIContext());
    // STUB-1: a library that couldn't be opened shows only that; nothing else starts, and nothing is saved anywhere.
    appLibrary(getContext(this));
    if (libraryOpenFailed()) {
      this.libraryClosed = true;
      return;
    }
    SyncCenter.start(getContext(this));
    // AUD-23: "Keep views up to date" follows the app's library.
    ViewsKeeper.attach(appLibrary(getContext(this)));
    EncryptionCenter.start(getContext(this));
    this.appLocked = AppLockCenter.isLocked();
    this.scheduleReindex();
    this.scheduleBackup();
    // M7: the study timer and focus mode; focus mode a crash left behind ends here.
    const ability = getContext(this) as common.UIAbilityContext;
    StudyTimer.onFocusRequest = (on: boolean) => FocusMode.request(on);
    FocusMode.attach(ability);
    StudyTimer.attach(ability);
    ReminderScheduler.sync(ability);
    // AUD-01: a recording interrupted by a crash is repaired at launch.
    if (repairRecordings(appLibrary(getContext(this))) > 0) {
      this.toast($r('app.string.audio_repaired'));
    }
    // AUD-07: the same for voice notes; then the transcription queue starts.
    if (SpeechCenter.repair(getContext(this), appLibrary(getContext(this))) > 0) {
      this.toast($r('app.string.voice_repaired'));
    }
    // AUD-25: questions asked during a recording whose transcript was made while the app was away.
    const launchContext = getContext(this);
    StartupGate.later('launch: recording questions', () => {
      PendingQuestionsCenter.catchUp(launchContext, appLibrary(launchContext));
    });
    // M9: the tabs come back, on the tab that was in front; not in safe mode (PLT-14).
    if (!SafeMode.active) {
      // Flow 8: Open at startup and Resume where you left off.
      const plan = startupPlan(AppSettings.startup(), AppSettings.resume());
      const saved = loadWorkspace(appLibrary(getContext(this)));
      this.workspace = plan.keepPages ? saved : withoutPages(saved);
      this.showWorkspace = plan.showTabs && this.workspace.tabs.length > 0;
      // M9: the other windows that were open last time come back with their tabs.
      WindowCenter.restore(ability, appLibrary(getContext(this)));
    }
    this.onCrashPrompt();
    // M9: offered once on a device the core recognises as e-ink (such as a MatePad Paper).
    if (DisplaySettings.shouldOfferEink()) {
      this.offerEink();
    }
    if (this.intent.length > 0) {
      this.onIntent();
    } else if (!AppLockCenter.isLocked() && WaitingIntents.has(getContext(this))) {
      // Requests that waited for the unlock before the app ended (the lock is off now): their turn.
      this.intent = WaitingIntents.take(getContext(this));
    } else if (!SafeMode.active && AppSettings.startup() === 'newNote') {
      this.createAndOpenNote(this.untitledNote());
    } else {
      const daily = dailyOnLaunch(getContext(this));
      if (daily !== undefined) {
        this.openItem(daily, -1);
      }
    }
  }

  /** STUB-1: the library couldn't be opened. Nothing else shows, and Try again opens it again. */
  @Builder
  closedLibrary() {
    Column({ space: Spacing.s4 }) {
      Text($r('app.string.library_closed_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(inkColors(this.colorMode).onSurface)
        .textAlign(TextAlign.Center)
      Text(DeviceSettings.libraryInCloudFolder() ? $r('app.string.library_closed_folder_text') :
        $r('app.string.library_closed_text'))
        .fontSize(TypeSize.body)
        .fontColor(inkColors(this.colorMode).onSurfaceMuted)
        .textAlign(TextAlign.Center)
      InkButton({
        label: $r('app.string.library_try_again'),
        variant: InkButtonVariant.PRIMARY,
        controlId: 'libraryTryAgain',
        onTap: () => this.tryLibraryAgain()
      })
      // STUB-2: a picked cloud folder that can't be opened. The tablet's library opens only on this tap.
      if (DeviceSettings.libraryInCloudFolder()) {
        InkButton({
          label: $r('app.string.library_choose_folder_again'),
          variant: InkButtonVariant.SECONDARY,
          controlId: 'libraryChooseFolderAgain',
          onTap: () => this.chooseLibraryFolderAgain()
        })
        InkButton({
          label: $r('app.string.library_use_tablet'),
          variant: InkButtonVariant.QUIET,
          controlId: 'libraryUseTablet',
          onTap: () => this.useTabletLibrary()
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.s6)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(inkColors(this.colorMode).surface)
    .id('libraryClosed')
  }

  /** What the closed screen's buttons do (STUB-2); nothing runs until one is tapped. */
  private closedScreen(): ClosedScreen {
    const context = getContext(this);
    const actions: ClosedScreenActions = {
      tryAgain: (): boolean => {
        reopenAppLibrary(context);
        return !libraryOpenFailed();
      },
      chooseFolder: async (): Promise<boolean> => {
        const folder: PickedFolder | undefined =
          await LibraryLocation.pick(context as common.UIAbilityContext);
        if (folder === undefined) {
          return false;
        }
        await LibraryLocation.open(context, folder, null);
        return !libraryOpenFailed();
      },
      useTablet: (): boolean => {
        openTabletLibraryForNow(context);
        return !libraryOpenFailed();
      }
    };
    return new ClosedScreen(DeviceSettings.libraryInCloudFolder(), actions);
  }

  private tryLibraryAgain(): void {
    const activate = DeviceSettings.libraryInCloudFolder() ? (): Promise<void> => LibraryLocation.activatePickedFolder()
      : undefined;
    this.libraryRecovery.retry(activate, () => {
      if (!this.closedScreen().tapTryAgain()) {
        this.toast($r('app.string.library_still_closed'));
        return;
      }
      this.libraryOpened();
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'library retry failed: %{public}s', errorText(e));
      this.toast($r('app.string.library_still_closed'));
    });
  }

  private chooseLibraryFolderAgain(): void {
    this.libraryRecovery.run(async (): Promise<void> => {
      if (await this.closedScreen().tapChooseFolder()) {
        this.libraryOpened();
      }
    }).catch((e: Error) => {
      const reason = errorText(e);
      this.toast(reason === NOT_A_FOLDER ? $r('app.string.loc_not_a_folder') :
        $r('app.string.library_not_switched', reason));
    });
  }

  private useTabletLibrary(): void {
    this.libraryRecovery.run(() => {
      if (this.closedScreen().tapUseTablet()) {
        this.libraryOpened();
        // The folder's library isn't open; Settings › Library location says so too.
        this.toast($r('app.string.library_tablet_open'));
      }
    }).catch((e: Error) => {
      this.toast($r('app.string.library_not_switched', errorText(e)));
    });
  }

  /** The library is open after the closed screen: the app starts as it would have. */
  private libraryOpened(): void {
    this.libraryClosed = false;
    this.setUp();
  }

  private offerEink(): void {
    const ink = inkColors(this.colorMode);
    promptAction.showDialog(inkDialog({
      title: $r('app.string.eink_offer_title'),
      message: $r('app.string.eink_offer_body'),
      buttons: [
        { text: $r('app.string.eink_offer_not_now'), color: ink.onSurface },
        { text: $r('app.string.eink_offer_on'), color: ink.accent }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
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
    if (raw.length === 0 || this.libraryClosed) {
      // STUB-1: it waits until the library opens (Try again runs it then).
      return;
    }
    this.intent = '';
    // M9: while the app lock is up a capture shows only its new typed note, or waits (UI-26).
    AppLockCenter.lockIfDue();
    switch (lockedIntent(AppLockCenter.isLocked(), AppLockCenter.capturesWhileLocked(), decodeIntent(raw).kind)) {
      case 'wait':
        // Kept on disk, in turn: a second request or the system ending the app loses none (#546).
        WaitingIntents.add(getContext(this), raw);
        return;
      case 'capture': {
        const captured: IntentOutcome = runIntent(getContext(this) as common.UIAbilityContext, asTypedCapture(raw));
        if (captured.item !== undefined) {
          AppLockCenter.cancelCheck();
          this.captureLock = AppLockCenter.lockGeneration();
          this.lockedCapture = captured.item.path;
          this.appLocked = true;
        }
        return;
      }
      default:
        break;
    }
    const out: IntentOutcome = runIntent(getContext(this) as common.UIAbilityContext, raw);
    this.handOnWaiting();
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
      this.openItem(out.item, out.line, out.pageId);
    } else {
      this.place = out.place;
    }
  }

  /** The library comes to the front; the tabs stay. */
  private closeEditors(): void {
    this.showWorkspace = false;
  }

  onForeground(): void {
    // M9: the time may have passed an edge of the eye comfort schedule.
    DisplaySettings.refreshTint();
    if (this.libraryClosed) {
      return;
    }
    this.scheduleReindex();
    this.scheduleBackup();
    // A phase may have ended while the app was away, or another device changed the timer.
    StudyTimer.refresh();
  }

  checkPairing(): void {
    if (!this.askPairing && !SyncCenter.addDeviceOpen && SyncCenter.pairingRequest() !== undefined) {
      this.askPairing = true;
    }
  }

  onBackPress(): boolean {
    // The app lock (UI-26): Back never acts on the app under it (closing tabs, leaving focus mode).
    const locked: LockedBack = backWhileLocked(this.appLocked, this.lockedCapture.length > 0);
    if (locked === 'closeCapture') {
      this.lockedCapture = '';
      return true;
    }
    if (locked === 'leave') {
      return false;
    }
    // Back leaves focus mode first, wherever it was started.
    if (FocusMode.active()) {
      FocusMode.request(false);
      return true;
    }
    if (this.showSwitcher) {
      this.showSwitcher = false;
      return true;
    }
    if (this.editorShown()) {
      // P7 (HarmonyOS Design, Touchscreen gestures: immersive screens): in a notebook or a
      // reader, ink near the edge must not go back by accident, so the first side swipe only says
      // how to go back and a second one within two seconds does. The back arrow goes back at once.
      const front = this.workspace.tabs[this.workspace.active];
      const immersive = front !== undefined && (front.path.endsWith('.ink') || isDocPath(front.path));
      const now = Date.now();
      if (immersive && now - this.backSwipeAt > SECOND_BACK_SWIPE_MS) {
        this.backSwipeAt = now;
        inkToast({ message: $r('app.string.back_swipe_again'), duration: SECOND_BACK_SWIPE_MS });
        return true;
      }
      this.backSwipeAt = 0;
      this.changeWorkspace(closeTab(this.workspace, this.workspace.active));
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
    // Settings › App lock sits over Settings: Back closes it, not the Settings page under it.
    if (this.showAppLock) {
      this.showAppLock = false;
      return true;
    }
    if (this.showSettings) {
      if (this.settingsPage.length > 0) {
        this.settingsPage = '';
      } else {
        this.showSettings = false;
      }
      return true;
    }
    // A sheet, picker or prompt over the library closes before the folder under it moves.
    if (LibraryOverlays.closeTop()) {
      return true;
    }
    if (this.place === 'tags' && this.selectedTag.length > 0) {
      this.selectedTag = '';
      return true;
    }
    if (!Breakpoints.libraryHasSidebar(this.breakpoint)) {
      // Phone (flow 1 `library-phone`): back to the Notes home, through the folders' parents.
      const back = phoneNotesBack(this.place, this.folderPath);
      if (back === undefined) {
        return false;
      }
      this.place = back[0];
      this.folderPath = back[1];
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
      if (this.libraryClosed) {
        this.closedLibrary()
      } else if (this.languageEpoch % 2 === 0) {
        this.content()
      } else {
        this.content()
      }

      // Flow 9, Notify A4: the bar over the task a reminder opened.
      Column() {
        ArrivedTaskBar({
          onTasks: () => {
            this.closeEditors();
            this.place = 'tasks';
          }
        })
      }
      .width('100%')
      .padding({ left: Spacing.s3, right: Spacing.s3, top: 72 })
      .alignItems(HorizontalAlign.Center)
      .hitTestBehavior(HitTestMode.Transparent)
      .position({ x: 0, y: 0 })

      if (!this.editorShown()) {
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

      // M9: "N tabs" brings the workspace back.
      if (!this.editorShown() && this.workspace.tabs.length > 0 && this.libraryShown()) {
        TabsPill({
          count: this.workspace.tabs.length,
          onOpen: () => {
            this.showWorkspace = true;
          }
        })
          .position({
            bottom: LengthMetrics.vp(Breakpoints.usesSidebar(this.breakpoint) ? Spacing.s6 : Spacing.s12 + Spacing.s6),
            end: LengthMetrics.vp(Spacing.s4)
          })
      }

      // One sheet per component: the share sheet has its own carrier.
      Column()
        .width(1)
        .height(1)
        .hitTestBehavior(HitTestMode.None)
        .position({ x: 0, y: 0 })
        .bindSheet($$this.shareSheet, this.shareSheetContent(), inkSheet({
          height: SheetSize.LARGE,
          dragBar: true,
          onDisappear: () => {
            this.shareSheet = false;
          }
        }))

      StudyTimerOverlay()
      LeaveFocusButton()

      if (!this.libraryClosed && this.showSwitcher) {
        QuickSwitcher({
          onOpenItem: (item: LibraryItem) => {
            this.showSwitcher = false;
            const from = this.besideFrom;
            this.besideFrom = '';
            if (from.length === 0 || !this.openBesideItem(from, item)) {
              this.openItem(item, -1);
            }
          },
          onCreateNote: (title: string) => {
            this.showSwitcher = false;
            this.createAndOpenNote(title);
          },
          onClose: () => {
            this.showSwitcher = false;
            this.besideFrom = '';
          }
        })
      }

      if (this.scanOpen) {
        ScanView({
          folder: this.scanFolder,
          onSaved: (saved: SavedScan, folder: string) => this.scanSaved(saved, folder),
          onClose: () => {
            this.scanOpen = false;
          }
        })
      }

      if (this.openActive) {
        this.openOverlay()
      }
      if (this.themeCover !== undefined) {
        Image(this.themeCover)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
          .opacity(this.themeFade)
          .hitTestBehavior(HitTestMode.None)
      }

      // M9: the eye comfort tint over the app; every touch goes through to what is below.
      ComfortTintLayer()
        .id('eyeComfortTint')
    }
    .width('100%')
    .height('100%')
    .id('inkRoot')
    .onAreaChange((_old: Area, area: Area) => {
      this.rootWidth = Number(area.width);
      this.rootHeight = Number(area.height);
    })
    // The first touch ends the open notebook transition, so the pen writes on the page it sees.
    .onTouch((event: TouchEvent) => {
      // The handwriting queue waits while the screen is touched (scrolling, zooming).
      HandwritingEdits.touched();
      if (this.openActive && event.type === TouchType.Down) {
        this.endOpen();
      }
    })
    .direction(this.layoutRtl ? Direction.Rtl : Direction.Ltr)
    .backgroundColor(inkColors(this.colorMode).surface)
    .keyboardShortcut('o', [ModifierKey.CTRL], () => {
      if (!this.libraryClosed) {
        this.showSwitcher = true;
      }
    })
    .bindSheet($$this.encSheet, this.encryptionSheetContent(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.encSheet = false;
        EncryptionCenter.finish(this.encRequest, false);
      }
    }))
    .bindSheet($$this.askPairing, this.pairingSheet(), inkSheet({
      height: SheetSize.LARGE,
      dragBar: true,
      onDisappear: () => {
        this.askPairing = false;
      }
    }))
    .bindSheet($$this.crashSheet, this.crashSheetContent(), inkSheet({
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.crashSheet = false;
        CrashCenter.closePrompt();
      }
    }))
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

      // M9: the app lock over everything; touches and pen strokes stop here (UI-26). A quick
      // capture while locked shows only its note's editor; Back goes to the lock screen.
      if (this.appLocked) {
        if (this.lockedCapture.length > 0) {
          this.lockedCaptureEditor()
        } else {
          AppLockScreen()
        }
      }
    }
    .width('100%')
    .height('100%')
  }

  onAppLockState(): void {
    this.appLocked = AppLockCenter.isLocked();
    if (this.appLocked) {
      // Sheets sit above the page; none stays open over the lock. A quick note shown while
      // locked goes too, as on iPad.
      this.shareSheet = false;
      this.showSwitcher = false;
      if (AppLockCenter.lockGeneration() !== this.captureLock) {
        this.lockedCapture = '';
      }
    } else {
      this.lockedCapture = '';
      // A capture, link or reminder that came while locked opens now; the next one when it is handled.
      this.handOnWaiting();
    }
  }

  /** Hands the next request that waited for the unlock to onIntent, once the one before it has run. */
  private handOnWaiting(): void {
    setTimeout(() => {
      if (this.intent.length > 0 || AppLockCenter.isLocked()) {
        return;
      }
      const next = WaitingIntents.take(getContext(this));
      if (next.length > 0) {
        this.intent = next;
      }
    }, 0);
  }

  /** The quick note of a capture while locked: its editor alone, no tabs and no library. */
  @Builder
  lockedCaptureEditor() {
    Column() {
      MarkdownEditor({
        notePath: this.lockedCapture,
        onClose: () => {
          this.lockedCapture = '';
        },
        onRenamed: (path: string) => {
          this.lockedCapture = path;
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(inkColors(this.colorMode).surface)
    .hitTestBehavior(HitTestMode.Block)
    .id('appLockCapture')
  }

  onOpenSettingsRequest(): void {
    if (this.openSettingsRequest > 0) {
      this.settingsPage = '';
      this.showSettings = true;
    }
  }

  onOpenBesideRequest(): void {
    const bar = this.openBesideRequest.lastIndexOf('|');
    if (bar <= 0) {
      return;
    }
    this.besideFrom = this.openBesideRequest.substring(0, bar);
    this.showSwitcher = true;
  }

  /** Opens [item] beside the tab of [from], which stays where it is (flow 4, Side by side). */
  private openBesideItem(from: string, item: LibraryItem): boolean {
    if (item.encrypted || (item.kind !== 'notebook' && item.kind !== 'note' && item.kind !== 'file')) {
      return false;
    }
    this.openItem(item, -1);
    const at = tabIndex(this.workspace, item.path);
    const home = tabIndex(this.workspace, from);
    if (at < 0 || home < 0 || at === home) {
      return true;
    }
    const w = activateTab(this.workspace, home);
    this.changeWorkspace(openBeside(w, tabIndex(w, item.path)));
    return true;
  }

  onShareSheet(): void {
    this.shareSheet = true;
  }

  @Builder
  crashSheetContent() {
    Column() {
      if (this.crashSheet) {
        CrashPromptPanel({
          onDone: () => {
            this.crashSheet = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  onCrashPrompt(): void {
    if (this.crashPrompt > 0 && !this.crashSheet) {
      this.crashSheet = true;
    }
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
    if (this.showFirstRun) {
      FirstRunView({
        onFinish: (end: FirstRunEnd) => this.finishFirstRun(end),
        onSync: (pick: SyncPick) => {
          this.syncPickMethod = pick.method;
          this.syncPickProvider = pick.provider;
          this.finishFirstRun('sync');
        }
      })
    } else if (this.editorShown()) {
      WorkspaceView({
        workspace: this.workspace,
        hint: this.openHint,
        onChange: (w: Workspace) => this.changeWorkspace(w),
        onShowLibrary: () => {
          this.showWorkspace = false;
        },
        onNewTab: () => {
          this.showSwitcher = true;
        },
        onOpenPath: (path: string, pageId: string, line: number) => this.openLinked(path, pageId, line),
        onOpenTag: (tag: string) => {
          this.showWorkspace = false;
          this.selectedTag = tag;
          this.place = 'tags';
        },
        onOpenStudy: () => {
          this.showWorkspace = false;
          this.place = 'study';
        },
        onRenamed: (from: string, to: string) => this.changeWorkspace(renameTab(this.workspace, from, to)),
        // M9: like Android's "Open in new window", the tab moves to a window of its own.
        onNewWindow: WindowCenter.canOpen() ? (i: number) => this.moveToWindow(i) : undefined
      })
    } else if (this.libraryShown()) {
      Column() {
        this.libraryFrame()
      }
      .width('100%')
      .height('100%')
      .transition(InkScreens.hold())
    }
    // Settings and the screens opened from it or the sidebar slide over the library like a sheet
    // (design/motion.md); the pages of Settings come in from the end over it.
    if (!this.showFirstRun && !this.editorShown()) {
      // The scrim fades in over the library as a full screen slides up, and out as it leaves.
      if (!this.libraryShown()) {
        Column()
          .fullScreen(inkColors(this.colorMode).scrim)
          .transition(InkMotion.fade(Motion.sheet))
      }
      if (this.showSettings) {
        Column() {
          SettingsView({
            page: $settingsPage,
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
            onOpenAppLock: () => {
              this.showAppLock = true;
            },
            onOpenLocation: () => {
              this.showLocation = true;
            },
            onShowWelcome: () => {
              this.showSettings = false;
              this.showFirstRun = true;
            }
          })
        }
        .fullScreen(inkColors(this.colorMode).surface)
        .transition(InkScreens.screen(false))
        // Covered by a screen opened from it, it stays built for the way back but out of the
        // screen reader's reach (as on the iPad, where the hidden library was still reachable).
        .accessibilityLevel(coveredScreenLevel(settingsCovered(this.showSync, this.showEncryption, this.showAppLock,
          this.showLocation, this.showBackup)))
      }
      if (this.showSync) {
        Column() {
          SyncSettingsView({
            page: $syncPage,
            pickMethod: this.syncPickMethod,
            pickProvider: this.syncPickProvider,
            onBack: () => {
              this.showSync = false;
            },
            onLibraryChanged: () => this.libraryReplaced()
          })
        }
        .fullScreen(inkColors(this.colorMode).surface)
        .transition(InkScreens.screen(this.showSettings))
      }
      if (this.showEncryption) {
        Column() {
          EncryptionSettingsView({
            onBack: () => {
              this.showEncryption = false;
            }
          })
        }
        .fullScreen(inkColors(this.colorMode).surface)
        .transition(InkScreens.screen(this.showSettings))
      }
      if (this.showAppLock) {
        Column() {
          AppLockSettingsView({
            onBack: () => {
              this.showAppLock = false;
            }
          })
        }
        .fullScreen(inkColors(this.colorMode).surface)
        .transition(InkScreens.screen(this.showSettings))
      }
      if (this.showLocation) {
        Column() {
          LocationSettingsView({
            onBack: () => {
              this.showLocation = false;
            },
            onLibraryChanged: () => this.libraryReplaced()
          })
        }
        .fullScreen(inkColors(this.colorMode).surface)
        .transition(InkScreens.screen(this.showSettings))
      }
      if (this.showBackup) {
        Column() {
          BackupSettingsView({
            page: $backupPage,
            onBack: () => {
              this.showBackup = false;
            },
            onLibraryChanged: () => this.libraryReplaced()
          })
        }
        .fullScreen(inkColors(this.colorMode).surface)
        .transition(InkScreens.screen(this.showSettings))
      }
    }
  }

  /** The library frame: a sidebar on tablets, tabs on phones. */
  @Builder
  libraryFrame() {
    if (Breakpoints.usesSidebar(this.breakpoint)) {
      TabletFrame({
        place: $place,
        folderPath: $folderPath,
        selectedTag: $selectedTag,
        columns: Breakpoints.gridColumns(this.breakpoint),
        onOpenSettings: () => {
          this.settingsPage = '';
          this.showSettings = true;
        },
        onOpenSync: () => this.openSync(),
        onOpenLibraries: () => {
          this.syncPage = 'libraries';
          this.showSync = true;
        },
        onOpenItem: (item: LibraryItem) => this.openFromTile(item),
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
          this.settingsPage = '';
          this.showSettings = true;
        },
        onOpenItem: (item: LibraryItem) => this.openFromTile(item),
        onOpenHit: (path: string, line: number) => this.openPath(path, line),
        onQuickSwitch: () => {
          this.showSwitcher = true;
        },
        onOpenLibraries: () => {
          this.syncPage = 'libraries';
          this.showSync = true;
        },
        onOpenSync: () => this.openSync()
      })
    }
  }

  onSearchFor(): void {
    if (this.searchFor.length === 0) {
      return;
    }
    this.closeEditors();
    this.folderPath = '';
    this.place = 'search';
  }

  onOpenLocation(): void {
    this.showLocation = true;
  }

  /** The library's first screen: All notes beside the side bar, the Notes home on a phone (flow 1 `library-phone`). */
  private libraryRoot(): string {
    return Breakpoints.libraryHasSidebar(this.breakpoint) ? 'allNotes' : 'notes';
  }

  /** The first run ended: the library opens, with the page the person picked on top. */
  private finishFirstRun(end: FirstRunEnd): void {
    DeviceSettings.setOnboardingCompleted(true);
    this.showFirstRun = false;
    this.place = this.libraryRoot();
    this.folderPath = '';
    if (end === 'folder') {
      this.showLocation = true;
    } else if (end === 'pair') {
      this.syncPage = 'join';
      this.showSync = true;
    } else if (end === 'sync') {
      DeviceSettings.setReadyCard(true);
      this.openSync();
    } else {
      DeviceSettings.setReadyCard(true);
    }
  }

  private openSync(): void {
    this.syncPage = 'main';
    this.showSync = true;
  }

  /** A joined, recovered or (M8) switched library replaced the old one: start over at its root. */
  libraryReplaced(): void {
    // M9: the tabs are the new library's.
    this.workspace = loadWorkspace(appLibrary(getContext(this)));
    this.showWorkspace = false;
    this.folderPath = '';
    this.selectedTag = '';
    this.place = this.libraryRoot();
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
    const libraryLocked = !EncryptionCenter.view().unlocked;
    const encrypted = (path: string): boolean => {
      const item = path.length > 0 ? api.find(path) : undefined;
      if (item === undefined || item.encrypted !== true) {
        return false;
      }
      // M9: while the library stays unlocked, only locked notebooks whose lock came back close.
      return libraryLocked || (item.locked === true && AppLockCenter.access(path) !== 'open');
    };
    // M9: tabs of encrypted items close.
    const before = this.workspace.tabs.length;
    const shown = this.editorShown();
    this.changeWorkspace(closeTabsWhere(this.workspace, encrypted));
    if (shown && this.workspace.tabs.length < before) {
      this.toast($r('app.string.enc_locked_toast'));
    }
  }

  /** Opening an encrypted note or notebook while locked shows the unlock screen first, then opens it. */
  private unlockFirst(item: LibraryItem, open: () => void): boolean {
    // M9: a locked notebook asks for the face, finger or PIN each time (PAG-25).
    if (item.locked === true) {
      const reason = getContext(this).resourceManager.getStringSync($r('app.string.applock_check_open').id);
      return !AppLockCenter.openLocked(item, reason, open);
    }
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

  /** Folders open in the library; everything else opens as a tab (or brings its tab to the front). */
  private openItem(item: LibraryItem, line: number, pageId: string = ''): void {
    const api = LibraryApi.of(getContext(this));
    if (knowledgeKindOf(item.path).length > 0 && item.kind !== 'folder') {
      this.openTabFor(item.path, line, '');
      return;
    }
    switch (item.kind) {
      case 'folder':
        this.showWorkspace = false;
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
        this.openTabFor(item.path, -1, pageId);
        break;
      }
      case 'note':
        if (this.unlockFirst(item, () => this.openItem(item, line, pageId))) {
          return;
        }
        this.openTabFor(item.path, line, '');
        break;
      default:
        if (isDocPath(item.path)) {
          this.openTabFor(item.path, -1, line >= 0 ? String(line) : '');
          break;
        }
        this.toast($r('app.string.cannot_open_file'));
    }
  }

  /**
   * M9: opens a tab and shows the workspace. With a line or a page, the tab's editor starts
   * there, even when the tab was open already.
   */
  private openTabFor(path: string, line: number, page: string): void {
    const known = tabIndex(this.workspace, path) >= 0;
    if (!known || line >= 0 || page.length > 0) {
      this.openHint = new OpenHint(path, line, page, this.openHint.rev + 1);
    }
    this.changeWorkspace(openTab(this.workspace, path, page.length > 0 ? page : null));
    this.showWorkspace = this.workspace.tabs.length > 0;
  }

  /** M9: opens a tab in a new window and closes it here. */
  private moveToWindow(i: number): void {
    const tab = this.workspace.tabs[i];
    if (tab === undefined) {
      return;
    }
    WindowCenter.open(getContext(this) as common.UIAbilityContext, tab.path, tab.page ?? '').then((ok: boolean) => {
      if (ok) {
        this.changeWorkspace(closeTab(this.workspace, i));
      }
    });
  }

  /** M9: every change is saved through the core, and the app keeps what the core returns. */
  private changeWorkspace(next: Workspace): void {
    this.workspace = saveWorkspace(appLibrary(getContext(this)), next);
    HandwritingQueue.shared().setOpen(this.openNotebooks());
    if (this.workspace.tabs.length === 0) {
      this.showWorkspace = false;
    }
    // M9: the task view shows nothing while a locked notebook is open.
    const locked = AppLockCenter.lockedPaths();
    AppLockCenter.setLockedNotebookOpen(this.workspace.tabs.some((t: WorkspaceTab) => locked.indexOf(t.path) >= 0));
  }

  /** The open tabs that are notebooks, the front tab first, for the handwriting queue of search. */
  private openNotebooks(): string[] {
    return openNotebookPaths(this.workspace.tabs.map((t: WorkspaceTab) => t.path), this.workspace.active);
  }

  /** When the first back swipe in a notebook or reader came (P7); 0 when none is waiting. */
  private backSwipeAt: number = 0;

  private editorShown(): boolean {
    return this.showWorkspace && this.workspace.tabs.length > 0;
  }

  /** The library frame is on screen (no settings page covers it). */
  private libraryShown(): boolean {
    return !this.showSync && !this.showEncryption && !this.showAppLock && !this.showLocation && !this.showBackup &&
      !this.showSettings;
  }

  /**
   * Open notebook (design/motion.md): what opens from a library tile grows out of it. A snapshot
   * of the library first, then the item opens under it and a page grows from the tile.
   */
  private openFromTile(item: LibraryItem): void {
    const from = InkOpen.sourceOf(item.path);
    if (from === undefined || item.kind === 'folder' || InkMotion.isOff() || this.editorShown()) {
      this.openItem(item, -1);
      return;
    }
    componentSnapshot.get('inkRoot', (error: Error, picture: image.PixelMap) => {
      if (error || picture === undefined || picture === null) {
        this.openItem(item, -1);
        return;
      }
      this.openItem(item, -1);
      // A locked item asks first: nothing opened yet.
      if (!this.editorShown()) {
        picture.release();
        return;
      }
      this.playOpen(true, from, picture);
    });
  }

  /** Plays the open (or the close) between `tile` and the whole page. */
  private playOpen(opening: boolean, tile: InkRect, picture?: image.PixelMap): void {
    this.endOpen();
    const full = new InkRect(0, 0, this.rootWidth, this.rootHeight);
    const run = ++this.openRun;
    this.openPicture = picture;
    this.openFrame = opening ? tile : full;
    this.openFade = 1;
    this.openActive = true;
    this.openRadius = opening ? Radius.m : 0;
    animateTo({
      duration: Motion.openNotebook.duration,
      curve: InkMotion.curve(Motion.openNotebook),
      onFinish: () => {
        if (run !== this.openRun) {
          return;
        }
        if (!opening) {
          this.endOpen();
          return;
        }
        // The toolbar and the page's template follow once the page has landed.
        animateTo({
          duration: Motion.crossfade.duration,
          curve: InkMotion.curve(Motion.crossfade),
          onFinish: () => {
            if (run === this.openRun) {
              this.endOpen();
            }
          }
        }, () => {
          this.openFade = 0;
        });
      }
    }, () => {
      this.openFrame = opening ? full : tile;
      this.openRadius = opening ? 0 : Radius.m;
    });
    if (!opening) {
      // A closing page fades into its tile over the last 40%.
      animateTo({
        duration: Motion.openNotebook.duration * 0.4,
        delay: Motion.openNotebook.duration * 0.6,
        curve: InkMotion.curve(Motion.crossfade)
      }, () => {
        this.openFade = 0;
      });
    }
  }

  /** Ends the open transition at once, such as when a touch comes. */
  private endOpen(): void {
    if (!this.openActive) {
      return;
    }
    this.openRun++;
    this.openActive = false;
    this.openPicture?.release();
    this.openPicture = undefined;
  }

  onThemeSwitch(): void {
    const cover = InkThemeSwitch.cover;
    if (cover === undefined) {
      return;
    }
    InkThemeSwitch.cover = undefined;
    this.themeCover = cover;
    this.themeFade = 1;
    animateTo({
      duration: Motion.themeSwitch.duration,
      curve: InkMotion.curve(Motion.themeSwitch),
      onFinish: () => {
        if (this.themeCover === cover) {
          this.themeCover = undefined;
          cover.release();
        }
      }
    }, () => {
      this.themeFade = 0;
    });
  }

  /** The open items closed to the library: the page shrinks back into its tile. */
  onWorkspaceShown(): void {
    const shown = this.editorShown();
    if (this.docsShown && !shown && this.docsFront.length > 0 && !InkMotion.isOff() && this.libraryShown()) {
      const full = new InkRect(0, 0, this.rootWidth, this.rootHeight);
      this.playOpen(false, InkOpen.sourceOf(this.docsFront) ?? centreRect(full));
    }
    this.docsShown = shown;
    const front = this.workspace.tabs[this.workspace.active];
    if (shown && front !== undefined) {
      this.docsFront = front.path;
    }
  }

  @Builder
  openOverlay() {
    Stack() {
      if (this.openPicture !== undefined) {
        Image(this.openPicture)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Fill)
      }
      Column()
        .position({ x: this.openFrame.x, y: this.openFrame.y })
        .width(this.openFrame.width)
        .height(this.openFrame.height)
        .borderRadius(this.openRadius)
        .backgroundColor(inkColors(this.colorMode).page)
    }
    .width('100%')
    .height('100%')
    .opacity(this.openFade)
    .hitTestBehavior(HitTestMode.None)
  }

  private openPath(path: string, line: number): void {
    const item = LibraryApi.of(getContext(this)).find(path);
    if (item === undefined) {
      this.toast($r('app.string.toast_failed'));
      return;
    }
    this.openItem(item, line);
  }

  /** A link from an open item to another one, or to a page in a notebook (PAG-12): it opens as a tab. */
  private openLinked(path: string, pageId: string, line: number): void {
    const item = LibraryApi.of(getContext(this)).find(path);
    if (item === undefined) {
      this.toast($r('app.string.toast_failed'));
      return;
    }
    this.openItem(item, line, pageId);
  }

  /** "Untitled" in the app's language, for Open at startup › New note. */
  private untitledNote(): string {
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.untitled_note').id);
    } catch (e) {
      return 'Untitled';
    }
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
      // Flow 5: handwriting is read for search in the background once the library is indexed,
      // the notebooks open in tabs first.
      HandwritingQueue.shared().setOpen(this.openNotebooks());
      HandwritingQueue.shared().start(appLibrary(getContext(this)));
    }, REINDEX_DELAY_MS);
  }

  /** On start and on return to the app: a daily or weekly backup that is due runs (SYN-19). */
  private scheduleBackup(): void {
    setTimeout(() => BackupCenter.runIfDue(getContext(this)), BACKUP_DELAY_MS);
  }

  private onScanRequest(): void {
    if (this.scanRequest > 0) {
      this.scanFolder = AppStorage.get<string>('inkstead.scanFolder') ?? '';
      this.scanOpen = true;
    }
  }

  /**
   * Result A1: what the scan became opens (the PDF, the new notebook, or the note it was attached
   * to) and says where it went. A PDF's reader shows the recognition as it goes; for the others
   * a toast says when it is done.
   */
  private scanSaved(saved: SavedScan, folder: string): void {
    this.scanOpen = false;
    bumpLibrary();
    const context = getContext(this);
    const open = saved.kind === 'note' ? saved.note : saved.item;
    if (open !== undefined) {
      this.openItem(open, -1);
    }
    const message = savedMessage(context, saved, folder);
    if (message.length > 0) {
      this.toast(message);
    }
    saved.recognized?.then((pages: number) => {
      if (pages > 0 && saved.kind !== 'pdf') {
        this.toast(recognizedMessage(context, pages));
      }
    }).catch(() => {
      hilog.warn(0x0000, 'Inkstead', 'scan recognition failed');
    });
  }

  private toast(message: ResourceStr): void {
    try {
      inkToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'toast failed');
    }
  }
}

/** A full screen's frame: the whole page, opaque. */
@Extend(Column)
function fullScreen(background: ResourceColor) {
  .width('100%')
  .height('100%')
  .backgroundColor(background)
}
