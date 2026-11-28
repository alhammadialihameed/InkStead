// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { PendingWebPage } from 'libinkstead_ohos.so';
import {
  doneStillPending,
  isWebNote,
  nextAfterNoteFailure,
  parseDone,
  pendingKey,
  pendingToSave,
  rememberedChoice,
  sharedWebAddress,
  shownAddress,
  storedChoice,
  webNoteBody,
  webNoteChanges,
  webNoteFailureOf,
  webNoteSource,
  webProperty
} from '../main/ets/document/WebNoteModel';

const SAVED: string = [
  '---',
  'source: "https://en.wikipedia.org/wiki/Pendulum"',
  'site: "Wikipedia"',
  'saved: 2026-11-16',
  '---',
  '# Pendulum',
  '',
  'A pendulum is a weight hung from a fixed point so that it can swing freely.',
  '',
  'For small swings the period is close to T = 2π √(L / g).',
  ''
].join('\n');

function page(url: string, parent: string): PendingWebPage {
  const p: PendingWebPage = { url: url, parent: parent };
  return p;
}

// DOC-16: "Save this web page", a web note's properties, "The page changed" and the links kept while offline.
export default function webNoteTest() {
  describe('WebNote', () => {
    it('knowsAWebNoteByItsSource', 0, () => {
      expect(isWebNote(SAVED)).assertTrue();
      expect(webNoteSource(SAVED)).assertEqual('https://en.wikipedia.org/wiki/Pendulum');
      expect(webProperty(SAVED, 'saved')).assertEqual('2026-11-16');
      expect(webProperty(SAVED, 'site')).assertEqual('Wikipedia');
      expect(isWebNote('# Lab notes\n\nNo properties.')).assertFalse();
      expect(isWebNote('---\ntags: [lab]\n---\nText')).assertFalse();
      // A source that is no web address (a book, a person) is no web note.
      expect(isWebNote('---\nsource: Halliday, Physics\n---\nText')).assertFalse();
      // Properties without their closing line are no properties.
      expect(isWebNote('---\nsource: https://example.org\nText')).assertFalse();
      expect(isWebNote(SAVED.replace(/\n/g, '\r\n'))).assertTrue();
    });

    it('leavesThePropertiesOutOfTheBody', 0, () => {
      expect(webNoteBody(SAVED).startsWith('# Pendulum')).assertTrue();
      expect(webNoteBody('No properties')).assertEqual('No properties');
    });

    it('listsTheParagraphsThatDiffer', 0, () => {
      const now = SAVED.replace('For small swings', 'For swings under about 15°');
      const changes = webNoteChanges(SAVED, now);
      expect(changes.length).assertEqual(1);
      expect(changes[0].removed).assertEqual('For small swings the period is close to T = 2π √(L / g).');
      expect(changes[0].added).assertEqual('For swings under about 15° the period is close to T = 2π √(L / g).');
      expect(webNoteChanges(SAVED, SAVED).length).assertEqual(0);
    });

    it('countsAParagraphOnlyOnOneSide', 0, () => {
      const added = webNoteChanges(SAVED, `${SAVED}\nA new paragraph.\n`);
      expect(added.length).assertEqual(1);
      expect(added[0].removed).assertEqual('');
      expect(added[0].added).assertEqual('A new paragraph.');
      const gone = webNoteChanges(SAVED, SAVED.replace('A pendulum is a weight hung from a fixed point so that it can ' +
        'swing freely.\n\n', ''));
      expect(gone.length).assertEqual(1);
      expect(gone[0].added).assertEqual('');
    });

    it('comparesTheTextNotTheSavedDate', 0, () => {
      expect(webNoteChanges(SAVED, SAVED.replace('saved: 2026-11-16', 'saved: 2026-11-28')).length).assertEqual(0);
      // Extra blank lines and spaces at the ends of a paragraph are no change.
      expect(webNoteChanges(SAVED, SAVED.replace('\n\nFor small', '\n\n\n  \nFor small')).length).assertEqual(0);
    });

    it('pairsChangesInOrder', 0, () => {
      const old = '# T\n\nOne\n\nTwo\n\nThree\n\nFour';
      const now = '# T\n\nOne\n\nTwo, changed\n\nThree\n\nFour, changed';
      const changes = webNoteChanges(old, now);
      expect(changes.length).assertEqual(2);
      expect(changes[0].removed).assertEqual('Two');
      expect(changes[0].added).assertEqual('Two, changed');
      expect(changes[1].removed).assertEqual('Four');
      expect(changes[1].added).assertEqual('Four, changed');
    });

    it('tellsTheCoresFailures', 0, () => {
      expect(webNoteFailureOf('invalid argument: no-readable-part: the page has no readable text')).assertEqual(
        'noReadablePart');
      expect(webNoteFailureOf('invalid argument: network: timed out')).assertEqual('offline');
      expect(webNoteFailureOf('the page is too large')).assertEqual('other');
      expect(nextAfterNoteFailure('no-readable-part: mostly script')).assertEqual('offerPdf');
      expect(nextAfterNoteFailure('network: HTTP 503')).assertEqual('keepForLater');
      expect(nextAfterNoteFailure('not a public web address: a local name')).assertEqual('showError');
    });

    it('remembersTheChoiceOnlyWhenAsked', 0, () => {
      expect(rememberedChoice('')).assertUndefined();
      expect(rememberedChoice('pdf')).assertEqual('pdf');
      expect(rememberedChoice('note')).assertEqual('note');
      expect(rememberedChoice('reader')).assertUndefined();
      expect(storedChoice('pdf', true)).assertEqual('pdf');
      expect(storedChoice('note', false)).assertEqual('');
    });

    it('showsTheAddressWithoutSchemeAndWww', 0, () => {
      expect(shownAddress('https://www.example.org/a')).assertEqual('example.org/a');
      expect(shownAddress('https://en.wikipedia.org/wiki/Pendulum')).assertEqual('en.wikipedia.org/wiki/Pendulum');
      expect(shownAddress(' en.wikipedia.org/wiki/Pendulum ')).assertEqual('en.wikipedia.org/wiki/Pendulum');
    });

    it('findsTheLinkInSharedText', 0, () => {
      expect(sharedWebAddress('https://en.wikipedia.org/wiki/Pendulum')).assertEqual(
        'https://en.wikipedia.org/wiki/Pendulum');
      expect(sharedWebAddress('Look: https://example.org/a?b=1. Nice, right?')).assertEqual('https://example.org/a?b=1');
      expect(sharedWebAddress('(see https://example.org/x)')).assertEqual('https://example.org/x');
      expect(sharedWebAddress('https://en.wikipedia.org/wiki/Pendulum_(mechanics)')).assertEqual(
        'https://en.wikipedia.org/wiki/Pendulum_(mechanics)');
      expect(sharedWebAddress('No link here')).assertEqual('');
      expect(sharedWebAddress('ftp://example.org/file')).assertEqual('');
    });

    it('savesEachKeptLinkOnce', 0, () => {
      const pending = [page('https://a.org', 'Web'), page('https://b.org', 'Web')];
      const done = [pendingKey('https://a.org', 'Web'), pendingKey('https://gone.org', 'Web')];
      const left = pendingToSave(pending, done);
      expect(left.length).assertEqual(1);
      expect(left[0].url).assertEqual('https://b.org');
      // Links the core no longer keeps are forgotten.
      const still = doneStillPending(pending, done);
      expect(still.length).assertEqual(1);
      expect(still[0]).assertEqual(pendingKey('https://a.org', 'Web'));
      expect(parseDone(JSON.stringify(done)).length).assertEqual(2);
      expect(parseDone('not json').length).assertEqual(0);
      expect(parseDone('{"a":1}').length).assertEqual(0);
      expect(parseDone('').length).assertEqual(0);
    });
  });
}
