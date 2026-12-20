# Puts a book in one of your own collections (made on the spot if it's new), or takes it out.
class TaggingsController < ApplicationController
  before_action :set_book

  def create
    tag = Tag.for(current_member, params[:name])
    return redirect_to @book, alert: "Type a name for the collection." unless tag
    Tagging.find_or_create_by!(tag:, book: @book)
    redirect_to @book, notice: "Added to #{tag.name}."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to @book, alert: e.record.errors.full_messages.to_sentence
  end

  def destroy
    tagging = Tagging.joins(:tag).where(tags: { member_id: current_member.id }).find(params[:id])
    tagging.destroy
    redirect_to @book, notice: "Removed from #{tagging.tag.name}."
  end

  private

  def set_book = @book = Book.find(params[:book_id])
end
