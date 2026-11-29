// SPDX-License-Identifier: GPL-3.0-or-later

import { docKindOfPath } from './DocModel';
import { EpubReader } from './EpubReader';
import { PdfReader } from './PdfReader';

/** Opens a PDF or an EPUB from the library in its reader (DOC-01, DOC-08). */
@Component
export struct DocumentView {
  @Prop docPath: string = '';
  /** 0-based page to open a PDF at (from search or handoff); -1 for the saved place. */
  @Prop initialPage: number = -1;
  /** The workspace pane's breakpoint; '' to follow the window. */
  @Prop paneBreakpoint: string = '';
  onClose: () => void = () => {
  };
  onOpenNote: (path: string) => void = () => {
  };
  /** Study now from Make cards from this note (a PDF); unset where there is no Study to go to. */
  onOpenStudy?: () => void = undefined;

  build() {
    if (docKindOfPath(this.docPath) === 'epub') {
      EpubReader({
        docPath: this.docPath,
        paneBreakpoint: this.paneBreakpoint,
        onClose: () => this.onClose(),
        onOpenNote: (path: string) => this.onOpenNote(path)
      })
    } else {
      PdfReader({
        docPath: this.docPath,
        initialPage: this.initialPage,
        paneBreakpoint: this.paneBreakpoint,
        onOpenStudy: this.onOpenStudy,
        onClose: () => this.onClose(),
        onOpenNote: (path: string) => this.onOpenNote(path)
      })
    }
  }
}
