// SPDX-License-Identifier: GPL-3.0-or-later

import { DeletedPage, NotebookSummary, PageSummary } from 'libinkstead_ohos.so';
import { InkIcon } from '../components/InkIcon';
import { IconPaths } from '../design/IconPaths';
import { TurnIcons } from '../canvas/PageTurn';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { plural } from '../study/StudyText';
import { EditorController } from './EditorController';
import { chosenInOrder } from './EditorFlow2';
import { DeletedPagesRow } from './PageOverview';
import { inkContextMenu, inkSheet } from '../design/SheetStyle';
import { PageMenuSheet, PageMenuPopup } from './PageMenu';
import {
  HoldTap,
  menuSheetShown,
  PageMenuActions,
  PageMenuEntry,
  pageMenuEntries,
  PageMenuState
} from './PageMenuItems';
import { aiTextMenu } from '../ai/AiTextMenu';
import { pageItemKey } from './PageItemKey';
import { InkButton, InkButtonVariant, inkPanelShadow, InkTextField } from 'inkdesign';

/**
 * The page overview (PAG-08; flow 2 `e2-overview`, `e2-overview-select`, `e2-phone-overview`):
 * every page full screen, the current one ringed, bookmarks with their ribbon. Tap a page to go
 * there; Select picks several for the bar at the bottom. Deleted pages wait at the end for 30 days.
 */
