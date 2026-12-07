// Bundles src/engine.ts (plus the Tasks plugin source it imports from ./upstream/src) into a single
// script that defines `globalThis.TasksEngine`, for the app to load into JavaScriptCore.
import * as esbuild from 'esbuild';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));
const result = await esbuild.build({
    entryPoints: [path.join(here, 'src/engine.ts')],
    bundle: true,
    format: 'iife',
    globalName: 'TasksEngine',
    platform: 'neutral',
    mainFields: ['module', 'main'],
    target: 'es2020',
    tsconfig: path.join(here, 'tsconfig.json'),
    alias: { obsidian: path.join(here, 'src/obsidian-shim.ts') },
    loader: { '.json': 'json' },
    outfile: path.join(here, '../VaultKit/Sources/VaultKit/Resources/tasks-engine.js'),
    legalComments: 'eof',
    metafile: true,
    logLevel: 'info',
});
const bytes = Object.values(result.metafile.outputs)[0].bytes;
console.log(`bundle: ${(bytes / 1024).toFixed(0)} KiB`);
