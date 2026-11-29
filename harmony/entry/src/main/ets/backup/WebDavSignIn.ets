// SPDX-License-Identifier: GPL-3.0-or-later

import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { NextcloudCredentials, NextcloudLogin } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { nextcloudLoginStart, nextcloudPoll } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import {
  BACKUP_SERVER_PLACEHOLDER,
  backupErrorText,
  canConnect,
  canStartNextcloud,
  NEXTCLOUD_POLL_MS,
  NEXTCLOUD_TIMED_OUT
} from './BackupModel';
import { NextcloudSignIn } from './NextcloudSignIn';
import { addressToEdit, showsEditAddress, WebDavAddress } from './WebDavAddress';
import { aiTextMenu } from '../ai/AiTextMenu';
import {
  InkButton,
  InkButtonVariant,
  InkSegment,
  InkSegmentedControl,
  InkTextField
} from 'inkdesign';

/** Opens a page in the system browser. */
export function openInBrowser(context: common.UIAbilityContext, url: string): Promise<void> {
  const want: Want = {
    action: 'ohos.want.action.viewData',
    entities: ['entity.system.browsable'],
    uri: url
  };
  return context.startAbility(want).catch((err: BusinessError) => {
    hilog.error(0x0000, 'Inkstead', 'nextcloud: opening the browser failed: %{public}d', err.code);
    throw new Error(`the browser did not open (${err.code})`);
  });
}

/**
 * Signing in to a WebDAV server (SYN-19), for backups and for folder sync: Nextcloud through
 * Login Flow v2 (its own page in the browser hands Inkstead an app password), or any other
 * WebDAV server with its address, user name and app password. Hands the address, user and
 * password to `onSignedIn`; the caller checks them with the core and shows `error` when that fails.
 * When the core refused a plain http:// address (`needsHttps`, #877) the form offers "Edit address": the address and
 * user name of the attempt, or the prefilled ones, back in the Other WebDAV fields with the address focused.
 */
@Component
export struct WebDavSignIn {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The caller is checking what was handed over. */
  @Prop busy: boolean = false;
  /** The caller's error, from the core; '' for none. */
  @Prop error: string = '';
  /** Prefix for the ids, so two cards on one screen differ. */
  @Prop idPrefix: string = 'webdav';
  /** The core refused the address for plain http (#877): offer "Edit address". */
  @Prop needsHttps: boolean = false;
  /** The address and user name to start from (the running sync's, for "Edit address"); '' for none. */
  @Prop prefillUrl: string = '';
  @Prop prefillUser: string = '';
  confirmLabel: ResourceStr = $r('app.string.backup_connect');
  @State mode: string = 'nextcloud';
  @State server: string = '';
  @State url: string = '';
  @State user: string = '';
  @State password: string = '';
  @State phase: string = 'idle';
  @State flowError: string = '';
  onSignedIn: (url: string, user: string, password: string) => void = () => {
  };
  private flow: NextcloudSignIn | undefined = undefined;
  private timer: number = -1;
  /** The address and user name last handed to `onSignedIn`. */
  private attempt: WebDavAddress | undefined = undefined;

  aboutToAppear(): void {
    if (this.prefillUrl.length > 0) {
      this.fill(new WebDavAddress(this.prefillUrl, this.prefillUser));
    }
    const context = getContext(this) as common.UIAbilityContext;
    this.flow = new NextcloudSignIn(
      (server: string): Promise<NextcloudLogin> => nextcloudLoginStart(server),
      (login: NextcloudLogin): Promise<NextcloudCredentials | null> => nextcloudPoll(login),
      (url: string): Promise<void> => openInBrowser(context, url),
      () => this.read());
  }

  aboutToDisappear(): void {
    this.stopTimer();
    this.flow?.cancel();
  }

