// SPDX-License-Identifier: GPL-3.0-or-later

import { InkButton, InkButtonVariant } from 'inkdesign';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { copyText } from '../sync/SyncPanels';
import { AppLockCenter } from './AppLockCenter';

/**
 * After the unlock: the quick notes over the lock whose text couldn't be saved (UI-26). Their text is only in memory,
 * so the person can read and copy it here, and save it again. It closes by itself once everything is saved.
 */
@Component
export struct UnsavedNotesSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.unsavedQuickNotes') @Watch('reload') unsavedNotes: number = 0;
  @State texts: string[] = [];
  @State failed: boolean = false;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.texts = AppLockCenter.unsavedQuickNotes();
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s4 }) {
        Text($r('app.string.quicknote_unsaved_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
        Text($r('app.string.quicknote_unsaved_text'))
          .fontSize(TypeSize.callout)
          .fontColor(this.c().onSurfaceMuted)
        if (this.failed) {
          Text($r('app.string.toast_failed'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().danger)
        }
        InkButton({
          label: $r('app.string.quicknote_save_again'),
          variant: InkButtonVariant.PRIMARY,
          fill: true,
          controlId: 'unsavedNotesSave',
          onTap: () => {
            this.failed = !AppLockCenter.saveQuickNotes();
          }
        })
          .width('100%')
        ForEach(this.texts, (text: string, i: number) => {
          Column({ space: Spacing.s3 }) {
            Text(text)
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
              .id(`unsavedNoteText-${i}`)
            InkButton({
              label: $r('app.string.enc_copy'),
              variant: InkButtonVariant.SECONDARY,
              controlId: `unsavedNoteCopy-${i}`,
              onTap: () => copyText(text, $r('app.string.quicknote_copied'))
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(Spacing.s4)
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceSunken)
        }, (text: string, i: number) => `${i}-${text}`)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s6)
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .id('unsavedNotes')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
