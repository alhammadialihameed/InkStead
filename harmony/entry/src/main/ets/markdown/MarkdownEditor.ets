// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { KeyboardAvoidMode, LengthMetrics, promptAction } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LibraryItem, MdSpan, NoteProperty } from 'libinkstead_ohos.so';
import { AppSettings, NoteView } from '../common/AppSettings';
import { Breakpoints, bumpLibrary } from '../common/Breakpoints';
import { edges, firstStrongIsRtl, folderOf, isolate } from '../common/Format';
import { InkIcon } from '../components/InkIcon';
import { NamePrompt } from '../components/Overlays';
import { ReadingFont } from '../design/ReadingFont';
import { appLibrary, errorText, libraryRootPath, markdownHtml, markdownSpans, noteProperties } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { SyncCenter } from '../core/SyncCenter';
import { concerns, shiftCaret } from '../core/SyncModel';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import {
  activeRangeAt,
  ActiveRange,
  EditorMode,
  LineEdit,
  LinkQuery,
  linkUrl,
  openLinkQuery,
  OutlineEntry,
  outlineOf,
  propertyText,
  RunStyle,
  StyleRun,
  styleRuns,
  togglePrefix,
  wikiTarget,
  wrapSelection
} from './MdRuns';
import { NoteInfo } from './NoteInfo';
import { NoteSession } from './NoteSession';
import { parseReadingLink, ReadingLink, readingDocument } from './ReadingPage';

const RESTYLE_DELAY_MS = 150;
const INFO_WIDTH = 320;
const READABLE_WIDTH = 720;
const PICKER_LIMIT = 8;
const HIDDEN_COLOR = '#00000000';

/** A button of the formatting bar. */
class FormatAction {
  id: string;
  label: string;
  hint: Resource;

  constructor(id: string, label: string, hint: Resource) {
    this.id = id;
    this.label = label;
    this.hint = hint;
  }
}

const FORMAT_ACTIONS: FormatAction[] = [
  new FormatAction('h1', 'H1', $r('app.string.fmt_heading1')),
  new FormatAction('h2', 'H2', $r('app.string.fmt_heading2')),
  new FormatAction('h3', 'H3', $r('app.string.fmt_heading3')),
  new FormatAction('bold', 'B', $r('app.string.fmt_bold')),
  new FormatAction('italic', 'I', $r('app.string.fmt_italic')),
  new FormatAction('strike', 'S', $r('app.string.fmt_strike')),
  new FormatAction('highlight', '==', $r('app.string.fmt_highlight')),
  new FormatAction('code', '`', $r('app.string.fmt_code')),
  new FormatAction('wikilink', '[[ ]]', $r('app.string.fmt_wikilink')),
  new FormatAction('link', '( )', $r('app.string.fmt_link')),
  new FormatAction('task', '☐', $r('app.string.fmt_task')),
  new FormatAction('bullet', '•', $r('app.string.fmt_bullet')),
  new FormatAction('numbered', '1.', $r('app.string.fmt_numbered')),
  new FormatAction('quote', '❝', $r('app.string.fmt_quote'))
];

/**
 * The Markdown editor (MD-01, flow 3 prototype): source and live views on a RichEditor styled
 * from the core's markdown_spans, and a reading view in a Web component from markdown_html.
 * Wikilinks open or create notes, `[[` opens a note picker, the info panel shows properties,
 * the outline, backlinks and unlinked mentions.
 */
@Component
export struct MarkdownEditor {
  @StorageProp('inkstead.colorMode') @Watch('onLook') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.rtl') @Watch('onLook') layoutRtl: boolean = false;
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.SM;
  @StorageProp('inkstead.backgroundAt') @Watch('onBackground') backgroundAt: number = 0;
  @Prop @Watch('onPathChange') notePath: string = '';
  /** Line to put the cursor on after opening (from search), or -1. */
  @Prop initialLine: number = -1;
  onClose: () => void = () => {
  };
  onOpenNote: (path: string, line: number) => void = () => {
  };
  onOpenTag: (tag: string) => void = () => {
  };
  onRenamed: (path: string) => void = () => {
  };

