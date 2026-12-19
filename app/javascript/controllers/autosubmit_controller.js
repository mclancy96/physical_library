import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  submit() { this.element.requestSubmit() }

  // Search as you type: wait for a short pause, and skip when the text hasn't changed.
  debounced(event) {
    const value = event.target.value
    if (value === this.last) return
    this.last = value
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.element.requestSubmit(), 250)
  }

  disconnect() { clearTimeout(this.timer) }
}
