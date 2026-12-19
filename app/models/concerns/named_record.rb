# Find-or-create by name for records identified by a unique name (genres, series, publishers, shelves).
# SQLite's LOWER() only folds plain ASCII, so "Émile" and "émile" would look different to it; the comparison
# is finished in Ruby, where the lists are small.
module NamedRecord
  extend ActiveSupport::Concern

  class_methods do
    def find_by_name_ignoring_case(name)
      name = name.to_s.squish
      return nil if name.blank?
      down = name.downcase
      where("LOWER(name) = ?", down).first || begin
        id = pluck(:id, :name).find { |_, n| n.downcase == down }&.first
        id && find(id)
      end
    end

    def named(name)
      name = name.to_s.squish
      return nil if name.blank?
      find_by_name_ignoring_case(name) || create!(name: name)
    end
  end
end
