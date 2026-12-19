class LikesController < ApplicationController
  before_action { @book = Book.find(params[:book_id]) }

  def create
    current_member.likes.find_or_create_by!(book: @book)
    respond
  end

  def destroy
    current_member.likes.where(book: @book).destroy_all
    respond
  end

  private

  def respond
    respond_to do |format|
      format.json { render json: { liked: current_member.liked?(@book), count: @book.likes.count } }
      format.html { redirect_back fallback_location: @book }
    end
  end
end
