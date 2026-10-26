import { describe, expect, it } from "@normalized:N&&&@ohos/hypium/index&1.0.19";
import type { LibraryItem, LinkRef, SearchHit, SortOrder, TagCount, TrashEntry } from "@normalized:Y&&&libinkstead_ohos.so&";
import { StubLibrary } from "@normalized:N&&&entry/src/main/ets/core/StubCore&";
import { naturalCompare, tagTree } from "@normalized:N&&&entry/src/main/ets/common/TextUtil&";
import type { TagNode } from "@normalized:N&&&entry/src/main/ets/common/TextUtil&";
const BY_NAME: SortOrder = { field: 'name', ascending: true, foldersFirst: true };
function names(items: LibraryItem[]): string {
    return items.map((i: LibraryItem) => i.name).join(',');
}
export default function libraryTest() {
    describe('StubLibraryM2', () => {
        it('listsFoldersFirstInNaturalOrder', 0, () => {
            const lib = new StubLibrary();
            lib.createNote('', 'Lesson 10');
            lib.createNote('', 'Lesson 2');
            lib.createFolder('', 'Zeta');
            expect(names(lib.listFolder('', BY_NAME))).assertEqual('Zeta,Lesson 2,Lesson 10');
            const desc: SortOrder = { field: 'name', ascending: false, foldersFirst: false };
            expect(names(lib.listFolder('', desc))).assertEqual('Zeta,Lesson 10,Lesson 2');
        });
        it('givesUniqueNames', 0, () => {
            const lib = new StubLibrary();
            lib.createNote('', 'Idea');
            const second = lib.createNote('', 'Idea');
            expect(second.name).assertEqual('Idea (2)');
        });
        it('renameUpdatesWikilinks', 0, () => {
            const lib = StubLibrary.withSamples();
            const item = lib.renameItem('Lab notes/The pendulum.md', 'Pendulum lab');
            expect(item.path).assertEqual('Lab notes/Pendulum lab.md');
            const text = lib.openNote('Simple harmonic motion.md').text();
            expect(text.indexOf('[[Pendulum lab]]') >= 0).assertTrue();
            expect(text.indexOf('[[The pendulum]]') < 0).assertTrue();
        });
        it('movesAndRefusesMoveIntoItself', 0, () => {
            const lib = StubLibrary.withSamples();
            lib.createFolder('Lab notes', 'Inner');
            const moved = lib.moveItem('Simple harmonic motion.md', 'Lab notes');
            expect(moved.path).assertEqual('Lab notes/Simple harmonic motion.md');
            let threw = false;
            try {
                lib.moveItem('Lab notes', 'Lab notes/Inner');
            }
            catch (e) {
                threw = true;
            }
            expect(threw).assertTrue();
        });
        it('trashRestoreAndPurge', 0, () => {
            const lib = StubLibrary.withSamples();
            const entry: TrashEntry = lib.trashItem('Lab notes');
            expect(entry.daysLeft).assertEqual(30);
            expect(lib.listFolder('', BY_NAME).some((i: LibraryItem) => i.name === 'Lab notes')).assertFalse();
            const back = lib.restoreTrash(entry.id);
            expect(back.path).assertEqual('Lab notes');
            expect(lib.listFolder('Lab notes', BY_NAME).length).assertEqual(1);
            lib.trashItem('Lab notes/The pendulum.md');
            const folder = lib.trashItem('Lab notes');
            expect(lib.listTrash().length).assertEqual(2);
            lib.deleteTrash(folder.id);
            // The original folder is gone, so the note comes back at the root.
            const note = lib.restoreTrash(lib.listTrash()[0].id);
            expect(note.path).assertEqual('The pendulum.md');
            lib.trashItem(note.path);
            expect(lib.purgeTrash(30)).assertEqual(0);
            expect(lib.purgeTrash(-1)).assertEqual(1);
            lib.trashItem('Simple harmonic motion.md');
            lib.emptyTrash();
            expect(lib.listTrash().length).assertEqual(0);
        });
        it('searchesWithFilters', 0, () => {
            const lib = StubLibrary.withSamples();
            const hits: SearchHit[] = lib.search('pendulum', 20);
            expect(hits.length).assertEqual(2);
            expect(hits[0].snippet.indexOf('\u0002') >= 0).assertTrue();
            expect(lib.search('tag:lab', 20).length).assertEqual(1);
            expect(lib.search('tag:physics', 20).length).assertEqual(2);
            expect(lib.search('pendulum -swings', 20).length).assertEqual(1);
            expect(lib.search('kind:notebook physics', 20).length).assertEqual(1);
            expect(lib.search('', 20).length).assertEqual(0);
        });
        it('quickSwitchAndRecent', 0, () => {
            const lib = StubLibrary.withSamples();
            expect(lib.quickSwitch('shm', 5)[0].name).assertEqual('Simple harmonic motion');
            expect(names(lib.quickSwitch('', 5))).assertEqual('The pendulum');
            lib.markOpened('Simple harmonic motion.md');
            expect(names(lib.recent(5))).assertEqual('Simple harmonic motion,The pendulum');
        });
        it('resolvesLinksAndBacklinks', 0, () => {
            const lib = StubLibrary.withSamples();
            expect(lib.resolveLink('The pendulum', 'Simple harmonic motion.md')).assertEqual('Lab notes/The pendulum.md');
            expect(lib.resolveLink('the PENDULUM#Method|alias', '')).assertEqual('Lab notes/The pendulum.md');
            expect(lib.resolveLink('Lab 3: springs', '')).assertUndefined();
            const refs: LinkRef[] = lib.backlinks('Lab notes/The pendulum.md');
            expect(refs.length).assertEqual(1);
            expect(refs[0].sourcePath).assertEqual('Simple harmonic motion.md');
        });
        it('findsUnlinkedMentions', 0, () => {
            const lib = StubLibrary.withSamples();
            const n = lib.createNote('', 'Springs');
            expect(n.name).assertEqual('Springs');
            const refs: LinkRef[] = lib.unlinkedMentions('Springs.md');
            expect(refs.length).assertEqual(1);
            expect(refs[0].sourcePath).assertEqual('Simple harmonic motion.md');
        });
        it('countsNestedTags', 0, () => {
            const lib = StubLibrary.withSamples();
            const tags: TagCount[] = lib.tags();
            const mech = tags.find((t: TagCount) => t.tag === 'physics/mechanics');
            expect(mech !== undefined && mech.count === 2).assertTrue();
            expect(names(lib.itemsWithTag('physics'))).assertEqual('Simple harmonic motion,The pendulum');
            const tree: TagNode[] = tagTree(tags);
            const parent = tree.find((t: TagNode) => t.tag === 'physics');
            expect(parent !== undefined && parent.depth === 0 && parent.count === 0).assertTrue();
        });
        it('undoesNoteEdits', 0, () => {
            const lib = new StubLibrary();
            const item = lib.createNote('', 'Draft');
            const note = lib.openNote(item.path);
            note.replace(0, 0, 'Hello');
            note.replace(5, 0, ' world');
            expect(note.text()).assertEqual('Hello world');
            expect(note.undo()).assertTrue();
            expect(note.text()).assertEqual('Hello');
            expect(note.redo()).assertTrue();
            expect(note.text()).assertEqual('Hello world');
        });
        it('comparesNaturally', 0, () => {
            expect(naturalCompare('Lesson 2', 'lesson 10') < 0).assertTrue();
            expect(naturalCompare('b', 'A') > 0).assertTrue();
            expect(naturalCompare('x', 'x')).assertEqual(0);
        });
    });
}
