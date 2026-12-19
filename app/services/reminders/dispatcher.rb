module Reminders
  # Run every minute. Sends each member's reminder once a day, at the time they chose, to all their devices.
  class Dispatcher
    GRACE = 3.hours # if the server was off at reminder time, don't send a stale "morning" nudge at midnight

    def initialize(now: Time.zone.now, sender: Push::Sender.new)
      @now, @sender = now, sender
    end

    def call
      Member.where(id: PushSubscription.select(:member_id)).find_each do |member|
        next unless due?(member)
        # Mark first: if sending crashes halfway, we'd rather miss a reminder than send it twice.
        member.update_columns(last_reminded_on: @now.to_date)
        message = Message.for(member, today: @now.to_date)
        next unless message
        member.push_subscriptions.find_each { |subscription| @sender.call(subscription, message) }
      end
    end

    private

    def due?(member)
      return false if member.last_reminded_on == @now.to_date
      at = Time.zone.parse("#{@now.to_date} #{member.reminder_time}")
      @now >= at && @now < at + GRACE
    end
  end
end
