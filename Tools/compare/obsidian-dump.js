// Renders each `## Title` + ```tasks block of FILE through the real Tasks plugin (via temporary
// notes under _e2e/, opened in reading view) and returns the results as plain text.
// The caller defines FILE and TODAY ('YYYY-MM-DD' to pin the clock at local noon, or null).
// While pinned, `new Date()` / `Date.now()` in Obsidian return that day; the real clock is
// restored before returning, even on failure.
const RealDate = window.Date;
// Tasks caches each task's urgency (used by the default sort) the first time it's read, so cached
// values still reflect the real clock. Clear them whenever the clock changes.
const forgetUrgency = () => (app.plugins.plugins['obsidian-tasks-plugin']?.getTasks?.() ?? [])
  .forEach(t => { if ('_urgency' in t) t._urgency = null; });
if (TODAY) {
  const [y, m, d] = TODAY.split('-').map(Number);
  const fixed = new RealDate(y, m - 1, d, 12).getTime();
  function PinnedDate(...args) {
    if (!(this instanceof PinnedDate)) return new RealDate(fixed).toString();
    return args.length === 0 ? new RealDate(fixed) : new RealDate(...args);
  }
  PinnedDate.prototype = RealDate.prototype;
  PinnedDate.now = () => fixed;
  PinnedDate.UTC = RealDate.UTC;
  PinnedDate.parse = RealDate.parse;
  window.Date = PinnedDate;
  forgetUrgency();
}
const out = [];
try {
  const src = await app.vault.adapter.read(FILE);
  const blocks = [...src.matchAll(/## (.+)\n\n```tasks\n([\s\S]*?)```/g)];
  if (!app.vault.getAbstractFileByPath('_e2e')) await app.vault.createFolder('_e2e');
  const leaf = app.workspace.getLeaf(false);
  let i = 0;
  for (const [, title, q] of blocks) {
    const path = `_e2e/q${i++}.md`;
    const old = app.vault.getAbstractFileByPath(path); if (old) await app.vault.delete(old);
    const f = await app.vault.create(path, '```tasks\n' + q + '```\n');
    await leaf.openFile(f, { state: { mode: 'preview' } });
    await new Promise(r => setTimeout(r, 3000));
    const el = leaf.view.containerEl;
    out.push('## ' + title);
    const before = out.length;
    el.querySelectorAll('.tasks-group-heading, li.task-list-item, .tasks-query-error, .tasks-count, .block-language-tasks pre').forEach(e => {
      const text = e.textContent.trim().replace(/\s+/g, ' ');
      if (e.matches('li')) out.push('    [' + (e.dataset.task || ' ') + '] ' + (e.querySelector('.task-description')?.textContent.trim() ?? e.textContent.trim()));
      else if (e.matches('.tasks-group-heading')) out.push('  [group] ' + e.textContent.trim());
      // An invalid query renders its message in a <pre>; vaultkit-dump prints errors the same way.
      else if (e.matches('.tasks-query-error, pre')) out.push('  [error] ' + text.slice(0, 400));
      else out.push('  {' + e.className + '} ' + text.slice(0, 400));
    });
    if (out.length === before) out.push('  (no matching tasks)');
  }
  await app.vault.delete(app.vault.getAbstractFileByPath('_e2e'), true);
} finally {
  window.Date = RealDate;
  if (TODAY) forgetUrgency();
}
return out.join('\n');
