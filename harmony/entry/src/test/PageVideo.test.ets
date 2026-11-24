// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CanvasObject, Rect } from 'libinkstead_ohos.so';
import { PagePlayback, PageVideo, VideoPlayer, videoScreenFrame } from '../main/ets/canvas/PageVideo';
import { PageTurn } from '../main/ets/canvas/PageTurn';

function obj(json: string): CanvasObject {
  const o: CanvasObject = {
    id: 'o-1', kind: 'unknown', layer: 'l-main', z: 'a0', x: 72, y: 140, w: 320, h: 180, rot: 0, locked: false,
    group: null, link: null, json: json, path: []
  };
  return o;
}

/**
 * Videos on HarmonyOS (docs/spec/tools/videos.md): a frame takes the video's shape (T1) and the screen
 * reader reads its length (T5).
 */
/** Records what was asked of the player. */
class FakePlayer implements VideoPlayer {
  calls: string[] = [];

  start(): void {
    this.calls.push('start');
  }

  pause(): void {
    this.calls.push('pause');
  }

  seekTo(ms: number): void {
    this.calls.push(`seek ${ms}`);
  }
}

export default function pageVideoTest() {
  describe('PageVideo', () => {
    it('aFrameTakesTheVideosShape', 0, () => {
      expect(PageVideo.frameSize(1920, 1080)[1]).assertEqual(180);
      expect(PageVideo.frameSize(0, 0)[1]).assertEqual(180);
      expect(Math.abs(PageVideo.frameSize(1080, 1920)[1] - 320 * 1920 / 1080) < 0.01).assertTrue();
      const json = PageVideo.newJson(72, 140, [320, 180], 'assets/a.mp4', 'assets/a.jpg', 734.2, 'Lecture 4');
      const v = PageVideo.of(obj(json));
      expect(v?.src).assertEqual('assets/a.mp4');
      expect(v?.poster).assertEqual('assets/a.jpg');
      expect(v?.duration).assertEqual(734.2);
    });

    it('readerReadsTheLength', 0, () => {
      expect(PageVideo.label(7.2)).assertEqual('0:07');
      expect(PageVideo.label(734.2)).assertEqual('12:14');
      expect(PageVideo.label(3723)).assertEqual('1:02:03');
      expect(PageVideo.of(obj('{"type":"sticky"}')) === undefined).assertTrue();
    });
    // #476 on Android: on a turned page the player kept the screen box of the turned frame, so a
    // 320 × 180 video showed squeezed and upright in a 180 × 320 box.
    it('aPlayingVideoKeepsItsShapeAndTurnsWithItsPage', 0, () => {
      const r: Rect = { x: 100, y: 50, width: 320, height: 180 };
      const flat = videoScreenFrame(r, new PageTurn(0, 595, 842), 2, 10, 20);
      expect(flat.x).assertEqual(210);
      expect(flat.y).assertEqual(120);
      expect(flat.width).assertEqual(640);
      expect(flat.height).assertEqual(360);
      expect(flat.angle).assertEqual(0);
      const turn = new PageTurn(90, 595, 842);
      const f = videoScreenFrame(r, turn, 2, 10, 20);
      expect(f.width).assertEqual(640);
      expect(f.height).assertEqual(360);
      expect(f.angle).assertEqual(90);
      // Its middle stays on the middle of the turned frame.
      const mid = turn.viewPoint(260, 140);
      expect(Math.abs(f.x + f.width / 2 - (mid.x * 2 + 10)) < 0.001).assertTrue();
      expect(Math.abs(f.y + f.height / 2 - (mid.y * 2 + 20)) < 0.001).assertTrue();
    });

    // #468 on Android: a video went on playing with Inkstead in the background.
    it('leavingTheAppPausesThePlayingVideo', 0, () => {
      const player = new FakePlayer();
      const p = new PagePlayback(player, -1, () => {});
      p.prepared();
      p.started();
      p.leave();
      expect(player.calls.join(',')).assertEqual('start,pause');
      // Paused already: nothing more.
      p.paused();
      p.leave();
      expect(player.calls.join(',')).assertEqual('start,pause');
    });

    // #468 on Android: a time asked for before the player is prepared waits for it.
    it('aTimeBeforeThePlayerIsPreparedWaitsForIt', 0, () => {
      const player = new FakePlayer();
      const p = new PagePlayback(player, -1, () => {});
      p.playFrom(8000);
      expect(player.calls.length).assertEqual(0);
      p.prepared();
      expect(player.calls.join(',')).assertEqual('seek 8000,start');
      // Its start time, likewise.
      const qp = new FakePlayer();
      const q = new PagePlayback(qp, 3000, () => {});
      q.prepared();
      expect(qp.calls.join(',')).assertEqual('seek 3000,start');
    });

    // #468 on Android: a file that can't play said nothing; now it says so once and is left alone.
    it('anErrorIsReportedOnceAndTheVideoIsLeftAlone', 0, () => {
      const player = new FakePlayer();
      let errors = 0;
      const p = new PagePlayback(player, -1, () => {
        errors++;
      });
      p.prepared();
      p.failed();
      p.failed();
      p.playFrom(1000);
      p.leave();
      expect(errors).assertEqual(1);
      expect(p.hasFailed).assertTrue();
      expect(player.calls.join(',')).assertEqual('start');
    });
  });
}
