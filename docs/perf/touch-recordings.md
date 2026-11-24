# Touch recordings

The core decides what a touch means (ADR 0001). A gesture that goes wrong on a device is recorded there and played
back in the core's tests, so the fix is tested against what the hand really did.

## Recording on a device

Start a debug build with recording on. Every gesture on a page (from the first touch landing until every touch has
lifted) is saved as one JSON file.

| Platform | Start with | Files |
|---|---|---|
| iPad, iPhone | launch argument `-touch.record` (Xcode scheme, or `xcrun simctl launch <udid> org.inkstead.app -touch.record`) | Files app › Inkstead › Touch recordings |
| Android | `adb shell am start -n org.inkstead.app/.MainActivity --ez touch.record true` | `adb shell run-as org.inkstead.app ls "files/Touch recordings"` |
| HarmonyOS | `hdc shell aa start -a EntryAbility -b org.inkstead.app --pb touch.record true` | `files/Touch recordings` in the app's sandbox |

Do the gesture once, then copy the newest file into `core/crates/inkstead-core/tests/fixtures/touch/`, give it a
name that says what the hand did (`scroll-after-writing.json`), and fill in `about`, `issue`, `source` and `expect`.

## The format

```json
{
  "about": "One finger drags slowly up the page to scroll.",
  "issue": 180,
  "source": "iPad Pro 13 (M4), Apple Pencil Pro",
  "settings": { "finger_drawing": false, "palm_radius_pt": 40, "hold_to_shape": "short", "whiteboard": false },
  "touches": [[1, "finger", "down", 400, 700, 12, 0, false], [1, "finger", "move", 400, 690, 12, 8.3, false]],
  "recorded_meanings": ["scroll", "scroll"],
  "expect": [{ "pointer": "finger", "only": ["scroll"] }],
  "known_failure": false
}
```

- `touches`: id, pointer (`pen`, `finger`, `mouse`), phase (`down`, `move`, `up`, `cancel`), x and y in pt, the
  contact radius in pt (or `null`), the time in ms, and whether an object was under the touch.
- `recorded_meanings`: what the app decided when it was recorded. Leave it; it shows what went wrong.
- `expect`: rules over the meanings. `id` or `pointer` narrow the touches a rule looks at; then `exact` lists every
  meaning in order, `only` the meanings allowed, `never` the ones forbidden.
- `known_failure`: the recording belongs to an open bug and fails until it is fixed. The test fails when it starts to
  pass, so the mark is removed together with the fix.

`cargo test -p inkstead-core --test touch_recordings -- --nocapture` plays every file and prints the time per touch.
In release builds the median must stay under 20 µs, since every touch waits for this call.

## The same in every app

A recording passes only when every app gives what the core gives. The core's test
`the_replays_for_the_apps_are_current` plays each recording the way a page does: after a finger moves, it asks
whether it is a long press and whether scrolling waits, and after a drawing stroke moves, how long until it becomes
a shape. It writes the outcome to `tests/fixtures/touch/replayed/<name>.json`, with the settings filled in and the
touches. For HarmonyOS, which can't read the repository in its tests, it also writes
`harmony/entry/src/test/TouchReplays.ets`. No recording may become a shape or a long press. After a change to the
touch rules, or a new recording, rewrite them with
`TOUCH_REPLAYS=write cargo test -p inkstead-core --test touch_recordings`; the test fails while they are stale.

Each app plays every replay through its own touch models and must give the same meaning for every touch and the same
answers:

| App | Test | Models |
|---|---|---|
| Android | `TouchReplayTest` (`testDebugUnitTest`); `TouchReplayOnCoreTest` (`testDebugTouchReplayOnCore`, run after it, the only JVM test that loads the core) | `StubPageTouchModel`; `NativePageTouch` on the core built for this computer (JNA, `core/target/debug` or `CARGO_TARGET_DIR`) |
| iPad, iPhone | `TouchReplayTests` in the simulator; `apple/scripts/touch-replay.sh` on the Mac without one | `StubPageTouchModel`; `CorePageTouchModel` on the core |
| HarmonyOS | `TouchReplay.test.ets` (local tests) | `StubTouchModel` (the native module doesn't load in local tests) |

