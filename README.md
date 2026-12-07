# Obsidian Tasks Menubar

A small macOS menu-bar app that shows the tasks in your [Obsidian](https://obsidian.md) vault, so you can see what's on your plate **without opening Obsidian**.

It reads your vault's markdown files directly: no server, no account, no Obsidian plugin to install. It understands the [Obsidian Tasks plugin](https://publish.obsidian.md/tasks/) format (`📅` due, `⏫` priority, `🔁` recurrence, `#tags`, …) and runs ```` ```tasks ```` query blocks itself.

> Not affiliated with or endorsed by Obsidian. "Obsidian" is a trademark of Dynalist Inc.

## Features

- **Menu-bar panel.** Click the checklist icon to see your tasks as compact rows: checkbox, description, priority, due date, tags.
- **Tabs.** Each tab shows one note, optionally limited to one heading. Make as many as you like (e.g. *Dashboard*, *Inbox*, *Work › This week*), reorder them, and export/import them as JSON.
- **Runs `tasks` queries.** Point a tab at a note with ```` ```tasks ```` blocks (like a dashboard) and the app runs each query against the whole vault and shows the grouped, sorted results. A note with plain `- [ ]` tasks is shown as-is.
- **Honest about gaps.** Query lines the app can't run yet are shown as "Not applied" instead of being silently ignored, so the results are never quietly wrong.
- **Click to open.** Clicking a task opens its note in Obsidian.
- **Read-only.** It never writes to your vault.
- **Private.** No network access, no analytics. Everything stays on your Mac.

### Supported query syntax

A native Swift reimplementation of the commonly used part of the Tasks query language:

- `done`, `not done`
- `path`, `filename`, `description` `includes` / `does not include`
- `tag includes`
- `due`, `scheduled`, `starts` with `before` / `after` / `on`. Dates can be absolute or `today`, `tomorrow`, `yesterday`.
- `has` / `no` `due` / `scheduled` / `start date`, `is [not] recurring`
- `priority is [not] none | lowest | low | medium | high | highest`, `priority is above / below …`
- `sort by …`, `group by …` (including `group by function task.file.path`), `limit`

**Not supported yet** (shown as "Not applied"): `AND` / `OR` / `NOT`, `filter by function` and other JavaScript, regex matches, and relative dates beyond today/tomorrow/yesterday. See [the roadmap](TASKS.md).

## Install

Requires **macOS 14 (Sonoma) or later**.

Pre-built releases are coming; see [the roadmap](TASKS.md). For now, build from source (below).

> **About the security warning.** Obsidian Tasks Menubar is free and open source, and isn't signed with a paid Apple Developer ID, so macOS will block it the first time you open it. To allow it, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the message about the app. Or run once in a terminal:
>
> ```sh
> xattr -dr com.apple.quarantine "/Applications/Obsidian Tasks Menubar.app"
> ```

## Using it

1. Click the checklist icon in the menu bar, then **Choose Vault…** and pick your vault folder.
2. Open **Settings** (gear). For each tab, pick a **note** (type to search) and, optionally, a **heading**.
3. Use **Add Tab** for more views. Click a tab to switch to it.

If your vault is in iCloud Drive, macOS may ask once whether the app can read it. Allow it.

## Build from source

You need:

- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) and [just](https://github.com/casey/just): `brew install xcodegen just`

```sh
just run          # build and launch (uses your real settings)
just run-sample   # build and launch against ./SampleVault, with separate throwaway settings
just test         # run the VaultKit test suite
just package      # build a Release .app and zip it into dist/
```

### Checking results against the real Tasks plugin

`TestVault/` is a small vault with dated tasks, a `Dashboard.md`, and a `Compare.md` with about 20 queries. With Obsidian running, that vault open, the Tasks plugin enabled and the Obsidian CLI switched on (Settings → General → Command line interface), run:

```sh
just compare ~/path/to/TestVault Compare.md
```

It runs every query through both the real plugin and VaultKit and prints `IDENTICAL` or a diff.

The `.xcodeproj` is generated from `project.yml` and isn't committed; `just build` regenerates it.

## Project layout

```
project.yml    XcodeGen spec (the .xcodeproj is generated from it)
MenuBar/       The SwiftUI menu-bar app: panel, task rows, tabs, settings
VaultKit/      Swift package with the real logic: markdown + task parsing, vault scanning,
               the Tasks query engine, tabs storage. Fully unit-tested, no UI.
SampleVault/   A small vault with edge cases, used by `just run-sample` and for manual testing
TestVault/     Fixture vault for comparing results against the real Tasks plugin
Tools/compare/ The comparison tool (`just compare`)
docs/          Design notes and research
```

## History

This project started as "Obsidian Sidecar", an iOS app and home-screen widget plus this menu-bar app. It is now Mac-only. The iOS code is kept at the [`ios-prototype`](../../tree/ios-prototype) git tag.

## License

[MIT](LICENSE)
