//
// @fileoverview Sample program library shared by the emulator's modes.
// @module examples
//
// Each library folder (basic/, assembly/, games/) ships an index.json of the
// form
//   { "examples": [ { "id", "title", "category", "file", ... } ] }
// alongside the source files themselves. The emulator page has the index in
// the page already (load()); populate() fetches it and fills a <select>.
// Sources are fetched on demand.
//

export class ExampleLibrary {
    //
    // @param {string} indexUrl - URL of the index.json describing the examples
    // @param {string} baseUrl - Directory the example `file` names are relative to
    // @param {string} [version] - Optional cache-busting query value
    //
    constructor(indexUrl, baseUrl, version = '') {
        this.indexUrl = indexUrl;
        this.baseUrl = baseUrl;
        this.version = version;
        this.byId = new Map();
        this.selectionId = 0;
    }

    _withVersion(url) {
        if (!this.version) return url;
        const sep = url.includes('?') ? '&' : '?';
        return `${url}${sep}v=${encodeURIComponent(this.version)}`;
    }

    //
    // Use an index the page already holds instead of fetching it.
    // @param {Array<Object>} examples - The index's "examples" array
    //
    load(examples) {
        this.byId.clear();
        for (const example of examples) this.byId.set(example.id, example);
        return this;
    }

    //
    // Fetch the index and fill `select` with one <optgroup> per category.
    // @param {HTMLSelectElement} select
    //
    async populate(select) {
        const response = await fetch(this._withVersion(this.indexUrl));
        if (!response.ok) {
            throw new Error(`Example index ${this.indexUrl}: HTTP ${response.status}`);
        }
        const { examples } = await response.json();

        const groups = new Map();
        for (const example of examples) {
            this.byId.set(example.id, example);
            if (!groups.has(example.category)) {
                groups.set(example.category, []);
            }
            groups.get(example.category).push(example);
        }

        const fragment = document.createDocumentFragment();
        for (const [category, items] of groups) {
            const optgroup = document.createElement('optgroup');
            optgroup.label = category;
            for (const example of items) {
                const option = document.createElement('option');
                option.value = example.id;
                option.textContent = example.title;
                optgroup.appendChild(option);
            }
            fragment.appendChild(optgroup);
        }
        select.replaceChildren(fragment);
    }

    //
    // @returns {Object|undefined} The metadata entry for an example id
    //
    get(id) {
        return this.byId.get(id);
    }

    //
    // @returns {Array<Object>} Every example, in index order
    //
    all() {
        return [...this.byId.values()];
    }

    //
    // @returns {Promise<string>} The example's source text
    //
    async source(id) {
        const example = this.byId.get(id);
        if (!example) throw new Error(`Unknown example '${id}'`);
        const response = await fetch(this._withVersion(this.baseUrl + example.file));
        if (!response.ok) {
            throw new Error(`Example '${id}': HTTP ${response.status}`);
        }
        return response.text();
    }

    // A slow response must not replace a more recent selection.
    async select(id) {
        const selectionId = ++this.selectionId;
        try {
            const source = await this.source(id);
            if (selectionId !== this.selectionId) return null;
            return { example: this.get(id), source };
        } catch (error) {
            if (selectionId !== this.selectionId) return null;
            throw error;
        }
    }
}
