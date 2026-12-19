import { Controller } from "@hotwired/stimulus"

// Account -> Reminders: turn notifications on or off for this phone, and send a test.
export default class extends Controller {
  static targets = ["status", "enable", "disable", "test"]
  static values = { key: String }

  async connect() { await this.refresh() }

  get csrf() { return document.querySelector('meta[name="csrf-token"]')?.content }
  get isIos() { return /iPhone|iPad|iPod/.test(navigator.userAgent) }
  get standalone() { return window.navigator.standalone === true || window.matchMedia("(display-mode: standalone)").matches }
  get supported() { return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window }

  async registration() { return navigator.serviceWorker.ready }

  async subscription() {
    if (!this.supported) return null
    return (await this.registration()).pushManager.getSubscription()
  }

  // Work out which message and buttons to show.
  async refresh() {
    let message = "", state = "off"
    if (!this.supported) {
      state = "unavailable"
      message = this.isIos && !this.standalone
        ? "On iPhone, reminders only work from the Home Screen app. Tap Share, then Add to Home Screen, and open the app from its icon."
        : "This browser can't receive notifications."
    } else if (Notification.permission === "denied") {
      state = "blocked"
      message = "Notifications are blocked for this app. On iPhone, open Settings → Notifications → Library and allow them, then come back."
    } else if (await this.subscription()) {
      state = "on"
      message = "Reminders are on for this device."
    } else {
      message = "Reminders are off for this device."
    }
    this.statusTarget.textContent = message
    this.enableTarget.hidden = state !== "off"
    this.disableTarget.hidden = state !== "on"
    this.testTarget.hidden = state !== "on"
  }

  // Everything that touches permission has to start from this tap, so ask first and wait afterwards.
  async enable() {
    this.enableTarget.disabled = true
    try {
      const permission = await Notification.requestPermission()
      if (permission !== "granted") return this.refresh()
      const registration = await this.registration()
      const subscription = await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: this.decode(this.keyValue) })
      const response = await this.send("POST", "/push_subscriptions", { subscription: subscription.toJSON() })
      if (!response.ok) { await subscription.unsubscribe(); throw new Error((await response.json()).error || "The server didn't accept this device.") }
      await this.refresh()
    } catch (error) {
      this.statusTarget.textContent = `Couldn't turn on reminders: ${error.message}`
    } finally {
      this.enableTarget.disabled = false
    }
  }

  async disable() {
    const subscription = await this.subscription()
    if (subscription) {
      await this.send("DELETE", "/push_subscriptions", { endpoint: subscription.endpoint })
      await subscription.unsubscribe()
    }
    await this.refresh()
  }

  async test() {
    this.testTarget.disabled = true
    this.statusTarget.textContent = "Sending…"
    try {
      const response = await this.send("POST", "/push_subscriptions/test")
      const result = await response.json()
      this.statusTarget.textContent = result.ok ? "Sent. It should arrive in a few seconds." : (result.error || "The notification service didn't accept it. Try turning reminders off and on again.")
    } catch (error) {
      this.statusTarget.textContent = `Couldn't send: ${error.message}`
    } finally {
      this.testTarget.disabled = false
    }
  }

  send(method, path, body) {
    return fetch(path, {
      method, credentials: "same-origin",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": this.csrf },
      body: body ? JSON.stringify(body) : undefined
    })
  }

  // The server's public key is URL-safe base64; the browser wants bytes.
  decode(base64) {
    const padded = (base64 + "=".repeat((4 - (base64.length % 4)) % 4)).replace(/-/g, "+").replace(/_/g, "/")
    return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0))
  }
}
