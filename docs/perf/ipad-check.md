<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

# The Phase 1 check on a real iPad

Phase 1 ends when the budgets in [budgets.md](budgets.md) hold on the simulators and the owner feels it on an iPad
with the Apple Pencil (ROADMAP.md, Phase 1). This is that check: first how it feels, then the numbers a trace gives.
Each step names the issue it closes or reopens.

## The build

Either of these, on the iPad Air 11 (M2) or newer:

- **TestFlight**: a build from `apple/scripts/archive-release.sh <build> --upload` (the owner's account and signing).
  It has the owner's own notebooks; Settings › About › For testers › Add the performance notebook adds the 50 pages of
  handwriting (TestFlight and debug builds only, never the App Store's).
- **Xcode, on a cable**: the `Inkstead` scheme in the Release configuration, with the launch arguments
  `-demo.perf -perf.frames`. It adds the performance notebook (50 pages of handwriting) and logs frames and hitches
  under the `perf` category, which Console.app shows for the iPad.

## How it feels (5 minutes)

Take a notebook with many full pages (the performance notebook, or one of your own).

| Step | What should happen | Issue |
|---|---|---|
| 1. Write ten lines quickly with the Pencil, lifting it between words | The ink stays under the tip; no pause when the Pencil lifts | #182 |
| 2. Scroll down through ten pages with one finger, slowly and with a flick | Smooth all the way; no jolt when the scroll comes to rest on a page | #180 |
| 3. Right after a scroll stops, write on the page | The Pencil writes at once | #180 |
| 4. Pinch in, hold, pinch out | Smooth while the fingers move; the ink is sharp again within a moment of letting go | #181 |
| 5. Back to the library, open the notebook again, five times | Back answers at once; the page with its ink shows in about a fifth of a second | #183 |
| 6. Two-finger scroll, a short tap with the finger, a straight line with the Pencil | Each does what it looks like: a scroll is never taken as a line or a page tap | #247 |
| 7. Steps 2 and 4 again with a hardware keyboard attached (Magic Keyboard or Smart Keyboard) | The same as without it | #261 |

Anything that feels wrong: note the step and what you saw. A screen recording (Control Centre) helps.

## The numbers (with the iPad on a cable)

1. In Xcode, Product › Profile with the Release configuration, and choose the **Time Profiler** template; add the
   **Hangs** and **Animation Hitches** instruments.
2. Record steps 2, 4 and 5 above, about 30 seconds in all.
3. Save the trace and attach it to #180, or share it.

What the trace answers:

- **#261, UIKit's focus pass.** In the simulator, after every scroll or zoom ends, `-[UIFocusSystem
  updateFocusIfNeeded]` holds the main thread 18 to 36 ms, about once a second for a few seconds. In the Time Profiler
  call tree, search for `updateFocusIfNeeded`: if it is there on the iPad without a keyboard, the editor's views have to
  be kept out of the focus search; if it is only there with a keyboard, it matters less.
- **Hitches.** Animation Hitches lists every late frame; the budget is none longer than one frame (8.3 ms at 120 Hz)
  while scrolling and zooming.
- **Writing.** In the `perf` log of a Release build run with `-perf.frames`, the ink latency (touch event to frame) per
  2 s; the budget is a median of one frame.
