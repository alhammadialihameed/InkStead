// SPDX-License-Identifier: GPL-3.0-or-later

import { FingerModifiers, InkLibrary } from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import {
  behaviorLabel,
  defaultFingerModifiers,
  FINGER_GROUPS,
  fingerChoices,
  fingerValue,
  withFingerValue
} from '../editor/InkTools';
import { SettingsSectionHeader } from './SettingsGroups';
import { InkSwitch } from 'inkdesign';

/**
 * Settings → Pen and handwriting → Finger held (PEN-31, flow 12 settings A1): one switch for the
 * feature, then a row per tool with its second behavior; a row's menu lists what that tool can do,
 * Nothing last. The values sync (`gestures.fingerModifier` and one key per tool).
 */
@Component
export struct FingerHeldSection {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State value: FingerModifiers = defaultFingerModifiers();
  private library: InkLibrary | undefined = undefined;

  aboutToAppear(): void {
    try {
      const lib = appLibrary(getContext(this));
      this.library = lib;
      if (typeof lib.fingerModifiers === 'function') {
        this.value = lib.fingerModifiers();
      }
    } catch (e) {
      // The defaults.
    }
  }

  private save(next: FingerModifiers): void {
    this.value = next;
    const lib = this.library;
    try {
      if (lib !== undefined && typeof lib.setFingerModifiers === 'function') {
        lib.setFingerModifiers(next);
      }
    } catch (e) {
      // Kept on screen; the next start reads the stored value again.
    }
  }

  private title(group: string): Resource {
    switch (group) {
      case 'highlighter':
        return $r('app.string.settings_finger_highlighter');
      case 'pen':
        return $r('app.string.settings_finger_pen');
      case 'eraser':
        return $r('app.string.settings_finger_eraser');
      case 'lasso':
        return $r('app.string.settings_finger_lasso');
      default:
        return $r('app.string.settings_finger_shapes');
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }

  @Builder
  choiceMenu(group: string) {
    Menu() {
      ForEach(fingerChoices(group), (b: string) => {
        MenuItem({ content: behaviorLabel(b) })
          .selected(fingerValue(this.value, group) === b)
          .selectIcon(true)
          .onClick(() => this.save(withFingerValue(this.value, group, b)))
      }, (b: string) => b)
    }
  }

  build() {
    Column() {
      SettingsSectionHeader({ title: $r('app.string.settings_finger_held'), scope: 'follows' })
      Column() {
        Row({ space: Spacing.s3 }) {
          Column({ space: 2 }) {
            Text($r('app.string.settings_finger_master'))
              .fontSize(TypeSize.body)
              .fontWeight(FontWeights.callout)
              .fontColor(this.c().onSurface)
            Text($r('app.string.settings_finger_master_hint'))
              .fontSize(TypeSize.footnote)
              .fontColor(this.c().onSurfaceMuted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          InkSwitch({
            isOn: this.value.enabled,
            label: $r('app.string.settings_finger_master'),
            hint: $r('app.string.settings_finger_master_hint'),
            controlId: 'settingsFingerModifiers',
            onToggle: (on: boolean) => {
              const next: FingerModifiers = {
                enabled: on,
                highlighter: this.value.highlighter,
                pen: this.value.pen,
                eraser: this.value.eraser,
                lasso: this.value.lasso,
                shapes: this.value.shapes
              };
              this.save(next);
            }
          })
        }
        .width('100%')
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
        if (this.value.enabled) {
          ForEach(FINGER_GROUPS, (group: string) => {
            Divider().color(this.c().outline)
            Row({ space: Spacing.s3 }) {
              Text(this.title(group))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              Text(behaviorLabel(fingerValue(this.value, group)))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurfaceMuted)
            }
            .width('100%')
            .height(52)
            .padding({ left: Spacing.s4, right: Spacing.s4 })
            .bindMenu(this.choiceMenu(group))
            .id(`settingsFinger_${group}`)
          }, (group: string) => group)
        }
      }
      .width('100%')
      .borderRadius(Radius.l)
      .backgroundColor(this.c().surfaceRaised)
      Text($r('app.string.settings_finger_footer'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding({ left: Spacing.s1, right: Spacing.s1, top: Spacing.s2 })
    }
    .width('100%')
  }
}
