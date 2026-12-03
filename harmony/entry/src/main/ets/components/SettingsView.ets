// SPDX-License-Identifier: GPL-3.0-or-later

import { DisplaySettingsSection } from './DisplaySettingsSection';
import { FontsSettingsSection } from '../fonts/FontsSettingsSection';
import { bundleManager, common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { componentUtils } from '@kit.ArkUI';
import { searchSettings, SettingsHit, settingsIndex, targetGroup, targetPart } from './SettingsSearch';
import { SettingsGroupInfo, settingsGroups, settingsGroupTitle, ScopeLabel, SettingsSectionHeader } from './SettingsGroups';
import {
  AppSettings,
  DarkPagesChoice,
  LanguageChoice,
  NoteView,
  ThemeChoice
} from '../common/AppSettings';
import { edges } from '../common/Format';
import { coreVersion, CoreVersion } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Ink, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { SyncStatusCard } from '../sync/SyncStatusCard';
import { KnowledgeSettingsSection } from '../knowledge/KnowledgeSettingsSection';
import { SpeechSettingsSection } from '../speech/SpeechSettingsSection';
import { AiSettingsSection } from '../ai/AiSettingsSection';
import { AudioSettingsSection } from '../audio/AudioSettingsSection';
import { PenSettingsSection } from '../canvas/PenSettingsSection';
import { FingerHeldSection } from './FingerHeldSection';
import { EncryptionCenter } from '../encryption/EncryptionCenter';
import { EncryptionView } from '../encryption/EncryptionModel';
import { lockStateText } from '../encryption/EncryptionSettingsView';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { CrashSettingsSection } from '../crash/CrashViews';
import { TimerSettingsSection } from '../study/TimerSettingsSection';
import { plural } from '../study/StudyText';
import { InkIcon } from './InkIcon';
import { LibraryLocation } from '../location/LibraryLocation';
import { LocationView } from '../location/LocationModel';
import { locationSummary } from '../location/LocationSettingsView';
import { InkThemeSwitch } from '../design/Motion';
import { AppLock } from 'libinkstead_ohos.so';
import { APP_LOCK_AFTER, turnedOff, withAfter, withQuickCapture } from '../encryption/AppLockModel';
import { LockChange } from '../encryption/LockSetting';
import { StudyReminder } from '../study/StudyReminder';
import { DEFAULT_REMINDER_TIME, reminderParts, seenDay, TEXT_SCALES } from '../common/SettingsChoices';
import { SeenTip, TipId } from '../common/Onboarding';
import { restoreKnowledgeDefaults } from '../knowledge/KnowledgeSettingsSection';
import { appLibrary, isNativeLibrary } from '../core/CoreBridge';
import { sampleJson } from '../core/SampleNotebook';
import { bumpLibrary } from '../common/Breakpoints';
import { AudioPrefs } from '../audio/AudioPrefs';
import { SpeechKeys } from '../speech/SpeechCenter';
import { DeviceStore } from '../knowledge/DeviceStore';
import { ReaderSettings } from '../document/EpubBook';
import { BackupCenter } from '../backup/BackupCenter';
import { coreCrates } from './SettingsParts';
import { afterLabel, AppLockScreen, lockChangeDone } from '../encryption/AppLockView';
import { DeviceSettings, FingerDrawing, palmSizeOf } from '../common/DeviceSettings';
import { WritingHand } from '../common/Onboarding';
import { PenPressure, PRESSURE_CHOICES, PressureCurveChoice } from '../common/PenPressure';
import { StartupChoice, TapAction } from '../common/SettingsChoices';
import { inkSheet, inkToast } from '../design/SheetStyle';
import { LicensesList, PenTestPage, shortcuts, ShortcutsList, SyncDevicesCard, thirdParties, ThemeCards } from './SettingsParts';
import { promptAction } from '@kit.ArkUI';
import { aiTextMenu } from '../ai/AiTextMenu';
import { DocumentSettingsSection } from './DocumentSettingsSection';
import {
  InkButton,
  InkButtonVariant,
  InkSearchField,
  InkSegment,
  InkSegmentedControl,
  InkSelection,
  InkSlider,
  InkSwitch,
  InkSwitchRow,
  InkToolbarButton,
  inkPanelShadow
} from 'inkdesign';
import { libraryExchanges } from '../core/ExchangeBridge';
import { freshCacheDir, removeDir, saveExports } from '../core/ExchangeFiles';

function readAppVersion(): string {
  try {
    return bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
  } catch (e) {
    return '';
  }
}

/** One choice of a segmented control or a radio list. */
class Choice {
  id: string;
  label: ResourceStr;

  constructor(id: string, label: ResourceStr) {
    this.id = id;
    this.label = label;
  }
}

const THEMES: Choice[] = [
  new Choice('system', $r('app.string.theme_system')),
  new Choice('light', $r('app.string.theme_light')),
  new Choice('paper', $r('app.string.theme_paper')),
  new Choice('dark', $r('app.string.theme_dark'))
];

/** Settings › Gestures and keyboard › Tap timeout (flow 8). */
const TAP_TIMEOUT: Choice[] = [
  new Choice('200', $r('app.string.tap_timeout_short')),
  new Choice('250', $r('app.string.tap_timeout_normal')),
  new Choice('350', $r('app.string.tap_timeout_long'))
];

/** Settings › Accessibility › Increase contrast (flow 8): the same three choices as Reduce motion. */
const CONTRAST: Choice[] = [
  new Choice('system', $r('app.string.reduce_motion_system')),
  new Choice('on', $r('app.string.reduce_motion_on')),
  new Choice('off', $r('app.string.reduce_motion_off'))
];

/** Settings › Accessibility › Reduce motion (flow 8). */
const MOTION: Choice[] = [
  new Choice('system', $r('app.string.reduce_motion_system')),
  new Choice('on', $r('app.string.reduce_motion_on')),
  new Choice('off', $r('app.string.reduce_motion_off'))
];

/** The speech settings Restore Audio and AI defaults puts back; the chosen model stays. */
const SPEECH_DEFAULTS: string[][] = [
  [SpeechKeys.RECORD_MODE, 'hold'], [SpeechKeys.WHEN, 'now'], [SpeechKeys.LANGUAGE, 'auto'],
  [SpeechKeys.TRANSLATE, 'false'], [SpeechKeys.VOCABULARY, 'true'], [SpeechKeys.SHOW_TIMES, 'false'],
  [SpeechKeys.PAUSE_S, '2'], [SpeechKeys.WIFI_ONLY, 'true'], [SpeechKeys.SPEAKERS, 'false'],
  [SpeechKeys.LIVE, 'false']
];

/** The name of a tip in "Tips you have seen" (flow 11). */
function tipTitle(id: TipId): Resource {
  switch (id) {
    case 'twoFingerUndo':
      return $r('app.string.tips_seen_undo');
    case 'lassoDrag':
      return $r('app.string.tips_seen_lasso');
    case 'writeHint':
      return $r('app.string.tips_seen_write');
    case 'liveMathOff':
      return $r('app.string.tips_seen_live_math');
    default:
      return $r('app.string.tips_seen_base');
  }
}

const DARK_PAGES: Choice[] = [
  new Choice('paper', $r('app.string.dark_pages_keep_light')),
  new Choice('tinted', $r('app.string.dark_pages_dark'))
];

const STARTUP: Choice[] = [
  new Choice('lastNotebook', $r('app.string.startup_last_notebook')),
  new Choice('library', $r('app.string.startup_library')),
  new Choice('newNote', $r('app.string.startup_new_note'))
];

const FINGER: Choice[] = [
  new Choice('auto', $r('app.string.finger_auto')),
  new Choice('always', $r('app.string.finger_always')),
  new Choice('never', $r('app.string.finger_never'))
];

const PALM: Choice[] = [
  new Choice('small', $r('app.string.palm_small')),
  new Choice('medium', $r('app.string.palm_medium')),
  new Choice('large', $r('app.string.palm_large'))
];

const TWO_TAP: Choice[] = [
  new Choice('undo', $r('app.string.tap_undo')),
  new Choice('none', $r('app.string.tap_nothing'))
];

const THREE_TAP: Choice[] = [
  new Choice('redo', $r('app.string.tap_redo')),
  new Choice('none', $r('app.string.tap_nothing'))
];

// #184: the editor new and opened notes use on this device.
const EDITOR_MODES: Choice[] = [
  new Choice('simple', $r('app.string.md_mode_simple')),
  new Choice('advanced', $r('app.string.md_mode_advanced'))
];

const NOTE_VIEWS: Choice[] = [
  new Choice('live', $r('app.string.view_live')),
  new Choice('source', $r('app.string.view_source')),
  new Choice('reading', $r('app.string.view_reading'))
];

// Language names are written in their own language, so everyone can find theirs.
const LANGUAGES: Choice[] = [
  new Choice('system', $r('app.string.language_system')),
  new Choice('en', 'English'),
  new Choice('nl', 'Nederlands'),
  new Choice('ar', '\u0627\u0644\u0639\u0631\u0628\u064A\u0629')
];

/**
 * Settings (UI-03, flow 8): the fourteen groups in a list with the search field, and the open group
 * beside it on a wide screen; on a phone, or with very large text, the list comes first and a group
 * opens on top of it. Every setting says whether it follows you or stays on this tablet.
 */
@Component
export struct SettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State theme: string = AppSettings.theme();
  @State darkPages: string = AppSettings.darkPages();
  @State language: string = AppSettings.language();
  @State noteView: string = AppSettings.defaultNoteView();
  @State editorMode: string = AppSettings.editorModes().deviceDefault();
  // Flow 8.
  @State startup: string = AppSettings.startup();
  @State resume: boolean = AppSettings.resume();
  @State finger: string = DeviceSettings.fingerDrawing();
  @State palm: string = DeviceSettings.palmSize();
  // Flow 11.
  @State hand: WritingHand = DeviceSettings.writingHand();
  @StorageProp('inkstead.pressureCurve') pressureCurve: string = PenPressure.choice() ?? 'custom';
  @State tipsOn: boolean = DeviceSettings.tips.on();
  @State twoTap: string = AppSettings.twoFingerTap();
  @State threeTap: string = AppSettings.threeFingerTap();
  // Flow 8, this round.
  @State textScale: number = AppSettings.textScale();
  @State tapTimeout: string = `${AppSettings.tapTimeout()}`;
  @State motion: string = AppSettings.motionChoice();
  @State contrastChoice: string = AppSettings.contrast();
  @State readHandwriting: boolean = AppSettings.readHandwriting();
  @State colorBlind: boolean = AppSettings.colorBlindMarks();
  @State showStreak: boolean = AppSettings.showStreak();
  @State announceTool: boolean = AppSettings.announceToolChanges();
  @State announceRemote: boolean = AppSettings.announceRemoteChanges();
  @State reminder: string = AppSettings.studyReminder();
  // Flow 11: "Tips you have seen".
  @State seenTips: SeenTip[] = DeviceSettings.tips.seenList();
  @State lock: AppLock = AppLockCenter.value();
  @State lockAvailable: boolean = false;
  @State penTestSheet: boolean = false;
  @State shortcutsSheet: boolean = false;
  @State licensesSheet: boolean = false;
  /** Privacy › What leaves this device (PLT-13). */
  @State dataSheet: boolean = false;
  @State exportingLibrary: boolean = false;
  @State lockPreview: boolean = false;
  /** ORG-20: "Show notes to the system assistant" (synced, per library, on). */
  @State assistantShows: boolean = true;
  /**
   * The open group's id ('' for none: the list on a phone, General beside the list); Index owns it
   * so Back steps back.
   */
  @Link page: string;
  /** The width Settings has, which decides whether the list and the group sit side by side. */
  @State areaWidth: number = 0;
  /** UI-03 item 3: what the search field holds. */
  @State query: string = '';
  /** The group a search result led to, on the search highlight for a moment (flow 8). */
  @State searchMark: string = '';
  private scroller: Scroller = new Scroller();
  onBack: () => void = () => {
  };
  onOpenSync: () => void = () => {
  };
  onOpenBackup: () => void = () => {
  };
  onOpenEncryption: () => void = () => {
  };
  onOpenAppLock: () => void = () => {
  };
  @StorageProp('inkstead.appLockSetting') @Watch('reloadLock') appLockSetting: number = 0;
  onOpenLocation: () => void = () => {
  };
  onShowWelcome: () => void = () => {
  };
  @StorageProp('inkstead.locationVersion') @Watch('reloadLocation') locationVersion: number = 0;
  @State location: LocationView = new LocationView();
  @StorageProp('inkstead.encryptionVersion') @Watch('reloadEncryption') encryptionVersion: number = 0;
  @State encryptionAvailable: boolean = false;
  @State encryption: EncryptionView = new EncryptionView();
  private core: CoreVersion = coreVersion();
  /** The core's Rust crates under Licenses (flow 8). */
  private crateCount: number = coreCrates(getContext(this)).length;

  aboutToDisappear(): void {
    // A change still waiting for the system's prompt ends unchanged, so later changes don't wait for it.
    AppLockCenter.settingScreenGone(this);
  }

  aboutToAppear(): void {
    this.reloadEncryption();
    this.reloadLocation();
    this.reloadLock();
    this.readAssistant();
  }

  private readAssistant(): void {
    try {
      this.assistantShows = appLibrary(getContext(this)).assistantShowsNotes();
    } catch (e) {
      this.assistantShows = true;
    }
  }

  private setAssistantShows(on: boolean): void {
    try {
      appLibrary(getContext(this)).setAssistantShowsNotes(on);
      this.assistantShows = on;
    } catch (e) {
      this.readAssistant();
    }
  }

  reloadLock(): void {
    this.lock = AppLockCenter.value();
    this.lockAvailable = AppLockCenter.available();
  }

  reloadLocation(): void {
    this.location = LibraryLocation.view(getContext(this));
  }

  reloadEncryption(): void {
    this.encryptionAvailable = EncryptionCenter.available();
    this.encryption = EncryptionCenter.view();
  }

  private appVersion: string = readAppVersion();

  build() {
    Column() {
      if (this.wide()) {
        Row() {
          Scroll() {
            Column() {
              Text($r('app.string.settings'))
                .fontSize(TypeSize.title)
                .fontWeight(FontWeights.largeTitle)
                .fontColor(this.c().onSurface)
                .padding({ left: 6, right: 6 })
                .accessibilityLevel('yes')
              this.listPage()
            }
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: Spacing.s6, bottom: 14 })
          }
          .width(280)
          .height('100%')
          .align(Alignment.Top)
          .backgroundColor(this.c().surfaceSunken)
          Divider().vertical(true).color(this.c().outline)
          Column() {
            Row() {
              Text(settingsGroupTitle(this.shown()))
                .fontSize(28)
                .fontWeight(FontWeights.largeTitle)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
                .accessibilityLevel('yes')
              InkToolbarButton({
                icon: IconPaths.close,
                label: $r('app.string.done'),
                controlId: 'settingsClose',
                onTap: () => this.onBack()
              })
            }
            .width('100%')
            .padding(edges(Spacing.s6, Spacing.s4, Spacing.s4, Spacing.s2))
            this.groupScroll(this.shown())
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Row({ space: Spacing.s1 }) {
          InkToolbarButton({
            icon: IconPaths.back,
            label: $r('app.string.back'),
            directional: true,
            onTap: () => {
              if (this.page.length > 0) {
                this.page = '';
              } else {
                this.onBack();
              }
            }
          })
          Text(this.page.length > 0 ? settingsGroupTitle(this.page) : $r('app.string.settings'))
            .fontSize(TypeSize.title)
            .fontWeight(FontWeights.title)
            .fontColor(this.c().onSurface)
        }
        .width('100%')
        .height(Size.toolbarHeight)
        .padding(edges(Spacing.s2, Spacing.s4, 0, 0))
        if (this.page.length > 0) {
          this.groupScroll(this.page)
        } else {
          Scroll() {
            Column() {
              this.listPage()
            }
            .alignItems(HorizontalAlign.Start)
            .constraintSize({ maxWidth: 640 })
            .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
            .width('100%')
          }
          .layoutWeight(1)
          .align(Alignment.Top)
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .onAreaChange((_old: Area, now: Area) => {
      this.areaWidth = Number(now.width);
    })
    .bindSheet($$this.penTestSheet, this.penTestContent(), inkSheet({
      height: SheetSize.LARGE,
      title: { title: $r('app.string.pen_test_title') },
      onDisappear: () => {
        this.penTestSheet = false;
      }
    }))
    .bindSheet($$this.shortcutsSheet, this.shortcutsContent(), inkSheet({
      height: SheetSize.MEDIUM,
      title: { title: $r('app.string.settings_keyboard_shortcuts') },
      onDisappear: () => {
        this.shortcutsSheet = false;
      }
    }))
    .bindSheet($$this.licensesSheet, this.licensesContent(), inkSheet({
      height: SheetSize.MEDIUM,
      title: { title: $r('app.string.about_licenses') },
      onDisappear: () => {
        this.licensesSheet = false;
      }
    }))
    .bindSheet($$this.dataSheet, this.dataContent(), inkSheet({
      height: SheetSize.MEDIUM,
      title: { title: $r('app.string.okr_data_title') },
      onDisappear: () => {
        this.dataSheet = false;
      }
    }))
    .bindContentCover($$this.lockPreview, this.lockPreviewContent(), { modalTransition: ModalTransition.ALPHA })
  }

  /**
   * Privacy › What leaves this device (PLT-13): everything that can leave, per feature, and when; each opens its own
   * settings. Speech never leaves: transcripts are made on this device.
   */
  @Builder
  dataContent() {
    Column() {
      Text($r('app.string.okr_data_intro'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s3))
      Column() {
        this.dataRow($r('app.string.okr_data_sync'), $r('app.string.okr_data_sync_detail'), 'privacyData-sync', 'sync', '')
        Divider().color(this.c().outline)
        this.dataRow($r('app.string.okr_data_ai'), $r('app.string.okr_data_ai_detail'), 'privacyData-ai', 'audio', 'speechAi')
        Divider().color(this.c().outline)
        this.dataRow($r('app.string.okr_data_crash'), $r('app.string.okr_data_crash_detail'), 'privacyData-crash', 'privacy',
          'crash')
        Divider().color(this.c().outline)
        this.dataRow($r('app.string.okr_data_speech'), $r('app.string.okr_data_speech_detail'), 'privacyData-speech', '', '')
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s4))
  }

  /** One feature: what leaves and when; opens its settings (group, then the part) when it has any. */
  @Builder
  dataRow(title: Resource, detail: Resource, id: string, group: string, part: string) {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Text(title).fontSize(TypeSize.body).fontWeight(FontWeights.callout).fontColor(this.c().onSurface)
        Text(detail).fontSize(TypeSize.footnote).fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (group.length > 0) {
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .accessibilityGroup(true)
    .onClick(() => {
      if (group.length === 0) {
        return;
      }
      this.dataSheet = false;
      this.page = group;
      if (part.length > 0) {
        setTimeout(() => this.scrollToGroup(part), 80);
      }
    })
    .id(id)
  }

  @Builder
  penTestContent() {
    PenTestPage()
  }

  @Builder
  shortcutsContent() {
    ShortcutsList()
  }

  @Builder
  licensesContent() {
    LicensesList()
  }

  /** Settings › Privacy › Preview lock screen: the lock screen as others see it, until a tap. */
  @Builder
  lockPreviewContent() {
    Stack({ alignContent: Alignment.Top }) {
      AppLockScreen({ preview: true, onPreviewEnd: () => {
        this.lockPreview = false;
      } })
      Text($r('app.string.privacy_preview_back'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().onAccent)
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
        .borderRadius(Size.hitTarget)
        .backgroundColor(this.c().accent)
        .margin({ top: Spacing.s8 })
        .constraintSize({ minHeight: Size.hitTarget })
        .onClick(() => {
          this.lockPreview = false;
        })
        .id('lockPreviewBack')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('lockPreview')
  }

  /** The list and the group side by side: room for both, and text that is not very large. */
  private wide(): boolean {
    const ui = this.getUIContext();
    const fontScale = ui.vp2px(1) > 0 ? ui.fp2px(1) / ui.vp2px(1) : 1;
    return this.areaWidth >= 720 && fontScale < 1.5;
  }

  /** The group shown beside the list: the open one, or General. */
  private shown(): string {
    return this.page.length > 0 ? this.page : 'general';
  }

  @Builder
  groupScroll(id: string) {
    Scroll(this.scroller) {
      Column() {
        this.groupPage(id)
      }
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 640 })
      .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
      .width('100%')
      .id(`settingsPage-${id}`)
    }
    .layoutWeight(1)
    .width('100%')
    .align(Alignment.Top)
    .id('settingsScroll')
  }

  /** The search field, then the results or the groups. */
  @Builder
  listPage() {
    InkSearchField({
      value: this.query,
      placeholder: $r('app.string.settings_search'),
      controlId: 'settingsSearch',
      editMenu: aiTextMenu(),
      onQuery: (value: string) => {
        this.query = value;
      }
    })
      .margin({ top: Spacing.s3 })
    if (this.query.trim().length > 0) {
      this.results()
    } else {
      Column({ space: 1 }) {
        ForEach(settingsGroups(), (group: SettingsGroupInfo) => {
          this.groupRow(group)
        }, (group: SettingsGroupInfo) => group.id)
      }
      .width('100%')
      .margin({ top: Spacing.s3 })
    }
  }

  @Builder
  groupRow(group: SettingsGroupInfo) {
    Row({ space: Spacing.s3 }) {
      Stack() {
        InkIcon({ path: group.icon, iconSize: 18, color: this.isOpen(group.id) ? this.c().accent : this.c().onSurfaceMuted })
      }
      .width(28)
      .height(28)
      .borderRadius(8)
      .backgroundColor(this.isOpen(group.id) ? this.c().accentContainer : Color.Transparent) // selected-edge: the icon tile; its row has the edge
      Text(group.title)
        .fontSize(TypeSize.subhead)
        .fontWeight(this.isOpen(group.id) ? FontWeights.headline : FontWeights.body)
        .fontColor(this.isOpen(group.id) ? this.c().accent : this.c().onSurface)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (!this.wide()) {
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: 10, right: 10 })
    .borderRadius(Radius.m)
    .backgroundColor(this.isOpen(group.id) ? this.c().surfaceRaised : Color.Transparent)
    .border(InkSelection.edge(this.c(), this.isOpen(group.id)))
    .shadow(inkPanelShadow(!this.isOpen(group.id), 2))
    .accessibilityGroup(true)
    .accessibilitySelected(this.isOpen(group.id))
    .onClick(() => {
      this.page = group.id;
    })
    .id(`settingsGroup-${group.id}`)
  }

  /** True for the group marked in the list beside it. */
  private isOpen(id: string): boolean {
    return this.wide() && this.shown() === id;
  }

  /**
   * The results, as in the design (flow 8): how many there are, then per result where it is above
   * its name, the part of the name that matched marked, or the other word it was found by.
   */
  @Builder
  results() {
    if (this.hits().length === 0) {
      Text() {
        ForEach(this.nothingFound(), (part: string[], i: number) => {
          Span(part[0])
            .fontColor(part[1] === 'b' ? this.c().onSurface : this.c().onSurfaceMuted)
            .fontWeight(part[1] === 'b' ? FontWeights.headline : FontWeights.subhead)
        }, (part: string[], i: number) => `${i}|${part[0]}`)
      }
      .width('100%')
      .fontSize(TypeSize.subhead)
      .padding(Spacing.s3)
      .margin({ top: Spacing.s4 })
      .borderRadius(Radius.m)
      .backgroundColor(this.c().surfaceSunken)
      .id('settingsSearchNone')
    } else {
      Text($r('app.string.settings_search_count_for', plural(getContext(this), $r('app.plural.settings_search_count'), this.hits().length),
        this.query.trim()))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s6, Spacing.s2))
        .accessibilityLevel('yes')
        .id('settingsSearchCount')
      Column() {
        ForEach(this.hits(), (hit: SettingsHit, i: number) => {
          if (i > 0) {
            Divider().color(this.c().outline)
          }
          Column() {
            if (hit.place.length > 0 && hit.place !== hit.title) {
              Text(hit.place)
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
            }
            Text() {
              Span(hit.markStart >= 0 ? hit.title.substring(0, hit.markStart) : hit.title)
              if (hit.markStart >= 0) {
                Span(hit.title.substring(hit.markStart, hit.markEnd))
                  .textBackgroundStyle({ color: this.searchHighlight(0.45), radius: 3 })
                Span(hit.title.substring(hit.markEnd))
              }
            }
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
            if (hit.synonym.length > 0) {
              Text($r('app.string.settings_search_matches', hit.synonym))
                .fontSize(TypeSize.caption)
                .fontColor(this.c().onSurfaceMuted)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .constraintSize({ minHeight: Size.hitTarget })
          .justifyContent(FlexAlign.Center)
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
          .accessibilityGroup(true)
          .onClick(() => this.pick(hit.target))
          .id(`settingsHit-${i}`)
        }, (hit: SettingsHit) => `${hit.title}|${hit.target}`)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
  }

  /** The search highlight color at `alpha`, as a #AARRGGBB string. */
  private searchHighlight(alpha: number): string {
    const a = Math.round(alpha * 255).toString(16).padStart(2, '0').toUpperCase();
    return `#${a}${Ink.hlYellow.substring(1)}`;
  }

  /** The background of a first-page group: raised, or on the search highlight a result put it on. */
  private groupBackground(id: string): ResourceColor {
    return this.searchMark === id ? this.searchHighlight(0.25) : this.c().surfaceRaised;
  }

  /**
   * "Nothing found. Try another word, like dark, eraser or fingerprint." as parts, the three
   * words marked 'b' to be shown in the primary text color.
   */
  private nothingFound(): string[][] {
    const rm = getContext(this).resourceManager;
    try {
      const words = [rm.getStringSync($r('app.string.settings_search_try_1').id), rm.getStringSync($r('app.string.settings_search_try_2').id),
        rm.getStringSync($r('app.string.settings_search_try_3').id)];
      const sentence = rm.getStringSync($r('app.string.settings_search_none').id, words[0], words[1], words[2]);
      const parts: string[][] = [];
      let rest = sentence;
      words.forEach((w: string) => {
        const at = rest.indexOf(w);
        if (at >= 0) {
          parts.push([rest.substring(0, at), '']);
          parts.push([w, 'b']);
          rest = rest.substring(at + w.length);
        }
      });
      parts.push([rest, '']);
      return parts;
    } catch (e) {
      return [];
    }
  }

  private hits(): SettingsHit[] {
    const rm = getContext(this).resourceManager;
    return searchSettings(this.query, settingsIndex(), (r: Resource) => {
      try {
        return rm.getStringSync(r.id);
      } catch (e) {
        return '';
      }
    });
  }

  /** Opens a result: its group, then the part of it the result is about, marked for a moment. */
  private pick(target: string): void {
    this.query = '';
    this.page = targetGroup(target);
    const part = targetPart(target);
    if (part.length > 0) {
      // Once the group's page is on screen.
      setTimeout(() => this.scrollToGroup(part), 80);
    }
  }

  private scrollToGroup(id: string): void {
    try {
      const group = componentUtils.getRectangleById(id);
      const top = componentUtils.getRectangleById('settingsScroll');
      const y = this.scroller.currentOffset().yOffset + px2vp(group.windowOffset.y - top.windowOffset.y);
      this.scroller.scrollTo({ xOffset: 0, yOffset: Math.max(0, y - Spacing.s4) });
      this.searchMark = id;
      setTimeout(() => {
        if (this.searchMark === id) {
          this.searchMark = '';
        }
      }, 2000);
    } catch (e) {
      // The part is not on screen; the page stays where it is.
    }
  }

  /** The settings of a group, by its id. */
  @Builder
  groupPage(id: string) {
    if (id === 'appearance') {
      this.appearancePage()
    } else if (id === 'pen') {
      this.penPage()
    } else if (id === 'toolbar') {
      DisplaySettingsSection({ showEyeComfort: false, showEink: false })
      this.restoreLink('toolbar', $r('app.string.display_toolbar'))
    } else if (id === 'gestures') {
      this.gesturesPage()
    } else if (id === 'markdown') {
      this.notesPage()
    } else if (id === 'documents') {
      SettingsSectionHeader({ title: $r('app.string.settings_group_documents') })
      Column() {
        this.titleRow($r('app.string.settings_documents_books'), $r('app.string.settings_documents_books_detail'), 'device')
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      // Flow 8 owner-kept rows: text size for new books, the page strip, the two-finger tap, the scan question.
      DocumentSettingsSection()
      this.restoreLink('documents', $r('app.string.settings_group_documents'))
    } else if (id === 'audio') {
      AudioSettingsSection()
      // M5: voice notes, transcription and speech models (AUD-07 to AUD-09).
      SpeechSettingsSection()
      // M5: the AI engine, summaries, questions, privacy and the AI log (AUD-15 to AUD-20).
      AiSettingsSection()
      this.restoreLink('audio', $r('app.string.settings_group_audio'))
    } else if (id === 'study') {
      // Flow 8: the daily reminder and the streak, then the timer (LRN-09, LRN-10).
      this.studyDailyCard()
      TimerSettingsSection()
    } else if (id === 'sync') {
      this.syncPage()
      this.restoreLink('sync', $r('app.string.settings_sync_and_devices'))
    } else if (id === 'backup') {
      this.backupPage()
      this.restoreLink('backup', $r('app.string.settings_backup_group'))
    } else if (id === 'privacy') {
      this.privacyPage()
    } else if (id === 'accessibility') {
      this.accessibilityPage()
    } else if (id === 'about') {
      this.aboutPage()
    } else {
      this.generalPage()
    }
  }

  @Builder
  generalPage() {
    SettingsSectionHeader({ title: $r('app.string.settings_language_and_startup') })
    Column() {
      Column() {
        this.titleRow($r('app.string.language'), $r('app.string.settings_language_hint'), 'follows')
        ForEach(LANGUAGES, (choice: Choice) => {
          this.radioRow(choice)
        }, (choice: Choice) => choice.id)
      }
      .width('100%')
      .backgroundColor(this.groupBackground('language'))
      .id('language')
      Divider().color(this.c().outline)
      // Flow 8: what opens when Inkstead starts, and whether tabs open on their page.
      Column() {
        this.segmentRow($r('app.string.settings_open_at_startup'), STARTUP, this.startup, 'startup', 'follows')
        Divider().color(this.c().outline)
        this.switchRow($r('app.string.settings_resume'), $r('app.string.settings_resume_detail'), 'follows', this.resume,
          'settingsResume', (on: boolean) => {
            this.resume = on;
            AppSettings.setResume(on);
          })
      }
      .width('100%')
      .backgroundColor(this.groupBackground('startup'))
      .id('startup')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.c().surfaceRaised)

    // M8: the library on this tablet or in a folder a cloud provider syncs.
    SettingsSectionHeader({ title: $r('app.string.settings_library') })
    Column() {
      Row({ space: Spacing.s3 }) {
        Stack() {
          InkIcon({ path: IconPaths.folder, color: this.c().accent })
        }
        .width(40)
        .height(40)
        .borderRadius(Radius.m)
        .backgroundColor(this.c().accentContainer)
        Column({ space: 2 }) {
          Text(locationSummary(this.location))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.location.inFolder && !this.location.reachable ? this.c().danger : this.c().onSurface)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text($r('app.string.loc_title'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
          ScopeLabel({ scope: 'device' })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        this.outlineButton($r('app.string.settings_switch_library'), 'settingsLocation', () => this.onOpenLocation())
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('location'))
    .id('location')

    SettingsSectionHeader({ title: $r('app.string.settings_tips') })
    Column() {
      // Flow 11: the contextual tips, on by default; Reset brings the seen ones back.
      Column() {
        this.switchRow($r('app.string.settings_show_tips'), $r('app.string.settings_show_tips_detail'), 'device', this.tipsOn,
          'settingsTips', (on: boolean) => {
            this.tipsOn = on;
            DeviceSettings.tips.setOn(on);
            this.toast(on ? $r('app.string.toast_tips_on') : $r('app.string.toast_tips_off'));
          })
        Divider().color(this.c().outline)
        // Flow 11, Tips A4: "Show tips again" says how many were seen.
        Row({ space: Spacing.s3 }) {
          Column({ space: 2 }) {
            Text($r('app.string.settings_show_tips_again'))
              .fontSize(TypeSize.body)
              .fontWeight(FontWeights.callout)
              .fontColor(this.c().onSurface)
            Text($r('app.string.tips_seen_count', this.seenTips.length, 4))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          this.outlineButton($r('app.string.settings_reset_tips_button'), 'settingsResetTips', () => {
            DeviceSettings.tips.reset();
            this.seenTips = DeviceSettings.tips.seenList();
            this.toast($r('app.string.toast_tips_reset'));
          })
        }
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      }
      .width('100%')
      .backgroundColor(this.groupBackground('tips'))
      .id('tips')
      Divider().color(this.c().outline)
      // UI-15: the first run again.
      Column() {
        this.linkRow($r('app.string.settings_welcome_tour'), undefined, '', 'settingsWelcome', () => this.onShowWelcome())
      }
      .width('100%')
      .backgroundColor(this.groupBackground('welcome'))
      .id('welcome')
      Divider().color(this.c().outline)
      // Flow 8: the sample notebook of the first run, as a new copy.
      Column() {
        this.welcomeNotebookRow()
      }
      .width('100%')
      .backgroundColor(this.groupBackground('welcomeNotebook'))
      .id('welcomeNotebook')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.c().surfaceRaised)
    this.tipsSeenCard()
    this.restoreLink('general', $r('app.string.settings_general'))
  }

  /** Settings › General › Tips you have seen (flow 11, Tips A4): each seen tip and when. */
  @Builder
  tipsSeenCard() {
    SettingsSectionHeader({ title: $r('app.string.tips_seen_title') })
    Column() {
      if (this.seenTips.length === 0) {
        Text($r('app.string.tips_seen_none'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      }
      ForEach(this.seenTips, (t: SeenTip, i: number) => {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.check, iconSize: 18, color: this.c().accent })
          Text(tipTitle(t.id))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          if (t.atMs > 0) {
            Text(this.seenWhen(t.atMs))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
        .border({ width: { top: i > 0 ? 1 : 0 }, color: this.c().outline })
        .accessibilityGroup(true)
        .id(`tipSeen-${t.id}`)
      }, (t: SeenTip) => t.id)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.c().surfaceRaised)
    .id('tipsSeen')
  }

  private seenWhen(atMs: number): ResourceStr {
    const day = seenDay(atMs, Date.now());
    if (day === 'today') {
      return $r('app.string.tips_seen_today');
    }
    if (day === 'yesterday') {
      return $r('app.string.tips_seen_yesterday');
    }
    try {
      return new Intl.DateTimeFormat(AppSettings.localeTag(), { dateStyle: 'medium' }).format(new Date(atMs));
    } catch (e) {
      return new Date(atMs).toDateString();
    }
  }

  @Builder
  appearancePage() {
    SettingsSectionHeader({ title: $r('app.string.theme'), scope: 'follows' })
    Column() {
      // Flow 8: a card per theme with a small page. Paper comes with the paper theme.
      ThemeCards({
        theme: this.theme, onPick: (id: string) => {
          if (id !== this.theme) {
            this.choose('theme', id);
          }
        }
      })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('theme'))
    .id('theme')
    SettingsSectionHeader({ title: $r('app.string.settings_dark_theme') })
    Column() {
      this.segmentRow($r('app.string.pages_in_dark_theme'), DARK_PAGES, this.darkPages, 'darkPages', 'follows')
      Text($r('app.string.settings_ink_colors_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s3))
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('darkPages'))
    .id('darkPages')
    // Flow 8: Text size, interface and markdown text on top of the system's size.
    SettingsSectionHeader({ title: $r('app.string.settings_text_size'), scope: 'follows' })
    Column({ space: Spacing.s1 }) {
      Row() {
        Text($r('app.string.settings_text_size_detail'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
        Text(`${this.textScale}%`)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      Row({ space: Spacing.s2 }) {
        Text('A').fontSize(13).fontColor(this.c().onSurfaceMuted)
        InkSlider({
          value: Math.max(0, TEXT_SCALES.indexOf(this.textScale)),
          min: 0,
          max: TEXT_SCALES.length - 1,
          step: 1,
          stops: true,
          label: $r('app.string.settings_text_size'),
          controlId: 'settingsTextSizeSlider',
          onValue: (v: number) => {
            this.textScale = TEXT_SCALES[Math.round(v)];
          },
          onValueEnd: (v: number) => {
            AppSettings.setTextScale(TEXT_SCALES[Math.round(v)]);
          }
        })
          .layoutWeight(1)
        Text('A').fontSize(22).fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('textSize'))
    .id('textSize')
    // M9: eye comfort and e-ink mode.
    Column() {
      DisplaySettingsSection({ showToolbar: false })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.searchMark === 'display' ? this.searchHighlight(0.25) : Color.Transparent)
    .id('display')
    // UI-27: the fonts this library keeps, and the catalog (f8-m12).
    Column() {
      FontsSettingsSection()
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.searchMark === 'fonts' ? this.searchHighlight(0.25) : Color.Transparent)
    .id('fonts')
    this.restoreLink('appearance', $r('app.string.settings_appearance'))
  }

  @Builder
  penPage() {
    // Flow 11 (UI-06): what opens beside the page moves away from the writing hand.
    SettingsSectionHeader({ title: $r('app.string.settings_writing_hand'), scope: 'device' })
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s3 }) {
        this.handCard('left', $r('app.string.hand_left'), $r('app.string.settings_hand_left_detail'))
        this.handCard('right', $r('app.string.hand_right'), $r('app.string.settings_hand_right_detail'))
      }
      .width('100%')
      .direction(Direction.Ltr)
      if (this.hand.length === 0) {
        Text($r('app.string.settings_hand_not_set'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .id('writingHandNotSet')
      }
    }
    .width('100%')
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('writingHand'))
    .id('writingHand')
    // PEN-03 (flow 8): the pressure curve, under the hand as in the prototype.
    SettingsSectionHeader({ title: $r('app.string.settings_pressure'), scope: 'device' })
    Column({ space: Spacing.s2 }) {
      Row({ space: Spacing.s3 }) {
        ForEach(PRESSURE_CHOICES, (c: PressureCurveChoice) => {
          this.pressureCard(c)
        }, (c: PressureCurveChoice) => c)
      }
      .width('100%')
      .direction(Direction.Ltr)
      Text($r('app.string.settings_pressure_footer'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
    }
    .width('100%')
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('pressure'))
    .id('pressure')
    SettingsSectionHeader({ title: $r('app.string.settings_pen_and_touch') })
    Column() {
      this.segmentRow($r('app.string.settings_draw_finger'), FINGER, this.finger, 'finger', 'device')
      Text($r('app.string.settings_draw_finger_detail'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s3))
      this.segmentRow($r('app.string.settings_palm_size'), PALM, this.palm, 'palm', 'device')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('penTouch'))
    .id('penTouch')
    // M10: a held finger gives the pen a second behavior (PEN-31, flow 12 settings A1).
    FingerHeldSection()
    SettingsSectionHeader({ title: $r('app.string.settings_check_pen') })
    Column() {
      Row({ space: Spacing.s3 }) {
        Column({ space: 2 }) {
          Text($r('app.string.settings_pen_test'))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
          Text(this.resText($r('app.string.settings_pen_test_detail')) + ' ' +
            this.resText($r('app.string.settings_pressure_now')).replace('%s',
              this.resText(this.pressureTitle(this.pressureCurve === 'custom' ? 'default' : this.pressureCurve as PressureCurveChoice))))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        this.outlineButton($r('app.string.settings_pen_test_open'), 'settingsPenTest', () => {
          this.penTestSheet = true;
        })
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('penTest'))
    .id('penTest')
    PenSettingsSection()
    this.restoreLink('pen', $r('app.string.settings_group_pen'))
  }

  @Builder
  gesturesPage() {
    SettingsSectionHeader({ title: $r('app.string.settings_gestures') })
    Column() {
      Column() {
        this.segmentRow($r('app.string.gestures_two_finger'), TWO_TAP, this.twoTap, 'twoTap', 'follows')
        Divider().color(this.c().outline)
        this.segmentRow($r('app.string.gestures_three_finger'), THREE_TAP, this.threeTap, 'threeTap', 'follows')
      }
      .width('100%')
      .backgroundColor(this.groupBackground('taps'))
      .id('taps')
      Divider().color(this.c().outline)
      Column() {
        this.segmentRow($r('app.string.settings_tap_timeout'), TAP_TIMEOUT, this.tapTimeout, 'tapTimeout', 'follows')
      }
      .width('100%')
      .backgroundColor(this.groupBackground('tapTimeout'))
      .id('tapTimeout')
      Divider().color(this.c().outline)
      this.linkRow($r('app.string.settings_gestures_pen'), $r('app.string.settings_gestures_pen_detail'), 'device', 'settingsGesturesPen',
        () => {
          this.page = 'pen';
        })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.c().surfaceRaised)
    SettingsSectionHeader({ title: $r('app.string.settings_keyboard') })
    Column() {
      this.valueLinkRow($r('app.string.settings_keyboard_shortcuts'),
        plural(getContext(this), $r('app.plural.shortcuts_count'), shortcuts().length), 'settingsShortcuts', () => {
          this.shortcutsSheet = true;
        })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('shortcuts'))
    .id('shortcuts')
    this.restoreLink('gestures', $r('app.string.settings_group_gestures'))
  }

  @Builder
  notesPage() {
    SettingsSectionHeader({ title: $r('app.string.md_settings_editor'), scope: 'device' })
    Column({ space: Spacing.s2 }) {
      this.segmentRow($r('app.string.md_settings_editor_for'), EDITOR_MODES, this.editorMode, 'editorMode', '')
      Text($r('app.string.md_settings_editor_detail'))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s3))
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .id('settingsMarkdownEditor')
    SettingsSectionHeader({ title: $r('app.string.settings_markdown'), scope: 'follows' })
    Column() {
      this.segmentRow($r('app.string.open_notes_in'), NOTE_VIEWS, this.noteView, 'noteView', '')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    // M6: blocks, templates and daily notes, tasks, todo.txt and calendar.txt, slides, capture.
    KnowledgeSettingsSection()
    this.restoreLink('markdown', $r('app.string.settings_group_markdown'))
  }

  /** Settings › Study › Daily study (flow 8): the daily reminder and Show streak. */
  @Builder
  studyDailyCard() {
    SettingsSectionHeader({ title: $r('app.string.settings_daily_study'), scope: 'follows' })
    Column() {
      this.switchRow($r('app.string.study_reminder_setting'), $r('app.string.study_reminder_detail'), '',
        this.reminder.length > 0, 'settingsStudyReminder', (on: boolean) => this.setReminderOn(on))
      if (this.reminder.length > 0) {
        Divider().color(this.c().outline)
        this.valueLinkRow($r('app.string.study_reminder_time'), this.reminder, 'settingsStudyReminderTime',
          () => this.pickReminderTime())
      }
      Divider().color(this.c().outline)
      this.switchRow($r('app.string.settings_show_streak'), $r('app.string.settings_show_streak_detail'), '',
        this.showStreak, 'settingsStreak', (on: boolean) => {
          this.showStreak = on;
          AppSettings.setShowStreak(on);
        })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.groupBackground('studyDaily'))
    .id('studyDaily')
  }

  private async setReminderOn(on: boolean): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    if (on && !(await StudyReminder.allowed(context))) {
      this.reminder = '';
      this.toast($r('app.string.study_reminder_off'));
      return;
    }
    this.reminder = on ? DEFAULT_REMINDER_TIME : '';
    AppSettings.setStudyReminder(this.reminder);
    StudyReminder.apply(context);
  }

  private pickReminderTime(): void {
    const parts = reminderParts(this.reminder);
    const start = new Date();
    start.setHours(parts[0], parts[1], 0, 0);
    TimePickerDialog.show({
      selected: start,
      useMilitaryTime: true,
      onAccept: (v: TimePickerResult) => {
        const h = v.hour ?? parts[0];
        const m = v.minute ?? parts[1];
        this.reminder = `${h < 10 ? '0' : ''}${h}:${m < 10 ? '0' : ''}${m}`;
        AppSettings.setStudyReminder(this.reminder);
        StudyReminder.apply(getContext(this) as common.UIAbilityContext);
      }
    });
  }

  @Builder
  syncPage() {
    SettingsSectionHeader({ title: $r('app.string.sync_method') })
    Column() {
      Row() {
        Text($r('app.string.sync_open_settings'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().accent)
          .layoutWeight(1)
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s1 })
      .onClick(() => this.onOpenSync())
      .id('settingsSync')
      SyncStatusCard({ compact: false, onOpen: () => this.onOpenSync() })
        .padding({ left: Spacing.s1, right: Spacing.s1, bottom: Spacing.s1 })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    // Flow 8: the devices in the group; pairing and revoking stay on the Sync screen.
    SettingsSectionHeader({ title: $r('app.string.sync_your_devices') })
    Column() {
      SyncDevicesCard({ onAddDevice: () => this.onOpenSync() })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('devices'))
    .id('devices')
  }

  @Builder
  backupPage() {
    // M8: backups to WebDAV and Nextcloud (SYN-19, SYN-22).
    SettingsSectionHeader({ title: $r('app.string.settings_backup_group') })
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.archive, color: this.c().onSurface })
        Text($r('app.string.backup_title'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .onClick(() => this.onOpenBackup())
      .id('settingsBackup')
      // Flow 8 (8:export-library): one .zip with every note and its history, as the library's import sheet offers.
      if (this.canExportLibrary()) {
        Divider().color(this.c().outline)
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.archive, color: this.c().onSurface })
          Column({ space: 2 }) {
            Text($r('app.string.okr_export_library')).fontSize(TypeSize.body).fontColor(this.c().onSurface)
            Text(this.exportingLibrary ? $r('app.string.ex_exporting') : $r('app.string.okr_export_library_detail'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .accessibilityGroup(true)
        .enabled(!this.exportingLibrary)
        .onClick(() => this.exportLibrary())
        .id('settingsExportLibrary')
      }
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
  }

  private canExportLibrary(): boolean {
    try {
      return libraryExchanges(appLibrary(getContext(this)));
    } catch (e) {
      return false;
    }
  }

  /** The whole library as one .zip, written to the cache, then saved where the person picks (DocumentViewPicker). */
  private exportLibrary(): void {
    const context = getContext(this) as common.UIAbilityContext;
    this.exportingLibrary = true;
    // The core call blocks; the next frame shows "Exporting…" first.
    setTimeout(() => {
      let dir = '';
      let files: string[] = [];
      try {
        dir = freshCacheDir(context, 'export');
        files = appLibrary(context).exportItem('', 'zip', dir, 300, false);
      } catch (e) {
        this.exportingLibrary = false;
        inkToast({ message: $r('app.string.toast_failed') });
        return;
      }
      this.exportingLibrary = false;
      saveExports(context, files).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'save picker failed: %{public}s', e.message);
      }).finally(() => removeDir(dir));
    }, 50);
  }

  @Builder
  privacyPage() {
    // M9: the app lock of this device (UI-26), with Lock after and quick capture (flow 8).
    SettingsSectionHeader({ title: $r('app.string.applock_title') })
    Column() {
      Row({ space: Spacing.s3 }) {
        Column({ space: 2 }) {
          Text($r('app.string.applock_toggle'))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.lockAvailable || this.lock.on ? this.c().onSurface : this.c().onSurfaceMuted)
          if (!this.lockAvailable) {
            Text($r('app.string.applock_no_screen_lock'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          ScopeLabel({ scope: 'device' })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        InkSwitch({
          isOn: this.lock.on,
          available: this.lockAvailable || this.lock.on,
          label: $r('app.string.applock_toggle'),
          hint: this.lockAvailable ? '' : $r('app.string.applock_no_screen_lock'),
          controlId: 'appLockToggle',
          // It shows the new choice once that is saved.
          onToggle: (on: boolean) => this.setLockOn(on)
        })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      Divider().color(this.c().outline)
      this.switchRow($r('app.string.applock_quick_capture'), $r('app.string.applock_quick_capture_footer'), 'device',
        this.lock.quickCapture, 'appLockQuickCapture', (on: boolean) => this.changeLock((now: AppLock) => withQuickCapture(now, on)),
        this.lock.on)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.searchMark === 'appLock' ? this.searchHighlight(0.25) : this.c().surfaceRaised)
    .id('appLock')

    SettingsSectionHeader({ title: $r('app.string.enc_lock_after') })
    Column() {
      ForEach(APP_LOCK_AFTER, (m: number, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        Row() {
          Text(afterLabel(m))
            .fontSize(TypeSize.body)
            .fontColor(this.lock.on ? this.c().onSurface : this.c().onSurfaceMuted)
            .layoutWeight(1)
          if (this.lock.afterMinutes === m) {
            InkIcon({ path: IconPaths.check, color: this.lock.on ? this.c().accent : this.c().onSurfaceMuted })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .enabled(this.lock.on)
        .accessibilitySelected(this.lock.afterMinutes === m)
        .onClick(() => this.changeLock((now: AppLock) => withAfter(now, m)))
        .id(`appLockAfter-${m}`)
      }, (m: number) => `${m}`)
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('lockAfter'))
    .id('lockAfter')
    Row({ space: 6 }) {
      InkIcon({ path: IconPaths.lock, iconSize: 14, color: this.c().onSurfaceMuted })
      Text($r('app.string.privacy_lock_footer'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(edges(Spacing.s2, Spacing.s2, Spacing.s2, Spacing.s2))

    // M8: encrypted notes (SYN-23).
    if (this.encryptionAvailable) {
      Column() {
        Row({ space: Spacing.s3 }) {
          InkIcon({ path: IconPaths.lock, color: this.c().onSurface })
          Text($r('app.string.enc_settings_title'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Text(lockStateText(this.encryption.state()))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurfaceMuted)
          InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
        .onClick(() => this.onOpenEncryption())
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.groupBackground('encryption'))
      .id('encryption')
    }

    SettingsSectionHeader({ title: $r('app.string.privacy_preview') })
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.eye, color: this.c().accent })
        Column({ space: 2 }) {
          Text($r('app.string.privacy_see_what'))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
          Text($r('app.string.privacy_see_what_detail'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        this.outlineButton($r('app.string.privacy_preview_button'), 'settingsLockPreview', () => {
          this.lockPreview = true;
        })
      }
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('preview'))
    .id('preview')

    // ORG-20: what Celia and shortcuts may find (titles and first lines, on this device); encrypted
    // notes and locked notebooks never.
    SettingsSectionHeader({ title: $r('app.string.assistant_section') })
    Column() {
      InkSwitchRow({
        title: $r('app.string.assistant_show'),
        hint: $r('app.string.assistant_show_hint'),
        isOn: this.assistantShows,
        controlId: 'assistantShowsNotes',
        onToggle: (on: boolean) => this.setAssistantShows(on)
      })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('assistant'))
    .id('assistant')

    SettingsSectionHeader({ title: $r('app.string.privacy_collects') })
    Column() {
      Row({ space: Spacing.s3 }) {
        Column({ space: 2 }) {
          Text($r('app.string.privacy_usage'))
            .fontSize(TypeSize.body)
            .fontWeight(FontWeights.callout)
            .fontColor(this.c().onSurface)
          Text($r('app.string.privacy_usage_detail'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text($r('app.string.privacy_never_collected'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .accessibilityGroup(true)
      Divider().color(this.c().outline)
      // PLT-13: what can leave this device, per feature, and when.
      this.valueLinkRow($r('app.string.okr_data_title'), '', 'privacyData', () => {
        this.dataSheet = true;
      })
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('collects'))
    .id('collects')

    // M9: crash reports, only with consent (PLT-14).
    Column() {
      CrashSettingsSection()
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.searchMark === 'crash' ? this.searchHighlight(0.25) : Color.Transparent)
    .id('crash')
  }

  private setLockOn(on: boolean): void {
    if (!on) {
      this.changeLock((now: AppLock) => turnedOff(now));
      return;
    }
    // One check first, so nobody locks themselves out.
    let reason = '';
    try {
      reason = getContext(this).resourceManager.getStringSync($r('app.string.applock_check_turn_on').id);
    } catch (e) {
      reason = '';
    }
    AppLockCenter.turnOn(reason, this).then((r: LockChange) => {
      lockChangeDone(r);
      this.reloadLock();
    });
  }

  /** A weaker lock (off, later, quick capture while locked) asks for the device's unlock first. */
  private changeLock(edit: (now: AppLock) => AppLock): void {
    let reason = '';
    try {
      reason = getContext(this).resourceManager.getStringSync($r('app.string.applock_check_change').id);
    } catch (e) {
      reason = '';
    }
    AppLockCenter.change(edit, reason, this).then((r: LockChange) => {
      lockChangeDone(r);
      this.reloadLock();
    });
  }

  @Builder
  accessibilityPage() {
    SettingsSectionHeader({ title: $r('app.string.a11y_system') })
    Column() {
      this.row($r('app.string.a11y_text_size'), $r('app.string.a11y_follows_system'))
      Divider().color(this.c().outline)
      // Flow 8: Increase contrast, this device only; HarmonyOS draws its own high-contrast text.
      Column() {
        this.segmentRow($r('app.string.okr_contrast'), CONTRAST, this.contrastChoice, 'contrast', 'device')
        Text($r('app.string.okr_contrast_detail'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s3))
      }
      .width('100%')
      .backgroundColor(this.groupBackground('contrast'))
      .id('contrast')
      Divider().color(this.c().outline)
      // UI-22: highlight colors told apart by more than hue.
      Column() {
        this.switchRow($r('app.string.okr_color_blind'), $r('app.string.okr_color_blind_detail'), 'device',
          this.colorBlind, 'settingsColorBlind', (on: boolean) => {
            this.colorBlind = on;
            AppSettings.setColorBlindMarks(on);
          })
      }
      .width('100%')
      .backgroundColor(this.groupBackground('colorBlind'))
      .id('colorBlind')
      Divider().color(this.c().outline)
      // Flow 8: Reduce motion on top of the system's setting, and the tap timeout.
      Column() {
        this.segmentRow($r('app.string.a11y_reduce_motion'), MOTION, this.motion, 'motion', 'follows')
      }
      .width('100%')
      .backgroundColor(this.groupBackground('motion'))
      .id('motion')
      Divider().color(this.c().outline)
      this.segmentRow($r('app.string.settings_tap_timeout'), TAP_TIMEOUT, this.tapTimeout, 'tapTimeout', 'follows')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.c().surfaceRaised)
    Text($r('app.string.a11y_footer'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, 0))
    // UI-20: what the screen reader says on its own.
    SettingsSectionHeader({ title: $r('app.string.a11y_screen_reader') })
    Column() {
      Column() {
        this.switchRow($r('app.string.a11y_announce_tool'), undefined, 'follows', this.announceTool,
          'settingsAnnounceTool', (on: boolean) => {
            this.announceTool = on;
            AppSettings.setAnnounceToolChanges(on);
          })
      }
      .width('100%')
      .backgroundColor(this.groupBackground('announceTool'))
      .id('announceTool')
      Divider().color(this.c().outline)
      Column() {
        this.switchRow($r('app.string.a11y_announce_remote'), $r('app.string.a11y_announce_remote_detail'), 'follows',
          this.announceRemote, 'settingsAnnounceRemote', (on: boolean) => {
            this.announceRemote = on;
            AppSettings.setAnnounceRemoteChanges(on);
          })
      }
      .width('100%')
      .backgroundColor(this.groupBackground('announceRemote'))
      .id('announceRemote')
      Divider().color(this.c().outline)
      // UI-20: a page's recognized handwriting with the page, this device only.
      Column() {
        this.switchRow($r('app.string.okr_read_handwriting'), $r('app.string.okr_read_handwriting_detail'), 'device',
          this.readHandwriting, 'settingsReadHandwriting', (on: boolean) => {
            this.readHandwriting = on;
            AppSettings.setReadHandwriting(on);
          })
      }
      .width('100%')
      .backgroundColor(this.groupBackground('readHandwriting'))
      .id('readHandwriting')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.c().surfaceRaised)
    this.restoreLink('accessibility', $r('app.string.settings_group_accessibility'))
  }

  @Builder
  aboutPage() {
    SettingsSectionHeader({ title: $r('app.string.settings_about') })
    Column() {
      this.row($r('app.string.about_app_version'), this.appVersion)
      Divider().color(this.c().outline)
      if (this.core.isNative) {
        this.row($r('app.string.about_core_version'), this.core.value)
      } else {
        this.row($r('app.string.about_core_version'), $r('app.string.about_core_stub', this.core.value))
      }
      Divider().color(this.c().outline)
      this.row($r('app.string.about_license'), $r('app.string.about_license_value'))
      Divider().color(this.c().outline)
      Column() {
        this.valueLinkRow($r('app.string.about_licenses'),
          plural(getContext(this), $r('app.plural.licenses_count'), thirdParties().length + this.crateCount),
          'settingsLicenses', () => {
            this.licensesSheet = true;
          })
      }
      .width('100%')
      .backgroundColor(this.groupBackground('licenses'))
      .id('licenses')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .clip(true)
    .backgroundColor(this.c().surfaceRaised)
  }

  /** A setting with a switch at its end. */
  @Builder
  switchRow(title: Resource, detail: Resource | undefined, scope: string, on: boolean, id: string,
    change: (on: boolean) => void, enabled: boolean = true) {
    Row({ space: Spacing.s3 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.callout)
          .fontColor(enabled ? this.c().onSurface : this.c().onSurfaceMuted)
        if (detail !== undefined) {
          Text(detail)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        if (scope.length > 0) {
          ScopeLabel({ scope: scope })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkSwitch({
        isOn: on,
        available: enabled,
        label: title,
        hint: detail ?? '',
        controlId: id,
        onToggle: change
      })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
  }

  /** A row with a value and a chevron that opens a page. */
  @Builder
  valueLinkRow(title: Resource, value: string, id: string, action: () => void) {
    Row({ space: Spacing.s2 }) {
      Text(title)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(value)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurfaceMuted)
      InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(action)
    .id(id)
  }

  /** An outlined button at the end of a row, as "Switch library…" and "Preview lock screen". */
  @Builder
  outlineButton(label: Resource, id: string, action: () => void) {
    InkButton({
      label: label,
      variant: InkButtonVariant.SECONDARY,
      controlId: id,
      onTap: action
    })
      .constraintSize({ minHeight: Size.hitTarget })
  }

  private pressureTitle(c: PressureCurveChoice): Resource {
    return c === 'light' ? $r('app.string.pressure_light') : c === 'firm' ? $r('app.string.pressure_firm') :
      $r('app.string.pressure_default');
  }

  private pressureDetail(c: PressureCurveChoice): Resource {
    return c === 'light' ? $r('app.string.pressure_light_detail') : c === 'firm' ?
      $r('app.string.pressure_firm_detail') : $r('app.string.pressure_default_detail');
  }

  /** The curve as path commands in a 64 × 60 box, (0, 0) bottom left to (1, 1) top right. */
  private pressurePath(c: PressureCurveChoice): string {
    const t = PenPressure.tableFor(c);
    const inset = 6;
    const w = vp2px(64 - 2 * inset);
    const h = vp2px(60 - 2 * inset);
    let d = '';
    t.forEach((v: number, i: number) => {
      const x = vp2px(inset) + w * i / (t.length - 1);
      const y = vp2px(inset) + h * (1 - v);
      d += (i === 0 ? 'M' : ' L') + x.toFixed(1) + ' ' + y.toFixed(1);
    });
    return d;
  }

  /** Settings › Pen and handwriting › Pressure: one card per curve with the curve drawn (PEN-03). */
  @Builder
  pressureCard(c: PressureCurveChoice) {
    Column({ space: Spacing.s2 }) {
      Stack() {
        Path()
          .width(64)
          .height(60)
          .commands(`M${vp2px(6)} ${vp2px(6)} L${vp2px(6)} ${vp2px(54)} L${vp2px(58)} ${vp2px(54)}`)
          .fill(Color.Transparent)
          .stroke(this.c().outline)
          .strokeWidth(1.2)
        Path()
          .width(64)
          .height(60)
          .commands(this.pressurePath(c))
          .fill(Color.Transparent)
          .stroke(this.pressureCurve === c ? this.c().accent : this.c().onSurfaceMuted)
          .strokeWidth(2.4)
          .strokeLineCap(LineCapStyle.Round)
          .strokeLineJoin(LineJoinStyle.Round)
      }
      .width(64)
      .height(60)
      .accessibilityLevel('no')
      Text(this.pressureTitle(c))
        .fontSize(TypeSize.callout)
        .fontWeight(this.pressureCurve === c ? FontWeights.headline : FontWeights.callout)
        .fontColor(this.pressureCurve === c ? this.c().onAccentContainer : this.c().onSurface)
    }
    .layoutWeight(1)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .border({ width: this.pressureCurve === c ? 2 : 1, color: this.pressureCurve === c ? this.c().accent : this.c().outlineStrong })
    .backgroundColor(this.pressureCurve === c ? this.c().accentContainer : this.c().surface)
    .direction(Direction.Auto)
    .accessibilityGroup(true)
    .accessibilitySelected(this.pressureCurve === c)
    .accessibilityDescription(this.pressureDetail(c))
    .onClick(() => PenPressure.set(c))
    .id('pressure-' + c)
  }

  /** Settings › Pen and handwriting › Writing hand: one card per hand (flow 11). */
  @Builder
  handCard(value: WritingHand, title: Resource, detail: Resource) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(TypeSize.body)
        .fontWeight(FontWeights.headline)
        .fontColor(this.hand === value ? this.c().onAccentContainer : this.c().onSurface)
      Text(detail)
        .fontSize(TypeSize.footnote)
        .fontColor(this.hand === value ? this.c().onAccentContainer : this.c().onSurfaceMuted)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .constraintSize({ minHeight: 64 })
    .justifyContent(FlexAlign.Center)
    .padding(Spacing.s3)
    .borderRadius(Radius.m)
    .border({ width: this.hand === value ? 2 : 1, color: this.hand === value ? this.c().accent : this.c().outlineStrong })
    .backgroundColor(this.hand === value ? this.c().accentContainer : this.c().surface)
    .direction(Direction.Auto)
    .accessibilityGroup(true)
    .accessibilitySelected(this.hand === value)
    .onClick(() => {
      this.hand = value;
      DeviceSettings.setWritingHand(value);
    })
    .id('writingHand-' + value)
  }

  /**
   * "Add the Welcome notebook again" (flow 8, General): the core writes the sample the app bundles
   * for the first run, in the app's language, into the top of the library as a new copy
   * ("Welcome to Inkstead (2)"); the library lists it at once. Dimmed without the core.
   */
  @Builder
  welcomeNotebookRow() {
    Row() {
      Column({ space: 2 }) {
        Text($r('app.string.settings_welcome_notebook'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text($r('app.string.settings_welcome_notebook_detail'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkIcon({ path: IconPaths.plus, iconSize: 18, color: this.c().onSurfaceMuted })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .opacity(isNativeLibrary() ? 1 : 0.5)
    .enabled(isNativeLibrary())
    .accessibilityGroup(true)
    .onClick(() => this.addWelcomeNotebook())
    .id('settingsWelcomeNotebook')
  }

  private addWelcomeNotebook(): void {
    const context = getContext(this) as common.UIAbilityContext;
    const json = sampleJson(context, AppSettings.languageTag());
    if (json === undefined) {
      this.toast($r('app.string.settings_welcome_notebook_failed'));
      return;
    }
    try {
      const item = appLibrary(context).addSampleNotebook('', json);
      bumpLibrary();
      this.toast($r('app.string.settings_welcome_notebook_added', item.name));
    } catch (e) {
      this.toast($r('app.string.settings_welcome_notebook_failed'));
    }
  }

  private toast(message: Resource): void {
    try {
      inkToast({ message: message });
    } catch (e) {
      // The toast is only a confirmation.
    }
  }

  /** "Restore <group> defaults" at the foot of a group (flow 8). */
  @Builder
  restoreLink(group: string, name: Resource) {
    Row({ space: 6 }) {
      InkIcon({ path: IconPaths.undo, iconSize: 16, color: this.c().accent, directional: true })
      Text($r('app.string.settings_restore_defaults', this.resText(name)))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().accent)
    }
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .margin({ top: Spacing.s6 })
    .borderRadius(8)
    .accessibilityGroup(true)
    .onClick(() => this.askRestore(group, name))
    .id(`settingsRestore-${group}`)
  }

  /** It asks first: only that group's settings go back, and nothing else changes. */
  private askRestore(group: string, name: Resource): void {
    const label = this.resText(name);
    const rm = getContext(this).resourceManager;
    try {
      this.getUIContext().showAlertDialog({
        title: rm.getStringSync($r('app.string.settings_restore_ask').id, label),
        message: rm.getStringSync($r('app.string.settings_restore_ask_body').id, label),
        primaryButton: { value: $r('app.string.cancel'), action: () => {
        } },
        secondaryButton: { value: $r('app.string.settings_restore_button'), action: () => this.restore(group, name) }
      });
    } catch (e) {
      this.restore(group, name);
    }
  }

  /** The groups whose settings live outside AppSettings (flow 8). */
  private restoreElsewhere(group: string): boolean {
    const context = getContext(this) as common.UIAbilityContext;
    const lib = appLibrary(context);
    switch (group) {
      case 'markdown':
        AppSettings.setDefaultNoteView('live');
        AppSettings.editorModes().restoreDefault();
        restoreKnowledgeDefaults(lib);
        return true;
      case 'documents':
        try {
          lib.setSetting('epub.reader', JSON.stringify(new ReaderSettings()));
        } catch (e) {
          // The core has no settings document: nothing kept here.
        }
        return true;
      case 'audio':
        AudioPrefs.restoreDefaults();
        SPEECH_DEFAULTS.forEach((kv: string[]) => DeviceStore.put(context, kv[0], kv[1]));
        return true;
      case 'backup':
        try {
          BackupCenter.setSchedule(lib, 'daily');
        } catch (e) {
          // No server set up, or a core without backups.
        }
        return true;
      default:
        return false;
    }
  }

  private resText(r: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(r.id);
    } catch (e) {
      return '';
    }
  }

  private restore(group: string, name: Resource): void {
    if (!AppSettings.restoreDefaults(group) && !this.restoreElsewhere(group)) {
      return;
    }
    this.noteView = AppSettings.defaultNoteView();
    this.editorMode = AppSettings.editorModes().deviceDefault();
    this.textScale = AppSettings.textScale();
    this.tapTimeout = `${AppSettings.tapTimeout()}`;
    this.motion = AppSettings.motionChoice();
    this.announceTool = AppSettings.announceToolChanges();
    this.announceRemote = AppSettings.announceRemoteChanges();
    this.theme = AppSettings.theme();
    this.darkPages = AppSettings.darkPages();
    this.startup = AppSettings.startup();
    this.resume = AppSettings.resume();
    this.finger = DeviceSettings.fingerDrawing();
    this.palm = DeviceSettings.palmSize();
    this.hand = DeviceSettings.writingHand();
    this.tipsOn = DeviceSettings.tips.on();
    this.twoTap = AppSettings.twoFingerTap();
    this.threeTap = AppSettings.threeFingerTap();
    // Sections that read their choices when they are built: build the group again.
    if (group === 'pen' || group === 'toolbar' || group === 'markdown' || group === 'audio' || group === 'sync' ||
      group === 'backup') {
      const back = group;
      this.page = 'general';
      setTimeout(() => {
        this.page = back;
      }, 0);
    }
    try {
      inkToast({ message: getContext(this).resourceManager.getStringSync(
        $r('app.string.settings_restored').id, this.resText(name)) });
    } catch (e) {
      // The toast is only a confirmation.
    }
  }

  /** A setting's name with a line that explains it and where it lives. */
  @Builder
  titleRow(title: Resource, detail: Resource | undefined, scope: string) {
    Column({ space: 2 }) {
      Text(title)
        .fontSize(TypeSize.body)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().onSurface)
      if (detail !== undefined) {
        Text(detail)
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
      }
      if (scope.length > 0) {
        ScopeLabel({ scope: scope })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s1))
  }

  /** A row that opens something else, with a chevron. */
  @Builder
  linkRow(title: Resource, detail: Resource | undefined, scope: string, id: string, action: () => void) {
    Row() {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        if (detail !== undefined) {
          Text(detail)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
        if (scope.length > 0) {
          ScopeLabel({ scope: scope })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(action)
    .id(id)
  }

  @Builder
  segmentRow(label: Resource, choices: Choice[], current: string, key: string, scope: string) {
    Column({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        Text(label)
          .fontSize(TypeSize.body)
          .fontWeight(FontWeights.callout)
          .fontColor(this.c().onSurface)
        if (scope.length > 0) {
          ScopeLabel({ scope: scope })
        }
      }
      .alignItems(HorizontalAlign.Start)
      // The element's segmented control (InkSegmentedControl): the selected pill passes 3:1 on
      // the track, where the old accentContainer fill was 1.15:1 (harmony-contrast.md).
      InkSegmentedControl({
        segments: choices.map((choice: Choice): InkSegment => new InkSegment(choice.label)),
        selected: this.indexIn(key, choices),
        onSelect: (index: number) => {
          if (index >= 0 && index < choices.length) {
            this.choose(key, choices[index].id);
          }
        }
      })
      .id(`${key}-segments`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
  }

  @Builder
  radioRow(choice: Choice) {
    Row() {
      Text(choice.label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      if (this.language === choice.id) {
        InkIcon({ path: IconPaths.check, color: this.c().accent })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(() => this.choose('language', choice.id))
    .id(`language-${choice.id}`)
  }

  private indexIn(key: string, choices: Choice[]): number {
    const index = choices.findIndex((choice: Choice) => this.selectedIn(key, choice.id));
    return index < 0 ? 0 : index;
  }

  private selectedIn(key: string, id: string): boolean {
    switch (key) {
      case 'theme':
        return this.theme === id;
      case 'darkPages':
        return this.darkPages === id;
      case 'noteView':
        return this.noteView === id;
      case 'editorMode':
        return this.editorMode === id;
      case 'startup':
        return this.startup === id;
      case 'finger':
        return this.finger === id;
      case 'palm':
        return this.palm === id;
      case 'twoTap':
        return this.twoTap === id;
      case 'threeTap':
        return this.threeTap === id;
      case 'tapTimeout':
        return this.tapTimeout === id;
      case 'motion':
        return this.motion === id;
      case 'contrast':
        return this.contrastChoice === id;
      default:
        return this.language === id;
    }
  }

  private choose(key: string, id: string): void {
    switch (key) {
      case 'theme':
        this.theme = id;
        // The app fades into the new theme (design/motion.md, "Theme switch").
        InkThemeSwitch.run(() => AppSettings.setTheme(id as ThemeChoice));
        break;
      case 'darkPages':
        this.darkPages = id;
        AppSettings.setDarkPages(id as DarkPagesChoice);
        break;
      case 'noteView':
        this.noteView = id;
        AppSettings.setDefaultNoteView(id as NoteView);
        break;
      case 'editorMode':
        this.editorMode = id;
        AppSettings.editorModes().setDeviceDefault(id === 'advanced' ? 'advanced' : 'simple');
        break;
      case 'startup':
        this.startup = id;
        AppSettings.setStartup(id as StartupChoice);
        break;
      case 'finger':
        this.finger = id;
        DeviceSettings.setFingerDrawing(id as FingerDrawing);
        break;
      case 'palm':
        this.palm = id;
        DeviceSettings.setPalmSize(palmSizeOf(id));
        break;
      case 'twoTap':
        this.twoTap = id;
        AppSettings.setTwoFingerTap(id as TapAction);
        break;
      case 'threeTap':
        this.threeTap = id;
        AppSettings.setThreeFingerTap(id as TapAction);
        break;
      case 'tapTimeout':
        this.tapTimeout = id;
        AppSettings.setTapTimeout(Number(id));
        break;
      case 'motion':
        this.motion = id;
        AppSettings.setMotionChoice(id);
        break;
      case 'contrast':
        this.contrastChoice = id;
        AppSettings.setContrast(id);
        break;
      default:
        if (this.language !== id) {
          this.language = id;
          AppSettings.setLanguage(id as LanguageChoice);
        }
    }
  }

  @Builder
  row(label: Resource, value: ResourceStr) {
    Row() {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(value)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
