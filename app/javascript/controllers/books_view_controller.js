import { Controller } from "@hotwired/stimulus"

// Books list: switch between a compact list and a cover grid. Remembered on this device; phones default to the list.
export default class extends Controller {
  static targets = ["items", "button"]
  connect() { this.apply(this.current()) }
  current() {
    try { const saved = localStorage.getItem("library.view"); if (saved) return saved } catch { /* ignore */ }
    return window.matchMedia("(max-width: 767px)").matches ? "list" : "grid"
  }
  choose(event) {
    const mode = event.params.mode
    try { localStorage.setItem("library.view", mode) } catch { /* ignore */ }
    this.apply(mode)
  }
  apply(mode) {
    this.itemsTarget.classList.toggle("view-list", mode === "list")
    this.itemsTarget.classList.toggle("view-grid", mode !== "list")
    this.buttonTargets.forEach((b) => {
      const on = b.dataset.booksViewModeParam === mode
      b.classList.toggle("active", on)
      b.setAttribute("aria-pressed", on ? "true" : "false")
    })
  }
}
