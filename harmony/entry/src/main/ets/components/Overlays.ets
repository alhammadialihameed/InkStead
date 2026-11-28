// SPDX-License-Identifier: GPL-3.0-or-later

import { clearOfCrease } from '../common/Folds';
import { LibraryItem } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, LineHeight, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';
import { ItemGlyph } from '../looks/LooksViews';
import { InkMotion } from '../design/Motion';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkButton, InkButtonVariant, InkEmptyState, InkRadioRow, InkSearchField, InkTextField } from 'inkdesign';
import { LengthMetrics } from '@kit.ArkUI';
import { Breakpoints } from '../common/Breakpoints';
import { AppSettings } from '../common/AppSettings';
import { isolate } from '../common/TextUtil';
import { moveAllowed, NO_MOVE_TARGET } from './ItemSource';
import { ReadingFont } from '../design/ReadingFont';

// Small pieces shared by the library screens: the name prompt, the folder picker, the undo bar,
// empty states and the placeholder for places without a screen yet. Prompts are drawn as
// overlays inside the screen, over a scrim.

/** The HDS dialog shape (PLATFORM-harmony §3): centred, at most 400 vp wide; corners from the design system (xl). */
const HDS_DIALOG_WIDTH = 400;
/** HDS centre sheet width from 600 vp (PLATFORM-harmony §3). */
const HDS_CENTRE_SHEET_WIDTH = 480;

/**
 * Asks for a name (new folder, rename). The text is selected so typing replaces it. In the HDS dialog shape: the title
 * centred, Cancel and the action as two equal buttons side by side.
 */
@Component
export struct NamePrompt {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.folds') foldsJson: string = '';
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
      // HDS foldables: half-folded, the dialog sits wholly in one half.
      .constraintSize({ maxWidth: clearOfCrease(this.foldsJson, HDS_DIALOG_WIDTH)[1] })
      .offset({ x: clearOfCrease(this.foldsJson, HDS_DIALOG_WIDTH)[0] })
      .padding(Spacing.s6)
      .borderRadius(Radius.xl)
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

/**
 * Flow 1 `move` / `move-phone`: "Move “Physics lab”" as an HDS sheet, a centre sheet of 480 vp on
 * tablets and a bottom sheet on phones. Search folders, New folder (made here, then chosen), the
 * library and every folder indented by depth; the folder the item is in now says "It's here now"
 * in full muted text and can't be chosen. A tap chooses a folder (radio); Move moves it there.
 */
@Component
export struct FolderPicker {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.LG;
  @StorageProp('inkstead.folds') foldsJson: string = '';
  @Prop itemName: string = '';
  @Prop folders: LibraryItem[] = [];
  /** The items being moved; they and their subfolders cannot be chosen. */
  @Prop movingPaths: string[] = [];
  @Prop currentParent: string = '';
  /** The chosen folder ('' is the library), or NO_MOVE_TARGET. */
  @Prop selected: string = NO_MOVE_TARGET;
  @State query: string = '';
  onSelect: (path: string) => void = () => {
  };
  onMove: (path: string) => void = () => {
  };
  onNewFolder: () => void = () => {
  };
  onCancel: () => void = () => {
  };

