// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from '../components/SettingsGroups';
import { promptAction } from '@kit.ArkUI';
import {
  AiAdapterInfo,
  AiAssistant,
  AiConsentMode,
  AiEngineConfig,
  AiEngineKind,
  AiExcludeRules,
  AiLocalStatus,
  AiLogEntry,
  AiScope,
  AiSettings,
  AiSummaryFormat,
  AiSwitch,
  AiSwitchValue
} from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { aiOf, AiKeys } from './AiDevice';
import { emptyConfig, failureOf, hasLocalModels, isExternal, localReady, parseFolders, parseTags, stem } from './AiModel';
import { LocalModelsGroup } from './LocalModelsGroup';
import { inkDialog, inkSheet } from '../design/SheetStyle';
import { aiTextMenu } from './AiTextMenu';
import { InkButton, InkButtonVariant, InkSwitch, InkSwitchRow, InkTextField, InkTextFieldKind } from 'inkdesign';

class Opt {
  id: string;
  label: ResourceStr;

  constructor(id: string, label: ResourceStr) {
    this.id = id;
    this.label = label;
  }
}

const ENGINES: Opt[] = [
  new Opt('off', $r('app.string.ai_off')),
  new Opt('local', $r('app.string.ai_local_model')),
  new Opt('openai-compatible', $r('app.string.ai_own_key')),
  new Opt('own-server', $r('app.string.ai_own_server'))
];

const CONSENT: Opt[] = [
  new Opt('request', $r('app.string.ai_consent_request')),
  new Opt('session', $r('app.string.ai_consent_session')),
  new Opt('note', $r('app.string.ai_consent_note'))
];

const FORMATS: Opt[] = [
  new Opt('short', $r('app.string.ai_short')),
  new Opt('key-points', $r('app.string.ai_key_points')),
  new Opt('detailed', $r('app.string.ai_detailed')),
  new Opt('action-items', $r('app.string.ai_action_items'))
];

const LANGUAGES: Opt[] = [
  new Opt('source', $r('app.string.ai_same_as_source')),
  new Opt('en', $r('app.string.ai_english')),
  new Opt('nl', $r('app.string.ai_dutch')),
  new Opt('ar', $r('app.string.ai_arabic'))
];

const SCOPES: Opt[] = [
  new Opt('note', $r('app.string.ai_this_note')),
  new Opt('folder', $r('app.string.ai_this_folder')),
  new Opt('library', $r('app.string.ai_everything'))
];

const CHUNKS: Opt[] = [new Opt('4', '4'), new Opt('8', '8'), new Opt('16', '16')];

const LOG_DAYS: Opt[] = [
  new Opt('30', $r('app.string.ai_30_days')),
  new Opt('90', $r('app.string.ai_90_days')),
  new Opt('365', $r('app.string.ai_one_year'))
];

/**
 * Settings › Speech and AI (AUD-15, AUD-16, AUD-17, AUD-20): the engine, the connection with its
 * key in the Asset Store, consent, summaries, questions, the notes that never leave the device and
 * the AI log. The values sync through the library; the key stays on this device. Hidden when this
 * build of the core has no AI.
 */
/** A feature's switch under "What it does": the switch, its title and its line. */
class FeatureRow {
  feature: AiSwitch;
  title: Resource;
  hint: Resource;

  constructor(feature: AiSwitch, title: Resource, hint: Resource) {
    this.feature = feature;
    this.title = title;
    this.hint = hint;
  }
}

/** In AI_SWITCHES order, without Writing Tools (iPad and iPhone only); the same words as on Android. */
const FEATURE_ROWS: FeatureRow[] = [
  new FeatureRow('summaries', $r('app.string.ai_feature_summaries'), $r('app.string.ai_feature_summaries_hint')),
  new FeatureRow('ask', $r('app.string.ai_feature_ask'), $r('app.string.ai_feature_ask_hint')),
  new FeatureRow('noteViews', $r('app.string.ai_feature_views'), $r('app.string.ai_feature_views_hint')),
  new FeatureRow('askSelection', $r('app.string.ai_feature_ask_selection'), $r('app.string.ai_feature_ask_selection_hint')),
  new FeatureRow('askRecording', $r('app.string.ai_feature_ask_recording'), $r('app.string.ai_feature_ask_recording_hint')),
  new FeatureRow('listen', $r('app.string.ai_feature_listen'), $r('app.string.ai_feature_listen_hint')),
  new FeatureRow('generateCards', $r('app.string.ai_feature_cards'), $r('app.string.ai_feature_cards_hint'))
];

