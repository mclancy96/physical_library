import { Controller } from "@hotwired/stimulus"

// A flash message: fades out by itself after a few seconds (longer for longer text), or when dismissed.
export default class extends Controller {
  static values = { delay: { type: Number, default: 5000 } }

  connect() {
    const extra = Math.min((this.element.textContent || "").length * 40, 8000)
    this.timer = setTimeout(() => this.dismiss(), this.delayValue + extra)
  }

  disconnect() { clearTimeout(this.timer) }

  dismiss() { clearTimeout(this.timer); this.element.remove() }
}
