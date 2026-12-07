// Globals the engine (or its libraries) expect from a browser / Obsidian, which plain
// JavaScriptCore doesn't have. Must be the first import of engine.ts.
import moment from 'moment';

const g = globalThis as any;
g.window = g.window ?? g;

// Obsidian exposes moment globally and the engine reads `window.moment`.
g.window.moment = moment;
g.moment = moment;

// JavaScriptCore has no timers. Queries never wait on one; libraries only reference them, so a
// microtask-based stand-in (ignoring the delay) is enough.
if (typeof g.setTimeout !== 'function') {
    let next = 1;
    const cancelled = new Set<number>();
    g.setTimeout = (fn: (...a: unknown[]) => void, _ms?: number, ...args: unknown[]) => {
        const id = next++;
        Promise.resolve().then(() => {
            if (!cancelled.delete(id)) fn(...args);
        });
        return id;
    };
    g.clearTimeout = (id: number) => cancelled.add(id);
    g.setInterval = () => 0;
    g.clearInterval = () => undefined;
}
