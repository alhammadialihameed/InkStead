// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { InkLibrary, LibraryItem, Workspace, WorkspaceTab } from 'libinkstead_ohos.so';
import { QuickSwitcher } from '../components/SearchView';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { AppLockScreen } from '../encryption/AppLockView';
import { StudyTimerOverlay } from '../study/StudyTimerViews';
import { WindowCenter } from '../workspace/WindowCenter';
import { emptyWorkspace, openTab, renameTab, tabIndex } from '../workspace/WorkspaceModel';
import { forgetWindow, loadWindowWorkspace, saveWindowWorkspace } from '../workspace/WorkspaceStore';
import { OpenHint, WorkspaceView } from '../workspace/WorkspaceView';
import { ComfortTintLayer } from '../design/SheetStyle';

const storage: LocalStorage = LocalStorage.getShared();

/**
 * M9: an extra Inkstead window (WindowAbility): tabs of its own over the shared library, side by
 * side and floating as in the main window. The Library button and tags go to the main window;
 * closing the last tab closes the window. The app lock, the eye comfort tint and the study timer
 * cover it like the main window.
 */
@Entry(storage)
@Component
struct WindowPage {
  @LocalStorageProp('windowId') windowId: string = '';
  @LocalStorageProp('windowRequest') @Watch('onRequest') request: string = '';
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @StorageProp('inkstead.appLockState') @Watch('onAppLockState') appLockState: number = 0;
  /** Also when an open notebook is locked, here or on another device. */
  @StorageProp('inkstead.encryptionVersion') @Watch('countLocked') encryptionVersion: number = 0;
  @State workspace: Workspace = emptyWorkspace();
  @State openHint: OpenHint = new OpenHint('', -1, '', 0);
  @State showSwitcher: boolean = false;
  @State appLocked: boolean = false;

  aboutToAppear(): void {
    this.appLocked = AppLockCenter.isLocked();
    this.workspace = loadWindowWorkspace(this.lib(), this.windowId);
    this.countLocked();
    this.onRequest();
    if (this.workspace.tabs.length === 0 && this.request.length === 0) {
      // A window that came back with nothing left to show.
      this.closeWindow();
    }
  }

  private lib(): InkLibrary {
    return appLibrary(getContext(this));
  }

  private ability(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  /** WindowAbility asks for an item: "path|page|n". */
  onRequest(): void {
    const parts = this.request.split('|');
    if (parts.length < 3 || parts[0].length === 0) {
      return;
    }
    this.openTabFor(parts[0], -1, parts[1]);
  }

  onAppLockState(): void {
    this.appLocked = AppLockCenter.isLocked();
    if (this.appLocked) {
      this.showSwitcher = false;
    }
  }

  private openTabFor(path: string, line: number, page: string): void {
    const known = tabIndex(this.workspace, path) >= 0;
    if (!known || line >= 0 || page.length > 0) {
      this.openHint = new OpenHint(path, line, page, this.openHint.rev + 1);
    }
    this.changeWorkspace(openTab(this.workspace, path, page.length > 0 ? page : null));
  }

  private changeWorkspace(next: Workspace): void {
    this.workspace = saveWindowWorkspace(this.lib(), this.windowId, next);
    if (this.workspace.tabs.length === 0) {
      this.closeWindow();
      return;
    }
    this.countLocked();
  }

  /** The task view shows nothing of this window while a tab holds a locked notebook, also one that came back. */
  countLocked(): void {
    const locked = AppLockCenter.lockedPaths();
    AppLockCenter.setLockedNotebookOpen(this.workspace.tabs.some((t: WorkspaceTab) => locked.indexOf(t.path) >= 0),
      this.windowId);
  }

  /** The last tab closed: the window goes, and its tabs with it. */
  private closeWindow(): void {
    AppLockCenter.setLockedNotebookOpen(false, this.windowId);
    forgetWindow(this.lib(), this.windowId);
    this.ability().terminateSelf();
  }

  build() {
    Stack() {
      this.unlocked()

      // The app lock over the page; LockWindow covers the sheets, dialogs and menus too, as in the main window.
      if (this.appLocked) {
        AppLockScreen()
      }
    }
    .width('100%')
    .height('100%')
    .direction(this.layoutRtl ? Direction.Rtl : Direction.Ltr)
    .backgroundColor(inkColors(this.colorMode).surface)
    .keyboardShortcut('o', [ModifierKey.CTRL], () => {
      if (!this.appLocked) {
        this.showSwitcher = true;
      }
    })
  }

  /** The window's tabs. While Inkstead is locked, no key and no screen reader reaches them. */
  @Builder
  unlocked() {
    Stack() {
      if (this.workspace.tabs.length > 0) {
        WorkspaceView({
          workspace: this.workspace,
          hint: this.openHint,
          onChange: (w: Workspace) => this.changeWorkspace(w),
          onShowLibrary: () => WindowCenter.showMain(this.ability()),
          onNewTab: () => {
            this.showSwitcher = true;
          },
          onOpenPath: (path: string, pageId: string, line: number) => this.openTabFor(path, line, pageId),
          onOpenTag: (tag: string) => WindowCenter.showMain(this.ability()),
          onOpenStudy: () => WindowCenter.showMain(this.ability()),
          onRenamed: (from: string, to: string) => this.changeWorkspace(renameTab(this.workspace, from, to))
        })
      }

      StudyTimerOverlay()

      if (this.showSwitcher) {
        QuickSwitcher({
          onOpenItem: (item: LibraryItem) => {
            this.showSwitcher = false;
            if (item.kind !== 'folder') {
              this.openTabFor(item.path, -1, '');
            }
          },
          onCreateNote: (title: string) => {
            this.showSwitcher = false;
            this.openTabFor(this.lib().createNote('', title).path, -1, '');
          },
          onClose: () => {
            this.showSwitcher = false;
          }
        })
      }

      // The eye comfort tint, as in the main window.
      ComfortTintLayer()
    }
    .width('100%')
    .height('100%')
    .enabled(!this.appLocked)
    .accessibilityLevel(this.appLocked ? 'no-hide-descendants' : 'auto')
  }
}
