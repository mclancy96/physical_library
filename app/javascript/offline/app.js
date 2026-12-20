import { enqueue, findByIsbn, flushOutbox, isbn13, pending, refreshCatalog, savedCatalog, search } from "./catalog"
import { db } from "./db"
import { BarcodeScanner, isbnFromBarcode } from "../lib/barcode_scanner"
import { alertBox, badge, btn, icon, selectField, textField } from "../lib/ui"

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
  el.className = `ui-toast is-${color}`
  el.setAttribute("role", "status")
  el.innerHTML = `<div class="ui-toast-body">${esc(message)}</div><button type="button" class="ui-toast-close" aria-label="Close">&times;</button>`
  el.querySelector("button").addEventListener("click", () => el.remove())
  box.append(el)
  setTimeout(() => el.remove(), 4000)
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
    root.innerHTML = `<div class="text_align_center py_xl"><p class="ui-lead">The catalog isn't saved on this device yet.</p>
      <p class="ui-muted">Open the library once while you're connected to the NAS, and it saves itself for offline use.</p>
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
    <div class="display_flex justify_content_space_between align_items_end mb_xs">
      <h1 class="pb_title_kit pb_title_4 ui-title-lg mb_none">Catalog</h1>
      <small class="ui-muted">${catalog.books.length} books · saved ${esc(saved.toLocaleDateString())}</small>
    </div>
    <div class="mb_xs">${textField({ id: "offline-search", name: "q", label: "Search", type: "search", value: esc(sessionStorage.getItem("offlineQuery") || ""), attrs: 'placeholder="Title, author, shelf or ISBN" data-search' })}</div>
    <div class="ui-btn-group mb_sm flex_wrap_wrap" role="group" aria-label="Filter">
      ${[["all", "All"], ["reading", "Reading"], ["completed", "Read"], ["unread", "Not read"]].map(([k, l]) =>
        `<button type="button" class="${btn(filter() === k ? "primary" : "secondary")}" data-filter="${k}">${l}</button>`).join("")}
    </div>
    <div class="ui-list" data-results></div>`
  const input = root.querySelector("[data-search]")
  const show = () => {
    sessionStorage.setItem("offlineQuery", input.value)
    let books = search(catalog.books, input.value)
    const f = filter()
    if (f !== "all") books = books.filter((b) => (b.mine?.status || "unread") === f || (f === "unread" && !b.mine))
    const list = root.querySelector("[data-results]")
    list.innerHTML = books.length ? books.slice(0, 150).map(bookRow).join("") + (books.length > 150 ? `<div class="ui-muted ui-small">${books.length - 150} more — search to narrow it down.</div>` : "")
      : `<div class="ui-muted">No books match.</div>`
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
  const status = book.mine && book.mine.status !== "unread" ? ` <span class="ml_xxs">${badge(statusLabel(book.mine.status), book.mine.status === "completed" ? "success" : book.mine.status === "reading" ? "primary" : "neutral")}</span>` : ""
  return `<a href="#/book/${book.id}" class="ui-list-item-link offline-book">
    ${cover(book)}
    <div class="flex_grow_1 ui-min-w-0"><div class="ui-semibold">${esc(book.title)}${status}${book.owned === false ? ` <span class="ml_xxs">${badge("Wishlist", "warning")}</span>` : ""}</div>
      <div class="ui-small ui-muted">${esc((book.authors || []).join(", ") || "Unknown author")}</div>
      ${book.series ? `<div class="ui-small">${esc(book.series)}${book.series_number != null ? `, book ${esc(book.series_number)}` : ""}</div>` : ""}
      ${book.shelf || book.dewey ? `<div class="ui-small">${esc([book.shelf, book.dewey].filter(Boolean).join(" · "))}</div>` : ""}
      ${book.borrowed_by ? `<div class="ui-small ui-warning">With ${esc(book.borrowed_by)}</div>` : ""}</div></a>`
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
    <a href="#/" class="${btn("secondary", { size: "sm", extra: "mb_sm" })}">${icon("arrow-left")} Catalog</a>
    <div class="ui-row ui-g-3">
      <div class="ui-col-4 ui-col-md-3">${book.cover ? `<img src="${esc(book.cover)}" alt="Cover of ${esc(book.title)}" class="ui-thumb width_100_percent">` : ""}</div>
      <div class="ui-col-8 ui-col-md-9">
        <h1 class="pb_title_kit pb_title_4 ui-title-lg mb_xxs">${esc(book.title)}</h1>
        ${book.subtitle ? `<p class="mb_xxs">${esc(book.subtitle)}</p>` : ""}
        <p class="ui-muted">${esc((book.authors || []).join(", ") || "Unknown author")}</p>
        <dl class="ui-row ui-small book-details mb_none">${details.filter(([, v]) => v).map(([k, v]) => `<dt class="ui-col-5 ui-col-md-3">${k}</dt><dd class="ui-col-7 ui-col-md-9">${esc(v)}</dd>`).join("")}</dl>
      </div>
    </div>
    <div class="pb_card_kit border_radius_md mt_sm"><div class="p_sm">
      <h2 class="pb_title_kit pb_title_4">Your reading</h2>
      ${waiting ? `<p class="ui-small ui-info">${icon("cloud-arrow-up")} Saved on this phone — it'll sync when you're back home.</p>` : ""}
      <form data-reading class="ui-row ui-g-2">
        <div class="ui-col-6">${selectField({ id: "status", name: "status", label: "Status", options: STATUSES.map(([k, l]) => `<option value="${k}" ${mine.status === k ? "selected" : ""}>${l}</option>`).join("") })}</div>
        <div class="ui-col-6">${textField({ id: "page", name: "last_page_read", label: book.pages ? `Page (of ${book.pages})` : "Page", type: "number", value: esc(mine.last_page_read ?? ""), attrs: `min="0" ${book.pages ? `max="${book.pages}"` : ""} inputmode="numeric"` })}</div>
        <div class="ui-col-12">${selectField({ id: "rating", name: "rating", label: "Your rating", options: `<option value="">No rating</option>${[1, 2, 3, 4, 5].map((n) => `<option value="${n}" ${mine.rating === n ? "selected" : ""}>${"★".repeat(n)}</option>`).join("")}` })}</div>
        <div class="ui-col-12"><button class="${btn("primary")}">Save</button></div>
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
    <h1 class="pb_title_kit pb_title_4 ui-title-lg">Do I own this?</h1>
    <p class="ui-muted">Scan a barcode or type an ISBN to check your saved catalog.</p>
    <div id="offline-scanner" class="scanner-view mb_sm"></div>
    <div class="display_flex gap_xs mb_sm"><button class="${btn("primary")}" data-start>${icon("camera")} Start camera</button>
      <button class="${btn("secondary", { extra: "display_none" })}" data-stop>Stop</button></div>
    <form data-isbn-form class="display_flex gap_xs align_items_end mb_sm">
      <div class="flex_grow_1">${textField({ id: "offline-isbn", name: "isbn", label: "ISBN", attrs: 'inputmode="numeric" autocomplete="off" placeholder="ISBN"' })}</div>
      <button class="${btn("secondary")}">Check</button>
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
    if (!isbn) { result.innerHTML = alertBox("warning", "That doesn't look like an ISBN."); return }
    check(isbn)
  })
  startBtn.addEventListener("click", async () => {
    scanner = new BarcodeScanner(root.querySelector("#offline-scanner"), (isbn) => { check(isbn); setTimeout(() => scanner?.resume(), 2500) })
    try {
      await scanner.start()
      startBtn.classList.add("display_none"); stopBtn.classList.remove("display_none")
    } catch (error) {
      result.innerHTML = alertBox("warning", `Couldn't open the camera (${esc(error?.message || error)}). Type the ISBN instead.`)
    }
  })
  stopBtn.addEventListener("click", async () => {
    await scanner?.stop(); scanner = null
    startBtn.classList.remove("display_none"); stopBtn.classList.add("display_none")
  })
}

