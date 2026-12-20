import { db, getMeta, setMeta } from "./db"

export const COVER_CACHE = "library-covers-v1"

export function supported() {
  return "serviceWorker" in navigator && "indexedDB" in window && "caches" in window
}

function csrf() {
  return document.querySelector("meta[name=csrf-token]")?.content
}

// ---- Outbox -------------------------------------------------------------------------------------
// add_isbn:    { isbn }                                   → book created on the NAS (looked up on Open Library)
// read_status: { book_id, status, last_page_read, rating } → your reading progress for a book
export async function enqueue(op) {
  const key = op.type === "add_isbn" ? `add_isbn:${op.isbn}` : `read_status:${op.book_id}`
  await db.put("outbox", { ...op, key, at: new Date().toISOString() })
}

export const pending = () => db.all("outbox").catch(() => [])

export async function flushOutbox() {
  const ops = await pending()
  if (!ops.length) return { sent: 0 }
  const tokenResponse = await fetch("/offline/token", { credentials: "same-origin", headers: { Accept: "application/json" }, cache: "no-store" })
  if (!tokenResponse.ok) throw new Error("not signed in")
  const { token, member_id: memberId } = await tokenResponse.json()
  const mine = ops.filter((op) => !op.member_id || op.member_id === memberId)
  if (!mine.length) return { sent: 0 }
  const response = await fetch("/offline/sync", {
    method: "POST",
    credentials: "same-origin",
    headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": token },
    body: JSON.stringify({ ops: mine }),
  })
  if (!response.ok) throw new Error(`sync failed (${response.status})`)
  const result = await response.json()
  for (const key of result.done || []) await db.delete("outbox", key)
  return { sent: (result.done || []).length, results: result.results || [] }
}

// ---- Catalog --------------------------------------------------------------------------------------
export async function refreshCatalog() {
  const response = await fetch("/offline/catalog", { credentials: "same-origin", headers: { Accept: "application/json" }, cache: "no-store" })
  if (!response.ok) throw new Error(`catalog ${response.status}`)
  const catalog = await response.json()
  await setMeta("catalog", catalog)
  await setMeta("catalogSavedAt", Date.now())
  await cacheCovers(catalog.books)
  return catalog
}

export const savedCatalog = () => getMeta("catalog")

// Saves cover thumbnails on the phone. Only new ones are downloaded; removed books' covers are dropped.
async function cacheCovers(books) {
  const cache = await caches.open(COVER_CACHE)
  const wanted = new Set(books.map((b) => b.cover).filter(Boolean).map((u) => new URL(u, location.href).href))
  for (const request of await cache.keys()) if (!wanted.has(request.url)) await cache.delete(request)
  const missing = []
  for (const url of wanted) if (!(await cache.match(url))) missing.push(url)
  // Two at a time with a short rest: every thumbnail may have to be generated on the NAS the first time, and
  // that must not starve the pages being browsed.
  for (let i = 0; i < missing.length; i += 2) {
    if (i) await new Promise((resolve) => setTimeout(resolve, 250))
    await Promise.all(missing.slice(i, i + 2).map(async (url) => {
      try {
        const r = await fetch(url, { credentials: "same-origin" })
        if (r.ok && r.status === 200) await cache.put(url, r)
      } catch (_) {}
    }))
  }
}

export async function syncAndRefresh() {
  await flushOutbox()
  return refreshCatalog()
}

// ---- Searching ------------------------------------------------------------------------------------
export function normalize(text) {
  return String(text || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
}

export function isbn13(isbn) {
  const d = String(isbn || "").toUpperCase().replace(/[^0-9X]/g, "")
  if (/^97[89]\d{10}$/.test(d)) return d
  if (!/^\d{9}[\dX]$/.test(d)) return null
  const core = "978" + d.slice(0, 9)
  const sum = [...core].reduce((s, c, i) => s + Number(c) * (i % 2 ? 3 : 1), 0)
  return core + ((10 - (sum % 10)) % 10)
}

export function findByIsbn(books, isbn) {
  const target = isbn13(isbn)
  const raw = String(isbn || "").toUpperCase().replace(/[^0-9X]/g, "")
  return books.find((b) => (target && b.isbn13 === target) || (raw && (b.isbn10 === raw || b.isbn13 === raw)))
}

export function search(books, query) {
  const terms = normalize(query).split(/\s+/).filter(Boolean)
  if (!terms.length) return books
  const digits = String(query).replace(/[^0-9X]/gi, "")
  if (digits.length >= 10) {
    const hit = findByIsbn(books, digits)
    if (hit) return [hit]
  }
  return books.filter((b) => {
    const hay = b._hay ||= normalize([b.title, b.subtitle, (b.authors || []).join(" "), b.series, b.shelf, b.dewey, (b.genres || []).join(" "), (b.tags || []).join(" ")].join(" "))
    return terms.every((t) => hay.includes(t))
  })
}