@Component
export struct PageOverviewScreen {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  controller: EditorController | undefined = undefined;
  @Prop title: string = '';
  @Prop pages: PageSummary[] = [];
  @Prop currentIndex: number = 0;
  @Prop deletedPages: DeletedPage[] = [];
  /** Six to a row on a tablet, three on a phone. */
  @Prop columns: number = 3;
  @Prop canExport: boolean = false;
  /** Holding a page opens the page menu (note-menu T2), as a bottom sheet on a phone (T7). */
  @Prop @Watch('onPhone') phone: boolean = false;
  @Prop canvasTools: boolean = false;
  @Prop hasLiveMath: boolean = false;
  @Prop liveMathMode: string = 'off';
  @Prop pageLocked: boolean = false;
  /** Read mode: the page menu dims Change paper and Delete page. */
  @Prop readMode: boolean = false;
  menuActions: PageMenuActions = new PageMenuActions();
  @State menuShown: boolean = false;
  /** A hold that opened the sheet is not also a tap that opens the page under it (#536 review). */
  private holdTap: HoldTap = new HoldTap();
  @State menuIndex: number = -1;
  @State selecting: boolean = false;
  @State chosen: string[] = [];
  onOpen: (index: number) => void = () => {
  };
  onClose: () => void = () => {
  };
  /** Rotate left (-1) and Rotate right (1), PAG-28. */
  onRotate: (pageIds: string[], quarters: number) => void = () => {
  };
  onDuplicate: (pageIds: string[]) => void = () => {
  };
  onPaper: (pageIds: string[]) => void = () => {
  };
  onBookmark: (pageIds: string[], on: boolean) => void = () => {
  };
  onExport: (pageIds: string[]) => void = () => {
  };
  onDelete: (pageIds: string[]) => void = () => {
  };
  onRestore: (pageId: string) => void = () => {
  };
  /** Move to (PAG-08): the other notebooks; moving to one, or to a new one by name. */
  @Prop moveTargets: NotebookSummary[] = [];
  onMoveTo: (pageIds: string[], to: string, title: string) => void = () => {
  };
  onMoveToNew: (pageIds: string[], name: string) => void = () => {
  };
  @State askNewNotebook: boolean = false;
  @State newNotebookName: string = '';

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.header()
        Grid() {
          ForEach(this.pages, (p: PageSummary, i: number) => {
            GridItem() {
              this.tile(p, i)
            }
          }, (p: PageSummary) => pageItemKey(p))
        }
        .columnsTemplate(this.template())
        .columnsGap(Spacing.s4)
        .rowsGap(Spacing.s4)
        .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s4, bottom: Spacing.s4 })
        .layoutWeight(1)
        .cachedCount(4)
        .id('overviewGrid')
        if (!this.selecting && this.deletedPages.length > 0) {
          DeletedPagesRow({
            controller: this.controller,
            deletedPages: this.deletedPages,
            columns: this.columns,
            onRestore: (id: string) => this.onRestore(id)
          })
            .margin({ left: Spacing.s4, right: Spacing.s4, bottom: this.selecting ? 120 : Spacing.s6 })
        }
        if (this.selecting) {
          Blank().height(120)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surfaceSunken)

      if (this.selecting) {
        Column() {
          this.bar()
        }
        .margin({ bottom: Spacing.s6 })
        .transition(TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: 300, curve: Curve.EaseOut }))
      }
    }
    .width('100%')
    .height('100%')
    .id('overview')
    .bindSheet($$this.menuShown, this.menuSheet(), inkSheet({
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      onDisappear: () => {
        this.menuShown = false;
        this.holdTap.reset();
      }
    }))
  }

  @Builder
  header() {
    Row({ space: Spacing.s2 }) {
      Row() {
        if (this.selecting) {
          this.textButton(this.chosen.length === this.pages.length ? $r('app.string.ov_select_none') :
            $r('app.string.ov_select_all'), 'overviewSelectAll', () => {
            this.chosen = this.chosen.length === this.pages.length ? [] : this.pages.map((p: PageSummary) => p.id);
          })
        }
      }
      .constraintSize({ minWidth: 96 })

      Column() {
        Text(plural(getContext(this), $r('app.plural.pages_count'), this.pages.length))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
        Text(this.selecting ?
          getContext(this).resourceManager.getStringSync($r('app.string.ov_selected').id, this.chosen.length) : this.title)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .id('overviewTitle')
      }
      .layoutWeight(1)
      .accessibilityGroup(true)

      Row() {
        if (!this.selecting) {
          this.textButton($r('app.string.ov_select'), 'overviewSelect', () => {
            animateTo({ duration: 300, curve: Curve.EaseOut }, () => {
              this.selecting = true;
            });
          })
        }
        this.textButton($r('app.string.done'), 'overviewDone', () => {
          if (this.selecting) {
            animateTo({ duration: 250, curve: Curve.EaseIn }, () => {
              this.selecting = false;
              this.chosen = [];
            });
          } else {
            this.onClose();
          }
        })
      }
      .justifyContent(FlexAlign.End)
      .constraintSize({ minWidth: 96 })
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: Spacing.s2, right: Spacing.s2, top: Spacing.s6 })
    .backgroundColor(this.c().surface)
  }

  @Builder
  textButton(label: Resource, id: string, action: () => void) {
    Text(label)
      .fontSize(TypeSize.body)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().accent)
      .padding({ left: Spacing.s3, right: Spacing.s3 })
      .constraintSize({ minHeight: Size.hitTarget, minWidth: Size.hitTarget })
      .textAlign(TextAlign.Center)
      .onClick(action)
      .id(id)
  }

  /** The page menu beside a held page (note-menu T2). */
  @Builder
  pageMenu(p: PageSummary, i: number) {
    PageMenuPopup(this.menuEntries(p, i), p.id, i, this.menuActions, this.c().danger)
  }

  /** The page menu as a bottom sheet on a phone (T7). */
  @Builder
  menuSheet() {
    if (this.menuIndex >= 0 && this.menuIndex < this.pages.length) {
      PageMenuSheet({
        entries: this.menuEntries(this.pages[this.menuIndex], this.menuIndex),
        pageId: this.pages[this.menuIndex].id,
        index: this.menuIndex,
        actions: this.menuActions,
        onDone: () => {
          this.menuShown = false;
        }
      })
    }
  }

  /** A window that grows to tablet width closes the sheet; the menu shows beside the page there (#536 review). */
  onPhone(): void {
    this.menuShown = menuSheetShown(this.menuShown, this.phone);
  }

  /** A page held on a phone, not while choosing pages: its menu as a sheet. */
  private holdPage(i: number): void {
    if (this.phone && !this.selecting) {
      this.menuIndex = i;
      this.menuShown = true;
      this.holdTap.hold();
    }
  }

  private menuEntries(p: PageSummary, i: number): PageMenuEntry[] {
    const s = new PageMenuState();
    s.index = i;
    s.pageCount = this.pages.length;
    s.currentIndex = this.currentIndex;
    s.bookmarked = p.bookmarked;
    s.canvasTools = this.canvasTools;
    s.hasLiveMath = this.hasLiveMath;
    s.liveMathMode = this.liveMathMode;
    s.pageLocked = this.pageLocked;
    s.readMode = this.readMode;
    return pageMenuEntries(s);
  }

  @Builder
  tile(p: PageSummary, i: number) {
    Column({ space: Spacing.s1 }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.thumbUri(p).length > 0) {
          Image(this.thumbUri(p))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .backgroundColor(this.c().page)
            .syncLoad(false)
        } else {
          Column().width('100%').height('100%').backgroundColor(this.c().page)
        }
        if (p.bookmarked) {
          Column()
            .width(12)
            .height(18)
            .backgroundColor(this.c().danger)
            .position({ right: 8, top: 0 })
            .accessibilityText($r('app.string.bookmarks'))
        }
        if (this.selecting) {
          Stack() {
            if (this.isChosen(p.id)) {
              InkIcon({ path: IconPaths.check, color: this.c().onAccent, iconSize: 14 })
            }
          }
          .width(24)
          .height(24)
          .borderRadius(12)
          .backgroundColor(this.isChosen(p.id) ? this.c().accent : this.c().surface)
          .border({ width: 1.5, color: this.isChosen(p.id) ? this.c().accent : this.c().onSurfaceMuted })
          .margin(Spacing.s2)
        }
      }
      .width('100%')
      .aspectRatio(p.width > 0 && p.height > 0 ? p.width / p.height : 0.707)
      .borderRadius(Radius.s)
      .clip(true)
      .border({
        width: i === this.currentIndex || this.isChosen(p.id) ? 2.5 : 1,
        color: i === this.currentIndex || this.isChosen(p.id) ? this.c().accent : this.c().outline
      })

      Text(`${i + 1}`)
        .fontSize(TypeSize.caption)
        .fontWeight(i === this.currentIndex ? FontWeights.headline : FontWeights.body)
        .fontColor(i === this.currentIndex ? this.c().accent : this.c().onSurfaceMuted)
    }
    .onClick(() => {
      if (!this.holdTap.tap()) {
        return;
      }
      if (this.selecting) {
        this.chosen = this.isChosen(p.id) ? this.chosen.filter((id: string) => id !== p.id) : this.chosen.concat([p.id]);
      } else {
        this.onOpen(i);
      }
    })
    // Holding a page opens its menu: beside it on a tablet, as a sheet on a phone (note-menu T2, T7). While
    // choosing pages a hold does nothing more than a tap.
    .bindContextMenu(this.pageMenu(p, i), this.phone || this.selecting ? ResponseType.RightClick :
      ResponseType.LongPress, inkContextMenu())
    .parallelGesture(LongPressGesture().onAction(() => this.holdPage(i)))
    .onTouch((e: TouchEvent) => {
      if (e.type === TouchType.Down) {
        this.holdTap.down();
      }
    })
    .accessibilityText(getContext(this).resourceManager.getStringSync($r('app.string.canvas_page_number').id, i + 1))
    .accessibilityChecked(this.selecting && this.isChosen(p.id))
    .accessibilitySelected(!this.selecting && i === this.currentIndex)
    .id(`overviewPage-${i}`)
  }

  /** The bar while selecting (`e2-overview-select`): icon over label, Delete last in the danger color. */
  @Builder
  bar() {
    Row() {
      // PAG-28 (`Pages: rotate`): Rotate left and Rotate right come first.
      this.barAction(TurnIcons.left, $r('app.string.m12_rotate_left'), 'overviewRotateLeft', false, () => {
        this.onRotate(chosenInOrder(this.pages, this.chosen), -1);
      })
      this.barAction(TurnIcons.right, $r('app.string.m12_rotate_right'), 'overviewRotateRight', false, () => {
        this.onRotate(chosenInOrder(this.pages, this.chosen), 1);
      })
      this.barAction(IconPaths.copy, $r('app.string.ov_duplicate'), 'overviewDuplicate', false, () => {
        this.onDuplicate(chosenInOrder(this.pages, this.chosen));
        this.chosen = [];
      })
      this.barAction(IconPaths.pages, $r('app.string.ov_paper'), 'overviewPaper', false, () => {
        this.onPaper(chosenInOrder(this.pages, this.chosen));
      })
      this.barAction(IconPaths.bookmark, this.allMarked() ? $r('app.string.remove_bookmark') : $r('app.string.ov_bookmark'),
        'overviewBookmark', false, () => {
          this.onBookmark(chosenInOrder(this.pages, this.chosen), !this.allMarked());
        })
      if (this.canExport) {
        this.barAction(IconPaths.importFile, $r('app.string.ov_export'), 'overviewExport', false, () => {
          this.onExport(chosenInOrder(this.pages, this.chosen));
        })
      }
      Column({ space: 2 }) {
        InkIcon({ path: IconPaths.folder, color: this.c().onSurface, iconSize: 20 })
        Text($r('app.string.ov_move_to'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurface)
          .maxLines(1)
      }
      .justifyContent(FlexAlign.Center)
      .constraintSize({ minWidth: 64, minHeight: 56 })
      .padding({ left: Spacing.s2, right: Spacing.s2 })
      .opacity(this.chosen.length > 0 ? 1 : 0.4)
      .enabled(this.chosen.length > 0)
      .accessibilityGroup(true)
      .id('overviewMoveTo')
      .bindMenu(this.moveMenu())
      .bindSheet($$this.askNewNotebook, this.newNotebookSheet(), inkSheet({
        height: SheetSize.FIT_CONTENT,
        dragBar: true,
        title: { title: $r('app.string.ov_new_notebook') },
        onDisappear: () => {
          this.askNewNotebook = false;
        }
      }))
      this.barAction(IconPaths.trash, $r('app.string.delete'), 'overviewDelete', true, () => {
        this.onDelete(chosenInOrder(this.pages, this.chosen));
        this.chosen = [];
        this.selecting = false;
      })
    }
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .borderRadius(28)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline }) // outline-ok: a bar container
    .shadow(inkPanelShadow(false, 12))
    .id('overviewBar')
  }

  /** Move to (`e2-overview-select`): the other notebooks, then New notebook…. */
  @Builder
  moveMenu() {
    Menu() {
      ForEach(this.moveTargets, (n: NotebookSummary) => {
        MenuItem({ content: n.title })
          .onClick(() => {
            this.onMoveTo(chosenInOrder(this.pages, this.chosen), n.id, n.title);
            this.chosen = [];
            this.selecting = false;
          })
      }, (n: NotebookSummary) => n.id)
      MenuItem({ content: $r('app.string.ov_new_notebook') })
        .onClick(() => {
          this.newNotebookName = '';
          this.askNewNotebook = true;
        })
        .id('overviewNewNotebook')
    }
  }

  @Builder
  newNotebookSheet() {
    Column({ space: Spacing.s3 }) {
      Text($r('app.string.ov_new_notebook_hint'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
      InkTextField({
        value: this.newNotebookName,
        placeholder: $r('app.string.ov_name'),
        controlId: 'overviewNewNotebookName',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.newNotebookName = v;
        }
      })
      InkButton({
        label: $r('app.string.ov_move'),
        variant: InkButtonVariant.PRIMARY,
        fill: true,
        controlId: 'overviewNewNotebookMove',
        onTap: () => {
          this.askNewNotebook = false;
          this.onMoveToNew(chosenInOrder(this.pages, this.chosen), this.newNotebookName);
          this.chosen = [];
          this.selecting = false;
        }
      })
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
    }
    .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s6 })
  }

  @Builder
  barAction(icon: string, label: Resource, id: string, danger: boolean, action: () => void) {
    Column({ space: 2 }) {
      InkIcon({ path: icon, color: danger ? this.c().danger : this.c().onSurface, iconSize: 20 })
      Text(label)
        .fontSize(TypeSize.caption)
        .fontColor(danger ? this.c().danger : this.c().onSurface)
        .maxLines(1)
    }
    .justifyContent(FlexAlign.Center)
    .constraintSize({ minWidth: 64, minHeight: 56 })
    .padding({ left: Spacing.s2, right: Spacing.s2 })
    .opacity(this.chosen.length > 0 ? 1 : 0.4)
    .enabled(this.chosen.length > 0)
    .accessibilityGroup(true)
    .onClick(action)
    .id(id)
  }

  private isChosen(id: string): boolean {
    return this.chosen.indexOf(id) >= 0;
  }

  private allMarked(): boolean {
    const ids = this.chosen;
    return ids.length > 0 && this.pages.filter((p: PageSummary) => ids.indexOf(p.id) >= 0)
      .every((p: PageSummary) => p.bookmarked);
  }

  private template(): string {
    const parts: string[] = [];
    for (let i = 0; i < Math.max(1, this.columns); i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }

  private thumbUri(p: PageSummary): string {
    return this.controller === undefined ? '' : this.controller.thumbnailUri(p.id);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
