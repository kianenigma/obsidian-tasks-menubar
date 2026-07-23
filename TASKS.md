# Sidecar — Task Plan

Derived from `PROMPT.md`. Each item validated against the current code. Checkpoint 1 =
all "small" items implemented + validated on device with a fresh build; then we discuss
the major items based on the research agents' findings.

## Small items (implement now, one by one, with tests + sample-vault edge cases)

### S1 — Accurate Tasks-plugin detection
- **Now:** `VaultValidator.detectTasksPlugin` returns true if the plugin *folder* exists OR
  the id is in `community-plugins.json`. Folder-exists is a false positive (installed but
  disabled), and the indicator is only a UX hint (we parse markdown ourselves either way).
- **Do:** treat **enabled** (`community-plugins.json` contains `obsidian-tasks-plugin`) as the
  authoritative signal; keep "installed" (folder) as a separate, weaker state. Adjust the row
  label accordingly. Tests for: enabled, installed-but-not-enabled, absent, malformed JSON.

### S2 — File-path autocomplete in widget config
- **Now:** `ViewTasksIntent.relativePath` is a free-text `String` `@Parameter`.
- **Do:** back it with a `VaultFileEntity` + dynamic options query that lists `.md` files in the
  *currently selected* vault (parameter dependency on `vault`). Falls back gracefully if no vault.

### S3 — Per-widget tap action
- **Now:** View widget is not tappable.
- **Do:** add `tapAction` enum parameter to `ViewTasksIntent`:
  - **A — Open in Obsidian:** `obsidian://open?vault=<name>&file=<path>` (heading jump only via
    Advanced URI plugin if present — document the limitation).
  - **B — Open composer:** existing `obsidian-sidecar://compose?...` deeplink.
  - Wire via `.widgetURL(...)`.

