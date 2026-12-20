import { Controller } from "@hotwired/stimulus"

// A click-to-open menu: <div class="ui-menu" data-controller="menu"> <button data-action="menu#toggle"> … <div class="ui-menu-panel">.
// Closes on an outside click, Escape, or choosing something.
export default class extends Controller {
  connect() {
    this.outside = (e) => { if (!this.element.contains(e.target)) this.close() }
    this.escape = (e) => { if (e.key === "Escape") this.close() }
    document.addEventListener("click", this.outside)
    document.addEventListener("keydown", this.escape)
  }

  disconnect() {
    document.removeEventListener("click", this.outside)
    document.removeEventListener("keydown", this.escape)
  }

  toggle(event) {
    event.preventDefault()
    this.element.classList.toggle("open")
    this.trigger?.setAttribute("aria-expanded", this.element.classList.contains("open"))
  }

  close() {
    this.element.classList.remove("open")
    this.trigger?.setAttribute("aria-expanded", "false")
  }

  get trigger() { return this.element.querySelector("[data-action~='menu#toggle']") }
}
