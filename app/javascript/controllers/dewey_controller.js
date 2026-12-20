import { Controller } from "@hotwired/stimulus"
import { selectField } from "../lib/ui"

// Cascading Dewey picker: each choice loads its subdivisions and fills in the number field.
export default class extends Controller {
  static targets = ["number", "label", "selects"]
  static values = { url: String }

  browse() {
    if (this.selectsTarget.children.length) { this.selectsTarget.innerHTML = ""; return }
    this.addLevel(null)
  }

  async addLevel(parentId) {
    const url = new URL(this.urlValue, location.href)
    if (parentId) url.searchParams.set("parent_id", parentId)
    const codes = await fetch(url, { headers: { Accept: "application/json" } }).then((r) => r.json()).catch(() => [])
    if (!codes.length) return
    const wrap = document.createElement("div")
    const options = `<option value="">Choose…</option>${codes.map((c) => `<option value="${c.id}">${c.label.replace(/&/g, "&amp;").replace(/</g, "&lt;")}</option>`).join("")}`
    wrap.innerHTML = selectField({ id: `dewey-level-${this.selectsTarget.children.length}`, name: "", label: "Dewey class", options })
    const select = wrap.querySelector("select")
    select.removeAttribute("name")
    select.addEventListener("change", () => {
      while (wrap.nextElementSibling) wrap.nextElementSibling.remove()
      const chosen = codes.find((c) => String(c.id) === select.value)
      if (!chosen) return
      this.numberTarget.value = chosen.label.split(" – ")[0]
      this.labelTarget.textContent = chosen.label
      this.addLevel(chosen.id)
    })
    this.selectsTarget.append(wrap)
  }
}
