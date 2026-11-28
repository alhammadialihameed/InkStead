// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { AiAssistant, AiOutcome, AiPlan, AiSavedView, AiViewSpec } from 'libinkstead_ohos.so';
import { edges } from '../common/Format';
import { appLibrary } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { inkDialog } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { aiOf } from './AiDevice';
import { failureOf } from './AiModel';
import { aiTextMenu } from './AiTextMenu';
import {
  InkButton,
  InkButtonVariant,
  InkTextField,
  InkToolbarButton,
  InkViewActionItem,
  InkViewStaleNotice,
  InkViewTab
} from 'inkdesign';

/** One line of a view's Markdown as the panel shows it. */
export class ViewLine {
  kind: string;
  text: string;
  cue: string;

  constructor(kind: string, text: string, cue: string) {
    this.kind = kind;
    this.text = text;
    this.cue = cue;
  }
}

/**
 * A view's Markdown as key points, action items, Cornell rows (a two-column table), headings and
 * text. A mind map's indented list reads as its lines. Pure.
 */
export function viewLines(md: string): ViewLine[] {
  const out: ViewLine[] = [];
  for (const raw of md.split('\n')) {
    const line = raw.replace(/\r$/, '');
    const t = line.trim();
    if (t.length === 0 || /^\|?\s*:?-{3,}/.test(t)) {
      continue;
    }
    const task = /^[-*+]\s+\[([ xX])\]\s+(.*)$/.exec(t);
    if (task !== null) {
      out.push(new ViewLine(task[1] === ' ' ? 'todo' : 'done', task[2], ''));
      continue;
    }
    const heading = /^#{1,6}\s+(.*)$/.exec(t);
    if (heading !== null) {
      out.push(new ViewLine('heading', heading[1], ''));
      continue;
    }
    if (t.startsWith('|') && t.endsWith('|')) {
      const cells = t.substring(1, t.length - 1).split('|').map((c: string) => c.trim());
      if (cells.length >= 2) {
        out.push(new ViewLine('cornell', cells.slice(1).join(' '), cells[0]));
        continue;
      }
    }
    const point = /^([-*+]|\d+\.)\s+(.*)$/.exec(t);
    if (point !== null) {
      const depth = Math.floor((line.length - line.replace(/^\s+/, '').length) / 2);
      out.push(new ViewLine(depth > 0 ? `point${Math.min(depth, 3)}` : 'point', point[2], ''));
      continue;
    }
    out.push(new ViewLine('text', t, ''));
  }
  return out;
}

/**
 * Note views (AUD-23, flow 14; Ali 2026-11-27 S5, S6): the views of one note as tabs, made on
 * request on this device and kept as Markdown next to it. "The notes changed since this view was
 * made." with Update; Add a view lists the built-in views and the person's own with a check on
 * those the note has; New view takes a name and what it should show. An external engine asks first.
 */
@Component
export struct NoteViewsPanel {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  path: string = '';
  onClose: () => void = () => {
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

  build() {
    Column({ space: Spacing.s3 }) {
      Row({ space: Spacing.s2 }) {
        Text(this.naming ? $r('app.string.ai_views_new_title') : this.adding ? $r('app.string.ai_views_add_a_view') :
          $r('app.string.ai_views'))
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
        InkToolbarButton({
          icon: IconPaths.close,
          label: $r('app.string.close'),
          controlId: 'viewsClose',
          onTap: () => {
            if (this.naming || this.adding) {
              this.naming = false;
              this.adding = false;
            } else {
              this.onClose();
            }
          }
        })
      }
      .width('100%')
      if (this.naming) {
        this.newView()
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
          text: $r('app.string.ai_views_stale'),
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
      Text(this.str2('ai_views_meta', (this.current() as AiSavedView).engine, (this.current() as AiSavedView).made))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .id('viewsMeta')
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
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding(edges(l.kind === 'point' ? 0 : Spacing.s4 * Number(l.kind.substring(5)), 0, 0, 0))
    } else {
      Text(l.text)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .width('100%')
    }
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
    try {
      this.lines = viewLines(appLibrary(getContext(this)).openNote(v.path).text());
    } catch (e) {
      this.lines = [];
    }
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
    promptAction.showDialog(inkDialog({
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
    promptAction.showToast({ message: $r('app.string.ai_nothing_sent'), duration: Motion.toastHold });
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
    promptAction.showToast({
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
