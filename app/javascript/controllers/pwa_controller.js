import { Controller } from "@hotwired/stimulus"
import { pending, supported, syncAndRefresh } from "../offline/catalog"
import { getMeta, setMeta } from "../offline/db"

// On every page: register the service worker, send anything done offline, keep the saved catalog
// fresh, and open the offline view if the NAS stops answering.
export default class extends Controller {
  static targets = ["offlineBadge"]
  static values = { member: Number }

  connect() {
    this.onFetchError = (event) => this.fetchFailed(event)
    document.addEventListener("turbo:fetch-request-error", this.onFetchError)
    if (!supported() || !this.memberValue) return
    this.register()
    this.onOnline = () => this.sync()
    window.addEventListener("online", this.onOnline)
    this.sync()
  }

  disconnect() {
    document.removeEventListener("turbo:fetch-request-error", this.onFetchError)
    if (this.onOnline) window.removeEventListener("online", this.onOnline)
  }

  async register() {
    try {
      const registration = await navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
      const last = (await getMeta("shellRefreshed")) || 0
      if (Date.now() - last > 12 * 3600 * 1000) {
        await navigator.serviceWorker.ready
        registration.active?.postMessage("refresh-shell")
        await setMeta("shellRefreshed", Date.now())
      }
    } catch (e) {
      console.warn("Service worker registration failed", e)
    }
  }

  // At most every 10 minutes (or right away when something is waiting to be sent).
  async sync(force = false) {
    if (!navigator.onLine || this.syncing) return
    const last = (await getMeta("catalogSavedAt")) || 0
    const waiting = (await pending()).length
    if (!force && !waiting && Date.now() - last < 10 * 60 * 1000) return
    this.syncing = true
    try {
      await syncAndRefresh()
      await setMeta("memberId", this.memberValue)
      document.dispatchEvent(new CustomEvent("library:synced"))
    } catch (_) {
    } finally {
      this.syncing = false
    }
  }

  fetchFailed(event) {
    if (!supported() || !navigator.serviceWorker.controller) return
    const request = event.detail?.request
    const url = request?.url
    window.location.assign(url && String(request.method).toLowerCase() === "get" ? String(url) : "/offline")
  }
}
