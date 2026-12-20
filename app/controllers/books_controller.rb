class BooksController < ApplicationController
  before_action :set_book, only: %i[show edit update destroy fetch_cover refresh]
  # Members browse, like, rate, read and borrow. Everything that changes a book is admin-only.
  before_action :require_admin, except: %i[index show scan lookup batch]

  PER_PAGE = 24
  FILTERS = [ [ "All", "" ], [ "Reading", "reading" ], [ "Read", "read" ], [ "Unread", "unread" ], [ "Liked", "liked" ], [ "Lent out", "borrowed" ], [ "No cover", "no_cover" ], [ "Wishlist", "wishlist" ] ].freeze

  SORTS = {
    "title" => -> { Arel.sql("LOWER(books.title)") },
    "author" => -> { Arel.sql("(SELECT LOWER(authors.name) FROM author_books JOIN authors ON authors.id = author_books.author_id WHERE author_books.book_id = books.id ORDER BY author_books.position LIMIT 1)") },
    "newest" => -> { { created_at: :desc } },
    "year" => -> { Arel.sql("books.publication_year DESC NULLS LAST") },
    "pages" => -> { Arel.sql("books.page_count DESC NULLS LAST") },
    "dewey" => -> { Arel.sql("(SELECT code FROM dewey_codes WHERE dewey_codes.id = books.dewey_code_id) NULLS LAST") }
  }.freeze

  def index
    @query = params[:query].to_s.strip
    @sort = SORTS.key?(params[:sort]) ? params[:sort] : "title"
    scope = Book.search(@query).includes(:authors, :series, :shelf, :read_statuses, :reservations, borrowings: :member, cover_image_attachment: :blob)
    scope = scope.joins(:book_genres).where(book_genres: { genre_id: params[:genre_id] }) if params[:genre_id].present?
    scope = scope.where(series_id: params[:series_id]) if params[:series_id].present?
    @tag = current_member.tags.find_by(id: params[:tag_id]) if params[:tag_id].present?
    scope = scope.where(id: Tagging.where(tag_id: @tag&.id).select(:book_id)) if params[:tag_id].present?
    # Your wishlist is its own view; searching still finds a wishlist book so you can tell you already want it.
    scope = scope.owned unless params[:filter] == "wishlist" || @query.present?
    scope = filter(scope, params[:filter])
    @books = scope.reorder(SORTS[@sort].call).paginate(page: params[:page], per_page: PER_PAGE)
    @total = scope.count(:id)
    # "Load more" asks for the next page inside a Turbo frame; answer with just that slice.
    render partial: "books/frame", locals: { books: @books } if request.headers["Turbo-Frame"].to_s.start_with?("books-page-")
  end

  def show
    @series_neighbors = @book.series_neighbors
    @read_status = current_member.reading_status_for(@book) || current_member.read_statuses.new(book: @book)
    @history = @book.read_statuses.includes(:member).where.not(status: :unread).order(updated_at: :desc)
    @my_taggings = Tagging.joins(:tag).where(tags: { member_id: current_member.id }, book_id: @book.id).includes(:tag).order(Arel.sql("LOWER(tags.name)"))
    @borrowing = @book.active_borrowing
    @reservations = @book.reservations.active.includes(:member).order(:reserved_on)
    @lending_history = @book.borrowings.returned.includes(:member).order(returned_on: :desc).limit(10)
  end

  def new
    @book = Book.new(title: params[:title], isbn13: params[:isbn])
  end

  def scan; end

  # Look a book up on Open Library by ISBN or Open Library ID and show a prefilled form.
  def lookup
    value = params[:isbn].presence || params[:olid].presence
    if value.blank?
      return redirect_to new_book_path, alert: "Enter an ISBN or Open Library ID."
    end
    if params[:isbn].present? && (existing = Book.find_by_isbn(params[:isbn]))
      return redirect_to existing, notice: existing.owned? ? "You already have this book." : "This book is on your wishlist."
    end
    # Members can check whether a book is owned; only an admin gets the add-a-book form.
    return redirect_to scan_books_path, alert: "That book isn't in the library yet. Ask an admin to add it." unless admin?
    details = params[:isbn].present? ? OpenLibraryService.by_isbn(value) : OpenLibraryService.by_olid(value)
    if details.nil?
      @book = Book.new(isbn13: Isbn.to13(value) || (params[:isbn].present? ? Isbn.clean(value) : nil))
      flash.now[:alert] = "Couldn't find that on Open Library — fill in the details yourself."
      return render :new, status: :unprocessable_content
    end
    @book = OpenLibraryService.build_book(details)
    @cover_url = details[:cover_url]
    render :new
  end

  # Scan several books in a row. Answers with JSON so the camera can stay open: members just learn whether a
  # book is already here; an admin also adds the ones that aren't (as owned, or to the wishlist).
  def batch
    isbn = Isbn.clean(params[:isbn])
    return render(json: { status: "invalid", isbn: isbn }, status: :unprocessable_content) unless Isbn.valid?(isbn)

    if (book = Book.find_by_isbn(isbn))
      return render json: batch_result(book, book.owned? ? "owned" : "wishlist")
    end
    return render json: { status: "unknown", isbn: isbn } unless admin?

    details = OpenLibraryService.by_isbn(isbn)
    return render json: { status: "not_found", isbn: isbn } if details.nil?

    book = OpenLibraryService.build_book(details)
    book.owned = params[:owned].to_s != "false"
    if book.save
      attach_cover(book, details[:cover_url])
      SeriesLookupJob.perform_later([ book.id ]) if book.series_id.nil?
      render json: batch_result(book, "added")
    else
      render json: { status: "invalid", isbn: isbn, errors: book.errors.full_messages }, status: :unprocessable_content
    end
  end

  def create
    @book = Book.new(book_params)
    if @book.save
      attach_cover(@book, params[:cover_url])
      SeriesLookupJob.perform_later([ @book.id ]) if @book.series_id.nil?
      redirect_to @book, notice: "Added #{@book.title}."
    else
      @cover_url = params[:cover_url]
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    @book.cover_image.purge_later if params[:remove_cover] == "1"
    if @book.update(book_params)
      redirect_to @book, notice: "Saved."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    @book.destroy
    redirect_to books_path, notice: "Deleted #{@book.title}.", status: :see_other
  end

  def fetch_cover
    if CoverFetcher.new(@book).call(force: true)
      redirect_to @book, notice: "Cover updated."
    else
      redirect_to @book, alert: Hardcover.configured? ? "No cover found on Open Library or Hardcover." : "No cover found on Open Library."
    end
  end

  # Admin: asks Open Library for a fresh cover and Hardcover for the series, replacing what is there.
  def refresh
    notes = []
    if @book.isbn13.blank? && @book.isbn10.blank?
      notes << "no ISBN, so nothing to look up"
    else
      notes << (CoverFetcher.new(@book).call(force: true) ? "cover updated" : "no cover found")
      if Hardcover.configured?
        begin
          SeriesLookup.new(overwrite: true).call(Book.where(id: @book.id).where.not(isbn13: nil))
          @book.reload
          notes << (@book.series ? "series: #{@book.series_label}" : "no series found")
        rescue Hardcover::Error => e
          notes << "series lookup failed (#{e.message})"
        end
      end
    end
    redirect_to @book, notice: "Refreshed: #{notes.join("; ")}."
  end

  private

  def batch_result(book, status)
    { status: status, id: book.id, title: book.title, authors: book.author_names, url: book_path(book), wishlist: !book.owned? }
  end

  def set_book
    @book = Book.find(params[:id])
  end

  def filter(scope, name)
    member_reads = ReadStatus.where(member: current_member)
    case name
    when "reading" then scope.where(id: member_reads.reading.select(:book_id))
    when "read" then scope.where(id: member_reads.completed.select(:book_id))
    when "unread" then scope.where.not(id: member_reads.where(status: %i[reading completed abandoned]).select(:book_id))
    when "liked" then scope.where(id: current_member.likes.select(:book_id))
    when "borrowed" then scope.where(id: Borrowing.active.select(:book_id))
    when "needs_details" then scope.where(needs_details: true)
    when "no_cover" then scope.where.missing(:cover_image_attachment)
    when "wishlist" then scope.wishlisted
    else scope
    end
  end

  def book_params
    params.expect(book: [ :title, :subtitle, :publication_year, :publisher_id, :isbn10, :isbn13, :page_count, :series_id, :series_position,
                          :shelf_id, :owned, :summary, :language, :dewey_number, :copies, :acquired_on, :cover_image, { author_ids: [], genre_ids: [] } ]).tap do |p|
      p[:needs_details] = false if p[:title].present?
    end
  end

  def attach_cover(book, url)
    return if book.cover_image.attached?
    if url.present? && url.start_with?("https://covers.openlibrary.org/")
      CoverFetchJob.perform_later(book.id, url, fallback: true)
    elsif book.isbn13.present? || book.isbn10.present?
      CoverFetchJob.perform_later(book.id, fallback: true)
    end
  end
end
