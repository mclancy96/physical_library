# Folds one record into another and removes it: every book (and series) that pointed at the duplicate points at the one
# you keep. All or nothing, and a book already linked to the one you keep isn't linked twice.
class Merger
  class Error < StandardError; end

  KINDS = {
    "author" => Author, "genre" => Genre, "publisher" => Publisher, "shelf" => Shelf
  }.freeze

  def self.model_for(kind) = KINDS.fetch(kind.to_s) { raise Error, "Don't know how to merge #{kind.inspect}." }

  # Merges each of from_ids into the record `into_id`. Returns how many were merged.
  def self.call(kind:, into_id:, from_ids:)
    model = model_for(kind)
    target = model.find_by(id: into_id) or raise Error, "Choose the one to keep."
    sources = model.where(id: Array(from_ids).compact_blank.map(&:to_i) - [ target.id ]).to_a
    raise Error, "Choose at least one other to merge into #{target.name}." if sources.empty?

    model.transaction { sources.each { |source| new(target, source).merge! } }
    sources.size
  end

  def initialize(target, source)
    @target = target
    @source = source
  end

  def merge!
    case @target
    when Author then merge_links(AuthorBook, :author_id, :book_id); merge_links(SeriesAuthor, :author_id, :series_id); keep_details
    when Genre then merge_links(BookGenre, :genre_id, :book_id)
    when Publisher then Book.where(publisher_id: @source.id).update_all(publisher_id: @target.id, updated_at: Time.current)
    when Shelf then Book.where(shelf_id: @source.id).update_all(shelf_id: @target.id, updated_at: Time.current)
    end
    @source.reload.destroy!
  end

  private

  # Moves the source's join rows to the target, dropping the ones the target already has (same book or series).
  def merge_links(join, key, other)
    already = join.where(key => @target.id).pluck(other)
    join.where(key => @source.id, other => already).delete_all
    join.where(key => @source.id).update_all(key => @target.id)
  end

  # An author record you keep gains the biography and birth date of the one it absorbs, when it had none.
  def keep_details
    updates = {}
    updates[:biography] = @source.biography if @target.biography.blank? && @source.biography.present?
    updates[:born_on] = @source.born_on if @target.born_on.blank? && @source.born_on.present?
    @target.update!(updates) if updates.any?
  end
end
