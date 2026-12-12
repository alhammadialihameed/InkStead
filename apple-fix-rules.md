# Apple design fixes: rules for every area

Finished areas go into one train: the conductor merges all branches, builds once, tests once and takes the shots. You deliver a branch, not a PR.

1. Read the private AGENTS.md in the main checkout (/Users/ali/Documents/Inkstead/inkstead-m0/AGENTS.md) and never commit it. Work only in your own worktree. `git fetch origin` first, then make your branch from origin/main.
2. Your findings are in `apple-design-audit.md` on this branch, the boards under `boards/`. Look at the board and at the Lumen code before you write. A finding is an observation, not an order: when the app's way is better on the platform, or a decision in the code comments says otherwise, keep it and say so in your report.
3. Everything you build is real and wired: core, then native UI. No mock data, no buttons that do nothing. When a function needs a core change, stop at that function, write down the exact core API it needs, and finish the rest. Do not edit `core/`.
4. Everything stays behind the area's Lumen flag. With the flag off the old screen is unchanged.
5. Only touch the files of your area. Other branches are open: look at `git diff --stat origin/main...origin/lumen/apple-extras` and the same for `apple-knowledge-place`, `apple-voice` and `apple-notebook-pdf-review`, and keep your changes away from the lines they change.
6. English, Dutch and Arabic strings, right to left, dark mode, large text, VoiceOver labels, Reduce Motion. Glass on controls only.
7. Tests: unit tests for new logic, and one UI shot test per changed screen that the conductor can run.
8. Read all code again before you build. Then ONE small round: compile and your own unit tests, on one simulator. No full suites, no shot round. At most two Xcode runs on this Mac for everybody: slot with ~/.local/bin/inkstead-xcode-slot <owner>, simulator with ~/.local/bin/inkstead-sim <udid>, own derived data, release the slot at once. Never clear somebody else's slot, never shut down or erase a simulator. Reuse an xcframework from a worktree with the same core tree when there is one.
9. Run the repo's Python design checks (they need no slot).
10. Commit as Ali Hameed Alhammadi <313447910+alhammadialihameed@users.noreply.github.com>, imperative subject without prefix. No AI or tool attribution anywhere. Push early and often. Never force-push. No PR, no merging, no subagents.
11. When a platform API is new to you, read Apple's current documentation first.
12. When done: remove your derived data and report in Dutch to the orchestrator: branch, commit, what each finding became, test numbers, what did not run, what needs core.
