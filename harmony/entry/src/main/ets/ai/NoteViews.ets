// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import {
  AiAssistant,
  AiNoteSource,
  AiOutcome,
  AiPlan,
  AiSavedView,
  AiViewChange,
  AiViewCopy,
  AiViewSource,
  AiViewSpec
} from 'libinkstead_ohos.so';
import { Breakpoints } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { appLibrary } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { inkDialog, inkToast, lockedDialog } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { aiOf, cardsFromNoteShows } from './AiDevice';
import { failureOf } from './AiModel';
import { aiTextMenu } from './AiTextMenu';
import { hostOf, viewBody, ViewLine, viewLines } from './NoteViewText';
import {
  InkButton,
  InkButtonVariant,
  InkTextField,
  InkToolbarButton,
  InkViewActionItem,
  InkViewStaleNotice,
  InkViewTab
} from 'inkdesign';

/**
 * Note views (AUD-23, flow 14; Ali 2026-11-27 S5, S6): the views of one note as tabs, made on
 * request on this device and kept as Markdown next to it. "The notes changed since this view was
 * made." with Update; Add a view lists the built-in views and the person's own with a check on
 * those the note has; New view takes a name and what it should show. An external engine asks first.
 */
@Component
export struct NoteViewsPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @LocalStorageProp('inkstead.breakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  /** The workspace pane's breakpoint, passed on by the editor; '' to follow the window. */
  @Prop paneBreakpoint: string = '';
  path: string = '';
  /** The page in view, where Copy to notes puts a notebook's copy. */
  pageId: string = '';
  onClose: () => void = () => {
  };
  /** A source number or a legend row: opens that note, file or page. */
  onOpenSource: (path: string, pageId: string) => void = () => {
  };
  /** Copy to notes went on a page (null for a Markdown note): the editor redraws and goes there. */
  onCopied: (copy: AiViewCopy | null, viewName: string) => void = () => {
  };
  /**
   * LRN-16 from a note view (spec: "a note view (AUD-23)"): the editor opens Make cards on the view's file, so its
   * text is the source and the cards come as drafts first. Unset where the editor can't (no Study to go to).
   */
  onMakeCards?: (viewPath: string) => void = undefined;
  /** The editor shows its own notice after Copy to notes (a Markdown note's Undo bar); the panel's toast stays off. */
  ownsCopyNotice: boolean = false;
  /** AUD-26 (f5-m12 "Listen to a note"): the view shown, read aloud: its Markdown and its name. */
  onListen: (markdown: string, viewName: string) => void = () => {
  };

  @State views: AiSavedView[] = [];
  @State selected: number = 0;
  @State lines: ViewLine[] = [];
  @State making: string = '';
  @State adding: boolean = false;
  @State naming: boolean = false;
  @State newName: string = '';
  @State newWhat: string = '';
  /** Action items ticked in this view only. */
  @State done: string[] = [];
  /** The open view's source legend and what changed since it was made (core/ai-view-sources). */
  @State legend: AiViewSource[] = [];
  @State changes: AiViewChange[] = [];
  /** The Sources list (S5): from the panel's More and from the legend. */
  @State showingSources: boolean = false;
  @State sources: AiNoteSource[] = [];
  @State webUrl: string = '';
  @State addingWeb: boolean = false;
  private ai: AiAssistant | undefined = undefined;
  private plan: AiPlan | undefined = undefined;

  aboutToAppear(): void {
    this.ai = aiOf(appLibrary(getContext(this)));
    this.load('');
  }

  aboutToDisappear(): void {
    this.plan?.stop();
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }

  private bp(): string {
    return Breakpoints.effective(this.paneBreakpoint, this.breakpoint);
  }

  build() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        Text(this.naming ? $r('app.string.ai_views_new_title') : this.adding ? $r('app.string.ai_views_add_a_view') :
          this.showingSources ? $r('app.string.ai_sources') : $r('app.string.ai_views'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        if (!this.naming && !this.adding && !this.showingSources && this.current() !== undefined &&
          this.making.length === 0) {
          InkToolbarButton({
            icon: IconPaths.speaker,
            label: $r('app.string.listen_title'),
            controlId: 'viewsListen',
            onTap: () => this.listen()
          })
        }
        if (!this.naming && !this.adding && !this.showingSources) {
          InkToolbarButton({
            icon: IconPaths.more,
            label: $r('app.string.more'),
            controlId: 'viewsMore',
            hasMenu: true,
            menu: (): void => this.moreMenu()
          })
        }
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.close'),
          controlId: 'viewsClose',
          onTap: () => {
            if (this.naming || this.adding || this.showingSources) {
              this.naming = false;
              this.adding = false;
              this.showingSources = false;
            } else {
              this.onClose();
            }
          }
        })
      }
      .width('100%')
      if (this.naming) {
        this.newView()
      } else if (this.showingSources) {
        this.sourcesBody()
      } else if (this.adding) {
        this.addList()
      } else {
        this.viewBody()
      }
    }
    .width('100%')
    .padding(Spacing.s4)
  }

  @Builder
  viewBody() {
    Row({ space: Spacing.s2 }) {
      Scroll() {
        Row({ space: Spacing.s2 }) {
          ForEach(this.views, (v: AiSavedView, i: number) => {
            InkViewTab({
              label: v.name,
              selected: i === this.selected,
              controlId: `viewTab${i}`,
              onOpen: () => this.open(i)
            })
          }, (v: AiSavedView) => v.path)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      InkButton({
        label: $r('app.string.ai_views_add'),
        variant: InkButtonVariant.QUIET,
        controlId: 'viewsAdd',
        onTap: () => {
          this.adding = true;
        }
      })
    }
    .width('100%')
    if (this.making.length > 0) {
      Row({ space: Spacing.s2 }) {
        LoadingProgress().width(20).height(20).color(this.c().accent)
        Text(this.str('ai_views_making', this.making))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)
        Blank()
        InkButton({
          label: $r('app.string.ai_stop'),
          variant: InkButtonVariant.QUIET,
          controlId: 'viewsStop',
          onTap: () => this.plan?.stop()
        })
      }
      .width('100%')
      .id('viewsMaking')
    }
    if (this.views.length === 0 && this.making.length === 0) {
      Text($r('app.string.ai_views_empty'))
        .fontSize(TypeSize.subhead)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .id('viewsEmpty')
    } else if (this.current() !== undefined) {
      if ((this.current() as AiSavedView).outOfDate && this.making.length === 0) {
        InkViewStaleNotice({
          text: this.staleText(),
          actionLabel: $r('app.string.ai_views_update'),
          controlId: 'viewsStale',
          onAction: () => this.update(this.current() as AiSavedView)
        })
      }
      Scroll() {
        Column({ space: Spacing.s2 }) {
          ForEach(this.lines, (l: ViewLine, i: number) => {
            this.viewLine(l, i)
          }, (l: ViewLine, i: number) => `${i}:${l.kind}:${l.text}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .align(Alignment.Top)
      // The legend under the view: "1 · Pendulum lab, p. 2"; a row opens that source.
      if (this.legend.length > 0) {
        Column() {
          ForEach(this.legend, (l: AiViewSource) => {
            Row({ space: Spacing.s2 }) {
              Text(`${l.n}`)
                .fontSize(TypeSize.caption)
                .fontWeight(FontWeights.headline)
                .fontColor(this.c().accent)
              Text(l.title)
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurface)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .constraintSize({ minHeight: Size.hitTarget })
            .accessibilityGroup(true)
            .onClick(() => this.onOpenSource(l.path, l.pageId ?? ''))
            .id(`viewLegend${l.n}`)
          }, (l: AiViewSource) => `${l.n}:${l.path}:${l.pageId ?? ''}`)
        }
        .width('100%')
        .id('viewsLegend')
      }
      Row({ space: Spacing.s2 }) {
        Text(this.str2('ai_views_meta', (this.current() as AiSavedView).engine, (this.current() as AiSavedView).made))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .layoutWeight(1)
          .id('viewsMeta')
        InkButton({
          label: $r('app.string.ai_views_copy'),
          variant: InkButtonVariant.QUIET,
          available: this.making.length === 0,
          controlId: 'viewsCopy',
          onTap: () => this.copyToNote()
        })
      }
      .width('100%')
    }
  }

  @Builder
  viewLine(l: ViewLine, i: number) {
    if (l.kind === 'todo' || l.kind === 'done') {
      InkViewActionItem({
        text: l.text,
        done: l.kind === 'done' || this.done.indexOf(`${i}`) >= 0,
        controlId: `viewItem${i}`,
        onToggle: () => {
          const key = `${i}`;
          this.done = this.done.indexOf(key) >= 0 ? this.done.filter((k: string) => k !== key) : this.done.concat([key]);
        }
      })
    } else if (l.kind === 'heading') {
      Text(l.text)
        .fontSize(TypeSize.callout)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .padding({ top: Spacing.s2 })
    } else if (l.kind === 'cornell') {
      Row({ space: Spacing.s3 }) {
        Text(l.cue)
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().accent)
          .width('32%')
        Text(l.text)
          .fontSize(TypeSize.subhead)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ bottom: Spacing.s2 })
      .border({ width: { bottom: 1 }, color: this.c().outline }) // outline-ok: a row divider
    } else if (l.kind.startsWith('point')) {
      Row({ space: Spacing.s2 }) {
        Text('•').fontSize(TypeSize.body).fontColor(this.c().accent)
        Text(l.text)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        this.refNumbers(l)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding(edges(l.kind === 'point' ? 0 : Spacing.s4 * Number(l.kind.substring(5)), 0, 0, 0))
    } else {
      Row({ space: Spacing.s2 }) {
        Text(l.text)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        this.refNumbers(l)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
  }

  /** The source numbers a line cites, small in the accent; each opens its source. */
  @Builder
  refNumbers(l: ViewLine) {
    ForEach(l.refs, (n: number) => {
      Text(`${n}`)
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().accent)
        .constraintSize({ minWidth: 24, minHeight: 24 })
        .textAlign(TextAlign.Center)
        .responseRegion({ x: -12, y: -12, width: 48, height: 48 })
        .accessibilityText(this.legendTitle(n))
        .onClick(() => this.openRef(n))
    }, (n: number) => `${l.src}:${n}`)
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.ai_sources') })
        .onClick(() => this.openSources())
      if (this.onMakeCards !== undefined && this.current() !== undefined && this.making.length === 0 &&
        cardsFromNoteShows(this.ai)) {
        MenuItem({ content: $r('app.string.study_cards_from_this_view') })
          .onClick(() => this.makeCards())
          .id('viewsMakeCards')
      }
    }
  }

  /** Sources (S5): pages as one range, recordings, pictures, web pages; then Add a web page. */
  @Builder
  sourcesBody() {
    Scroll() {
      Column() {
        if (this.pageCount() > 0) {
          this.sourceRow(this.pagesTitle(), this.str0('ai_sources_pages_sub'), 'sourcePages', '', '', '')
        }
        ForEach(this.sources.filter((x: AiNoteSource) => x.kind === 'note' || x.kind === 'pdf'),
          (x: AiNoteSource) => {
            this.sourceRow(x.title, x.kind === 'pdf' ? 'PDF' : '', `source-${x.id}`, x.path, '', '')
          }, (x: AiNoteSource) => x.id)
        ForEach(this.sources.filter((x: AiNoteSource) => x.kind === 'recording'), (x: AiNoteSource) => {
          this.sourceRow(x.title, this.str0('ai_sources_recording_sub'), `source-${x.id}`, x.path, '', '')
        }, (x: AiNoteSource) => x.id)
        if (this.pictureCount() > 0) {
          this.sourceRow(this.str1n('ai_sources_pictures', this.pictureCount()), this.str0('ai_sources_pictures_sub'),
            'sourcePictures', '', '', '')
        }
        ForEach(this.sources.filter((x: AiNoteSource) => x.kind === 'web'), (x: AiNoteSource) => {
          this.sourceRow(`${x.title} · ${hostOf(x.url ?? '')}`, this.str0('ai_sources_web_sub'), `source-${x.id}`,
            x.path, '', x.id)
        }, (x: AiNoteSource) => x.id)
        Text($r('app.string.ai_sources_add_web'))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding({ top: Spacing.s3, bottom: Spacing.s1 })
        Row({ space: Spacing.s2 }) {
          InkTextField({
            value: this.webUrl,
            placeholder: 'https://',
            spoken: $r('app.string.ai_sources_add_web'),
            controlId: 'sourcesUrl',
            onValue: (v: string) => {
              this.webUrl = v;
            },
            onDone: () => this.addWeb()
          })
            .layoutWeight(1)
          InkButton({
            label: $r('app.string.ai_sources_add'),
            variant: InkButtonVariant.SECONDARY,
            available: !this.addingWeb && this.webUrl.trim().length > 0,
            controlId: 'sourcesAdd',
            onTap: () => this.addWeb()
          })
        }
        .width('100%')
        if (this.addingWeb) {
          LoadingProgress().width(20).height(20).color(this.c().accent)
        }
        Text($r('app.string.ai_sources_footnote'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .width('100%')
          .padding({ top: Spacing.s2 })
      }
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  /** One source: its title and what it is; a web page can be removed (its file goes to the trash). */
  @Builder
  sourceRow(title: string, sub: string, id: string, path: string, pageId: string, webId: string) {
    Row({ space: Spacing.s2 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (sub.length > 0) {
          Text(sub)
            .fontSize(TypeSize.caption)
            .fontColor(this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (webId.length > 0) {
        InkToolbarButton({
          icon: IconPaths.trash,
          label: $r('app.string.ai_sources_remove'),
          controlId: `${id}-remove`,
          onTap: () => this.removeWeb(webId)
        })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .accessibilityGroup(true)
    .onClick(() => {
      if (path.length > 0) {
        this.onOpenSource(path, pageId);
      }
    })
    .id(id)
  }

  /** The built-in views, then the person's own, with a check on those this note has. */
  @Builder
  addList() {
    Scroll() {
      Column() {
        ForEach(this.builtIn(), (s: AiViewSpec) => {
          this.specRow(s)
        }, (s: AiViewSpec) => s.name)
        if (this.yours().length > 0) {
          Text($r('app.string.ai_views_yours'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
            .padding({ top: Spacing.s3, bottom: Spacing.s1 })
          ForEach(this.yours(), (s: AiViewSpec) => {
            this.specRow(s)
          }, (s: AiViewSpec) => s.name)
        }
        Row() {
          Text($r('app.string.ai_views_new'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().accent)
        }
        .width('100%')
        .constraintSize({ minHeight: Size.hitTarget })
        .onClick(() => {
          this.newName = '';
          this.newWhat = '';
          this.naming = true;
        })
        .id('viewsNew')
      }
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top)
  }

  @Builder
  specRow(s: AiViewSpec) {
    Row({ space: Spacing.s3 }) {
      Text(s.name)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      if (this.has(s.name)) {
        Text($r('app.string.ai_views_has'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .accessibilityGroup(true)
    .accessibilityChecked(this.has(s.name))
    .onClick(() => {
      this.adding = false;
      const at = this.views.findIndex((v: AiSavedView) => v.name === s.name);
      if (at >= 0) {
        this.open(at);
      } else {
        this.make(s);
      }
    })
    .id(`viewSpec-${s.name}`)
  }

  /** New view: a name and what it should show, kept as a small template in the library. */
  @Builder
  newView() {
    InkTextField({
      label: $r('app.string.ai_views_name'),
      value: this.newName,
      controlId: 'viewsNewName',
      editMenu: aiTextMenu(),
      onValue: (v: string) => {
        this.newName = v;
      }
    })
    InkTextField({
      label: $r('app.string.ai_views_what'),
      value: this.newWhat,
      controlId: 'viewsNewWhat',
      editMenu: aiTextMenu(),
      onValue: (v: string) => {
        this.newWhat = v;
      }
    })
    Text($r('app.string.ai_views_template_note'))
      .fontSize(TypeSize.caption)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
    Row() {
      Blank()
      InkButton({
        label: $r('app.string.ai_views_save'),
        variant: InkButtonVariant.PRIMARY,
        available: this.newName.trim().length > 0 && this.newWhat.trim().length > 0,
        controlId: 'viewsNewSave',
        onTap: () => this.saveNew()
      })
    }
    .width('100%')
  }

  // Data

  private current(): AiSavedView | undefined {
    return this.selected >= 0 && this.selected < this.views.length ? this.views[this.selected] : undefined;
  }

  private specs(): AiViewSpec[] {
    try {
      return this.ai?.viewSpecs() ?? [];
    } catch (e) {
      return [];
    }
  }

  private builtIn(): AiViewSpec[] {
    return this.specs().filter((s: AiViewSpec) => s.instruction.length === 0);
  }

  private yours(): AiViewSpec[] {
    return this.specs().filter((s: AiViewSpec) => s.instruction.length > 0);
  }

  private has(name: string): boolean {
    return this.views.some((v: AiSavedView) => v.name === name);
  }

  private load(select: string): void {
    try {
      this.views = this.ai?.viewsOf(this.path) ?? [];
    } catch (e) {
      this.views = [];
    }
    const at = select.length > 0 ? this.views.findIndex((v: AiSavedView) => v.name === select) : -1;
    this.open(at >= 0 ? at : Math.min(this.selected, Math.max(0, this.views.length - 1)));
  }

  private open(index: number): void {
    this.selected = index;
    this.done = [];
    const v = this.current();
    if (v === undefined) {
      this.lines = [];
      return;
    }
    let lines: ViewLine[] = [];
    try {
      lines = viewLines(viewBody(appLibrary(getContext(this)).openNote(v.path).text()));
    } catch (e) {
      lines = [];
    }
    // Source numbers and "Page N changed" (core/ai-view-sources); views made before it have none.
    this.legend = [];
    this.changes = [];
    try {
      const sources = this.ai?.viewSources(v.path);
      if (sources !== undefined) {
        this.legend = sources.legend;
        for (const l of sources.lines) {
          const at = lines.findIndex((x: ViewLine) => x.src === l.line);
          if (at >= 0) {
            lines[at].refs = l.refs;
          }
        }
      }
      this.changes = this.ai?.viewChanges(v.path) ?? [];
    } catch (e) {
      // No sources for this view.
    }
    this.lines = lines;
  }

  // Sources, legend and Copy to notes

  private legendTitle(n: number): string {
    const l = this.legend.find((x: AiViewSource) => x.n === n);
    return l !== undefined ? `${n} · ${l.title}` : `${n}`;
  }

  private openRef(n: number): void {
    const l = this.legend.find((x: AiViewSource) => x.n === n);
    if (l !== undefined) {
      this.onOpenSource(l.path, l.pageId ?? '');
    }
  }

  /** "Page 2 changed since this view was made." (phone: "Page 2 changed."); several or none: the general line. */
  private staleText(): string {
    const ctx = getContext(this);
    const short = this.bp() === Breakpoints.SM;
    if (this.changes.length === 1) {
      const ch = this.changes[0];
      const key = ch.kind === 'added' ? 'ai_views_page_added' : ch.kind === 'removed' ? 'ai_views_page_removed' :
        'ai_views_page_changed';
      return ctx.resourceManager.getStringByNameSync(short ? `${key}_short` : key, ch.pageNumber);
    }
    if (this.changes.length > 1) {
      return ctx.resourceManager.getPluralStringByNameSync(short ? 'ai_views_pages_changed_short' :
        'ai_views_pages_changed', this.changes.length);
    }
    return ctx.resourceManager.getStringByNameSync('ai_views_stale');
  }

  /** Make cards from the view shown (its file, as Make cards from this note does with a note). */
  private makeCards(): void {
    const v = this.current();
    const make = this.onMakeCards;
    if (v !== undefined && make !== undefined) {
      make(v.path);
    }
  }

  /** Copy to notes: the view on the page in view (a new page when there's no room); one undo step. */
  private copyToNote(): void {
    const v = this.current();
    const ai = this.ai;
    if (v === undefined || ai === undefined) {
      return;
    }
    try {
      const copy = ai.copyViewToNote(v.path, this.path, this.pageId.length > 0 ? this.pageId : null, null);
      this.onCopied(copy, v.name);
      if (this.ownsCopyNotice) {
        return;
      }
      const ctx = getContext(this);
      inkToast({
        message: copy === null ? ctx.resourceManager.getStringByNameSync('ai_views_copied_note', v.name) :
          ctx.resourceManager.getStringByNameSync('ai_views_copied_page', v.name, this.pageNumberOf(copy.pageId)),
        duration: Motion.toastHold
      });
    } catch (e) {
      this.fail(e as Object);
    }
  }

  private pageNumberOf(pageId: string): number {
    const pages = this.sourcesOf().filter((x: AiNoteSource) => x.kind === 'page');
    const at = pages.findIndex((x: AiNoteSource) => x.pageId === pageId);
    return at >= 0 ? at + 1 : pages.length + 1;
  }

  private sourcesOf(): AiNoteSource[] {
    try {
      return this.ai?.noteSources(this.path) ?? [];
    } catch (e) {
      return [];
    }
  }

  /** Listen to the view shown, as it is (not the whole note): its text without the properties. */
  private listen(): void {
    const v = this.current();
    if (v === undefined || this.making.length > 0) {
      return;
    }
    let text = '';
    try {
      text = viewBody(appLibrary(getContext(this)).openNote(v.path).text());
    } catch (e) {
      this.fail(e as Object);
      return;
    }
    this.onListen(text, v.name);
  }

  private openSources(): void {
    this.sources = this.sourcesOf();
    this.webUrl = '';
    this.showingSources = true;
  }

  private pageCount(): number {
    return this.sources.filter((x: AiNoteSource) => x.kind === 'page').length;
  }

  private pictureCount(): number {
    return this.sources.filter((x: AiNoteSource) => x.kind === 'picture').length;
  }

  private pagesTitle(): string {
    const n = this.pageCount();
    const ctx = getContext(this);
    return n === 1 ? ctx.resourceManager.getStringByNameSync('ai_sources_page', 1) :
      ctx.resourceManager.getStringByNameSync('ai_sources_pages', 1, n);
  }

  /** Add a web page: only after the person typed or pasted the address and chose Add (the consent). */
  private addWeb(): void {
    const ai = this.ai;
    const url = this.webUrl.trim();
    if (ai === undefined || url.length === 0 || this.addingWeb) {
      return;
    }
    this.addingWeb = true;
    ai.addWebSource(this.path, url).then(() => {
      this.addingWeb = false;
      this.webUrl = '';
      this.sources = this.sourcesOf();
    }).catch((e: Error) => {
      this.addingWeb = false;
      const ctx = getContext(this);
      const m = e.message ?? '';
      inkToast({
        message: m.startsWith('no-readable-part') ? ctx.resourceManager.getStringByNameSync('ai_sources_unreadable') :
          m.startsWith('network:') ? ctx.resourceManager.getStringByNameSync('ai_sources_unreachable') :
            ctx.resourceManager.getStringByNameSync('toast_failed'),
        duration: Motion.toastHold
      });
    });
  }

  private removeWeb(id: string): void {
    try {
      this.ai?.removeSource(this.path, id);
      this.sources = this.sourcesOf();
      inkToast({ message: $r('app.string.ai_sources_removed'), duration: Motion.toastHold });
    } catch (e) {
      this.fail(e as Object);
    }
  }

  private str0(name: string): string {
    return getContext(this).resourceManager.getStringByNameSync(name);
  }

  private str1n(name: string, n: number): string {
    return getContext(this).resourceManager.getPluralStringByNameSync(name, n);
  }

  private update(v: AiSavedView): void {
    const spec = this.specs().find((s: AiViewSpec) => s.name === v.name);
    const made: AiViewSpec = { view: v.view, name: v.name, instruction: '' };
    this.make(spec !== undefined ? spec : made);
  }

  private saveNew(): void {
    const ai = this.ai;
    if (ai === undefined) {
      return;
    }
    try {
      const spec = ai.saveCustomView(this.newName.trim(), this.newWhat.trim());
      this.naming = false;
      this.make(spec);
    } catch (e) {
      this.fail(e as Object);
    }
  }

  /** Makes a view, or makes it again (Update); an external engine asks first. */
  private make(spec: AiViewSpec): void {
    const ai = this.ai;
    if (ai === undefined || this.making.length > 0) {
      return;
    }
    this.making = spec.name;
    try {
      const plan = ai.prepareView(this.path, spec);
      this.plan = plan;
      if (plan.needsConsent) {
        this.confirm(plan, spec);
      } else {
        this.run(plan, spec);
      }
    } catch (e) {
      this.fail(e as Object);
    }
  }

  private confirm(plan: AiPlan, spec: AiViewSpec): void {
    const ctx = getContext(this);
    lockedDialog(inkDialog({
      title: ctx.resourceManager.getStringByNameSync('ai_consent_intro'),
      message: `${plan.preview()}\n\n${ctx.resourceManager.getStringByNameSync('ai_tokens', plan.tokensToSend())}`,
      buttons: [
        { text: $r('app.string.ai_cancel'), color: this.c().accent },
        { text: $r('app.string.ai_send'), color: this.c().accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index === 1) {
        this.run(plan, spec);
      } else {
        this.decline(plan);
      }
    }).catch(() => {
      this.decline(plan);
    });
  }

  private decline(plan: AiPlan): void {
    this.making = '';
    plan.run('cancel', null).catch(() => {
    });
    inkToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
  }

  private run(plan: AiPlan, spec: AiViewSpec): void {
    plan.run('send', null).then((o: AiOutcome) => {
      try {
        if (o.finish !== 'stopped') {
          this.ai?.saveView(plan);
        }
      } catch (e) {
        this.fail(e as Object);
      }
      this.making = '';
      this.load(spec.name);
    }).catch((e: Error) => {
      this.fail(e);
    });
  }

  private fail(e: Object): void {
    this.making = '';
    const f = failureOf(e);
    inkToast({
      message: f.kind === 'noConsent' ? getContext(this).resourceManager.getStringByNameSync('ai_nothing_sent') :
        (f.detail.length > 0 ? f.detail : getContext(this).resourceManager.getStringByNameSync('toast_failed')),
      duration: Motion.toastHold
    });
  }

  private str(name: string, arg: string): string {
    return getContext(this).resourceManager.getStringByNameSync(name, arg);
  }

  private str2(name: string, a: string, b: string): string {
    return getContext(this).resourceManager.getStringByNameSync(name, a, b);
  }
}
