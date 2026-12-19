import { Controller } from "@hotwired/stimulus"
import { BarcodeScanner } from "../lib/barcode_scanner"

// Online scanner. Normally a scanned ISBN goes to the lookup page. With "Keep scanning" on, the camera stays open:
// each scan is answered in a list below (already have it / added / not found) so a whole stack goes quickly.
export default class extends Controller {
  static targets = ["view", "status", "form", "input", "startButton", "stopButton", "batch", "wishlist", "wishlistRow", "list", "summary", "summaryRow"]
  static values = { batchUrl: String, admin: Boolean }

  connect() { this.tally = { added: 0, owned: 0, wishlist: 0, missing: 0 } }
  disconnect() { this.scanner?.stop() }

  get batching() { return this.hasBatchTarget && this.batchTarget.checked }

  toggleBatch() {
    if (this.hasWishlistRowTarget) this.wishlistRowTarget.classList.toggle("d-none", !this.batching)
  }

  async start() {
    this.scanner = new BarcodeScanner(this.viewTarget, (isbn) => this.found(isbn))
    try {
      await this.scanner.start()
      this.startButtonTarget.classList.add("d-none")
      this.stopButtonTarget.classList.remove("d-none")
      this.statusTarget.textContent = ""
    } catch (error) {
      this.statusTarget.innerHTML = `<div class="alert alert-warning py-2 mb-0">Couldn't open the camera (${this.esc(error?.message || error)}). Allow camera access, or type the ISBN below.</div>`
    }
  }

  found(isbn) {
    if (this.batching) return this.check(isbn)
    this.statusTarget.innerHTML = `<div class="alert alert-info py-2 mb-0">Found ${this.esc(isbn)} — looking it up…</div>`
    this.inputTarget.value = isbn
    this.scanner.stop()
    this.formTarget.requestSubmit()
  }

  // Typing an ISBN while "Keep scanning" is on goes through the same list.
  submitTyped(event) {
    if (!this.batching) return
    event.preventDefault()
    const isbn = this.inputTarget.value.trim()
    if (isbn) { this.inputTarget.value = ""; this.check(isbn) }
  }

  async check(isbn) {
    const row = this.addRow(`<span class="spinner-border spinner-border-sm me-2" aria-hidden="true"></span>Looking up ${this.esc(isbn)}…`)
    try {
      const body = new URLSearchParams({ isbn })
      if (this.hasWishlistTarget && this.wishlistTarget.checked) body.set("owned", "false")
      const response = await fetch(this.batchUrlValue, { method: "POST", headers: { "X-CSRF-Token": this.csrf, "Accept": "application/json" }, body })
      const result = await response.json()
      this.show(row, result)
    } catch (error) {
      row.className = "list-group-item list-group-item-warning"
      row.textContent = `Couldn't look up ${isbn}. Check the connection and scan it again.`
    }
    // The same code is ignored while it stays in view; allow it again a little later.
    setTimeout(() => this.scanner?.resume(), 4000)
  }

  show(row, result) {
    const title = result.title ? `<a href="${this.esc(result.url)}" class="fw-semibold">${this.esc(result.title)}</a>` : ""
    const who = result.authors ? `<div class="small text-body-secondary">${this.esc(result.authors)}</div>` : ""
    const states = {
      added: ["success", result.wishlist ? "Added to wishlist" : "Added", "added"],
      owned: ["secondary", "Already in the library", "owned"],
      wishlist: ["warning", "On your wishlist", "wishlist"],
      not_found: ["danger", `Not found (${result.isbn})`, "missing"],
      unknown: ["danger", `Not in the library (${result.isbn})`, "missing"],
      invalid: ["danger", `Couldn't add ${result.isbn || "that"}${result.errors ? `: ${result.errors.join(", ")}` : ""}`, "missing"]
    }
    const [tone, label, key] = states[result.status] || states.invalid
    this.tally[key] += 1
    row.className = "list-group-item d-flex justify-content-between align-items-start gap-2"
    row.innerHTML = `<div class="min-w-0">${title}${who}<span class="badge text-bg-${tone}">${label}</span></div>`
    if (result.status === "added" && this.adminValue) {
      const undo = document.createElement("button")
      undo.className = "btn btn-sm btn-outline-secondary"; undo.textContent = "Undo"
      undo.addEventListener("click", async () => {
        undo.disabled = true
        await fetch(`/books/${result.id}`, { method: "DELETE", headers: { "X-CSRF-Token": this.csrf, "Accept": "text/html" }, redirect: "manual" })
        row.querySelector(".badge").className = "badge text-bg-secondary"; row.querySelector(".badge").textContent = "Removed"
        undo.remove(); this.tally.added -= 1; this.summarize()
      })
      row.appendChild(undo)
    }
    this.summarize()
  }

  summarize() {
    const t = this.tally
    const parts = [t.added && `${t.added} added`, t.owned && `${t.owned} already here`, t.wishlist && `${t.wishlist} on the wishlist`, t.missing && `${t.missing} not found`].filter(Boolean)
    this.summaryRowTarget.classList.toggle("d-none", parts.length === 0)
    this.summaryTarget.textContent = parts.join(" · ")
  }

  addRow(html) {
    const row = document.createElement("li")
    row.className = "list-group-item"
    row.innerHTML = html
    this.listTarget.prepend(row)
    return row
  }

  async stop() {
    await this.scanner?.stop()
    this.startButtonTarget.classList.remove("d-none")
    this.stopButtonTarget.classList.add("d-none")
  }

  get csrf() { return document.querySelector('meta[name="csrf-token"]')?.content }
  esc(text) { return String(text ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c])) }
}
