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
