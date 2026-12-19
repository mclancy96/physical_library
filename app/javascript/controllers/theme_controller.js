import { Controller } from "@hotwired/stimulus"
import { getTheme, setTheme } from "../lib/theme"

// Account page: System / Light / Dark switch.
export default class extends Controller {
  static targets = ["option"]
  connect() { this.paint() }
  choose(event) { setTheme(event.params.mode); this.paint() }
  paint() {
    const current = getTheme()
    this.optionTargets.forEach((el) => {
      const on = el.dataset.themeModeParam === current
      el.classList.toggle("active", on)
      el.setAttribute("aria-pressed", on ? "true" : "false")
    })
  }
}
