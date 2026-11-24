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
import { aiTextMenu } from '../ai/AiTextMenu';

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

  aboutToAppear(): void {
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
      Row({ space: 2 }) {
        this.modeTab('nextcloud', 'Nextcloud')
        this.modeTab('webdav', $r('app.string.wd_other'))
      }
      .width('100%')
      .padding(2)
      .borderRadius(Radius.m + 2)
      .backgroundColor(this.c().surfaceSunken)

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
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  modeTab(key: string, label: ResourceStr) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontWeight(FontWeights.callout)
      .fontColor(this.mode === key ? this.c().onAccentContainer : this.c().onSurface)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(Size.hitTarget - 8)
      .borderRadius(Radius.m)
      .backgroundColor(this.mode === key ? this.c().accentContainer : Color.Transparent)
      .enabled(!this.busy && this.phase !== 'browser' && this.phase !== 'starting')
      .onClick(() => {
        this.mode = key;
        this.flowError = '';
      })
      .id(`${this.idPrefix}Mode-${key}`)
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
      Button($r('app.string.cancel'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().accent)
        .backgroundColor(this.c().accentContainer)
        .height(Size.hitTarget - 8)
        .onClick(() => this.cancel())
        .id(`${this.idPrefix}NextcloudCancel`)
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
      `${this.idPrefix}Connect`, () => this.onSignedIn(this.url.trim(), this.user.trim(), this.password))
  }

  @Builder
  confirmButton(label: ResourceStr, working: boolean, ready: boolean, buttonId: string, onTap: () => void) {
    Button() {
      if (working) {
        Row({ space: Spacing.s2 }) {
          LoadingProgress().width(24).height(24).color(this.c().onAccent)
          Text($r('app.string.backup_connecting')).fontColor(this.c().onAccent).fontSize(TypeSize.callout)
        }
      } else {
        Text(label)
          .fontColor(this.c().onAccent)
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.callout)
      }
    }
    .width('100%')
    .height(Size.hitTarget + 4)
    .backgroundColor(this.c().accent)
    .enabled(!working && ready)
    .opacity(!working && !ready ? 0.5 : 1)
    .onClick(onTap)
    .id(buttonId)
  }

  @Builder
  field(label: Resource, placeholder: ResourceStr, value: string, type: InputType, fieldId: string,
    onValue: (v: string) => void) {
    Column({ space: Spacing.s1 }) {
      Text(label)
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      TextInput({ text: value, placeholder: placeholder })
        .editMenuOptions(aiTextMenu())
        .type(type)
        .height(Size.hitTarget + 4)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .placeholderColor(this.c().onSurfaceMuted)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(Radius.m)
        .enabled(!this.busy)
        .onChange((v: string) => onValue(v))
        .id(fieldId)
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
        this.onSignedIn(creds.webdavUrl, creds.loginName, creds.appPassword);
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

  private shownError(): string {
    return this.flowError.length > 0 ? this.flowError : this.error;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
