// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { promptAction } from '@kit.ArkUI';
import { BusinessError, deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { SelectionTools } from 'libinkstead_ohos.so';
import { withoutAiWriter } from '../ai/AiTextMenu';
import { inkDialog, lockedDialog } from '../design/SheetStyle';
import { searchWant } from './SelectionActions';
import {
  LOOK_UP_ITEM, oursAt, quoted, SEARCH_WEB_ITEM, SelectionTool, textMenuPlan, toolOffered, TRANSLATE_ITEM
} from './SelectionText';
import { LockState } from '../encryption/LockState';

// Look up, Translate and Search the web from a selection (UI-28, f3-m12 "Text selection: translate" and
// "Translate"): one presenter for the notebook (the lasso on handwriting, text boxes) and the Markdown editor, as
// the Apple app's selectionTools. What a selection offers, and the text handed over, come from the core
// (InkLibrary.selectionTools, selectionSearchUrl); this file is the system side.
//
// What HarmonyOS has, checked in the SDK (API 24):
// - No dictionary an app can show: Look up offers what the readers' Look up offers, my notes or the web.
// - No translation an app can call (Core Speech, Natural Language and Core Vision Kit have none): the text menus
//   keep the system's own Translate (TextMenuItemId.TRANSLATE, API 15), with its own Replace; for handwriting, and
//   where the system has none, Translate shows the words read on the device with Copy and Share, so the person can
//   hand them to a translation app they choose.
// - The system's own Search in the text menu (API 18) would not ask; ours replaces it.
//
// Privacy: nothing leaves the device without the person's yes. Search the web always asks first, then opens the
// person's browser with only the selected text (one line, at most 300 characters); Share goes to the app the person
// picks.

/** TextMenuItemId.TRANSLATE is in the SDK from API 15. */
const TRANSLATE_ITEM_API: number = 15;
/** TextMenuItemId.SEARCH is in the SDK from API 18. */
const SEARCH_ITEM_API: number = 18;

export class SelectionToolsPresenter {
  private context: common.UIAbilityContext;
  private accent: string;
  private onToast: (message: ResourceStr) => void;

  constructor(context: common.UIAbilityContext, accent: string, onToast: (message: ResourceStr) => void) {
    this.context = context;
    this.accent = accent;
    this.onToast = onToast;
  }

  /** `tool` for `text`: the core's text for the selection (SelectionTools.text), offered by the core. */
  run(tool: SelectionTool, text: string): void {
    if (tool === 'lookUp') {
      this.lookUp(text);
    } else if (tool === 'translate') {
      this.translate(text);
    } else {
      this.searchWeb(text);
    }
  }

  /** Look up: the words in my notes, or on the web (which asks first), as the readers' Look up. */
  lookUp(text: string): void {
    const term = text.trim();
    if (term.length === 0) {
      return;
    }
    promptAction.showActionMenu({
      title: $r('app.string.selection_look_up_title', quoted(term)),
      buttons: [
        { text: $r('app.string.reader_search_notes'), color: this.accent },
        { text: $r('app.string.reader_search_web'), color: this.accent }
      ]
    }).then((r: promptAction.ActionMenuSuccessResponse) => {
      if (r.index === 0) {
        // Index closes the editor and opens Search with the words (flow 4 P5).
        AppStorage.setOrCreate<string>('inkstead.searchFor', `${Date.now()}\n${term}`);
      } else if (r.index === 1) {
        this.searchWeb(term);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  /**
   * Translate: the words with Copy and Share. No Replace: there is no translation on the device to put in their
   * place (and handwriting read on the device is never replaced).
   */
  translate(text: string): void {
    const words = text.trim();
    if (words.length === 0) {
      return;
    }
    lockedDialog(inkDialog({
      title: $r('app.string.selection_translate'),
      message: $r('app.string.selection_translate_line', words),
      buttons: [
        { text: $r('app.string.cancel'), color: this.accent },
        { text: $r('app.string.canvas_copy'), color: this.accent },
        { text: $r('app.string.selection_share'), color: this.accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index === 1) {
        this.copy(words);
      } else if (r.index === 2) {
        this.share(words);
      }
    }).catch(() => {
      // Dismissed.
    });
  }

  /**
   * Search the web, always after asking: then the person's browser with only the selected text (the core's search
   * address: one line, at most 300 characters).
   */
  searchWeb(text: string): void {
    const q = text.trim();
    if (q.length === 0) {
      return;
    }
    lockedDialog(inkDialog({
      title: $r('app.string.selection_web_title', quoted(q)),
      message: $r('app.string.selection_web_line'),
      buttons: [
        { text: $r('app.string.cancel'), color: this.accent },
        { text: $r('app.string.reader_open_browser'), color: this.accent }
      ]
    })).then((r: promptAction.ShowDialogSuccessResponse) => {
      if (r.index !== 1) {
        return;
      }
      this.context.startAbility(searchWant(q)).catch((err: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'browser failed: %{public}d', err.code);
        this.onToast($r('app.string.toast_failed'));
      });
    }).catch(() => {
      // Dismissed.
    });
  }

  private copy(text: string): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.onToast($r('app.string.canvas_toast_copied'));
    } catch (e) {
      this.onToast($r('app.string.toast_failed'));
    }
  }

  /** The system's share sheet with the words: the person picks the app (a translator, a dictionary). */
  private share(text: string): void {
    try {
      const data = new systemShare.SharedData({ utd: utd.UniformDataType.PLAIN_TEXT, content: text });
      LockState.whileUnlocked(this.context, () => new systemShare.ShareController(data).show(this.context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DEFAULT
      })).catch((err: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'share failed: %{public}d', err.code);
      });
    } catch (e) {
      this.onToast($r('app.string.toast_failed'));
    }
  }
}

/**
 * The text menu of a Markdown note or a text box (editMenuOptions): the system's own items (without its AI writer
 * while AI is off, as aiTextMenu), its Translate kept, its Search replaced by ours, and what the core offers for the
 * selection added (`toolsFor`: the core's selectionTools for the editor's item and kind). The menu is made when it
 * opens, so `selected` is read then.
 */
export class SelectionTextMenu {
  private toolsFor: (text: string) => SelectionTools | undefined;
  private selected: () => string;
  private textIn: (start: number, end: number) => string;
  private onTool: (tool: SelectionTool, text: string) => void;

  constructor(toolsFor: (text: string) => SelectionTools | undefined, selected: () => string,
    textIn: (start: number, end: number) => string, onTool: (tool: SelectionTool, text: string) => void) {
    this.toolsFor = toolsFor;
    this.selected = selected;
    this.textIn = textIn;
    this.onTool = onTool;
  }

  options(): EditMenuOptions {
    const menu: EditMenuOptions = {
      onCreateMenu: (items: Array<TextMenuItem>) => this.create(items),
      onMenuItemClick: (item: TextMenuItem, range: TextRange) => this.click(item, range)
    };
    return menu;
  }

  private create(items: Array<TextMenuItem>): Array<TextMenuItem> {
    let kept = withoutAiWriter(items);
    if (deviceInfo.sdkApiVersion >= SEARCH_ITEM_API) {
      const search: TextMenuItemId = TextMenuItemId.SEARCH;
      kept = kept.filter((i: TextMenuItem) => !i.id.equals(search));
    }
    let translateAt = -1;
    if (deviceInfo.sdkApiVersion >= TRANSLATE_ITEM_API) {
      const translate: TextMenuItemId = TextMenuItemId.TRANSLATE;
      translateAt = kept.findIndex((i: TextMenuItem) => i.id.equals(translate));
    }
    let tools: SelectionTools | undefined = undefined;
    try {
      tools = this.toolsFor(this.selected());
    } catch (e) {
      // No selection to read: the system's items only.
    }
    const plan = textMenuPlan(tools, translateAt >= 0);
    const out: Array<TextMenuItem> = kept.slice();
    const ours: Array<TextMenuItem> = [];
    if (plan.lookUp) {
      ours.push(menuItem(LOOK_UP_ITEM, $r('app.string.reader_look_up')));
    }
    if (plan.translate) {
      ours.push(menuItem(TRANSLATE_ITEM, $r('app.string.selection_translate')));
    }
    // The board's order: Copy, Look up, Translate, Search the web.
    const at = oursAt(translateAt, out.length);
    for (let i = 0; i < ours.length; i++) {
      out.splice(at + i, 0, ours[i]);
    }
    if (plan.searchWeb) {
      out.push(menuItem(SEARCH_WEB_ITEM, $r('app.string.selection_search_web')));
    }
    return out;
  }

  private click(item: TextMenuItem, range: TextRange): boolean {
    let tool: SelectionTool | undefined = undefined;
    if (item.id.equals(TextMenuItemId.of(LOOK_UP_ITEM))) {
      tool = 'lookUp';
    } else if (item.id.equals(TextMenuItemId.of(TRANSLATE_ITEM))) {
      tool = 'translate';
    } else if (item.id.equals(TextMenuItemId.of(SEARCH_WEB_ITEM))) {
      tool = 'searchWeb';
    }
    if (tool === undefined) {
      // The system's own item.
      return false;
    }
    const a = range.start ?? 0;
    const b = range.end ?? a;
    let tools: SelectionTools | undefined = undefined;
    try {
      tools = this.toolsFor(this.textIn(Math.min(a, b), Math.max(a, b)));
    } catch (e) {
      return true;
    }
    if (tools !== undefined && toolOffered(tools, tool)) {
      this.onTool(tool, tools.text);
    }
    return true;
  }
}

function menuItem(id: string, label: Resource): TextMenuItem {
  const item: TextMenuItem = { content: label, id: TextMenuItemId.of(id) };
  return item;
}
