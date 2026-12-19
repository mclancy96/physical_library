import { enqueue, findByIsbn, flushOutbox, isbn13, pending, refreshCatalog, savedCatalog, search } from "./catalog"
import { db } from "./db"
import { BarcodeScanner, isbnFromBarcode } from "../lib/barcode_scanner"

// Hash-routed offline app: #/ catalog, #/book/:id, #/scan, #/queue.
const STATUSES = [["unread", "Unread"], ["reading", "Reading"], ["completed", "Completed"], ["abandoned", "Abandoned"]]
let root, catalog, scanner

const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c])
const statusLabel = (s) => (STATUSES.find(([k]) => k === s) || [, ""])[1]

export async function start(element) {
  root = element
  catalog = (await savedCatalog().catch(() => null)) || null
  window.addEventListener("hashchange", render)
  window.addEventListener("online", tryReconnect)
  render()
}

async function tryReconnect() {
  try {
    const r = await fetch("/up", { cache: "no-store" })
    if (!r.ok) return
    await flushOutbox().catch(() => {})
    catalog = await refreshCatalog().catch(() => catalog)
    banner("Back online — your changes were sent to the library.", "success")
    render()
  } catch (_) {}
}

function banner(message, color = "secondary") {
  const box = document.getElementById("toasts")
  if (!box) return
  const el = document.createElement("div")
  el.className = `toast align-items-center border-0 text-bg-${color}`
  el.setAttribute("role", "status")
  el.innerHTML = `<div class="d-flex"><div class="toast-body">${esc(message)}</div><button type="button" class="btn-close btn-close-white me-2 m-auto" data-bs-dismiss="toast" aria-label="Close"></button></div>`
  box.append(el)
  const toast = window.bootstrap.Toast.getOrCreateInstance(el, { delay: 4000 })
  el.addEventListener("hidden.bs.toast", () => el.remove())
  toast.show()
}

