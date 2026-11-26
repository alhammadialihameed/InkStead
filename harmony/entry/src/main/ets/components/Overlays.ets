// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, LineHeight, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';
import { ItemGlyph } from '../looks/LooksViews';
import { InkMotion } from '../design/Motion';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkEmptyState, InkTextField } from 'inkdesign';
import { ReadingFont } from '../design/ReadingFont';

// Small pieces shared by the library screens: the name prompt, the folder picker, the undo bar,
// empty states and the placeholder for places without a screen yet. Prompts are drawn as
// overlays inside the screen, over a scrim.

/** The HDS dialog shape (PLATFORM-harmony §3): centred, at most 400 vp wide, corners of 32 vp. */
const HDS_DIALOG_RADIUS = 32;
const HDS_DIALOG_WIDTH = 400;

/**
 * Asks for a name (new folder, rename). The text is selected so typing replaces it. In the HDS dialog shape: the title
 * centred, Cancel and the action as two equal buttons side by side.
 */
@Component
export struct NamePrompt {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop heading: ResourceStr = '';
  /** A short explanation under the heading; none when empty. */
  @Prop message: ResourceStr = '';
  @Prop initial: string = '';
  @Prop confirmLabel: ResourceStr = '';
  @State value: string = '';
  onDone: (name: string) => void = () => {
  };
  onCancel: () => void = () => {
  };
  private inputController: TextInputController = new TextInputController();

