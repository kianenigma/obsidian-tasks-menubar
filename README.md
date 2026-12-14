<p align="center">
  <img src="MenuBar/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="128" alt="App icon">
</p>

<h1 align="center">Obsidian Tasks Menubar</h1>

<p align="center">
  Your <a href="https://obsidian.md">Obsidian</a> tasks in the macOS menu bar.<br>
  See what's on your plate <b>without opening Obsidian</b>.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/kianenigma/obsidian-tasks-menubar?include_prereleases&label=download&color=7c3aed" alt="Latest release"></a>
  <a href="../../actions/workflows/ci.yml"><img src="https://github.com/kianenigma/obsidian-tasks-menubar/actions/workflows/ci.yml/badge.svg?branch=master" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555" alt="Universal app">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download</b></a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <img src="docs/images/panel.png" width="480" alt="The task panel: a Dashboard tab with overdue tasks in red, today's tasks, and what's next">
</p>

It reads your vault's markdown files directly: no server, no account, no Obsidian plugin to install. It understands the [Obsidian Tasks plugin](https://publish.obsidian.md/tasks/) format (`📅` due, `⏫` priority, `🔁` recurrence, `#tags`, …) and runs ```` ```tasks ```` query blocks with **the Tasks plugin's own query engine**, bundled into the app, so results match what Obsidian shows. It's read-only and private: it never changes your notes, and nothing from your vault leaves your Mac.

> Not affiliated with or endorsed by Obsidian. "Obsidian" is a trademark of Dynalist Inc.

## How it works

You already keep tasks in Obsidian: checkboxes in your notes (`- [ ] Call Sam 📅 2026-12-08`), and perhaps a dashboard note full of ```` ```tasks ```` queries. The app turns them into **tabs** in a panel under its menu-bar icon. A tab shows either:

- **a note**: its tasks as written, plus the results of its ```` ```tasks ```` blocks, like a dashboard. Optionally just the part under one **heading**.
- **a query**: a Tasks query run over the whole vault, no note needed. You start with three: *Today*, *Overdue* and *Next 7 days*.

The first time you open the app, a short **welcome guide** walks you through this and sets it up with you: it explains the idea, you choose your vault, add your dashboard or to-do note (or one heading of it) as a tab, and pick the keyboard shortcut and launch at login. Every step can be skipped, and you can see it again any time from **Settings → General → Show Welcome Guide**.

<p align="center">
  <img src="docs/images/welcome-guide.png" width="640" alt="The welcome guide: a note with tasks and a dashboard with a tasks query become tabs in the panel">
</p>

## Install

Requires **macOS 14 (Sonoma) or later**.

1. Download the latest release from the [Releases page](../../releases/latest): either
   `obsidian-tasks-menubar.dmg` (open it and drag the app onto **Applications**) or
   `obsidian-tasks-menubar.zip` (unzip it and move **Obsidian Tasks Menubar** to **Applications**).
   It runs natively on Apple silicon and Intel Macs.
2. Open the app. macOS blocks it the first time (see below); allow it once and it opens normally from then on.

> **About the security warning.** Obsidian Tasks Menubar is free and open source, and isn't signed with a paid Apple Developer ID, so macOS will block it the first time you open it ("Apple could not verify…"). Click **Done**, then open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the message about the app. Or run once in a terminal:
>
> ```sh
> xattr -dr com.apple.quarantine "/Applications/Obsidian Tasks Menubar.app"
> ```
>
> Each release is signed separately, so after an update macOS may ask again whether the app can read your vault (for example in iCloud Drive).

The panel tells you when a new version is out (Settings → General → Updates). To update, download the new release and replace the app in Applications. Or build from source (below).

## Features

