// SPDX-License-Identifier: GPL-3.0-or-later

import { Breakpoints } from '../common/Breakpoints';
import { PhoneFrame } from '../components/PhoneFrame';
import { SettingsView } from '../components/SettingsView';
import { TabletFrame } from '../components/TabletFrame';
import { NotebookEditor } from '../editor/NotebookEditor';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';

/**
 * The app frame: sidebar on tablets, tabs on phones, chosen by the width breakpoint. Opening a
 * notebook replaces the frame with the editor; back returns to the library.
 */
@Entry
@Component
struct Index {
  @StorageProp('inkstead.breakpoint') breakpoint: string = Breakpoints.SM;
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State showSettings: boolean = false;
  @State openNotebook: string = '';

  onBackPress(): boolean {
    if (this.openNotebook.length > 0) {
      this.openNotebook = '';
      return true;
    }
    if (this.showSettings) {
      this.showSettings = false;
      return true;
    }
    return false;
  }

  build() {
    Stack() {
      if (this.openNotebook.length > 0) {
        NotebookEditor({
          notebookId: this.openNotebook,
          onClose: () => {
            this.openNotebook = '';
          }
        })
      } else if (this.showSettings) {
        SettingsView({
          onBack: () => {
            this.showSettings = false;
          }
        })
      } else if (Breakpoints.usesSidebar(this.breakpoint)) {
        TabletFrame({
          columns: Breakpoints.gridColumns(this.breakpoint),
          onOpenSettings: () => {
            this.showSettings = true;
          },
          onOpenNotebook: (id: string) => {
            this.openNotebook = id;
          }
        })
      } else {
        PhoneFrame({
          columns: Breakpoints.gridColumns(this.breakpoint),
          onOpenSettings: () => {
            this.showSettings = true;
          },
          onOpenNotebook: (id: string) => {
            this.openNotebook = id;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(inkColors(this.colorMode).surface)
  }
}
