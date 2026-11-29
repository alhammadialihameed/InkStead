// SPDX-License-Identifier: GPL-3.0-or-later

import { SettingsSectionHeader } from '../components/SettingsGroups';
import { PrefOption } from '../canvas/PenSettingsSection';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { inkMenu } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { speedLabel, SPEED_STEPS } from './AudioModel';
import { AUDIO_BITRATES, AUDIO_LEAD_INS, AUDIO_SKIP_STEPS, AudioPrefs } from './AudioPrefs';
import { InkSwitchRow } from 'inkdesign';

function seconds(values: number[]): PrefOption[] {
  return values.map((v: number) => new PrefOption(`${v}`, $r('app.string.aud_seconds_short', v)));
}

const QUALITIES: PrefOption[] = AUDIO_BITRATES.map((b: number) => new PrefOption(`${b}`, `${b / 1000} kbit/s`));
const LEAD_INS: PrefOption[] = seconds(AUDIO_LEAD_INS);
const SKIPS: PrefOption[] = seconds(AUDIO_SKIP_STEPS);
const SPEEDS: PrefOption[] = SPEED_STEPS.map((s: number) => new PrefOption(`${s}`, speedLabel(s)));

/**
 * Settings › Audio, speech and AI › Recording and Playing recordings on HarmonyOS, as on Android
 * and the iPad: the quality, the lead-in when you tap a stroke, the skip step and the speed a
 * recording starts at. Kept on this tablet (AudioPrefs).
 */
@Component
export struct AudioSettingsSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.eink') eink: boolean = false;
  @State rev: number = 0;

  aboutToAppear(): void {
    AudioPrefs.load(getContext(this));
  }

  build() {
    Column() {
      this.groupTitle($r('app.string.aud_settings_recording'))
      Column() {
        this.choice($r('app.string.aud_set_quality'), 'audio.bitrate', QUALITIES)
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)

      this.groupTitle($r('app.string.aud_settings_playback'))
      Column() {
        this.choice($r('app.string.aud_set_lead_in'), 'audio.leadInS', LEAD_INS)
        Divider().color(this.c().outline)
        this.choice($r('app.string.aud_set_skip'), 'audio.skipS', SKIPS)
        Divider().color(this.c().outline)
        this.choice($r('app.string.aud_set_speed'), 'audio.speed', SPEEDS)
        Divider().color(this.c().outline)
        // Flow 5 R11 (Ali 2026-11-27): on by default, with the library's mini player.
        InkSwitchRow({
          title: $r('app.string.aud_keep_playing'),
          isOn: this.rev >= 0 && AudioPrefs.keepPlaying(),
          controlId: 'audioKeepPlaying',
          onToggle: (on: boolean) => {
            AudioPrefs.set('audio.keepPlaying', on ? 1 : 0);
            this.rev++;
          }
        })
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  choice(title: Resource, key: string, options: PrefOption[]) {
    Row({ space: Spacing.s2 }) {
      Text(title)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(this.labelOf(options, this.rev >= 0 ? `${this.currentValue(key)}` : ''))
        .fontSize(TypeSize.body)
        .fontColor(this.c().accent)
      InkIcon({ path: IconPaths.chevronDown, iconSize: 16, color: this.c().onSurfaceMuted })
    }
    .width('100%')
    .constraintSize({ minHeight: this.eink ? Size.hitTargetEink : Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s2, bottom: Spacing.s2 })
    .bindMenu(this.menu(key, options), inkMenu())
    .id(key)
  }

  @Builder
  menu(key: string, options: PrefOption[]) {
    Menu() {
      ForEach(options, (o: PrefOption) => {
        MenuItem({ content: o.label })
          .selected(`${this.currentValue(key)}` === o.id)
          .selectIcon(true)
          .onClick(() => {
            AudioPrefs.set(key, Number(o.id));
            this.rev++;
          })
      }, (o: PrefOption) => o.id)
    }
  }

  @Builder
  groupTitle(title: Resource) {
    // Flow 8: where these settings live.
    SettingsSectionHeader({ title: title, scope: 'device' })
  }

  private currentValue(key: string): number {
    switch (key) {
      case 'audio.bitrate':
        return AudioPrefs.bitrate();
      case 'audio.leadInS':
        return AudioPrefs.leadInS();
      case 'audio.skipS':
        return AudioPrefs.skipMs() / 1000;
      default:
        return AudioPrefs.speed();
    }
  }

  private labelOf(options: PrefOption[], id: string): ResourceStr {
    const found = options.find((o: PrefOption) => o.id === id);
    return found !== undefined ? found.label : id;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
