import { Controller } from "@hotwired/stimulus"
import { BarcodeScanner } from "../lib/barcode_scanner"

// Online scanner: a scanned ISBN goes to the lookup, which opens the book if you own it.
export default class extends Controller {
  static targets = ["view", "status", "form", "input", "startButton", "stopButton"]

  disconnect() { this.scanner?.stop() }

  async start() {
    this.scanner = new BarcodeScanner(this.viewTarget, (isbn) => {
      this.statusTarget.innerHTML = `<div class="alert alert-info py-2 mb-0">Found ${isbn} — looking it up…</div>`
      this.inputTarget.value = isbn
      this.scanner.stop()
      this.formTarget.requestSubmit()
    })
    try {
      await this.scanner.start()
      this.startButtonTarget.classList.add("d-none")
      this.stopButtonTarget.classList.remove("d-none")
      this.statusTarget.textContent = ""
    } catch (error) {
      this.statusTarget.innerHTML = `<div class="alert alert-warning py-2 mb-0">Couldn't open the camera (${error?.message || error}). Allow camera access, or type the ISBN below.</div>`
    }
  }

  async stop() {
    await this.scanner?.stop()
    this.startButtonTarget.classList.remove("d-none")
    this.stopButtonTarget.classList.add("d-none")
  }
}