async function render() {
  await scanner?.stop()
  scanner = null
  const [route, arg] = location.hash.replace(/^#\/?/, "").split("/")
  const queue = await pending()
  document.querySelectorAll("[data-offline-tab]").forEach((a) => {
    const active = a.dataset.offlineTab === (route || "catalog")
    a.classList.toggle("active", active)
    if (active) a.setAttribute("aria-current", "page"); else a.removeAttribute("aria-current")
  })
  setQueueCount(queue.length)

  if (!catalog) {
    root.innerHTML = `<div class="text-center py-5"><p class="lead">The catalog isn't saved on this device yet.</p>
      <p class="text-body-secondary">Open the library once while you're connected to the NAS, and it saves itself for offline use.</p>
      ${scanSection()}</div>`
    if (route === "scan") wireScan(queue)
    return
  }
  if (route === "book") return renderBook(Number(arg), queue)
  if (route === "scan") { root.innerHTML = scanSection(); return wireScan(queue) }
  if (route === "queue") return renderQueue(queue)
  return renderCatalog()
}

// ---- Catalog ------------------------------------------------------------------------------------
function renderCatalog() {
  const saved = new Date(catalog.generated_at)
  root.innerHTML = `
    <div class="d-flex justify-content-between align-items-end mb-2">
      <h1 class="h3 mb-0">Catalog</h1>
      <small class="text-body-secondary">${catalog.books.length} books · saved ${esc(saved.toLocaleDateString())}</small>
    </div>
    <input type="search" class="form-control mb-2" placeholder="Title, author, shelf or ISBN" aria-label="Search the catalog" data-search value="${esc(sessionStorage.getItem("offlineQuery") || "")}">
    <div class="btn-group btn-group-sm mb-3 flex-wrap" role="group" aria-label="Filter">
      ${[["all", "All"], ["reading", "Reading"], ["completed", "Read"], ["unread", "Not read"]].map(([k, l]) =>
        `<button type="button" class="btn btn-outline-secondary ${filter() === k ? "active" : ""}" data-filter="${k}">${l}</button>`).join("")}
    </div>
    <div class="list-group" data-results></div>`
  const input = root.querySelector("[data-search]")
  const show = () => {
    sessionStorage.setItem("offlineQuery", input.value)
    let books = search(catalog.books, input.value)
    const f = filter()
    if (f !== "all") books = books.filter((b) => (b.mine?.status || "unread") === f || (f === "unread" && !b.mine))
    const list = root.querySelector("[data-results]")
    list.innerHTML = books.length ? books.slice(0, 150).map(bookRow).join("") + (books.length > 150 ? `<div class="list-group-item text-body-secondary small">${books.length - 150} more — search to narrow it down.</div>` : "")
      : `<div class="list-group-item text-body-secondary">No books match.</div>`
  }
  input.addEventListener("input", show)
  root.querySelectorAll("[data-filter]").forEach((b) => b.addEventListener("click", () => { sessionStorage.setItem("offlineFilter", b.dataset.filter); renderCatalog() }))
  show()
}

function setQueueCount(n) {
  document.querySelectorAll("[data-queue-count]").forEach((el) => { el.textContent = n ? String(n) : "" })
}

const filter = () => sessionStorage.getItem("offlineFilter") || "all"

function cover(book) {
  return book.cover ? `<img src="${esc(book.cover)}" alt="" loading="lazy" onerror="this.style.visibility='hidden'">` : `<img alt="" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=">`
}

function bookRow(book) {
  const status = book.mine && book.mine.status !== "unread" ? `<span class="badge text-bg-${book.mine.status === "completed" ? "success" : book.mine.status === "reading" ? "primary" : "secondary"} ms-1">${statusLabel(book.mine.status)}</span>` : ""
  return `<a href="#/book/${book.id}" class="list-group-item list-group-item-action offline-book">
    ${cover(book)}
    <div class="flex-grow-1 min-w-0"><div class="fw-semibold">${esc(book.title)}${status}${book.owned === false ? `<span class="badge text-bg-warning ms-1">Wishlist</span>` : ""}</div>
      <div class="small text-body-secondary">${esc((book.authors || []).join(", ") || "Unknown author")}</div>
      ${book.series ? `<div class="small">${esc(book.series)}${book.series_number != null ? `, book ${esc(book.series_number)}` : ""}</div>` : ""}
      ${book.shelf || book.dewey ? `<div class="small">${esc([book.shelf, book.dewey].filter(Boolean).join(" · "))}</div>` : ""}
      ${book.borrowed_by ? `<div class="small text-warning-emphasis">With ${esc(book.borrowed_by)}</div>` : ""}</div></a>`
}

// ---- Book + reading progress ---------------------------------------------------------------------
function renderBook(id, queue) {
  const book = catalog.books.find((b) => b.id === id)
  if (!book) { root.innerHTML = `<p>That book isn't in the saved catalog.</p><a href="#/">Back</a>`; return }
  const mine = book.mine || { status: "unread" }
  const waiting = queue.some((op) => op.key === `read_status:${id}`)
  const details = [["Series", book.series && `${book.series}${book.series_number != null ? `, book ${book.series_number}` : ""}`], ["Shelf", book.shelf], ["Dewey", book.dewey], ["Published", [book.publisher, book.year].filter(Boolean).join(", ")], ["Pages", book.pages],
    ["Genres", (book.genres || []).join(", ")], ["ISBN", book.isbn13 || book.isbn10], ["Borrowed by", book.borrowed_by && `${book.borrowed_by}${book.due_on ? ` (due ${book.due_on})` : ""}`]]
  root.innerHTML = `
    <a href="#/" class="btn btn-outline-primary btn-sm mb-3"><i class="bi bi-arrow-left"></i> Catalog</a>
    <div class="row g-3">
      <div class="col-4 col-md-3">${book.cover ? `<img src="${esc(book.cover)}" alt="Cover of ${esc(book.title)}" class="img-thumbnail w-100">` : ""}</div>
      <div class="col-8 col-md-9">
        <h1 class="h4 mb-1">${esc(book.title)}</h1>
        ${book.subtitle ? `<p class="mb-1">${esc(book.subtitle)}</p>` : ""}
        <p class="text-body-secondary">${esc((book.authors || []).join(", ") || "Unknown author")}</p>
        <dl class="row small book-details mb-0">${details.filter(([, v]) => v).map(([k, v]) => `<dt class="col-5 col-md-3">${k}</dt><dd class="col-7 col-md-9">${esc(v)}</dd>`).join("")}</dl>
      </div>
    </div>
    <div class="card mt-3"><div class="card-body">
      <h2 class="h5">Your reading</h2>
      ${waiting ? `<p class="small text-info-emphasis"><i class="bi bi-cloud-arrow-up"></i> Saved on this phone — it'll sync when you're back home.</p>` : ""}
      <form data-reading class="row g-2">
        <div class="col-6"><label class="form-label" for="status">Status</label>
          <select id="status" name="status" class="form-select">${STATUSES.map(([k, l]) => `<option value="${k}" ${mine.status === k ? "selected" : ""}>${l}</option>`).join("")}</select></div>
        <div class="col-6"><label class="form-label" for="page">Page</label>
          <div class="input-group"><input id="page" name="last_page_read" type="number" min="0" ${book.pages ? `max="${book.pages}"` : ""} inputmode="numeric" class="form-control" value="${esc(mine.last_page_read ?? "")}">
          ${book.pages ? `<span class="input-group-text">of ${book.pages}</span>` : ""}</div></div>
        <div class="col-12"><label class="form-label" for="rating">Your rating</label>
          <select id="rating" name="rating" class="form-select"><option value="">No rating</option>${[1, 2, 3, 4, 5].map((n) => `<option value="${n}" ${mine.rating === n ? "selected" : ""}>${"★".repeat(n)}</option>`).join("")}</select></div>
        <div class="col-12"><button class="btn btn-primary">Save</button></div>
      </form>
    </div></div>`
  root.querySelector("[data-reading]").addEventListener("submit", async (event) => {
    event.preventDefault()
    const form = new FormData(event.target)
    const update = {
      status: form.get("status"),
      last_page_read: form.get("last_page_read") === "" ? null : Number(form.get("last_page_read")),
      rating: form.get("rating") === "" ? null : Number(form.get("rating")),
    }
    await enqueue({ type: "read_status", book_id: id, member_id: catalog.member_id, ...update })
    book.mine = { ...mine, ...update }
    await db.put("meta", catalog, "catalog")
    banner("Saved. It'll sync when you're back home.", "success")
    render()
  })
}

// ---- Do I own this? ------------------------------------------------------------------------------
function scanSection() {
  return `
    <h1 class="h3">Do I own this?</h1>
    <p class="text-body-secondary">Scan a barcode or type an ISBN to check your saved catalog.</p>
    <div id="offline-scanner" class="scanner-view mb-3"></div>
    <div class="d-flex gap-2 mb-3"><button class="btn btn-primary" data-start><i class="bi bi-camera"></i> Start camera</button>
      <button class="btn btn-outline-secondary d-none" data-stop>Stop</button></div>
    <form data-isbn-form class="input-group mb-3">
      <input name="isbn" class="form-control" inputmode="numeric" autocomplete="off" placeholder="ISBN" aria-label="ISBN">
      <button class="btn btn-outline-primary">Check</button>
    </form>
    <div data-result aria-live="polite"></div>`
}

function wireScan(queue) {
  const result = root.querySelector("[data-result]")
  const startBtn = root.querySelector("[data-start]")
  const stopBtn = root.querySelector("[data-stop]")
  const check = (isbn) => showResult(result, isbn, queue)
  root.querySelector("[data-isbn-form]").addEventListener("submit", (e) => {
    e.preventDefault()
    const value = new FormData(e.target).get("isbn")
    const isbn = isbnFromBarcode(value)
    if (!isbn) { result.innerHTML = `<div class="alert alert-warning">That doesn't look like an ISBN.</div>`; return }
    check(isbn)
  })
  startBtn.addEventListener("click", async () => {
    scanner = new BarcodeScanner(root.querySelector("#offline-scanner"), (isbn) => { check(isbn); setTimeout(() => scanner?.resume(), 2500) })
    try {
      await scanner.start()
      startBtn.classList.add("d-none"); stopBtn.classList.remove("d-none")
    } catch (error) {
      result.innerHTML = `<div class="alert alert-warning">Couldn't open the camera (${esc(error?.message || error)}). Type the ISBN instead.</div>`
    }
  })
  stopBtn.addEventListener("click", async () => {
    await scanner?.stop(); scanner = null
    startBtn.classList.remove("d-none"); stopBtn.classList.add("d-none")
  })
}

function showResult(el, isbn, queue) {
  const book = catalog && findByIsbn(catalog.books, isbn)
  if (book) {
    const wished = book.owned === false
    el.innerHTML = `<div class="alert ${wished ? "alert-warning" : "alert-success"} owned-result"><i class="bi ${wished ? "bi-bookmark-star-fill" : "bi-check-circle-fill"}"></i> <strong>${wished ? "On your wishlist." : "You own this."}</strong>
      <a href="#/book/${book.id}" class="list-group-item list-group-item-action offline-book mt-2 bg-transparent border-0 p-0">${cover(book)}
      <div><div class="fw-semibold">${esc(book.title)}</div><div class="small">${esc((book.authors || []).join(", "))}</div>
      ${book.shelf ? `<div class="small">Shelf: ${esc(book.shelf)}</div>` : ""}
      ${book.mine?.status && book.mine.status !== "unread" ? `<div class="small">You: ${statusLabel(book.mine.status)}</div>` : ""}</div></a></div>`
    return
  }
  const key = `add_isbn:${isbn13(isbn) || isbn}`
  const queued = queue.some((op) => op.key === key)
  el.innerHTML = `<div class="alert alert-secondary owned-result"><i class="bi bi-x-circle"></i> <strong>Not in your library</strong> <span class="small">(ISBN ${esc(isbn)})</span>
    ${catalog?.admin ? `<div class="mt-2">${queued ? `<span class="badge text-bg-info">Already queued to add</span>` : `<button class="btn btn-sm btn-primary" data-queue>Add it when I'm back home</button>`}</div>` : ""}</div>`
  el.querySelector("[data-queue]")?.addEventListener("click", async () => {
    await enqueue({ type: "add_isbn", isbn: isbn13(isbn) || isbn, member_id: catalog?.member_id })
    queue.push({ key })
    banner("Queued. It'll be looked up and added when you're back home.", "success")
    showResult(el, isbn, queue)
    setQueueCount((await pending()).length)
  })
}

// ---- Queue ---------------------------------------------------------------------------------------
function renderQueue(queue) {
  const title = (op) => {
    if (op.type === "add_isbn") return `Add ISBN ${esc(op.isbn)}`
    const book = catalog.books.find((b) => b.id === op.book_id)
    return `${esc(book?.title || "A book")}: ${statusLabel(op.status)}${op.last_page_read != null ? `, page ${op.last_page_read}` : ""}`
  }
  root.innerHTML = `
    <h1 class="h3">Waiting to sync</h1>
    <p class="text-body-secondary">These are sent to the library the next time this phone can reach it.</p>
    ${queue.length ? `<ul class="list-group mb-3">${queue.sort((a, b) => a.at.localeCompare(b.at)).map((op) => `
      <li class="list-group-item d-flex justify-content-between align-items-center gap-2"><div>${title(op)}<div class="small text-body-secondary">${esc(new Date(op.at).toLocaleString())}</div></div>
      <button class="btn btn-sm btn-outline-danger" data-remove="${esc(op.key)}" aria-label="Remove">Remove</button></li>`).join("")}</ul>
      <button class="btn btn-primary" data-sync>Try to sync now</button>` : `<p>Nothing waiting.</p>`}`
  root.querySelectorAll("[data-remove]").forEach((b) => b.addEventListener("click", async () => { await db.delete("outbox", b.dataset.remove); render() }))
  root.querySelector("[data-sync]")?.addEventListener("click", async () => {
    try {
      const { sent } = await flushOutbox()
      catalog = await refreshCatalog().catch(() => catalog)
      banner(`Sent ${sent} change${sent === 1 ? "" : "s"}.`, "success")
    } catch (_) {
      banner("The library still can't be reached.", "warning")
    }
    render()
  })
}

