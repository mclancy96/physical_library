module LookupHelper
  # A Playbook dropdown of real records, for a form field. The form submits record ids, never names.
  # `multiple` allows several choices; `kind` ("author", "series", …) lets an admin type a name that isn't there
  # yet and add it on the spot (see record_dropdown_controller.js). Chosen records come first, in saved order
  # (the first author is the main one).
  def record_dropdown(form, field, records, kind: nil, multiple: false, placeholder: "Choose…", label: nil)
    record_dropdown_tag(form.field_name(field, multiple: multiple), records,
                        selected: form.object.public_send(field), id: "#{form.object_name}_#{field}",
                        kind: kind, multiple: multiple, placeholder: placeholder, label: label)
  end

  # The same dropdown for a plain field (`name`), as used by filters and the merge forms.
  def record_dropdown_tag(name, records, selected: nil, id: nil, kind: nil, multiple: false, placeholder: "Choose…", label: nil, **html)
    # Records, or [name, id] pairs.
    options = records.to_a.map { |r| r.is_a?(Array) ? { id: r.second, label: r.first, value: r.first } : { id: r.id, label: r.name, value: r.name } }
    chosen = Array(selected).filter_map { |s| options.find { |o| o[:id] == s.to_i } }
    props = { id: id || name.to_s.gsub(/[^a-z0-9]+/i, "_").delete_suffix("_"), name: name, label: label, options: options,
              autocomplete: true, clearable: true, constrain_height: true, multi_select: multiple,
              placeholder: placeholder, allow_option_creation: kind.present? }.compact
    props[:default_value] = multiple ? chosen : chosen.first if chosen.any?
    tag.div(data: { controller: "record-dropdown", record_dropdown_kind_value: kind }.compact, **html) do
      pb_rails("dropdown", props: props)
    end
  end
end
