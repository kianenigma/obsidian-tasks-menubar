import './globals';
import { Query } from 'Query/Query';
import { Task } from 'Task/Task';
import { TaskLocation } from 'Task/TaskLocation';
import { TasksFile } from 'Scripting/TasksFile';
import { EnableJsInTasksQueries } from 'Config/EnableJsInTasksQueries';
import { InMemoryLocalStorageProvider } from 'Config/InMemoryLocalStorageProvider';
import { initializeI18n } from 'i18n/i18n';
import { getSettings, resetSettings, updateSettings } from 'Config/Settings';
import { StatusSettings } from 'Config/StatusSettings';
import { StatusRegistry } from 'Statuses/StatusRegistry';
import { GlobalQuery } from 'Config/GlobalQuery';
import { GlobalFilter } from 'Config/GlobalFilter';

/** One task line, as found by the Swift side. */
export interface InputTask {
    path: string;
    lineNumber: number;
    line: string;
    heading: string | null;
}

export interface InputFile {
    path: string;
    frontmatter?: Record<string, unknown> | null;
    /** Inline `#tags` in the note body; with frontmatter tags these make up `task.file.tags`. */
    tags?: string[];
}

export interface RunInput {
    query: string;
    /** Path of the note that contains the query block (used by `{{query.file…}}` and `this file`). */
    queryFilePath: string;
    /** Optional: when given, replaces the loaded tasks (see `loadTasks`). */
    tasks?: InputTask[];
    files?: InputFile[];
    /** Allow `filter/sort/group by function`. Off by default, like the Tasks plugin. */
    enableJavaScript?: boolean;
}

export interface OutputTask {
    path: string;
    lineNumber: number;
    statusSymbol: string;
    description: string;
}

export interface RunOutput {
    error?: string;
    groups: { names: string[]; tasks: OutputTask[] }[];
    totalTasksCount: number;
    explanation: string;
}

let ready = false;

/** Must be awaited once before `runQuery`. */
export async function initialise(): Promise<void> {
    if (ready) return;
    await initializeI18n();
    ready = true;
}

let loadedTasks: Task[] = [];
let fileCache = new Map<string, TasksFile>();
let fileInfoByPath = new Map<string, InputFile>();

function fileFor(path: string): TasksFile {
    let file = fileCache.get(path);
    if (!file) {
        // Shaped like Obsidian's CachedMetadata, which is what TasksFile reads.
        const info = fileInfoByPath.get(path);
        const metadata: Record<string, unknown> = {};
        if (info?.frontmatter) metadata.frontmatter = info.frontmatter;
        if (info?.tags && info.tags.length > 0) metadata.tags = info.tags.map((tag) => ({ tag }));
        file = new TasksFile(path, metadata);
        fileCache.set(path, file);
    }
    return file;
}

/**
 * Applies the vault's Tasks settings (what the plugin saves in its data.json), as the plugin's
 * `loadSettings` does, or the defaults when there are none. Statuses must be set before task
 * lines are parsed: they decide each task's status type.
 */
function applySettings(settingsJSON: string | null | undefined): void {
    resetSettings();
    if (settingsJSON) updateSettings(JSON.parse(settingsJSON));
    StatusSettings.applyToStatusRegistry(getSettings().statusSettings, StatusRegistry.getInstance());
    GlobalQuery.getInstance().set(getSettings().globalQuery);
    // Task.fromLine skips lines without the global filter, as in Obsidian.
    GlobalFilter.getInstance().set(getSettings().globalFilter);
    GlobalFilter.getInstance().setRemoveGlobalFilter(getSettings().removeGlobalFilter);
}

/** Parses the vault's task lines once; later `runQuery` calls reuse them. */
export function loadTasks(input: { tasks: InputTask[]; files?: InputFile[]; settingsJSON?: string | null }): number {
    if (!ready) throw new Error('call initialise() first');
    applySettings(input.settingsJSON);
    fileCache = new Map();
    fileInfoByPath = new Map((input.files ?? []).map((f) => [f.path, f]));
    loadedTasks = [];
    for (const t of input.tasks) {
        const location = new TaskLocation(fileFor(t.path), t.lineNumber, 0, 0, t.heading);
        const task = Task.fromLine({ line: t.line, taskLocation: location, fallbackDate: null });
        if (task) loadedTasks.push(task);
    }
    return loadedTasks.length;
}

/** Runs one query against the tasks from the last `loadTasks` (or `input.tasks`, if given). */
export function runQuery(input: RunInput): RunOutput {
    if (!ready) throw new Error('call initialise() first');
    if (input.tasks) loadTasks({ tasks: input.tasks, files: input.files });
    const storage = new InMemoryLocalStorageProvider();
    EnableJsInTasksQueries.initialise(storage);
    EnableJsInTasksQueries.getInstance().set(input.enableJavaScript === true);
    const tasks = loadedTasks;

    // Like the plugin's getQueryForQueryRenderer: the global query (Tasks → Settings) goes
    // first, unless the block says `ignore global query`.
    const queryFile = fileFor(input.queryFilePath);
    const blockQuery = new Query(input.query, queryFile);
    const query = blockQuery.ignoreGlobalQuery
        ? blockQuery
        : GlobalQuery.getInstance().query(queryFile).append(blockQuery);
    const explanation = query.explainQuery();
    if (query.error !== undefined) {
        return { error: query.error, groups: [], totalTasksCount: 0, explanation };
    }
    const result = query.applyQueryToTasks(tasks);
    if (result.searchErrorMessage !== undefined) {
        return { error: result.searchErrorMessage, groups: [], totalTasksCount: 0, explanation };
    }
    return {
        groups: result.taskGroups.groups.map((g) => ({
            names: g.groups,
            tasks: g.tasks.map((task) => ({
                path: task.path,
                lineNumber: task.lineNumber,
                statusSymbol: task.status.symbol,
                description: task.description,
            })),
        })),
        totalTasksCount: result.totalTasksCount,
        explanation,
    };
}