  aboutToAppear(): void {
    this.value = this.initial;
  }

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.onCancel())

      Column({ space: Spacing.s4 }) {
        Text(this.heading)
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .textAlign(TextAlign.Center)
          .width('100%')
        if (typeof this.message !== 'string' || this.message.length > 0) {
          Text(this.message)
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .textAlign(TextAlign.Center)
            .width('100%')
        }
        InkTextField({
          value: this.value,
          focusFirst: true,
          selectAll: true,
          controlId: 'namePromptInput',
          editMenu: aiTextMenu(),
          onValue: (v: string) => {
            this.value = v;
          },
          onDone: () => this.submit()
        })
        Row({ space: Spacing.s2 }) {
          Column() {
            InkButton({
              label: $r('app.string.cancel'),
              variant: InkButtonVariant.QUIET,
              fill: true,
              controlId: 'namePromptCancel',
              onTap: () => this.onCancel()
            })
          }
          .layoutWeight(1)
          Column() {
            InkButton({
              label: this.confirmLabel,
              variant: InkButtonVariant.PRIMARY,
              available: this.value.trim().length > 0,
              fill: true,
              controlId: 'namePromptDone',
              onTap: () => this.submit()
            })
          }
          .layoutWeight(1)
        }
        .width('100%')
      }
      .width('90%')
      .constraintSize({ maxWidth: HDS_DIALOG_WIDTH })
      .padding(Spacing.s6)
      .borderRadius(HDS_DIALOG_RADIUS)
      .border({ width: 1, color: this.c().outline })
      .backgroundColor(this.c().surfaceRaised)
    }
    .width('100%')
    .height('100%')
  }

  private submit(): void {
    const name = this.value.trim();
    if (name.length > 0) {
      this.onDone(name);
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** "Move to...": every folder of the library, indented by depth, with the root on top. */
@Component
export struct FolderPicker {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop folders: LibraryItem[] = [];
  /** The item being moved; it and its subfolders cannot be chosen. */
  @Prop movingPath: string = '';
  @Prop currentParent: string = '';
  onPick: (path: string) => void = () => {
  };
  onCancel: () => void = () => {
  };

  build() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.onCancel())

      Column() {
        Text($r('app.string.move_to'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .width('100%')
          .padding(Spacing.s4)
        Divider().color(this.c().outline)
        List() {
          ListItem() {
            this.row('', $r('app.string.library_root'), 0, undefined)
          }
          ForEach(this.folders, (f: LibraryItem) => {
            ListItem() {
              this.row(f.path, f.name, f.path.split('/').length, f)
            }
          }, (f: LibraryItem) => `${f.path}|${f.color ?? ''}|${f.symbol ?? ''}`)
        }
        .layoutWeight(1)
        .width('100%')
        Divider().color(this.c().outline)
        Row() {
          Blank()
          InkButton({
            label: $r('app.string.cancel'),
            variant: InkButtonVariant.QUIET,
            onTap: () => this.onCancel()
          })
        }
        .width('100%')
        .padding(Spacing.s2)
      }
      .width('90%')
      .height('70%')
      .constraintSize({ maxWidth: 480 })
      .borderRadius(Radius.xl)
      .backgroundColor(this.c().surfaceRaised)
      .clip(true)
      .id('folderPicker')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  row(path: string, label: ResourceStr, depth: number, folder: LibraryItem | undefined) {
    Row({ space: Spacing.s3 }) {
      if (folder !== undefined && this.allowed(path)) {
        // M9: the folder's symbol and color.
        ItemGlyph({ item: folder, fallback: this.c().onSurface })
      } else {
        InkIcon({ path: IconPaths.folder, color: this.allowed(path) ? this.c().onSurface : this.c().outlineStrong })
      }
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.allowed(path) ? this.c().onSurface : this.c().outlineStrong)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height(Size.hitTarget + 4)
    .padding(edges(Spacing.s4 + depth * Spacing.s4, Spacing.s4, 0, 0))
    .enabled(this.allowed(path))
    .onClick(() => this.onPick(path))
    .id(`moveTo-${path}`)
  }

  private allowed(path: string): boolean {
    if (path === this.currentParent) {
      return false;
    }
    return !(this.movingPath.length > 0 && (path === this.movingPath || path.startsWith(this.movingPath + '/')));
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** The toast with an action (design/app-frame.md): dark, bottom centre, one at a time. */
@Component
export struct UndoBar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop message: ResourceStr = '';
  @Prop actionLabel: ResourceStr = '';
  onAction: () => void = () => {
  };

  build() {
    Row({ space: Spacing.s4 }) {
      Text(this.message)
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().surface)
        .maxLines(2)
        .layoutWeight(1)
      InkButton({
        label: this.actionLabel,
        variant: InkButtonVariant.QUIET,
        controlId: 'undoBarAction',
        onTap: () => this.onAction()
      })
    }
    .constraintSize({ maxWidth: 480 })
    .width('90%')
    .padding(edges(Spacing.s4, Spacing.s1, Spacing.s1, Spacing.s1))
    .margin({ bottom: Spacing.s6 })
    .borderRadius(Radius.l)
    .backgroundColor(this.c().onSurface)
    // Rises from the bottom edge like a toast; none in e-ink mode (M9), where each frame would
    // be a panel refresh.
    .transition(InkMotion.slide(TransitionEdge.BOTTOM, Motion.toast))
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/**
 * UI-16: the Empty state element (group 3): the drawing, one short sentence (with an optional line
 * under it) and at most two actions (one primary). `icon` is kept for the callers; the element page
 * draws its own page instead. `big` for the library's own empty places (the reading font).
 */
@Component
export struct EmptyState {
  @Prop icon: string = IconPaths.note;
  @Prop message: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  @Prop primaryLabel: ResourceStr = '';
  @Prop secondaryLabel: ResourceStr = '';
  @Prop big: boolean = false;
  @Prop available: boolean = true;
  onPrimary: () => void = () => {
  };
  onSecondary: () => void = () => {
  };

  build() {
    Column() {
      InkEmptyState({
        title: this.message,
        line: this.detail,
        mainLabel: this.primaryLabel,
        quietLabel: this.secondaryLabel,
        small: !this.big,
        titleFont: ReadingFont.family(FontWeights.title, false),
        available: this.available,
        controlId: 'empty',
        onMain: () => this.onPrimary(),
        onQuiet: () => this.onSecondary()
      })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }
}

/** Stand-in for every place that has no screen yet. */
@Component
export struct PlaceholderView {
  build() {
    EmptyState({ icon: IconPaths.note, message: $r('app.string.placeholder_empty') })
  }
}