  build() {
    Column({ space: Spacing.s3 }) {
      InkSegmentedControl({
        segments: [new InkSegment('Nextcloud'), new InkSegment($r('app.string.wd_other'))],
        selected: this.mode === 'webdav' ? 1 : 0,
        available: !this.busy && this.phase !== 'browser' && this.phase !== 'starting',
        onSelect: (index: number) => {
          this.mode = index === 1 ? 'webdav' : 'nextcloud';
          this.flowError = '';
        }
      })
      .id(`${this.idPrefix}Mode`)

      if (this.mode === 'nextcloud') {
        this.nextcloudContent()
      } else {
        this.webdavContent()
      }
      if (this.shownError().length > 0) {
        Text(this.shownError() === NEXTCLOUD_TIMED_OUT ? $r('app.string.wd_nextcloud_timed_out') :
          $r('app.string.wd_failed', backupErrorText(this.shownError())))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .id(`${this.idPrefix}Error`)
      }
      if (showsEditAddress(this.needsHttps, this.flowError, this.busy)) {
        Text($r('app.string.wd_use_https'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        InkButton({
          label: $r('app.string.wd_edit_address'),
          variant: InkButtonVariant.QUIET,
          controlId: `${this.idPrefix}EditAddress`,
          onTap: () => this.editAddress()
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  nextcloudContent() {
    Text($r('app.string.wd_nextcloud_hint'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
    if (this.phase === 'browser') {
      Row({ space: Spacing.s2 }) {
        LoadingProgress().width(24).height(24).color(this.c().accent)
        Text($r('app.string.wd_nextcloud_waiting'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
      }
      .width('100%')
      InkButton({
        label: $r('app.string.cancel'),
        variant: InkButtonVariant.SECONDARY,
        controlId: `${this.idPrefix}NextcloudCancel`,
        onTap: () => this.cancel()
      })
    } else {
      this.field($r('app.string.wd_nextcloud_server'), BACKUP_SERVER_PLACEHOLDER, this.server, InputType.URL,
        `${this.idPrefix}NextcloudServer`, (v: string) => {
          this.server = v;
        })
      this.confirmButton($r('app.string.wd_nextcloud_sign_in'), this.phase === 'starting' || this.busy,
        canStartNextcloud(this.server), `${this.idPrefix}NextcloudSignIn`, () => this.startNextcloud())
    }
  }

  @Builder
  webdavContent() {
    this.field($r('app.string.backup_server_label'), BACKUP_SERVER_PLACEHOLDER, this.url, InputType.URL,
      `${this.idPrefix}Server`, (v: string) => {
        this.url = v;
      })
    this.field($r('app.string.backup_user_label'), '', this.user, InputType.Normal, `${this.idPrefix}User`,
      (v: string) => {
        this.user = v;
      })
    this.field($r('app.string.backup_password_label'), '', this.password, InputType.Password,
      `${this.idPrefix}Password`, (v: string) => {
        this.password = v;
      })
    Text($r('app.string.backup_password_footer'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
    this.confirmButton(this.confirmLabel, this.busy, canConnect(this.url, this.user, this.password),
      `${this.idPrefix}Connect`, () => this.handOver(this.url.trim(), this.user.trim(), this.password))
  }

  @Builder
  confirmButton(label: ResourceStr, working: boolean, ready: boolean, buttonId: string, onTap: () => void) {
    // While it connects the button says so and waits.
    InkButton({
      label: working ? $r('app.string.backup_connecting') : label,
      variant: InkButtonVariant.PRIMARY,
      available: !working && ready,
      fill: true,
      controlId: buttonId,
      onTap: onTap
    })
  }

  @Builder
  field(label: Resource, placeholder: ResourceStr, value: string, type: InputType, fieldId: string,
    onValue: (v: string) => void) {
    Column({ space: Spacing.s1 }) {
      InkTextField({
        label: label,
        value: value,
        placeholder: placeholder,
        inputType: type,
        available: !this.busy,
        controlId: fieldId,
        editMenu: aiTextMenu(),
        onValue: (v: string) => onValue(v)
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(0, 0, 0, 0))
  }

  private startNextcloud(): void {
    const flow = this.flow;
    if (flow === undefined || !canStartNextcloud(this.server)) {
      return;
    }
    flow.start(this.server.trim(), Date.now()).then(() => {
      if (flow.phase === 'browser') {
        this.startTimer();
      }
    });
  }

  private cancel(): void {
    this.stopTimer();
    this.flow?.cancel();
  }

  private read(): void {
    const flow = this.flow;
    if (flow === undefined) {
      return;
    }
    this.phase = flow.phase;
    this.flowError = flow.phase === 'failed' ? flow.error : '';
    if (flow.phase === 'done') {
      this.stopTimer();
      const creds = flow.take();
      this.phase = 'idle';
      if (creds !== null) {
        this.handOver(creds.webdavUrl, creds.loginName, creds.appPassword);
      }
    } else if (flow.phase !== 'browser') {
      this.stopTimer();
    }
  }

  private startTimer(): void {
    this.stopTimer();
    this.timer = setInterval(() => {
      this.flow?.tick(Date.now());
    }, NEXTCLOUD_POLL_MS);
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private handOver(url: string, user: string, password: string): void {
    this.attempt = new WebDavAddress(url, user);
    this.onSignedIn(url, user, password);
  }

  /** The Other WebDAV fields with this address and user name; the password stays empty. */
  private fill(address: WebDavAddress): void {
    this.mode = 'webdav';
    this.url = address.url;
    this.user = address.user;
  }

  /** #877: back to the address, to change http:// to https:// (or to the server's https address). */
  private editAddress(): void {
    const prefill = this.prefillUrl.length > 0 ? new WebDavAddress(this.prefillUrl, this.prefillUser) : undefined;
    const address = addressToEdit(this.attempt, prefill);
    if (address !== undefined) {
      this.fill(address);
    } else {
      this.mode = 'webdav';
    }
    this.flowError = '';
    // After the fields are built (the mode may just have changed).
    setTimeout(() => focusControl.requestFocus(`${this.idPrefix}Server`), 0);
  }

  private shownError(): string {
    return this.flowError.length > 0 ? this.flowError : this.error;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