  build() {
    Stack({ alignContent: this.onPhone() ? Alignment.Bottom : Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.c().scrim)
        .onClick(() => this.onCancel())

      Column() {
        Text(this.movingPaths.length > 1 ? $r('app.string.lib4_move_many', this.movingPaths.length.toLocaleString(AppSettings.localeTag())) :
          $r('app.string.lib4_move_title', isolate(this.itemName)))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding(edges(Spacing.s6, Spacing.s6, Spacing.s6, Spacing.s3))
        InkSearchField({
          value: this.query,
          placeholder: $r('app.string.lib4_search_folders'),
          controlId: 'moveSearch',
          onQuery: (q: string) => {
            this.query = q;
          }
        })
          .margin({ start: LengthMetrics.vp(Spacing.s6), end: LengthMetrics.vp(Spacing.s6), bottom: LengthMetrics.vp(Spacing.s2) })
        List() {
          ListItem() {
            this.newFolderRow()
          }
          if (this.query.trim().length === 0) {
            ListItem() {
              this.row('', $r('app.string.lib4_library'), 0, undefined)
            }
          }
          ForEach(this.shown(), (f: LibraryItem) => {
            ListItem() {
              this.row(f.path, f.name, this.query.trim().length === 0 ? f.path.split('/').length : 0, f)
            }
          }, (f: LibraryItem) => `${f.path}|${f.color ?? ''}|${f.symbol ?? ''}`)
        }
        .layoutWeight(1)
        .width('100%')
        Divider().color(this.c().outline)
        Row({ space: Spacing.s3 }) {
          if (this.onPhone()) {
            // Phone: Cancel and Move share the width (HDS bottom sheet).
            Column() {
              InkButton({
                label: $r('app.string.cancel'),
                variant: InkButtonVariant.SECONDARY,
                fill: true,
                controlId: 'moveCancel',
                onTap: () => this.onCancel()
              })
            }
            .layoutWeight(1)
            Column() {
              this.moveButton(true)
            }
            .layoutWeight(1)
          } else {
            Blank()
            InkButton({
              label: $r('app.string.cancel'),
              variant: InkButtonVariant.QUIET,
              controlId: 'moveCancel',
              onTap: () => this.onCancel()
            })
            this.moveButton(false)
          }
        }
        .width('100%')
        .padding(Spacing.s4)
      }
      .width(this.onPhone() ? '100%' : '92%')
      .height(this.onPhone() ? '80%' : '75%')
      .constraintSize({ maxWidth: this.onPhone() ? '100%' : clearOfCrease(this.foldsJson, HDS_CENTRE_SHEET_WIDTH)[1] })
      .offset({ x: this.onPhone() ? 0 : clearOfCrease(this.foldsJson, HDS_CENTRE_SHEET_WIDTH)[0] })
      .borderRadius(this.onPhone() ?
        { topLeft: Radius.xl, topRight: Radius.xl, bottomLeft: 0, bottomRight: 0 } : Radius.xl)
      .backgroundColor(this.c().surfaceRaised)
      .clip(true)
      .id('folderPicker')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  moveButton(fill: boolean) {
    InkButton({
      label: $r('app.string.lib4_move'),
      variant: InkButtonVariant.PRIMARY,
      fill: fill,
      available: this.selected !== NO_MOVE_TARGET && this.allowed(this.selected),
      controlId: 'moveDone',
      onTap: () => this.onMove(this.selected)
    })
  }

  @Builder
  newFolderRow() {
    Row({ space: Spacing.s3 }) {
      InkIcon({ path: IconPaths.plus, color: this.c().accent })
      Text($r('app.string.new_folder'))
        .fontSize(TypeSize.body)
        .fontColor(this.c().accent)
        .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 4 })
    .padding(edges(Spacing.s6, Spacing.s6, 0, 0))
    .onClick(() => this.onNewFolder())
    .id('moveNewFolder')
  }

  @Builder
  row(path: string, label: ResourceStr, depth: number, folder: LibraryItem | undefined) {
    Row({ space: Spacing.s3 }) {
      if (folder !== undefined && this.allowed(path)) {
        // M9: the folder's symbol and color.
        ItemGlyph({ item: folder, fallback: this.c().onSurface })
      } else {
        InkIcon({ path: IconPaths.folder, color: this.allowed(path) ? this.c().onSurface : this.c().onSurfaceMuted })
      }
      Column({ space: 2 }) {
        Text(label)
          .fontSize(TypeSize.body)
          .fontColor(this.allowed(path) ? this.c().onSurface : this.c().onSurfaceMuted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (path === this.currentParent) {
          // Flow 1: the reason in full muted text, not dimmed, so it stays readable.
          Text($r('app.string.lib4_here_now'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (path === this.selected) {
        InkIcon({ path: IconPaths.check, color: this.c().onAccentContainer })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget + 4 })
    .padding(edges(Spacing.s6 + depth * Spacing.s4, Spacing.s6, Spacing.s1, Spacing.s1))
    .backgroundColor(path === this.selected ? this.c().accentContainer : Color.Transparent) // selected-edge: the check icon marks it
    .attributeModifier(new InkRadioRow(path === this.selected))
    .enabled(this.allowed(path))
    .onClick(() => this.onSelect(path))
    .id(`moveTo-${path}`)
  }

  /** The folders, or those whose name has the search words in it. */
  private shown(): LibraryItem[] {
    const q = this.query.trim().toLocaleLowerCase();
    if (q.length === 0) {
      return this.folders;
    }
    return this.folders.filter((f: LibraryItem) => f.name.toLocaleLowerCase().includes(q));
  }

  private allowed(path: string): boolean {
    return moveAllowed(path, this.movingPaths, this.currentParent);
  }

  private onPhone(): boolean {
    return Breakpoints.isPhone(this.breakpoint);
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
  /** A third action under the two (flow 1 `folder-empty`: Move here); '' for none. */
  @Prop tertiaryLabel: ResourceStr = '';
  @Prop big: boolean = false;
  @Prop available: boolean = true;
  onPrimary: () => void = () => {
  };
  onSecondary: () => void = () => {
  };
  onTertiary: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s2 }) {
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
      if (typeof this.tertiaryLabel !== 'string' || this.tertiaryLabel.length > 0) {
        InkButton({
          label: this.tertiaryLabel,
          variant: InkButtonVariant.QUIET,
          available: this.available,
          controlId: 'emptyThird',
          onTap: () => this.onTertiary()
        })
      }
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
