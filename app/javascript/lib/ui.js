// Inline icons and Playbook class helpers for JavaScript-built screens (offline mode, scanner).
import arrow_left from "../../assets/icons/arrow-left.svg"
import bookmark from "../../assets/icons/bookmark.svg"
import camera from "../../assets/icons/camera.svg"
import circle_check from "../../assets/icons/circle-check.svg"
import circle_xmark from "../../assets/icons/circle-xmark.svg"
import cloud_arrow_up from "../../assets/icons/cloud-arrow-up.svg"
import chevron_down from "../../assets/icons/chevron-down.svg"

const ICONS = { "arrow-left": arrow_left, "bookmark": bookmark, "camera": camera, "circle-check": circle_check, "circle-xmark": circle_xmark, "cloud-arrow-up": cloud_arrow_up, "chevron-down": chevron_down }

export const icon = (name) => `<span class="ui-icon" aria-hidden="true">${ICONS[name] || ""}</span>`

// Same class strings as UiHelper#ui_btn / #ui_badge.
export const btn = (variant = "secondary", { size, extra } = {}) =>
  ["pb_button_kit", `pb_button_${variant}`, "pb_button_inline", "pb_button_enabled", size === "sm" ? "pb_button_size_sm" : null, extra].filter(Boolean).join(" ")

export const badge = (text, variant = "neutral") =>
  `<div class="pb_badge_kit_${variant === "success" ? "success_sm" : variant}"><span>${text}</span></div>`

export const alertBox = (variant, html, extra = "") =>
  `<div class="pb_card_kit pb_card_kit_highlight_side pb_card_kit_highlight_${variant} p_sm border_radius_md mb_sm ${extra}">${html}</div>`

export const textField = ({ id, name, label, type = "text", value = "", attrs = "" }) =>
  `<div class="pb_text_input_kit mb_none"><label for="${id}"><div class="pb_caption_kit_md_lighter pb_text_input_kit_label">${label}</div></label><div class="text_input_wrapper"><input id="${id}" name="${name}" type="${type}" class="text_input" value="${value}" ${attrs}></div></div>`

export const selectField = ({ id, name, label, options }) =>
  `<div class="pb_select mb_none" data-pb-select="true"><label class="pb_select_kit_label" for="${id}"><div class="pb_caption_kit_md_lighter">${label}</div></label><label class="pb_select_kit_wrapper" for="${id}"><select id="${id}" name="${name}">${options}</select><span class="ui-icon pb_select_kit_caret" aria-hidden="true">${chevron_down}</span></label></div>`