### S4 — View-only widgets (remove Add-Task widget)
- **Do:** delete `AddTasksWidget`, `AddTasksConfigIntent`, `QuickInsertTaskIntent`,
  `Views/AddTaskWidgetView`, `VaultEntity` usages tied to them; trim `WidgetBundle` to just
  `ViewTasksWidget`. Keep `TaskComposerView` (it's the target of tap-action B).

### S5 — Three pages only
- Tabs already are Vaults / Widgets / Settings.
- **Vaults:** remove `VaultDetailView` + `FileTaskListView` navigation and the in-app "quick
  task" entry. Each vault row gets actions: **Open in Obsidian**, **Delete**. No vault browsing.
- **Widgets:** richer, more engaging explanation + more sample configurations.
- **Settings:** unchanged for now (debug reseed).

### S6 — Parser: pick up simple tasks amid text + query blocks  ← root cause found
- **Bug:** `MarkdownDocument` ignores fenced code blocks. A `#`-prefixed line inside a
  ```` ```tasks ````/```` ```dataview ```` block is read as a heading, so `bodyRange` ends early
  and real tasks below the block are dropped. `- [ ]` inside code blocks also falsely parse.
- **Do:** track ```` ``` ````/`~~~` fenced regions; exclude them from heading detection AND task
  scanning. Widen `TaskParser` checkbox to Tasks' status chars (` `=todo, `x`/`X`=done,
  `/`=in-progress, `-`=cancelled, other=custom/non-done).
- **Tests + fixtures:** sample vault file mixing prose, a ```` ```tasks ```` query (with a `#`
  line inside), a ```` ```base ```` block, and a plain `- [ ]` task that must be found.

### Cross-cutting
- Add edge cases to the seeded sample vault so all of the above are visually verifiable on device.
- Unit tests live in `VaultKit/Tests`. Keep `swift test` green.

**Status: all small items DONE.** `swift test` = 37 passing. App builds + runs in the simulator.
Sample vault gained `Queries.md` (prose + ```tasks query w/ a `#` line inside + ```base block +
real/in-progress/cancelled tasks) to make S6 and custom statuses verifiable by hand.

## Round 2 small items (post first device test) — DONE

- **N1 — Insert tasks at the top.** `MarkdownDocument.prependTaskLine` (replaces `appendTaskLine`):
  inserts right after the heading line, or at the top of the file after any YAML frontmatter when no
  heading. `VaultStore.appendTask` → `addTask`. Tests cover heading/no-heading/frontmatter/missing-heading.
- **N2 — Per-widget "Show completed" toggle (default off).** `ViewTasksIntent.showCompleted`; provider
  filters to `isActionable` (hides done + cancelled) unless enabled.
- **N3 — Open-file-in-Obsidian fix.** Widget now resolves the vault's real folder name from the shared
  store by id (not the entity's cached `name`), passes the exact relative path (no `.md` stripping), and
  falls back to opening the *vault* when no file is selected. Couldn't verify on device (no Obsidian in
  the simulator) — Kian to confirm; most likely earlier failure was an unset File field defaulting to a
  non-existent `Inbox.md`.

## Major items — research complete, decision at checkpoint

### M1 — Resolve Obsidian **Tasks query blocks** in the widget  (feasible)
A file's ```` ```tasks ```` query resolves (in Obsidian) to N tasks gathered across the vault; we want
those N in the widget. **Findings:** the official plugin is open-source (MIT); its parse/filter/sort
code (`src/Query/**`, `src/Task/Task.ts`) is pure TypeScript with a clean
`Query.applyQueryToTasks(Task[])` entry point — genuinely portable. Real runtime deps: `chrono-node`
(relative dates), `rrule` (recurrence), `moment` (via `window.moment` shim). The collection step
(read+parse every `.md`) is Swift work we already do per-file.
**Hard constraint:** a WidgetKit extension is JIT-less and capped ~30 MB; don't run JS or scan the
whole vault there. **Recommended (hybrid):** do vault scan + incremental index in the **app**, write a
compact tasks index to the App Group; the **widget** reads the index and applies filters. v1 =
reimplement the common query subset in Swift (`done/not done`, `due/scheduled/start before|after|on`,
`priority is`, `path/folder/filename includes`, `tag`, `sort by`, `limit`, basic `group by`); optionally
embed the official JS engine **in the app only** later for exact fidelity on edge cases.

### M2 — Resolve Obsidian **Bases**  (DROPPED — out of scope, 2026-07-04)
> **Decision:** not building this. Kept below for the record only — Bases is a closed-source moving
> target with nothing official to reuse, so it isn't worth a from-scratch interpreter for this app.

**Findings:** Bases is part of Obsidian's **closed-source** core (since 1.9, 2025). No open spec/grammar,
no open-source `.base` parser, and the plugin API only hands back *pre-computed* results — so there is
**nothing official to reuse or run**. Native Swift clean-room reimplementation is the only path:
`.base` is YAML (easy, use Yams), frontmatter reading is easy/already-done, but the **JS-flavored
filter/formula language** (interpreter, Moment.js formatting, list/date methods, backlink graph) is the
expensive part. Recommended: **MVP subset** (comparisons, `and/or/not`, `file.hasTag/inFolder`,
note-property access, simple `if()`, single table view with `order`/`limit`/`groupBy`); explicitly
exclude backlinks, exact Moment formatting, chained formulas/summaries. Est. ~1–2 weeks for the subset.

**Checkpoint decision (2026-07-04, Kian):** DO M1 only, via the hybrid approach (native Swift query
subset first). **M2 (Bases) is dropped — out of scope**, not just deferred — revisit only if real
`.base` usage demands it later.

## Checkpoint 1
1. ✅ All small items implemented, `swift test` green (38), sample vault carries edge cases.
2. ✅ Day-to-day validation now runs in the **simulator** (`just run`) — no device round-trip needed.
   (A signed device build is still possible later via a Personal Team, but is no longer required for dev.)
3. ✅ M1/M2 decision made: **M1 only** (hybrid, native subset first); **M2 dropped**. See above.

## Future / backlog (not yet scheduled)

### F1 — Rethink the Settings page
- **Now:** the iOS **Settings** tab is only a debug reseed of the sample vault; the macOS menu-bar
  **Settings** pane picks vault / file / heading. Kian finds the current Settings unclear — it isn't
  obvious what it's for.
- **Do:** a design pass on what Settings should be and surface. TBD what belongs there (defaults,
  vault management, display options, refresh cadence…) — needs a decision before building.

### F2 — Auto-refresh (if feasible) — widget **and** menu-bar app
- **Now:** the iOS widget refreshes on an hourly WidgetKit timeline. The macOS menu-bar app
  (`MenuBarModel.rescan()`) only scans on launch and on vault change, with a manual `refresh()` — so
  both surfaces go stale when the vault changes underneath them.
- **Do:** investigate keeping displayed tasks fresh automatically on **both** surfaces:
  - **Menu-bar app:** re-scan on a timer and/or watch the vault for file changes (e.g. `DispatchSource`
    / `FSEvents` / `NSFilePresenter`), and refresh when the panel opens, so it updates without a manual
    `refresh()`.
  - **Widget:** trigger `WidgetCenter.reloadTimelines(...)` from the app on writes / vault changes;
    bounded by WidgetKit's refresh budget — hence "if possible".
