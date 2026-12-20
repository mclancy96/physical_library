// Light / dark / follow-the-phone. The early inline script in the page head applies the saved choice before paint;
// this keeps it in sync when it changes or when the phone's own setting flips while "system" is selected.
export const THEMES = ["system", "light", "dark"]

export function resolveDark(pref, systemDark) {
  return pref === "dark" || (pref !== "light" && !!systemDark)
}

export function getTheme() {
  try { return localStorage.getItem("library.theme") || "system" } catch { return "system" }
}

export function applyTheme(pref = getTheme()) {
  const dark = resolveDark(pref, window.matchMedia("(prefers-color-scheme: dark)").matches)
  document.documentElement.classList.toggle("dark", dark)
  document.documentElement.setAttribute("data-bs-theme", dark ? "dark" : "light") // dropped with Bootstrap
  document.documentElement.dataset.theme = pref
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", dark ? "#212529" : "#f8f9fa")
}

export function setTheme(pref) {
  if (!THEMES.includes(pref)) return
  try { localStorage.setItem("library.theme", pref) } catch { /* private mode */ }
  applyTheme(pref)
}

if (typeof window !== "undefined" && window.matchMedia) {
  window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => { if (getTheme() === "system") applyTheme() })
  document.addEventListener("turbo:load", () => applyTheme())
}
