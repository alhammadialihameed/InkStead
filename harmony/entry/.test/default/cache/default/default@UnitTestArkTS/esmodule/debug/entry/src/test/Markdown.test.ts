import { describe, expect, it } from "@normalized:N&&&@ohos/hypium/index&1.0.19";
import type { MdSpan, NoteProperty } from "@normalized:Y&&&libinkstead_ohos.so&";
import { firstStrongIsRtl, snippetRuns } from "@normalized:N&&&entry/src/main/ets/common/TextUtil&";
import type { SnippetRun } from "@normalized:N&&&entry/src/main/ets/common/TextUtil&";
import { stubMarkdownHtml, stubMarkdownSpans, stubNoteProperties, stubTagsOf } from "@normalized:N&&&entry/src/main/ets/core/StubMarkdown&";
import { activeRangeAt, linkMentionIn, linkUrl, openLinkQuery, outlineOf, propertyText, styleRuns, togglePrefix, wikiTarget, wrapSelection } from "@normalized:N&&&entry/src/main/ets/markdown/MdRuns&";
import type { ActiveRange, LineEdit, LinkQuery, OutlineEntry, StyleRun } from "@normalized:N&&&entry/src/main/ets/markdown/MdRuns&";
import { parseReadingLink } from "@normalized:N&&&entry/src/main/ets/markdown/ReadingPage&";
import type { ReadingLink } from "@normalized:N&&&entry/src/main/ets/markdown/ReadingPage&";
function hasSpan(spans: MdSpan[], kind: string, start: number, end: number): boolean {
    return spans.some((s: MdSpan) => s.kind === kind && s.start === start && s.end === end);
}
function applyEdit(text: string, e: LineEdit): string {
    return text.substring(0, e.start) + e.insert + text.substring(e.start + e.len);
}
export default function markdownTest() {
    describe('MarkdownStub', () => {
        it('spansForInlineSyntax', 0, () => {
            const spans = stubMarkdownSpans('# Title\nSome **bold** and [[Link]] #tag');
            expect(spans.some((s: MdSpan) => s.kind === 'heading' && s.level === 1)).assertTrue();
            expect(hasSpan(spans, 'bold', 13, 21)).assertTrue();
            expect(hasSpan(spans, 'syntax', 13, 15)).assertTrue();
            expect(hasSpan(spans, 'wikilink', 26, 34)).assertTrue();
            expect(hasSpan(spans, 'tag', 35, 39)).assertTrue();
        });
        it('frontMatterAndProperties', 0, () => {
            const text = '---\ntags: [a/b, c]\ntitle: Hi\n---\nBody #d';
            const spans = stubMarkdownSpans(text);
            expect(spans.some((s: MdSpan) => s.kind === 'frontmatter' && s.start === 0)).assertTrue();
            const props: NoteProperty[] = stubNoteProperties(text);
            expect(props.length).assertEqual(2);
            expect(propertyText(props[0])).assertEqual('#a/b, #c');
            expect(propertyText(props[1])).assertEqual('Hi');
            expect(stubTagsOf(text).join(',')).assertEqual('d,a/b,c');
        });
        it('htmlLinksUseTheAppScheme', 0, () => {
            const html = stubMarkdownHtml('See [[Other note]] and #tag');
            expect(html.indexOf('inkstead://') >= 0).assertTrue();
            expect(html.indexOf('<script') < 0).assertTrue();
        });
    });
    describe('MdRuns', () => {
        it('hidesSyntaxOffTheCursorLine', 0, () => {
            const text = 'a **b**\nnext';
            const spans = stubMarkdownSpans(text);
            const away: ActiveRange = activeRangeAt(text, text.length, spans);
            const live: StyleRun[] = styleRuns(text, spans, 'live', away);
            expect(live.some((r: StyleRun) => r.style.hidden && r.start === 2 && r.end === 4)).assertTrue();
            const on: ActiveRange = activeRangeAt(text, 1, spans);
            expect(on.start).assertEqual(0);
            expect(on.end).assertEqual(7);
            const shown: StyleRun[] = styleRuns(text, spans, 'live', on);
            expect(shown.some((r: StyleRun) => r.style.hidden)).assertFalse();
            const source: StyleRun[] = styleRuns(text, spans, 'source', away);
            expect(source.some((r: StyleRun) => r.style.hidden)).assertFalse();
            expect(source.some((r: StyleRun) => r.style.bold && r.start === 4 && r.end === 5)).assertTrue();
        });
        it('marksLinkActionsInLiveViewOnly', 0, () => {
            const text = 'x [[Note]]';
            const spans = stubMarkdownSpans(text);
            const r = activeRangeAt(text, 0, spans);
            expect(styleRuns(text, spans, 'live', r).some((s: StyleRun) => s.style.action === 'wikilink')).assertTrue();
            expect(styleRuns(text, spans, 'source', r).some((s: StyleRun) => s.style.action.length > 0)).assertFalse();
        });
        it('parsesLinkTargets', 0, () => {
            expect(wikiTarget('[[Note#Heading|alias]]')).assertEqual('Note#Heading');
            expect(wikiTarget('![[image.png]]')).assertEqual('image.png');
            expect(linkUrl('[text](https://example.org/a)')).assertEqual('https://example.org/a');
            expect(linkUrl('[t](<a b.md>)')).assertEqual('a b.md');
        });
        it('findsTheOpenLinkQuery', 0, () => {
            const q: LinkQuery | undefined = openLinkQuery('see [[Pend', 10);
            expect(q !== undefined && q.start === 6 && q.query === 'Pend').assertTrue();
            expect(openLinkQuery('see [[Done]] x', 14)).assertUndefined();
            expect(openLinkQuery('[[a\nb', 5)).assertUndefined();
        });
        it('togglesLinePrefixes', 0, () => {
            const text = 'one\ntwo';
            const h = togglePrefix(text, 5, '# ');
            const withHeading = applyEdit(text, h);
            expect(withHeading).assertEqual('one\n# two');
            expect(h.caret).assertEqual(7);
            const h2 = togglePrefix(withHeading, 7, '## ');
            expect(applyEdit(withHeading, h2)).assertEqual('one\n## two');
            const off = togglePrefix(withHeading, 7, '# ');
            expect(applyEdit(withHeading, off)).assertEqual('one\ntwo');
            const task = togglePrefix('- item', 3, '- [ ] ');
            expect(applyEdit('- item', task)).assertEqual('- [ ] item');
        });
        it('wrapsTheSelection', 0, () => {
            const w = wrapSelection('a word b', 2, 6, '**', '**');
            expect(applyEdit('a word b', w)).assertEqual('a **word** b');
            expect(w.caret).assertEqual(10);
            const empty = wrapSelection('ab', 1, 1, '[[', ']]');
            expect(applyEdit('ab', empty)).assertEqual('a[[]]b');
            expect(empty.caret).assertEqual(3);
        });
        it('buildsTheOutline', 0, () => {
            const text = '# One\ntext\n## Two ##\n';
            const outline: OutlineEntry[] = outlineOf(text, stubMarkdownSpans(text));
            expect(outline.length).assertEqual(2);
            expect(outline[1].text).assertEqual('Two');
            expect(outline[1].level).assertEqual(2);
        });
        it('linksAnUnlinkedMention', 0, () => {
            expect(linkMentionIn('x\nabout the pendulum here', 1, 'The pendulum'))
                .assertEqual('x\nabout [[The pendulum|the pendulum]] here');
            expect(linkMentionIn('[[The pendulum]]', 0, 'The pendulum')).assertEqual('');
            expect(linkMentionIn('a', 4, 'A')).assertEqual('');
        });
    });
    describe('TextUtil', () => {
        it('splitsSnippets', 0, () => {
            const runs: SnippetRun[] = snippetRuns('a \u0002hit\u0003 b');
            expect(runs.length).assertEqual(3);
            expect(runs[1].hit).assertTrue();
            expect(runs[1].text).assertEqual('hit');
        });
        it('detectsFirstStrongDirection', 0, () => {
            expect(firstStrongIsRtl('12 مرحبا hello')).assertTrue();
            expect(firstStrongIsRtl('hello مرحبا')).assertFalse();
            expect(firstStrongIsRtl('123')).assertFalse();
        });
        it('parsesReadingLinks', 0, () => {
            const open: ReadingLink | undefined = parseReadingLink('inkstead://open?path=Lab%20notes%2FA.md');
            expect(open !== undefined && open.action === 'open' && open.value === 'Lab notes/A.md').assertTrue();
            const create = parseReadingLink('inkstead://open?create=New+note');
            expect(create !== undefined && create.action === 'create' && create.value === 'New note').assertTrue();
            const tag = parseReadingLink('inkstead://tag/physics%2Fmechanics');
            expect(tag !== undefined && tag.value === 'physics/mechanics').assertTrue();
            expect(parseReadingLink('file:///etc/passwd')).assertUndefined();
        });
    });
}
