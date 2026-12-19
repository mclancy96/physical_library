class GenresController < ApplicationController
  def index
    @genres = Genre.ranked
  end

  def show
    @genre = Genre.find(params[:id])
    @books = @genre.books.includes(:authors, cover_image_attachment: :blob).alphabetical.paginate(page: params[:page], per_page: 24)
  end
end