  @State mode: NoteView = 'live';
  @State title: string = '';
  @State contextLine: string = '';
  @State loaded: boolean = false;
  @State canUndo: boolean = false;
  @State canRedo: boolean = false;
  @State infoOpen: boolean = false;
  @State infoSheet: boolean = false;
  @State props: NoteProperty[] = [];
  @State outlineEntries: OutlineEntry[] = [];
  @State pickerItems: LibraryItem[] = [];
  @State pickerQuery: string = '';
  @State pickerOpen: boolean = false;
  @State renaming: boolean = false;

  private session: NoteSession = new NoteSession();
  private rich: RichEditorStyledStringController = new RichEditorStyledStringController();
  private web: webview.WebviewController = new webview.WebviewController();
  private richReady: boolean = false;
  private webReady: boolean = false;
  private spans: MdSpan[] = [];
  private active: ActiveRange = new ActiveRange(0, 0);
  private restyleTimer: number = -1;
  private applying: boolean = false;
  private linkQuery: LinkQuery | undefined = undefined;
  /** Caret to restore when the editor is rebuilt after a view change, or -1. */
  private resumeCaret: number = -1;
  private remoteListener: number = -1;

  aboutToAppear(): void {
    try {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'keyboard avoid mode: %{public}s', errorText(e));
    }
    this.load();
    this.remoteListener = SyncCenter.addDocumentListener((path: string) => this.onRemoteChange(path));
  }

  aboutToDisappear(): void {
    SyncCenter.removeDocumentListener(this.remoteListener);
    clearTimeout(this.restyleTimer);
    this.session.close();
    try {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
    } catch (e) {
      // Nothing to restore.
    }
  }

  onPathChange(): void {
    if (this.notePath !== this.session.path) {
      this.load();
    }
  }

  onBackground(): void {
    this.session.saveNow();
  }

  onLook(): void {
    this.refresh(false);
  }

  private load(): void {
    const lib = appLibrary(getContext(this));
    this.loaded = this.session.open(lib, this.notePath);
    this.title = this.session.title;
    this.contextLine = folderOf(this.session.path);
    this.mode = AppSettings.viewFor(this.notePath);
    this.pickerOpen = false;
    this.resumeCaret = -1;
    LibraryApi.of(getContext(this)).markOpened(this.notePath);
    SyncCenter.setPosition(this.session.path, undefined);
    this.refresh(true);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.titleBar()
        Divider().color(this.c().outline)
        Row() {
          Column() {
            if (!this.loaded) {
              Text($r('app.string.note_open_failed'))
                .fontSize(TypeSize.body)
                .fontColor(this.c().onSurfaceMuted)
                .width('100%')
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
            } else {
              if (this.mode !== 'source' && this.props.length > 0) {
                this.propertiesBlock()
              }
              if (this.mode === 'reading') {
                this.readingView()
              } else {
                this.textEditor()
                if (this.pickerOpen) {
                  this.linkPicker()
                }
                this.formatBar()
              }
            }
          }
          .layoutWeight(1)
          .height('100%')

          if (this.usesSidePanel() && this.infoOpen) {
            Divider().vertical(true).color(this.c().outline)
            Column() {
              this.infoPanel()
            }
            .width(INFO_WIDTH)
            .height('100%')
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surface)
      .bindSheet($$this.infoSheet, this.infoPanel(), {
        height: SheetSize.LARGE,
        backgroundColor: this.c().surface,
        onDisappear: () => {
          this.infoSheet = false;
        }
      })

      if (this.renaming) {
        NamePrompt({
          heading: $r('app.string.rename'),
          initial: this.title,
          confirmLabel: $r('app.string.rename'),
          onDone: (name: string) => this.rename(name),
          onCancel: () => {
            this.renaming = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  // Title bar: back, context line and title; undo, redo, view, info, more.

  @Builder
  titleBar() {
    Row({ space: Spacing.s1 }) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.back'))
      .onClick(() => this.close())
      .id('noteBack')

      Column() {
        Text(this.contextLine.length > 0 ? isolate(this.contextLine) : $r('app.string.all_notes'))
          .fontSize(TypeSize.caption)
          .fontColor(this.c().onSurfaceMuted)
          .maxLines(1)
        Text(this.title)
          .fontSize(TypeSize.headline)
          .fontWeight(FontWeights.headline)
          .fontFamily(ReadingFont.family(FontWeights.headline, false))
          .fontColor(this.c().onSurface)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .onClick(() => {
            this.renaming = true;
          })
          .id('noteTitle')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ start: LengthMetrics.vp(Spacing.s2) })

      this.barButton(IconPaths.undo, $r('app.string.undo'), 'noteUndo', this.canUndo && this.mode !== 'reading',
        () => this.undoRedo(true))
      this.barButton(IconPaths.redo, $r('app.string.redo'), 'noteRedo', this.canRedo && this.mode !== 'reading',
        () => this.undoRedo(false))

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: this.modeIcon(), color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.note_view'))
      .bindMenu(this.viewMenu())
      .keyboardShortcut('e', [ModifierKey.CTRL], () => {
        this.setMode(this.mode === 'source' ? 'live' : 'source');
      })
      .id('noteViewMenu')

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.info, color: this.infoOpen ? this.c().onAccentContainer : this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(this.infoOpen ? this.c().accentContainer : Color.Transparent)
      .accessibilityText($r('app.string.note_info'))
      .onClick(() => this.toggleInfo())
      .id('noteInfoButton')

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.more, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.more'))
      .bindMenu(this.moreMenu())
      .id('noteMore')
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
  }

  @Builder
  barButton(icon: string, label: Resource, id: string, enabled: boolean, action: () => void) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      InkIcon({ path: icon, color: enabled ? this.c().onSurface : this.c().outlineStrong })
    }
    .width(Size.hitTarget)
    .height(Size.hitTarget)
    .enabled(enabled)
    .backgroundColor(Color.Transparent)
    .accessibilityText(label)
    .onClick(action)
    .id(id)
  }

  @Builder
  viewMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.view_live') })
        .selected(this.mode === 'live')
        .selectIcon(true)
        .onClick(() => this.setMode('live'))
      MenuItem({ content: $r('app.string.view_source') })
        .selected(this.mode === 'source')
        .selectIcon(true)
        .onClick(() => this.setMode('source'))
      MenuItem({ content: $r('app.string.view_reading') })
        .selected(this.mode === 'reading')
        .selectIcon(true)
        .onClick(() => this.setMode('reading'))
    }
  }

  @Builder
  moreMenu() {
    Menu() {
      MenuItem({ content: $r('app.string.rename') })
        .onClick(() => {
          this.renaming = true;
        })
      MenuItem({ content: $r('app.string.move_to_trash') })
        .onClick(() => this.trashNote())
    }
  }

  // Body

  @Builder
  propertiesBlock() {
    Column({ space: Spacing.s1 }) {
      ForEach(this.props, (p: NoteProperty) => {
        Row({ space: Spacing.s3 }) {
          Text(p.key)
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .width(120)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(propertyText(p))
            .fontSize(TypeSize.footnote)
            .fontColor(p.key === 'tags' ? this.c().accent : this.c().onSurface)
            .layoutWeight(1)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
      }, (p: NoteProperty) => `${p.key}=${p.value}`)
    }
    .width('100%')
    .constraintSize({ maxWidth: READABLE_WIDTH })
    .padding(Spacing.s3)
    .margin(edges(Spacing.s4, Spacing.s4, Spacing.s3, 0))
    .borderRadius(Radius.m)
    .backgroundColor(this.c().surfaceSunken)
    .accessibilityText($r('app.string.properties'))
    .id('propertiesBlock')
  }

  @Builder
  textEditor() {
    RichEditor({ controller: this.rich })
      .width('100%')
      .constraintSize({ maxWidth: READABLE_WIDTH })
      .layoutWeight(1)
      .padding(edges(Spacing.s6, Spacing.s6, Spacing.s4, Spacing.s4))
      .placeholder($r('app.string.note_placeholder'), {
        fontColor: this.c().onSurfaceMuted,
        font: { size: TypeSize.mdBody, family: ReadingFont.REGULAR }
      })
      .caretColor(this.c().accent)
      .selectedBackgroundColor(this.c().accentContainer)
      .copyOptions(CopyOptions.LocalDevice)
      .enableDataDetector(false)
      .onReady(() => {
        // The editor is rebuilt when the view changes; listen again on each new one.
        this.rich.onContentChanged({
          onWillChange: (value: StyledStringChangeValue) => this.onWillChange(value),
          onDidChange: (before: TextRange, after: TextRange) => this.onDidChange(after)
        });
        this.richReady = true;
        this.applyStyledText(this.resumeCaret >= 0 ? this.resumeCaret : this.initialCaret());
      })
      .onSelectionChange((range: RichEditorRange) => this.onCaretMoved(range.start ?? 0))
      .id('noteEditor')
  }

  @Builder
  readingView() {
    Web({ src: '', controller: this.web })
      .width('100%')
      .layoutWeight(1)
      .javaScriptAccess(false)
      .domStorageAccess(false)
      .fileAccess(true)
      .imageAccess(true)
      .onlineImageAccess(false)
      .backgroundColor(this.c().surface)
      .onControllerAttached(() => {
        this.webReady = true;
        this.loadReading();
      })
      .onLoadIntercept((event: OnLoadInterceptEvent) => {
        const url = event.data.getRequestUrl();
        if (url.startsWith('data:') || url.startsWith('file://') || url.startsWith('about:')) {
          return false;
        }
        const link = parseReadingLink(url);
        if (link !== undefined) {
          this.followReadingLink(link);
        }
        return true;
      })
      .id('noteReading')
  }

  @Builder
  formatBar() {
    Scroll() {
      Row({ space: Spacing.s1 }) {
        ForEach(FORMAT_ACTIONS, (a: FormatAction) => {
          Button(a.label, { type: ButtonType.Normal, stateEffect: true })
            .fontSize(TypeSize.callout)
            .fontWeight(a.id === 'bold' ? FontWeights.title : FontWeights.callout)
            .fontStyle(a.id === 'italic' ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(this.c().onSurface)
            .backgroundColor(Color.Transparent)
            .borderRadius(Radius.m)
            .height(Size.hitTarget)
            .constraintSize({ minWidth: Size.hitTarget })
            .accessibilityText(a.hint)
            .onClick(() => this.format(a.id))
            .id(`fmt-${a.id}`)
        }, (a: FormatAction) => a.id)
      }
      .padding(edges(Spacing.s2, Spacing.s2, 0, 0))
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(Size.hitTarget + Spacing.s2)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: { top: 1 }, color: this.c().outline })
    .id('formatBar')
  }

  @Builder
  linkPicker() {
    Column() {
      Text($r('app.string.link_to_note'))
        .fontSize(TypeSize.footnote)
        .fontWeight(FontWeights.caption)
        .fontColor(this.c().onSurfaceMuted)
        .width('100%')
        .padding(edges(Spacing.s4, Spacing.s4, Spacing.s2, Spacing.s1))
      ForEach(this.pickerItems, (item: LibraryItem) => {
        Row({ space: Spacing.s2 }) {
          Text(item.name)
            .fontSize(TypeSize.body)
            .fontColor(this.c().onSurface)
            .maxLines(1)
            .layoutWeight(1)
          Text(isolate(item.parent))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .maxLines(1)
        }
        .width('100%')
        .height(Size.hitTarget)
        .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
        .onClick(() => this.pickLink(item.name))
      }, (item: LibraryItem) => item.path)
      if (this.pickerQuery.trim().length > 0 &&
        !this.pickerItems.some((i: LibraryItem) => i.name.toLowerCase() === this.pickerQuery.trim().toLowerCase())) {
        Text($r('app.string.create_note_named', this.pickerQuery.trim()))
          .fontSize(TypeSize.body)
          .fontColor(this.c().accent)
          .width('100%')
          .height(Size.hitTarget)
          .padding(edges(Spacing.s4, Spacing.s4, 0, 0))
          .onClick(() => this.pickLink(this.pickerQuery.trim()))
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: READABLE_WIDTH })
    .borderRadius(Radius.l)
    .backgroundColor(this.c().surfaceRaised)
    .border({ width: 1, color: this.c().outline })
    .margin(Spacing.s2)
    .id('linkPicker')
  }

  @Builder
  infoPanel() {
    NoteInfo({
      notePath: this.session.path,
      noteTitle: this.title,
      properties: this.props,
      outlineEntries: this.outlineEntries,
      onJump: (offset: number) => this.jumpTo(offset),
      onOpenNote: (path: string, line: number) => {
        this.infoSheet = false;
        this.onOpenNote(path, line);
      }
    })
  }

  // Text and styling

  /** Re-reads spans and properties, then restyles the editor or reloads the reading view. */
  private refresh(fromLoad: boolean): void {
    const text = this.session.text;
    this.spans = markdownSpans(text);
    this.props = noteProperties(text);
    this.outlineEntries = outlineOf(text, this.spans);
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    if (this.mode === 'reading') {
      this.loadReading();
    } else if (this.richReady) {
      const caret = fromLoad ? this.initialCaret() : this.rich.getCaretOffset();
      this.applyStyledText(caret);
    }
  }

  private initialCaret(): number {
    if (this.initialLine < 0) {
      return 0;
    }
    const text = this.session.text;
    let offset = 0;
    for (let i = 0; i < this.initialLine; i++) {
      const next = text.indexOf('\n', offset);
      if (next < 0) {
        break;
      }
      offset = next + 1;
    }
    return offset;
  }

  private applyStyledText(caret: number): void {
    if (!this.richReady) {
      return;
    }
    const text = this.session.text;
    const c = Math.max(0, Math.min(text.length, caret));
    this.active = activeRangeAt(text, c, this.spans);
    const runs = styleRuns(text, this.spans, this.mode as EditorMode, this.active);
    const styles: StyleOptions[] = [];
    let at = 0;
    for (const run of runs) {
      if (run.start > at) {
        styles.push(this.fontStyle(at, run.start, new RunStyle()));
      }
      styles.push(this.fontStyle(run.start, run.end, run.style));
      if (run.style.strike) {
        styles.push({
          start: run.start,
          length: run.end - run.start,
          styledKey: StyledStringKey.DECORATION,
          styledValue: new DecorationStyle({ type: TextDecorationType.LineThrough, color: this.c().onSurfaceMuted })
        });
      }
      if (run.style.action.length > 0) {
        styles.push(this.actionStyle(run));
      }
      at = run.end;
    }
    if (at < text.length) {
      styles.push(this.fontStyle(at, text.length, new RunStyle()));
    }
    this.pushParagraphStyles(text, styles);
    this.applying = true;
    try {
      this.rich.setStyledString(new MutableStyledString(text, styles));
      this.rich.setCaretOffset(c);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'setStyledString failed: %{public}s', errorText(e));
    }
    this.applying = false;
  }

  private fontStyle(start: number, end: number, style: RunStyle): StyleOptions {
    const c = this.c();
    let size = TypeSize.mdBody;
    let weight = style.bold ? FontWeights.title + 100 : FontWeights.mdBody;
    if (style.heading === 1) {
      size = TypeSize.mdH1;
    } else if (style.heading === 2) {
      size = TypeSize.mdH2;
    } else if (style.heading === 3) {
      size = TypeSize.mdH3;
    }
    if (style.heading > 0) {
      weight = Math.max(weight, FontWeights.mdH1);
    }
    if (style.code) {
      size = TypeSize.code;
    }
    let color = c.onSurface;
    if (style.tone === 'accent') {
      color = c.accent;
    } else if (style.tone === 'muted') {
      color = c.onSurfaceMuted;
    } else if (style.tone === 'highlight') {
      color = c.warning;
    }
    if (style.hidden) {
      return {
        start: start,
        length: end - start,
        styledKey: StyledStringKey.FONT,
        styledValue: new TextStyle({ fontColor: HIDDEN_COLOR, fontSize: LengthMetrics.fp(1) })
      };
    }
    return {
      start: start,
      length: end - start,
      styledKey: StyledStringKey.FONT,
      styledValue: new TextStyle({
        fontColor: color,
        fontSize: LengthMetrics.fp(size),
        fontWeight: weight,
        fontStyle: style.italic ? FontStyle.Italic : FontStyle.Normal,
        fontFamily: style.code ? 'monospace' : ReadingFont.family(weight, style.italic === true)
      })
    };
  }

  private actionStyle(run: StyleRun): StyleOptions {
    const kind = run.style.action;
    const s = run.style.actionStart;
    const e = run.style.actionEnd;
    return {
      start: run.start,
      length: run.end - run.start,
      styledKey: StyledStringKey.GESTURE,
      styledValue: new GestureStyle({
        onClick: () => this.runAction(kind, s, e)
      })
    };
  }

  /** UI-08: a paragraph whose first strong character runs against the layout aligns to its own side. */
  private pushParagraphStyles(text: string, styles: StyleOptions[]): void {
    let start = 0;
    while (start < text.length) {
      let end = text.indexOf('\n', start);
      if (end < 0) {
        end = text.length;
      }
      const line = text.substring(start, end);
      if (line.trim().length > 0 && firstStrongIsRtl(line) !== this.layoutRtl) {
        styles.push({
          start: start,
          length: end - start,
          styledKey: StyledStringKey.PARAGRAPH_STYLE,
          styledValue: new ParagraphStyle({ textAlign: TextAlign.End })
        });
      }
      start = end + 1;
    }
  }

  private loadReading(): void {
    if (!this.webReady) {
      return;
    }
    const body = markdownHtml(this.session.text, this.session.path);
    const html = readingDocument(body, this.c(), AppSettings.languageTag(), this.layoutRtl);
    const root = libraryRootPath();
    const folder = folderOf(this.session.path);
    const base = root.length > 0 ? `file://${root}/${folder.length > 0 ? folder + '/' : ''}` : '';
    try {
      this.web.loadData(html, 'text/html', 'UTF-8', base.length > 0 ? base : undefined);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'reading view load failed: %{public}s', errorText(e));
    }
  }

  // Edits

  /**
   * Another device edited this note. The edits go into the text where they belong, and the
   * cursor (or selection) stays on the same text: it moves only by what was inserted or removed
   * before it.
   */
  private onRemoteChange(path: string): void {
    if (!this.loaded || !concerns(path, this.session.path)) {
      return;
    }
    const edits = this.session.takeRemoteEdits();
    if (edits.length === 0) {
      return;
    }
    if (this.mode === 'reading' || !this.richReady) {
      this.refresh(false);
      return;
    }
    const caret = this.rich.getCaretOffset();
    const sel = this.rich.getSelection();
    const selStart = sel.start ?? caret;
    const selEnd = sel.end ?? caret;
    const text = this.session.text;
    this.spans = markdownSpans(text);
    this.props = noteProperties(text);
    this.outlineEntries = outlineOf(text, this.spans);
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    this.applyStyledText(shiftCaret(caret, edits));
    if (selStart !== selEnd) {
      try {
        this.rich.setSelection(shiftCaret(selStart, edits), shiftCaret(selEnd, edits));
      } catch (e) {
        // The caret is already in place; losing the selection is acceptable.
      }
    }
  }

  private onWillChange(value: StyledStringChangeValue): boolean {
    if (this.applying) {
      return true;
    }
    const start = value.range.start ?? 0;
    const end = value.range.end ?? start;
    this.session.replace(Math.min(start, end), Math.abs(end - start), value.replacementString.getString());
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    return true;
  }

  private onDidChange(after: TextRange): void {
    if (this.applying) {
      return;
    }
    const caret = after.end ?? this.rich.getCaretOffset();
    this.updateLinkQuery(caret);
    clearTimeout(this.restyleTimer);
    this.restyleTimer = setTimeout(() => this.restyleAfterTyping(), RESTYLE_DELAY_MS);
  }

  private restyleAfterTyping(): void {
    if (!this.richReady) {
      return;
    }
    // The editor is what the person sees; if the note drifted (input method quirks), follow it.
    const shown = this.rich.getStyledString().getString();
    if (shown !== this.session.text) {
      this.session.setText(shown);
    }
    this.refresh(false);
  }

  private onCaretMoved(caret: number): void {
    if (this.applying || this.mode !== 'live') {
      return;
    }
    const next = activeRangeAt(this.session.text, caret, this.spans);
    if (next.start !== this.active.start || next.end !== this.active.end) {
      clearTimeout(this.restyleTimer);
      this.restyleTimer = setTimeout(() => this.applyStyledText(this.rich.getCaretOffset()), 30);
    }
  }

  /** One edit through the core, then the editor shows the note's text again. */
  private applyEdit(edit: LineEdit): void {
    this.session.replace(edit.start, edit.len, edit.insert);
    this.spans = markdownSpans(this.session.text);
    this.canUndo = this.session.canUndo();
    this.canRedo = this.session.canRedo();
    this.applyStyledText(edit.caret);
    clearTimeout(this.restyleTimer);
    this.restyleTimer = setTimeout(() => this.refresh(false), RESTYLE_DELAY_MS);
  }

  private undoRedo(back: boolean): void {
    const caret = this.richReady ? this.rich.getCaretOffset() : 0;
    if (back ? this.session.undo() : this.session.redo()) {
      this.spans = markdownSpans(this.session.text);
      this.refresh(false);
      this.applyStyledText(Math.min(caret, this.session.text.length));
    }
  }

  private format(id: string): void {
    if (!this.richReady) {
      return;
    }
    const text = this.session.text;
    const sel = this.rich.getSelection();
    const caret = this.rich.getCaretOffset();
    const s = sel.start ?? caret;
    const e = sel.end ?? caret;
    switch (id) {
      case 'h1':
        this.applyEdit(togglePrefix(text, caret, '# '));
        break;
      case 'h2':
        this.applyEdit(togglePrefix(text, caret, '## '));
        break;
      case 'h3':
        this.applyEdit(togglePrefix(text, caret, '### '));
        break;
      case 'bold':
        this.applyEdit(wrapSelection(text, s, e, '**', '**'));
        break;
      case 'italic':
        this.applyEdit(wrapSelection(text, s, e, '*', '*'));
        break;
      case 'strike':
        this.applyEdit(wrapSelection(text, s, e, '~~', '~~'));
        break;
      case 'highlight':
        this.applyEdit(wrapSelection(text, s, e, '==', '=='));
        break;
      case 'code':
        this.applyEdit(wrapSelection(text, s, e, '`', '`'));
        break;
      case 'wikilink':
        this.applyEdit(wrapSelection(text, s, e, '[[', ']]'));
        this.updateLinkQuery(this.rich.getCaretOffset());
        break;
      case 'link':
        this.applyEdit(wrapSelection(text, s, e, '[', '](https://)'));
        break;
      case 'task':
        this.applyEdit(togglePrefix(text, caret, '- [ ] '));
        break;
      case 'bullet':
        this.applyEdit(togglePrefix(text, caret, '- '));
        break;
      case 'numbered':
        this.applyEdit(togglePrefix(text, caret, '1. '));
        break;
      default:
        this.applyEdit(togglePrefix(text, caret, '> '));
    }
  }

  // Links

  private updateLinkQuery(caret: number): void {
    const q = openLinkQuery(this.session.text, caret);
    this.linkQuery = q;
    if (q === undefined) {
      this.pickerOpen = false;
      return;
    }
    this.pickerQuery = q.query;
    try {
      this.pickerItems = LibraryApi.of(getContext(this)).quickSwitch(q.query, PICKER_LIMIT)
        .filter((i: LibraryItem) => i.kind === 'note' || i.kind === 'notebook' || i.kind === 'file')
        .filter((i: LibraryItem) => i.path !== this.session.path);
    } catch (e) {
      this.pickerItems = [];
    }
    this.pickerOpen = true;
  }

  /** Completes "[[query" with the chosen name and closes the brackets. */
  private pickLink(name: string): void {
    const q = this.linkQuery;
    this.pickerOpen = false;
    if (q === undefined) {
      return;
    }
    const text = this.session.text;
    const end = q.start + q.query.length;
    const closed = text.substring(end, end + 2) === ']]';
    const insert = closed ? name : `${name}]]`;
    this.applyEdit(new LineEdit(q.start, q.query.length, insert, q.start + name.length + 2));
    this.linkQuery = undefined;
  }

  private runAction(kind: string, start: number, end: number): void {
    const raw = this.session.text.substring(start, end);
    switch (kind) {
      case 'taskopen':
      case 'taskdone':
        this.applyEdit(new LineEdit(start + 1, 1, kind === 'taskopen' ? 'x' : ' ', this.rich.getCaretOffset()));
        break;
      case 'wikilink':
      case 'embed':
        this.openTarget(wikiTarget(raw));
        break;
      case 'tag':
        this.onOpenTag(raw.replace(/^#/, ''));
        break;
      case 'link':
        this.openUrlOrNote(linkUrl(raw));
        break;
      default:
        this.openUrlOrNote(raw);
    }
  }

  private followReadingLink(link: ReadingLink): void {
    switch (link.action) {
      case 'create':
        this.openTarget(link.value);
        break;
      case 'tag':
        this.onOpenTag(link.value);
        break;
      case 'external':
        this.openExternal(link.value);
        break;
      default: {
        const api = LibraryApi.of(getContext(this));
        if (api.find(link.value) !== undefined) {
          this.openPath(link.value);
        } else {
          this.openTarget(link.value);
        }
      }
    }
  }

  private openUrlOrNote(url: string): void {
    if (/^[a-z][a-z0-9+.-]*:/i.test(url)) {
      this.openExternal(url);
      return;
    }
    const decoded = decodeURIComponent(url.split('#')[0]);
    const folder = folderOf(this.session.path);
    const relative = folder.length > 0 ? `${folder}/${decoded}` : decoded;
    const api = LibraryApi.of(getContext(this));
    if (api.find(relative) !== undefined) {
      this.openPath(relative);
    } else {
      this.openTarget(decoded.replace(/\.md$/i, ''));
    }
  }

  /** MD-05: open the note a link points to, or create it next to this note when it is missing. */
  private openTarget(target: string): void {
    const name = target.split('#')[0].split('|')[0].trim();
    if (name.length === 0) {
      return;
    }
    const api = LibraryApi.of(getContext(this));
    try {
      const found = api.resolve(name, this.session.path);
      if (found.length > 0) {
        this.openPath(found);
        return;
      }
      const leaf = name.substring(name.lastIndexOf('/') + 1);
      const created = api.createNote(folderOf(this.session.path), leaf);
      bumpLibrary();
      this.openPath(created.path);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'open link failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private openPath(path: string): void {
    if (path === this.session.path) {
      return;
    }
    this.session.saveNow();
    this.onOpenNote(path, -1);
  }

  private openExternal(url: string): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.openLink(url).catch((e: Error) => {
        hilog.warn(0x0000, 'Inkstead', 'openLink failed: %{public}s', e.message);
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'openLink failed: %{public}s', errorText(e));
    }
  }

  // Other actions

  private setMode(mode: NoteView): void {
    if (mode === this.mode) {
      return;
    }
    this.session.saveNow();
    if (this.richReady) {
      this.resumeCaret = this.rich.getCaretOffset();
    }
    this.richReady = false;
    this.webReady = false;
    this.pickerOpen = false;
    this.mode = mode;
    AppSettings.setViewFor(this.session.path, mode);
  }

  private modeIcon(): string {
    switch (this.mode) {
      case 'source':
        return IconPaths.source;
      case 'reading':
        return IconPaths.reading;
      default:
        return IconPaths.text;
    }
  }

  private toggleInfo(): void {
    if (this.usesSidePanel()) {
      this.infoOpen = !this.infoOpen;
    } else {
      this.infoSheet = true;
    }
  }

  private jumpTo(offset: number): void {
    this.infoSheet = false;
    if (this.mode === 'reading') {
      this.resumeCaret = offset;
      this.setMode('live');
      return;
    }
    if (this.richReady) {
      this.rich.setCaretOffset(offset);
    }
  }

  private rename(name: string): void {
    this.renaming = false;
    if (name === this.title) {
      return;
    }
    this.session.saveNow();
    try {
      const item = LibraryApi.of(getContext(this)).rename(this.session.path, name);
      this.session.movedTo(item.path, item.name);
      this.title = item.name;
      bumpLibrary();
      this.onRenamed(item.path);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'rename failed: %{public}s', errorText(e));
      this.toast($r('app.string.name_taken', name));
    }
  }

  private trashNote(): void {
    this.session.saveNow();
    try {
      LibraryApi.of(getContext(this)).trash(this.session.path);
      bumpLibrary();
      this.toast($r('app.string.toast_moved_to_trash'));
      this.onClose();
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'trash note failed: %{public}s', errorText(e));
      this.toast($r('app.string.toast_failed'));
    }
  }

  private close(): void {
    this.session.saveNow();
    this.onClose();
  }

  private usesSidePanel(): boolean {
    return this.breakpoint === Breakpoints.LG;
  }

  private toast(message: ResourceStr): void {
    try {
      promptAction.showToast({ message: message, duration: 2000 });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'toast failed');
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
