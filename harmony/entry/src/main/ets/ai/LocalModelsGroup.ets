// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from '../design/SheetStyle';
import { connection } from '@kit.NetworkKit';
import { promptAction } from '@kit.ArkUI';
import { AiAssistant, AiLocalModel, AiLocalStatus, ModelDownload } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { formatSize } from '../common/Format';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { DeviceStore } from '../knowledge/DeviceStore';
import { SpeechKeys } from '../speech/SpeechCenter';
import { deviceRamMb } from '../speech/SpeechSettingsSection';
import { failureOf } from './AiModel';
import { InkButton, InkButtonVariant } from 'inkdesign';

/**
 * The local models (AUD-15): answer models and the embedding model for search by meaning, from
 * the signed model list. They are downloaded into the app's data, never part of the app, and
 * loaded into llama.cpp in the core. `chosen` is the answer model "Local model" uses.
 */
@Component
export struct LocalModelsGroup {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop chosen: string = '';
  @State models: AiLocalModel[] = [];
  @State status: AiLocalStatus = { runtime: false };
  @State downloading: string = '';
  @State progress: number = 0;
  ai: AiAssistant | undefined = undefined;
  onUse: (id: string) => void = () => {
  };
  onStatus: (status: AiLocalStatus) => void = () => {
  };
  private ram: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    this.ram = deviceRamMb() * 1024 * 1024;
    this.reload(true);
  }

  aboutToDisappear(): void {
    this.stopPolling();
  }

  build() {
    Column() {
      Text($r('app.string.ai_local_models'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: Spacing.s4, top: Spacing.s6, bottom: Spacing.s2, right: Spacing.s4 })
      Column() {
        if (this.models.length === 0) {
          this.note($r('app.string.ai_local_no_list'))
          InkButton({
            label: $r('app.string.ai_local_refresh'),
            variant: InkButtonVariant.QUIET,
            controlId: 'aiLocalRefresh',
            onTap: () => this.reload(true)
          })
        }
        ForEach(this.models, (m: AiLocalModel) => {
          this.row(m)
          Divider().color(this.c().outline)
        }, (m: AiLocalModel) => `${m.id}-${m.installed}-${this.status.chat}-${this.status.embed}`)
        if (!this.status.runtime) {
          this.note($r('app.string.ai_local_no_runtime'))
        }
        if (this.status.error !== undefined && this.status.error !== null) {
          this.note(this.status.error)
        }
        this.note($r('app.string.ai_local_footer', formatSize(this.ram, AppSettings.localeTag())))
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      .id('aiLocalModels')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  row(m: AiLocalModel) {
    Row({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        Row({ space: Spacing.s2 }) {
          Text(m.id)
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
          if (m.recommended) {
            Text($r('app.string.speech_recommended')).fontSize(TypeSize.caption).fontColor(this.c().accent)
          }
          if (this.inUse(m)) {
            Text($r('app.string.ai_local_in_use')).fontSize(TypeSize.caption).fontColor(this.c().accent)
          }
        }
        Text(this.detail(m))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        if (this.downloading === m.id) {
          Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
            .color(this.c().accent)
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        if (m.kind === 'llm' && m.installed && this.status.runtime && this.chosen !== m.id) {
          this.onUse(m.id);
          this.reload(false);
        }
      })
      if (this.downloading === m.id) {
        this.action($r('app.string.audio_stop'), this.c().accent, () => this.ai?.stopLocalModelDownload(m.id))
      } else if (m.installed) {
        this.action($r('app.string.voice_delete'), this.c().danger, () => this.remove(m))
      } else if (m.downloadable && m.fits && this.downloading.length === 0) {
        this.action($r('app.string.speech_download'), this.c().accent, () => {
          this.download(m);
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .id(`aiLocal-${m.id}`)
  }

  @Builder
  action(label: Resource, color: ResourceColor, onTap: () => void) {
    Text(label)
      .fontSize(TypeSize.body)
      .fontColor(color)
      .padding({ left: Spacing.s2, right: Spacing.s2 })
      .constraintSize({ minHeight: Size.hitTarget })
      .onClick(onTap)
  }

  @Builder
  note(text: ResourceStr) {
    Text(text)
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s3 })
  }

  private inUse(m: AiLocalModel): boolean {
    return m.kind === 'embed' ? this.status.embed === m.id : this.status.chat === m.id;
  }

  private detail(m: AiLocalModel): string {
    const parts: string[] = [this.str(m.kind === 'embed' ? $r('app.string.ai_local_vectors') : $r('app.string.ai_local_answers'))];
    if (m.size > 0) {
      parts.push(formatSize(m.size, AppSettings.localeTag()));
    }
    if (m.license.length > 0) {
      parts.push(m.license);
    }
    if (m.installed && m.newerVersion !== undefined && m.newerVersion !== null) {
      parts.push(this.str($r('app.string.speech_update')));
    } else if (!m.installed && !m.fits) {
      parts.push(this.str($r('app.string.speech_too_big')));
    }
    return parts.join(' · ');
  }

  private async reload(refresh: boolean): Promise<void> {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    if (refresh) {
      try {
        await ai.refreshModelList(null);
      } catch (e) {
        // Offline or no published list: what is installed still shows.
      }
    }
    try {
      this.models = ai.localModels(this.ram);
      this.status = await ai.loadLocalModels(this.ram);
    } catch (e) {
      this.models = [];
    }
    this.onStatus(this.status);
    if (this.status.embed !== undefined && this.status.embed !== null) {
      ai.updateIndex().catch(() => {
        // Tried again on the next change.
      });
    }
  }

  private async download(m: AiLocalModel): Promise<void> {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    if (DeviceStore.get(getContext(this), SpeechKeys.WIFI_ONLY, 'true') === 'true' && await this.metered()) {
      inkToast({ message: $r('app.string.ai_local_wifi_needed'), duration: Motion.toastHold });
      return;
    }
    this.downloading = m.id;
    this.progress = 0;
    this.timer = setInterval(() => {
      const d: ModelDownload | null = ai.localModelDownload(m.id);
      if (d !== null && d.total > 0) {
        this.progress = Math.round(d.bytes * 100 / d.total);
      }
    }, 500);
    try {
      await ai.downloadLocalModel(m.id, this.ram, null);
    } catch (e) {
      inkToast({ message: failureOf(e as Object).detail, duration: Motion.toastHold });
    } finally {
      this.stopPolling();
      this.downloading = '';
      this.reload(false);
    }
  }

  private remove(m: AiLocalModel): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      ai.deleteLocalModel(m.id);
      if (this.chosen === m.id) {
        this.onUse('');
      }
    } catch (e) {
      inkToast({ message: failureOf(e as Object).detail, duration: Motion.toastHold });
    }
    this.reload(false);
  }

  private async metered(): Promise<boolean> {
    try {
      const net = await connection.getDefaultNet();
      const caps = await connection.getNetCapabilities(net);
      return caps.bearerTypes.indexOf(connection.NetBearType.BEARER_CELLULAR) >= 0;
    } catch (e) {
      return false;
    }
  }

  private stopPolling(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private str(r: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(r.id);
    } catch (e) {
      return '';
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
