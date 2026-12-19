module Reminders
  # What today's reminder should say for a member, or nil when there's nothing worth interrupting them for:
  # books that are overdue or due soon, or a book they reserved that has come back.
  class Message
    include ActionView::Helpers::TextHelper
    include Rails.application.routes.url_helpers

    SOON = 1 # "due soon" means today or tomorrow

    def self.for(member, today: Date.current) = new(member, today).call

    def self.test(member)
      { title: "Reminders are on", body: "You'll get a nudge at #{member.reminder_time} when a book is due or a reserved one is back.",
        url: Rails.application.routes.url_helpers.account_path, tag: "reminder-test" }
    end

    def initialize(member, today)
      @member, @today = member, today
    end

    def call
      if overdue.any?
        { title: "#{pluralize(overdue.size, 'book')} overdue", body: "#{names(overdue)}#{extra}", url: borrowings_path, tag: "lending-reminder" }
      elsif soon.any?
        when_due = soon.all? { |b| b.due_on == @today } ? "today" : (soon.all? { |b| b.due_on == @today + 1 } ? "tomorrow" : "soon")
        { title: soon.one? ? "A book is due #{when_due}" : "#{soon.size} books due #{when_due}", body: "#{names(soon)}#{extra}", url: borrowings_path, tag: "lending-reminder" }
      elsif ready.any?
        { title: ready.one? ? "A book you reserved is back" : "#{ready.size} books you reserved are back", body: names(ready.map(&:book)), url: borrowings_path, tag: "lending-reminder" }
      end
    end

    private

    def active = @active ||= @member.borrowings.active.includes(:book).order(:due_on).to_a
    def overdue = @overdue ||= active.select { |b| b.due_on < @today }
    def soon = @soon ||= active.select { |b| b.due_on.between?(@today, @today + SOON) }
    def ready = @ready ||= @member.reservations.active.includes(:book).select { |r| !r.book.borrowed? }

    # "A", "A and B", or "A, B and 3 more".
    def names(records)
      titles = records.map { |r| "“#{(r.respond_to?(:book) ? r.book : r).title.truncate(40)}”" }
      return titles.first if titles.one?
      return titles.to_sentence if titles.size <= 2
      "#{titles.first(2).join(', ')} and #{titles.size - 2} more"
    end

    # When a book is overdue, also mention anything else that needs attention.
    def extra
      return "" unless overdue.any?
      parts = []
      parts << "#{soon.size} more due soon" if soon.any?
      parts << "#{ready.size} reserved #{ready.one? ? 'book is' : 'books are'} back" if ready.any?
      parts.any? ? " · #{parts.join(', ')}" : ""
    end
  end
end
