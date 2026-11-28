// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from '../components/SettingsGroups';
import { i18n } from '@kit.LocalizationKit';
import { connection } from '@kit.NetworkKit';
import { promptAction } from '@kit.ArkUI';
import { hidebug } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, MathModelInfo, ModelDownload, SpeakerModel, SpeechModel, SpeechModelTier } from 'libinkstead_ohos.so';
import { formatSize } from '../common/Format';
import { AppSettings } from '../common/AppSettings';
import { appLibrary, errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { DeviceStore } from '../knowledge/DeviceStore';
import { hasSpeech, SpeechCenter, SpeechKeys } from './SpeechCenter';
import { transcribeWhen } from './SpeechModel';
import { cleanSpeechError, effectiveModel, isMissingModelList, LANGUAGES, modelListNotOnline } from './SpeechModel';
import { InkButton, InkButtonVariant, InkSelection, InkSwitch } from 'inkdesign';

// Settings for voice notes and transcription (AUD-07 to AUD-09): record by, when to transcribe,
// language, translate, vocabulary, transcript times, the model list with download, progress,
// stop and delete, and Wi-Fi only. The values live on this device.

class Choice {
  id: string;
  label: ResourceStr;

  constructor(id: string, label: ResourceStr) {
    this.id = id;
    this.label = label;
  }
}

function tierLabel(m: SpeechModel): Resource {
  const tier: SpeechModelTier = m.tier;
  switch (tier) {
    case 'veryfast':
      return $r('app.string.speech_tier_very_fast');
    case 'fast':
      return $r('app.string.speech_tier_fast');
    case 'accurate':
      return $r('app.string.speech_tier_accurate');
    case 'veryaccurate':
      return $r('app.string.speech_tier_very_accurate');
    case 'english':
      return m.id.startsWith('base') ? $r('app.string.speech_tier_english_fast') : $r('app.string.speech_tier_english');
    default:
      return $r('app.string.speech_tier_standard');
  }
}

/** This device's memory in MB, 0 when not known. */
export function deviceRamMb(): number {
  try {
    return Math.round(Number(hidebug.getSystemMemInfo().totalMem) / 1024);
  } catch (e) {
    return 0;
  }
}

@Component
export struct SpeechSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State epoch: number = 0;
  @State models: SpeechModel[] = [];
  @State speakerModels: SpeakerModel[] = [];
  @State mathModels: MathModelInfo[] = [];
  @State downloading: string = '';
  @State progress: number = 0;
  private lib: InkLibrary | undefined = undefined;
  private ram: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    // Flow 5 R2: the choices before it read as Ask / Always / Never now.
    const ctx = getContext(this);
    const when = DeviceStore.get(ctx, SpeechKeys.WHEN, 'ask');
    if (when === 'charging') {
      DeviceStore.put(ctx, SpeechKeys.WHILE_CHARGING, 'true');
    }
    if (transcribeWhen(when) !== when) {
      DeviceStore.put(ctx, SpeechKeys.WHEN, transcribeWhen(when));
    }
    const lib = appLibrary(getContext(this));
    if (!hasSpeech(lib)) {
      return;
    }
    this.lib = lib;
    this.ram = deviceRamMb();
    this.loadModels();
    lib.refreshSpeechManifest(null).then(() => this.loadModels()).catch(() => {
      // Offline or no published list: the catalog still shows.
    });
  }

  aboutToDisappear(): void {
    this.stopPolling();
  }

  build() {
    Column() {
      this.groupTitle($r('app.string.speech_settings_voice'))
      Column() {
        this.choiceRow($r('app.string.speech_set_record'), SpeechKeys.RECORD_MODE, 'hold', [
          new Choice('hold', $r('app.string.speech_record_hold')),
          new Choice('tap', $r('app.string.speech_record_tap'))
        ])
        Divider().color(this.c().outline)
        this.toggleRow($r('app.string.speech_set_live'), SpeechKeys.LIVE, false)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      Text($r('app.string.speech_voice_footer'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2 })

      this.groupTitle($r('app.string.speech_settings_transcription'))
      Column() {
        // Flow 5 R2: Ask (default), Always (with While charging under it), Never.
        this.choiceRow($r('app.string.speech_set_when'), SpeechKeys.WHEN, 'ask', [
          new Choice('ask', $r('app.string.speech_when_ask')),
          new Choice('always', $r('app.string.speech_when_always')),
          new Choice('never', $r('app.string.speech_when_never'))
        ])
        if (this.stored(SpeechKeys.WHEN, 'ask', this.epoch) === 'always') {
          Divider().color(this.c().outline)
          this.toggleRow($r('app.string.speech_when_charging'), SpeechKeys.WHILE_CHARGING, false)
        }
        Divider().color(this.c().outline)
        this.choiceRow($r('app.string.speech_set_language'), SpeechKeys.LANGUAGE, 'auto', this.languages())
        Divider().color(this.c().outline)
        this.toggleRow($r('app.string.speech_set_translate'), SpeechKeys.TRANSLATE, false)
        Divider().color(this.c().outline)
        this.toggleRow($r('app.string.speech_set_vocabulary'), SpeechKeys.VOCABULARY, true)
        Divider().color(this.c().outline)
        this.toggleRow($r('app.string.speech_set_times'), SpeechKeys.SHOW_TIMES, false)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      Text($r('app.string.speech_transcription_footer'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2 })

      if (this.lib !== undefined) {
        // Settings search leads here for "speech" (#177): the models, not only the AI engine.
        Column() {
          this.groupTitle($r('app.string.speech_settings_models'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .id('speechModels')
        Column() {
          ForEach(this.models, (m: SpeechModel, i: number) => {
            if (i > 0) {
              Divider().color(this.c().outline)
            }
            this.modelRow(m, this.epoch)
          }, (m: SpeechModel) => `${m.id}:${m.installed}:${this.downloading === m.id}`)
          Divider().color(this.c().outline)
          this.toggleRow($r('app.string.speech_set_wifi'), SpeechKeys.WIFI_ONLY, true)
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
        Text($r('app.string.speech_models_footer'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2 })

        this.groupTitle($r('app.string.speech_settings_speakers'))
        Column() {
          Row() {
            Text($r('app.string.speech_set_speakers'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .layoutWeight(1)
            InkSwitch({
              isOn: this.speakersOn(this.epoch),
              available: this.speakerInstalled(),
              label: $r('app.string.speech_set_speakers'),
              controlId: 'speechSpeakers',
              onToggle: (on: boolean) => {
                DeviceStore.put(getContext(this), SpeechKeys.SPEAKERS, on ? 'true' : 'false');
                this.epoch++;
              }
            })
          }
          .width('100%')
          .constraintSize({ minHeight: Size.hitTarget })
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
          ForEach(this.speakerModels, (m: SpeakerModel) => {
            Divider().color(this.c().outline)
            this.speakerRow(m)
          }, (m: SpeakerModel) => `${m.id}:${m.installed}:${this.downloading === m.id}`)
          if (this.speakerModels.length === 0) {
            Divider().color(this.c().outline)
            Text($r('app.string.speech_speakers_none'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .width('100%')
              .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
          }
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
        Text($r('app.string.speech_speakers_footer'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2 })

        // AUD-18: the math model that reads handwritten formulas on this tablet.
        this.groupTitle($r('app.string.speech_settings_math'))
        Column() {
          ForEach(this.mathModels, (m: MathModelInfo, i: number) => {
            if (i > 0) {
              Divider().color(this.c().outline)
            }
            this.mathRow(m)
          }, (m: MathModelInfo) => `${m.id}:${m.installed}:${this.downloading === m.id}`)
          if (this.mathModels.length === 0) {
            Text($r('app.string.speech_math_none'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
              .width('100%')
              .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
          }
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
        Text($r('app.string.speech_math_footer'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  groupTitle(label: Resource) {
    // Flow 8: where these settings live.
    SettingsSectionHeader({ title: label, scope: 'device' })
  }

  @Builder
  toggleRow(label: Resource, key: string, fallback: boolean) {
    Row() {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: this.boolOf(key, fallback, this.epoch),
        label: label,
        onToggle: (on: boolean) => {
          DeviceStore.put(getContext(this), key, on ? 'true' : 'false');
          this.epoch++;
        }
      })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
  }

  @Builder
  choiceRow(label: Resource, key: string, fallback: string, choices: Choice[]) {
    Column({ space: Spacing.s2 }) {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(choices, (ch: Choice) => {
            Text(ch.label)
              .fontSize(TypeSize.subhead)
              .fontColor(this.stored(key, fallback, this.epoch) === ch.id ? this.c().onAccentContainer : this.c().onSurface)
              .backgroundColor(this.stored(key, fallback, this.epoch) === ch.id ? this.c().accentContainer :
                this.c().surfaceSunken)
              .border(InkSelection.controlEdge(this.c(), this.stored(key, fallback, this.epoch) === ch.id))
              .responseRegion([{ x: 0, y: -10, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
              .accessibilitySelected(this.stored(key, fallback, this.epoch) === ch.id)
              .borderRadius(Radius.full)
              .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s1, bottom: Spacing.s1 })
              .onClick(() => {
                DeviceStore.put(getContext(this), key, ch.id);
                this.epoch++;
              })
          }, (ch: Choice) => ch.id)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
  }

  @Builder
  modelRow(m: SpeechModel, epoch: number) {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Row({ space: Spacing.s2 }) {
          Text(tierLabel(m))
            .fontSize(TypeSize.body)
            .fontWeight(this.chosen(epoch) === m.id ? FontWeights.title : FontWeights.body)
            .fontColor(this.c().onSurface)
          if (m.recommended) {
            Text($r('app.string.speech_recommended'))
              .fontSize(TypeSize.caption)
              .fontColor(this.c().accent)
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
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        if (m.installed) {
          DeviceStore.put(getContext(this), SpeechKeys.MODEL, m.id);
          this.epoch++;
        }
      })
      if (this.downloading === m.id) {
        InkButton({
          label: $r('app.string.speech_stop'),
          variant: InkButtonVariant.QUIET,
          onTap: () => this.lib?.stopSpeechModelDownload(m.id)
        })
      } else if (m.installed) {
        InkButton({
          label: $r('app.string.speech_delete'),
          variant: InkButtonVariant.QUIET_DANGER,
          onTap: () => this.remove(m)
        })
      } else {
        InkButton({
          label: $r('app.string.speech_download'),
          variant: InkButtonVariant.QUIET,
          available: m.fits && this.downloading.length === 0,
          controlId: 'speechDownload',
          onTap: () => this.download(m)
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s2, top: Spacing.s2, bottom: Spacing.s2 })
  }

  @Builder
  speakerRow(m: SpeakerModel) {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Text($r('app.string.speech_speaker_model'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(this.speakerDetail(m))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        if (this.downloading === m.id) {
          Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
            .color(this.c().accent)
            .width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.downloading === m.id) {
        InkButton({
          label: $r('app.string.speech_stop'),
          variant: InkButtonVariant.QUIET,
          onTap: () => this.lib?.stopSpeechModelDownload(m.id)
        })
      } else if (m.installed) {
        InkButton({
          label: $r('app.string.speech_delete'),
          variant: InkButtonVariant.QUIET_DANGER,
          onTap: () => this.removeSpeaker(m)
        })
      } else {
        InkButton({
          label: $r('app.string.speech_download'),
          variant: InkButtonVariant.QUIET,
          available: m.available && this.downloading.length === 0,
          controlId: 'speakerDownload',
          onTap: () => this.downloadSpeaker(m)
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s2, top: Spacing.s2, bottom: Spacing.s2 })
  }

  @Builder
  mathRow(m: MathModelInfo) {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Text($r('app.string.speech_math_model'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(this.speakerDetail(m))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        if (this.downloading === m.id) {
          Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
            .color(this.c().accent)
            .width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.downloading === m.id) {
        InkButton({
          label: $r('app.string.speech_stop'),
          variant: InkButtonVariant.QUIET,
          onTap: () => this.lib?.stopSpeechModelDownload(m.id)
        })
      } else if (m.installed) {
        InkButton({
          label: $r('app.string.speech_delete'),
          variant: InkButtonVariant.QUIET_DANGER,
          onTap: () => this.removeMath(m)
        })
      } else {
        InkButton({
          label: $r('app.string.speech_download'),
          variant: InkButtonVariant.QUIET,
          available: m.available && this.downloading.length === 0,
          controlId: 'mathDownload',
          onTap: () => this.downloadMath(m)
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s2, top: Spacing.s2, bottom: Spacing.s2 })
  }

  private async downloadMath(m: MathModelInfo): Promise<void> {
    const lib = this.lib;
    if (lib === undefined || typeof lib.downloadMathModel !== 'function') {
      return;
    }
    if (this.boolOf(SpeechKeys.WIFI_ONLY, true, this.epoch) && await this.metered()) {
      promptAction.showToast({ message: $r('app.string.speech_wifi_needed'), duration: Motion.toastHold });
      return;
    }
    this.downloading = m.id;
    this.progress = 0;
    this.timer = setInterval(() => {
      const d: ModelDownload | null = lib.speechModelDownload(m.id);
      if (d !== null && d.total > 0) {
        this.progress = Math.round(d.bytes * 100 / d.total);
      }
    }, 500);
    try {
      await lib.downloadMathModel(m.id, null);
    } catch (e) {
      promptAction.showToast({ message: await this.downloadFailure(lib, e), duration: Motion.toastHold });
    } finally {
      this.stopPolling();
      this.downloading = '';
      this.loadModels();
    }
  }

  private removeMath(m: MathModelInfo): void {
    try {
      this.lib?.deleteMathModel(m.id);
    } catch (e) {
      promptAction.showToast({ message: errorText(e), duration: Motion.toastHold });
    }
    this.loadModels();
  }

  private speakerInstalled(): boolean {
    return this.speakerModels.some((m: SpeakerModel) => m.installed);
  }

  private speakersOn(epoch: number): boolean {
    return this.speakerInstalled() && this.boolOf(SpeechKeys.SPEAKERS, false, epoch);
  }

  private speakerDetail(m: SpeakerModel | MathModelInfo): string {
    const parts: string[] = [m.id];
    if (m.downloadBytes > 0) {
      parts.push(formatSize(m.downloadBytes, AppSettings.localeTag()));
    }
    if (m.installed) {
      parts.push(this.str($r('app.string.speech_downloaded')));
      if (m.newerVersion !== null) {
        parts.push(this.str($r('app.string.speech_update')));
      }
    }
    if (m.license.length > 0) {
      parts.push(m.license);
    }
    return parts.join(' · ');
  }

  private async downloadSpeaker(m: SpeakerModel): Promise<void> {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    if (this.boolOf(SpeechKeys.WIFI_ONLY, true, this.epoch) && await this.metered()) {
      promptAction.showToast({ message: $r('app.string.speech_wifi_needed'), duration: Motion.toastHold });
      return;
    }
    this.downloading = m.id;
    this.progress = 0;
    this.timer = setInterval(() => {
      const d: ModelDownload | null = lib.speechModelDownload(m.id);
      if (d !== null && d.total > 0) {
        this.progress = Math.round(d.bytes * 100 / d.total);
      }
    }, 500);
    try {
      await lib.downloadSpeakerModel(m.id, null);
    } catch (e) {
      promptAction.showToast({ message: await this.downloadFailure(lib, e), duration: Motion.toastHold });
    } finally {
      this.stopPolling();
      this.downloading = '';
      this.loadModels();
    }
  }

  private removeSpeaker(m: SpeakerModel): void {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    try {
      lib.deleteSpeakerModel(m.id);
    } catch (e) {
      promptAction.showToast({ message: errorText(e), duration: Motion.toastHold });
    }
    this.loadModels();
    if (!this.speakerInstalled()) {
      DeviceStore.put(getContext(this), SpeechKeys.SPEAKERS, 'false');
    }
  }

  private languages(): Choice[] {
    return LANGUAGES.map((code: string): Choice => new Choice(code, code === 'auto' ?
      $r('app.string.speech_language_auto') : this.languageName(code)));
  }

  private languageName(code: string): string {
    try {
      return i18n.System.getDisplayLanguage(code, AppSettings.languageTag(), true);
    } catch (e) {
      return code;
    }
  }

  private stored(key: string, fallback: string, epoch: number): string {
    return epoch >= 0 ? DeviceStore.get(getContext(this), key, fallback) : fallback;
  }

  private boolOf(key: string, fallback: boolean, epoch: number): boolean {
    return this.stored(key, fallback ? 'true' : 'false', epoch) === 'true';
  }

  private chosen(epoch: number): string {
    return effectiveModel(this.stored(SpeechKeys.MODEL, '', epoch), this.models);
  }

  private detail(m: SpeechModel): string {
    const parts: string[] = [m.id, formatSize(m.sizeMb * 1000000, AppSettings.localeTag())];
    if (m.installed) {
      parts.push(this.str($r('app.string.speech_downloaded')));
      if (m.newerVersion !== null) {
        parts.push(this.str($r('app.string.speech_update')));
      }
      if (m.unused) {
        parts.push(this.str($r('app.string.speech_unused')));
      }
    } else if (!m.fits) {
      parts.push(this.str($r('app.string.speech_too_big')));
    }
    return parts.join(' · ');
  }

  private loadModels(): void {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    try {
      this.models = lib.speechModels(this.ram);
    } catch (e) {
      this.models = [];
    }
    try {
      this.speakerModels = typeof lib.speakerModels === 'function' ? lib.speakerModels() : [];
    } catch (e) {
      this.speakerModels = [];
    }
    try {
      this.mathModels = typeof lib.mathModels === 'function' ? lib.mathModels() : [];
    } catch (e) {
      this.mathModels = [];
    }
    this.epoch++;
  }

  private async download(m: SpeechModel): Promise<void> {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    if (this.boolOf(SpeechKeys.WIFI_ONLY, true, this.epoch) && await this.metered()) {
      promptAction.showToast({ message: $r('app.string.speech_wifi_needed'), duration: Motion.toastHold });
      return;
    }
    this.downloading = m.id;
    this.progress = 0;
    this.timer = setInterval(() => {
      const d: ModelDownload | null = lib.speechModelDownload(m.id);
      if (d !== null && d.total > 0) {
        this.progress = Math.round(d.bytes * 100 / d.total);
      }
    }, 500);
    try {
      await lib.downloadSpeechModel(m.id, this.ram, null);
      if (this.stored(SpeechKeys.MODEL, '', this.epoch).length === 0) {
        DeviceStore.put(getContext(this), SpeechKeys.MODEL, m.id);
      }
      SpeechCenter.kick(getContext(this), lib, false);
    } catch (e) {
      promptAction.showToast({ message: await this.downloadFailure(lib, e), duration: Motion.toastHold });
    } finally {
      this.stopPolling();
      this.downloading = '';
      this.loadModels();
    }
  }

  /**
   * The text for a failed download. Without the model list the core can only say it is missing,
   * so the list is asked for again to tell a list that is not online yet from a device that is
   * offline.
   */
  private async downloadFailure(lib: InkLibrary, e: Object): Promise<string | Resource> {
    const text = errorText(e);
    if (!isMissingModelList(text)) {
      return cleanSpeechError(text);
    }
    try {
      await lib.refreshSpeechManifest(null);
    } catch (again) {
      if (modelListNotOnline(errorText(again))) {
        return $r('app.string.speech_list_not_online');
      }
    }
    return $r('app.string.speech_list_unreachable');
  }

  private remove(m: SpeechModel): void {
    const lib = this.lib;
    if (lib === undefined) {
      return;
    }
    try {
      lib.deleteSpeechModel(m.id);
      if (this.stored(SpeechKeys.MODEL, '', this.epoch) === m.id) {
        DeviceStore.put(getContext(this), SpeechKeys.MODEL, '');
      }
    } catch (e) {
      promptAction.showToast({ message: errorText(e), duration: Motion.toastHold });
    }
    this.loadModels();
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
