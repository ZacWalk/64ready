//
// @fileoverview The visitor's shelf: disks, tapes, programs and cartridges
// they have opened, kept in this browser
// @module lab/media-shelf
//
// Files live in IndexedDB on the visitor's machine and are never uploaded.
// A disk that programs save to is written back, so it keeps what was saved
// on it, as a floppy would. The shelf keeps the most recently used files and
// forgets the oldest beyond MAX_ITEMS.
// Without IndexedDB (some private windows) the shelf is simply empty.
//

const DB_NAME = '64ready-media';
const DB_VERSION = 2;
const STORE = 'files';
const META_STORE = 'meta';
const MAX_ITEMS = 24;

function request(operation) {
    return new Promise((resolve, reject) => {
        operation.onsuccess = () => resolve(operation.result);
        operation.onerror = () => reject(operation.error);
    });
}

function transactionDone(tx) {
    return new Promise((resolve, reject) => {
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
        tx.onabort = () => reject(tx.error ?? new Error('Transaction aborted'));
    });
}

export class MediaShelf {
    //
    // @param {IDBFactory|null} [factory] - indexedDB, or null for no storage
    //
    constructor(factory = globalThis.indexedDB ?? null) {
        this.factory = factory;
        this.opening = null;
    }

    get available() {
        return this.factory !== null;
    }

    async db() {
        if (!this.factory) throw new Error('This browser cannot keep files.');
        this.opening ??= new Promise((resolve, reject) => {
            const open = this.factory.open(DB_NAME, DB_VERSION);
            open.onupgradeneeded = (event) => {
                const db = open.result;
                if (!db.objectStoreNames.contains(STORE)) {
                    db.createObjectStore(STORE, { keyPath: 'id', autoIncrement: true });
                }
                if (!db.objectStoreNames.contains(META_STORE)) {
                    const metaStore = db.createObjectStore(META_STORE, { keyPath: 'id', autoIncrement: true });
                    // Migrate v1 combined records so listing metadata no longer loads binary payloads.
                    if (event.oldVersion === 1) {
                        const fileStore = open.transaction.objectStore(STORE);
                        fileStore.openCursor().onsuccess = (cursorEvent) => {
                            const cursor = cursorEvent.target.result;
                            if (!cursor) return;
                            const { id, name, kind, bytes, addedAt, usedAt } = cursor.value;
                            metaStore.put({ id, name, kind, size: bytes?.byteLength ?? 0, addedAt, usedAt });
                            cursor.update({ id, bytes });
                            cursor.continue();
                        };
                    }
                }
            };
            open.onsuccess = () => resolve(open.result);
            open.onerror = () => reject(open.error);
        });
        try {
            return await this.opening;
        } catch (error) {
            this.opening = null;
            this.factory = null;
            throw error;
        }
    }

    //
    // @returns {Promise<Array>} Items without their bytes, most recent first
    //
    async list() {
        if (!this.available) return [];
        try {
            const tx = (await this.db()).transaction(META_STORE, 'readonly');
            const items = await request(tx.objectStore(META_STORE).getAll());
            return items.sort((a, b) => b.usedAt - a.usedAt);
        } catch {
            return [];
        }
    }

    async get(id) {
        const tx = (await this.db()).transaction([META_STORE, STORE], 'readonly');
        const [meta, blob] = await Promise.all([
            request(tx.objectStore(META_STORE).get(id)),
            request(tx.objectStore(STORE).get(id))
        ]);
        if (!meta || !blob?.bytes) return null;
        return { ...meta, bytes: new Uint8Array(blob.bytes) };
    }

    //
    // Keep a file. The same file opened again is the same item, used again.
    // @returns {Promise<number|null>} Its id, or null when nothing can be kept
    //
    async add({ name, kind, bytes }) {
        if (!this.available) return null;
        try {
            const db = await this.db();
            const now = Date.now();
            const metaItems = await request(db.transaction(META_STORE, 'readonly').objectStore(META_STORE).getAll());
            for (const item of metaItems) {
                if (item.name === name && item.kind === kind && item.size === bytes.byteLength) {
                    const stored = await request(db.transaction(STORE, 'readonly').objectStore(STORE).get(item.id));
                    if (stored && sameBytes(stored.bytes, bytes)) {
                        await this.touch(item.id);
                        return item.id;
                    }
                }
            }
            const tx = db.transaction([META_STORE, STORE], 'readwrite');
            const id = await request(tx.objectStore(META_STORE).add({
                name, kind, size: bytes.byteLength, addedAt: now, usedAt: now
            }));
            tx.objectStore(STORE).put({ id, bytes: bytes.slice().buffer });
            await transactionDone(tx);
            await this.prune();
            return id;
        } catch {
            return null;
        }
    }

    // A disk that programs saved to.
    async update(id, bytes) {
        const tx = (await this.db()).transaction([META_STORE, STORE], 'readwrite');
        const metaStore = tx.objectStore(META_STORE);
        const item = await request(metaStore.get(id));
        if (!item) return;
        item.size = bytes.byteLength;
        item.usedAt = Date.now();
        metaStore.put(item);
        tx.objectStore(STORE).put({ id, bytes: bytes.slice().buffer });
        await transactionDone(tx);
    }

    async touch(id) {
        const tx = (await this.db()).transaction(META_STORE, 'readwrite');
        const store = tx.objectStore(META_STORE);
        const item = await request(store.get(id));
        if (!item) return;
        item.usedAt = Date.now();
        store.put(item);
        await transactionDone(tx);
    }

    async remove(id) {
        const tx = (await this.db()).transaction([META_STORE, STORE], 'readwrite');
        tx.objectStore(META_STORE).delete(id);
        tx.objectStore(STORE).delete(id);
        await transactionDone(tx);
    }

    async prune() {
        const items = await this.list();
        for (const item of items.slice(MAX_ITEMS)) await this.remove(item.id);
    }
}

function sameBytes(stored, bytes) {
    if (!stored || stored.byteLength !== bytes.byteLength) return false;
    const a = new Uint8Array(stored);
    for (let i = 0; i < a.length; i++) if (a[i] !== bytes[i]) return false;
    return true;
}
