// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { appLibrary } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { NoteSession } from '../markdown/NoteSession';
import { InkButton, InkButtonVariant } from 'inkdesign';
import { AppLockCenter } from './AppLockCenter';

/** How often text that could not be saved is saved again (ms). */
const SAVE_AGAIN_MS = 5000;

/** The quick note as it was typed, which can be ahead of what could be written. */
class LockedDraft {
  session: NoteSession = new NoteSession();
  text: string = '';

  /** False when the text isn't in the note's file; it stays here. */
  save(): boolean {
    this.session.setText(this.text);
    return this.session.text === this.text && this.session.trySave();
  }
}

/** Quick notes whose last save failed: their text stays here until it is saved. */
class UnsavedNotes {
  private static drafts: LockedDraft[] = [];
  private static timer: number = -1;

  static keep(draft: LockedDraft): void {
    UnsavedNotes.drafts.push(draft);
    clearTimeout(UnsavedNotes.timer);
    UnsavedNotes.timer = setTimeout(() => {
      const left = UnsavedNotes.drafts;
      UnsavedNotes.drafts = [];
      left.filter((d: LockedDraft) => !d.save()).forEach((d: LockedDraft) => UnsavedNotes.keep(d));
    }, SAVE_AGAIN_MS);
  }
}

/**
 * The quick note of a capture while locked (UI-26), and only that note: plain text, saved as it is typed. It is not the
 * Markdown editor on purpose. That can search the library, follow links, and open panels and sheets, and everything new
 * in it would come above the lock too. This can't name, find or open anything else. The text menu keeps only Cut, Copy,
 * Paste and Select all: no sharing, search, translation or AI. Nothing can be dragged in or out, and nothing is filled
 * in. Closing it goes back to the lock screen, but not while its text isn't saved.
 */
@Component
export struct LockedNote {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** Counts the times Back was used on it. */
  @Prop @Watch('onLeave') leave: number = 0;
  /** The note that the capture made; another path can't be opened here. */
  path: string = '';
  @State text: string = '';
  @State failed: boolean = false;
  private draft: LockedDraft = new LockedDraft();

  aboutToAppear(): void {
    const context = getContext(this) as common.UIAbilityContext;
    if (this.draft.session.open(appLibrary(context), this.path)) {
      this.draft.text = this.draft.session.text;
      this.text = this.draft.text;
    } else {
      AppLockCenter.showCapture('');
    }
  }

  aboutToDisappear(): void {
    // Also when the app locks again, or unlocks: that takes the note away.
    if (!this.draft.save()) {
      UnsavedNotes.keep(this.draft);
      return;
    }
    this.draft.session.close();
  }

  build() {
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
        Text($r('app.string.toast_failed'))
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
          this.draft.text = value;
          this.draft.session.setText(value);
        })
        .id('lockedNoteText')
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.s4)
    .backgroundColor(this.c().surface)
    .hitTestBehavior(HitTestMode.Block)
    .id('appLockCapture')
  }

  /** Done and Back: to the lock screen once the text is saved; the note stays while it can't be. */
  private done(): void {
    this.failed = !this.draft.save();
    if (!this.failed) {
      AppLockCenter.showCapture('');
    }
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
