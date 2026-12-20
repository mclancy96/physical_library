require "will_paginate/view_helpers/action_view"

# will_paginate links as the app's pagination bar (see .ui-pagination in _ui.scss).
class UiPaginationRenderer < WillPaginate::ActionView::LinkRenderer
  def html_container(html) = tag(:nav, tag(:ul, html, class: "ui-pagination"), "aria-label": "Pages")

  def page_number(page)
    if page == current_page
      tag(:li, tag(:span, page, "aria-current": "page"), class: "active")
    else
      tag(:li, link(page, page))
    end
  end

  def gap = tag(:li, tag(:span, "…"), class: "disabled")

  def previous_or_next_page(page, text, _classname, _aria = nil)
    page ? tag(:li, link(text, page)) : tag(:li, tag(:span, text), class: "disabled")
  end
end
