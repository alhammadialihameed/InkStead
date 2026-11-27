// SPDX-License-Identifier: GPL-3.0-or-later

import { InkButton, InkButtonVariant, InkChoiceCard, InkSwitchRow } from 'inkdesign';
import { edges } from '../common/Format';
import { inkMenu } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Spacing, ThemeColors, TypeSize, FontWeights } from '../design/Tokens';
import { MdEditorMode, SIMPLE_TEXT_STYLES, SimpleTextStyle } from './EditorMode';

// The Simple editor of #184 (flow 3 screens md-simple, md-simple-aa, md-simple-link,
// md-simple-more and md-mode): the bar of worded buttons and the "How do you want to write?"
// sheet, shown in a half-modal bindSheet (HDS).

function styleWords(style: SimpleTextStyle): Resource {
  switch (style) {
    case 'title':
      return $r('app.string.md_style_title');
    case 'heading':
      return $r('app.string.md_style_heading');
    case 'subheading':
      return $r('app.string.md_style_subheading');
    case 'quote':
      return $r('app.string.md_style_quote');
    default:
      return $r('app.string.md_style_body');
  }
}

/**
 * The bar of the Simple editor: Aa, Bold, List, Checklist, Link, Photo and Handwriting, above the
 * keyboard like the full bar. When narrow, Photo and Handwriting go under More; the row scrolls at
 * the largest text sizes.
 */
@Component
export struct SimpleBar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The caret line's style, checked in the Aa menu. */
  @Prop current: SimpleTextStyle = 'body';
  @Prop narrow: boolean = false;
  @Prop canHandwrite: boolean = false;
  /** 'bold', 'list', 'checklist', 'link', 'photo' or 'handwriting'. */
  onAction: (id: string) => void = () => {
  };
  onStyle: (style: SimpleTextStyle) => void = () => {
  };
  @State stylesShown: boolean = false;
  @State moreShown: boolean = false;

  build() {
    Row() {
      Scroll() {
        Row() {
          Row() {
            InkButton({
              label: 'Aa',
              variant: InkButtonVariant.QUIET,
              onTap: () => {
                this.stylesShown = true;
              }
            })
          }
          .accessibilityText($r('app.string.md_simple_text_styles'))
          .bindMenu(this.stylesShown, this.stylesMenu(), inkMenu({
            onDisappear: () => {
              this.stylesShown = false;
            }
          }))
          .id('simpleTextStyles')
          this.word($r('app.string.md_simple_bold'), 'bold')
          this.word($r('app.string.md_simple_list'), 'list')
          this.word($r('app.string.md_simple_checklist'), 'checklist')
          this.word($r('app.string.md_simple_link'), 'link')
          if (this.narrow) {
            Row() {
              InkButton({
                label: $r('app.string.md_simple_more'),
                variant: InkButtonVariant.QUIET,
                onTap: () => {
                  this.moreShown = true;
                }
              })
            }
            .bindMenu(this.moreShown, this.moreMenu(), inkMenu({
              onDisappear: () => {
                this.moreShown = false;
              }
            }))
            .id('simpleMore')
          } else {
            this.word($r('app.string.md_simple_photo'), 'photo')
            if (this.canHandwrite) {
              this.word($r('app.string.md_simple_handwriting'), 'handwriting')
            }
          }
        }
        .padding(edges(Spacing.s1, Spacing.s1, 4, 4))
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .constraintSize({ maxWidth: '100%' })
      .borderRadius(18)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline, radius: 18 })
      .accessibilityText($r('app.string.md_simple_formatting'))
      .id('simpleBar')
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding(edges(Spacing.s3, Spacing.s3, Spacing.s2, Spacing.s2))
  }

  @Builder
  word(label: Resource, id: string) {
    InkButton({
      label: label,
      variant: InkButtonVariant.QUIET,
      controlId: `simple-${id}`,
      onTap: () => this.onAction(id)
    })
  }

  @Builder
  stylesMenu() {
    Menu() {
      ForEach(SIMPLE_TEXT_STYLES, (style: SimpleTextStyle) => {
        MenuItem({ content: styleWords(style) })
          .selected(style === this.current)
          .selectIcon(true)
          .onClick(() => this.onStyle(style))
          .id(`style-${style}`)
      }, (style: SimpleTextStyle) => style)
    }
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.md_simple_photo') })
        .onClick(() => this.onAction('photo'))
        .id('simple-photo')
      if (this.canHandwrite) {
        MenuItem({ content: $r('app.string.md_simple_handwriting') })
          .onClick(() => this.onAction('handwriting'))
          .id('simple-handwriting')
      }
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * "How do you want to write?": Simple or Advanced, for this note or, with "Use for every note",
 * for every note on this device. Done applies the choice; swiping the sheet away keeps the editor.
 */
@Component
export struct EditorModeSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop current: MdEditorMode = 'simple';
  onChoose: (mode: MdEditorMode, forEveryNote: boolean) => void = () => {
  };
  onCancel: () => void = () => {
  };
  @State chosen: MdEditorMode = 'simple';
  @State forEveryNote: boolean = false;

  aboutToAppear(): void {
    this.chosen = this.current;
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        Text($r('app.string.md_mode_title'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .width('100%')
        InkChoiceCard({
          title: $r('app.string.md_mode_simple'),
          line: $r('app.string.md_mode_simple_detail'),
          badge: $r('app.string.md_mode_default'),
          selected: this.chosen === 'simple',
          controlId: 'editorModeSimple',
          group: 'editorMode',
          onChoose: () => {
            this.chosen = 'simple';
          }
        })
        InkChoiceCard({
          title: $r('app.string.md_mode_advanced'),
          line: $r('app.string.md_mode_advanced_detail'),
          selected: this.chosen === 'advanced',
          controlId: 'editorModeAdvanced',
          group: 'editorMode',
          onChoose: () => {
            this.chosen = 'advanced';
          }
        })
        InkSwitchRow({
          title: $r('app.string.md_mode_every_note'),
          hint: this.forEveryNote ? $r('app.string.md_mode_every_note_on') : $r('app.string.md_mode_every_note_off'),
          isOn: this.forEveryNote,
          controlId: 'editorModeEveryNote',
          onToggle: (on: boolean) => {
            this.forEveryNote = on;
          }
        })
        Text($r('app.string.md_mode_same_file'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
        Row({ space: Spacing.s2 }) {
          Blank()
          InkButton({
            label: $r('app.string.md_mode_cancel'),
            variant: InkButtonVariant.QUIET,
            controlId: 'editorModeCancel',
            onTap: () => this.onCancel()
          })
          InkButton({
            label: $r('app.string.md_mode_done'),
            variant: InkButtonVariant.PRIMARY,
            controlId: 'editorModeDone',
            onTap: () => this.onChoose(this.chosen, this.forEveryNote)
          })
        }
        .width('100%')
      }
      .padding(Spacing.s6)
      .constraintSize({ maxWidth: 560 })
    }
    .width('100%')
    .id('editorModeSheet')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
