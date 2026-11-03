// SPDX-License-Identifier: GPL-3.0-or-later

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
            Text($r('app.string.kn_new_from_template'))
              .fontSize(TypeSize.headline)
              .fontWeight(FontWeights.headline)
              .fontColor(this.c().onSurface)
              .width('100%')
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
        .constraintSize({ maxWidth: 520, maxHeight: '80%' })
        .height(this.action === 'template' ? '70%' : undefined)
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
    TextInput({ text: this.baseName, placeholder: $r('app.string.kn_base_name') })
      .height(Size.hitTarget + 4)
      .backgroundColor(this.c().surfaceSunken)
      .borderRadius(Radius.m)
      .defaultFocus(true)
      .onChange((v: string) => {
        this.baseName = v;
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
      Button($r('app.string.cancel'))
        .fontColor(this.c().accent)
        .backgroundColor(Color.Transparent)
        .height(Size.hitTarget)
        .onClick(() => this.onCancel())
      Button($r('app.string.kn_create'))
        .fontColor(this.c().onAccent)
        .backgroundColor(this.c().accent)
        .height(Size.hitTarget)
        .enabled(this.baseName.trim().length > 0)
        .onClick(() => this.newBase())
    }
    .width('100%')
  }

  @Builder
  choice(label: Resource, on: boolean, action: () => void) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(on ? this.c().onAccentContainer : this.c().onSurface)
      .backgroundColor(on ? this.c().accentContainer : this.c().surface)
      .border({ width: 1, color: on ? this.c().accent : this.c().outline })
      .borderRadius(Radius.full)
      .padding({ left: Spacing.s3, right: Spacing.s3, top: Spacing.s2, bottom: Spacing.s2 })
      .onClick(action)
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
      promptAction.showToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    } catch (err) {
      // Nothing more to do.
    }
    this.onCancel();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