@Component
export struct AiSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State available: boolean = false;
  @State config: AiEngineConfig = emptyConfig();
  @State consent: string = 'request';
  @State format: string = 'key-points';
  @State language: string = 'source';
  @State showRefs: boolean = true;
  @State scope: string = 'note';
  @State chunks: string = '8';
  @State saveChats: boolean = false;
  @State logContent: boolean = false;
  @State logDays: string = '90';
  @State privateLocal: boolean = true;
  @State tags: string = '#private';
  @State folders: string = '';
  @State apiKey: string = '';
  @State hasKey: boolean = false;
  @State testResult: string = '';
  @State testing: boolean = false;
  @State logOpen: boolean = false;
  @State log: AiLogEntry[] = [];
  @State adapters: AiAdapterInfo[] = [];
  /** A local answer model is loaded, so "Local model" works. */
  @State localReady: boolean = false;
  /** AUD-22: AI features on, and whether an administrator turned them off. */
  @State aiEnabled: boolean = false;
  @State managedOff: boolean = false;
  /** AUD-22: each feature's own switch, under "What it does". */
  @State features: AiSwitchValue[] = [];
  private ai: AiAssistant | undefined = undefined;

  aboutToAppear(): void {
    this.ai = aiOf(appLibrary(getContext(this)));
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      const state = ai.aiState();
      this.aiEnabled = state.enabled;
      this.managedOff = state.managedOff;
      this.features = state.features;
      this.config = ai.engineConfig(null);
      const s = ai.settings();
      this.consent = s.consent;
      this.format = s.summaryFormat;
      this.language = s.summaryLanguage;
      this.showRefs = s.showSourceRefs;
      this.scope = s.askScope;
      this.chunks = `${s.askChunks}`;
      this.saveChats = s.saveChats;
      this.logContent = s.logContent;
      this.logDays = `${s.logDays}`;
      this.privateLocal = s.privateLocal;
      const rules = ai.excludeRules();
      this.tags = rules.tags.map((t: string) => `#${t}`).join(', ');
      this.folders = rules.folders.join(', ');
      this.adapters = ai.adapters();
      this.hasKey = AiKeys.hasKey(ai.keyId(this.config));
      this.localReady = ai.localAvailable();
      this.available = true;
    } catch (e) {
      this.available = false;
    }
  }

  build() {
    if (this.available) {
      Column() {
        Column() {
          this.groupTitle($r('app.string.ai_speech_and_ai'))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .id('speechAi')
        // Flow 14 / AUD-22: the AI features switch first (off by default); off hides every AI entry point. Hidden
        // when an administrator turned AI off.
        if (!this.managedOff) {
          Column() {
            InkSwitchRow({
              title: $r('app.string.ai_features'),
              hint: $r('app.string.ai_features_hint'),
              isOn: this.aiEnabled,
              controlId: 'aiFeaturesSwitch',
              onToggle: (on: boolean) => this.setAiEnabled(on)
            })
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)
          .id('aiFeatures')
        }
        // AUD-22: one switch per feature (synced), on by default under AI features; off takes it out of
        // menus and panels. Writing Tools are iPad and iPhone only.
        if (this.aiEnabled && !this.managedOff) {
          Column() {
            this.groupTitle($r('app.string.ai_features_what'))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          Column() {
            ForEach(FEATURE_ROWS, (row: FeatureRow, i: number) => {
              if (i > 0) {
                Divider().color(this.c().outline)
              }
              InkSwitchRow({
                title: row.title,
                hint: row.hint,
                isOn: this.featureOn(row.feature),
                controlId: `aiFeature-${row.feature}`,
                onToggle: (on: boolean) => this.setFeature(row.feature, on)
              })
            }, (row: FeatureRow) => row.feature)
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)
          .id('aiFeatureSwitches')
          this.footer($r('app.string.ai_features_what_footer'))
        }
        if (this.aiEnabled) {
        Column() {
          this.choices($r('app.string.ai_language_model'), ENGINES, this.config.engine, (id: string) => this.pickEngine(id))
          this.footer(this.engineHint())
          this.footer($r('app.string.ai_engine_footer'))
        }
        .width('100%')
        .borderRadius(Radius.l)
        .backgroundColor(this.c().surfaceRaised)
        .id('aiEngineGroup')

        if (hasLocalModels(this.ai)) {
          LocalModelsGroup({
            ai: this.ai,
            chosen: this.config.engine === 'local' ? this.config.model : '',
            onUse: (id: string) => {
              const c: AiEngineConfig = {
                engine: 'local',
                name: this.config.name,
                baseUrl: this.config.baseUrl,
                model: id,
                adapter: this.config.adapter
              };
              this.storeConfig(c);
            },
            onStatus: (s: AiLocalStatus) => {
              this.localReady = localReady(s);
            }
          })
        }

        if (isExternal(this.config.engine)) {
          this.connectionGroup()
          this.groupTitle($r('app.string.ai_consent_external'))
          Column() {
            this.choices($r('app.string.ai_consent_external'), CONSENT, this.consent, (id: string) => {
              this.consent = id;
              this.saveSettings();
            })
            this.footer($r('app.string.ai_session_footer'))
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)
        }

        if (this.config.engine !== 'off') {
          this.groupTitle($r('app.string.ai_summaries'))
          Column() {
            this.choices($r('app.string.ai_default_format'), FORMATS, this.format, (id: string) => {
              this.format = id;
              this.saveSettings();
            })
            Divider().color(this.c().outline)
            this.choices($r('app.string.ai_summary_language'), LANGUAGES, this.language, (id: string) => {
              this.language = id;
              this.saveSettings();
            })
            Divider().color(this.c().outline)
            this.toggle($r('app.string.ai_show_refs'), this.showRefs, (on: boolean) => {
              this.showRefs = on;
              this.saveSettings();
            })
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)

          this.groupTitle($r('app.string.ai_questions'))
          Column() {
            this.choices($r('app.string.ai_default_scope'), SCOPES, this.scope, (id: string) => {
              this.scope = id;
              this.saveSettings();
            })
            Divider().color(this.c().outline)
            this.choices($r('app.string.ai_passages_per_question'), CHUNKS, this.chunks, (id: string) => {
              this.chunks = id;
              this.saveSettings();
            })
            Divider().color(this.c().outline)
            this.toggle($r('app.string.ai_save_chats'), this.saveChats, (on: boolean) => {
              this.saveChats = on;
              this.saveSettings();
            })
            this.footer($r('app.string.ai_saved_chats_footer'))
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)

          this.groupTitle($r('app.string.ai_privacy'))
          Column({ space: Spacing.s2 }) {
            Text($r('app.string.ai_never_send'))
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3 })
            InkTextField({
              value: this.tags,
              placeholder: $r('app.string.ai_tags_hint'),
              controlId: 'aiExcludeTags',
              editMenu: aiTextMenu(),
              onValue: (v: string) => {
                this.tags = v;
                this.saveRules();
              }
            })
              .margin({ left: Spacing.s4, right: Spacing.s4 })
            InkTextField({
              value: this.folders,
              placeholder: $r('app.string.ai_folders'),
              controlId: 'aiExcludeFolders',
              editMenu: aiTextMenu(),
              onValue: (v: string) => {
                this.folders = v;
                this.saveRules();
              }
            })
              .margin({ left: Spacing.s4, right: Spacing.s4 })
            this.toggle($r('app.string.ai_private_local'), this.privateLocal, (on: boolean) => {
              this.privateLocal = on;
              this.saveSettings();
            })
            this.footer($r('app.string.ai_never_send_footer'))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)

          this.groupTitle($r('app.string.ai_log'))
          Column() {
            this.toggle($r('app.string.ai_store_content'), this.logContent, (on: boolean) => {
              this.logContent = on;
              this.saveSettings();
            })
            Divider().color(this.c().outline)
            this.choices($r('app.string.ai_keep_log'), LOG_DAYS, this.logDays, (id: string) => {
              this.logDays = id;
              this.saveSettings();
            })
            Divider().color(this.c().outline)
            Row() {
              Text($r('app.string.ai_log'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              InkButton({
                label: $r('app.string.ai_open_log'),
                variant: InkButtonVariant.SECONDARY,
                controlId: 'aiOpenLog',
                onTap: () => this.openLog()
              })
            }
            .width('100%')
            .constraintSize({ minHeight: Size.hitTarget })
            .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
            this.footer($r('app.string.ai_log_footer'))
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)
        }
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .bindSheet($$this.logOpen, this.logSheet(), inkSheet({
        height: SheetSize.LARGE,
        title: { title: $r('app.string.ai_log') },
        onDisappear: () => {
          this.logOpen = false;
        }
      }))
    }
  }

  @Builder
  connectionGroup() {
    this.groupTitle($r('app.string.ai_connection'))
    Column({ space: Spacing.s3 }) {
      InkTextField({
        value: this.config.name,
        placeholder: $r('app.string.ai_connection_name'),
        controlId: 'aiName',
        editMenu: aiTextMenu(),
        onValue: (v: string) => this.saveConfig(v, this.config.baseUrl, this.config.model, this.config.adapter)
      })
      InkTextField({
        value: this.config.baseUrl,
        placeholder: $r('app.string.ai_base_url'),
        inputType: InputType.URL,
        controlId: 'aiBaseUrl',
        editMenu: aiTextMenu(),
        onValue: (v: string) => this.saveConfig(this.config.name, v.trim(), this.config.model, this.config.adapter)
      })
      if (this.config.baseUrl.startsWith('http://')) {
        Text($r('app.string.ai_http_footer'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      InkTextField({
        value: this.config.model,
        placeholder: $r('app.string.ai_model_name'),
        controlId: 'aiModel',
        editMenu: aiTextMenu(),
        onValue: (v: string) => this.saveConfig(this.config.name, this.config.baseUrl, v.trim(), this.config.adapter)
      })
      if (this.adapters.length > 1) {
        this.choices($r('app.string.ai_protocol'), this.adapterOpts(), this.config.adapter,
          (id: string) => this.saveConfig(this.config.name, this.config.baseUrl, this.config.model, id))
      }
      InkTextField({
        value: this.apiKey,
        placeholder: this.hasKey ? $r('app.string.ai_key_saved') : $r('app.string.ai_api_key'),
        kind: InkTextFieldKind.PASSWORD,
        controlId: 'aiKey',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.apiKey = v;
        }
      })
      Row({ space: Spacing.s2 }) {
        InkButton({
          label: $r('app.string.ai_save_key'),
          variant: InkButtonVariant.PRIMARY,
          available: this.apiKey.trim().length > 0,
          onTap: () => this.saveKey()
        })
        if (this.hasKey) {
          InkButton({
            label: $r('app.string.ai_remove_key'),
            variant: InkButtonVariant.SECONDARY,
            onTap: () => this.removeKey()
          })
        }
      }
      Text($r('app.string.ai_key_footer_device'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
      Divider().color(this.c().outline)
      InkButton({
        label: $r('app.string.ai_test_connection'),
        variant: InkButtonVariant.SECONDARY,
        available: !this.testing && this.config.baseUrl.length > 0,
        controlId: 'aiTest',
        onTap: () => this.test()
      })
      if (this.testResult.length > 0) {
        Text(this.testResult)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .width('100%')
          .padding(Spacing.s3)
          .borderRadius(Radius.m)
          .backgroundColor(this.c().surfaceSunken)
      }
      Text($r('app.string.ai_test_footer'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.s4)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  @Builder
  logSheet() {
    Column() {
      if (this.log.length === 0) {
        Text($r('app.string.ai_log_empty'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .padding(Spacing.s4)
      } else {
        List() {
          ForEach(this.log, (e: AiLogEntry) => {
            ListItem() {
              Column({ space: 2 }) {
                Row() {
                  Text(e.connection)
                    .fontSize(TypeSize.subhead)
                    .fontWeight(FontWeights.callout)
                    .fontColor(this.c().onSurface)
                    .layoutWeight(1)
                  Text(this.statusText(e))
                    .fontSize(TypeSize.footnote)
                    .fontColor(e.status.startsWith('2') ? this.c().onSurfaceMuted : this.c().danger)
                }
                .width('100%')
                Text(this.details(e))
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
                Text(e.url)
                  .fontSize(TypeSize.caption)
                  .fontColor(this.c().onSurfaceMuted)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (e.sources.length > 0) {
                  Text(e.sources.map((s: string) => stem(s)).join(', '))
                    .fontSize(TypeSize.caption)
                    .fontColor(this.c().onSurface)
                }
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
            }
          }, (e: AiLogEntry) => `${e.timeMs}-${e.url}`)
        }
        .layoutWeight(1)
        .divider({ strokeWidth: 1, color: this.c().outline })
      }
      InkButton({
        label: $r('app.string.ai_clear_log'),
        variant: InkButtonVariant.QUIET_DANGER,
        available: this.log.length > 0,
        controlId: 'aiClearLog',
        onTap: () => this.confirmClear()
      })
        .margin(Spacing.s4)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  groupTitle(label: Resource) {
    // Flow 8: where these settings live.
    SettingsSectionHeader({ title: label, scope: 'follows' })
  }

  @Builder
  footer(text: ResourceStr) {
    Text(text)
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s3 })
  }

  @Builder
  toggle(label: Resource, on: boolean, onChange: (on: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: on,
        label: label,
        onToggle: onChange
      })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
  }

  @Builder
  choices(label: Resource, opts: Opt[], current: string, onPick: (id: string) => void) {
    Column({ space: Spacing.s2 }) {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(opts, (o: Opt) => {
            Text(o.label)
              .fontSize(TypeSize.subhead)
              .fontColor(current === o.id ? this.c().onAccentContainer : this.c().onSurface)
              .padding({ left: Spacing.s3, right: Spacing.s3 })
              .height(Size.hitTarget - 8)
              .borderRadius(Radius.full)
              .border({ width: 1, color: current === o.id ? this.c().accent : this.c().outlineStrong })
              .backgroundColor(current === o.id ? this.c().accentContainer : Color.Transparent)
              .onClick(() => onPick(o.id))
              .id(`aiOpt-${o.id}`)
          }, (o: Opt) => o.id)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
  }

  // Actions

  private featureOn(feature: AiSwitch): boolean {
    const v = this.features.find((x: AiSwitchValue) => x.feature === feature);
    return v === undefined ? true : v.on;
  }

  /** One feature on or off (synced); its entry points follow at once. */
  private setFeature(feature: AiSwitch, on: boolean): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      ai.setFeatureSwitch(feature, on);
      this.features = ai.aiState().features;
      AppStorage.setOrCreate<number>('inkstead.aiSwitched', Date.now());
    } catch (e) {
      // Left as it was.
    }
  }

  /** AI features on or off; off stops what this device is generating (the core). */
  private setAiEnabled(on: boolean): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      ai.setAiEnabled(on);
      this.aiEnabled = ai.aiState().enabled;
      this.features = ai.aiState().features;
      AppStorage.setOrCreate<number>('inkstead.aiSwitched', Date.now());
    } catch (e) {
      this.aiEnabled = !on;
    }
  }

  private engineHint(): Resource {
    switch (this.config.engine) {
      case 'local':
        return this.localReady ? $r('app.string.ai_local_hint') : $r('app.string.ai_local_unavailable');
      case 'openai-compatible':
        return $r('app.string.ai_own_key_hint');
      case 'own-server':
        return $r('app.string.ai_own_server_hint');
      case 'system':
        return $r('app.string.ai_system_hint');
      default:
        return $r('app.string.ai_off_hint');
    }
  }

  private adapterOpts(): Opt[] {
    return this.adapters.map((a: AiAdapterInfo) => new Opt(a.name === 'openai-compatible' ? '' : a.name, a.label));
  }

  private pickEngine(id: string): void {
    const c: AiEngineConfig = {
      engine: id as AiEngineKind,
      name: this.config.name,
      baseUrl: this.config.baseUrl,
      model: this.config.model,
      adapter: this.config.adapter
    };
    this.storeConfig(c);
  }

  private saveConfig(name: string, baseUrl: string, model: string, adapter: string): void {
    const c: AiEngineConfig = { engine: this.config.engine, name: name, baseUrl: baseUrl, model: model, adapter: adapter };
    this.storeConfig(c);
  }

  private storeConfig(c: AiEngineConfig): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      ai.setEngineConfig(null, c);
      this.config = c;
      this.hasKey = AiKeys.hasKey(ai.keyId(c));
    } catch (e) {
      promptAction.showToast({ message: failureOf(e as Object).detail, duration: Motion.toastHold });
    }
  }

  private saveSettings(): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      const old = ai.settings();
      const s: AiSettings = {
        consent: this.consent as AiConsentMode,
        temperature: old.temperature,
        contextTokens: old.contextTokens,
        summaryFormat: this.format as AiSummaryFormat,
        summaryLanguage: this.language,
        showSourceRefs: this.showRefs,
        askScope: this.scope as AiScope,
        askChunks: Number.parseInt(this.chunks),
        saveChats: this.saveChats,
        logContent: this.logContent,
        logDays: Number.parseInt(this.logDays),
        privateLocal: this.privateLocal
      };
      ai.setSettings(s);
    } catch (e) {
      promptAction.showToast({ message: failureOf(e as Object).detail, duration: Motion.toastHold });
    }
  }

  private saveRules(): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    const rules: AiExcludeRules = { tags: parseTags(this.tags), folders: parseFolders(this.folders) };
    try {
      ai.setExcludeRules(rules);
    } catch (e) {
      // Kept as typed; saved with the next change.
    }
  }

  private saveKey(): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    const id = ai.keyId(this.config);
    if (AiKeys.setKey(id, this.apiKey.trim())) {
      this.apiKey = '';
      this.hasKey = true;
      promptAction.showToast({ message: $r('app.string.ai_key_saved'), duration: Motion.toastHold });
    } else {
      promptAction.showToast({ message: $r('app.string.ai_went_wrong'), duration: Motion.toastHold });
    }
  }

  private removeKey(): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    AiKeys.removeKey(ai.keyId(this.config));
    this.hasKey = false;
  }

  private test(): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    this.testing = true;
    this.testResult = '';
    const typed = this.apiKey.trim();
    const key = typed.length > 0 ? typed : AiKeys.key(ai.keyId(this.config));
    const rm = getContext(this).resourceManager;
    ai.testConnection(this.config, key).then((answer: string) => {
      this.testResult = rm.getStringByNameSync('ai_engine_answered', answer);
      this.testing = false;
    }).catch((e: Error) => {
      const f = failureOf(e);
      this.testResult = f.kind === 'http' ? rm.getStringByNameSync('ai_http_error', f.status, f.detail) : f.detail;
      this.testing = false;
    });
  }

  private openLog(): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      this.log = ai.logEntries().sort((a: AiLogEntry, b: AiLogEntry) => b.timeMs - a.timeMs);
    } catch (e) {
      this.log = [];
    }
    this.logOpen = true;
  }

  private confirmClear(): void {
    const rm = getContext(this).resourceManager;
    promptAction.showDialog(inkDialog({
      title: rm.getStringByNameSync('ai_clear_log_q'),
      buttons: [
        { text: rm.getStringByNameSync('ai_cancel'), color: this.c().onSurface },
        { text: rm.getStringByNameSync('ai_clear_log'), color: this.c().danger }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index === 1 && this.ai !== undefined) {
        try {
          this.ai.clearLog();
        } catch (e) {
          // The log stays as it was.
        }
        this.log = [];
      }
    }).catch(() => {
    });
  }

  private statusText(e: AiLogEntry): string {
    const rm = getContext(this).resourceManager;
    try {
      if (e.status.startsWith('2')) {
        return e.status;
      }
      if (e.status === 'stopped') {
        return rm.getStringByNameSync('ai_stopped');
      }
      if (e.status === 'incomplete') {
        return rm.getStringByNameSync('ai_incomplete');
      }
      return rm.getStringByNameSync('ai_error_status', e.status);
    } catch (err) {
      return e.status;
    }
  }

  private details(e: AiLogEntry): string {
    const rm = getContext(this).resourceManager;
    const parts: string[] = [new Date(e.timeMs).toLocaleString(), e.feature];
    try {
      if (e.tokensIn !== undefined && e.tokensIn !== null) {
        parts.push(rm.getStringByNameSync('ai_tokens_sent', e.tokensIn));
      }
      if (e.tokensOut !== undefined && e.tokensOut !== null) {
        parts.push(rm.getStringByNameSync('ai_received', e.tokensOut));
      }
      if (e.audioSeconds !== undefined && e.audioSeconds !== null) {
        parts.push(rm.getStringByNameSync('ai_audio_seconds', e.audioSeconds));
      }
    } catch (err) {
      // Leave the numbers out.
    }
    return parts.join(' · ');
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
