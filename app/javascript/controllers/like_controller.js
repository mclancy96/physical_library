import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["icon"]
  static values = { url: String, liked: Boolean }

  async toggle(event) {
    event.preventDefault()
    const liked = !this.likedValue
    this.render(liked)
    const response = await fetch(this.urlValue, {
      method: liked ? "POST" : "DELETE",
      headers: { "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content, Accept: "application/json" }
    }).catch(() => null)
    if (!response?.ok) this.render(!liked)
  }

  render(liked) {
    this.likedValue = liked
    this.element.setAttribute("aria-pressed", liked)
    this.iconTarget.classList.toggle("filled-heart", liked)
    this.iconTarget.classList.toggle("empty-heart", !liked)
  }
}
