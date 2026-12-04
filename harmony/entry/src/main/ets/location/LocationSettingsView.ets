// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { NamePrompt } from '../components/Overlays';
import { errorText } from '../core/CoreBridge';
import { SyncCenter } from '../core/SyncCenter';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { LibraryLocation, NOT_A_FOLDER, PickedFolder } from './LibraryLocation';
import { DEFAULT_LIBRARY_NAME, FolderStatusLine, LocationView } from './LocationModel';
import { inkDialog, inkToast } from '../design/SheetStyle';
import { InkButton, InkButtonVariant, InkToolbarButton } from 'inkdesign';

/** The status line: "Up to date", "Waiting for N files from <provider>" or "Checking N changes". */
export function folderStatusText(line: FolderStatusLine): ResourceStr {
  switch (line.kind) {
    case 'waiting':
      return line.provider.length > 0 ?
        $r('app.plural.loc_waiting_files', line.count, line.count, line.provider) :
        $r('app.plural.loc_waiting_files_unknown', line.count, line.count);
    case 'checking':
      return $r('app.plural.loc_checking', line.count, line.count);
    default:
      return $r('app.string.loc_up_to_date');
  }
}

/** The value of the Settings row: "On this tablet", or "Inkstead · Huawei Drive". */
export function locationSummary(v: LocationView): ResourceStr {
  if (!v.inFolder) {
    return $r('app.string.loc_on_this_tablet');
  }
  return v.hasProvider() ? `${v.name} · ${v.provider}` : v.name;
}

/**
 * Settings › Library location (M8): where the library is (on this tablet, or a folder a cloud
 * provider syncs), open or create a library in a folder, check the folder now, and go back to
 * the library on this tablet. Switching never copies or deletes anything.
 */
