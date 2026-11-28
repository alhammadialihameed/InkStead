// SPDX-License-Identifier: GPL-3.0-or-later

import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { sharedWebAddress } from './WebNoteModel';

// DOC-16 from Share: Inkstead is a target of the system share panel for a link or text (module.json5, the skill with
// ohos.want.action.sendData). EntryAbility hands the shared data here; the first web link in it waits in AppStorage
// until the library takes it and opens "Save this web page" with it (or saves it at once with Remember my choice).
// Nothing is fetched here.

/** AppStorage: the web link shared to Inkstead, '' once the library took it. */
export const SHARED_WEB_PAGE: string = 'inkstead.sharedWebPage';

const SEND_DATA: string = 'ohos.want.action.sendData';

/** The first web link in a shared record: its link, else its text. '' when it has none. */
function addressOf(record: systemShare.SharedRecord): string {
  const fromUri = sharedWebAddress(record.uri ?? '');
  return fromUri.length > 0 ? fromUri : sharedWebAddress(record.content ?? '');
}

/** EntryAbility (onCreate, onNewWant): a share from another app leaves its web link for the library. */
export function receiveSharedWebPage(want: Want): void {
  if (want.action !== SEND_DATA) {
    return;
  }
  try {
    systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
      const records: systemShare.SharedRecord[] = data.getRecords();
      for (const record of records) {
        const url = addressOf(record);
        if (url.length > 0) {
          AppStorage.setOrCreate<string>(SHARED_WEB_PAGE, url);
          return;
        }
      }
      hilog.info(0x0000, 'Inkstead', 'share: no web link in what was shared');
    }).catch((e: BusinessError) => {
      hilog.warn(0x0000, 'Inkstead', 'share: getSharedData failed (%{public}d)', e.code);
    });
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'share: getSharedData unavailable');
  }
}

/** The library's side: the shared link, taken once. '' when none waits. */
export function takeSharedWebPage(): string {
  const url = AppStorage.get<string>(SHARED_WEB_PAGE) ?? '';
  if (url.length > 0) {
    AppStorage.setOrCreate<string>(SHARED_WEB_PAGE, '');
  }
  return url;
}
