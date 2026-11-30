// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { calloutSnippet, EMBED_START } from '../main/ets/markdown/Callouts';
import { openLinkQuery } from '../main/ets/markdown/MdRuns';
import { templateName } from '../main/ets/knowledge/SaveAsTemplate';
import { filterGraphKinds, GraphKinds, isDailyNote } from '../main/ets/graph/GraphLogic';
import { GraphNode, GraphNodeKind, ImportReport, LocalGraph, Slide, TrashEntry } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import { LibraryApi } from '../main/ets/core/LibraryApi';
import { ImportFinding, importFindings, issueFile } from '../main/ets/core/ExchangeBridge';
import { DEFAULT_COLOR_MODE, inkColors } from '../main/ets/design/Theme';
import {
  BuiltInTemplate, builtInPath, missingBuiltIns, writeBuiltIn
} from '../main/ets/knowledge/BuiltInTemplates';
import { dataviewBase } from '../main/ets/knowledge/DataviewBase';
import { trashedNote } from '../main/ets/markdown/FileGone';
import { NoteSession } from '../main/ets/markdown/NoteSession';
import { richBlocksCss } from '../main/ets/markdown/ReadingPage';
import { scrollByScript, scrollToScript, slidesDocument } from '../main/ets/slides/SlideLogic';
import { asksSlideSplit, hasSlideBreaks, slideSplitCount, splitSlides } from '../main/ets/slides/SlideSplit';