@Component
export struct LocationSettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.locationVersion') @Watch('reload') locationVersion: number = 0;
  @State view: LocationView = new LocationView();
  @State busy: boolean = false;
  @State checking: boolean = false;
  /** The folder a new library goes into while the name prompt is open. */
  @State naming: boolean = false;
  private pendingFolder: PickedFolder | undefined = undefined;
  onBack: () => void = () => {
  };
  /** The app's library was replaced by the one in the folder or on this tablet. */
  onLibraryChanged: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.view = LibraryLocation.view(getContext(this));
  }

  build() {
    Stack() {
      Column() {
        Row({ space: Spacing.s1 }) {
          InkToolbarButton({
            icon: IconPaths.back,
            label: $r('app.string.back'),
            directional: true,
            controlId: 'locationBack',
            onTap: () => this.onBack()
          })
          Text($r('app.string.loc_title'))
            .fontSize(TypeSize.title)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.busy) {
            LoadingProgress().width(24).height(24).color(this.c().accent)
          }
        }
        .width('100%')
        .height(Size.toolbarHeight)
        .padding(edges(Spacing.s2, Spacing.s4, 0, 0))

        Scroll() {
          Column() {
            this.groupTitle($r('app.string.loc_your_library'))
            this.placeCard()

            Column() {
              this.actionRow(IconPaths.folder, $r('app.string.loc_open_folder'), 'locationOpenFolder',
                () => this.chooseFolder(false))
              Divider().color(this.c().outline)
              this.actionRow(IconPaths.folderPlus, $r('app.string.loc_new_in_folder'), 'locationNewInFolder',
                () => this.chooseFolder(true))
            }
            .width('100%')
            .borderRadius(Radius.l)
            .backgroundColor(this.c().surfaceRaised)
            .margin({ top: Spacing.s6 })

            if (this.view.inFolder) {
              Column() {
                Row() {
                  Text($r('app.string.loc_use_device'))
                    .fontSize(TypeSize.body)
                    .fontColor(this.c().accent)
                    .layoutWeight(1)
                }
                .width('100%')
                .constraintSize({ minHeight: Size.hitTarget })
                .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
                .enabled(!this.busy)
                .onClick(() => this.useDevice())
                .id('locationUseDevice')
              }
              .width('100%')
              .borderRadius(Radius.l)
              .backgroundColor(this.c().surfaceRaised)
              .margin({ top: Spacing.s6 })
            }

            Text($r('app.string.loc_footer'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .width('100%')
              .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, 0))
              .id('locationFooter')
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

      if (this.naming) {
        NamePrompt({
          heading: $r('app.string.loc_name'),
          initial: DEFAULT_LIBRARY_NAME,
          confirmLabel: $r('app.string.create'),
          onDone: (name: string) => {
            this.naming = false;
            const folder = this.pendingFolder;
            this.pendingFolder = undefined;
            if (folder !== undefined) {
              this.confirmOpen(folder, name);
            }
          },
          onCancel: () => {
            this.naming = false;
            this.pendingFolder = undefined;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  /** Where the library is, and for a folder its status, the access notes and Check now. */
  @Builder
  placeCard() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: this.view.inFolder ? IconPaths.folder : IconPaths.device, color: this.c().onSurface })
        Column({ space: 2 }) {
          Text(this.view.inFolder ? this.view.name : $r('app.string.loc_on_this_tablet'))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .id('locationPlace')
          if (this.view.inFolder && this.view.hasProvider()) {
            Text(this.view.provider)
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .id('locationProvider')
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')

      if (this.view.inFolder && !this.view.reachable) {
        Divider().color(this.c().outline)
        Text($r('app.string.loc_lost'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .id('locationLost')
        InkButton({
          label: $r('app.string.loc_pick_again'),
          variant: InkButtonVariant.PRIMARY,
          available: !this.busy,
          fill: true,
          controlId: 'locationPickAgain',
          onTap: () => this.pickAgain()
        })
        // STUB-2: the folder is still the library's place; the tablet's library is open for now.
        InkButton({
          label: $r('app.string.loc_go_back_folder'),
          variant: InkButtonVariant.SECONDARY,
          available: !this.busy,
          fill: true,
          controlId: 'locationGoBackFolder',
          onTap: () => this.goBackToFolder()
        })
      } else if (this.view.inFolder) {
        Divider().color(this.c().outline)
        Row({ space: Spacing.s2 }) {
          Text(folderStatusText(this.view.status))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
            .id('locationStatus')
          // While it checks the button says so and waits.
          InkButton({
            label: this.checking ? $r('app.string.loc_checking_now') : $r('app.string.loc_check_now'),
            variant: InkButtonVariant.SECONDARY,
            available: !this.checking && !this.busy,
            controlId: 'locationCheckNow',
            onTap: () => this.checkNow()
          })
        }
        .width('100%')
        if (!this.view.permissionKept) {
          Row({ space: Spacing.s2 }) {
            InkIcon({ path: IconPaths.info, iconSize: 18, color: this.c().onSurfaceMuted })
            Text($r('app.string.loc_until_close'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .id('locationUntilClose')
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  actionRow(icon: string, label: Resource, rowId: string, action: () => void) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.c().onSurface })
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .enabled(!this.busy)
    .opacity(this.busy ? 0.5 : 1)
    .onClick(() => action())
    .id(rowId)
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

  /** Picks a folder; a new library then asks for its name. */
  private chooseFolder(newLibrary: boolean): void {
    if (this.busy) {
      return;
    }
    LibraryLocation.pick(getContext(this) as common.UIAbilityContext).then((folder: PickedFolder | undefined) => {
      if (folder === undefined) {
        return;
      }
      if (newLibrary) {
        this.pendingFolder = folder;
        this.naming = true;
      } else {
        this.confirmOpen(folder, null);
      }
    }).catch((e: Error) => this.pickFailed(e));
  }

  /** STUB-2: the picked folder's library opens again, when it can be read. */
  private goBackToFolder(): void {
    if (this.busy) {
      return;
    }
    const context = getContext(this);
    this.busy = true;
    LibraryLocation.goBackToFolder(context).then((opened: boolean) => {
      this.busy = false;
      if (!opened) {
        this.toast($r('app.string.loc_lost'));
        this.reload();
        return;
      }
      SyncCenter.restart(context);
      this.reload();
      this.onLibraryChanged();
    }).catch((e: Error) => {
      this.busy = false;
      hilog.error(0x0000, 'Inkstead', 'location: going back failed: %{public}s', errorText(e));
      this.toast($r('app.string.loc_reopen_failed'));
      this.reload();
    });
  }

  /** Lost access: the same folder (or another) is picked again and opened without asking. */
  private pickAgain(): void {
    if (this.busy) {
      return;
    }
    LibraryLocation.pick(getContext(this) as common.UIAbilityContext).then((folder: PickedFolder | undefined) => {
      if (folder !== undefined) {
        this.open(folder, null);
      }
    }).catch((e: Error) => this.pickFailed(e));
  }

  private confirmOpen(folder: PickedFolder, newName: string | null): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.loc_confirm_title'),
      message: $r('app.string.loc_confirm_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.loc_open'), color: this.c().accent }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index === 1) {
        this.open(folder, newName);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  private open(folder: PickedFolder, newName: string | null): void {
    const context = getContext(this);
    this.busy = true;
    LibraryLocation.open(context, folder, newName).then((lib: InkLibrary) => {
      this.busy = false;
      SyncCenter.restart(context);
      this.reload();
      this.toast($r('app.string.loc_opened_toast', this.view.inFolder ? this.view.name : lib.name()));
      this.onLibraryChanged();
    }).catch((e: Error) => {
      this.busy = false;
      hilog.error(0x0000, 'Inkstead', 'location: open failed: %{public}s', e.message);
      this.toast($r('app.string.loc_failed', e.message));
      this.reload();
    });
  }

  private useDevice(): void {
    const context = getContext(this);
    this.busy = true;
    try {
      LibraryLocation.useDevice(context);
      SyncCenter.restart(context);
      this.toast($r('app.string.loc_device_toast'));
      this.onLibraryChanged();
    } catch (e) {
      const message = errorText(e);
      hilog.error(0x0000, 'Inkstead', 'location: switching back failed: %{public}s', message);
      this.toast($r('app.string.loc_failed', message));
    }
    this.busy = false;
    this.reload();
  }

  private checkNow(): void {
    this.checking = true;
    // Let the button show that it is working; the core reads the folder on this thread.
    setTimeout(() => {
      LibraryLocation.rescan(getContext(this));
      this.checking = false;
      this.reload();
    }, 50);
  }

  private pickFailed(e: Error): void {
    hilog.warn(0x0000, 'Inkstead', 'location: picking failed: %{public}s', e.message);
    this.toast(e.message === NOT_A_FOLDER ? $r('app.string.loc_not_a_folder') : $r('app.string.loc_failed', e.message));
  }

  private toast(message: ResourceStr): void {
    try {
      inkToast({ message: message, duration: Motion.toastHold });
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
