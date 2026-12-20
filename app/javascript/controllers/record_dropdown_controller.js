import { Controller } from "@hotwired/stimulus"

// Wraps a Playbook dropdown of real records (see LookupHelper#record_dropdown).
//
// 1. Add-on-the-spot: when someone picks "Create …" for a name that isn't there yet, the record is made on the
//    server first (POST /lookups), then the dropdown's temporary text option is swapped for the real record, so a
//    form only ever submits ids and a typed name becomes a record, never text on the book.
// 2. Theme: Playbook styles dark mode with a `dark` class on the kit, so that class follows the app's theme.
//
//   data-controller="record-dropdown" data-record-dropdown-kind-value="author"
export default class extends Controller {
  static values = { kind: String }

  connect() {
    this.onSelected = (event) => this.selected(event)
    this.element.addEventListener("pb:dropdown:selected", this.onSelected)
    // A chosen record's name sits in the search box; select it so typing replaces it instead of adding to it.
    this.onFocus = (event) => {
      const input = event.target
      if (input.matches?.("input[data-dropdown-autocomplete], input.dropdown_input")) setTimeout(() => input.select(), 0)
    }
    this.element.addEventListener("focusin", this.onFocus)
    this.syncTheme()
    this.observer = new MutationObserver(() => this.syncTheme())
    this.observer.observe(document.documentElement, { attributes: true, attributeFilter: ["data-bs-theme"] })
  }

  disconnect() {
    this.element.removeEventListener("pb:dropdown:selected", this.onSelected)
    this.element.removeEventListener("focusin", this.onFocus)
    this.observer?.disconnect()
  }

  get dropdown() { return this.element.querySelector("[data-pb-dropdown]") }

  syncTheme() {
    const dark = document.documentElement.getAttribute("data-bs-theme") === "dark"
    this.dropdown?.classList.toggle("dark", dark)
  }

  async selected(event) {
    if (!this.kindValue || this.creating) return
    const detail = event.detail
    const chosen = Array.isArray(detail) ? detail : (detail ? [detail] : [])
    const fresh = chosen.filter((option) => option.__isNew__)
    if (fresh.length === 0) return

    this.creating = true
    try {
      const records = []
      for (const option of fresh) records.push(await this.create(option.label))
      this.swapIn(chosen, fresh, records)
    } catch (_) {
      this.dropdown?.dispatchEvent(new CustomEvent("pb:dropdown:clear", { bubbles: true }))
      this.rollBack(chosen, fresh)
      alert("Couldn't add that. Check your connection and try again.")
    } finally {
      this.creating = false
    }
  }

  async create(name) {
    const response = await fetch("/lookups", {
      method: "POST",
      credentials: "same-origin",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
      body: JSON.stringify({ kind: this.kindValue, name })
    })
    if (!response.ok) throw new Error(`HTTP ${response.status}`)
    return response.json()
  }

  // Current options (minus the temporary "new" ones) plus the records just made, then select what was chosen.
  swapIn(chosen, fresh, records) {
    const id = this.dropdown.id
    const options = [...this.dropdown.querySelectorAll("[data-dropdown-option-label]")]
      .filter((el) => !el.hasAttribute("data-dropdown-create-option"))
      .map((el) => { try { return JSON.parse(el.dataset.dropdownOptionLabel) } catch { return null } })
      .filter((option) => option && !option.__isNew__)
    const made = records.map((r) => ({ id: String(r.id), label: r.name, value: r.name }))
    for (const option of made) if (!options.some((o) => String(o.id) === option.id)) options.push(option)

    const ids = chosen.map((option) => {
      const index = fresh.indexOf(option)
      return index >= 0 ? String(records[index].id) : String(option.id)
    })
    const send = (name, detail) => document.dispatchEvent(new CustomEvent(name, { detail }))
    send("pb:dropdown:updateOptions", { dropdownId: id, options, clearSelection: false })
    if (this.dropdown.dataset.pbDropdownMultiSelect === "true") send("pb:dropdown:select", { dropdownId: id, optionIds: ids })
    else send("pb:dropdown:select", { dropdownId: id, optionId: ids[0] })
  }

  // The add failed: drop the temporary options so no stray text is left to submit.
  rollBack(chosen, fresh) {
    const keep = chosen.filter((option) => !fresh.includes(option)).map((option) => String(option.id))
    const id = this.dropdown.id
    if (keep.length && this.dropdown.dataset.pbDropdownMultiSelect === "true") {
      document.dispatchEvent(new CustomEvent("pb:dropdown:select", { detail: { dropdownId: id, optionIds: keep } }))
    }
  }
}
