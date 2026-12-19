import { Controller } from "@hotwired/stimulus"
import TomSelect from "tom-select"

// Turns a <select> of real records into a searchable dropdown (multiple choice when the select is
// `multiple`). The form still submits record ids. "Add …" makes the new record on the server first, then
// selects it, so a name typed here becomes a record, never text on the book.
//   data-controller="tom-select" data-tom-select-kind-value="author"
export default class extends Controller {
  static values = { kind: String, placeholder: { type: String, default: "Choose…" } }

  connect() {
    const multiple = this.element.multiple
    this.select = new TomSelect(this.element, {
      plugins: multiple ? ["remove_button"] : ["clear_button"],
      maxOptions: null,
      allowEmptyOption: !multiple,
      placeholder: this.placeholderValue,
      closeAfterSelect: !multiple,
      create: this.kindValue ? (input, callback) => this.create(input, callback) : false,
      render: { option_create: (data, escape) => `<div class="create">Add <strong>${escape(data.input)}</strong>…</div>` }
    })
  }

  disconnect() {
    this.select?.destroy()
  }

  async create(name, callback) {
    try {
      const response = await fetch("/lookups", {
        method: "POST",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content },
        body: JSON.stringify({ kind: this.kindValue, name })
      })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)
      const record = await response.json()
      callback({ value: String(record.id), text: record.name })
    } catch (_) {
      callback()
      alert("Couldn't add that. Check your connection and try again.")
    }
  }
}
