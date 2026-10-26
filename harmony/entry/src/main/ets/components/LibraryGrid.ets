// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { NotebookSummary } from 'libinkstead_ohos.so';
import { appLibrary } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/**
 * The "All notes" grid: one tile per notebook in the library, plus "New notebook". When the
 * library is empty a first notebook is created, so there is always something to open.
 */
@Component
export struct LibraryGrid {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop columns: number = 2;
  @State notebooks: NotebookSummary[] = [];
  onOpenNotebook: (id: string) => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
    if (this.notebooks.length === 0) {
      this.create();
    }
  }

  build() {
    Grid() {
      ForEach(this.notebooks, (n: NotebookSummary) => {
        GridItem() {
          this.notebookTile(n)
        }
      }, (n: NotebookSummary) => `${n.id}-${n.modifiedMs}`)
      GridItem() {
        this.newTile()
      }
    }
    .columnsTemplate(this.template())
    .columnsGap(Spacing.s4)
    .rowsGap(Spacing.s6)
    .padding(Spacing.s4)
    .width('100%')
    .layoutWeight(1)
    .id('libraryGrid')
  }

  @Builder
  notebookTile(n: NotebookSummary) {
    Column() {
      Stack() {
        InkIcon({ path: n.kind === 'markdown' ? IconPaths.note : IconPaths.notebook, color: this.c().outlineStrong })
      }
      .width('100%')
      .aspectRatio(0.75)
      .borderRadius(Radius.m)
      .border({ width: 1, color: this.c().outline })
      .backgroundColor(this.c().surfaceRaised)

      Text(n.title.length > 0 ? n.title : this.untitled())
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: Spacing.s2 })
      Text(new Date(n.modifiedMs).toLocaleDateString())
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
    }
    .alignItems(HorizontalAlign.Start)
    .enabled(n.kind === 'ink')
    .onClick(() => this.onOpenNotebook(n.id))
    .id(`notebook-${n.id}`)
  }

  @Builder
  newTile() {
    Column() {
      Stack() {
        InkIcon({ path: IconPaths.plus, color: this.c().accent })
      }
      .width('100%')
      .aspectRatio(0.75)
      .borderRadius(Radius.m)
      .border({ width: 1, color: this.c().outline, style: BorderStyle.Dashed })

      Text($r('app.string.new_notebook'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().accent)
        .margin({ top: Spacing.s2 })
    }
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      const id = this.create();
      if (id.length > 0) {
        this.onOpenNotebook(id);
      }
    })
    .id('newNotebook')
  }

  private reload(): void {
    try {
      this.notebooks = appLibrary(getContext(this)).listNotebooks();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'listNotebooks failed: %{public}s', JSON.stringify(e));
      this.notebooks = [];
    }
  }

  /** Creates a notebook and returns its id, or '' when the core refused. */
  private create(): string {
    try {
      const created = appLibrary(getContext(this)).createNotebook(this.untitled());
      this.reload();
      return created.id;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'createNotebook failed: %{public}s', JSON.stringify(e));
      return '';
    }
  }

  private untitled(): string {
    try {
      return getContext(this).resourceManager.getStringSync($r('app.string.untitled_notebook').id);
    } catch (e) {
      return 'Notebook';
    }
  }

  private template(): string {
    const parts: string[] = [];
    for (let i = 0; i < this.columns; i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Stand-in for every place that has no screen yet. */
@Component
export struct PlaceholderView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;

  build() {
    Column() {
      Text($r('app.string.placeholder_empty'))
        .fontSize(TypeSize.body)
        .fontColor(inkColors(this.colorMode).onSurfaceMuted)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }
}
