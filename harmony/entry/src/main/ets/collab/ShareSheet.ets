// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { promptAction } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { Invite, JoinRequest, Member, MemberRole } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { ConfirmCode, copyText, ltr } from '../sync/SyncPanels';
import { SyncField } from '../sync/JoinViews';
import { CollabCenter } from './CollabCenter';
import {
  INVITE_MAX_USES,
  INVITE_ROLES,
  INVITE_VALID_HOURS,
  managesMembers,
  normInvite,
  normMember,
  normRequest,
  normRole
} from './CollabModel';
import { PeerAvatar } from './PeerAvatars';
import { inkDialog, inkMenu } from '../design/SheetStyle';
import { InkSwitch } from 'inkdesign';

/** The label of a role, as the share sheet and the join page say it. */
export function roleLabel(role: MemberRole): Resource {
  switch (role) {
    case 'owner':
      return $r('app.string.collab_role_owner');
    case 'admin':
      return $r('app.string.collab_role_admin');
    case 'reader':
      return $r('app.string.collab_role_reader');
    default:
      return $r('app.string.collab_role_editor');
  }
}

/** Roles another member can be given. */
const MEMBER_ROLES: MemberRole[] = ['admin', 'editor', 'reader'];

/**
 * "Share library…" (M8, docs/collaboration.md): your name, the members with their role (owners
 * and admins change roles and remove people), waiting join requests with the 6-digit code to
 * compare and Accept or Decline, "Invite people" with a role and "Ask me before someone joins",
 * the new link with Share and Copy, and the open invites with Revoke. Readers see the members.
 */
