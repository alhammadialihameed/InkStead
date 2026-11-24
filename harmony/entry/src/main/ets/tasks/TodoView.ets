// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { bumpLibrary } from '../common/Breakpoints';
import { edges } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { errorText } from '../core/CoreBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize, Motion } from '../design/Tokens';
import { daysBetween, isIsoDate, isoOfMs, shortDateLabel } from '../knowledge/Dates';
import { DeviceStore } from '../knowledge/DeviceStore';
import { KIcons } from '../knowledge/KnowledgeIcons';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { KnowledgeDefaults, KnowledgeKeys, settingBool, settingString } from '../knowledge/KnowledgeSettings';
import { spanColor, TxtSourceView } from '../knowledge/TxtSourceView';
import { ReminderScheduler } from './ReminderScheduler';
import {
  completeToken,
  groupTodo,
  parseTodo,
  replaceTodoLine,
  TodoGroup,
  TodoTask,
  todoTokens,
  TokenQuery,
  tokenQueryAt,
  uncompleteTodo
} from './TodoTxt';
import { inkMenu } from '../design/SheetStyle';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkCheckbox } from 'inkdesign';

class GroupChoice {
  id: string;
  label: Resource;

  constructor(id: string, label: Resource) {
    this.id = id;
    this.label = label;
  }
}

const GROUPS: GroupChoice[] = [
  new GroupChoice('priority', $r('app.string.kn_by_priority')),
  new GroupChoice('project', $r('app.string.kn_by_project')),
  new GroupChoice('context', $r('app.string.kn_by_context')),
  new GroupChoice('due', $r('app.string.kn_by_due')),
  new GroupChoice('file', $r('app.string.kn_by_file'))
];

/** A word of a todo.txt description, colored by what it is. */
class Word {
  text: string;
  kind: string;
  key: string;

  constructor(text: string, kind: string, key: string) {
    this.text = text;
    this.kind = kind;
    this.key = key;
  }
}

function wordsOf(t: TodoTask): Word[] {
  return t.text.split(' ').map((w: string, i: number): Word => {
    let kind = '';
    if (w.startsWith('+') && w.length > 1) {
      kind = 'project';
    } else if (w.startsWith('@') && w.length > 1) {
      kind = 'context';
    } else if (/^[^\s:]+:[^\s:]/.test(w) && !/^https?:/.test(w)) {
      kind = 'keyvalue';
    }
    return new Word(i === 0 ? w : ` ${w}`, kind, `${i}`);
  });
}

/**
 * todo.txt (LRN-13): a list grouped by priority, project, context, due date or file order, with
 * completion (rec: makes the next one, Simpletask style), archive to done.txt, future tasks
 * hidden until their t: date, and an input bar that completes +projects and @contexts. "Text"
 * shows the file itself with highlighting.
 */