export default function ownerRowsMarkdownTest() {
  describe('OwnerRowsMarkdown', () => {
    it('aFoldableCalloutStartsFolded', 0, () => {
      expect(calloutSnippet('tip', '', true)).assertEqual('> [!tip]-\n> ');
      expect(calloutSnippet('tip', 'Remember', true)).assertEqual('> [!tip]- Remember\n> ');
      // Not foldable: as before.
      expect(calloutSnippet('tip', '')).assertEqual('> [!tip]\n> ');
    });

    it('theGraphLeavesOutTheKindsSwitchedOff', 0, () => {
      const node = (path: string, kind: GraphNodeKind, depth: number): GraphNode => {
        const n: GraphNode = {
          path: path, title: path, kind: kind, depth: depth, encrypted: false, locked: false, links: 1, x: 0, y: 0
        };
        return n;
      };
      const g: LocalGraph = {
        nodes: [node('Waves.md', 'note', 0), node('Daily notes/2026-11-30.md', 'note', 1), node('Lab.ink', 'notebook', 1),
          node('Mechanics.pdf', 'file', 1), node('Tides.md', 'note', 1)],
        edges: [{ from: 0, to: 1, both: false }, { from: 0, to: 2, both: false }, { from: 0, to: 3, both: false },
          { from: 0, to: 4, both: true }],
        tags: [], folders: [], truncated: false, hidden: 0
      };
      expect(isDailyNote('Daily notes/2026-11-30.md', 'Daily notes')).assertTrue();
      expect(isDailyNote('Journal/2026-11-30.md', 'Daily notes')).assertTrue();
      expect(isDailyNote('Tides.md', 'Daily notes')).assertFalse();
      const all = filterGraphKinds(g, new GraphKinds(), 'Daily notes');
      expect(all.nodes.length).assertEqual(5);
      const off = new GraphKinds();
      off.daily = false;
      off.handwriting = false;
      off.files = false;
      const left = filterGraphKinds(g, off, 'Daily notes');
      // The note and Tides stay, with the link between them renumbered.
      expect(left.nodes.map((n: GraphNode) => n.path).join(',')).assertEqual('Waves.md,Tides.md');
      expect(left.edges.length).assertEqual(1);
      expect(left.edges[0].to).assertEqual(1);
      expect(left.edges[0].both).assertTrue();
    });

    it('aBuiltInTemplateIsWrittenToItsCategoryOnce', 0, () => {
      const daily = new BuiltInTemplate('daily', 'Personal', 'Daily note', 'Plan', '# {{date}}\n');
      const project = new BuiltInTemplate('project', 'Work', 'Project', 'Goal', '# {{title}}\n\n## Goal\n{{cursor}}\n');
      expect(builtInPath(project, '/Templates/')).assertEqual('Templates/Work/Project.md');
      expect(builtInPath(project, '')).assertEqual('Work/Project.md');
      // A template of the same name, in any case, hides the built-in.
      expect(missingBuiltIns([daily, project], ['project']).map((t: BuiltInTemplate) => t.id).join(',')).assertEqual('daily');
      const lib = new StubLibrary();
      const item = writeBuiltIn(new LibraryApi(lib), project, 'Templates');
      expect(item.path).assertEqual('Templates/Work/Project.md');
      expect(lib.openNote(item.path).text()).assertEqual(project.text);
    });

    it('aNoteWithoutBreaksSplitsAtItsHeadings', 0, () => {
      const text = '---\ntags: [lab]\n---\n# Waves\nIntro\n## Tides\n```\n## no heading\n---\n```\n## Wind\n# Sound\nLast\n';
      expect(hasSlideBreaks(text)).assertFalse();
      expect(asksSlideSplit(text)).assertTrue();
      expect(slideSplitCount(text, 'h1')).assertEqual(2);
      expect(slideSplitCount(text, 'h2')).assertEqual(4);
      expect(slideSplitCount(text, 'whole')).assertEqual(1);
      expect(splitSlides(text, 'whole')).assertEqual(text);
      // The first slide is the title's, and the properties and the code stay as they were.
      const split = splitSlides(text, 'h1');
      expect(split.startsWith('---\ntags: [lab]\n---\n# Waves\nIntro\n## Tides\n')).assertTrue();
      expect(split.indexOf('## Wind\n\n---\n\n# Sound') > 0).assertTrue();
    });

    it('aNoteWithBreaksOrOneHeadingIsNotAsked', 0, () => {
      expect(asksSlideSplit('# One\n\n---\n\n# Two\n')).assertFalse();
      // The core breaks at `---` without blank lines around it too.
      expect(hasSlideBreaks('One\n---\nTwo')).assertTrue();
      expect(hasSlideBreaks('---\ntitle: A\n---\nText')).assertFalse();
      expect(asksSlideSplit('# Only one\n\nText\n')).assertFalse();
      expect(asksSlideSplit('')).assertFalse();
    });

    it('aWholeNoteIsOneSlideThatScrolls', 0, () => {
      const slides: Slide[] = [{ start: 0, end: 1, html: '<p>a</p>', notes: '' }];
      const whole = slidesDocument(slides, 'default', '16:9', false, 'en', '', false, true);
      expect(whole.indexOf('class="slide scroll whole"') > 0).assertTrue();
      // Its text keeps its size: no script shrinks it.
      expect(whole.indexOf('<script>')).assertEqual(-1);
      const fitted = slidesDocument(slides, 'default', '16:9', false, 'en', '', false);
      expect(fitted.indexOf('class="slide"') > 0).assertTrue();
      expect(fitted.indexOf('<script>') > 0).assertTrue();
      // On paper nothing of it is cut off.
      const paper = slidesDocument(slides, 'default', '16:9', false, 'en', '', true, true);
      expect(paper.indexOf('.slide.whole { display: block; height: auto; overflow: visible; }') > 0).assertTrue();
      expect(scrollByScript(12.4).indexOf('scrollTop+=12;') > 0).assertTrue();
      expect(scrollByScript(Number.NaN).indexOf('scrollTop+=0;') > 0).assertTrue();
      expect(scrollToScript(2).indexOf('scrollTop=1*') > 0).assertTrue();
      expect(scrollToScript(Number.NaN).indexOf('scrollTop=0*') > 0).assertTrue();
    });

    it('lineNumbersShowOnlyWhenOn', 0, () => {
      // The core writes the numbers beside every code block; the page hides them until the setting is on.
      const css = richBlocksCss(inkColors(DEFAULT_COLOR_MODE));
      expect(css.indexOf('pre.code > .ln { display: none; }') >= 0).assertTrue();
      expect(css.indexOf('body.code-ln pre.code > .ln { display: block;') > 0).assertTrue();
    });

    it('aDataviewQueryBecomesABase', 0, () => {
      const table = 'views:\n  - type: table\n    name: Table\n    order:\n      - file.name\n';
      expect(dataviewBase('TABLE status, date AS "When"\nFROM #lab\nSORT date')).assertEqual(
        `filters:\n  and:\n    - file.hasTag("lab")\n${table}      - status\n      - date\n`);
      expect(dataviewBase('table without id file.name, rating from "My books/Read" where rating > 3')).assertEqual(
        `filters:\n  and:\n    - file.inFolder("My books/Read")\n${table}      - rating\n`);
      expect(dataviewBase('LIST rating')).assertEqual(table);
      // A column that isn't a plain name is quoted.
      expect(dataviewBase('TABLE rows: 1')).assertEqual(`${table}      - "rows: 1"\n`);
      expect(dataviewBase('TASK FROM #lab')).assertEqual('');
      expect(dataviewBase('dv.table(["a"], [])')).assertEqual('');
      expect(dataviewBase('')).assertEqual('');
    });

    it('onlyTheOpenNoteComesBackFromTheTrash', 0, () => {
      const entry = (id: string, name: string, parent: string, at: number): TrashEntry => {
        const e: TrashEntry = { id: id, name: name, kind: 'note', originalParent: parent, trashedMs: at, daysLeft: 30 };
        return e;
      };
      const entries = [entry('old', 'Waves', 'Lab', 10), entry('elsewhere', 'Waves', '', 200),
        entry('other', 'Tides', 'Lab', 200), entry('first', 'Waves', 'Lab', 100), entry('last', 'Waves', 'Lab', 150)];
      expect(trashedNote(entries, 'Lab/Waves.md', 100)?.id).assertEqual('last');
      expect(trashedNote(entries, 'Waves.md', 100)?.id).assertEqual('elsewhere');
      expect(trashedNote([entry('locked', 'Diary', '', 5)], 'Diary.md.age', 5)?.id).assertEqual('locked');
      // Trashed before this note was opened: another note of the same name.
      expect(trashedNote(entries, 'Lab/Waves.md', 151) === undefined).assertTrue();
    });

    it('aGoneNoteIsNotWrittenUntilSaveAgain', 0, () => {
      const lib = new StubLibrary();
      const path = lib.createNote('', 'Waves').path;
      const session = new NoteSession();
      let told = 0;
      session.onFileGone = () => {
        told++;
      };
      expect(session.open(lib, path)).assertTrue();
      expect(session.fileGone()).assertFalse();
      lib.trashItem(path);
      session.replace(session.text.length, 0, 'typed after');
      const text = session.text;
      // The save waits and says so; nothing comes back by itself.
      session.saveNow();
      expect(told).assertEqual(1);
      expect(session.fileGone()).assertTrue();
      expect(lib.listTrash().length).assertEqual(1);
      // Save again: the same note out of the Trash, with what is on screen.
      session.saveAgain();
      expect(session.fileGone()).assertFalse();
      expect(session.path).assertEqual(path);
      expect(lib.listTrash().length).assertEqual(0);
      expect(lib.openNote(path).text()).assertEqual(text);
      session.close();
    });

    it('closingAGoneNoteLeavesItDeleted', 0, () => {
      const lib = new StubLibrary();
      const path = lib.createNote('', 'Waves').path;
      const session = new NoteSession();
      session.open(lib, path);
      lib.trashItem(path);
      session.replace(0, 0, 'typed after');
      session.close();
      expect(lib.listTrash().length).assertEqual(1);
      expect(session.isOpen()).assertFalse();
      expect(session.fileGone()).assertFalse();
    });

    it('anImportFindingKnowsTheFilesThatCameIn', 0, () => {
      expect(issueFile('Ideas.md', 'Vault')).assertEqual('Vault/Ideas.md');
      expect(issueFile('Vault/Ideas.md', 'Vault')).assertEqual('Vault/Ideas.md');
      expect(issueFile('Ideas.md', '')).assertEqual('Ideas.md');
      const report: ImportReport = {
        source: 'obsidian', folder: 'Vault', notes: 2, notebooks: 0, files: 0, folders: 0, relinked: 0,
        issues: [
          { kind: 'unresolvedLink', path: 'Vault/Ideas.md', detail: 'Missing' },
          { kind: 'missingAttachment', path: 'Map.md', detail: '' },
          { kind: 'unsafePath', path: '../evil.md', detail: '' }
        ],
        issueCount: 3, unresolvedLinks: 1, plugins: ['dataview']
      };
      const files = importFindings(report).map((f: ImportFinding) => `${f.id}:${f.files.join('|')}`);
      // What didn't come in has no file to view.
      expect(files.join(',')).assertEqual('links:Vault/Ideas.md,unsafe:,missing:Vault/Map.md,plugins:');
    });

    it('aTemplateIsNamedAfterItsNote', 0, () => {
      expect(templateName('Lab report', 'Template')).assertEqual('Lab report');
      expect(templateName('  ', 'Template')).assertEqual('Template');
    });

    it('anEmbedStartsWhereTheNotePickerOpens', 0, () => {
      // Insert › Embed writes `![[` and the caret after it: the `[[` picker opens with an empty query, and the
      // name it writes closes the embed as ![[Name]].
      const text = `Intro\n${EMBED_START}`;
      const q = openLinkQuery(text, text.length);
      expect(q !== undefined).assertTrue();
      expect(q?.query).assertEqual('');
      expect(text.charAt((q?.start ?? 0) - 3)).assertEqual('!');
    });
  });
}
