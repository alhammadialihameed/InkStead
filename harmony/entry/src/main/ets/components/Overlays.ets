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

// Small pieces shared by the library screens: the name prompt, the folder picker, the undo bar,
// empty states and the placeholder for places without a screen yet. Prompts are drawn as
// overlays inside the screen, over a scrim.

/** Asks for a name (new folder, rename). The text is selected so typing replaces it. */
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
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .width('100%')
        if (typeof this.message !== 'string' || this.message.length > 0) {
          Text(this.message)
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
        }
        TextInput({ text: this.value, controller: this.inputController })
          .editMenuOptions(aiTextMenu())
          .height(Size.hitTarget + 4)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .backgroundColor(this.c().surfaceSunken)
          .borderRadius(Radius.m)
          .defaultFocus(true)
          .selectAll(true)
          .onChange((v: string) => {
            this.value = v;
          })
          .onSubmit(() => this.submit())
          .id('namePromptInput')
        Row({ space: Spacing.s2 }) {
          Blank()
          Button($r('app.string.cancel'))
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .height(Size.hitTarget)
            .onClick(() => this.onCancel())
          Button(this.confirmLabel)
            .fontColor(this.c().onAccent)
            .backgroundColor(this.c().accent)
            .height(Size.hitTarget)
            .enabled(this.value.trim().length > 0)
            .onClick(() => this.submit())
            .id('namePromptDone')
        }
        .width('100%')
      }
      .width('90%')
      .constraintSize({ maxWidth: 420 })
      .padding(Spacing.s6)
      .borderRadius(Radius.xl)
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
          Button($r('app.string.cancel'))
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .height(Size.hitTarget)
            .onClick(() => this.onCancel())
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
      Button(this.actionLabel)
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.callout)
        .fontColor(this.c().accentContainer)
        .backgroundColor(Color.Transparent)
        .height(Size.hitTarget)
        .onClick(() => this.onAction())
        .id('undoBarAction')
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
 * UI-16: an icon, one short sentence (with an optional line under it) and at most two actions (one
 * primary), in a neutral tone. The same parts and sizes as the iPad's InkEmptyState and Android's
 * EmptyState.
 */
@Component
export struct EmptyState {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.eink') eink: boolean = false;
  @Prop icon: string = IconPaths.note;
  @Prop message: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  @Prop primaryLabel: ResourceStr = '';
  @Prop secondaryLabel: ResourceStr = '';
  onPrimary: () => void = () => {
  };
  onSecondary: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s3 }) {
      // E-ink mode shows only the text and the buttons (UI-16).
      if (!this.eink) {
        InkIcon({ path: this.icon, color: this.c().onSurfaceMuted, iconSize: 48 })
      }
      Text(this.message)
        .fontSize(TypeSize.headline)
        .fontWeight(FontWeights.headline)
        .lineHeight(LineHeight.headline)
        .fontColor(this.c().onSurface)
        .textAlign(TextAlign.Center)
      if (this.hasLabel(this.detail)) {
        Text(this.detail)
          .fontSize(TypeSize.subhead)
          .lineHeight(LineHeight.subhead)
          .fontColor(this.c().onSurfaceMuted)
          .textAlign(TextAlign.Center)
      }
      if (this.hasLabel(this.primaryLabel) || this.hasLabel(this.secondaryLabel)) {
        Row({ space: Spacing.s2 }) {
          if (this.hasLabel(this.primaryLabel)) {
            Button(this.primaryLabel, { type: ButtonType.Capsule })
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
              .fontColor(this.c().onAccent)
              .backgroundColor(this.c().accent)
              .height(Size.hitTarget)
              .padding({ left: Spacing.s4, right: Spacing.s4 })
              .onClick(() => this.onPrimary())
              .id('emptyPrimary')
          }
          if (this.hasLabel(this.secondaryLabel)) {
            Button(this.secondaryLabel, { type: ButtonType.Capsule })
              .fontSize(TypeSize.callout)
              .fontWeight(FontWeights.callout)
              .fontColor(this.c().accent)
              .backgroundColor(Color.Transparent)
              .height(Size.hitTarget)
              .padding({ left: Spacing.s4, right: Spacing.s4 })
              .onClick(() => this.onSecondary())
              .id('emptySecondary')
          }
        }
        .margin({ top: Spacing.s2 })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .constraintSize({ maxWidth: 420 })
    .padding(Spacing.s8)
    .justifyContent(FlexAlign.Center)
  }

  private hasLabel(label: ResourceStr): boolean {
    return typeof label !== 'string' || label.length > 0;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Stand-in for every place that has no screen yet. */
@Component
export struct PlaceholderView {
  build() {
    EmptyState({ icon: IconPaths.note, message: $r('app.string.placeholder_empty') })
  }
}
