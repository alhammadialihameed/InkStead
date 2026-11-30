// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem, TemplateContext, TemplatePrompt, TemplateResult } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { edges, folderOf, isolate } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Motion, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { langOf } from './Dates';
import { plural } from '../study/StudyText';
import { KIcons } from './KnowledgeIcons';
import { Knowledge } from './KnowledgeCore';
import { inkContextMenu, inkToast } from '../design/SheetStyle';
import { IconPaths } from '../design/IconPaths';
import { fieldCount, markedParts, PreviewLine, templateCategories, templateCategory, templatePreview,
  templateSummary } from './Flow3Logic';
import { aiTextMenu } from '../ai/AiTextMenu';
import { LibraryApi } from '../core/LibraryApi';
import {
  BUILT_IN_CATEGORIES, BuiltInTemplate, builtInPath, builtInTemplates, missingBuiltIns, writeBuiltIn
} from './BuiltInTemplates';
import {
  InkButton,
  InkButtonVariant,
  InkSearchField,
  InkSelection,
  InkSwitch,
  InkTextField,
  InkToolbarButton
} from 'inkdesign';

/** Blank in the gallery: a plain note, not from a template. */
const BLANK = '\u0000blank';
const BLANK_SOURCE = '# {{title}}\n';

/**
 * Picks a template from the templates folder and fills it in (MD-11): asks each prompt and select
 * in turn, then inserts the text at the caret ("insert") or makes a new note ("create", which asks
 * for the title first). Templater code is not run; the core's warning is shown with the result.
 */
@Component
export struct TemplatePicker {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** 'insert' or 'create'. */
  @Prop mode: string = 'insert';
  @Prop notePath: string = '';
  @Prop noteTitle: string = '';
  /** Folder of the new note in create mode. */
  @Prop parent: string = '';
  onInserted: (result: TemplateResult) => void = () => {
  };
  onCreated: (item: LibraryItem) => void = () => {
  };
  onCancel: () => void = () => {
  };

  @State templates: LibraryItem[] = [];
  @State query: string = '';
  @State chosen: string = '';
  @State askTitle: boolean = false;
  @State title: string = '';
  @State promptKey: string = '';
  @State promptQuestion: string = '';
  @State promptOptions: string[] = [];
  @State answer: string = '';
  @State folderName: string = '';
  /** The default template of the folder new notes go to (MD-11 step 7), '' for none. */
  @State folderDefault: string = '';
  /** Flow 3 gallery: the shown category ('' for All), the chosen card and the folder default switch. */
  @State category: string = '';
  @State picked: string = BLANK;
  @State makeDefault: boolean = false;
  @State sources: Record<string, string> = {};
  /** Flow 3 (owner-kept row): the built-ins the templates folder has no template of that name for. */
  @State builtIns: BuiltInTemplate[] = [];
  private answers: Record<string, string> = {};
  private knowledge: Knowledge | undefined = undefined;

