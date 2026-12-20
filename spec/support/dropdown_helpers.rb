# Reads a Playbook dropdown out of a rendered page: what is chosen (ids, in order) and which options it offers.
module DropdownHelpers
  Dropdown = Struct.new(:name, :selected, :options, :placeholder, :multiple, :creatable, keyword_init: true) do
    def labels = options.map { |o| o["label"] }
    def option_ids = options.map { |o| o["id"].to_s }
  end

  def dropdown(id, body: response.body)
    el = Nokogiri::HTML(body).at_css("##{id}[data-pb-dropdown]")
    raise "no dropdown ##{id}" unless el

    input = el.at_css("input[data-dropdown-selected-option]")
    Dropdown.new(
      name: input["name"],
      selected: input["data-default-value"].to_s.split(","),
      options: el.css("[data-dropdown-option-label]").map { |o| JSON.parse(o["data-dropdown-option-label"]) },
      placeholder: el.at_css("[data-dropdown-trigger]")&.[]("data-dropdown-placeholder"),
      multiple: el["data-pb-dropdown-multi-select"] == "true",
      creatable: el["data-pb-dropdown-allow-option-creation"] == "true"
    )
  end
end
RSpec.configure { |c| c.include DropdownHelpers, type: :request }
