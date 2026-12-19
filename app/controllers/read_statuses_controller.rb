class ReadStatusesController < ApplicationController
  def update
    book = Book.find(params[:book_id])
    status = current_member.reading_status_for(book)
    attrs = params.expect(read_status: %i[status last_page_read started_on finished_on rating notes])
    # Starting a book again after finishing it begins a new read, keeping the old one as history.
    if status.nil? || (status.completed? || status.abandoned?) && attrs[:status] == "reading"
      status = current_member.read_statuses.new(book: book)
    end
    if status.update(attrs)
      redirect_to book, notice: "Reading status saved."
    else
      redirect_to book, alert: status.errors.full_messages.to_sentence
    end
  end
end
