module Reminders
  # A background thread inside the web process that wakes once a minute and sends any reminders that are due.
  # (This app runs as a single container, so no separate worker or cron is needed.) Started from config/puma.rb;
  # set REMINDERS=off to disable it.
  class Scheduler
    def self.start
      return if @thread&.alive?
      @thread = Thread.new do
        Thread.current.name = "reminders"
        loop do
          sleep(60 - Time.now.sec)
          Rails.application.executor.wrap { Dispatcher.new.call }
        rescue StandardError => e
          Rails.logger.error("[reminders] #{e.class}: #{e.message}")
        end
      end
    end
  end
end
