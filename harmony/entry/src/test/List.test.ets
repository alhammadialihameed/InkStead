// SPDX-License-Identifier: GPL-3.0-or-later

import breakpointsTest from './Breakpoints.test';
import darkPagesTest from './DarkPages.test';
import documentTest from './Document.test';
import inkEditorTest from './InkEditor.test';
import knowledgeTest from './Knowledge.test';
import lanTest from './Lan.test';
import libraryTest from './Library.test';
import markdownTest from './Markdown.test';
import syncTest from './Sync.test';

export default function testsuite() {
  breakpointsTest();
  inkEditorTest();
  libraryTest();
  markdownTest();
  darkPagesTest();
  syncTest();
  lanTest();
  documentTest();
  knowledgeTest();
}
