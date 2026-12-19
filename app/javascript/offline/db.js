// Tiny IndexedDB wrapper. Stores:
//   meta:   key/value — "catalog" (the whole book list from /offline/catalog), timestamps, member id
//   outbox: things done offline, waiting to be sent to the NAS (keyed so a newer change replaces an older one)
const DB_NAME = "library"
const VERSION = 1
let dbPromise

function open() {
  if (!("indexedDB" in window)) return Promise.reject(new Error("IndexedDB unavailable"))
  dbPromise ||= new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, VERSION)
    req.onupgradeneeded = () => {
      const db = req.result
      if (!db.objectStoreNames.contains("outbox")) db.createObjectStore("outbox", { keyPath: "key" })
      if (!db.objectStoreNames.contains("meta")) db.createObjectStore("meta")
    }
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
  return dbPromise
}

function run(store, mode, fn) {
  return open().then((db) => new Promise((resolve, reject) => {
    const tx = db.transaction(store, mode)
    const result = fn(tx.objectStore(store))
    tx.oncomplete = () => resolve(result instanceof IDBRequest ? result.result : result)
    tx.onerror = () => reject(tx.error)
    tx.onabort = () => reject(tx.error)
  }))
}

export const db = {
  get: (store, key) => run(store, "readonly", (s) => s.get(key)),
  all: (store) => run(store, "readonly", (s) => s.getAll()),
  put: (store, value, key) => run(store, "readwrite", (s) => (key === undefined ? s.put(value) : s.put(value, key))),
  delete: (store, key) => run(store, "readwrite", (s) => s.delete(key)),
}

export const getMeta = (key) => db.get("meta", key).catch(() => undefined)
export const setMeta = (key, value) => db.put("meta", value, key)
