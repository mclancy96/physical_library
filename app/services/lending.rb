# Borrowing and reserving rules: limits and loan lengths come from Settings (AppSetting).
class Lending
  Result = Struct.new(:record, :error) do
    def success? = error.nil?
  end

  def initialize(member: nil, settings: AppSetting.current, today: Date.current)
    @member = member
    @settings = settings
    @today = today
  end

  def self.expire_reservations!(today = Date.current)
    Reservation.active.where(expires_on: ...today).update_all(status: Reservation.statuses[:expired], updated_at: Time.current)
  end

  def borrow(book)
    self.class.expire_reservations!(@today)
    return fail("#{book.title} is already borrowed.") if book.borrowed?
    return fail("You can borrow up to #{@settings.max_borrowings} books at a time.") if @member.borrowings.active.count >= @settings.max_borrowings
    first_in_line = book.active_reservation
    return fail("#{first_in_line.member.name} reserved this book first.") if first_in_line && first_in_line.member != @member

    borrowing = nil
    Borrowing.transaction do
      borrowing = @member.borrowings.create!(book:, borrowed_on: @today, due_on: @today + @settings.loan_days.days)
      first_in_line&.update!(status: :fulfilled)
      status = @member.current_read_for(book)
      if status.nil?
        @member.read_statuses.create!(book:, status: :reading, started_on: @today)
      elsif status.unread?
        status.update!(status: :reading)
      end
    end
    Result.new(borrowing, nil)
  rescue ActiveRecord::RecordInvalid => e
    fail(e.record.errors.full_messages.to_sentence)
  end

  # An admin lends a book to someone who isn't a member. No per-member limit or reservation queue applies to them.
  def lend_to_name(book, name)
    self.class.expire_reservations!(@today)
    name = name.to_s.squish
    return fail("Type who you're lending it to.") if name.blank?
    return fail("#{book.title} is already borrowed.") if book.borrowed?
    first_in_line = book.active_reservation
    return fail("#{first_in_line.member.name} reserved this book first.") if first_in_line

    borrowing = Borrowing.create!(book:, borrower_name: name, borrowed_on: @today, due_on: @today + @settings.loan_days.days)
    Result.new(borrowing, nil)
  rescue ActiveRecord::RecordInvalid => e
    fail(e.record.errors.full_messages.to_sentence)
  end

  def return(borrowing)
    borrowing.return!(on: @today)
    Result.new(borrowing, nil)
  end

  def reserve(book)
    self.class.expire_reservations!(@today)
    return fail("You already have this book.") if book.borrowings.active.exists?(member: @member)
    return fail("#{book.title} is available — borrow it instead.") unless book.borrowed?
    return fail("You can reserve up to #{@settings.max_reservations} books at a time.") if @member.reservations.active.count >= @settings.max_reservations

    reservation = @member.reservations.create!(book:, reserved_on: @today, expires_on: @today + @settings.reservation_days.days)
    Result.new(reservation, nil)
  rescue ActiveRecord::RecordInvalid => e
    fail(e.record.errors.full_messages.to_sentence)
  end

  private

  def fail(message) = Result.new(nil, message)
end