- **Menu-bar panel.** Click the checklist icon to see your tasks as compact rows: checkbox, description, priority, dates, tags.
- **Readable dates.** "Today", "Tomorrow", "Friday", "3 days overdue". Overdue tasks are red and tasks due today stand out; dates move on at midnight by themselves.
- **Overdue count (optional).** Settings → General → *Show overdue and due-today count* puts the number of open tasks due today or earlier, anywhere in the vault, next to the menu-bar icon. It also adds an automatic **Overdue & today** tab that lists exactly the tasks behind that number. Turn the tab off, or move it to the end of the tabs, in the same section.
- **Tabs.** Each tab shows either **a note** (optionally limited to one heading) or **a query**: the text of a Tasks query, run against the whole vault, no dashboard note needed. Make as many as you like (e.g. *Dashboard*, *Inbox*, *Work › This week*), reorder them, and export/import them as JSON.
- **Useful from the start.** A [welcome guide](#how-it-works) on first launch explains the app and helps you pick your vault and add your dashboard or to-do note as a tab. A new install (and every newly chosen vault) also starts with three query tabs: *Today*, *Overdue* and *Next 7 days*.
- **Runs `tasks` queries.** Point a tab at a note with ```` ```tasks ```` blocks (like a dashboard) and the app runs each query against the whole vault and shows the grouped, sorted results. A note with plain `- [ ]` tasks is shown as-is.
- **The full query language.** Boolean filters, relative dates, regex, `happens`, default (urgency) sort, `explain`-level errors for invalid queries: whatever your Tasks version supports, because it is the same engine (see below).
- **Your Tasks settings.** The app reads the Tasks plugin's settings from your vault (`.obsidian/plugins/obsidian-tasks-plugin/data.json`), so your custom statuses mean the same as in Obsidian (a status of type *Done*, *Cancelled* or *Non-task* counts as done, *On hold* as open) your *Global query* goes before every query, unless it says `ignore global query`, and with a *Global filter* only checkbox lines containing it are tasks.
- **Always current.** The app watches your vault, so edits made in Obsidian show up in the panel within a second or two of being saved. **Refresh** still rescans everything.
- **Click to open.** Clicking a task opens its note in Obsidian. Right-click a task to copy its text or its markdown line, or to show its note in Finder.
- **Read-only.** It never writes to your vault.
- **New-version notice.** Once a day the app asks GitHub for the latest release, and when a newer one is out, a note at the bottom of the panel links to it. It never downloads or installs anything. Turn it off in Settings → General → Updates.
- **Private.** No analytics, and nothing from your vault leaves your Mac. The app's only network request is that once-a-day check of GitHub's public list of releases (turn it off in Settings → General → Updates).

### How queries run

The app bundles the query engine from the [Tasks plugin's source](https://github.com/obsidian-tasks-group/obsidian-tasks) (MIT, currently 8.7.0) and runs it in JavaScriptCore, the JavaScript engine built into macOS. The app finds the task lines and each note's frontmatter and tags; the plugin's own code parses the tasks and does all filtering, sorting and grouping. An invalid query shows the plugin's error message, like in Obsidian. See [`TasksEngine/`](TasksEngine/README.md).

**JavaScript in queries.** `filter by function`, `sort by function` and `group by function` run JavaScript written in your notes. Like the Tasks plugin (since 8.0), the app refuses them unless you turn on **Settings → General → Queries → Allow JavaScript in queries**. Only turn it on for vaults whose notes you trust. Without it, such a query shows the plugin's "JavaScript is disabled" error.

## Using it

The [welcome guide](#how-it-works) sets everything up on first launch. To do it by hand instead:

1. Click the checklist icon in the menu bar, then **Choose Vault…** and pick your vault folder.
2. It starts with the *Today*, *Overdue* and *Next 7 days* tabs. To change them or add more, open **Settings** (the gear in the panel, or ⌘,) → **Tabs**. A tab shows either **a note** (type to search; optionally limited to a **heading**) or **a query**, typed as you would inside a ```` ```tasks ```` block. An invalid query shows the plugin's error as you type.
3. Use **+** under the tab list for more views. Click a tab in the panel to switch to it.
4. Under **General**, turn on **Launch at login** to start the app with your Mac. Move the app to Applications first: the login item points at the copy you turn it on from. You can also change it in System Settings → General → Login Items.

### Keyboard

**⌃⌥⌘T** opens (and closes) the panel from any app. Change or clear it in Settings → General → Keyboard.

The panel takes the keyboard as soon as it opens; there's no need to click it first.

| Key | Action |
|---|---|
| ↑ / ↓ | Move through the tasks |
| ↩ | Open the highlighted task in Obsidian |
| ⌘1 – ⌘9 | Switch to tab 1–9 |
| ⌘F | Filter the tasks on screen by text (description, tags, note name); also the **Filter** button at the bottom |
| ⌘R | Refresh |
| ⌘, | Settings |
| Esc | Clear the filter, then hide it, then close the panel |

While the Settings window is open the app shows a Dock icon, so the window can come to the front; it goes away when you close Settings.

If your vault is in iCloud Drive, macOS may ask once whether the app can read it. Allow it.

## Build from source

You need:

- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) and [just](https://github.com/casey/just): `brew install xcodegen just`

```sh
just run          # build and launch (uses your real settings)
just run-sample   # build and launch against ./SampleVault, with separate throwaway settings
just test         # run the VaultKit test suite
just package      # build a universal Release .app into dist/ as a zip and a DMG
just engine       # rebuild the bundled Tasks query engine (needs Node; see TasksEngine/)
```

Building the app does **not** need Node: the bundled engine (`VaultKit/Sources/VaultKit/Resources/tasks-engine.js`) is committed. Node is only needed to rebuild it, e.g. for a new Tasks release.

### Checking results against the real Tasks plugin

`TestVault/` is a small vault with dated tasks, a `Dashboard.md`, a `Compare.md` with about 20 queries and an `Advanced.md` with boolean, regex and relative-date queries. It is a real Obsidian vault: open it in Obsidian itself, and point the app at it too, so clicking a task opens it there.

One-time setup:

1. `just test-vault` downloads the Tasks plugin into `TestVault/.obsidian/plugins/` at the version the bundled engine is built from. The plugin's code isn't committed; its manifest and the vault's settings are.
2. In Obsidian, **Open folder as vault** → `TestVault/`. Trust the vault so the Tasks plugin loads.
3. In Obsidian's settings: switch on **General → Command line interface**, and in **Tasks** settings, switch on **JavaScript in Tasks queries** (the snapshots are recorded with it on; Tasks keeps it per device, not in the vault).

Then, with Obsidian running, run:

```sh
just compare TestVault Compare.md
```

It runs every query through both the real plugin and VaultKit and prints `IDENTICAL` or a diff. Prefix it with `ENABLE_JS=1` if JavaScript queries are enabled in Obsidian's Tasks settings, and with `TODAY=YYYY-MM-DD` to pin "today" on both sides.

CI can't run Obsidian, so the plugin's output for `Compare.md`, `Dashboard.md` and `Advanced.md` is recorded in `TestVault/.expected/`, and CI fails when VaultKit's output stops matching it. Run the same check locally with:

```sh
just check-snapshots
```

Both sides run with "today" pinned to 2026-12-07 (`TODAY` in `Tools/compare/snapshots.sh`), the day `TestVault`'s dates are written around, so the relative-date queries give the same results on any day.

#### Updating the snapshots after a Tasks release

1. Update the plugin in Obsidian, then the submodule to the same tag and rebuild the engine:
   `cd TasksEngine/upstream && git fetch --tags && git checkout <tag> && cd ../.. && just engine`
2. Run `just test-vault` to install the matching plugin version into `TestVault/`, and restart Obsidian (or reload the plugin) with `TestVault` open.
3. Run `just snapshot`.
4. Check `git diff TestVault/.expected`: changes there are the plugin's new behaviour. Run `just check-snapshots`, and commit the snapshots with the engine bundle.

Add a query to the snapshots by adding a `## Title` + ```` ```tasks ```` block to one of the three notes and re-recording.

The `.xcodeproj` is generated from `project.yml` and isn't committed; `just build` regenerates it.

## Releasing

Releases are built by GitHub Actions ([`.github/workflows/release.yml`](.github/workflows/release.yml)) when a `v*` tag is pushed:

1. Make sure `master` is green and has everything for the release.
2. Tag it and push the tag:

   ```sh
   git checkout master && git pull
   git tag v0.2.0
   git push origin v0.2.0
   ```

3. The workflow runs the tests, builds a universal (Apple silicon + Intel), ad-hoc signed app with `Tools/package.sh`, and publishes a GitHub Release with `obsidian-tasks-menubar.zip`, `obsidian-tasks-menubar.dmg`, `SHA256SUMS.txt` and notes generated from the merged pull requests. Edit the notes on GitHub afterwards if you like.

The version (`CFBundleShortVersionString`) comes from the tag, so there is no version to bump in `project.yml`; the build number (`CFBundleVersion`) is the number of commits. A tag with a suffix, like `v0.2.0-beta.1`, is published as a pre-release with version `0.2.0`. Running the workflow again for the same tag replaces the files and keeps the notes.

`just package 0.2.0` builds the same files locally. Pull requests that change the packaging (the workflow, `Tools/package.sh`, `project.yml`, `Info.plist`) run the same build without publishing and keep the files as a workflow artifact for a week.

## Project layout

```
project.yml    XcodeGen spec (the .xcodeproj is generated from it)
MenuBar/       The SwiftUI menu-bar app: panel, task rows, tabs, settings
VaultKit/      Swift package with the real logic: markdown + task parsing, vault scanning,
               running the bundled Tasks engine, tabs storage. Fully unit-tested, no UI.
TasksEngine/   Builds the Tasks plugin's query engine (git submodule) into one JS file
SampleVault/   A small vault with edge cases, used by `just run-sample` and for manual testing
TestVault/     Fixture vault, opened in Obsidian, for comparing results against the real Tasks plugin
Tools/compare/ The comparison tools (`just compare`, `just snapshot`, `just check-snapshots`)
Design/        The app icon's source (AppIcon.svg); `just icon` renders it into MenuBar/Assets.xcassets
Tools/package.sh  Builds the release zip and DMG (`just package`, and the release workflow)
docs/          Design notes, research, and the README screenshots (docs/images/)
```

## History

This project started as "Obsidian Sidecar", an iOS app and home-screen widget plus this menu-bar app. It is now Mac-only. The iOS code is kept at the [`ios-prototype`](../../tree/ios-prototype) git tag.

## License

[MIT](LICENSE)
