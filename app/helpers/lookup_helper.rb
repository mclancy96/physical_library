module LookupHelper
  # A searchable dropdown of real records (see tom_select_controller.js). `multiple` allows several choices.
  # Records are chosen by id; "Add …" creates the record on the spot (kind: "author", "series", …).
  def record_select(form, field, records, kind:, multiple: false, placeholder: "Choose…", **html)
    selected = Array(form.object.public_send(field))
    records = records.to_a
    # Chosen records come first, in their saved order (the first author is the main one).
    records = selected.filter_map { |id| records.find { |r| r.id == id } } + records.reject { |r| selected.include?(r.id) } if multiple
    options = options_from_collection_for_select(records, :id, :name, selected)
    form.select field, options, (multiple ? {} : { include_blank: true }),
                { multiple: multiple, class: "form-select", data: { controller: "tom-select", tom_select_kind_value: kind, tom_select_placeholder_value: placeholder } }.merge(html)
  end
end
