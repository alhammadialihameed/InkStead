// SPDX-License-Identifier: GPL-3.0-or-later

import { ComponentContent } from '@kit.ArkUI';
import { FontWeights, LineHeight, Radius, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { DialogTokens } from '../ElementTokens';
import { InkTheme } from '../InkTheme';
import { InkTextField } from './InkTextField';

/** The colors of a Dialog (design/elements/dialog.json). Pure, for the tests. */
export class InkDialogLook {
  container: string = '';
  edge: string = '';
  title: string = '';
  message: string = '';
  /** Cancel and a safe action. */
  action: string = '';
  danger: string = '';
  disabled: string = '';
  scrim: string = '';

  static of(c: ThemeColors): InkDialogLook {
    const look = new InkDialogLook();
    look.container = DialogTokens.container(c);
    look.edge = DialogTokens.edge(c);
    look.title = DialogTokens.title(c);
    look.message = DialogTokens.message(c);
    look.action = DialogTokens.action(c);
    look.danger = DialogTokens.danger(c);
    look.disabled = DialogTokens.actionDisabled(c);
    look.scrim = c.scrim;
    return look;
  }
}

/** What a Dialog asks and answers. */
export class InkDialogContent {
  title: ResourceStr = '';
  message: ResourceStr = '';
  cancel: ResourceStr = '';
  /** One action, or two safe answers (Two ways: they stack, each named in full, Cancel last). */
  actions: ResourceStr[] = [];
  /** The action deletes or clears: it is drawn in danger and is never the default for Enter. */
  danger: boolean = false;
  /** With a field (Rename, New folder): its label and first value; the action waits for `valid`. */
  fieldLabel: ResourceStr = '';
  fieldValue: string = '';
  valid: (value: string) => boolean = () => true;
  /** The answer: the action's index, with the field's value; -1 for Cancel. */
  onAnswer: (index: number, value: string) => void = () => {};
  /** '' follows the app's theme. */
  theme: string = '';
}

/** What the dialog's builder draws from; the field's value lives here while it is open. */
class InkDialogState {
  content: InkDialogContent = new InkDialogContent();
  look: InkDialogLook = new InkDialogLook();
  value: string = '';
  answer: (index: number) => void = () => {};
  type: (value: string) => void = () => {};
}

@Builder
function inkDialogCard(s: InkDialogState) {
  Column({ space: Spacing.s4 }) {
    Scroll() {
      Column({ space: Spacing.s2 }) {
        Text(s.content.title)
          .fontSize(TypeSize.title)
          .lineHeight(LineHeight.title)
          .fontWeight(FontWeights.title)
          .fontColor(s.look.title)
          .width('100%')
        if (typeof s.content.message !== 'string' || s.content.message.length > 0) {
          Text(s.content.message)
            .fontSize(TypeSize.body)
            .lineHeight(LineHeight.body)
            .fontColor(s.look.message)
            .width('100%')
        }
        if (typeof s.content.fieldLabel !== 'string' || s.content.fieldLabel.length > 0) {
          InkTextField({
            label: s.content.fieldLabel,
            value: s.value,
            theme: s.content.theme,
            onValue: (v: string) => s.type(v),
            onDone: () => {
              if (s.content.valid(s.value)) {
                s.answer(0);
              }
            }
          })
        }
      }
    }
    .constraintSize({ maxHeight: '60%' })
    .scrollBar(BarState.Auto)

    // Side by side: Cancel at the leading end, the action at the trailing end. Two ways stack.
    Flex({ direction: s.content.actions.length > 1 ? FlexDirection.Column : FlexDirection.Row,
      wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
      if (s.content.actions.length <= 1) {
        inkDialogButton(s, s.content.cancel, -1)
      }
      ForEach(s.content.actions, (a: ResourceStr, i: number) => {
        inkDialogButton(s, a, i)
      }, (a: ResourceStr, i: number) => `${i}`)
      if (s.content.actions.length > 1) {
        inkDialogButton(s, s.content.cancel, -1)
      }
    }
    .width('100%')
  }
  .padding(Spacing.s6)
  .width('100%')
  .backgroundColor(s.look.container)
  .border({ width: 1, color: s.look.edge })
  .borderRadius(Radius.xl)
}

@Builder
function inkDialogButton(s: InkDialogState, label: ResourceStr, index: number) {
  Button({ type: ButtonType.Capsule, stateEffect: true }) {
    Text(label)
      .fontSize(TypeSize.body)
      .fontWeight(FontWeights.headline)
      .fontColor(index < 0 ? s.look.action : !s.content.valid(s.value) ? s.look.disabled :
        s.content.danger ? s.look.danger : s.look.action)
      .padding({ left: Spacing.s4, right: Spacing.s4 })
  }
  .constraintSize({ minHeight: Spacing.s12 })
  .backgroundColor('#00000000')
  .enabled(index < 0 || s.content.valid(s.value))
  .onClick(() => s.answer(index))
}

/**
 * Dialog (group 1, element 16): asks before something that can't be taken back, or for one name.
 * HarmonyOS ladder step: own-style, a custom dialog with our card in the HDS dialog shape (the
 * AlertDialog's colors follow the system theme, not ours): centred, over the theme's scrim, closed
 * by Back or a tap outside; the system draws the open and close animation. Cancel changes nothing.
 */
export class InkDialog {
  /** Opens the dialog over `ui`'s window. */
  static show(ui: UIContext, content: InkDialogContent): void {
    const mode = InkTheme.modeFor(content.theme, AppStorage.get<number>(InkTheme.COLOR_MODE_KEY) ?? InkTheme.LIGHT);
    const state = new InkDialogState();
    state.content = content;
    state.look = InkDialogLook.of(InkTheme.colors(mode));
    state.value = content.fieldValue;
    const card = new ComponentContent<InkDialogState>(ui, wrapBuilder(inkDialogCard), state);
    state.answer = (index: number) => {
      ui.getPromptAction().closeCustomDialog(card);
      content.onAnswer(index, state.value);
    };
    state.type = (value: string) => {
      state.value = value;
      card.update(state);
    };
    ui.getPromptAction().openCustomDialog(card, {
      alignment: DialogAlignment.Center,
      maskColor: state.look.scrim,
      autoCancel: true,
      isModal: true,
      onWillDismiss: (action: DismissDialogAction) => {
        action.dismiss();
        content.onAnswer(-1, state.value);
      }
    });
  }
}
