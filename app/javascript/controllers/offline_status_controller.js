import { Controller } from "@hotwired/stimulus"
import { pending, savedCatalog, syncAndRefresh } from "../offline/catalog"
import { getMeta } from "../offline/db"

export default class extends Controller {
  static targets = ["saved", "pending"]

  connect() {
    this.onSynced = () => this.render()
    document.addEventListener("library:synced", this.onSynced)
    this.render()
  }

  disconnect() { document.removeEventListener("library:synced", this.onSynced) }

  async render() {
    const catalog = await savedCatalog().catch(() => null)
    const at = await getMeta("catalogSavedAt")
    this.savedTarget.textContent = catalog ? `${catalog.books.length} books, ${new Date(at).toLocaleString()}` : "not yet"
    const ops = await pending()
    this.pendingTarget.textContent = ops.length ? `${ops.length} change${ops.length === 1 ? "" : "s"}` : "nothing"
  }

  async refresh(event) {
    const button = event.currentTarget
    button.disabled = true
    try { await syncAndRefresh() } catch (_) {}
    button.disabled = false
    this.render()
  }
}
