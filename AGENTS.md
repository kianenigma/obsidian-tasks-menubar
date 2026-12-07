# Notes for coding agents

Start with the [README](README.md) (features, build, project layout) and [TASKS.md](TASKS.md)
(roadmap). The short version:

- `MenuBar/` is the SwiftUI app; keep it thin. Logic goes in `VaultKit/`, with unit tests.
- `just test` runs the VaultKit tests, `just build` builds the app, `just check-snapshots` checks
  query results against the recorded Tasks plugin output. CI runs all three.
- `just run-sample` launches the app against `SampleVault/` with throwaway settings, so your real
  settings are never touched. `TestVault/` is the vault Obsidian opens for end-to-end checks.
- The app is read-only: it never writes to the vault.
- **New features go into the welcome guide.** `MenuBar/Onboarding/OnboardingView.swift` is how a
  new user learns the app. When a feature changes how the app is used (a new kind of tab, a
  setting worth knowing on day one, a new shortcut or gesture), add it to the guide in the same
  PR: a line on the step it belongs to, or a new step, with a screenshot of the step in the PR.
  Keep the guide short: it explains and sets up; full details go in Settings and the README.

## Pull requests

- One issue (or one checkbox of a checklist issue) per PR, branched from `master`. Say which
  issue it closes.
- Describe what changed and how you tested it: tests added, and what you checked by hand in the
  running app.
- **Add screenshots when the change is visible.** Any change to the panel, Settings, the
  menu-bar icon, alerts or the app icon carries a screenshot (before/after when that helps) in
  the PR description. Skip it only for changes with nothing to see (refactors, tests, CI, docs).
  - Capture the screen with `screencapture -x out.png` (or `-R x,y,w,h` for a region; the
    panel sits under the menu-bar icon in the top-right). Crop to what matters.
  - Upload with `Tools/pr-screenshot.sh <branch-name> out.png …`. It commits the images to the
    `pr-screenshots` branch and prints Markdown image links to paste into the description.
