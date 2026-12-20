# The books a series should have but the library doesn't: add one to the wishlist, or hide one you don't want.
# Both change the library, so only an admin can.
class SeriesEntriesController < ApplicationController
  before_action :require_admin
  before_action :set_entry

  def wishlist
    series = @entry.series
    return redirect_to series, alert: "That's already in your library." if series.books.any? { |book| @entry.matched_by?(book) }

    book = Book.new(title: @entry.title, owned: false, series:, series_position: @entry.position, publication_year: @entry.release_year)
    book.author_ids = [ Author.named(@entry.author_name)&.id ].compact if @entry.author_name.present?
    book.save!
    CoverFetchJob.perform_later(book.id, @entry.cover_url, hardcover: true) if @entry.cover_url.present?
    redirect_to series, notice: "Added “#{book.title}” to your wishlist."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to series, alert: e.record.errors.full_messages.to_sentence
  end

  def dismiss
    @entry.update!(dismissed: true)
    redirect_to @entry.series, notice: "Hidden. “#{@entry.title}” won't show as missing."
  end

  private

  def set_entry = @entry = SeriesEntry.find(params[:id])
end
