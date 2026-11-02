// SPDX-License-Identifier: GPL-3.0-or-later

import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem, TemplateContext, TemplatePrompt, TemplateResult } from 'libinkstead_ohos.so';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { edges, folderOf, isolate } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { langOf } from './Dates';
import { KIcons } from './KnowledgeIcons';
import { Knowledge } from './KnowledgeCore';
import { inkContextMenu } from '../design/SheetStyle';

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
  }

  build() {
    Column({ space: Spacing.s2 }) {
      if (this.promptKey.length > 0) {
        this.promptView()
      } else if (this.askTitle) {
        this.titleView()
      } else {
        this.listView()
      }
    }
    .width('100%')
    .height('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s4))
    .backgroundColor(this.c().surface)
  }

  @Builder
  listView() {
    Search({ value: this.query, placeholder: $r('app.string.kn_search_templates') })
      .width('100%')
      .onChange((v: string) => {
        this.query = v;
      })
      .id('templateSearch')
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
    TextInput({ text: this.title, placeholder: $r('app.string.kn_untitled') })
      .width('100%')
      .defaultFocus(true)
      .onChange((v: string) => {
        this.title = v;
      })
      .onSubmit(() => this.confirmTitle())
      .id('templateTitle')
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
      TextInput({ text: this.answer })
        .width('100%')
        .defaultFocus(true)
        .onChange((v: string) => {
          this.answer = v;
        })
        .onSubmit(() => this.answerPrompt(this.answer))
        .id('templatePrompt')
      this.actions($r('app.string.kn_continue'), () => this.answerPrompt(this.answer))
    }
  }

  @Builder
  actions(confirm: Resource, onConfirm: () => void) {
    Row({ space: Spacing.s2 }) {
      Blank()
      Button($r('app.string.cancel'), { type: ButtonType.Capsule })
        .backgroundColor(Color.Transparent)
        .fontColor(this.c().accent)
        .onClick(() => this.onCancel())
      Button(confirm, { type: ButtonType.Capsule })
        .backgroundColor(this.c().accent)
        .fontColor(this.c().onAccent)
        .onClick(onConfirm)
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
