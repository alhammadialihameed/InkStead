// SPDX-License-Identifier: GPL-3.0-or-later

import { ThemeColors, TypeSize } from '../Tokens';
import { TabsTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';

/** The colors of Tabs (design/elements/tabs.json). Pure, for the tests. */
export class InkTabsLook {
  label: string = '';
  /** The selected tab's label and its indicator, the selection mark. */
  labelSelected: string = '';
  indicator: string = '';

  static of(c: ThemeColors, enabled: boolean): InkTabsLook {
    const look = new InkTabsLook();
    look.label = enabled ? TabsTokens.label(c) : TabsTokens.labelDisabled(c);
    look.labelSelected = enabled ? TabsTokens.labelActive(c) : TabsTokens.labelDisabled(c);
    look.indicator = enabled ? TabsTokens.indicator(c) : TabsTokens.labelDisabled(c);
    return look;
  }
}

/**
 * Tabs (group 1, element 5): two to four views of one thing, under the top bar. HarmonyOS ladder
 * step: native, ArkUI Tabs with SubTabBarStyle in our colors: the indicator, the sideways swipe
 * between views (mirrored in Arabic), press effect and the screen reader's tab role are the
 * system's. `view` builds the view of a tab.
 */
@Component
export struct InkTabs {
  @Prop labels: ResourceStr[] = [];
  @Prop @Watch('follow') selected: number = 0;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  onSelect: (index: number) => void = () => {};
  @BuilderParam view: (index: number) => void = this.emptyView;
  private controller: TabsController = new TabsController();

  @Builder
  emptyView(index: number) {
  }

  build() {
    Tabs({ barPosition: BarPosition.Start, index: this.selected, controller: this.controller }) {
      ForEach(this.labels, (label: ResourceStr, i: number) => {
        TabContent() {
          this.view(i)
        }
        .tabBar(SubTabBarStyle.of(label)
          .labelStyle({
            selectedColor: this.look().labelSelected,
            unselectedColor: this.look().label,
            font: { size: TypeSize.subhead }
          })
          .indicator({ color: this.look().indicator, height: 2 })
          .id(`tab-${i}`))
      }, (label: ResourceStr, i: number) => `${i}`)
    }
    .barBackgroundColor('#00000000')
    .divider(null)
    .scrollable(this.available)
    .animationDuration(InkTheme.duration(this.motionMs(), this.mode()))
    .enabled(this.available)
    .onChange((index: number) => {
      if (index !== this.selected) {
        this.onSelect(index);
      }
    })
  }

  private follow(): void {
    this.controller.changeIndex(this.selected);
  }

  /** The view crossfades in duration-short; the indicator follows the system's slide. */
  private motionMs(): number {
    return 300;
  }

  private mode(): number {
    return InkTheme.modeFor(this.theme, this.appColorMode);
  }

  private look(): InkTabsLook {
    return InkTabsLook.of(InkTheme.colors(this.mode()), this.available);
  }
}
