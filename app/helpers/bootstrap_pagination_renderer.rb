require "will_paginate/view_helpers/action_view"

# will_paginate links styled as a Bootstrap pagination bar.
class BootstrapPaginationRenderer < WillPaginate::ActionView::LinkRenderer
  def container_attributes = { class: "pagination justify-content-center flex-wrap", "aria-label": "Pages" }

  def html_container(html) = tag(:nav, tag(:ul, html, container_attributes), "aria-label": "Pages")

  def page_number(page)
    if page == current_page
      tag(:li, tag(:span, page, class: "page-link", "aria-current": "page"), class: "page-item active")
    else
      tag(:li, link(page, page, class: "page-link"), class: "page-item")
    end
  end

  def gap = tag(:li, tag(:span, "…", class: "page-link"), class: "page-item disabled")

  def previous_or_next_page(page, text, _classname, _aria = nil)
    if page
      tag(:li, link(text, page, class: "page-link"), class: "page-item")
    else
      tag(:li, tag(:span, text, class: "page-link"), class: "page-item disabled")
    end
  end
end
