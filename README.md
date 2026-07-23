# Obsidian Sidecar

An **iOS and macOS** companion for [Obsidian](https://obsidian.md) vaults, focused on **seeing and capturing tasks without opening Obsidian** — from your iPhone home screen (a widget) or your Mac menu bar. It reads and writes plain markdown in your vault directly — no server, no account, no Obsidian plugin required — and speaks the [Obsidian Tasks plugin](https://publish.obsidian.md/tasks/) emoji format (`📅` due, `⏫` priority, `🔁` recurrence, `#tags`, …).

## What it does today

### iOS app (3 tabs)

- **Vaults** — link one or more Obsidian vaults via the iOS file picker (access persists via security-scoped bookmarks). Each vault shows whether the Tasks plugin is *enabled* (authoritative: it's in `.obsidian/community-plugins.json`). Per-vault actions (tap / swipe / long-press): **Open in Obsidian** (`obsidian://open`) and **Delete**.
- **Widgets** — an engaging catalog: what the View Tasks widget does, sample configurations, the two tap behaviors, and install steps.
- **Settings** — debug reseed of the sample vault.
- **Task composer** (not a tab) — reached as a widget tap target: a form (description, 5-level priority, due date, recurrence, tags) with a live preview that appends the rendered line to the chosen file/heading.

### iOS widget (iOS 17+, view-only, configurable per instance)

- **View Tasks** — shows tasks from a chosen vault / file / optional heading; the **File** field autocompletes from the vault's markdown files. Small / medium / large / extra-large (3–20 rows). Refreshes hourly. Per-widget **tap action**: open the file in Obsidian, or open Sidecar's composer pre-pointed at that file + heading. (Does not yet resolve `tasks` query blocks — see status below.)

### macOS menu-bar app (macOS 14+)

- A `MenuBarExtra` app: click the checklist icon in the menu bar to glance at your tasks. Compact **single-line** rows (checkbox · description · priority · due · tags), grouped by section / query group.
- **Configurable like the widget** — a Settings pane lets you pick the **vault folder**, a **file** (autocompletes from the vault's markdown), and an optional **heading**.
- **Resolves `tasks` query blocks.** Point it at a file containing ```` ```tasks ```` queries (e.g. a Dashboard) and it runs them against the whole vault, showing the resolved, grouped, sorted results. Point it at a plain task list (e.g. an ASAP note) and it renders those tasks directly.
- **No Apple Developer account required** — it's a non-sandboxed app, ad-hoc signed ("Sign to Run Locally"): full file access, no App Group, no 7-day expiry.

### Under the hood

- `VaultKit` (local Swift package) does the real work: markdown heading/section parsing, a canonical Tasks-plugin parser/renderer that round-trips task lines, security-scoped bookmark storage in an App Group (`group.io.parity.obsidian-sidecar`, shared between the iOS app and its widget), and `NSFileCoordinator`-wrapped reads/writes (safe with iCloud-synced vaults).
- **Native Tasks query engine** (`TasksQuery` + `VaultScanner`) reimplements the common subset of the Obsidian Tasks query language over a whole-vault task index: `path`/`filename`/`description includes` (and `does not include`), `done`/`not done`, date presence and `before`/`after`/`on`, `priority is [not] none|<level>|above|below`, `tag includes`, `sort by`, `group by`, and `limit` — plus the common `group by function task.file.path` and `sort by function …dddd` cases. Query lines it can't parse are **surfaced in the UI**, never silently dropped (so results are honest, not subtly wrong).
- iOS writes are append-only: the app adds task lines but never rewrites or deletes existing content.
- Debug iOS builds seed a bundled **sample vault** on first launch (Settings has a "reseed" button).

### Status / not yet supported

- **Query resolution** works in the **macOS menu-bar app** (native subset above). Not covered — flagged as "not applied" when encountered: boolean `AND`/`OR`/`NOT`, `filter by function` / arbitrary JS, regex matches, and free-form relative dates beyond `today`/`tomorrow`/`yesterday`.
- The **iOS widget** does not yet resolve queries — WidgetKit's memory/JIT limits call for a hybrid "app builds an index, widget reads it" approach (see **M1** in `TASKS.md`).
- **Obsidian Bases** is out of scope: it's closed-source with no reusable engine (see `docs/major-items-research.md`).
- Also planned: editing/completing tasks from the app; recurrence expansion; Setext (`===`) headings.

## Project layout

```
project.yml   XcodeGen spec — the .xcodeproj is generated, edit this instead
App/          SwiftUI iOS app (vault list, composer, settings, sample vault)
Widget/       iOS WidgetKit extension (View Tasks widget, App Intents, entities)
MenuBar/      macOS menu-bar app (MenuBarExtra panel, settings, query resolution)
VaultKit/     Local SPM package: vault access, markdown + task parsing, query engine (tested)
```

## Requirements

- Xcode 16+ (verified with Xcode 26.5)
- Deployment targets: iOS 17+, macOS 14+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen` (the `.xcodeproj` is generated from `project.yml`)
- [just](https://github.com/casey/just) (optional, for the shortcuts below): `brew install just`

## Run the macOS menu-bar app

No Apple Developer account needed — it builds and runs locally with ad-hoc signing.

```sh
just run-mac     # build + launch the menu-bar app
just build-mac   # build only
```

Or manually:

```sh
xcodebuild -project ObsidianSidecar.xcodeproj -scheme ObsidianSidecarMenuBar \
  -destination 'platform=macOS' build
open ~/Library/Developer/Xcode/DerivedData/ObsidianSidecar-*/Build/Products/Debug/ObsidianSidecarMenuBar.app
```

Then click the menu-bar **checklist** icon → the **gear** to configure: pick a vault folder, a file (autocompletes), and an optional heading. The vault defaults to a path hard-coded in `MenuBarModel` — change it in Settings. macOS may prompt once to allow reading files in iCloud Drive; allow it.

## Run the iOS app + widget (simulator)

```sh
just run    # build + boot simulator + install + launch
just gen    # regenerate .xcodeproj after editing project.yml
```

Or fully from the command line:

```sh
xcodebuild -project ObsidianSidecar.xcodeproj -scheme ObsidianSidecar \
  -destination 'platform=iOS Simulator,name=iPhone 17' build

xcrun simctl boot "iPhone 17" 2>/dev/null; open -a Simulator
xcrun simctl install "iPhone 17" \
  ~/Library/Developer/Xcode/DerivedData/ObsidianSidecar-*/Build/Products/Debug-iphonesimulator/ObsidianSidecar.app
xcrun simctl launch "iPhone 17" io.parity.obsidian-sidecar
```

To try the widget: run the app once, then long-press the home screen → **Edit** → **Add Widget** → search "Obsidian Sidecar". Long-press a placed widget → **Edit Widget** to pick the vault, file (autocompletes), heading, and tap action.

## Run the tests

VaultKit (parser, renderer, markdown document, vault validation, and the Tasks query engine) has a plain SPM test suite — **50 tests**, all headless (no simulator needed):

```sh
just test        # or: cd VaultKit && swift test
```

## Running the iOS app on a real device

Simulator builds need no signing (ad-hoc). To run on a physical iPhone, set a `DEVELOPMENT_TEAM` in `project.yml` and regenerate — a free Apple ID "Personal Team" works (7-day install expiry). The iOS app and its widget share an App Group entitlement. (The macOS menu-bar app needs none of this — it runs locally with no account, as above.)
