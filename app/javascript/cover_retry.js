// A cover thumbnail is generated the first time it is asked for, so a busy NAS can fail or time out on
// one. Try again a couple of times, then fall back to the placeholder instead of leaving a blank box.
const DELAYS = [1500, 5000]

document.addEventListener("error", (event) => {
  const img = event.target
  if (!(img instanceof HTMLImageElement) || !img.classList.contains("book-cover") || img.classList.contains("book-cover-placeholder")) return

  const attempt = Number(img.dataset.coverAttempt || 0)
  const original = img.dataset.coverSrc || (img.dataset.coverSrc = img.src)
  if (attempt < DELAYS.length) {
    img.dataset.coverAttempt = attempt + 1
    setTimeout(() => { img.src = `${original}${original.includes("?") ? "&" : "?"}retry=${attempt + 1}` }, DELAYS[attempt])
  } else if (img.dataset.placeholder) {
    img.src = img.dataset.placeholder
    img.classList.add("book-cover-placeholder")
  }
}, true)
