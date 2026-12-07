# Major Items — Research Conclusions

> **Historical.** Written when this project also had an iOS app + widget (removed in favour of the
> macOS menu-bar app only; the iOS code lives on at the `ios-prototype` git tag). The Tasks-plugin
> findings below still describe how the query engine in `VaultKit` was designed.

Durable record of the feasibility research for the two "major" goals in `PROMPT.md`:
resolving Obsidian **Tasks query blocks** and **Bases** in the widget. Captured 2026-06-13.
This is the reference for the checkpoint decision; `TASKS.md` tracks day-to-day status.

> **Decision (2026-07-04, Kian): build M1 only.** Ship Tasks-query-block resolution via the hybrid
> architecture below (app scans the vault + writes a compact App Group index; the widget reads it and
> applies a native Swift query subset — no JS, no vault scan in the extension). **M2 (Bases) is dropped —
> out of scope**, not deferred; revisit only if real `.base` usage demands it.

---

## M1 — Resolve Obsidian Tasks **query blocks** (```` ```tasks ````)

**Goal:** a file's `tasks` query resolves (in Obsidian) to N tasks gathered across the whole
vault; we want those same N tasks in the widget.

**Verdict: feasible.** The official plugin (`github.com/obsidian-tasks-group/obsidian-tasks`,
**MIT, open source**) has a clean split between a portable query engine and Obsidian-bound glue.

### What's portable (pure TypeScript, no Obsidian runtime)
- `src/Query/Query.ts` — orchestrator; entry point `Query.applyQueryToTasks(tasks: Task[])`.
- `src/Query/FilterParser.ts` + `src/Query/Filter/*.ts` — ~28 field filter classes
  (`DueDateField`, `PriorityField`, `PathField`, `TagsField`, `BooleanField`, …).
- `src/Query/Sort/`, `src/Query/Group/` — sorting & grouping, in-memory.
- `src/Task/Task.ts` — the `Task` model (`Task.fromLine()` parses an emoji line).

The query engine **never reads files itself** — the host passes in the task array. That array
injection point is exactly the boundary we already own in Swift.

### Hard dependencies to run the JS
- `window.moment` — must be shimmed (bundle moment, assign to global).
- `chrono-node` — relative dates ("tomorrow", "before next week"). Bundle if supporting them.
- `rrule` — recurrence-aware filters. Bundle if needed.
- Marshalling Swift-parsed tasks into JS `Task` instances (with moment date objects) is the
  fiddly part. `obsidian` and `moment` are devDependencies; **Dataview is NOT a dependency**.

### The binding constraint: WHERE it runs, not the language
- A **WidgetKit extension is JIT-less and capped ~30 MB**. Running JSCore + moment + chrono-node
  + a full vault's task array there is the real risk. `new Function`/`eval` still *work* without
  JIT (interpreter fallback), and the core query language doesn't use them anyway.
- The all-vault scan (read+parse every `.md` each refresh) is inherent to the feature and is
  Swift-side work we already do per file — but it's too heavy for the widget process.

### Recommended architecture (hybrid)
1. **App** does the vault scan + maintains an incremental index (mirror the plugin's `Cache.ts`:
   full scan once, update on file changes); write a compact tasks index to the **App Group**.
2. **Widget** reads that index and applies filter/sort/limit only — no JS, no vault scan.
3. **v1:** reimplement the *common* query subset natively in Swift:
   `done`/`not done`, `due|scheduled|start before|after|on <date>`, `priority is`,
   `path|folder|filename includes`, `tag`/`#tag`, `description includes`, `sort by …`,
   `limit N`, basic `group by`. Native `today`/`tomorrow`; defer free-form chrono phrases.
4. **Later (optional):** embed the official JS engine **in the app only** for exact fidelity on
   rare/complex queries, caching resolved results into the index the widget reads.

### Ranked options
- **(C) Hybrid (recommended)** — Swift scan+index, native subset in widget, optional in-app JS.
  Fidelity high & escalatable; widget never runs JS or scans the vault. Effort medium-high.
