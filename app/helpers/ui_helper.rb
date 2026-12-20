# Thin wrappers that emit Playbook's markup around ordinary Rails inputs and links.
#
# Why not just call pb_rails("text_input", ...) everywhere? The kits build their own <input>, so Rails'
# names, ids, values, errors and `autofocus`/`data-*` options have to be re-expressed as kit props, and the
# button kit embeds a loading spinner SVG in every button. These helpers keep Rails' own tag helpers and put
# them inside the same wrapper elements and classes the kits render (copied from the kit templates), so
# Playbook's stylesheet styles them exactly as it would a kit.
module UiHelper
  BUTTON_VARIANTS = {
    primary: "pb_button_primary", secondary: "pb_button_secondary", link: "pb_button_link",
    danger: "pb_button_danger"
  }.freeze

  # Class string for a Playbook button on any element: <a>, <button>, button_to, link_to.
  #   link_to "Save", path, class: ui_btn(:primary, size: :sm)
  def ui_btn(variant = :primary, size: nil, block: false, extra: nil)
    [
      "pb_button_kit", BUTTON_VARIANTS.fetch(variant.to_sym), (block ? "pb_button_block" : "pb_button_inline"),
      "pb_button_enabled", (size ? "pb_button_size_#{size}" : nil), extra
    ].compact.join(" ")
  end

  BADGE_VARIANTS = %w[success warning error info neutral primary].freeze

  def ui_badge(text, variant: :neutral, rounded: false, **html)
    variant = variant.to_s
    variant = "neutral" unless BADGE_VARIANTS.include?(variant)
    klass = [ "pb_badge_kit", (variant == "success" ? "success_sm" : variant), (rounded ? "rounded" : nil) ].compact.join("_")
    tag.div(tag.span(text), **html, class: [ klass, html[:class] ])
  end

  # An inline SVG from app/assets/icons (Font Awesome). `name` is the file name without ".svg".
  def ui_icon(name, size: nil, classname: nil, **options)
    pb_rails("icon", props: { icon: name.to_s, fixed_width: true, size: size, classname: classname, **options }.compact)
  end

  ALERT_COLORS = { danger: "error", error: "error", warning: "warning", info: "info", success: "success", secondary: "neutral" }.freeze

  # Playbook has no alert kit; a card with a coloured side bar is its equivalent.
  def ui_alert(variant = :info, **html, &block)
    color = ALERT_COLORS.fetch(variant.to_sym, "neutral")
    classes = [ "pb_card_kit", "pb_card_kit_highlight_side", "pb_card_kit_highlight_#{color}", "p_sm", "border_radius_md", "mb_sm", html.delete(:class) ]
    tag.div(**html, role: "alert", class: classes.compact, &block)
  end

  # --- Form fields -------------------------------------------------------------------------------------------------
  # Each wraps an already-built input (from f.text_field, text_field_tag, ...) in Playbook's field markup.
  # Pass `error:` (string or array) to show it under the field.

  def ui_error_text(error)
    return if error.blank?

    tag.div(Array(error).to_sentence, class: "pb_body_kit_negative", role: "alert")
  end

  def ui_label(text, for_id, classes = "pb_caption_kit_md_lighter pb_text_input_kit_label")
    return if text.blank?

    tag.label(tag.div(text, class: classes), for: for_id)
  end

  def ui_hint(text)
    return if text.blank?

    tag.div(text, class: "pb_caption_kit_xs ui_hint")
  end

  # Text-like inputs (text, email, password, number, date, time, search, file).
  def ui_field(input, label: nil, for_id: nil, hint: nil, error: nil, css: nil, **html, &block)
    body = safe_join([ block ? capture(&block) : nil, input, ui_error_text(error) ].compact)
    tag.div(**html, class: [ "pb_text_input_kit", "mb_sm", (error.present? ? "error" : nil), css ].compact) do
      safe_join([ ui_label(label, for_id), tag.div(body, class: "text_input_wrapper"), ui_hint(hint) ].compact)
    end
  end

  def ui_textarea_field(input, label: nil, for_id: nil, hint: nil, error: nil, css: nil, **html)
    tag.div(**html, class: [ "pb_textarea_kit", "mb_sm", css ].compact) do
      safe_join([ ui_label(label, for_id, "pb_caption_kit_md_lighter"), input, ui_error_text(error), ui_hint(hint) ].compact)
    end
  end

  def ui_select_field(input, label: nil, for_id: nil, hint: nil, error: nil, css: nil, **html)
    caret = ui_icon("chevron-down", size: "sm", classname: "pb_select_kit_caret")
    tag.div(**html, "data-pb-select": "true", class: [ "pb_select", "mb_sm", css ].compact) do
      safe_join([
                  (label.present? ? tag.label(tag.div(label, class: "pb_caption_kit_md_lighter"), class: "pb_select_kit_label", for: for_id) : nil),
                  tag.label(safe_join([ input, ui_error_text(error), caret ]), class: "pb_select_kit_wrapper", for: for_id),
                  ui_hint(hint)
                ].compact)
    end
  end

  # A checkbox or radio with its label to the right. `input` is the raw <input>; the kit draws the box itself.
  def ui_check(input, label, for_id: nil, hint: nil, kind: :checkbox, **html)
    return ui_radio(input, label, for_id: for_id, hint: hint, **html) if kind == :radio

    tick = ui_icon("check", classname: "check_icon")
    box = tag.span(tick, class: "pb_checkbox_checkmark", "data-pb-checkbox-icon-span": "true")
    text = tag.span(tag.div(label, class: "pb_body_kit"), class: "pb_checkbox_label")
    tag.div(**html, class: [ "mb_xs", html[:class] ].compact) do
      safe_join([ tag.label(safe_join([ input, box, text ]), class: "pb_checkbox_kit", for: for_id), ui_hint(hint) ].compact)
    end
  end

  def ui_radio(input, label, for_id: nil, hint: nil, **html)
    text = tag.div(label, class: "pb_body_kit")
    tag.div(**html, class: [ "mb_xs", html[:class] ].compact) do
      safe_join([ tag.label(safe_join([ input, tag.span(class: "pb_radio_button"), text ]), class: "pb_radio_kit", for: for_id), ui_hint(hint) ].compact)
    end
  end

  # An on/off switch. `input` must be a checkbox.
  def ui_switch(input, label, for_id: nil, hint: nil, **html)
    control = tag.label(safe_join([ input, tag.div(class: "pb_toggle_control") ]), class: "pb_toggle_wrapper", for: for_id)
    row = tag.div(safe_join([ tag.div(control, class: "pb_toggle_kit_sm_on"), tag.label(label, for: for_id, class: "ui-switch-label") ]),
                  class: "display_flex align_items_center gap_xs")
    tag.div(**html, class: [ "mb_xs", html[:class] ].compact) { safe_join([ row, ui_hint(hint) ].compact) }
  end

  # --- Form-builder shortcuts --------------------------------------------------------------------------------------
  # ui_text(f, :name)  ui_text(f, :email, type: :email_field, label: "Email")  ui_text(f, :born_on, type: :date_field)

  def ui_text(form, field, type: :text_field, label: :auto, hint: nil, wrapper: {}, **input_options)
    id = input_options[:id] || "#{form.object_name}_#{field}".gsub(/[\[\]]+/, "_").chomp("_")
    ui_field(form.public_send(type, field, **input_options, id: id, class: "text_input"),
             label: ui_label_text(form, field, label), for_id: id, hint: hint, error: ui_errors_for(form, field), **wrapper)
  end

  def ui_area(form, field, label: :auto, hint: nil, rows: 3, wrapper: {}, **input_options)
    id = input_options[:id] || "#{form.object_name}_#{field}".gsub(/[\[\]]+/, "_").chomp("_")
    ui_textarea_field(form.text_area(field, rows: rows, **input_options, id: id), label: ui_label_text(form, field, label), for_id: id,
                                                                                   hint: hint, error: ui_errors_for(form, field), **wrapper)
  end

  def ui_select(form, field, choices, label: :auto, hint: nil, options: {}, wrapper: {}, **input_options)
    id = input_options[:id] || "#{form.object_name}_#{field}".gsub(/[\[\]]+/, "_").chomp("_")
    ui_select_field(form.select(field, choices, options, **input_options, id: id), label: ui_label_text(form, field, label), for_id: id,
                                                                                    hint: hint, error: ui_errors_for(form, field), **wrapper)
  end

  def ui_checkbox(form, field, label: :auto, hint: nil, checked_value: "1", unchecked_value: "0", wrapper: {}, **input_options)
    id = input_options[:id] || "#{form.object_name}_#{field}".gsub(/[\[\]]+/, "_").chomp("_")
    ui_check(form.check_box(field, { **input_options, id: id }, checked_value, unchecked_value), ui_label_text(form, field, label),
             for_id: id, hint: hint, **wrapper)
  end

  def ui_toggle(form, field, label: :auto, hint: nil, checked_value: "1", unchecked_value: "0", wrapper: {}, **input_options)
    id = input_options[:id] || "#{form.object_name}_#{field}".gsub(/[\[\]]+/, "_").chomp("_")
    ui_switch(form.check_box(field, { **input_options, id: id }, checked_value, unchecked_value), ui_label_text(form, field, label),
              for_id: id, hint: hint, **wrapper)
  end

  # The same for the *_tag helpers used outside a form builder.
  def ui_text_tag(name, value = nil, label: :auto, type: :text_field_tag, hint: nil, error: nil, wrapper: {}, **input_options)
    id = input_options[:id] || name.to_s.gsub(/[\[\]]+/, "_").chomp("_")
    label = name.to_s.humanize if label == :auto
    ui_field(public_send(type, name, value, **input_options, id: id, class: "text_input"), label: label, for_id: id, hint: hint, error: error, **wrapper)
  end

  def ui_select_tag(name, choices, label: nil, hint: nil, wrapper: {}, **input_options)
    id = input_options[:id] || name.to_s.gsub(/[\[\]]+/, "_").chomp("_")
    ui_select_field(select_tag(name, choices, **input_options, id: id), label: label, for_id: id, hint: hint, **wrapper)
  end

  def ui_check_tag(name, value, checked, label, hint: nil, **input_options)
    id = input_options[:id] || "#{name}_#{value}".gsub(/[\[\]]+/, "_").chomp("_")
    ui_check(check_box_tag(name, value, checked, **input_options, id: id), label, for_id: id, hint: hint)
  end

  def ui_radio_tag(name, value, checked, label, **input_options)
    id = input_options[:id] || "#{name}_#{value}".gsub(/[\[\]]+/, "_").chomp("_")
    ui_check(radio_button_tag(name, value, checked, **input_options, id: id), label, for_id: id, kind: :radio)
  end

  private

  def ui_label_text(form, field, label)
    return nil if label.nil?
    return form.object.class.human_attribute_name(field) if label == :auto

    label
  end

  def ui_errors_for(form, field)
    form.object.respond_to?(:errors) ? form.object.errors[field].map { |m| "#{form.object.class.human_attribute_name(field)} #{m}" } : []
  end
end
