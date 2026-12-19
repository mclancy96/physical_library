import { Controller } from "@hotwired/stimulus"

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
    const select = document.createElement("select")
    select.className = "form-select"
    select.setAttribute("aria-label", "Dewey class")
    select.add(new Option("Choose…", ""))
    codes.forEach((c) => select.add(new Option(c.label, c.id)))
    select.addEventListener("change", () => {
      while (select.nextElementSibling) select.nextElementSibling.remove()
      const chosen = codes.find((c) => String(c.id) === select.value)
      if (!chosen) return
      this.numberTarget.value = chosen.label.split(" – ")[0]
      this.labelTarget.textContent = chosen.label
      this.addLevel(chosen.id)
    })
    this.selectsTarget.append(select)
  }
}