- **(B) Native Swift subset** — covers most real queries; pure Swift, no JIT/memory concerns.
  Out of scope: boolean `AND/OR/NOT` combinators, `filter by function`. Effort medium.
- **(A) Embed official JS via JavaScriptCore** — highest fidelity/future-proof, but bundling +
  marshalling + the 30 MB/JIT-less widget make it risky *in the widget*; fine *in the app*.

---

## M2 — Resolve Obsidian **Bases**  — DROPPED (out of scope, 2026-07-04)

**Goal:** show the rows/results a `.base` produces in a widget. Stated as lower priority.

**Verdict: harder — native clean-room reimplementation is the only path.**

### Why
- Bases is a **core plugin** (Obsidian 1.9, 2025) and **closed-source/obfuscated** (`app.js`).
- **No open spec/grammar, no machine-readable schema, no open-source `.base` parser.**
- Even Obsidian's own plugin API hands plugins **pre-computed** results
  (`docs.obsidian.md/plugins/guides/bases-view`) — the query engine is not reusable.
- So, unlike Tasks (open source → portable reference), there is **nothing official to reuse or
  run**. Running JS buys nothing because no JS implementation of the language exists to run.

### What a `.base` is
- **YAML** file (or embedded ```` ```base ```` block) with sections: `filters`, `formulas`,
  `properties`, `summaries`, `views` (table/cards/list; `type`, `limit`, `groupBy`, `order`).
- Operates over **note frontmatter** (`note.prop`/bare `prop`), **file properties**
  (`file.name/path/folder/ext/ctime/mtime/tags/links/backlinks`), and computed **formulas**.
- Filters are a recursive `and`/`or`/`not` tree of **JS-flavored expression strings**
  (arithmetic, comparison, boolean, `if()`, date/duration math, Moment.js formatting, and
  type methods on string/number/date/list/file/object).

### Native feasibility
- **Easy:** parse `.base` YAML (Yams); read frontmatter from `.md` files (largely already done).
- **Hard:** a clean-room interpreter for the expression/formula language (tokenizer + Pratt
  parser + typed evaluator + the built-in method library), matching Obsidian's exact semantics
  with only prose docs + black-box testing. Hardest: Moment.js-exact formatting, `summaries`/
  aggregation, chained formulas, and the **link/backlink graph** (vault-wide join).

### Recommended scope
- **MVP subset (~1–2 weeks):** comparisons, `and/or/not`, `file.hasTag`/`inFolder`/
  `file.name|path|ext|mtime`, note-property access, simple `if()` + string/number methods,
  single table view with `order`/`limit`/`groupBy`.
- **Explicitly exclude in v1:** backlinks/link graph, exact Moment formatting, chained
  formulas/summaries — that's where cost and correctness risk concentrate.
- Validate by diffing output against the real Obsidian app on sample vaults.

---

## Decision (2026-07-04, Kian)
- **Build M1** via the hybrid approach (Swift scan+index in the app, native query subset in the
  widget). It's the higher-value, lower-risk, open-source-backed feature.
- **M2 is dropped — out of scope.** A from-scratch interpreter against a closed, moving target isn't
  worth it for this app; revisit only if real `.base` usage demands it later.

## Sources
- Tasks plugin (MIT): https://github.com/obsidian-tasks-group/obsidian-tasks
  (`src/Query/Query.ts`, `src/Query/FilterParser.ts`, `src/Task/Task.ts`, `src/Obsidian/Cache.ts`,
  `src/DateTime/DateParser.ts`, `package.json`)
- Bases docs: https://obsidian.md/help/bases · /bases/syntax · /bases/functions
- Bases view API (precomputed only): https://docs.obsidian.md/plugins/guides/bases-view
- Obsidian is closed-source: https://obsidian.rocks/why-isnt-obsidian-open-source/
- WidgetKit ~30 MB limit: https://developer.apple.com/forums/thread/733347
- JIT unavailable in extensions: https://saagarjha.com/blog/2020/02/23/jailed-just-in-time-compilation-on-ios/
