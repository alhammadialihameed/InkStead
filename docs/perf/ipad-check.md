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

## The trace, step by step (with the iPad on a cable, about 20 minutes)

A trace is the only thing that can close #180, #181, #183 and #261: the simulator's numbers are in
[budgets.md](budgets.md), and the question left is whether the same late frames happen on the iPad. A TestFlight build
cannot be traced (Apple does not let Instruments attach to it), so this uses a Release build from Xcode.

### Once: get the build ready (on the Mac, about 10 minutes)

1. Make sure the checkout is up to date: `git pull` in the repository.
2. Build the core for the iPad and put it in place, in Terminal:

   ```sh
   cd core && scripts/build-apple.sh && cd ../apple && scripts/link-core.sh && scripts/generate.sh
   ```

3. Open `apple/Inkstead.xcodeproj` in Xcode.
4. Select the **Inkstead** target › **Signing & Capabilities** and choose your team under **Team** (your own Apple
   account; Xcode makes the signing itself).
5. **Product › Scheme › Edit Scheme…** › **Profile** (left column):
   - **Info** tab: Build Configuration **Release**.
   - **Arguments** tab, under Arguments Passed On Launch, add two lines: `-demo.perf` and `-perf.frames`. The first
     adds the performance notebook (50 pages of handwriting); the second makes the app log every late frame.
   - Close.

### Each time: record (about 10 minutes)

1. Connect the iPad with a USB-C cable, unlock it and tap **Trust** if it asks. Take any keyboard off the iPad.
2. In Xcode, choose the iPad as the run destination (the bar at the top of the window).
3. **Product › Profile** (⌘I). Xcode builds and opens Instruments. Choose the **Time Profiler** template.
4. In Instruments, click **+** (top right) and add **Hangs** and **Animation Hitches**. Instruments remembers this.
5. Optional but useful: open **Console.app** on the Mac, choose the iPad on the left, type
   `subsystem:org.inkstead.app category:perf` in the search field and click **Start**. It shows the app's own lines
   (`late frame`, `main thread busy`, `uikit: focus update`, `open notebook took`).
6. Click the red record button in Instruments. The app opens on the iPad. Then, without pausing between them:

   | # | Do | About | For |
   |---|---|---|---|
   | a | Open **Performance notebook** from the library | 5 s | #183 |
   | b | Scroll down ten pages with one finger: five slow scrolls, then five flicks; let each come to rest | 30 s | #180, #261 |
   | c | Pinch in, hold a second, pinch out; three times | 15 s | #181 |
   | d | Write three lines with the Pencil | 15 s | #182 |
   | e | Back to the library, open the notebook again; three times | 20 s | #183 |
   | f | Put the iPad down and touch nothing | 10 s | #261 |
   | g | Write ten short words with the Pencil, pausing about half a second between them; then scroll with one finger and, while it scrolls, touch the Pencil to the page; three times | 40 s | #182 |

   **Step g with and without `-perf.strokeSplits` (#182).** Trace step g twice on the same build, once as is and once with the
   launch argument `-perf.strokeSplits` (it can go in the same run as the other `-perf.` flags, one trace each way). It
   turns on three fixes, which stay off until these numbers show they help:
   - the page list is read again after an autosave once the pen has rested a second, not in the middle of the next word
     (the save lands 0.5 s after a pen-up; compare the late frames between the words);
   - can undo, can redo and the stroke count are set only when they change, so a pen-up doesn't run the bars again
     for nothing;
   - at pen-up each new stroke shows in a small layer of its own, and the strokes go into the page bitmap together
     once the pen has rested 0.8 s: drawing each stroke into the bitmap and making its image copied the whole bitmap
     at every stroke. Compare `pen-up: dry image` (without) with `pen-up: pending ink` and `rest: merge pending ink`
     (with).
   The scroll that turned into "Straight line" is fixed without a flag (fix/apple-scroll-not-held-finger); in step g
   the pen landing during the scroll should leave the scroll going with or without this flag.

7. Click stop. **File › Save As…** and save it as `ipad-no-keyboard.trace` on the Desktop.
8. Attach the keyboard (Magic Keyboard or Smart Keyboard) and do steps 6 and 7 again; save as `ipad-keyboard.trace`.
9. If Console.app ran: **Edit › Select All**, copy, and paste into a text file `ipad-perf-log.txt` on the Desktop.

That is all. Say where the files are; they are read with `xcrun xctrace export` and the numbers go into
[budgets.md](budgets.md) and the issues.

### What the traces answer

- **#261, UIKit's focus pass.** On the simulator, after every scroll, Back and notebook open, UIKit re-evaluates
  focus about once a second for a few seconds, 5 to 16 ms each time (`-[UIFocusSystem updateFocusIfNeeded]`). In the
  Time Profiler call tree, search for `updateFocusIfNeeded`. In the no-keyboard trace it decides whether the editor
  has to be kept out of the focus search. Keyboard navigation has to keep working, so the keyboard trace shows what
  that costs.
- **#180 and #181, late frames.** Animation Hitches lists every late frame. The budget is none longer than one frame
  (8.3 ms at 120 Hz) while scrolling and zooming. On the simulator, a page change at the end of a scroll still leaves
  one frame of about 34 ms.
- **#183, Back and opening a notebook.** `open notebook took` and `back took` in the log; the budgets are 200 ms and
  100 ms. On the simulator they take 35 and 32 ms, and the worst frame while a notebook opens is 67 to 90 ms.
- **#182, writing.** The ink latency in the log (`ink latency p50`), per 2 s; the budget is a median of one frame.