@Component
export struct TodoView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.libraryVersion') @Watch('reload') libraryVersion: number = 0;
  @Prop path: string = '';

  @State asText: boolean = false;
  @State groupBy: string = 'priority';
  @State hideFuture: boolean = true;
  @State groups: TodoGroup[] = [];
  @State input: string = '';
  @State suggestions: string[] = [];
  @State textEpoch: number = 0;
  private tasks: TodoTask[] = [];
  private query: TokenQuery | undefined = undefined;
  private inputController: TextInputController = new TextInputController();
  private today: string = '';

  aboutToAppear(): void {
    this.today = isoOfMs(Date.now());
    const k = Knowledge.of(getContext(this));
    if (this.path.length === 0) {
      this.path = settingString(k.library(), KnowledgeKeys.TODO_PATH, KnowledgeDefaults.TODO_PATH);
    }
    this.hideFuture = settingBool(k.library(), KnowledgeKeys.TODO_HIDE_FUTURE, true);
    this.groupBy = DeviceStore.get(getContext(this), 'todo.groupBy', 'priority');
    this.asText = DeviceStore.get(getContext(this), 'todo.view', 'list') === 'text';
    this.reload();
  }

  reload(): void {
    try {
      const text = Knowledge.of(getContext(this)).openText(this.path).text();
      this.tasks = parseTodo(text);
    } catch (e) {
      this.tasks = [];
    }
    this.groups = groupTodo(this.tasks, this.groupBy, this.today, this.hideFuture);
  }

  build() {
    Column() {
      this.toolBar()
      if (this.asText) {
        TxtSourceView({
          path: this.path,
          kind: 'todo',
          onChanged: () => {
            bumpLibrary();
            ReminderScheduler.sync(getContext(this) as common.UIAbilityContext);
          }
        })
      } else {
        if (this.groups.length === 0) {
          Text($r('app.string.kn_todo_empty'))
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurfaceMuted)
            .textAlign(TextAlign.Center)
            .width('100%')
            .layoutWeight(1)
        } else {
          List() {
            ForEach(this.groups, (g: TodoGroup) => {
              ListItemGroup({ header: this.groupHeader(g) }) {
                ForEach(g.tasks, (t: TodoTask) => {
                  ListItem() {
                    this.row(t)
                  }
                }, (t: TodoTask) => `${t.line}:${t.raw}`)
              }
            }, (g: TodoGroup) => `${g.key}:${g.tasks.length}`)
          }
          .sticky(StickyStyle.Header)
          .layoutWeight(1)
          .width('100%')
          .padding(edges(Spacing.s4, Spacing.s4, 0, Spacing.s4))
        }
        this.inputBar()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  toolBar() {
    Row({ space: Spacing.s2 }) {
      Row() {
        this.segment($r('app.string.kn_list'), !this.asText, () => this.setText(false))
        this.segment($r('app.string.kn_text'), this.asText, () => this.setText(true))
      }
      .borderRadius(Radius.full)
      .backgroundColor(this.c().surfaceSunken)
      .padding(2)
      Blank()
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: KIcons.list, color: this.c().onSurface, iconSize: 22 })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.kn_group_by'))
      .bindMenu(this.groupMenu(), inkMenu())
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: KIcons.archive, color: this.c().onSurface, iconSize: 22 })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.kn_archive_done'))
      .onClick(() => this.archive())
      .id('todoArchive')
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s2))
  }

  @Builder
  segment(label: Resource, on: boolean, action: () => void) {
    Text(label)
      .fontSize(TypeSize.subhead)
      .fontColor(on ? this.c().onSurface : this.c().onSurfaceMuted)
      .fontWeight(on ? FontWeights.title : FontWeights.body)
      .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
      .borderRadius(Radius.full)
      .backgroundColor(on ? this.c().surfaceRaised : Color.Transparent)
      .onClick(action)
  }

  @Builder
  groupMenu() {
    Menu() {
      ForEach(GROUPS, (g: GroupChoice) => {
        MenuItem({ content: g.label })
          .selected(this.groupBy === g.id)
          .selectIcon(true)
          .onClick(() => {
            this.groupBy = g.id;
            DeviceStore.put(getContext(this), 'todo.groupBy', g.id);
            this.reload();
          })
      }, (g: GroupChoice) => g.id)
      MenuItem({ content: $r('app.string.kn_hide_future') })
        .selected(this.hideFuture)
        .selectIcon(true)
        .onClick(() => {
          this.hideFuture = !this.hideFuture;
          this.reload();
        })
    }
  }

  @Builder
  groupHeader(g: TodoGroup) {
    Text(this.groupLabel(g.key))
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.c().onSurfaceMuted)
      .width('100%')
      .padding(edges(0, 0, Spacing.s3, Spacing.s1))
      .backgroundColor(this.c().surface)
  }

  @Builder
  row(t: TodoTask) {
    Row({ space: Spacing.s3 }) {
      InkCheckbox({
        isOn: t.done,
        label: t.text,
        onToggle: (on: boolean) => this.toggle(t, on)
      })
      if (t.priority.length > 0) {
        Text(t.priority)
          .fontSize(TypeSize.caption)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onAccent)
          .backgroundColor(spanColor('priority', t.priority.charCodeAt(0) - 65, this.c()))
          .borderRadius(Radius.s)
          .padding(edges(Spacing.s1, Spacing.s1, 0, 0))
      }
      Column({ space: 2 }) {
        Text() {
          ForEach(wordsOf(t), (w: Word) => {
            Span(w.text)
              .fontColor(w.kind.length > 0 ? spanColor(w.kind, 0, this.c()) :
                (t.done ? this.c().onSurfaceMuted : this.c().onSurface))
              .decoration({ type: t.done ? TextDecorationType.LineThrough : TextDecorationType.None })
          }, (w: Word) => w.key)
        }
        .fontSize(TypeSize.body)
        .maxLines(3)
        if (t.due().length > 0) {
          Text(shortDateLabel(t.due(), AppSettings.languageTag()))
            .fontSize(TypeSize.caption)
            .fontColor(this.isOverdue(t) ? this.c().danger : this.c().onSurfaceMuted)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .direction(Direction.Ltr)
  }

  @Builder
  inputBar() {
    Column({ space: Spacing.s1 }) {
      if (this.suggestions.length > 0) {
        Scroll() {
          Row({ space: Spacing.s2 }) {
            ForEach(this.suggestions, (s: string) => {
              Text(s)
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().accent)
                .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1, Spacing.s1))
                .borderRadius(Radius.full)
                .backgroundColor(this.c().accentContainer)
                .onClick(() => this.complete(s))
            }, (s: string) => s)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }
      Row({ space: Spacing.s2 }) {
        TextInput({ text: this.input, placeholder: $r('app.string.kn_todo_hint'), controller: this.inputController })
          .editMenuOptions(aiTextMenu())
          .layoutWeight(1)
          .height(Size.hitTarget)
          .direction(Direction.Ltr)
          .onChange((v: string) => this.onInput(v))
          .onSubmit(() => this.add())
          .id('todoInput')
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: KIcons.check, color: this.c().onAccent, iconSize: 20 })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(this.c().accent)
        .enabled(this.input.trim().length > 0)
        .accessibilityText($r('app.string.kn_add'))
        .onClick(() => this.add())
      }
      .width('100%')
    }
    .width('100%')
    .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s3))
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: { top: 1 }, color: this.c().outline })
  }

  private groupLabel(key: string): ResourceStr {
    if (key === '~done') {
      return $r('app.string.kn_completed');
    }
    if (key.length === 0) {
      return this.groupBy === 'file' ? '' : $r('app.string.kn_none');
    }
    if (this.groupBy === 'priority') {
      return `(${key})`;
    }
    if (this.groupBy === 'due' && isIsoDate(key)) {
      return shortDateLabel(key, AppSettings.languageTag());
    }
    return key;
  }

  private isOverdue(t: TodoTask): boolean {
    const d = t.due();
    return !t.done && isIsoDate(d) && daysBetween(this.today, d) < 0;
  }

  private setText(on: boolean): void {
    this.asText = on;
    DeviceStore.put(getContext(this), 'todo.view', on ? 'text' : 'list');
    if (!on) {
      this.reload();
    }
  }

  private onInput(v: string): void {
    this.input = v;
    const caret = v.length;
    const q = tokenQueryAt(v, caret);
    this.query = q;
    if (q === undefined) {
      this.suggestions = [];
      return;
    }
    const all = todoTokens(this.tasks, q.sigil);
    const prefix = q.prefix.toLowerCase();
    this.suggestions = all.filter((t: string) => t.toLowerCase().startsWith(prefix) && t.toLowerCase() !== prefix)
      .slice(0, 8);
  }

  private complete(value: string): void {
    const q = this.query;
    if (q === undefined) {
      return;
    }
    this.input = completeToken(this.input, q, value, this.input.length);
    this.suggestions = [];
    this.query = undefined;
  }

  private add(): void {
    const text = this.input.trim();
    if (text.length === 0) {
      return;
    }
    try {
      Knowledge.of(getContext(this)).todoAdd(this.path, text);
      this.input = '';
      this.suggestions = [];
      this.changed();
    } catch (e) {
      this.fail(e);
    }
  }

  private toggle(t: TodoTask, on: boolean): void {
    const k = Knowledge.of(getContext(this));
    try {
      if (on && !t.done) {
        k.todoComplete(this.path, t.line);
      } else if (!on && t.done) {
        const note = k.openText(this.path);
        note.setText(replaceTodoLine(note.text(), t.line, [uncompleteTodo(t.raw)]));
        note.save();
      }
      this.changed();
    } catch (e) {
      this.fail(e);
    }
  }

  private archive(): void {
    const k = Knowledge.of(getContext(this));
    try {
      const done = settingString(k.library(), KnowledgeKeys.TODO_DONE_PATH, KnowledgeDefaults.DONE_PATH);
      const n = k.todoArchive(this.path, done);
      this.changed();
      promptAction.showToast({ message: $r('app.string.kn_archived', n), duration: Motion.toastHold });
    } catch (e) {
      this.fail(e);
    }
  }

  private changed(): void {
    bumpLibrary();
    this.reload();
    ReminderScheduler.sync(getContext(this) as common.UIAbilityContext);
  }

  private fail(e: Object): void {
    hilog.error(0x0000, 'Inkstead', 'todo.txt change failed: %{public}s', errorText(e));
    try {
      promptAction.showToast({ message: $r('app.string.toast_failed'), duration: Motion.toastHold });
    } catch (err) {
      // Nothing more to do.
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
