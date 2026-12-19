# Stamps created_by / updated_by with the signed-in member (Current.member) on every save.
module Auditable
  extend ActiveSupport::Concern

  included do
    belongs_to :created_by, class_name: "Member", optional: true
    belongs_to :updated_by, class_name: "Member", optional: true

    before_create { self.created_by ||= Current.member }
    before_save { self.updated_by = Current.member if Current.member && (new_record? || changed?) }
  end
end
