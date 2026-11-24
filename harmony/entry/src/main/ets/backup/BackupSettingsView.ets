// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupEntry, BackupSchedule, InkLibrary } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { edges, formatDateTime, formatSize } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { appLibrary, errorText } from '../core/CoreBridge';
import { SyncCenter } from '../core/SyncCenter';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { EncryptionCenter } from '../encryption/EncryptionCenter';
import { encryptionErrorKind } from '../encryption/EncryptionModel';
import { ltr } from '../sync/SyncPanels';
import { relativeTime } from '../sync/SyncText';
import { LibraryLocation, NOT_A_FOLDER, PickedFolder } from '../location/LibraryLocation';
import { folderName, providerOf } from '../location/LocationModel';
import { BackupCenter } from './BackupCenter';
import { WebDavSignIn } from './WebDavSignIn';
import {
  BACKUP_SCHEDULES,
  BackupView,
  isEncryptedBackup,
  MISSING_PASSWORD,
  newestFirst,
  PASSWORD_NOT_KEPT
} from './BackupModel';
import { inkDialog } from '../design/SheetStyle';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkSwitch } from 'inkdesign';

/** The label of a schedule in the picker. */
function scheduleLabel(s: BackupSchedule): Resource {
  switch (`${s}`) {
    case 'daily':
      return $r('app.string.backup_daily');
    case 'weekly':
      return $r('app.string.backup_weekly');
    default:
      return $r('app.string.backup_off');
  }
}

function isOwnError(message: string): boolean {
  return message === MISSING_PASSWORD || message === PASSWORD_NOT_KEPT;
}

/** The page's text for an error: the app's own ones translated, the core's as they come. */
function errorLabel(message: string): ResourceStr {
  if (message === MISSING_PASSWORD) {
    return $r('app.string.backup_password_missing');
  }
  if (message === PASSWORD_NOT_KEPT) {
    return $r('app.string.backup_password_not_kept');
  }
  return message;
}

/**
 * Settings › Backup (SYN-19, SYN-22): back this library up to Nextcloud (Login Flow v2), another
 * WebDAV server or a folder, back up now or on a schedule, encrypt the backups with the password
 * for encrypted notes, restore a backup as a new library (asking for that password when it is
 * encrypted), or disconnect. The app password lives in the Asset Store (BackupCenter); scheduled
 * backups run in the background while the tablet charges (BackupWork) and when the app comes to
 * the foreground.
 */
