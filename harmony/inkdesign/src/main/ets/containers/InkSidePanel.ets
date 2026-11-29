// SPDX-License-Identifier: GPL-3.0-or-later

import { SidePanelTokens } from '../ElementTokens';
import { FontWeights, LineHeight, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkToolbarButton } from './InkToolbar';

/** The colors of the Side panel (design/elements/side-panel.json). Pure, for the tests. */
export class InkSidePanelLook {
  pane: string = '';
  edge: string = '';
  title: string = '';
  action: string = '';
  icon: string = '';
  text: string = '';
  meta: string = '';
  current: string = '';
  grabber: string = '';

  static of(c: ThemeColors): InkSidePanelLook {
    const look = new InkSidePanelLook();
    look.pane = SidePanelTokens.pane(c);
    look.edge = SidePanelTokens.edge(c);
    look.title = SidePanelTokens.title(c);
    look.action = SidePanelTokens.action(c);
    look.icon = SidePanelTokens.icon(c);
    look.text = SidePanelTokens.text(c);
    look.meta = SidePanelTokens.meta(c);
    look.current = SidePanelTokens.current(c);
    look.grabber = SidePanelTokens.grabber(c);
    return look;
  }
}

/** The app's Close line icon (24-unit grid). */
const CLOSE_PATH: string = 'M 6 6 L 18 18 M 18 6 L 6 18';

/**
 * Side panel (group 2, element 4), its header: the title, a line under it (how and where a
 * transcript was made), what the screen adds (`actions`: Select, a header action) and Close.
 * HarmonyOS ladder step: native for the panel (SideBarContainer at the end, a sheet on phones); the
 * panel's pane and its edge on the page side take InkSidePanelLook.
 */
@Component
export struct InkSidePanelHeader {
  @Prop title: ResourceStr = '';
  @Prop line: string = '';
  @Prop closeLabel: ResourceStr = $r('app.string.ink_close');
  @Prop theme: string = '';
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;
  @BuilderParam actions: () => void = this.noActions;
  onClose: () => void = () => {};

  @Builder
  noActions() {
  }

  build() {
    Row({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(TypeSize.headline)
          .lineHeight(LineHeight.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.look().title)
          .accessibilityLevel('yes')
        if (this.line.length > 0) {
          Text(this.line)
            .fontSize(TypeSize.footnote)
            .fontColor(this.look().meta)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      this.actions()
      InkToolbarButton({
        icon: CLOSE_PATH,
        label: this.closeLabel,
        theme: this.theme,
        controlId: `${this.controlId}Close`,
        onTap: () => this.onClose()
      })
    }
    .width('100%')
    .id(this.controlId)
  }

  private look(): InkSidePanelLook {
    return InkSidePanelLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
  }
}
