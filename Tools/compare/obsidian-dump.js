// Renders each `## Title` + ```tasks block of FILE through the real Tasks plugin (via temporary
// notes under _e2e/, opened in reading view) and returns the results as plain text.
const src = await app.vault.adapter.read(FILE);
const blocks = [...src.matchAll(/## (.+)\n\n```tasks\n([\s\S]*?)```/g)];
const out = [];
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
    if (e.matches('li')) out.push('    [' + (e.dataset.task || ' ') + '] ' + (e.querySelector('.task-description')?.textContent.trim() ?? e.textContent.trim()));
    else if (e.matches('.tasks-group-heading')) out.push('  [group] ' + e.textContent.trim());
    else out.push('  {' + e.className + '} ' + e.textContent.trim().replace(/\s+/g,' ').slice(0, 400));
  });
  if (out.length === before) out.push('  (no matching tasks)');
}
await app.vault.delete(app.vault.getAbstractFileByPath('_e2e'), true);
return out.join('\n');
