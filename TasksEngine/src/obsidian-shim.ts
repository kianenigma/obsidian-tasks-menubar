// Stand-in for the `obsidian` module when the Tasks query engine runs outside Obsidian.
// Only the handful of runtime values the engine imports are provided; everything else it
// imports from 'obsidian' is type-only and erased at build time.

/** Obsidian shows a toast; here we just log it. */
export class Notice {
    constructor(message: unknown) {
        console.log(`[Notice] ${String(message)}`);
    }
}

export function getLanguage(): string {
    return 'en';
}

/** Like Obsidian's parseFrontMatterTags: frontmatter `tags` (string or list) normalised to `#tag`. */
export function parseFrontMatterTags(frontmatter: any | null): string[] | null {
    if (!frontmatter) return null;
    const raw = frontmatter.tags ?? frontmatter.tag;
    if (raw === undefined || raw === null) return null;
    const list: string[] = Array.isArray(raw) ? raw.map(String) : String(raw).split(/[,\s]+/);
    const tags = list.map((t) => t.trim()).filter((t) => t.length > 0).map((t) => (t.startsWith('#') ? t : `#${t}`));
    return tags.length > 0 ? tags : null;
}

/** Like Obsidian's getAllTags: frontmatter tags plus inline tags from the metadata cache. */
export function getAllTags(cache: any): string[] | null {
    const fromFrontmatter = parseFrontMatterTags(cache?.frontmatter) ?? [];
    const inline = (cache?.tags ?? []).map((t: { tag: string }) => t.tag);
    const all = [...fromFrontmatter, ...inline];
    return all.length > 0 ? all : null;
}

/** Only reached via UI code that the query engine pulls in transitively; never called by queries. */
export function prepareSimpleSearch(query: string) {
    const needle = query.toLowerCase();
    return (text: string) => (text.toLowerCase().includes(needle) ? { score: 0, matches: [] } : null);
}
