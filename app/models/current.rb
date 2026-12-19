class Current < ActiveSupport::CurrentAttributes
  attribute :session, :acting_member
  # "typed name -> existing author" for every fuzzy author match made in this request or job (the import logs them).
  attribute :fuzzy_author_matches

  # The signed-in member, or the member a background job is acting for.
  def member = session&.member || acting_member
end
