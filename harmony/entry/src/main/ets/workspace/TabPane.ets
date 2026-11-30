// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { LibraryApi } from '../core/LibraryApi';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { isDocPath } from '../document/DocModel';
import { DocumentView } from '../document/DocumentView';
import { NotebookEditor } from '../editor/NotebookEditor';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { EncryptionCenter } from '../encryption/EncryptionCenter';
import { PrivateGate } from '../encryption/PrivateGate';
import { KnowledgeItemView, knowledgeKindOf } from '../knowledge/KnowledgeItemView';
import { MarkdownEditor } from '../markdown/MarkdownEditor';
import { InkButton, InkButtonVariant } from 'inkdesign';

/**
 * One tab's item in a pane or the floating window: the notebook editor, the Markdown editor, the
 * PDF or EPUB reader, or the view of a .base, todo.txt or calendar.txt. The workspace makes a new
 * pane for every item it shows (keyed by path), so the props are only read when it appears.
 */
@Component
export struct TabPane {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop path: string = '';
  /** The notebook page id or the PDF page (as text) to start on; '' for the saved place. */
  @Prop page: string = '';
  /** The line of a note to start at (from search); -1 for the saved place. */
  @Prop line: number = -1;
  /** The pane's own breakpoint (split view, floating window); '' to follow the window. */
  @Prop paneBreakpoint: string = '';
  /** The editor's close or back button: its tab closes. */
  onClose: () => void = () => {
  };
  /** A link to another item (with a notebook page id when it has one). */
  onOpenPath: (path: string, pageId: string, line: number) => void = () => {
  };
  onOpenTag: (tag: string) => void = () => {
  };
  /** Study now from a notebook's Make cards from this note: the library's Study place. */
  onOpenStudy: () => void = () => {
  };
  /** The note was renamed or moved: its tab follows. */
  onRenamed: (path: string) => void = () => {
  };
  @State private item: LibraryItem | undefined = undefined;
  @State private locked: boolean = false;

  aboutToAppear(): void {
    this.item = LibraryApi.of(getContext(this)).find(this.path);
    this.locked = this.item !== undefined && (EncryptionCenter.needsUnlock(this.item) ||
      (this.item.locked === true && AppLockCenter.access(this.path) !== 'open'));
  }

  build() {
    Stack() {
      if (this.item === undefined) {
        this.message($r('app.string.tabs_missing'), false)
      } else if (this.locked) {
        this.message($r('app.string.tabs_locked'), true)
      } else if (knowledgeKindOf(this.path).length > 0) {
        KnowledgeItemView({
          path: this.path,
          onClose: () => this.onClose(),
          onOpenNote: (path: string) => this.onOpenPath(path, '', -1)
        })
      } else if (this.item.kind === 'notebook' && this.item.locked === true) {
        PrivateGate({ warning: $r('app.string.private_notebook'), onBack: () => this.onClose() }) {
          this.notebook()
        }
      } else if (this.item.kind === 'notebook') {
        this.notebook()
      } else if (this.item.kind === 'note') {
        MarkdownEditor({
          notePath: this.path,
          initialLine: this.line,
          paneBreakpoint: this.paneBreakpoint,
          onClose: () => this.onClose(),
          onOpenNote: (path: string, line: number) => this.onOpenPath(path, '', line),
          onOpenTag: (tag: string) => this.onOpenTag(tag),
          onOpenStudy: () => this.onOpenStudy(),
          onRenamed: (path: string) => this.onRenamed(path)
        })
      } else if (isDocPath(this.path)) {
        DocumentView({
          docPath: this.path,
          initialPage: this.page.length > 0 && Number.isFinite(Number(this.page)) ? Number(this.page) : -1,
          paneBreakpoint: this.paneBreakpoint,
          onClose: () => this.onClose(),
          onOpenNote: (path: string) => this.onOpenPath(path, '', -1),
          onOpenStudy: () => this.onOpenStudy()
        })
      } else {
        this.message($r('app.string.cannot_open_file'), false)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  @Builder
  notebook() {
    NotebookEditor({
      notebookId: this.item?.notebookId ?? '',
      notebookPath: this.path,
      initialPageId: this.page,
      paneBreakpoint: this.paneBreakpoint,
      onClose: () => this.onClose(),
      onOpenStudy: () => this.onOpenStudy(),
      onOpenPath: (path: string, pageId: string) => this.onOpenPath(path, pageId, -1)
    })
  }

  @Builder
  message(text: Resource, unlock: boolean) {
    Column({ space: Spacing.s4 }) {
      if (unlock) {
        // M9: a lock in a circle, the shield for a locked notebook, as on iPad.
        Column() {
          InkIcon({
            path: this.item?.locked === true ? IconPaths.lockShield : IconPaths.lock,
            iconSize: 28,
            color: this.c().accent
          })
        }
        .width(72)
        .height(72)
        .borderRadius(36)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.c().accentContainer)
        .accessibilityLevel('no')
      }
      Text(text)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurfaceMuted)
        .textAlign(TextAlign.Center)
      if (unlock) {
        InkButton({
          label: $r('app.string.tabs_unlock'),
          variant: InkButtonVariant.PRIMARY,
          controlId: 'tabUnlock',
          onTap: () => {
            const item = this.item;
            // M9: a locked notebook asks for the face, finger or PIN (or the password while locked).
            if (item !== undefined && item.locked === true) {
              const reason = getContext(this).resourceManager.getStringSync($r('app.string.applock_check_open').id);
              if (AppLockCenter.openLocked(item, reason, () => {
                this.locked = false;
              })) {
                this.locked = false;
              }
              return;
            }
            EncryptionCenter.ask('unlock', 'encrypt', () => {
              this.locked = false;
            });
          }
        })
      }
      InkButton({
        label: $r('app.string.tabs_close'),
        variant: InkButtonVariant.QUIET,
        onTap: () => this.onClose()
      })
    }
    .width('100%')
    .height('100%')
    .padding(Spacing.s6)
    .justifyContent(FlexAlign.Center)
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
