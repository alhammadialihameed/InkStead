// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import {
  CollabJoin,
  errorText,
  homeLibraryPath,
  isNativeLibrary,
  libraryRootPath,
  parseInvite,
  sharedLibraries,
  startCollabJoin,
  switchLibrary
} from '../core/CoreBridge';
import { SyncCenter } from '../core/SyncCenter';
import { PLATFORM } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { SyncField } from '../sync/JoinViews';
import { ConfirmCode } from '../sync/SyncPanels';
import { CollabCenter } from './CollabCenter';
import { InkButton, InkButtonVariant } from 'inkdesign';

/** Each wait for the other person's answer lasts this long; the page then waits again. */
const JOIN_WAIT_MS = 2000;

/** A row of the Libraries list: "My library" or a library shared with this device. */
class LibraryRow {
  path: string;
  name: string;
  mine: boolean;
  id: string;

  constructor(path: string, name: string, mine: boolean, id: string = '') {
    this.path = path;
    this.name = name;
    this.mine = mine;
    this.id = id;
  }
}

/**
 * Libraries (M8): "My library" and the libraries shared with this device, the open one marked.
 * Tapping one makes it the app's library; no folder moves, and the app reopens it next time.
 * "Join with a link" and "Share library…" are here too.
 */
@Component
export struct LibrariesView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @State private rows: LibraryRow[] = [];
  @State private openPath: string = '';
  onJoin: () => void = () => {
  };
  /** The app's library is another one now. */
  onSwitched: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const context = getContext(this);
    const rows: LibraryRow[] = [];
    rows.push(new LibraryRow(isNativeLibrary() ? homeLibraryPath(context) : '', '', true));
    for (const f of sharedLibraries(context)) {
      rows.push(new LibraryRow(f.path, f.name.length > 0 ? f.name : f.id, false, f.id));
    }
    this.rows = rows;
    this.openPath = libraryRootPath();
  }

  build() {
    Column({ space: Spacing.s4 }) {
      Text($r('app.string.collab_libraries_body'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)

      Column() {
        ForEach(this.rows, (r: LibraryRow, i: number) => {
          if (i > 0) {
            Divider().color(this.c().outline)
          }
          this.libraryRow(r)
        }, (r: LibraryRow) => `${r.path}|${r.name}|${r.path === this.openPath}`)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      Column() {
        this.actionRow(IconPaths.link, $r('app.string.collab_join_entry'), $r('app.string.collab_join_entry_body'),
          'librariesJoin', () => this.onJoin())
        if (CollabCenter.available()) {
          Divider().color(this.c().outline)
          this.actionRow(IconPaths.device, $r('app.string.collab_share_entry'),
            $r('app.string.collab_share_entry_body'), 'librariesShare', () => CollabCenter.openShareSheet())
        }
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: Spacing.s2 })
  }

  @Builder
  libraryRow(r: LibraryRow) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: r.mine ? IconPaths.notebook : IconPaths.folder, color: this.c().onSurface })
      Column({ space: 2 }) {
        if (r.mine) {
          Text($r('app.string.collab_my_library'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
        } else {
          Text(r.name)
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text($r('app.string.collab_shared_with_you'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.isOpen(r)) {
        InkIcon({ path: IconPaths.check, color: this.c().accent })
          .accessibilityText($r('app.string.collab_library_open'))
      } else if (!r.mine && r.id.length > 0 && this.ownOpen()) {
        // A mount of it in My library (docs/collaboration.md 2.1).
        Text($r('app.string.collab_mount_in_mine'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().accent)
          .padding(Spacing.s2)
          .onClick(() => this.mountInMine(r))
          .id(`mount-library-${r.name}`)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(() => this.open(r))
    .id(r.mine ? 'library-mine' : `library-${r.name}`)
  }

  @Builder
  actionRow(icon: string, title: Resource, hint: Resource, id: string, action: () => void) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: this.c().onSurface })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(hint)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(action)
    .id(id)
  }

  private ownOpen(): boolean {
    return this.rows.length > 0 && this.isOpen(this.rows[0]);
  }

  private mountInMine(r: LibraryRow): void {
    const failed = CollabCenter.addLibraryMount('', r.id, r.name);
    try {
      promptAction.showToast({
        message: failed.length === 0 ? $r('app.string.collab_mount_added', r.name) : $r('app.string.collab_failed', failed),
        duration: Motion.toastHold
      });
    } catch (e) {
      // Toasts are best effort.
    }
  }

  private isOpen(r: LibraryRow): boolean {
    if (!isNativeLibrary()) {
      return r.mine;
    }
    return r.path === this.openPath;
  }

  private open(r: LibraryRow): void {
    if (this.isOpen(r)) {
      return;
    }
    const context = getContext(this);
    try {
      switchLibrary(context, r.path);
      CollabCenter.librarySwitched(context);
      this.reload();
      this.onSwitched();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'switch library failed: %{public}s', errorText(e));
      try {
        promptAction.showToast({ message: $r('app.string.collab_failed', errorText(e)), duration: Motion.toastHold });
      } catch (err) {
        // Toasts are best effort.
      }
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * "Join with a link" (M8): the invite link (or the one the app was opened with), your name; then
 * the 6-digit code to compare with the person who invited you and "Waiting to be let in" until
 * they say yes. The library then comes into a new folder of its own and becomes the app's
 * library. Cancel stops asking.
 */
@Component
export struct JoinLinkView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State private link: string = '';
  @State private name: string = '';
  @State private busy: boolean = false;
  @State private failure: string = '';
  @State private code: string = '';
  @State private libraryName: string = '';
  /** Called once the joined library is the app's library. */
  onJoined: () => void = () => {
  };
  private join: CollabJoin | undefined = undefined;
  /** Bumped by Cancel, so the answer of a cancelled join is ignored. */
  private run: number = 0;

  aboutToAppear(): void {
    this.link = CollabCenter.takePendingLink();
    this.name = CollabCenter.displayName();
  }

  aboutToDisappear(): void {
    this.cancel();
  }

  build() {
    Column() {
      if (this.code.length > 0) {
        this.waiting()
      } else {
        this.form()
      }
    }
    .width('100%')
  }

  @Builder
  form() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.link, iconSize: 32, color: this.c().accent })
      Text($r('app.string.collab_join_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Text($r('app.string.collab_join_body'))
        .fontSize(TypeSize.callout)
        .fontColor(this.c().onSurfaceMuted)
      Column({ space: Spacing.s3 }) {
        SyncField({
          label: $r('app.string.collab_join_link'),
          placeholder: 'inkstead://join?…',
          value: this.link,
          fieldId: 'joinLink',
          monospace: true,
          inputType: InputType.URL,
          onValue: (v: string) => {
            this.link = v;
          }
        })
        if (this.linkName().length > 0) {
          Text($r('app.string.collab_join_library', this.linkName()))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
        } else if (this.link.trim().length > 0) {
          Text($r('app.string.collab_join_not_link'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
        }
        SyncField({
          label: $r('app.string.collab_your_name'),
          placeholder: $r('app.string.collab_your_name_hint'),
          value: this.name,
          fieldId: 'joinPersonName',
          onValue: (v: string) => {
            this.name = v;
          }
        })
        Text($r('app.string.collab_join_note'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        if (this.overLan()) {
          Text($r('app.string.collab_join_intro_lan'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .id('joinOverLan')
        }
        if (this.failure.length > 0) {
          Text($r('app.string.collab_failed', this.failure))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
        }
        Button() {
          if (this.busy) {
            LoadingProgress().width(24).height(24).color(this.c().onAccent)
          } else {
            Text($r('app.string.collab_join_button'))
              .fontColor(this.c().onAccent)
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
          }
        }
        .width('100%')
        .height(Size.hitTarget + 4)
        .backgroundColor(this.c().accent)
        .enabled(!this.busy && this.linkName().length > 0 && this.name.trim().length > 0)
        .onClick(() => this.start())
        .id('joinLinkButton')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  waiting() {
    Column({ space: Spacing.s4 }) {
      InkIcon({ path: IconPaths.link, iconSize: 32, color: this.c().accent })
      Text($r('app.string.collab_join_check_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
      Column({ space: Spacing.s4 }) {
        if (this.libraryName.length > 0) {
          Text($r('app.string.collab_join_library', this.libraryName))
            .fontSize(TypeSize.callout)
            .fontColor(this.c().onSurface)
        }
        ConfirmCode({ code: this.code })
        Text($r('app.string.collab_join_check_body'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().onSurface)
        Row({ space: Spacing.s2 }) {
          LoadingProgress().width(24).height(24).color(this.c().accent)
          Text($r('app.string.collab_join_waiting'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .layoutWeight(1)
        }
        .width('100%')
        if (this.overLan()) {
          Text($r('app.string.collab_join_wait_lan'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        InkButton({
          label: $r('app.string.cancel'),
          variant: InkButtonVariant.SECONDARY,
          fill: true,
          controlId: 'joinLinkCancel',
          onTap: () => this.cancel()
        })
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** A link to a library without a server: the inviting device must be on this network. */
  private overLan(): boolean {
    const parsed = parseInvite(this.link);
    return parsed !== null && parsed.overLan === true;
  }

  private linkName(): string {
    const parsed = parseInvite(this.link);
    return parsed === null ? '' : (parsed.libraryName.length > 0 ? parsed.libraryName : ' ');
  }

  private start(): void {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.failure = '';
    const run = ++this.run;
    const context = getContext(this);
    startCollabJoin(context, this.link, this.name.trim(), SyncCenter.deviceName(), PLATFORM)
      .then((join: CollabJoin) => {
        if (run !== this.run) {
          join.cancel();
          return;
        }
        this.join = join;
        this.code = join.confirmCode();
        this.libraryName = join.libraryName();
        this.waitOnce(run, context, join);
      }).catch((e: Error) => this.failed(run, e));
  }

  /** Waits a little for the answer, then again, until the library is here or Cancel. */
  private waitOnce(run: number, context: common.Context, join: CollabJoin): void {
    join.wait(context, JOIN_WAIT_MS).then((lib: InkLibrary | null) => {
      if (lib === null) {
        if (run === this.run) {
          this.waitOnce(run, context, join);
        }
        return;
      }
      // The joined library is the app's library now, even if Cancel came too late.
      this.join = undefined;
      this.code = '';
      this.busy = false;
      CollabCenter.librarySwitched(context);
      try {
        promptAction.showToast({ message: $r('app.string.collab_joined', join.libraryName()), duration: Motion.toastHold });
      } catch (e) {
        // Toasts are best effort.
      }
      this.onJoined();
    }).catch((e: Error) => this.failed(run, e));
  }

  private cancel(): void {
    const join = this.join;
    this.run++;
    this.join = undefined;
    this.code = '';
    this.busy = false;
    if (join !== undefined) {
      try {
        join.cancel();
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'join cancel failed: %{public}s', errorText(e));
      }
    }
  }

  private failed(run: number, e: Error): void {
    if (run !== this.run) {
      return;
    }
    this.join = undefined;
    this.code = '';
    this.busy = false;
    this.failure = errorText(e);
    hilog.error(0x0000, 'Inkstead', 'join with link failed: %{public}s', this.failure);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
