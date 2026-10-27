// SPDX-License-Identifier: GPL-3.0-or-later

import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';

/**
 * The quick capture service card (ORG-14, Q-ORG-6): Write, Type and Today. The card holds no
 * data of its own; each button opens the app through a router action with `capture` and `via`
 * in its parameters (see capture/IntentRouter.ets), so nothing here touches the library.
 */
export default class CaptureFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    return formBindingData.createFormBindingData({});
  }

  onCastToNormalForm(formId: string): void {
  }

  onUpdateForm(formId: string): void {
  }

  onFormEvent(formId: string, message: string): void {
  }

  onRemoveForm(formId: string): void {
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
