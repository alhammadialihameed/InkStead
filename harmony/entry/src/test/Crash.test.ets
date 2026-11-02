// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  CaughtCrash,
  CrashTarget,
  decodePending,
  encodePending,
  keptByErrorManager,
  nativeFrames,
  NativeFrame,
  parseCrashSetting,
  parseTarget,
  processPrefix,
  promptAnswer,
  SafeMode,
  stackFrames,
  targetValid,
  targetValue
} from '../main/ets/crash/CrashModel';
import { aiOf } from '../main/ets/ai/AiDevice';
import { StubLibrary } from '../main/ets/core/StubCore';

/** Crash reporting without tracking (M9, PLT-14): the rules the app keeps itself. */
export default function crashTest() {
  describe('CrashModel', () => {
    it('defaultsToAskAndNeverSendsWithoutATap', 0, () => {
      expect(parseCrashSetting(null)).assertEqual('ask');
      expect(parseCrashSetting('garbage')).assertEqual('ask');
      expect(parseCrashSetting(' always ')).assertEqual('always');
      expect(parseCrashSetting('never')).assertEqual('never');
      // Not now with the box ticked: nothing goes and the setting stays.
      const notNow = promptAnswer('ask', false, true);
      expect(notNow.setting).assertEqual('ask');
      expect(notNow.send).assertFalse();
      expect(promptAnswer('ask', true, false).setting).assertEqual('ask');
      expect(promptAnswer('ask', true, true).setting).assertEqual('always');
    });

    it('readsTargetsBackAsTheCoreStoresThem', 0, () => {
      expect(parseTarget(null).kind).assertEqual('inkstead');
      const mail = new CrashTarget('email', 'me@example.org');
      expect(targetValue(mail)).assertEqual('mailto:me@example.org');
      expect(parseTarget(targetValue(mail)).address).assertEqual('me@example.org');
      const custom = new CrashTarget('custom', 'https://key@crash.example.org/4');
      expect(parseTarget(targetValue(custom)).kind).assertEqual('custom');
      expect(targetValid(custom)).assertTrue();
      expect(targetValid(new CrashTarget('custom', 'https://crash.example.org/4'))).assertFalse();
      expect(targetValid(new CrashTarget('email', ''))).assertTrue();
      expect(targetValid(new CrashTarget('email', 'nobody'))).assertFalse();
    });

    it('keepsACaughtCrashAsAFile', 0, () => {
      const crash = new CaughtCrash('arkts-error', 'TypeError', 'a\nb', stackFrames('  at f (a.ets:1)\n\n  at g (b.ets:2)'), 42,
        true);
      expect(crash.frames.length).assertEqual(2);
      const back = decodePending(encodePending(crash));
      expect(back !== undefined).assertTrue();
      expect(back?.message).assertEqual('a b');
      expect(back?.frames.length).assertEqual(2);
      expect(back?.early).assertTrue();
      expect(back?.createdMs).assertEqual(42);
      expect(decodePending('short') === undefined).assertTrue();
    });

    it('writesNativeFramesWithoutPaths', 0, () => {
      const frames: NativeFrame[] = [
        { pc: '0004f5c8', symbol: 'crash_test_panic', file: '/data/storage/el1/bundle/libs/arm64/libinkstead_ohos.so', offset: 12 },
        { pc: '00001234', file: '/system/lib64/libc.so' }
      ];
      const text = nativeFrames(frames);
      expect(text[0]).assertEqual('#0 pc 0004f5c8 libinkstead_ohos.so crash_test_panic+12');
      expect(text[1]).assertEqual('#1 pc 00001234 libc.so');
      expect(text.join(' ').indexOf('/data/') < 0).assertTrue();
    });

    it('tagsCrashesOfTheCardsProcess', 0, () => {
      const bundle = 'org.inkstead.app';
      expect(processPrefix(undefined, bundle)).assertEqual('');
      expect(processPrefix(bundle, bundle)).assertEqual('');
      expect(processPrefix('org.inkstead.app:form', bundle)).assertEqual('widgets:');
      expect(processPrefix('org.inkstead.app:backup', bundle)).assertEqual('backup:');
      expect(processPrefix('com.other.app:form', bundle)).assertEqual('');
      // errorManager only watches the app's own process.
      expect(keptByErrorManager('JsError', '')).assertTrue();
      expect(keptByErrorManager('JsError', 'widgets:')).assertFalse();
      expect(keptByErrorManager('CppCrash', '')).assertFalse();
    });

    it('leavesTheAiOutInSafeMode', 0, () => {
      expect(SafeMode.active).assertFalse();
      SafeMode.active = true;
      expect(aiOf(new StubLibrary()) === undefined).assertTrue();
      SafeMode.active = false;
    });
  });
}