@Component
export struct BackupSettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.backupVersion') @Watch('reload') backupVersion: number = 0;
  /** 'main' or 'restore'; Index owns it so the system Back key steps back too. */
  @Link page: string;
  @State available: boolean = false;
  @State view: BackupView = new BackupView();
  @State running: boolean = false;
  @State hasPassword: boolean = false;
  // The sign-in (WebDavSignIn) and the folder
  @State connecting: boolean = false;
  @State canUseFolder: boolean = false;
  @State picking: boolean = false;
  @State connectError: string = '';
  /** The last Back up now failure the core did not keep (a missing password). */
  @State actionError: string = '';
  // Restore
  @State loading: boolean = false;
  @State entries: BackupEntry[] = [];
  @State listError: string = '';
  /** The name of the backup being restored; '' when none. */
  @State restoring: string = '';
  // Encrypt backup
  @State canEncrypt: boolean = false;
  @State encryptionSetUp: boolean = false;
  @State encryptError: string = '';
  /** The encrypted backup whose password is asked for; '' when none. */
  @State askFor: string = '';
  /** In memory only, never stored. */
  @State backupPassword: string = '';
  @State checking: boolean = false;
  /** '' or the reason the password was not taken; 'wrongPassword' for a wrong one. */
  @State passwordError: string = '';
  onBack: () => void = () => {
  };
  /** The app's library was replaced by a restored one. */
  onLibraryChanged: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
    if (this.page === 'restore') {
      this.loadList();
    }
  }

  reload(): void {
    const lib = this.lib();
    this.available = BackupCenter.available(lib);
    this.view = BackupCenter.view(lib);
    this.running = BackupCenter.running;
    this.hasPassword = this.available && this.view.connected() && BackupCenter.hasPassword(lib);
    this.canEncrypt = this.available && BackupCenter.canEncrypt(lib) && EncryptionCenter.available();
    this.encryptionSetUp = this.canEncrypt && EncryptionCenter.view().setUp;
    this.canUseFolder = this.available && BackupCenter.canUseFolder(lib);
  }

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.back'))
        .onClick(() => this.back())
        .id('backupBack')
        Text(this.page === 'restore' ? $r('app.string.backup_restore_entry') : $r('app.string.backup_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding(edges(Spacing.s2, Spacing.s4, 0, 0))

      Scroll() {
        Column() {
          if (!this.available) {
            Text($r('app.string.backup_needs_core'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurfaceMuted)
              .padding(Spacing.s4)
          } else if (this.page === 'restore' && this.view.connected()) {
            this.restoreContent()
          } else if (this.view.connected()) {
            this.connectedContent()
          } else {
            this.formContent()
          }
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: 640 })
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  // Not set up: the connect form

  @Builder
  formContent() {
    Text($r('app.string.backup_intro'))
      .fontSize(TypeSize.callout)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s4))

    Column() {
      WebDavSignIn({
        busy: this.connecting,
        error: this.connectError,
        idPrefix: 'backup',
        onSignedIn: (url: string, user: string, password: string) => this.connect(url, user, password)
      })
    }
    .width('100%')
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    if (this.canUseFolder) {
      this.groupTitle($r('app.string.backup_folder_title'))
      this.folderCard()
    }
  }

  /** "Back up to a folder": a folder on this tablet, or one a cloud app keeps in step. */
  @Builder
  folderCard() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.folder, color: this.c().onSurface })
        Text($r('app.string.backup_folder_body'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
      }
      .width('100%')
      Button(this.view.isFolder() ? $r('app.string.backup_folder_change') : $r('app.string.backup_folder_choose'))
        .width('100%')
        .height(Size.hitTarget + 4)
        .fontSize(TypeSize.callout)
        .fontColor(this.c().accent)
        .backgroundColor(this.c().accentContainer)
        .enabled(!this.picking && !this.running && !this.connecting)
        .onClick(() => this.pickFolder())
        .id('backupChooseFolder')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  // Set up: server, back up now, schedule, restore, disconnect

  @Builder
  connectedContent() {
    this.groupTitle(this.view.isFolder() ? $r('app.string.backup_location') : $r('app.string.backup_server_section'))
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: this.view.isFolder() ? IconPaths.folder : IconPaths.server, color: this.c().onSurface })
        Text(ltr(this.view.server()))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .id('backupServerLine')
      }
      .width('100%')
      Divider().color(this.c().outline)
      Text(this.view.hasBackup() ? $r('app.string.backup_last', relativeTime(this.view.lastBackupMs)) :
        $r('app.string.backup_none_yet'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .id('backupLast')
      if (!this.hasPassword) {
        Text($r('app.string.backup_password_missing'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
      } else if (this.lastError().length > 0) {
        Text(errorLabel(this.lastError()))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .id('backupError')
      }
      Button() {
        if (this.running) {
          Row({ space: Spacing.s2 }) {
            LoadingProgress().width(24).height(24).color(this.c().onAccent)
            Text($r('app.string.backup_running')).fontColor(this.c().onAccent).fontSize(TypeSize.callout)
          }
        } else {
          Text($r('app.string.backup_now'))
            .fontColor(this.c().onAccent)
            .fontSize(TypeSize.callout)
            .fontWeight(FontWeights.callout)
        }
      }
      .width('100%')
      .height(Size.hitTarget + 4)
      .backgroundColor(this.c().accent)
      .enabled(!this.running && this.hasPassword && this.restoring.length === 0)
      .opacity(!this.running && !this.hasPassword ? 0.5 : 1)
      .onClick(() => this.backUpNow())
      .id('backupNow')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    this.groupTitle($r('app.string.backup_automatic'))
    Column() {
      Row({ space: 2 }) {
        ForEach(BACKUP_SCHEDULES, (s: BackupSchedule) => {
          Text(scheduleLabel(s))
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.callout)
            .fontColor(this.view.schedule === s ? this.c().onAccentContainer : this.c().onSurface)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(Size.hitTarget - 8)
            .borderRadius(Radius.m)
            .backgroundColor(this.view.schedule === s ? this.c().accentContainer : Color.Transparent)
            .onClick(() => this.setSchedule(s))
            .id(`backupSchedule-${s}`)
        }, (s: BackupSchedule) => `${s}`)
      }
      .width('100%')
      .padding(2)
      .borderRadius(Radius.m + 2)
      .backgroundColor(this.c().surfaceSunken)
      Text($r('app.string.backup_keeps'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(0, 0, Spacing.s3, 0))
    }
    .width('100%')
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    if (this.canEncrypt) {
      this.encryptSection()
    }

    if (this.view.isFolder() && this.canUseFolder) {
      this.groupTitle($r('app.string.backup_folder_title'))
      this.folderCard()
    }

    this.groupTitle($r('app.string.backup_restore_section'))
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.restore, color: this.c().onSurface })
        Text($r('app.string.backup_restore_entry'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .enabled(this.hasPassword && !this.running)
      .opacity(this.hasPassword ? 1 : 0.5)
      .onClick(() => this.openRestore())
      .id('backupRestore')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    Column() {
      Row() {
        Text($r('app.string.backup_disconnect'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().danger)
          .layoutWeight(1)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .enabled(!this.running)
      .onClick(() => this.confirmDisconnect())
      .id('backupDisconnect')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .margin({ top: Spacing.s6 })
  }

  /**
   * "Encrypt backup". Without a password for encrypted notes yet, turning it on asks for one
   * first (EncryptionCenter's sheet) and turns it on once it is chosen.
   */
  @Builder
  encryptSection() {
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.lock, color: this.c().onSurface })
        Text($r('app.string.backup_encrypt'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        // Shows the core's setting; the row's tap changes it.
        InkSwitch({
          isOn: this.view.encrypt,
          label: $r('app.string.backup_encrypt')
        })
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .enabled(!this.running)
      .onClick(() => this.toggleEncrypt())
      .accessibilityGroup(true)
      .id('backupEncrypt')
      Text(this.encryptionSetUp ? $r('app.string.backup_encrypt_footer') :
        $r('app.string.backup_encrypt_footer_setup'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
      if (this.encryptError.length > 0) {
        Text(this.encryptError)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .id('backupEncryptError')
      }
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s3))
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .margin({ top: Spacing.s6 })
  }

  /** The password of an encrypted backup, asked for above the list before restoring it. */
  @Builder
  passwordCard() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.lock, color: this.c().accent })
        Text($r('app.string.backup_password_title'))
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
      }
      .width('100%')
      Text($r('app.string.backup_password_text'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      TextInput({ text: this.backupPassword, placeholder: $r('app.string.enc_password') })
        .editMenuOptions(aiTextMenu())
        .type(InputType.Password)
        .height(Size.hitTarget + 4)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .placeholderColor(this.c().onSurfaceMuted)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(Radius.m)
        .enabled(!this.checking)
        .defaultFocus(true)
        .onChange((v: string) => {
          this.backupPassword = v;
        })
        .onSubmit(() => this.submitPassword())
        .id('backupBackupPassword')
      if (this.passwordError.length > 0) {
        Text(this.passwordError === 'wrongPassword' ? $r('app.string.enc_wrong_password') :
          errorLabel(this.passwordError))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .id('backupPasswordError')
      }
      Row({ space: Spacing.s3 }) {
        Button($r('app.string.cancel'))
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .enabled(!this.checking)
          .onClick(() => this.closePassword())
          .id('backupPasswordCancel')
        Blank()
        Button() {
          if (this.checking) {
            Row({ space: Spacing.s2 }) {
              LoadingProgress().width(24).height(24).color(this.c().onAccent)
              Text($r('app.string.backup_password_checking')).fontColor(this.c().onAccent).fontSize(TypeSize.callout)
            }
          } else {
            Text($r('app.string.backup_restore_button'))
              .fontColor(this.c().onAccent)
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
          }
        }
        .height(Size.hitTarget)
        .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
        .backgroundColor(this.c().accent)
        .enabled(!this.checking && this.backupPassword.length > 0)
        .opacity(this.backupPassword.length > 0 ? 1 : 0.5)
        .onClick(() => this.submitPassword())
        .id('backupPasswordRestore')
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .margin({ top: Spacing.s2 })
  }

  // Restore: the backups on the server, newest first

  @Builder
  restoreContent() {
    if (this.askFor.length > 0) {
      this.passwordCard()
    }
    if (this.loading) {
      Row() {
        LoadingProgress().width(32).height(32).color(this.c().accent)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding(Spacing.s8)
    } else if (this.listError.length > 0) {
      Text(isOwnError(this.listError) ? errorLabel(this.listError) :
        $r('app.string.backup_list_failed', this.listError))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().danger)
        .padding(Spacing.s4)
        .id('backupListError')
    } else if (this.entries.length === 0) {
      Text($r('app.string.backup_list_empty'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurfaceMuted)
        .padding(Spacing.s4)
        .id('backupListEmpty')
    } else {
      Column() {
        ForEach(this.entries, (e: BackupEntry, i: number) => {
          if (i > 0) {
            Divider().color(this.c().outline)
          }
          this.entryRow(e)
        }, (e: BackupEntry) => e.name)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      .margin({ top: Spacing.s2 })
    }
  }

  @Builder
  entryRow(e: BackupEntry) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: isEncryptedBackup(e) ? IconPaths.lock : IconPaths.archive, color: this.c().onSurface })
      Column({ space: 2 }) {
        Text(formatDateTime(Number(e.createdMs), AppSettings.localeTag()))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(`${e.library} · ${formatSize(Number(e.size), AppSettings.localeTag())}`)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (isEncryptedBackup(e)) {
          Text($r('app.string.backup_encrypted'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().accent)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.restoring === e.name) {
        LoadingProgress().width(24).height(24).color(this.c().accent)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .enabled(this.restoring.length === 0 && !this.checking)
    .onClick(() => this.confirmRestore(e))
    .id(`backupEntry-${e.name}`)
  }

  @Builder
  groupTitle(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s4, 0, Spacing.s6, Spacing.s2))
  }

  // Actions

  private connect(url: string, user: string, password: string): void {
    if (this.connecting) {
      return;
    }
    const lib = this.lib();
    this.connecting = true;
    this.connectError = '';
    BackupCenter.connect(lib, url, user, password).then(() => {
      this.connecting = false;
      this.actionError = '';
      this.reload();
    }).catch((e: Error) => {
      this.connecting = false;
      this.connectError = e.message;
      hilog.warn(0x0000, 'Inkstead', 'backup: connect failed: %{public}s', e.message);
    });
  }

  /** Picks a folder, keeps its permission when the app may, and makes it the backup place. */
  private pickFolder(): void {
    const context = getContext(this) as common.UIAbilityContext;
    this.picking = true;
    LibraryLocation.pick(context).then(async (folder: PickedFolder | undefined) => {
      if (folder === undefined) {
        this.picking = false;
        return;
      }
      const kept = await LibraryLocation.keep(folder.uri);
      const provider = providerOf(folder.path);
      const label = provider.length > 0 ? `${provider} › ${folderName(folder.path)}` : folderName(folder.path);
      BackupCenter.chooseFolder(context, this.lib(), folder.uri, folder.path, label);
      this.picking = false;
      this.actionError = '';
      this.reload();
      if (!kept) {
        this.toast($r('app.string.backup_folder_not_kept'));
      }
    }).catch((e: Error) => {
      this.picking = false;
      hilog.warn(0x0000, 'Inkstead', 'backup: choosing a folder failed: %{public}s', e.message);
      this.toast(e.message === NOT_A_FOLDER ? $r('app.string.backup_folder_not_a_folder') :
        $r('app.string.backup_folder_failed', e.message));
    });
  }

  private backUpNow(): void {
    if (this.running) {
      return;
    }
    this.actionError = '';
    BackupCenter.backUpNow(this.lib()).then(() => {
      this.actionError = '';
      this.reload();
    }).catch((e: Error) => {
      this.actionError = e.message;
      this.reload();
      hilog.warn(0x0000, 'Inkstead', 'backup: failed: %{public}s', e.message);
    });
  }

  private setSchedule(s: BackupSchedule): void {
    if (this.view.schedule === s) {
      return;
    }
    try {
      BackupCenter.setSchedule(this.lib(), s);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'backup: setBackupSchedule failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
    this.reload();
  }

  private openRestore(): void {
    this.page = 'restore';
    this.loadList();
  }

  private loadList(): void {
    this.loading = true;
    this.listError = '';
    this.entries = [];
    BackupCenter.list(this.lib()).then((list: BackupEntry[]) => {
      this.entries = newestFirst(list);
      this.loading = false;
    }).catch((e: Error) => {
      this.listError = e.message;
      this.loading = false;
      hilog.warn(0x0000, 'Inkstead', 'backup: listing failed: %{public}s', e.message);
    });
  }

  private confirmRestore(e: BackupEntry): void {
    if (this.restoring.length > 0) {
      return;
    }
    promptAction.showDialog(inkDialog({
      title: $r('app.string.backup_restore_title'),
      message: $r('app.string.backup_restore_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.backup_restore_button'), color: this.c().accent }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      if (isEncryptedBackup(e)) {
        this.askFor = e.name;
        this.backupPassword = '';
        this.passwordError = '';
      } else {
        this.restore(e, null);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private toggleEncrypt(): void {
    const on = !this.view.encrypt;
    this.encryptError = '';
    if (on && !EncryptionCenter.view().setUp) {
      // Choose a password first; turned on once it is set.
      EncryptionCenter.ask('setup', 'settings', () => this.setEncrypt(true));
      return;
    }
    this.setEncrypt(on);
  }

  private setEncrypt(on: boolean): void {
    try {
      BackupCenter.setEncryption(this.lib(), on);
    } catch (e) {
      this.encryptError = (e as Error).message;
      hilog.warn(0x0000, 'Inkstead', 'backup: setBackupEncryption failed: %{public}s', this.encryptError);
    }
    this.reload();
  }

  private submitPassword(): void {
    const entry = this.entries.find((e: BackupEntry) => e.name === this.askFor);
    if (entry === undefined || this.checking || this.backupPassword.length === 0) {
      return;
    }
    const secret = this.backupPassword;
    this.checking = true;
    this.passwordError = '';
    BackupCenter.checkPassword(this.lib(), entry, secret).then(() => {
      this.checking = false;
      this.closePassword();
      this.restore(entry, secret);
    }).catch((e: Error) => {
      this.checking = false;
      this.backupPassword = '';
      this.passwordError = encryptionErrorKind(e.message) === 'wrongPassword' ? 'wrongPassword' : e.message;
    });
  }

  private closePassword(): void {
    this.askFor = '';
    this.backupPassword = '';
    this.passwordError = '';
  }

  private restore(e: BackupEntry, backupPassword: string | null): void {
    const context = getContext(this);
    this.restoring = e.name;
    BackupCenter.restore(context, this.lib(), e, backupPassword).then((lib: InkLibrary) => {
      this.restoring = '';
      SyncCenter.restart(context);
      this.toast($r('app.string.backup_restored_toast', lib.name()));
      this.page = 'main';
      this.onLibraryChanged();
    }).catch((err: Error) => {
      this.restoring = '';
      hilog.error(0x0000, 'Inkstead', 'backup: restore failed: %{public}s', err.message);
      this.toast(isOwnError(err.message) ? errorLabel(err.message) :
        $r('app.string.backup_restore_failed', err.message));
    });
  }

  private confirmDisconnect(): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.backup_disconnect_title'),
      message: $r('app.string.backup_disconnect_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.backup_disconnect'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      BackupCenter.disconnect(this.lib());
      this.connectError = '';
      this.actionError = '';
      this.reload();
    }).catch(() => {
      // Dismissed.
    });
  }

  private back(): void {
    if (this.page !== 'main') {
      this.page = 'main';
      return;
    }
    this.onBack();
  }

  private lastError(): string {
    return this.actionError.length > 0 ? this.actionError : this.view.lastError;
  }

  private lib(): InkLibrary {
    return appLibrary(getContext(this));
  }

  private toast(message: ResourceStr): void {
    try {
      promptAction.showToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
