import breakpointsTest from "@normalized:N&&&entry/src/test/Breakpoints.test&";
import darkPagesTest from "@normalized:N&&&entry/src/test/DarkPages.test&";
import inkEditorTest from "@normalized:N&&&entry/src/test/InkEditor.test&";
import libraryTest from "@normalized:N&&&entry/src/test/Library.test&";
import markdownTest from "@normalized:N&&&entry/src/test/Markdown.test&";
import syncTest from "@normalized:N&&&entry/src/test/Sync.test&";
export default function testsuite() {
    breakpointsTest();
    inkEditorTest();
    libraryTest();
    markdownTest();
    darkPagesTest();
    syncTest();
}
