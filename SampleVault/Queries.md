# Queries

This file deliberately mixes prose, a Tasks **query** block, and a Bases block, then real
tasks — to exercise the parser. Before the fence-awareness fix, the simple tasks below the
query block were invisible (the `#` line inside the block was mistaken for a heading).

Point a **View Tasks** widget at this file, heading **Work**, and you should see the four
"Work" tasks below — including the in-progress and cancelled ones.

## Work

Some preamble describing the work in progress.

```tasks
not done
heading includes Work
# this comment line looks like a heading but lives inside the query block
sort by due
```

- [ ] Real task hiding under a query block ⏫ 📅 2026-06-15 #sidecar
- [/] In-progress task that should still show 📅 2026-06-16
- [-] Cancelled task — reads as cancelled, not actionable
- [x] Already done ✅ 2026-06-10

```base
filters:
  - file.hasTag("sidecar")
views:
  - type: table
    name: All sidecar tasks
```

- [ ] Another real task, this time after a Bases block 🔼 #sidecar

## Notes

Plain prose with an inline #tag and a fake checkbox in code: `- [ ] not a task`.
