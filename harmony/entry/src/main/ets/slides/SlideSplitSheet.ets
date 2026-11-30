// SPDX-License-Identifier: GPL-3.0-or-later

import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { plural } from '../study/StudyText';
import { slideSplitCount, SlideSplitChoice } from './SlideSplit';
import { InkBanner, InkBannerKind, InkButton, InkButtonVariant, InkChoiceCard } from 'inkdesign';

/**
 * Present on a note without `---` lines (flow 3 `3:md-present-split`, owner-kept row): "How should this note split
 * into slides?", each way with how many slides it makes.
 */
@Component
export struct SlideSplitSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop noteText: string = '';
  onStart: (choice: SlideSplitChoice) => void = () => {
  };
  onCancel: () => void = () => {
  };
  @State chosen: SlideSplitChoice = 'h2';

  build() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        Text($r('app.string.okr3_split_title'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .width('100%')
        Text($r('app.string.okr3_split_line'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
        InkChoiceCard({
          title: $r('app.string.okr3_split_h1'),
          line: this.slides('h1'),
          selected: this.chosen === 'h1',
          controlId: 'slideSplit-h1',
          group: 'slideSplit',
          onChoose: () => {
            this.chosen = 'h1';
          }
        })
        InkChoiceCard({
          title: $r('app.string.okr3_split_h2'),
          line: this.slides('h2'),
          selected: this.chosen === 'h2',
          controlId: 'slideSplit-h2',
          group: 'slideSplit',
          onChoose: () => {
            this.chosen = 'h2';
          }
        })
        InkChoiceCard({
          title: $r('app.string.okr3_split_whole'),
          line: $r('app.string.okr3_split_whole_line'),
          selected: this.chosen === 'whole',
          controlId: 'slideSplit-whole',
          group: 'slideSplit',
          onChoose: () => {
            this.chosen = 'whole';
          }
        })
        InkBanner({
          kind: InkBannerKind.QUIET,
          message: $r('app.string.okr3_split_tip'),
          closable: false,
          announce: false,
          controlId: 'slideSplitTip'
        })
        Row({ space: Spacing.s2 }) {
          Blank()
          InkButton({
            label: $r('app.string.cancel'),
            variant: InkButtonVariant.QUIET,
            controlId: 'slideSplitCancel',
            onTap: () => this.onCancel()
          })
          InkButton({
            label: $r('app.string.okr3_split_start'),
            variant: InkButtonVariant.PRIMARY,
            controlId: 'slideSplitStart',
            onTap: () => this.onStart(this.chosen)
          })
        }
        .width('100%')
      }
      .padding(Spacing.s6)
      .constraintSize({ maxWidth: 560 })
    }
    .width('100%')
    .id('slideSplitSheet')
  }

  private slides(choice: SlideSplitChoice): string {
    return plural(getContext(this), $r('app.plural.okr3_split_slides'), slideSplitCount(this.noteText, choice));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
