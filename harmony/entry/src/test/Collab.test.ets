// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AuthorSpan, Mount, Peer } from 'libinkstead_ohos.so';
import {
  clampSpans, followView, isLanInvite, namesOf, normMount, normPeer, normTarget, onPeerColor, sharesOverLan, viewportOf
} from '../main/ets/collab/CollabModel';
import { Ink } from '../main/ets/design/Tokens';
import { contrastOf } from '../main/ets/editor/DarkPages';

function peer(id: string, name: string): Peer {
  return {
    personId: id,
    name: name,
    color: 0xFF3366CC,
    item: null,
    page: null,
    cursor: null,
    pointer: null,
    tool: 'pen',
    stroke: null,
    viewport: null,
    top: null,
    following: null,
    lastSeenMs: 0
  };
}

export default function collabTest() {
  describe('Collab', () => {
    // The words on a collaborator's color: dark on a light color, light on a deep one, 4.5:1 on every palette color.
    it('aLightPeerColorGetsDarkWordsAndADeepOneLightWords', 0, () => {
      expect(onPeerColor(0xFFFFE14D)).assertEqual(Ink.inkBlack);
      expect(onPeerColor(0xFF9BE67A)).assertEqual(Ink.inkBlack);
      expect(onPeerColor(0xFF1F5FBF)).assertEqual('#FFFFFF');
      expect(onPeerColor(0xFF7B3FB8)).assertEqual('#FFFFFF');
    });

    it('peerWordsReachFourAndAHalfToOneOnEveryPaletteColor', 0, () => {
      const palette: string[] = [Ink.inkBlack, Ink.inkBlue, Ink.inkRed, Ink.inkGray, Ink.inkGreen, Ink.inkOrange,
        Ink.inkPurple, Ink.inkLightBlue, Ink.hlYellow, Ink.hlGreen, Ink.hlPink];
      for (const hex of palette) {
        const argb = (0xFF000000 + parseInt(hex.substring(1), 16)) >>> 0;
        const ratio = contrastOf(hex, onPeerColor(argb));
        expect(ratio >= 4.5).assertTrue();
      }
    });

    it('invitesOverTheLocalNetwork', 0, () => {
      expect(isLanInvite('inkstead://join?v=1&s=lan&k=abc&n=Bio&a=192.168.1.4%3A5000')).assertTrue();
      expect(isLanInvite('inkstead://join?v=1&s=https%3A%2F%2Fsync.example.com&k=abc')).assertFalse();
      expect(isLanInvite('https://example.com/?s=lan')).assertFalse();
      expect(sharesOverLan(true, '')).assertTrue();
      expect(sharesOverLan(true, 'lan')).assertTrue();
      expect(sharesOverLan(true, 'https://sync.example.com')).assertFalse();
      expect(sharesOverLan(false, '')).assertFalse();
    });

    it('viewportIsWhatTheViewShows', 0, () => {
      const r = viewportOf(2, -100, -400, 800, 600);
      expect(r !== null).assertTrue();
      expect(r?.x).assertEqual(50);
      expect(r?.y).assertEqual(200);
      expect(r?.width).assertEqual(400);
      expect(r?.height).assertEqual(300);
      expect(viewportOf(0, 0, 0, 800, 600) === null).assertTrue();
    });

    it('followingCentresTheLeadersPart', 0, () => {
      const v = followView({ x: 50, y: 200, width: 400, height: 300 }, 800, 1200);
      expect(v !== null).assertTrue();
      if (v !== null) {
        expect(v.scale).assertEqual(2);
        expect(Math.abs(250 * v.scale + v.offsetX - 400) < 0.01).assertTrue();
        expect(Math.abs(350 * v.scale + v.offsetY - 600) < 0.01).assertTrue();
      }
      expect(followView({ x: 0, y: 0, width: 0, height: 10 }, 800, 600) === null).assertTrue();
    });

    it('normalizesWhatTheCoreSends', 0, () => {
      const p = peer('s', 'Sara');
      p.viewport = { x: 0, y: 0, width: -1, height: 5 };
      p.following = '';
      const n = normPeer(p);
      expect(n.viewport === null).assertTrue();
      expect(n.following === null).assertTrue();
      expect(normTarget(null) === null).assertTrue();
      const m: Mount = { id: 'a', parent: '', name: 'Biology', libraryId: 'l', item: '', kind: 'library' };
      expect(normMount(m).kind).assertEqual('library');
    });

    it('authorSpansStayInTheText', 0, () => {
      const spans: AuthorSpan[] = [
        { start: 0, end: 5, personId: 'a', name: 'Ali', color: 1 },
        { start: 5, end: 20, personId: 's', name: 'Sara', color: 2 },
        { start: 30, end: 40, personId: 'a', name: 'Ali', color: 1 }
      ];
      const out = clampSpans(spans, 12);
      expect(out.length).assertEqual(2);
      expect(out[1].end).assertEqual(12);
      expect(namesOf([peer('a', 'Ali'), peer('s', 'Sara')])).assertEqual('Ali, Sara');
    });
  });
}