function showResult(el, isbn, queue) {
  const book = catalog && findByIsbn(catalog.books, isbn)
  if (book) {
    const wished = book.owned === false
    el.innerHTML = `<div class="pb_card_kit pb_card_kit_highlight_side pb_card_kit_highlight_${wished ? "warning" : "success"} p_sm border_radius_md mb_sm owned-result">${icon(wished ? "bookmark" : "circle-check")} <strong>${wished ? "On your wishlist." : "You own this."}</strong>
      <a href="#/book/${book.id}" class="ui-list-item-link offline-book mt_xs">${cover(book)}
      <div><div class="ui-semibold">${esc(book.title)}</div><div class="ui-small">${esc((book.authors || []).join(", "))}</div>
      ${book.shelf ? `<div class="ui-small">Shelf: ${esc(book.shelf)}</div>` : ""}
      ${book.mine?.status && book.mine.status !== "unread" ? `<div class="ui-small">You: ${statusLabel(book.mine.status)}</div>` : ""}</div></a></div>`
    return
  }
  const key = `add_isbn:${isbn13(isbn) || isbn}`
  const queued = queue.some((op) => op.key === key)
  el.innerHTML = `<div class="pb_card_kit pb_card_kit_highlight_side pb_card_kit_highlight_error p_sm border_radius_md mb_sm owned-result">${icon("circle-xmark")} <strong>Not in your library</strong> <span class="ui-small">(ISBN ${esc(isbn)})</span>
    ${catalog?.admin ? `<div class="mt_xs">${queued ? `${badge("Already queued to add", "info")}` : `<button class="${btn("primary", { size: "sm" })}" data-queue>Add it when I'm back home</button>`}</div>` : ""}</div>`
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
    <h1 class="pb_title_kit pb_title_4 ui-title-lg">Waiting to sync</h1>
    <p class="ui-muted">These are sent to the library the next time this phone can reach it.</p>
    ${queue.length ? `<ul class="ui-list mb_sm">${queue.sort((a, b) => a.at.localeCompare(b.at)).map((op) => `
      <li class="display_flex justify_content_space_between align_items_center gap_xs"><div>${title(op)}<div class="ui-small ui-muted">${esc(new Date(op.at).toLocaleString())}</div></div>
      <button class="${btn("secondary", { size: "sm", extra: "ui-danger-outline" })}" data-remove="${esc(op.key)}" aria-label="Remove">Remove</button></li>`).join("")}</ul>
      <button class="${btn("primary")}" data-sync>Try to sync now</button>` : `<p>Nothing waiting.</p>`}`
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

