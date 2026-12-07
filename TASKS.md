# Roadmap — v1 (macOS menu bar, read-only)

Decisions (2026-12-07):

- **Mac menu-bar app only.** The iOS app + widget are shelved; their code is at the `ios-prototype` tag.
- **Read-only for v1.** The app never writes to the vault. Completing / adding tasks comes later.
- **Free, open source (MIT), no Apple Developer account.** Releases are ad-hoc signed and not
  notarized; users allow the app once in System Settings → Privacy & Security.
- **Name:** Obsidian Tasks Menubar. Bundle ID `io.github.kianenigma.obsidian-tasks-menubar`.
- Obsidian **Bases** stays out of scope (closed source, no engine to reuse — see `docs/major-items-research.md`).

Each item below becomes a GitHub issue. Items within a phase are independent and can be worked
on in parallel.

## Phase 0 — groundwork ✅

- Remove the iOS app, widget and iOS-only VaultKit code; tag `ios-prototype`.
- Rename to Obsidian Tasks Menubar; new bundle ID with a one-time migration of old settings.
- Split the panel UI into separate files (`MenuBar/Panel`, `MenuBar/Settings`, `MenuBar/Support`).
- README, MIT license, CI (VaultKit tests + app build on every push/PR).

## Phase 1 — core

1. **Auto-refresh.** Watch the vault for file changes (FSEvents), re-parse only changed files, and
   refresh when the panel opens. Today the app scans only on launch, on vault change and on the
   Refresh button.
2. **Settings window.** Move settings out of the panel into a standard macOS Settings window
   (vault, tabs, panel size). Add **Launch at login** (`SMAppService`).
3. **Query tabs + starter tabs.** A tab can hold a Tasks query directly instead of pointing at a
   note. Ship ready-made *Today*, *Overdue* and *Next 7 days* tabs so a new user sees something
   useful without building a dashboard note first.
4. **Wider query support.** `AND` / `OR` / `NOT` boolean filters; relative dates (`in 7 days`,
   `this week`, `next month`, …); `done` date filters; `happens`. VaultKit-only.
5. **Compare against the real Tasks plugin.** In CI, run the official (MIT) Tasks query engine in
   Node over `SampleVault` and check that VaultKit returns the same tasks for a set of queries.

## Phase 2 — polish

6. **Readable dates.** "Today", "Tomorrow", "3d overdue"; overdue in red; optional
   overdue / due-today count next to the menu-bar icon.
7. **Keyboard control.** ↑/↓ to move, ↩ to open in Obsidian, ⌘1–9 to switch tabs, ⌘F to filter,
   ⌘R to refresh, ⌘, for Settings.
8. **Right-click menu on a task.** Open in Obsidian, copy task text.
9. **App icon** (must not use Obsidian's logo).

## Phase 3 — release

10. **Release workflow.** On a `v*` tag, GitHub Actions builds the Release app, zips it (and/or a
    DMG) and attaches it to a GitHub Release. README install steps cover the Gatekeeper prompt.
11. **Update check.** On launch, check GitHub Releases for a newer version and offer a link.
    (No Sparkle for v1.)
12. **Homebrew tap** (own tap; the official cask repo won't take apps that fail Gatekeeper).
13. **Announce** on the Obsidian forum and r/ObsidianMD.

Known release caveat: ad-hoc signatures differ between builds, so macOS may ask again for
iCloud Drive / folder access after each update.

## Later (after v1)

- Complete tasks from the panel (incl. 🔁 recurrence, done date), with undo.
- Quick add: capture field + global hotkey, writing to a chosen inbox note/heading.
- Shortcuts / Spotlight actions ("What's due today", "Add task").
- Due-date notifications.
- Multiple vaults.
