// SPDX-License-Identifier: GPL-3.0-or-later

import { Breakpoints } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/** One of the fourteen groups of Settings (UI-03, flow 8). */
export class SettingsGroupInfo {
  id: string;
  title: Resource;
  icon: string;

  constructor(id: string, title: Resource, icon: string) {
    this.id = id;
    this.title = title;
    this.icon = icon;
  }
}

/** The groups in the order of the design. */
export function settingsGroups(): SettingsGroupInfo[] {
  return [
    new SettingsGroupInfo('general', $r('app.string.settings_general'), IconPaths.settings),
    new SettingsGroupInfo('appearance', $r('app.string.settings_appearance'), IconPaths.reading),
    new SettingsGroupInfo('pen', $r('app.string.settings_group_pen'), IconPaths.pencil),
    new SettingsGroupInfo('toolbar', $r('app.string.display_toolbar'), IconPaths.listView),
    new SettingsGroupInfo('gestures', $r('app.string.settings_group_gestures'), IconPaths.move),
    new SettingsGroupInfo('markdown', $r('app.string.settings_group_markdown'), IconPaths.text),
    new SettingsGroupInfo('documents', $r('app.string.settings_group_documents'), IconPaths.pages),
    new SettingsGroupInfo('audio', $r('app.string.settings_group_audio'), IconPaths.mic),
    new SettingsGroupInfo('study', $r('app.string.settings_group_study'), IconPaths.study),
    new SettingsGroupInfo('sync', $r('app.string.settings_sync_and_devices'), IconPaths.cloudSync),
    new SettingsGroupInfo('backup', $r('app.string.settings_group_backup'), IconPaths.archive),
    new SettingsGroupInfo('privacy', $r('app.string.settings_privacy'), IconPaths.lock),
    new SettingsGroupInfo('accessibility', $r('app.string.settings_group_accessibility'), IconPaths.expand),
    new SettingsGroupInfo('about', $r('app.string.settings_group_about'), IconPaths.info)
  ];
}

/** The title of a group by its id; General for an unknown id. */
export function settingsGroupTitle(id: string): Resource {
  const found = settingsGroups().find((g: SettingsGroupInfo) => g.id === id);
  return found ? found.title : $r('app.string.settings_general');
}

/** Where a setting lives (UI-03): 'follows' (the synced settings) or 'device' (this tablet only). */
export type SettingScope = '' | 'follows' | 'device';

/** "Follows you" in the accent color, or "This tablet only" in muted text, under a setting's name. */
@Component
export struct ScopeLabel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The phone's words ("This phone"): from the breakpoint; nothing sets an 'inkstead.phone' key. */
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.LG;
  @Prop scope: string = 'device';

  build() {
    Row({ space: 3 }) {
      InkIcon({ path: this.scope === 'follows' ? IconPaths.synced : IconPaths.device, color: this.color(), iconSize: 12 })
      Text(this.scope === 'follows' ? $r('app.string.scope_follows_you') :
        (Breakpoints.isPhone(this.breakpoint) ? $r('app.string.scope_this_phone') : $r('app.string.scope_this_tablet')))
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.color())
    }
    .alignItems(VerticalAlign.Center)
  }

  private color(): string {
    const c: ThemeColors = inkColors(this.colorMode);
    return this.scope === 'follows' ? c.accent : c.onSurfaceMuted;
  }
}

/** A section's header: its name, and where its settings live when they all live in one place. */
@Component
export struct SettingsSectionHeader {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop title: ResourceStr = '';
  @Prop scope: string = '';

  build() {
    Row() {
      Text(this.title)
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.headline)
        .fontColor(inkColors(this.colorMode).onSurfaceMuted)
        .layoutWeight(1)
        .accessibilityLevel('yes')
      if (this.scope.length > 0) {
        ScopeLabel({ scope: this.scope })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Bottom)
    .padding(edges(Spacing.s1, Spacing.s1, Spacing.s6, Spacing.s2))
  }
}