  aboutToAppear(): void {
    const k = Knowledge.of(getContext(this));
    this.knowledge = k;
    try {
      this.templates = k.templates();
      this.folderName = k.templatesFolder();
      this.folderDefault = k.folderTemplate(this.targetFolder());
    } catch (e) {
      this.templates = [];
    }
    if (this.mode === 'create') {
      const src: Record<string, string> = {};
      for (const t of this.templates) {
        try {
          src[t.path] = k.openText(t.path).text();
        } catch (e) {
          src[t.path] = '';
        }
      }
      this.builtIns = missingBuiltIns(
        builtInTemplates((res: Resource) => getContext(this).resourceManager.getStringSync(res.id)),
        this.templates.map((t: LibraryItem) => t.name));
      for (const t of this.builtIns) {
        src[builtInPath(t, this.folderName)] = t.text;
      }
      this.sources = src;
      if (this.folderDefault.length > 0 && this.templates.some((t: LibraryItem) => t.path === this.folderDefault)) {
        this.picked = this.folderDefault;
        this.makeDefault = true;
      }
    }
  }

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.promptKey.length > 0) {
        this.promptView()
      } else if (this.askTitle) {
        this.titleView()
      } else if (this.mode === 'create') {
        this.galleryView()
      } else {
        this.listView()
      }
    }
    .width('100%')
    .height('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s4))
    .backgroundColor(this.c().surface)
  }

  // Flow 3, Templates A1: the new note gallery.

  @Builder
  galleryView() {
    Row() {
      Row({ space: Spacing.s2 }) {
        Text($r('app.string.f3_gallery_title'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onSurface)
          .accessibilityLevel('yes')
        if (this.parent.length > 0) {
          Text($r('app.string.f3_gallery_in', isolate(this.parent.split('/').join(' / '))))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
      }
      .layoutWeight(1)
      InkToolbarButton({
        icon: IconPaths.close,
        label: $r('app.string.close'),
        controlId: 'galleryClose',
        onTap: () => this.onCancel()
      })
    }
    .width('100%')
    Row() {
      Column({ space: Spacing.s3 }) {
        Scroll() {
          Row({ space: 6 }) {
            this.categoryChip($r('app.string.f3_gallery_all'), '')
            ForEach(templateCategories(this.allPaths(), this.folderName), (cat: string) => {
              this.categoryChip(this.categoryLabel(cat), cat)
            }, (cat: string) => cat)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        // Flow 3 (owner-kept row): no templates of your own yet, and how to make one.
        if (this.templates.length === 0) {
          Text($r('app.string.okr3_no_templates_how'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .width('100%')
            .id('galleryNoTemplates')
        }
        Grid() {
          GridItem() {
            this.templateCard(BLANK, BLANK_SOURCE)
          }
          ForEach(this.shownTemplates(), (t: LibraryItem) => {
            GridItem() {
              this.templateCard(t.path, this.sourceOf(t.path))
            }
          }, (t: LibraryItem) => t.path)
          ForEach(this.shownBuiltIns(), (t: BuiltInTemplate) => {
            GridItem() {
              this.templateCard(builtInPath(t, this.folderName), t.text)
            }
            .id(`builtIn-${t.id}`)
          }, (t: BuiltInTemplate) => t.id)
        }
        .columnsTemplate('repeat(auto-fill, 132)')
        .columnsGap(Spacing.s3)
        .rowsGap(Spacing.s3)
        .layoutWeight(1)
        .width('100%')
        .id('galleryGrid')
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ right: Spacing.s3 })
      this.sourcePanel()
    }
    .layoutWeight(1)
    .width('100%')
    .alignItems(VerticalAlign.Top)
    Divider().color(this.c().outline)
    Row({ space: Spacing.s2 }) {
      if (this.parent.length > 0 || this.folderDefault.length > 0) {
        Row({ space: Spacing.s2 }) {
          InkSwitch({
            isOn: this.makeDefault,
            label: $r('app.string.f3_gallery_default'),
            controlId: 'galleryDefault',
            onToggle: (on: boolean) => {
              this.makeDefault = on;
            }
          })
          Text($r('app.string.f3_gallery_default'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
        }
        .layoutWeight(1)
      } else {
        Blank()
      }
      InkButton({
        label: $r('app.string.cancel'),
        variant: InkButtonVariant.QUIET,
        onTap: () => this.onCancel()
      })
      // Flow 3 (owner-kept row, 3:md-template-none): with no templates of your own the button starts a blank note.
      InkButton({
        label: this.templates.length === 0 && this.picked === BLANK ? $r('app.string.okr3_start_blank') :
          $r('app.string.f3_gallery_use'),
        variant: InkButtonVariant.PRIMARY,
        controlId: 'galleryUse',
        onTap: () => this.useTemplate()
      })
    }
    .width('100%')
    .padding({ top: Spacing.s2 })
  }

  @Builder
  categoryChip(label: ResourceStr, value: string) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(this.category === value ? this.c().onAccentContainer : this.c().onSurface)
      .padding(edges(Spacing.s3, Spacing.s3, 6, 6))
.responseRegion([{ x: 0, y: -8, width: '100%', height: 48 }, { x: 0, y: 0, width: '100%', height: '100%' }])
      .borderRadius(8)
      .backgroundColor(this.category === value ? this.c().accentContainer : this.c().surfaceRaised)
      .border(InkSelection.controlEdge(this.c(), this.category === value))
      .accessibilitySelected(this.category === value)
      .onClick(() => {
        this.category = value;
      })
  }

  @Builder
  templateCard(path: string, source: string) {
    Column({ space: 4 }) {
      Stack() {
        if (path === BLANK) {
          InkIcon({ path: IconPaths.plus, color: this.c().onSurfaceMuted, iconSize: 22 })
        } else {
          Column({ space: 5 }) {
            ForEach(templatePreview(source, 7), (l: PreviewLine, i: number) => {
              Row() {
                Column()
                  .width(`${Math.round(l.width * 100)}%`)
                  .height(l.kind === 'heading' ? 5 : (l.kind === 'table' ? 7 : 3))
                  .borderRadius(2)
                  .backgroundColor(l.kind === 'heading' ? this.c().onSurface : (l.kind === 'quote' || l.kind === 'table' ?
                    this.c().accentContainer : this.c().outline))
              }
              .width('100%')
            }, (l: PreviewLine, i: number) => `${i}`)
          }
          .width('100%')
          .height('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .aspectRatio(1.05)
      .padding(12)
      .borderRadius(12)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: this.picked === path ? 2.5 : 1, color: this.picked === path ? this.c().accent : this.c().outline })
      Text(path === BLANK ? $r('app.string.f3_gallery_blank') : this.nameOf(path))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.title)
        .fontColor(this.picked === path ? this.c().accent : this.c().onSurface)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(path === BLANK ? $r('app.string.f3_gallery_blank_line') : this.builtInAt(path)?.line ?? templateSummary(source))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .accessibilityGroup(true)
    .accessibilitySelected(this.picked === path)
    .onClick(() => {
      this.picked = path;
      this.makeDefault = path !== BLANK && path === this.folderDefault;
    })
  }

  @Builder
  sourcePanel() {
    Column({ space: Spacing.s3 }) {
      Row() {
        Text(this.picked === BLANK ? $r('app.string.f3_gallery_blank') : this.nameOf(this.picked))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
          .layoutWeight(1)
          .maxLines(1)
        Text(plural(getContext(this), $r('app.plural.f3_gallery_fields'), fieldCount(this.pickedSource())))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .padding(edges(6, 6, 2, 2))
          .borderRadius(6)
          .backgroundColor(this.c().surfaceRaised)
      }
      .width('100%')
      Scroll() {
        Text() {
          ForEach(markedParts(this.pickedSource()), (part: string, i: number) => {
            Span(i % 2 === 1 ? ` ${part} ` : part)
              .fontColor(i % 2 === 1 ? this.c().accent : this.c().onSurface)
              .fontWeight(i % 2 === 1 ? FontWeight.Bold : FontWeight.Normal)
          }, (part: string, i: number) => `${i}:${part}`)
        }
        .fontSize(12)
        .fontFamily('monospace')
        .lineHeight(20)
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline })
      .align(Alignment.TopStart)
      Text($r('app.string.f3_gallery_note', isolate(this.folderName)))
        .fontSize(TypeSize.caption)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
    }
    .width(280)
    .height('100%')
    .padding(Spacing.s3)
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceSunken)
    .id('gallerySource')
  }

  private nameOf(path: string): string {
    const t = this.templates.find((x: LibraryItem) => x.path === path);
    return t !== undefined ? t.name : this.builtInAt(path)?.name ?? '';
  }

  private builtInAt(path: string): BuiltInTemplate | undefined {
    return this.builtIns.find((t: BuiltInTemplate) => builtInPath(t, this.folderName) === path);
  }

  /** The paths of the templates and of the built-ins, for the category chips. */
  private allPaths(): string[] {
    return this.templates.map((t: LibraryItem) => t.path)
      .concat(this.builtIns.map((t: BuiltInTemplate) => builtInPath(t, this.folderName)));
  }

  /** A built-in category's chip in the app's language; its folder's name is the same in every language. */
  private categoryLabel(category: string): ResourceStr {
    switch (BUILT_IN_CATEGORIES.indexOf(category)) {
      case 0:
        return $r('app.string.okr3_tpl_study');
      case 1:
        return $r('app.string.okr3_tpl_work');
      case 2:
        return $r('app.string.okr3_tpl_personal');
      default:
        return category;
    }
  }

  private shownBuiltIns(): BuiltInTemplate[] {
    return this.builtIns.filter((t: BuiltInTemplate) => this.category.length === 0 || t.category === this.category);
  }

  /** A built-in becomes a file in the templates folder the first time it is used; false when it can't be written. */
  private keepBuiltIn(): boolean {
    const t = this.builtInAt(this.picked);
    const k = this.knowledge;
    if (t === undefined || k === undefined) {
      return true;
    }
    try {
      const item = writeBuiltIn(LibraryApi.of(getContext(this)), t, this.folderName);
      const src: Record<string, string> = {};
      Object.keys(this.sources).forEach((path: string) => {
        src[path] = this.sources[path];
      });
      src[item.path] = t.text;
      this.sources = src;
      this.builtIns = this.builtIns.filter((x: BuiltInTemplate) => x.id !== t.id);
      this.templates = k.templates();
      this.picked = item.path;
      bumpLibrary();
      return true;
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'built-in template failed: %{public}s', errorText(e));
      inkToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
      return false;
    }
  }

  private sourceOf(path: string): string {
    const s = this.sources[path];
    return s !== undefined ? s : '';
  }

  private pickedSource(): string {
    return this.picked === BLANK ? BLANK_SOURCE : this.sourceOf(this.picked);
  }

  private shownTemplates(): LibraryItem[] {
    return this.category.length === 0 ? this.templates :
      this.templates.filter((t: LibraryItem) => templateCategory(t.path, this.folderName) === this.category);
  }

  /** "Use template": keeps or clears the folder default, then asks the title. */
  private useTemplate(): void {
    if (!this.keepBuiltIn()) {
      return;
    }
    const path = this.picked === BLANK ? '' : this.picked;
    if (this.makeDefault && path !== this.folderDefault) {
      this.setFolderDefault(path);
    } else if (!this.makeDefault && path.length > 0 && path === this.folderDefault) {
      this.setFolderDefault('');
    }
    this.choose(this.picked);
  }

  @Builder
  listView() {
    InkSearchField({
      value: this.query,
      placeholder: $r('app.string.kn_search_templates'),
      controlId: 'templateSearch',
      editMenu: aiTextMenu(),
      onQuery: (v: string) => {
        this.query = v;
      }
    })
    if (this.templates.length === 0) {
      Column({ space: Spacing.s2 }) {
        InkIcon({ path: KIcons.template, color: this.c().onSurfaceMuted, iconSize: 32 })
        Text($r('app.string.kn_no_templates', isolate(this.folderName)))
          .fontSize(TypeSize.body)
          .fontColor(this.c().onSurfaceMuted)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
    } else {
      Text($r('app.string.kn_template_folder_hint'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
      List({ space: 2 }) {
        ForEach(this.visible(), (t: LibraryItem) => {
          ListItem() {
            Row({ space: Spacing.s3 }) {
              InkIcon({ path: KIcons.template, color: this.c().accent, iconSize: 20 })
              Column() {
                Text(t.name)
                  .fontSize(TypeSize.body)
                  .fontColor(this.c().onSurface)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (folderOf(t.path) !== this.folderName && folderOf(t.path).length > 0) {
                  Text(isolate(folderOf(t.path)))
                    .fontSize(TypeSize.footnote)
                    .fontColor(this.c().onSurfaceMuted)
                    .maxLines(1)
                }
                if (t.path === this.folderDefault) {
                  Text($r('app.string.kn_template_folder_default'))
                    .fontSize(TypeSize.footnote)
                    .fontColor(this.c().accent)
                    .maxLines(1)
                    .id('templateFolderDefault')
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              if (t.path === this.folderDefault) {
                InkIcon({ path: KIcons.check, color: this.c().accent, iconSize: 18 })
              }
            }
            .width('100%')
            .height(Size.hitTarget + Spacing.s2)
            .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
            .borderRadius(Radius.m)
            .onClick(() => this.choose(t.path))
            .bindContextMenu(this.defaultMenu(t.path), ResponseType.LongPress, inkContextMenu())
          }
        }, (t: LibraryItem) => t.path + (t.path === this.folderDefault ? '*' : ''))
      }
      .layoutWeight(1)
      .width('100%')
    }
  }

  @Builder
  defaultMenu(path: string) {
    Menu() {
      if (path === this.folderDefault) {
        MenuItem({ content: $r('app.string.kn_template_stop_for_folder') })
          .onClick(() => this.setFolderDefault(''))
      } else {
        MenuItem({ content: $r('app.string.kn_template_use_for_folder') })
          .onClick(() => this.setFolderDefault(path))
      }
    }
  }

  @Builder
  titleView() {
    Text($r('app.string.kn_new_note_title'))
      .fontSize(TypeSize.headline)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurface)
    InkTextField({
      value: this.title,
      placeholder: $r('app.string.kn_untitled'),
      focusFirst: true,
      controlId: 'templateTitle',
      editMenu: aiTextMenu(),
      onValue: (v: string) => {
        this.title = v;
      },
      onDone: () => this.confirmTitle()
    })
      .width('100%')
    this.actions($r('app.string.kn_create'), () => this.confirmTitle())
  }

  @Builder
  promptView() {
    Text(this.promptQuestion)
      .fontSize(TypeSize.headline)
      .fontWeight(FontWeights.headline)
      .fontColor(this.c().onSurface)
      .width('100%')
    if (this.promptOptions.length > 0) {
      List({ space: 2 }) {
        ForEach(this.promptOptions, (o: string) => {
          ListItem() {
            Text(o)
              .fontSize(TypeSize.body)
              .fontColor(this.c().onSurface)
              .width('100%')
              .height(Size.hitTarget)
              .padding(edges(Spacing.s3, Spacing.s3, 0, 0))
              .borderRadius(Radius.m)
              .backgroundColor(this.c().surfaceRaised)
              .onClick(() => this.answerPrompt(o))
          }
        }, (o: string) => o)
      }
      .layoutWeight(1)
      .width('100%')
    } else {
      InkTextField({
        value: this.answer,
        focusFirst: true,
        controlId: 'templatePrompt',
        editMenu: aiTextMenu(),
        onValue: (v: string) => {
          this.answer = v;
        },
        onDone: () => this.answerPrompt(this.answer)
      })
        .width('100%')
      this.actions($r('app.string.kn_continue'), () => this.answerPrompt(this.answer))
    }
  }

  @Builder
  actions(confirm: Resource, onConfirm: () => void) {
    Row({ space: Spacing.s2 }) {
      Blank()
      InkButton({
        label: $r('app.string.cancel'),
        variant: InkButtonVariant.QUIET,
        onTap: () => this.onCancel()
      })
      InkButton({
        label: confirm,
        variant: InkButtonVariant.PRIMARY,
        controlId: 'templateConfirm',
        onTap: onConfirm
      })
    }
    .width('100%')
  }

  /** The folder of the new note, or of the note a template goes into. */
  private targetFolder(): string {
    return this.mode === 'create' ? this.parent : folderOf(this.notePath);
  }

  private setFolderDefault(path: string): void {
    const k = this.knowledge;
    if (k === undefined) {
      return;
    }
    try {
      k.setFolderTemplate(this.targetFolder(), path);
      this.folderDefault = k.folderTemplate(this.targetFolder());
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'folder template failed: %{public}s', errorText(e));
    }
  }

  private visible(): LibraryItem[] {
    const q = this.query.trim().toLowerCase();
    return q.length === 0 ? this.templates : this.templates.filter((t: LibraryItem) =>
      t.name.toLowerCase().indexOf(q) >= 0);
  }

  private choose(path: string): void {
    this.chosen = path;
    this.answers = {};
    if (this.mode === 'create') {
      this.askTitle = true;
      return;
    }
    this.run();
  }

  private confirmTitle(): void {
    this.askTitle = false;
    this.run();
  }

  private answerPrompt(value: string): void {
    this.answers[this.promptKey] = value;
    this.promptKey = '';
    this.answer = '';
    this.run();
  }

  private context(): TemplateContext {
    const isCreate = this.mode === 'create';
    return {
      title: isCreate ? this.title.trim() : this.noteTitle,
      folder: isCreate ? this.parent : folderOf(this.notePath),
      nowMs: Date.now(),
      lang: langOf(AppSettings.languageTag()),
      // Reading the pasteboard needs the paste control on HarmonyOS; {{clipboard}} stays empty.
      clipboard: '',
      answers: this.answers
    };
  }

  /** Expands; asks the next prompt when there is one, else finishes. */
  private run(): void {
    const k = this.knowledge;
    if (k === undefined || this.chosen.length === 0) {
      return;
    }
    try {
      const ctx = this.context();
      if (this.chosen === BLANK) {
        const title = ctx.title.length > 0 ? ctx.title : getContext(this).resourceManager.getStringSync($r('app.string.kn_untitled').id);
        const item = k.library().createNote(this.parent, title);
        bumpLibrary();
        this.onCreated(item);
        return;
      }
      const r = k.expandTemplate(this.chosen, ctx);
      const next: TemplatePrompt | undefined = r.prompts.length > 0 ? r.prompts[0] : undefined;
      if (next !== undefined) {
        this.promptKey = next.key;
        this.promptQuestion = next.question;
        this.promptOptions = next.options;
        return;
      }
      if (this.mode === 'create') {
        const item = k.createNoteFromTemplate(this.parent, ctx.title, this.chosen, ctx);
        bumpLibrary();
        this.onCreated(item);
      } else {
        this.onInserted(r);
      }
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'template failed: %{public}s', errorText(e));
      this.onCancel();
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
