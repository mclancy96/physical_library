import { Controller } from "@hotwired/stimulus"
import { Toast } from "bootstrap"

// Shows flash messages as Bootstrap toasts.
export default class extends Controller {
  connect() {
    Toast.getOrCreateInstance(this.element, { delay: 5000 }).show()
    this.element.addEventListener("hidden.bs.toast", () => this.element.remove())
  }
}
