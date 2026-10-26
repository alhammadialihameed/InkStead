// SPDX-License-Identifier: GPL-3.0-or-later

import breakpointsTest from './Breakpoints.test';
import darkPagesTest from './DarkPages.test';
import inkEditorTest from './InkEditor.test';
import libraryTest from './Library.test';
import markdownTest from './Markdown.test';

export default function testsuite() {
  breakpointsTest();
  inkEditorTest();
  libraryTest();
  markdownTest();
  darkPagesTest();
}
