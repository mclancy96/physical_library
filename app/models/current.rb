class Current < ActiveSupport::CurrentAttributes
  attribute :session, :acting_member

  # The signed-in member, or the member a background job is acting for.
  def member = session&.member || acting_member
end