@Component
export struct ShareSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.membersVersion') @Watch('reload') membersVersion: number = 0;
  @State private name: string = '';
  @State private savedName: string = '';
  @State private members: Member[] = [];
  @State private requests: JoinRequest[] = [];
  @State private invites: Invite[] = [];
  @State private myRole: MemberRole | null = null;
  @State private inviteRole: MemberRole = 'editor';
  @State private confirm: boolean = true;
  @State private busy: boolean = false;
  @State private newLink: string = '';
  @State private answering: string = '';
  onClose: () => void = () => {
  };

  aboutToAppear(): void {
    this.name = CollabCenter.displayName();
    this.savedName = this.name;
    this.reload();
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return;
    }
    // Ask the server now: who is in the library and who waits to be let in.
    lib.refreshMembers().then(() => this.reload()).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'collab: refreshMembers failed: %{public}s', errorText(e));
    });
    if (managesMembers(this.myRole)) {
      lib.checkJoinRequests().then(() => this.reload()).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'collab: checkJoinRequests failed: %{public}s', errorText(e));
      });
      this.loadInvites();
    }
  }

  reload(): void {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return;
    }
    try {
      // A library nobody else is in yet is its owner's; the first invite shares it.
      const role = lib.myRole();
      this.myRole = role === null || role === undefined ? 'owner' : normRole(role);
      this.members = lib.members().map((m: Member) => normMember(m));
      this.requests = managesMembers(this.myRole) ? lib.joinRequests().map((r: JoinRequest) => normRequest(r)) : [];
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'collab: members failed: %{public}s', errorText(e));
    }
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.link, iconSize: 28, color: this.c().accent })
          Text($r('app.string.collab_share_title'))
            .fontSize(TypeSize.title)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
        }
        .width('100%')

        if (!CollabCenter.canShare()) {
          Text($r('app.string.collab_needs_sync'))
            .fontSize(TypeSize.callout)
            .fontColor(this.c().onSurfaceMuted)
        } else {
          if (CollabCenter.overLan()) {
            Text($r('app.string.collab_over_lan_note'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .id('shareOverLan')
          }
          this.nameCard()
          if (this.requests.length > 0) {
            this.groupTitle($r('app.string.collab_requests'))
            this.requestsCard()
          }
          this.groupTitle($r('app.string.collab_members'))
          this.membersCard()
          if (managesMembers(this.myRole)) {
            this.groupTitle($r('app.string.collab_invite_title'))
            this.inviteCard()
            if (this.invites.length > 0) {
              this.groupTitle($r('app.string.collab_open_invites'))
              this.invitesCard()
            }
          } else {
            Text($r('app.string.collab_reader_note'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s8 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }

  // Your name

  @Builder
  nameCard() {
    Column({ space: Spacing.s3 }) {
      SyncField({
        label: $r('app.string.collab_your_name'),
        placeholder: $r('app.string.collab_your_name_hint'),
        value: this.name,
        fieldId: 'collabName',
        onValue: (v: string) => {
          this.name = v;
        }
      })
      if (this.name.trim() !== this.savedName.trim() && this.name.trim().length > 0) {
        Button($r('app.string.collab_save_name'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().accent)
          .backgroundColor(this.c().accentContainer)
          .height(Size.hitTarget - 4)
          .onClick(() => this.saveName())
          .id('collabSaveName')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  // Waiting join requests

  @Builder
  requestsCard() {
    Column({ space: Spacing.s3 }) {
      ForEach(this.requests, (r: JoinRequest, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        Column({ space: Spacing.s3 }) {
          Row({ space: Spacing.s3 }) {
            PeerAvatar({ name: r.name, color: 0xFF6B6B6B, avatarSize: 36 })
            Column({ space: 2 }) {
              Text(r.name)
                .fontSize(TypeSize.body)
                .fontWeight(FontWeights.callout)
                .fontColor(this.c().onSurface)
              Text($r('app.string.collab_request_wants', this.roleText(r.role)))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          Text($r('app.string.collab_request_compare'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
          ConfirmCode({ code: r.confirmCode })
          Row({ space: Spacing.s3 }) {
            Button($r('app.string.collab_decline'))
              .fontColor(this.c().danger)
              .backgroundColor(this.c().dangerContainer)
              .height(Size.hitTarget)
              .layoutWeight(1)
              .enabled(this.answering.length === 0)
              .onClick(() => this.answer(r, false))
              .id(`decline-${r.id}`)
            Button($r('app.string.collab_accept'))
              .fontColor(this.c().onAccent)
              .backgroundColor(this.c().accent)
              .height(Size.hitTarget)
              .layoutWeight(1)
              .enabled(this.answering.length === 0)
              .onClick(() => this.answer(r, true))
              .id(`accept-${r.id}`)
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }, (r: JoinRequest) => r.id)
    }
    .width('100%')
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  // Members

  @Builder
  membersCard() {
    Column() {
      ForEach(this.members, (m: Member, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        this.memberRow(m)
      }, (m: Member) => `${m.personId}|${m.name}|${m.role}|${m.online}`)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  memberRow(m: Member) {
    Row({ space: Spacing.s3 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        PeerAvatar({ name: m.name, color: m.color, avatarSize: 36 })
        if (m.online) {
          Column()
            .width(10)
            .height(10)
            .borderRadius(5)
            .backgroundColor(this.c().success)
            .border({ width: 2, color: this.c().surfaceRaised })
        }
      }
      Column({ space: 2 }) {
        Text(m.name)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (m.thisPerson) {
          Text() {
            Span(this.roleText(m.role))
            Span(' · ')
            Span($r('app.string.collab_you'))
          }
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        } else {
          Text(roleLabel(m.role))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.canChange(m)) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.more, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.collab_member_menu', m.name))
        .bindMenu(this.memberMenu(m), inkMenu())
        .id(`member-${m.personId}`)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 12 })
    .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, Spacing.s2))
  }

  @Builder
  memberMenu(m: Member) {
    Menu() {
      MenuItemGroup({ header: $r('app.string.collab_change_role') }) {
        ForEach(MEMBER_ROLES, (role: MemberRole) => {
          MenuItem({ content: roleLabel(role) })
            .selected(m.role === role)
            .enabled(role !== 'admin' || this.myRole === 'owner')
            .onClick(() => this.confirmRole(m, role))
        }, (role: MemberRole) => role)
      }
      MenuItemGroup() {
        MenuItem({ content: $r('app.string.collab_remove') })
          .onClick(() => this.confirmRemove(m))
      }
    }
  }

  // Invite people

  @Builder
  inviteCard() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.collab_invite_role'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Row({ space: Spacing.s2 }) {
        ForEach(INVITE_ROLES, (role: MemberRole) => {
          Button(roleLabel(role))
            .fontSize(TypeSize.subhead)
            .fontColor(this.inviteRole === role ? this.c().onAccent : this.c().onSurface)
            .backgroundColor(this.inviteRole === role ? this.c().accent : this.c().surfaceSunken)
            .height(Size.hitTarget - 4)
            .layoutWeight(1)
            .enabled(role !== 'admin' || this.myRole === 'owner')
            .onClick(() => {
              this.inviteRole = role;
            })
            .id(`inviteRole-${role}`)
        }, (role: MemberRole) => role)
      }
      .width('100%')
      if (!CollabCenter.overLan()) {
        Row({ space: Spacing.s3 }) {
          Column({ space: 2 }) {
            Text($r('app.string.collab_ask_first'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
            Text($r('app.string.collab_ask_first_hint'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          InkSwitch({
            isOn: this.confirm,
            label: $r('app.string.collab_ask_first'),
            hint: $r('app.string.collab_ask_first_hint'),
            controlId: 'inviteConfirm',
            onToggle: (on: boolean) => {
              this.confirm = on;
            }
          })
        }
        .width('100%')
      }
      Button() {
        if (this.busy) {
          LoadingProgress().width(24).height(24).color(this.c().onAccent)
        } else {
          Text($r('app.string.collab_create_invite'))
            .fontColor(this.c().onAccent)
            .fontSize(TypeSize.callout)
            .fontWeight(FontWeights.callout)
        }
      }
      .width('100%')
      .height(Size.hitTarget + 4)
      .backgroundColor(this.c().accent)
      .enabled(!this.busy)
      .onClick(() => this.createInvite())
      .id('inviteCreate')

      if (this.newLink.length > 0 && CollabCenter.overLan()) {
        // In the same room: the other device scans it.
        QRCode(this.newLink)
          .width(200)
          .height(200)
          .accessibilityText($r('app.string.collab_invite_qr'))
          .id('inviteQr')
        Text($r('app.string.collab_invite_ready_lan'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      if (this.newLink.length > 0) {
        Text(ltr(this.newLink))
          .fontSize(TypeSize.footnote)
          .fontFamily('monospace')
          .fontColor(this.c().onSurface)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding(Spacing.s3)
          .borderRadius(Radius.m)
          .backgroundColor(this.c().surfaceSunken)
          .copyOption(CopyOptions.LocalDevice)
          .id('inviteLink')
        Row({ space: Spacing.s3 }) {
          Button($r('app.string.collab_copy'))
            .fontColor(this.c().accent)
            .backgroundColor(this.c().accentContainer)
            .height(Size.hitTarget)
            .layoutWeight(1)
            .onClick(() => copyText(this.newLink, $r('app.string.collab_copied')))
            .id('inviteCopy')
          Button($r('app.string.collab_share'))
            .fontColor(this.c().onAccent)
            .backgroundColor(this.c().accent)
            .height(Size.hitTarget)
            .layoutWeight(1)
            .onClick(() => this.shareLink(this.newLink))
            .id('inviteShare')
        }
        .width('100%')
        Text($r('app.string.collab_link_note'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  invitesCard() {
    Column() {
      ForEach(this.invites, (inv: Invite, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.link, color: this.c().onSurfaceMuted })
          Column({ space: 2 }) {
            Text(roleLabel(inv.role))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
            Text(inv.confirm ? $r('app.string.collab_invite_asks') : $r('app.string.collab_invite_open'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          if (inv.link.length > 0) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              InkIcon({ path: IconPaths.duplicate, iconSize: 20, color: this.c().onSurface })
            }
            .width(Size.hitTarget)
            .height(Size.hitTarget)
            .backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.collab_copy'))
            .onClick(() => copyText(inv.link, $r('app.string.collab_copied')))
          }
          Button($r('app.string.collab_revoke'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
            .backgroundColor(Color.Transparent)
            .height(Size.hitTarget)
            .onClick(() => this.revoke(inv))
            .id(`revokeInvite-${inv.id}`)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget + 12 })
        .padding(edges(Spacing.s4, Spacing.s2, Spacing.s2, Spacing.s2))
      }, (inv: Invite) => inv.id)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  groupTitle(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s4, 0, Spacing.s2, 0))
  }

  // Actions

  private saveName(): void {
    const lib = CollabCenter.library();
    const name = this.name.trim();
    if (lib === undefined || name.length === 0) {
      return;
    }
    try {
      lib.setDisplayName(name);
      this.savedName = name;
      this.reload();
      this.toast($r('app.string.collab_name_saved'));
    } catch (e) {
      this.toast($r('app.string.collab_failed', errorText(e)));
    }
  }

  private loadInvites(): void {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return;
    }
    lib.invites().then((list: Invite[]) => {
      this.invites = list.map((i: Invite) => normInvite(i));
    }).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'collab: invites failed: %{public}s', errorText(e));
    });
  }

  private createInvite(): void {
    const lib = CollabCenter.library();
    if (lib === undefined || this.busy) {
      return;
    }
    this.busy = true;
    // Over the LAN an admin always lets people in by hand.
    lib.createInvite(this.inviteRole, this.confirm || CollabCenter.overLan(), INVITE_VALID_HOURS, INVITE_MAX_USES).then((inv: Invite) => {
      this.busy = false;
      this.newLink = normInvite(inv).link;
      this.loadInvites();
    }).catch((e: Error) => {
      this.busy = false;
      this.toast($r('app.string.collab_failed', errorText(e)));
    });
  }

  private revoke(inv: Invite): void {
    const lib = CollabCenter.library();
    if (lib === undefined) {
      return;
    }
    lib.revokeInvite(inv.id).then(() => {
      if (inv.link === this.newLink) {
        this.newLink = '';
      }
      this.invites = this.invites.filter((i: Invite) => i.id !== inv.id);
      this.toast($r('app.string.collab_revoked'));
    }).catch((e: Error) => {
      this.toast($r('app.string.collab_failed', errorText(e)));
    });
  }

  private answer(r: JoinRequest, accept: boolean): void {
    const lib = CollabCenter.library();
    if (lib === undefined || this.answering.length > 0) {
      return;
    }
    this.answering = r.id;
    lib.answerJoinRequest(r.id, accept).then(() => {
      this.answering = '';
      this.requests = this.requests.filter((j: JoinRequest) => j.id !== r.id);
      this.reload();
      if (accept) {
        this.toast($r('app.string.collab_accepted', r.name));
      }
    }).catch((e: Error) => {
      this.answering = '';
      this.toast($r('app.string.collab_failed', errorText(e)));
    });
  }

  private confirmRole(m: Member, role: MemberRole): void {
    if (m.role === role) {
      return;
    }
    promptAction.showDialog(inkDialog({
      title: $r('app.string.collab_role_title', m.name),
      message: $r('app.string.collab_role_body', this.roleText(role)),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.collab_change'), color: this.c().accent }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      const lib = CollabCenter.library();
      lib?.setMemberRole(m.personId, role).then(() => this.reload()).catch((e: Error) => {
        this.toast($r('app.string.collab_failed', errorText(e)));
      });
    }).catch(() => {
      // Dismissed.
    });
  }

  private confirmRemove(m: Member): void {
    promptAction.showDialog(inkDialog({
      title: $r('app.string.collab_remove_title', m.name),
      message: $r('app.string.collab_remove_body'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.c().accent },
        { text: $r('app.string.collab_remove'), color: this.c().danger }
      ]
    })).then((result: promptAction.ShowDialogSuccessResponse) => {
      if (result.index !== 1) {
        return;
      }
      const lib = CollabCenter.library();
      lib?.removeMember(m.personId).then(() => {
        this.reload();
        this.toast($r('app.string.collab_removed', m.name));
      }).catch((e: Error) => {
        this.toast($r('app.string.collab_failed', errorText(e)));
      });
    }).catch(() => {
      // Dismissed.
    });
  }

  /** The system share panel with the link as text. */
  private shareLink(link: string): void {
    try {
      const data = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        content: link
      });
      const controller = new systemShare.ShareController(data);
      controller.show(getContext(this) as common.UIAbilityContext, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DEFAULT
      }).catch((err: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'share failed: %{public}d', err.code);
        copyText(link, $r('app.string.collab_copied'));
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'share failed: %{public}s', errorText(e));
      copyText(link, $r('app.string.collab_copied'));
    }
  }

  /** Owners and admins change everyone but the owner and themselves. */
  private canChange(m: Member): boolean {
    return managesMembers(this.myRole) && !m.thisPerson && m.role !== 'owner' &&
      (this.myRole === 'owner' || m.role !== 'admin');
  }

  private roleText(role: MemberRole): string {
    try {
      return getContext(this).resourceManager.getStringSync(roleLabel(role).id);
    } catch (e) {
      return role;
    }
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
