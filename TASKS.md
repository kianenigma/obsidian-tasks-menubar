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
- Test vault + `just compare` tool. Fixed 5 differences from the real Tasks plugin that it found:
  cancelled tasks matched `not done`; `starts` dropped tasks with no start date; and the labels of
  `group by` priority / status / folder / filename / path / date groups.
- Queries now run on the Tasks plugin's own engine (see Phase 1, item 4), which replaced the
  Swift query engine and its "Not applied" lines.

## Phase 1 — core

1. **Auto-refresh.** Watch the vault for file changes (FSEvents), re-parse only changed files, and
   refresh when the panel opens. Today the app scans only on launch, on vault change and on the
   Refresh button.
2. **Settings window.** Move settings out of the panel into a standard macOS Settings window
   (vault, tabs, panel size). Add **Launch at login** (`SMAppService`).
3. **Query tabs + starter tabs.** A tab can hold a Tasks query directly instead of pointing at a
   note. Ship ready-made *Today*, *Overdue* and *Next 7 days* tabs so a new user sees something
   useful without building a dashboard note first.
4. ✅ **Full query support via the Tasks plugin's own engine.** Instead of extending a Swift
   reimplementation, the plugin's query code (MIT, git submodule at `TasksEngine/upstream`) is
   bundled with esbuild and run in JavaScriptCore. Every query feature works, including boolean
   filters, relative dates, regex, `happens` and the default urgency sort. Note frontmatter and
   inline tags are passed in; queries run off the main thread. JavaScript queries
   (`… by function`) are off unless the user enables **Allow JavaScript in queries**, matching
   Tasks 8.x. The Swift query engine was deleted.
5. **Compare against the real Tasks plugin in CI.** `just compare` diffs the app against the plugin
   running inside Obsidian (via the Obsidian CLI), using `TestVault/`. On 2026-12-07 (Tasks 8.7.0)
   `Compare.md`, `Dashboard.md` and `Advanced.md` matched. Now that the engine is the plugin's own
   code, what's left to check is the Swift side (finding task lines, frontmatter, tags) and the
   `obsidian` shim. CI can't run Obsidian; a cheaper check is to snapshot the plugin's output for
   `TestVault/` and diff against it.

## Phase 2 — polish

6. ✅ **Readable dates.** "Today", "Tomorrow", "3d overdue"; overdue in red; optional
   overdue / due-today count next to the menu-bar icon (counts open tasks across the whole vault).
7. ✅ **Keyboard control.** ↑/↓ to move, ↩ to open in Obsidian, ⌘1–9 to switch tabs, ⌘F to filter,
   ⌘R to refresh, ⌘, for Settings.
8. ✅ **Right-click menu on a task.** Open in Obsidian, copy task text.
9. ✅ **App icon** (must not use Obsidian's logo).
10. **UI issues found in the E2E run (2026-12-07):**
    - ✅ When a description is long, the file-name column is squeezed to "2…d". Truncate the
      description first and give the file name a minimum width.
    - ✅ Tabs that don't fit are cut off ("Bad…") with no hint that the bar scrolls, and the selected
      tab isn't scrolled into view.
    - ✅ A tab whose heading doesn't exist says "Nothing to show for this file/heading yet." It should
      say the heading wasn't found.
    - ✅ Nested subtasks are shown flat, with no indent. (Tasks written in a note tab's note are
      indented now; query results stay flat, as in the Tasks plugin without `show tree`.)
    - ✅ Scheduled ⏳ and start 🛫 dates aren't shown on rows (only due).
    - ✅ Task rows have no accessibility labels (VoiceOver reads only "button").
    - ✅ The count next to the tabs added up every block, so a task in two blocks counted twice.
      It now counts each task once.
    - ✅ "Not applied" lines are gone: the plugin's engine runs every query, and an invalid one
      shows the plugin's error like Obsidian does.

## Phase 3 — release

10. ✅ **Release workflow.** On a `v*` tag, GitHub Actions builds the Release app (universal),
    zips it and makes a DMG, and attaches both to a GitHub Release with generated notes. The
    version comes from the tag. README install steps cover the Gatekeeper prompt.
11. ✅ **Update check.** On launch and at most once a day, check GitHub Releases for a newer
    version and show a link in the panel's footer. Settings → General → Updates turns it off.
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
