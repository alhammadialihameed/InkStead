// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { CloudAuth } from '../core/CloudAuth';
import { errorText } from '../core/CoreBridge';
import { CloudOption, cloudOption, cloudOptions } from '../core/LanModel';
import { SyncCenter } from '../core/SyncCenter';
import { serverAddress } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { CloudAuthStatus, startCloudSignIn } from './TransportViews';
import { continueAction, dimmedReason, firstPick, SyncOffer, SyncPick } from './SyncChoice';
import { aiTextMenu } from '../ai/AiTextMenu';

/** The first provider this build has a client id for, else the first one. */
function defaultProvider(): string {
  const options = cloudOptions();
  const configured = options.find((o: CloudOption) => o.configured());
  return configured !== undefined ? configured.provider : options[0].provider;
}

/**
 * "Choose how to sync" (flow 7, style A), shown in Sync and devices while sync is off: Inkstead
 * Sync (not offered yet), your own cloud (OneDrive, Dropbox, Google Drive), your own server, or
 * the same Wi-Fi only. The choice opens its details below the cards and one button starts it.
 * SyncSettingsView takes over once sync is on (and shows the recovery code).
 */
@Component
export struct ChooseSyncView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.cloudAuthVersion') @Watch('readAuth') authVersion: number = 0;
  /** 'cloud', 'server' or 'lan'. */
  @State method: string = 'server';
  @State provider: string = defaultProvider();
  @State server: string = '';
  @State deviceName: string = SyncCenter.deviceName();
  @State busy: boolean = false;
  @State failure: string = '';
  @State authBusy: boolean = false;
  @State hasLan: boolean = false;
  @State hasCloud: boolean = false;
  /**
   * Flow 7 (Choose A4): the first run's last step. Only the ways and one button that names the
   * choice; [onChoose] goes on to Sync and devices with it picked.
   */
  @Prop firstRun: boolean = false;
  /** The way picked on the first run, so this page opens ready to finish it. */
  @Prop initialMethod: string = '';
  @Prop initialProvider: string = '';
  onChoose: (pick: SyncPick) => void = () => {
  };
  /** Sync was turned on with a server or LAN only; the parent reloads and shows the recovery code. */
  onTurnedOn: () => void = () => {
  };

  aboutToAppear(): void {
    this.hasLan = SyncCenter.hasLan();
    this.hasCloud = SyncCenter.hasCloud();
    // Start on the free option that works without anything else to set up in this build.
    const first = firstPick(this.offer());
    this.method = first.method;
    if (first.provider.length > 0) {
      this.provider = first.provider;
    }
    if (this.initialMethod.length > 0 && dimmedReason(this.initialMethod, this.offer()).length === 0) {
      this.method = this.initialMethod;
      if (this.initialProvider.length > 0) {
        this.provider = this.initialProvider;
      }
    }
    this.readAuth();
  }

  readAuth(): void {
    this.authBusy = CloudAuth.busy();
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.choose_title'))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .padding({ bottom: Spacing.s1 })

      this.option('hosted', IconPaths.sparkle, $r('app.string.choose_hosted'), $r('app.string.choose_hosted_sub'),
        false)
      this.option('cloud', IconPaths.cloud, $r('app.string.choose_cloud'),
        dimmedReason('cloud', this.offer()).length > 0 ? $r('app.string.choose_cloud_unavailable') :
          $r('app.string.choose_cloud_sub'), dimmedReason('cloud', this.offer()).length === 0)
      if (this.method === 'cloud') {
        this.cloudDetails()
      }
      this.option('server', IconPaths.server, $r('app.string.choose_server'), $r('app.string.choose_server_sub'),
        true)
      if (this.method === 'server' && !this.firstRun) {
        this.serverDetails()
      }
      this.option('lan', IconPaths.wifi, $r('app.string.choose_lan'), $r('app.string.choose_lan_sub'),
        this.hasLan)
      if (this.method === 'lan' && !this.firstRun) {
        Text($r('app.string.choose_lan_note'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s1))
      }

      if (!this.firstRun) {
      Column({ space: Spacing.s1 }) {
        Text($r('app.string.sync_device_name_label'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        TextInput({ text: this.deviceName })
          .editMenuOptions(aiTextMenu())
          .height(Size.hitTarget + 4)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceSunken)
          .borderRadius(Radius.m)
          .onChange((v: string) => {
            this.deviceName = v;
          })
          .id('syncDeviceName')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ top: Spacing.s2 })
      }

      if (this.failure.length > 0) {
        Text($r('app.string.sync_turn_on_failed', this.failure))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
      }
      if (this.method === 'cloud' && !this.firstRun) {
        CloudAuthStatus({ mode: 'connect' })
      }

      Button() {
        if (this.busy) {
          Row({ space: Spacing.s2 }) {
            LoadingProgress().width(24).height(24).color(this.c().onAccent)
            Text($r('app.string.sync_connecting')).fontColor(this.c().onAccent).fontSize(TypeSize.callout)
          }
        } else {
          Text(this.buttonLabel())
            .fontColor(this.c().onAccent)
            .fontSize(TypeSize.callout)
            .fontWeight(FontWeights.callout)
        }
      }
      .width('100%')
      .height(Size.hitTarget + 4)
      .backgroundColor(this.c().accent)
      .enabled(this.firstRun ? dimmedReason(this.method, this.offer()).length === 0 : this.canStart())
      .onClick(() => {
        if (this.firstRun) {
          this.onChoose(new SyncPick(this.method, this.method === 'cloud' ? this.provider : ''));
        } else {
          this.start();
        }
      })
      .id(this.firstRun ? 'onboardingSync' : 'syncTurnOn')

      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.key, iconSize: 16, color: this.c().onSurfaceMuted })
        Text($r('app.string.choose_e2e'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** One choice card; the selected one has the accent ring. */
  @Builder
  option(id: string, icon: string, title: Resource, sub: Resource, enabled: boolean) {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: icon, color: enabled ? this.c().accent : this.c().onSurfaceMuted })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.callout)
          .fontWeight(FontWeights.callout)
          .fontColor(enabled ? this.c().onSurface : this.c().onSurfaceMuted)
        Text(sub)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Radio({ value: id, group: 'syncMethod' })
        .checked(this.method === id)
        .enabled(enabled)
        .radioStyle({ checkedBackgroundColor: this.c().accent })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 16 })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .borderRadius(Radius.l)
    .backgroundColor(this.method === id ? this.c().accentContainer : this.c().surfaceRaised)
    .border({ width: this.method === id ? 2 : 0, color: this.c().accent, radius: Radius.l })
    .opacity(enabled ? 1 : 0.6)
    .accessibilityGroup(true)
    .onClick(() => {
      if (enabled && !this.busy) {
        this.method = id;
        this.failure = '';
      }
    })
    .id(`syncMethod-${id}`)
  }

  @Builder
  cloudDetails() {
    Column({ space: Spacing.s2 }) {
      ForEach(cloudOptions(), (o: CloudOption) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.cloud, iconSize: 20, color: this.c().onSurface })
          Column({ space: 2 }) {
            Text(o.name)
              .fontSize(TypeSize.body)
              .fontColor(o.configured() ? this.c().onSurface : this.c().onSurfaceMuted)
            if (!o.configured()) {
              Text($r('app.string.cloud_not_configured'))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Radio({ value: `${o.provider}`, group: 'syncProvider' })
            .checked(this.provider === o.provider)
            .enabled(o.configured())
            .radioStyle({ checkedBackgroundColor: this.c().accent })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
        .borderRadius(Radius.m)
        .backgroundColor(this.c().surfaceRaised)
        .opacity(o.configured() ? 1 : 0.6)
        .onClick(() => {
          if (o.configured() && !this.authBusy) {
            this.provider = o.provider;
          }
        })
        .id(`syncProvider-${o.provider}`)
      }, (o: CloudOption) => `${o.provider}`)
      Text($r('app.string.choose_cloud_note'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: Spacing.s4 })
  }

  @Builder
  serverDetails() {
    Column({ space: Spacing.s1 }) {
      Text($r('app.string.sync_server_label'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      TextInput({ text: this.server, placeholder: $r('app.string.sync_server_placeholder') })
        .editMenuOptions(aiTextMenu())
        .type(InputType.URL)
        .height(Size.hitTarget + 4)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .placeholderColor(this.c().onSurfaceMuted)
        .backgroundColor(this.c().surfaceSunken)
        .borderRadius(Radius.m)
        .onChange((v: string) => {
          this.server = v;
        })
        .id('syncServer')
      Text($r('app.string.sync_server_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: Spacing.s4 })
  }

  private selectedCloud(): CloudOption | undefined {
    return cloudOption(this.provider);
  }

  /** What this build can offer (flow 7: a way it cannot offer is dimmed with the reason). */
  private offer(): SyncOffer {
    const providers = cloudOptions().filter((o: CloudOption) => o.configured()).map((o: CloudOption) => `${o.provider}`);
    return new SyncOffer(false, this.hasLan, this.hasCloud ? providers : []);
  }

  private buttonLabel(): ResourceStr {
    if (this.firstRun) {
      const action = continueAction(new SyncPick(this.method, this.provider));
      if (action === 'server') {
        return $r('app.string.choose_connect_server');
      }
    }
    if (this.method === 'cloud') {
      const o = this.selectedCloud();
      return $r('app.string.choose_continue_cloud', o !== undefined ? o.name : '');
    }
    if (this.method === 'lan') {
      return $r('app.string.choose_continue_lan');
    }
    return $r('app.string.sync_turn_on');
  }

  private canStart(): boolean {
    if (this.busy || this.authBusy || this.deviceName.trim().length === 0) {
      return false;
    }
    if (this.method === 'cloud') {
      const o = this.selectedCloud();
      return this.hasCloud && o !== undefined && o.configured();
    }
    if (this.method === 'lan') {
      return this.hasLan;
    }
    return this.server.trim().length > 0;
  }

  private start(): void {
    if (!this.canStart()) {
      return;
    }
    this.failure = '';
    if (this.method === 'cloud') {
      const o = this.selectedCloud();
      if (o !== undefined) {
        startCloudSignIn(getContext(this) as common.UIAbilityContext, o, 'connect', '');
      }
      return;
    }
    const method = this.method;
    const server = serverAddress(this.server);
    const name = this.deviceName.trim();
    this.busy = true;
    // Let the button show "Connecting" before the call; the core does not block on the network.
    setTimeout(() => {
      try {
        if (method === 'lan') {
          SyncCenter.enableLanOnly(name);
        } else {
          SyncCenter.enable(server, name);
        }
        this.busy = false;
        this.onTurnedOn();
      } catch (e) {
        this.busy = false;
        this.failure = errorText(e);
        hilog.error(0x0000, 'Inkstead', 'turning on sync failed: %{public}s', this.failure);
      }
    }, 0);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
