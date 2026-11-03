// SPDX-License-Identifier: GPL-3.0-or-later

import { DisplaySettingsSection } from './DisplaySettingsSection';
import { bundleManager } from '@kit.AbilityKit';
import { componentUtils } from '@kit.ArkUI';
import { searchSettings, SETTINGS_PAGES, SettingsHit, settingsIndex } from './SettingsSearch';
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
  new Choice('dark', $r('app.string.theme_dark'))
];

const DARK_PAGES: Choice[] = [
  new Choice('paper', $r('app.string.pages_paper')),
  new Choice('tinted', $r('app.string.pages_tinted'))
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

/** The groups of Settings that open as a page of their own, as on Android and the iPad. */
export type SettingsPageId = '' | 'pen' | 'notes' | 'audio';

function pageTitle(page: string): Resource {
  switch (page) {
    case 'pen':
      return $r('app.string.settings_page_pen');
    case 'notes':
      return $r('app.string.settings_page_notes');
    case 'audio':
      return $r('app.string.settings_page_audio');
    default:
      return $r('app.string.settings');
  }
}

/**
 * Settings, in the order of UI-03: General (language, the welcome again), Appearance, the display,
 * pages for the pen, notes and tasks, and audio, speech and AI, Study, Sync and devices with the
 * library's place, Backup and export, Privacy (encrypted notes, app lock, crash reports), and About.
 */
@Component
export struct SettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State theme: string = AppSettings.theme();
  @State darkPages: string = AppSettings.darkPages();
  @State language: string = AppSettings.language();
  @State noteView: string = AppSettings.defaultNoteView();
  /** The page open inside Settings ('' for the first one); Index owns it so Back steps back. */
  @Link page: string;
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
  @StorageProp('inkstead.appLockSetting') appLockSetting: number = 0;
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

  aboutToAppear(): void {
    this.reloadEncryption();
    this.reloadLocation();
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
      Row({ space: Spacing.s1 }) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.back'))
        .onClick(() => {
          if (this.page.length > 0) {
            this.page = '';
          } else {
            this.onBack();
          }
        })
        Text(pageTitle(this.page))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding(edges(Spacing.s2, Spacing.s4, 0, 0))

      Scroll(this.scroller) {
        Column() {
          if (this.page === 'pen') {
            PenSettingsSection()
          } else if (this.page === 'notes') {
            this.notesPage()
          } else if (this.page === 'audio') {
            AudioSettingsSection()
            // M5: voice notes, transcription and speech models (AUD-07 to AUD-09).
            SpeechSettingsSection()
            // M5: the AI engine, summaries, questions, privacy and the AI log (AUD-15 to AUD-20).
            AiSettingsSection()
          } else {
            this.mainPage()
          }
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: 640 })
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .id('settingsScroll')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  /** The first page: the search field, then the results or the groups. */
  @Builder
  mainPage() {
    Search({ value: this.query, placeholder: $r('app.string.settings_search') })
      .width('100%')
      .height(Size.hitTarget)
      .margin({ top: Spacing.s2 })
      .backgroundColor(this.c().surfaceSunken)
      .placeholderColor(this.c().onSurfaceMuted)
      .fontColor(this.c().onSurface)
      .onChange((value: string) => {
        this.query = value;
      })
      .id('settingsSearch')
    if (this.query.trim().length > 0) {
      this.results()
    } else {
      this.mainGroups()
    }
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
            if (hit.place.length > 0) {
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

  /** Opens a result: a page of Settings, a screen of its own, or the group on the first page. */
  private pick(target: string): void {
    this.query = '';
    if (SETTINGS_PAGES.indexOf(target) >= 0) {
      this.page = target;
      return;
    }
    switch (target) {
      case 'sync':
        this.onOpenSync();
        return;
      case 'location':
        this.onOpenLocation();
        return;
      case 'backup':
        this.onOpenBackup();
        return;
      case 'encryption':
        this.onOpenEncryption();
        return;
      case 'appLock':
        this.onOpenAppLock();
        return;
      default:
        // Once the groups are back on screen.
        setTimeout(() => this.scrollToGroup(target), 50);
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
      // The group is not on screen; the first page stays where it is.
    }
  }

  @Builder
  notesPage() {
    this.groupTitle($r('app.string.settings_markdown'))
    Column() {
      this.segmentRow($r('app.string.open_notes_in'), NOTE_VIEWS, this.noteView, 'noteView')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    // M6: blocks, templates and daily notes, tasks, todo.txt and calendar.txt, slides, capture.
    KnowledgeSettingsSection()
  }

  @Builder
  pageRow(page: SettingsPageId, id: string) {
    Row() {
      Text(pageTitle(page))
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
    .onClick(() => {
      this.page = page;
    })
    .id(id)
  }

  @Builder
  mainGroups() {
    this.groupTitle($r('app.string.settings_general'))
    Column() {
      ForEach(LANGUAGES, (choice: Choice, i: number) => {
        if (i > 0) {
          Divider().color(this.c().outline)
        }
        this.radioRow(choice)
      }, (choice: Choice) => choice.id)
      Divider().color(this.c().outline)
      // UI-15: the first run again.
      Row() {
        Text($r('app.string.onb_show_again'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .onClick(() => this.onShowWelcome())
      .id('settingsWelcome')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('language'))
    .id('language')

    this.groupTitle($r('app.string.settings_appearance'))
    Column() {
      this.segmentRow($r('app.string.theme'), THEMES, this.theme, 'theme')
      Divider().color(this.c().outline)
      this.segmentRow($r('app.string.pages_in_dark_theme'), DARK_PAGES, this.darkPages, 'darkPages')
      Text($r('app.string.pages_in_dark_theme_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s3))
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('appearance'))
    .id('appearance')

    // M9: eye comfort, the toolbar and e-ink mode.
    Column() {
      DisplaySettingsSection()
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.searchMark === 'display' ? this.searchHighlight(0.25) : Color.Transparent)
    .id('display')

    // Long groups open as a page of their own, as on Android and the iPad.
    Column() {
      this.pageRow('pen', 'settings-Pen')
      Divider().color(this.c().outline)
      this.pageRow('notes', 'settings-Notes')
      Divider().color(this.c().outline)
      this.pageRow('audio', 'settings-Audio')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .margin({ top: Spacing.s6 })

    // M7: the study timer and focus mode (LRN-09, LRN-10).
    Column() {
      TimerSettingsSection()
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.searchMark === 'timerSettings' ? this.searchHighlight(0.25) : Color.Transparent)
    .id('timerSettings')

    Column() {
      Row() {
        Text($r('app.string.settings_sync_and_devices'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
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
    .margin({ top: Spacing.s6 })

    // M8: the library on this tablet or in a folder a cloud provider syncs.
    this.groupTitle($r('app.string.settings_library_group'))
    Column() {
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.folder, color: this.c().onSurface })
        Text($r('app.string.loc_title'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
        Text(locationSummary(this.location))
          .fontSize(TypeSize.body)
          .fontColor(this.location.inFolder && !this.location.reachable ? this.c().danger :
            this.c().onSurfaceMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.End)
          .layoutWeight(1)
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .onClick(() => this.onOpenLocation())
      .id('settingsLocation')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    // M8: backups to WebDAV and Nextcloud (SYN-19, SYN-22).
    this.groupTitle($r('app.string.settings_backup_group'))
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
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    // M9: encrypted notes, the app lock and crash reports, together (UI-03).
    this.groupTitle($r('app.string.settings_privacy'))
    Column() {
      // M8: encrypted notes (SYN-23).
      if (this.encryptionAvailable) {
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
        .id('settingsEncryption')
      }
      // M9: the app lock of this device (UI-26).
      if (this.encryptionAvailable) {
        Divider().color(this.c().outline)
      }
      Row({ space: Spacing.s3 }) {
        InkIcon({ path: IconPaths.lock, color: this.c().onSurface })
        Text($r('app.string.applock_title'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        Text(this.appLockSetting >= 0 && AppLockCenter.value().on ? $r('app.string.applock_on') : $r('app.string.enc_state_off'))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
        InkIcon({ path: IconPaths.chevronRight, iconSize: 18, color: this.c().onSurfaceMuted, directional: true })
      }
      .width('100%')
      .constraintSize({ minHeight: Size.hitTarget })
      .padding(edges(Spacing.s4, Spacing.s4, Spacing.s3, Spacing.s3))
      .onClick(() => this.onOpenAppLock())
      .id('settingsAppLock')
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)

    // M9: crash reports, only with consent (PLT-14).
    Column() {
      CrashSettingsSection()
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.searchMark === 'crash' ? this.searchHighlight(0.25) : Color.Transparent)
    .id('crash')

    Text($r('app.string.settings_about'))
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s4, 0, Spacing.s6, Spacing.s2))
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
    }
    .width('100%')
    .borderRadius(Radius.l)
    .backgroundColor(this.groupBackground('about'))
    .id('about')
  }

  @Builder
  groupTitle(label: Resource) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .padding(edges(Spacing.s4, 0, Spacing.s6, Spacing.s2))
  }

  @Builder
  segmentRow(label: Resource, choices: Choice[], current: string, key: string) {
    Column({ space: Spacing.s2 }) {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
      Row({ space: 2 }) {
        ForEach(choices, (choice: Choice) => {
          Text(choice.label)
            .fontSize(TypeSize.subhead)
            .fontWeight(FontWeights.callout)
            .fontColor(this.selectedIn(key, choice.id) ? this.c().onAccentContainer : this.c().onSurface)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(Size.hitTarget - 8)
            .borderRadius(Radius.m)
            .backgroundColor(this.selectedIn(key, choice.id) ? this.c().accentContainer : Color.Transparent)
            .onClick(() => this.choose(key, choice.id))
            .id(`${key}-${choice.id}`)
        }, (choice: Choice) => choice.id)
      }
      .width('100%')
      .padding(2)
      .borderRadius(Radius.m + 2)
      .backgroundColor(this.c().surfaceSunken)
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

  private selectedIn(key: string, id: string): boolean {
    switch (key) {
      case 'theme':
        return this.theme === id;
      case 'darkPages':
        return this.darkPages === id;
      case 'noteView':
        return this.noteView === id;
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
