import { Controller } from "@hotwired/stimulus"
import { BarcodeScanner } from "../lib/barcode_scanner"
import { badge, btn } from "../lib/ui"

// Online scanner. Normally a scanned ISBN goes to the lookup page. With "Keep scanning" on, the camera stays open:
// each scan is answered in a list below (already have it / added / not found) so a whole stack goes quickly.
export default class extends Controller {
  static targets = ["view", "status", "form", "input", "startButton", "stopButton", "batch", "wishlist", "wishlistRow", "list", "summary", "summaryRow"]
  static values = { batchUrl: String, admin: Boolean }

  connect() { this.tally = { added: 0, owned: 0, wishlist: 0, missing: 0 } }
  disconnect() { this.scanner?.stop() }

  get batching() { return this.hasBatchTarget && this.batchTarget.checked }

  toggleBatch() {
    if (this.hasWishlistRowTarget) this.wishlistRowTarget.classList.toggle("display_none", !this.batching)
  }

  async start() {
    this.scanner = new BarcodeScanner(this.viewTarget, (isbn) => this.found(isbn))
    try {
      await this.scanner.start()
      this.startButtonTarget.classList.add("display_none")
      this.stopButtonTarget.classList.remove("display_none")
      this.statusTarget.textContent = ""
    } catch (error) {
      this.statusTarget.innerHTML = `<div class="pb_card_kit pb_card_kit_highlight_side pb_card_kit_highlight_warning p_sm border_radius_md py_xs mb_none">Couldn't open the camera (${this.esc(error?.message || error)}). Allow camera access, or type the ISBN below.</div>`
    }
  }

  found(isbn) {
    if (this.batching) return this.check(isbn)
    this.statusTarget.innerHTML = `<div class="pb_card_kit pb_card_kit_highlight_side pb_card_kit_highlight_info p_sm border_radius_md py_xs mb_none">Found ${this.esc(isbn)} — looking it up…</div>`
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
    const row = this.addRow(`<span class="ui-spinner mr_xs" aria-hidden="true"></span>Looking up ${this.esc(isbn)}…`)
    try {
      const body = new URLSearchParams({ isbn })
      if (this.hasWishlistTarget && this.wishlistTarget.checked) body.set("owned", "false")
      const response = await fetch(this.batchUrlValue, { method: "POST", headers: { "X-CSRF-Token": this.csrf, "Accept": "application/json" }, body })
      const result = await response.json()
      this.show(row, result)
    } catch (error) {
      row.className = "ui-danger"
      row.textContent = `Couldn't look up ${isbn}. Check the connection and scan it again.`
    }
    // The same code is ignored while it stays in view; allow it again a little later.
    setTimeout(() => this.scanner?.resume(), 4000)
  }

  show(row, result) {
    const title = result.title ? `<a href="${this.esc(result.url)}" class="ui-semibold">${this.esc(result.title)}</a>` : ""
    const who = result.authors ? `<div class="ui-small ui-muted">${this.esc(result.authors)}</div>` : ""
    const states = {
      added: ["success", result.wishlist ? "Added to wishlist" : "Added", "added"],
      owned: ["neutral", "Already in the library", "owned"],
      wishlist: ["warning", "On your wishlist", "wishlist"],
      not_found: ["error", `Not found (${result.isbn})`, "missing"],
      unknown: ["error", `Not in the library (${result.isbn})`, "missing"],
      invalid: ["error", `Couldn't add ${result.isbn || "that"}${result.errors ? `: ${result.errors.join(", ")}` : ""}`, "missing"]
    }
    const [tone, label, key] = states[result.status] || states.invalid
    this.tally[key] += 1
    row.className = "display_flex justify_content_space_between align_items_start gap_xs"
    row.innerHTML = `<div class="ui-min-w-0">${title}${who}<span data-state>${badge(label, tone)}</span></div>`
    if (result.status === "added" && this.adminValue) {
      const undo = document.createElement("button")
      undo.className = btn("secondary", { size: "sm" }); undo.textContent = "Undo"
      undo.addEventListener("click", async () => {
        undo.disabled = true
        await fetch(`/books/${result.id}`, { method: "DELETE", headers: { "X-CSRF-Token": this.csrf, "Accept": "text/html" }, redirect: "manual" })
        row.querySelector("[data-state]").innerHTML = badge("Removed", "neutral")
        undo.remove(); this.tally.added -= 1; this.summarize()
      })
      row.appendChild(undo)
    }
    this.summarize()
  }

  summarize() {
    const t = this.tally
    const parts = [t.added && `${t.added} added`, t.owned && `${t.owned} already here`, t.wishlist && `${t.wishlist} on the wishlist`, t.missing && `${t.missing} not found`].filter(Boolean)
    this.summaryRowTarget.classList.toggle("display_none", parts.length === 0)
    this.summaryTarget.textContent = parts.join(" · ")
  }

  addRow(html) {
    const row = document.createElement("li")
    row.className = ""
    row.innerHTML = html
    this.listTarget.prepend(row)
    return row
  }

  async stop() {
    await this.scanner?.stop()
    this.startButtonTarget.classList.remove("display_none")
    this.stopButtonTarget.classList.add("display_none")
  }

  get csrf() { return document.querySelector('meta[name="csrf-token"]')?.content }
  esc(text) { return String(text ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c])) }
}
