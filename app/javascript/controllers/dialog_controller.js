import { Controller } from "@hotwired/stimulus"

// A confirm dialog: data-controller="dialog" on the .ui-modal; any button with data-action="dialog#open" (anywhere on
// the page, via data-dialog-id) opens it, and data-action="dialog#close" closes it. Escape and a click on the backdrop also close it.
export default class extends Controller {
  connect() {
    this.escape = (e) => { if (e.key === "Escape") this.close() }
    document.addEventListener("keydown", this.escape)
    this.opener = (e) => {
      const button = e.target.closest("[data-dialog-open]")
      if (button && button.dataset.dialogOpen === this.element.id) this.open()
    }
    document.addEventListener("click", this.opener)
  }

  disconnect() {
    document.removeEventListener("keydown", this.escape)
    document.removeEventListener("click", this.opener)
  }

  open() { this.element.classList.add("open"); this.element.querySelector("[data-autofocus]")?.focus() }
  close() { this.element.classList.remove("open") }
  backdrop(event) { if (event.target === this.element) this.close() }
}
