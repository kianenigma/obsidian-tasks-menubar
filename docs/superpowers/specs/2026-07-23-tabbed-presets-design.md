# Tabbed presets for the menu-bar app

**Date:** 2026-07-23

## Goal

Turn the menu-bar app's single display config into **multiple tabs**, each a
**preset** = a file + optional heading's list of tasks. A sleek tab bar at the
top of the panel switches between them. Task lists always open scrolled to the
top. Structured so the core is reusable on iOS later (macOS UI only in this pass).

## Data model (shared — `VaultKit`)

```swift
public struct Preset: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String   // tab label
    public var file: String   // e.g. "Dashboard.md"
    public var heading: String // "" = whole file
}
```

`PresetStore` (shared, `UserDefaults`-backed): owns `[Preset]`, `activePresetID`,
and the global `vaultPath`. Persists presets as JSON. Guarantees:

- Never empty — always at least one preset. Deleting the last preset re-seeds a default.
- First-launch migration: seed one preset from the legacy `selectedFile`/`selectedHeading`
  keys so the current setup survives the upgrade.
- `add`, `rename`, `move(up/down)`, `delete`, `update(file:heading:)` mutations.

## Shared rendering

Move the pure `RenderItem` enum + `render(content:...)` out of `MenuBarModel` into
`VaultKit` as `TaskListBuilder` → `[TaskListItem]`. Depends only on VaultKit types.
`MenuBarModel` becomes a thin `ObservableObject` wrapper over `PresetStore` +
`TaskListBuilder`.

## UI (macOS menu-bar panel)

- Sleek horizontal tab bar (pills) replaces the single-file header; active pill tinted.
  Task count + scanning spinner stay on the right. Tap switches instantly.
- Content below renders the active preset's task list (unchanged row rendering).
- Settings gains a **Tabs** section: add / rename / reorder (up-down buttons) / delete,
  and per-preset file + heading editors. Vault stays a single global setting above.

## Scroll-to-top

Every list resets to top **on panel open** and **on every tab switch**, via
`ScrollViewReader` + a top anchor triggered by `.onAppear` and
`.onChange(of: activePresetID)`.

## Import / Export (Settings)

- **Export**: write current `[Preset]` to JSON via save panel. Excludes `vaultPath`
  (machine/vault-specific) — portable across vaults.
- **Import**: read JSON via open panel, replace presets, reset active tab to first, scroll top.

## Reset on vault change

`setVault(_:)` clears all presets/settings and seeds one fresh default preset.
Switch vault → clean slate → `import` to restore saved tabs.

## Testing

- `VaultKit` unit tests: `PresetStore` (add/rename/reorder/delete/never-empty,
  migration, active-id persistence, import replaces) and `TaskListBuilder`
  characterization (extraction preserves output).
- Build `ObsidianSidecarMenuBar`, run `swift test`, launch and eyeball tab bar,
  switching, and scroll-to-top.
