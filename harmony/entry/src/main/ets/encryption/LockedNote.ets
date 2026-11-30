// SPDX-License-Identifier: GPL-3.0-or-later

import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkButton, InkButtonVariant } from 'inkdesign';
import { AppLockCenter } from './AppLockCenter';
import { QuickNote, QuickNoteDone } from './QuickNote';

/** How long after the last change the note is saved. */
const SAVE_DELAY_MS = 800;

/**
 * The quick note of a capture while locked (UI-26), and only that note: plain text, saved as it is typed. It is not the
 * Markdown editor on purpose. That can search the library, follow links, and open panels and sheets, and everything new
 * in it would come above the lock too. This can't name, find or open anything else. The text menu keeps only Cut, Copy,
 * Paste and Select all: no sharing, search, translation or AI. Nothing can be dragged in or out, and nothing is filled
 * in. Closing it goes back to the lock screen. When its text can't be saved, it says so first (QuickNoteDone).
 */
@Component
export struct LockedNote {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** Counts the times Back was used on it. */
  @Prop @Watch('onLeave') leave: number = 0;
  /** The app goes to the background. */
  @StorageProp('inkstead.backgroundAt') @Watch('save') backgroundAt: number = 0;
  @State text: string = '';
  @State shows: boolean = false;
  @State failed: boolean = false;
  /** The capture's note; nothing here can open another one. */
  private note: QuickNote | undefined = undefined;
  private closing: QuickNoteDone = new QuickNoteDone();
  private timer: number = -1;

  aboutToAppear(): void {
    const note = AppLockCenter.quickNote();
    if (note === undefined || !note.mayShow()) {
      // Not certain that it is still that note: the lock screen shows instead, once this was built.
      setTimeout(() => {
        if (AppLockCenter.quickNote() === note) {
          AppLockCenter.showQuickNote(undefined);
        }
      }, 0);
      return;
    }
    this.note = note;
    this.text = note.text;
    this.shows = true;
  }

  aboutToDisappear(): void {
    // Also when the app locks again, or unlocks: that takes the note away, and AppLockCenter keeps what isn't saved.
    this.save();
  }

  build() {
    Column() {
      if (this.shows) {
        this.content()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .hitTestBehavior(HitTestMode.Block)
    .id('appLockCapture')
  }

  @Builder
  content() {
    Column({ space: Spacing.s3 }) {
      Row() {
        InkButton({
          label: $r('app.string.done'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'lockedNoteDone',
          onTap: () => this.done()
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.End)

      if (this.failed) {
        Text($r('app.string.quicknote_not_saved'))
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().danger)
          .width('100%')
      }
      TextArea({ text: this.text, placeholder: $r('app.string.note_placeholder') }) // ink-native: the quick note's own page over the lock, with a limited text menu
        .width('100%')
        .layoutWeight(1)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .backgroundColor(this.c().surface)
        .defaultFocus(true)
        .draggable(false)
        .allowDrop(null)
        .enableAutoFill(false)
        .copyOption(CopyOptions.LocalDevice)
        .editMenuOptions({
          onCreateMenu: (items: Array<TextMenuItem>) => items.filter((i: TextMenuItem) =>
            i.id.equals(TextMenuItemId.CUT) || i.id.equals(TextMenuItemId.COPY) ||
            i.id.equals(TextMenuItemId.PASTE) || i.id.equals(TextMenuItemId.SELECT_ALL)),
          onMenuItemClick: () => false
        })
        .onChange((value: string) => {
          this.text = value;
          if (this.note !== undefined) {
            this.note.text = value;
          }
          this.closing.changed();
          clearTimeout(this.timer);
          this.timer = setTimeout(() => this.save(), SAVE_DELAY_MS);
        })
        .id('lockedNoteText')
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.s4)
  }

  save(): void {
    clearTimeout(this.timer);
    const note = this.note;
    if (note === undefined || note.isSaved()) {
      this.failed = false;
      return;
    }
    this.failed = !note.save();
    if (!this.failed) {
      this.closing.changed();
    }
  }

  /** Done and Back: to the lock screen, once the text is saved or the person knows that it isn't. */
  private done(): void {
    clearTimeout(this.timer);
    if (this.note === undefined || this.closing.done(this.note)) {
      AppLockCenter.showQuickNote(undefined);
      return;
    }
    this.failed = true;
  }

  /** LockPage's Back. */
  onLeave(): void {
    if (this.leave > 0) {
      this.done();
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
