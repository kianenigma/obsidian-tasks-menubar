# TasksEngine

Runs `tasks` queries with the **Obsidian Tasks plugin's own query engine** instead of a Swift
reimplementation, so results match Obsidian exactly.

- `upstream/` — the plugin's source as a git submodule, pinned to a release tag (8.7.0).
- `src/engine.ts` — small entry point: `initialise()`, `loadTasks({tasks, files})`,
  `runQuery({query, queryFilePath, enableJavaScript})`. `files` carries each note's frontmatter
  and inline `#tags`, so `task.file.property(…)`, `task.file.tags` and query placeholders like
  `{{query.file.property(…)}}` see the same data as in Obsidian.
- `src/obsidian-shim.ts` — stand-ins for the few `obsidian` runtime functions the engine imports.
- `src/globals.ts` — `window.moment` and timer stubs that JavaScriptCore lacks.
- `build.mjs` — esbuild bundles everything into
  `VaultKit/Sources/VaultKit/Resources/tasks-engine.js`, which **is committed**, so building the
  app never needs Node.

The Swift side is `VaultKit/Sources/VaultKit/Tasks/TasksPluginEngine.swift` (JavaScriptCore); the
app calls it through `TasksQueryRunner`, an actor, so queries never run on the main thread. Task
lines are parsed once per vault scan and cached in the JS context; each query then takes
milliseconds (about 1.3 s to load and 26–130 ms per query on a 10,000-task vault).

CI rebuilds the bundle and fails if it differs from the committed one.

## Updating to a new Tasks release

```sh
cd TasksEngine/upstream && git fetch --tags && git checkout <tag> && cd ../..
just engine      # rebuild the bundle
just test        # unit tests, incl. TasksPluginEngineTests
just compare ~/path/to/TestVault Compare.md   # diff against the real plugin in Obsidian
```

The plugin's query classes are internals, not a public API, so a release can rename things; the
build or the tests will catch that.

License: the Tasks plugin is MIT (see `THIRD_PARTY_LICENSE-obsidian-tasks.txt`); the bundle keeps
its libraries' license comments at the end of the file.
