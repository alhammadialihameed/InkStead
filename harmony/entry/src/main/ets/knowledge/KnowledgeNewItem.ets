// SPDX-License-Identifier: GPL-3.0-or-later

import { inkToast } from '../design/SheetStyle';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem } from 'libinkstead_ohos.so';
import { bumpLibrary } from '../common/Breakpoints';
import { NamePrompt } from '../components/Overlays';
import { errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { newBaseYaml } from './BasesLogic';
import { Knowledge } from './KnowledgeCore';
import { TemplatePicker } from './TemplatePicker';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkSelection, InkTextField } from 'inkdesign';

/**
 * The library's M6 "+" entries: New checklist (LRN-01), New note from template (MD-11) and New
 * database view (MD-19 step 4: a .base over this folder or the whole library, as a table or a
 * board). Shown over the library; calls onDone with the item to open.
 */
@Component
export struct KnowledgeNewItem {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** 'checklist', 'template' or 'base'. */
  @Prop action: string = '';
  @Prop parent: string = '';
  onDone: (item: LibraryItem) => void = () => {
  };
  onCancel: () => void = () => {
  };

  @State baseName: string = '';
  @State scope: string = 'folder';
  @State baseKind: string = 'table';

  build() {
    Stack() {
      if (this.action === 'checklist') {
        NamePrompt({
          heading: $r('app.string.kn_new_checklist'),
          initial: '',
          confirmLabel: $r('app.string.kn_create'),
          onDone: (name: string) => this.newChecklist(name),
          onCancel: () => this.onCancel()
        })
      } else {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.c().scrim)
          .onClick(() => this.onCancel())
        Column({ space: Spacing.s3 }) {
          if (this.action === 'template') {
            // Flow 3: the gallery draws its own "New note" header.
            TemplatePicker({
              mode: 'create',
              parent: this.parent,
              onCreated: (item: LibraryItem) => this.onDone(item),
              onCancel: () => this.onCancel()
            })
              .layoutWeight(1)
          } else {
            this.baseForm()
          }
        }
        .width('90%')
        .constraintSize({ maxWidth: this.action === 'template' ? 920 : 520, maxHeight: '86%' })
        .height(this.action === 'template' ? '86%' : undefined)
        .padding(Spacing.s4)
        .borderRadius(Radius.xl)
        .backgroundColor(this.c().surfaceRaised)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  baseForm() {
    Text($r('app.string.kn_new_base'))
      .fontSize(TypeSize.headline)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurface)
      .width('100%')
    InkTextField({
      value: this.baseName,
      placeholder: $r('app.string.kn_base_name'),
      focusFirst: true,
      editMenu: aiTextMenu(),
      onValue: (v: string) => {
        this.baseName = v;
      }
    })
    Text($r('app.string.kn_base_scope'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
    Row({ space: Spacing.s2 }) {
      this.choice($r('app.string.kn_scope_folder'), this.scope === 'folder', () => {
        this.scope = 'folder';
      })
      this.choice($r('app.string.kn_scope_all'), this.scope === 'all', () => {
        this.scope = 'all';
      })
    }
    .width('100%')
    Text($r('app.string.kn_base_layout'))
      .fontSize(TypeSize.footnote)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
    Row({ space: Spacing.s2 }) {
      this.choice($r('app.string.kn_layout_table'), this.baseKind === 'table', () => {
        this.baseKind = 'table';
      })
      this.choice($r('app.string.kn_layout_board'), this.baseKind === 'kanban', () => {
        this.baseKind = 'kanban';
      })
    }
    .width('100%')
    Row({ space: Spacing.s2 }) {
      Blank()
      InkButton({
        label: $r('app.string.cancel'),
        variant: InkButtonVariant.QUIET,
        onTap: () => this.onCancel()
      })
      InkButton({
        label: $r('app.string.kn_create'),
        variant: InkButtonVariant.PRIMARY,
        available: this.baseName.trim().length > 0,
        onTap: () => this.newBase()
      })
    }
    .width('100%')
  }

  @Builder
  choice(label: Resource, on: boolean, action: () => void) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(on ? this.c().onAccentContainer : this.c().onSurface)
      .backgroundColor(on ? this.c().accentContainer : this.c().surface)
      .border(InkSelection.controlEdge(this.c(), on))
      .borderRadius(Radius.full)
      .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
      .onClick(action)
      .responseRegion([{ x: 0, y: -6, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
  }

  private newChecklist(name: string): void {
    try {
      const item = Knowledge.of(getContext(this)).newChecklist(this.parent, name.trim());
      bumpLibrary();
      this.onDone(item);
    } catch (e) {
      this.fail(e);
    }
  }

  private newBase(): void {
    const scope = this.scope === 'folder' && this.parent.length > 0 ? `folder:${this.parent}` : 'all';
    try {
      const k = Knowledge.of(getContext(this));
      const item = k.newBase(this.parent, this.baseName.trim(), scope);
      if (this.baseKind === 'kanban') {
        // newBase writes a table; a board starts from the board YAML instead.
        const note = k.openText(item.path);
        note.setText(newBaseYaml(scope, 'kanban'));
        note.save();
      }
      bumpLibrary();
      this.onDone(item);
    } catch (e) {
      this.fail(e);
    }
  }

  private fail(e: Object): void {
    hilog.error(0x0000, 'Inkstead', 'create failed: %{public}s', errorText(e));
    try {
      inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    } catch (err) {
      // Nothing more to do.
    }
    this.onCancel();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
